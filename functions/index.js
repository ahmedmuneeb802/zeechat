/**
 * Zeechat backend (Firebase Cloud Functions, 2nd gen).
 *
 *  sendOtp / verifyOtp   phone check + 6-digit code on WhatsApp → Firebase custom token
 *  translate             Google Cloud Translation (130+ languages) with Claude for
 *                        Roman Urdu / Saraiki / Hindko / Brahui / Shina … and as fallback
 *  detectLanguage        Google language detection
 *  transcribeVoiceNote   Storage trigger: voice note → Google Speech-to-Text transcript
 *  notifyNewMessage      FCM push for new messages
 *  cleanupStatuses       hourly: delete status updates older than 24 h
 *
 * Secrets (firebase functions:secrets:set NAME):
 *   WHATSAPP_TOKEN        Meta WhatsApp Cloud API access token   (option A)
 *   TWILIO_AUTH_TOKEN     Twilio auth token                      (option B)
 *   ANTHROPIC_API_KEY     Claude API key (AI-translated languages)
 *   OTP_PEPPER            any long random string
 * Params (.env file in this folder):
 *   OTP_PROVIDER=meta|twilio
 *   WHATSAPP_PHONE_NUMBER_ID, WHATSAPP_TEMPLATE (default zeechat_otp), WHATSAPP_TEMPLATE_LANG (default en_US)
 *   TWILIO_ACCOUNT_SID, TWILIO_VERIFY_SID
 */
const crypto = require('crypto');
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { onObjectFinalized } = require('firebase-functions/v2/storage');
const { onDocumentCreated } = require('firebase-functions/v2/firestore');
const { onSchedule } = require('firebase-functions/v2/scheduler');
const { defineSecret, defineString } = require('firebase-functions/params');
const logger = require('firebase-functions/logger');
const admin = require('firebase-admin');
const { parsePhoneNumberFromString } = require('libphonenumber-js/max');

admin.initializeApp();
const db = admin.firestore();
const { FieldValue, Timestamp } = admin.firestore;

const WHATSAPP_TOKEN = defineSecret('WHATSAPP_TOKEN');
const TWILIO_AUTH_TOKEN = defineSecret('TWILIO_AUTH_TOKEN');
const ANTHROPIC_API_KEY = defineSecret('ANTHROPIC_API_KEY');
const OTP_PEPPER = defineSecret('OTP_PEPPER');
const OTP_PROVIDER = defineString('OTP_PROVIDER', { default: 'meta' });
const WHATSAPP_PHONE_NUMBER_ID = defineString('WHATSAPP_PHONE_NUMBER_ID', { default: '' });
const WHATSAPP_TEMPLATE = defineString('WHATSAPP_TEMPLATE', { default: 'zeechat_otp' });
const WHATSAPP_TEMPLATE_LANG = defineString('WHATSAPP_TEMPLATE_LANG', { default: 'en_US' });
const TWILIO_ACCOUNT_SID = defineString('TWILIO_ACCOUNT_SID', { default: '' });
const TWILIO_VERIFY_SID = defineString('TWILIO_VERIFY_SID', { default: '' });

const REGION = 'asia-south1'; // Mumbai: closest region to Pakistan
const OTP_TTL_MS = 5 * 60 * 1000;

// ─────────────────────────────────────────────────────────────────────────────
// Phone verification over WhatsApp
// ─────────────────────────────────────────────────────────────────────────────

function validatePhone(raw) {
  const p = parsePhoneNumberFromString(String(raw || ''));
  if (!p || !p.isValid()) throw new HttpsError('invalid-argument', 'This phone number is not valid.');
  const type = p.getType();
  if (type && !['MOBILE', 'FIXED_LINE_OR_MOBILE'].includes(type)) {
    throw new HttpsError('invalid-argument', 'Please use a mobile number that has WhatsApp.');
  }
  return p.number; // E.164
}

const hashCode = (phone, code) =>
  crypto.createHmac('sha256', OTP_PEPPER.value()).update(`${phone}:${code}`).digest('hex');

async function sendWhatsAppCode(phone, code) {
  const res = await fetch(`https://graph.facebook.com/v21.0/${WHATSAPP_PHONE_NUMBER_ID.value()}/messages`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${WHATSAPP_TOKEN.value()}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      messaging_product: 'whatsapp',
      to: phone.replace('+', ''),
      type: 'template',
      template: {
        name: WHATSAPP_TEMPLATE.value(),
        language: { code: WHATSAPP_TEMPLATE_LANG.value() },
        // Authentication template: code in the body + "Copy code" button.
        components: [
          { type: 'body', parameters: [{ type: 'text', text: code }] },
          { type: 'button', sub_type: 'url', index: '0', parameters: [{ type: 'text', text: code }] },
        ],
      },
    }),
  });
  if (!res.ok) {
    const body = await res.text();
    logger.error('WhatsApp send failed', res.status, body);
    if (body.includes('131026') || body.includes('not a WhatsApp')) {
      throw new HttpsError('failed-precondition', 'This number does not have WhatsApp.');
    }
    throw new HttpsError('unavailable', 'Could not send the WhatsApp message. Try again.');
  }
}

async function twilio(path, params) {
  const auth = Buffer.from(`${TWILIO_ACCOUNT_SID.value()}:${TWILIO_AUTH_TOKEN.value()}`).toString('base64');
  const res = await fetch(`https://verify.twilio.com/v2/Services/${TWILIO_VERIFY_SID.value()}/${path}`, {
    method: 'POST',
    headers: { Authorization: `Basic ${auth}`, 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams(params),
  });
  const json = await res.json();
  if (!res.ok) {
    logger.error('Twilio error', json);
    throw new HttpsError('unavailable', json.message || 'Verification service error');
  }
  return json;
}

exports.sendOtp = onCall(
  { region: REGION, secrets: [WHATSAPP_TOKEN, TWILIO_AUTH_TOKEN, OTP_PEPPER] },
  async (req) => {
    const phone = validatePhone(req.data.phone);
    const ref = db.collection('otp').doc(phone);
    const snap = await ref.get();
    const now = Date.now();
    const prev = snap.data();
    if (prev && now - prev.sentAt < 30_000) {
      throw new HttpsError('resource-exhausted', 'Please wait 30 seconds before asking for a new code.');
    }
    const hourCount = prev && now - prev.windowStart < 3_600_000 ? prev.count + 1 : 1;
    if (hourCount > 5) throw new HttpsError('resource-exhausted', 'Too many codes requested. Try again in an hour.');

    if (OTP_PROVIDER.value() === 'twilio') {
      await twilio('Verifications', { To: phone, Channel: 'whatsapp' });
      await ref.set({ provider: 'twilio', sentAt: now, windowStart: hourCount === 1 ? now : prev.windowStart, count: hourCount, attempts: 0 });
    } else {
      const code = String(crypto.randomInt(100000, 1000000));
      await sendWhatsAppCode(phone, code);
      await ref.set({
        provider: 'meta',
        hash: hashCode(phone, code),
        expiresAt: now + OTP_TTL_MS,
        attempts: 0,
        sentAt: now,
        windowStart: hourCount === 1 ? now : prev.windowStart,
        count: hourCount,
      });
    }
    return { phone, channel: 'whatsapp' };
  },
);

exports.verifyOtp = onCall(
  { region: REGION, secrets: [TWILIO_AUTH_TOKEN, OTP_PEPPER] },
  async (req) => {
    const phone = validatePhone(req.data.phone);
    const code = String(req.data.code || '');
    if (!/^\d{6}$/.test(code)) throw new HttpsError('invalid-argument', 'Enter the 6-digit code.');

    const ref = db.collection('otp').doc(phone);
    const otp = (await ref.get()).data();
    if (!otp) throw new HttpsError('not-found', 'Code expired. Please request a new one.');
    if (otp.attempts >= 5) throw new HttpsError('resource-exhausted', 'Too many wrong attempts. Request a new code.');

    let ok;
    if (otp.provider === 'twilio') {
      const r = await twilio('VerificationCheck', { To: phone, Code: code });
      ok = r.status === 'approved';
    } else {
      if (Date.now() > otp.expiresAt) throw new HttpsError('deadline-exceeded', 'Code expired. Please request a new one.');
      const a = Buffer.from(otp.hash, 'hex');
      const b = Buffer.from(hashCode(phone, code), 'hex');
      ok = a.length === b.length && crypto.timingSafeEqual(a, b);
    }
    if (!ok) {
      await ref.update({ attempts: FieldValue.increment(1) });
      throw new HttpsError('permission-denied', 'Incorrect code. Please check and try again.');
    }
    await ref.delete();

    let user;
    try {
      user = await admin.auth().getUserByPhoneNumber(phone);
    } catch {
      user = await admin.auth().createUser({ phoneNumber: phone });
    }
    await db.collection('users').doc(user.uid).set({ phone }, { merge: true });
    const token = await admin.auth().createCustomToken(user.uid);
    return { token };
  },
);

// ─────────────────────────────────────────────────────────────────────────────
// Translation
// ─────────────────────────────────────────────────────────────────────────────

/** Languages Google doesn't cover (or covers poorly) — translated with Claude. */
const AI_LANGS = {
  'ur-Latn': 'Roman Urdu (Urdu written in Latin letters, the way Pakistanis text, e.g. "Kal milte hain")',
  'hi-Latn': 'Roman Hindi / Hinglish (Hindi in Latin letters)',
  skr: 'Saraiki (Shahmukhi script)',
  hno: 'Hindko (Shahmukhi script)',
  brh: 'Brahui (Perso-Arabic script)',
  ks: 'Kashmiri (Perso-Arabic script)',
  scl: 'Shina (Perso-Arabic script)',
  bft: 'Balti (Perso-Arabic script)',
  khw: 'Khowar (Perso-Arabic script)',
  bsk: 'Burushaski (Perso-Arabic script)',
};

let _google;
const google = () => {
  if (!_google) {
    const { Translate } = require('@google-cloud/translate').v2;
    _google = new Translate();
  }
  return _google;
};

let _claude;
const claude = () => {
  if (!_claude) {
    const Anthropic = require('@anthropic-ai/sdk');
    _claude = new Anthropic({ apiKey: ANTHROPIC_API_KEY.value() });
  }
  return _claude;
};

const langName = (code) => AI_LANGS[code] || code;

async function translateWithClaude(text, from, to) {
  const response = await claude().beta.messages.create({
    model: 'claude-opus-5-5',
    max_tokens: 4000,
    output_config: { effort: 'low' },
    // If a safety classifier declines, the API retries on a fallback model.
    betas: ['server-side-fallback-2026-07-01'],
    fallbacks: 'default',
    system:
      'You translate chat messages between people in a messaging app. ' +
      'Reply with the translation only: no quotes, notes or explanations. ' +
      'Keep emojis, names, numbers and the casual tone of the original.',
    messages: [
      {
        role: 'user',
        content: `Translate from ${langName(from)} to ${langName(to)}:\n\n${text}`,
      },
    ],
  });
  if (response.stop_reason === 'refusal') return null;
  const out = response.content
    .filter((b) => b.type === 'text')
    .map((b) => b.text)
    .join('')
    .trim();
  return out || null;
}

async function translateWithGoogle(text, from, to) {
  const [out] = await google().translate(text, { from, to, format: 'text' });
  return out;
}

exports.translate = onCall({ region: REGION, secrets: [ANTHROPIC_API_KEY] }, async (req) => {
  if (!req.auth) throw new HttpsError('unauthenticated', 'Sign in first.');
  const text = String(req.data.text || '').trim();
  const from = String(req.data.from || '');
  const to = String(req.data.to || '');
  if (!text || !to) throw new HttpsError('invalid-argument', 'text and to are required');
  if (text.length > 5000) throw new HttpsError('invalid-argument', 'Text too long');
  if (from === to) return { text };

  const key = crypto.createHash('sha256').update(`${from}|${to}|${text}`).digest('hex');
  const cacheRef = db.collection('translations').doc(key);
  const cached = await cacheRef.get();
  if (cached.exists) return { text: cached.data().text, engine: cached.data().engine };

  const needsAi = AI_LANGS[from] || AI_LANGS[to];
  let out = null;
  let engine = needsAi ? 'claude' : 'google';
  try {
    out = needsAi ? await translateWithClaude(text, from, to) : await translateWithGoogle(text, from, to);
  } catch (e) {
    logger.warn(`${engine} translation failed ${from}->${to}`, e.message);
  }
  // Google doesn't know the pair? Try Claude (and vice versa).
  if (!out) {
    try {
      engine = needsAi ? 'google' : 'claude';
      out = needsAi ? await translateWithGoogle(text, from, to) : await translateWithClaude(text, from, to);
    } catch (e) {
      logger.error('Translation failed on both engines', e.message);
    }
  }
  if (!out) throw new HttpsError('unavailable', 'Translation is not available for this language right now.');
  await cacheRef.set({ text: out, engine, from, to, at: FieldValue.serverTimestamp() });
  return { text: out, engine };
});

exports.detectLanguage = onCall({ region: REGION }, async (req) => {
  if (!req.auth) throw new HttpsError('unauthenticated', 'Sign in first.');
  const text = String(req.data.text || '').slice(0, 1000);
  if (!text.trim()) return { lang: null };
  const [d] = await google().detect(text);
  const r = Array.isArray(d) ? d[0] : d;
  return { lang: r && r.confidence > 0.4 ? r.language : null };
});

// ─────────────────────────────────────────────────────────────────────────────
// Voice-note transcription (real audio stays; the text is shown under it)
// ─────────────────────────────────────────────────────────────────────────────

/** App language → Google Speech-to-Text locale. */
const STT = {
  ur: 'ur-PK', 'ur-Latn': 'ur-PK', 'pa-Arab': 'pa-Guru-IN', pa: 'pa-Guru-IN', sd: 'sd-IN', ps: 'ps-AF',
  bal: 'ur-PK', skr: 'ur-PK', hno: 'ur-PK', brh: 'ur-PK', ks: 'ur-PK', scl: 'ur-PK', bft: 'ur-PK',
  khw: 'ur-PK', bsk: 'ur-PK', en: 'en-US', ar: 'ar-SA', hi: 'hi-IN', 'hi-Latn': 'hi-IN', fa: 'fa-IR',
  'zh-CN': 'cmn-Hans-CN', 'zh-TW': 'cmn-Hant-TW', es: 'es-ES', fr: 'fr-FR', de: 'de-DE', ru: 'ru-RU',
  tr: 'tr-TR', pt: 'pt-BR', it: 'it-IT', ja: 'ja-JP', ko: 'ko-KR', bn: 'bn-BD', id: 'id-ID', ms: 'ms-MY',
};
const sttLocale = (lang) => STT[lang] || (lang ? `${lang.split('-')[0]}` : 'en-US');

/** Google STT locale → app language (Urdu-script transcript for Roman Urdu speakers). */
function appLang(locale) {
  const l = (locale || '').toLowerCase();
  if (l.startsWith('cmn-hans')) return 'zh-CN';
  if (l.startsWith('cmn-hant')) return 'zh-TW';
  if (l.startsWith('pa')) return 'pa';
  return l.split('-')[0] || null;
}

let _speech;
const speech = () => {
  if (!_speech) {
    const { SpeechClient } = require('@google-cloud/speech').v1;
    _speech = new SpeechClient();
  }
  return _speech;
};

exports.transcribeVoiceNote = onObjectFinalized(
  { region: REGION, memory: '512MiB', timeoutSeconds: 300 },
  async (event) => {
    const obj = event.data;
    const m = /^chats\/([^/]+)\/([^/]+)\.wav$/.exec(obj.name || '');
    if (!m) return;
    const [, chatId, messageId] = m;
    const msgRef = db.doc(`chats/${chatId}/messages/${messageId}`);
    const senderId = obj.metadata && obj.metadata.senderId;
    const sender = senderId ? (await db.doc(`users/${senderId}`).get()).data() : null;
    const primary = sttLocale(sender && sender.lang);
    const alternatives = ['en-US', 'ur-PK'].filter((x) => x !== primary);

    try {
      const [op] = await speech().longRunningRecognize({
        config: {
          encoding: 'LINEAR16',
          sampleRateHertz: 16000,
          audioChannelCount: 1,
          languageCode: primary,
          alternativeLanguageCodes: alternatives,
          enableAutomaticPunctuation: true,
        },
        audio: { uri: `gs://${obj.bucket}/${obj.name}` },
      });
      const [res] = await op.promise();
      const results = res.results || [];
      const transcript = results
        .map((r) => (r.alternatives && r.alternatives[0] ? r.alternatives[0].transcript : ''))
        .join(' ')
        .trim();
      const lang = appLang((results[0] && results[0].languageCode) || primary);
      // Wait for the message doc (the client writes it right after the upload).
      for (let i = 0; i < 10 && !(await msgRef.get()).exists; i++) await new Promise((r) => setTimeout(r, 1000));
      await msgRef.set(
        transcript
          ? { transcript, transcriptLang: lang, transcriptState: 'done' }
          : { transcriptState: 'failed' },
        { merge: true },
      );
    } catch (e) {
      logger.error('Transcription failed', e);
      await msgRef.set({ transcriptState: 'failed' }, { merge: true });
    }
  },
);

// ─────────────────────────────────────────────────────────────────────────────
// Push notifications
// ─────────────────────────────────────────────────────────────────────────────

exports.notifyNewMessage = onDocumentCreated({ region: REGION, document: 'chats/{chatId}/messages/{messageId}' }, async (event) => {
  const msg = event.data && event.data.data();
  if (!msg || msg.type === 'system') return;
  const chatId = event.params.chatId;
  const chat = (await db.doc(`chats/${chatId}`).get()).data();
  if (!chat) return;
  const sender = (await db.doc(`users/${msg.senderId}`).get()).data() || {};
  const body =
    msg.type === 'voice' ? '🎤 Voice message' :
    msg.type === 'image' ? `📷 ${msg.text || 'Photo'}` :
    msg.type === 'call' ? (msg.callVideo ? '📹 Video call' : '📞 Voice call') : msg.text;
  const title = chat.isGroup ? `${sender.name || 'Someone'} @ ${chat.name}` : sender.name || 'Zeechat';

  const recipients = (chat.members || []).filter((u) => u !== msg.senderId);
  await Promise.all(recipients.map(async (uid) => {
    const userRef = db.doc(`users/${uid}`);
    const tokens = ((await userRef.get()).data() || {}).fcmTokens || [];
    if (!tokens.length) return;
    const res = await admin.messaging().sendEachForMulticast({
      tokens,
      notification: { title, body: (body || '').slice(0, 180) },
      data: { chatId },
      android: { priority: 'high', notification: { channelId: 'messages', tag: chatId } },
    });
    const dead = tokens.filter((_, i) => {
      const err = res.responses[i].error;
      return err && ['messaging/registration-token-not-registered', 'messaging/invalid-registration-token'].includes(err.code);
    });
    if (dead.length) await userRef.update({ fcmTokens: FieldValue.arrayRemove(...dead) });
  }));
});

// ─────────────────────────────────────────────────────────────────────────────
// Status updates disappear after 24 hours
// ─────────────────────────────────────────────────────────────────────────────

exports.cleanupStatuses = onSchedule({ region: REGION, schedule: 'every 60 minutes' }, async () => {
  const cutoff = Timestamp.fromMillis(Date.now() - 24 * 3600 * 1000);
  const old = await db.collection('statuses').where('createdAt', '<', cutoff).limit(400).get();
  const batch = db.batch();
  old.docs.forEach((d) => batch.delete(d.ref));
  await batch.commit();
  await Promise.all(old.docs.map((d) =>
    admin.storage().bucket().file(`status/${d.data().ownerId}/${d.id}.jpg`).delete().catch(() => {}),
  ));
  logger.info(`Deleted ${old.size} expired statuses`);
});

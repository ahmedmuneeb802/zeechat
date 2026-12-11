import 'dart:math';

import '../../models/models.dart';

class DemoLine {
  final String text;
  final String lang;
  const DemoLine(this.text, this.lang);
}

class _P {
  final String text;
  final String lang;
  final String en;
  final String romanUrdu;
  final String urdu;
  const _P(this.text, this.lang, this.en, this.romanUrdu, this.urdu);
}

class DemoSeed {
  final Chat chat;
  final List<Message> messages;
  DemoSeed(this.chat, this.messages);
}

/// Sample people, chats and ready-made translations for demo mode.
///
/// Translations here let demo mode show Pashto, Sindhi, Punjabi, Balochi and
/// Roman Urdu translation without the server. With Firebase configured, all
/// translation goes through the server instead.
class DemoData {
  static const users = <AppUser>[
    AppUser(uid: 'u_alexei', phone: '+79161234567', name: 'Alexei Petrov', lang: 'ru', about: 'Kotlin & coffee ☕', online: true),
    AppUser(uid: 'u_ayesha', phone: '+923001234567', name: 'Ayesha Khan', lang: 'ur-Latn', about: 'BSCS · FAST 💻', online: true),
    AppUser(uid: 'u_gulalai', phone: '+923331234567', name: 'Gulalai Afridi', lang: 'ps', about: 'Peshawar 🌸'),
    AppUser(uid: 'u_sanam', phone: '+923451234567', name: 'Sanam Memon', lang: 'sd', about: 'Hyderabad, Sindh', online: true),
    AppUser(uid: 'u_bilal', phone: '+923211234567', name: 'Bilal Chaudhry', lang: 'pa-Arab', about: 'Lahore Qalandars fan 🏏'),
    AppUser(uid: 'u_mehran', phone: '+923121234567', name: 'Mehran Baloch', lang: 'bal', about: 'Gwadar 🌊'),
    AppUser(uid: 'u_sofia', phone: '+34612345678', name: 'Sofía García', lang: 'es', about: 'Exchange student in Lahore'),
    AppUser(uid: 'u_yuki', phone: '+819012345678', name: 'Yuki Tanaka', lang: 'ja', about: 'Flutter dev from Osaka'),
  ];

  static const _phrases = <_P>[
    // Russian
    _P('Привет! Ты завтра свободен? Давай встретимся в кафе после пар.', 'ru',
        "Hi! Are you free tomorrow? Let's meet at the café after classes.",
        'Salam! Kya tum kal free ho? Classes ke baad cafe mein milte hain.',
        'سلام! کیا تم کل فارغ ہو؟ کلاسز کے بعد کیفے میں ملتے ہیں۔'),
    _P('Отлично, договорились!', 'ru', "Great, it's a deal!", 'Zabardast, pakka!', 'زبردست، پکا!'),
    _P('Я немного опоздаю, извини.', 'ru', "I'll be a little late, sorry.", 'Main thora late ho jaunga, sorry.',
        'میں تھوڑا دیر سے آؤں گا، معذرت۔'),
    _P('Как прошёл твой день?', 'ru', 'How was your day?', 'Tumhara din kaisa guzra?', 'تمہارا دن کیسا گزرا؟'),
    _P('Хорошего дня всем! ☀️', 'ru', 'Have a nice day, everyone! ☀️', 'Sab ka din acha guzre! ☀️', 'سب کا دن اچھا گزرے! ☀️'),
    // Roman Urdu
    _P('Kal university aa rahe ho? Assignment submit karna hai.', 'ur-Latn',
        'Are you coming to university tomorrow? I need to submit the assignment.', '',
        'کل یونیورسٹی آ رہے ہو؟ اسائنمنٹ جمع کروانی ہے۔'),
    _P('Haan, InshaAllah 9 baje tak.', 'ur-Latn', "Yes, God willing, by 9 o'clock.", '', 'ہاں، ان شاء اللہ 9 بجے تک۔'),
    _P('Acha theek hai, phir milte hain!', 'ur-Latn', 'Okay, see you then!', '', 'اچھا ٹھیک ہے، پھر ملتے ہیں!'),
    _P('Haha sahi keh rahe ho 😂', 'ur-Latn', "Haha, you're right 😂", '', 'ہاہا صحیح کہہ رہے ہو 😂'),
    _P('Main thori der mein call karti hun.', 'ur-Latn', "I'll call you in a little while.", '',
        'میں تھوڑی دیر میں کال کرتی ہوں۔'),
    _P('Guys kal presentation hai, sab ready ho?', 'ur-Latn',
        'Guys, the presentation is tomorrow, is everyone ready?', '', 'دوستو، کل پریزنٹیشن ہے، سب تیار ہو؟'),
    // Pashto
    _P('سلام! ته څنګه یې؟', 'ps', 'Hello! How are you?', 'Salam! Tum kaise ho?', 'سلام! تم کیسے ہو؟'),
    _P('زه به سبا پوهنتون ته راشم.', 'ps', 'I will come to the university tomorrow.', 'Main kal university aaungi.',
        'میں کل یونیورسٹی آؤں گی۔'),
    _P('ډېره مننه!', 'ps', 'Thank you very much!', 'Bohat shukriya!', 'بہت شکریہ!'),
    _P('ژوند ښکلی دی 🌸', 'ps', 'Life is beautiful 🌸', 'Zindagi khoobsurat hai 🌸', 'زندگی خوبصورت ہے 🌸'),
    // Sindhi
    _P('توهان ڪيئن آهيو؟', 'sd', 'How are you?', 'Aap kaise hain?', 'آپ کیسے ہیں؟'),
    _P('اسان جو پروجيڪٽ لڳ ڀڳ تيار آهي.', 'sd', 'Our project is almost ready.', 'Hamara project taqreeban tayyar hai.',
        'ہمارا پروجیکٹ تقریباً تیار ہے۔'),
    _P('مان سڀاڻي اچي ويندس.', 'sd', 'I will come tomorrow.', 'Main kal aa jaunga.', 'میں کل آ جاؤں گا۔'),
    // Punjabi (Shahmukhi)
    _P('کی حال اے؟', 'pa-Arab', 'How are you doing?', 'Kya haal hai?', 'کیا حال ہے؟'),
    _P('میں ہُنے آندا واں۔', 'pa-Arab', "I'm coming right now.", 'Main abhi aata hun.', 'میں ابھی آتا ہوں۔'),
    _P('بہت ودھیا!', 'pa-Arab', 'Excellent!', 'Bohat zabardast!', 'بہت زبردست!'),
    // Balochi
    _P('سلام، تو چۆنے؟', 'bal', 'Hello, how are you?', 'Salam, tum kaise ho?', 'سلام، تم کیسے ہو؟'),
    _P('منی نام مہران اِنت.', 'bal', 'My name is Mehran.', 'Mera naam Mehran hai.', 'میرا نام مہران ہے۔'),
    // Spanish
    _P('¡Hola! Te mando un audio porque estoy caminando. Lahore es increíble, la comida es deliciosa.', 'es',
        "Hi! I'm sending you a voice note because I'm walking. Lahore is amazing, the food is delicious.",
        'Hello! Main tumhe voice note bhej rahi hun kyunke main chal rahi hun. Lahore kamaal ka hai, khana bohat mazedar hai.',
        'ہیلو! میں تمہیں وائس نوٹ بھیج رہی ہوں کیونکہ میں چل رہی ہوں۔ لاہور کمال کا ہے، کھانا بہت مزیدار ہے۔'),
    _P('¡Qué buena idea!', 'es', 'What a great idea!', 'Kya zabardast idea hai!', 'کیا زبردست آئیڈیا ہے!'),
    _P('Nos vemos pronto.', 'es', 'See you soon.', 'Jald milte hain.', 'جلد ملتے ہیں۔'),
    _P('¡Saludos desde Lahore! 🇵🇰', 'es', 'Greetings from Lahore! 🇵🇰', 'Lahore se salam! 🇵🇰', 'لاہور سے سلام! 🇵🇰'),
    // Japanese
    _P('こんにちは！元気ですか？', 'ja', 'Hello! How are you?', 'Hello! Aap kaise hain?', 'ہیلو! آپ کیسے ہیں؟'),
    _P('ありがとう！', 'ja', 'Thank you!', 'Shukriya!', 'شکریہ!'),
    _P('また明日ね。', 'ja', 'See you tomorrow.', 'Kal milte hain.', 'کل ملتے ہیں۔'),
    // English
    _P("Yes! Let's meet at 10 am in the lab.", 'en', '', 'Haan! Subah 10 baje lab mein milte hain.',
        'ہاں! صبح 10 بجے لیب میں ملتے ہیں۔'),
    _P('Hey! Did you finish the database part?', 'en', '', 'Hey! Database wala hissa khatam kar liya?',
        'ہیلو! ڈیٹا بیس والا حصہ ختم کر لیا؟'),
  ];

  /// text -> {targetLang: translation}
  static final Map<String, Map<String, String>> translations = {
    for (final p in _phrases)
      p.text: {
        if (p.en.isNotEmpty) 'en': p.en,
        if (p.romanUrdu.isNotEmpty) 'ur-Latn': p.romanUrdu,
        if (p.urdu.isNotEmpty) 'ur': p.urdu,
      },
  };

  static String? langOf(String text) {
    for (final p in _phrases) {
      if (p.text == text) return p.lang;
    }
    return null;
  }

  static const _replies = <String, List<String>>{
    'u_alexei': ['Отлично, договорились!', 'Я немного опоздаю, извини.', 'Как прошёл твой день?'],
    'u_ayesha': ['Acha theek hai, phir milte hain!', 'Haha sahi keh rahe ho 😂', 'Main thori der mein call karti hun.'],
    'u_gulalai': ['سلام! ته څنګه یې؟', 'ډېره مننه!', 'زه به سبا پوهنتون ته راشم.'],
    'u_sanam': ['توهان ڪيئن آهيو؟', 'مان سڀاڻي اچي ويندس.', 'اسان جو پروجيڪٽ لڳ ڀڳ تيار آهي.'],
    'u_bilal': ['کی حال اے؟', 'میں ہُنے آندا واں۔', 'بہت ودھیا!'],
    'u_mehran': ['سلام، تو چۆنے؟', 'منی نام مہران اِنت.'],
    'u_sofia': ['¡Qué buena idea!', 'Nos vemos pronto.'],
    'u_yuki': ['ありがとう！', 'また明日ね。'],
  };

  static DemoLine? replyFor(String uid, Random r) {
    final list = _replies[uid];
    if (list == null) return null;
    final t = list[r.nextInt(list.length)];
    return DemoLine(t, langOf(t) ?? 'en');
  }

  static String _direct(String me, String other) => ([me, other]..sort()).join('_');

  static List<DemoSeed> chats(String me, DateTime now) {
    var n = 0;
    Message m(String chat, String from, String text, Duration ago,
        {String? lang, MsgType type = MsgType.text, List<String> readBy = const []}) {
      n++;
      return Message(
        id: 'seed$n',
        chatId: chat,
        senderId: from,
        type: type,
        text: text,
        lang: lang ?? langOf(text) ?? 'en',
        createdAt: now.subtract(ago),
        deliveredTo: [me, from],
        readBy: from == me ? readBy : [me, from],
      );
    }

    final alexei = _direct(me, 'u_alexei');
    final ayesha = _direct(me, 'u_ayesha');
    final mehran = _direct(me, 'u_mehran');
    final sofia = _direct(me, 'u_sofia');
    final yuki = _direct(me, 'u_yuki');
    const group = 'g_bscs';

    return [
      DemoSeed(
        Chat(id: alexei, isGroup: false, members: [me, 'u_alexei'], lastAt: now, unread: {me: 1}),
        [
          m(alexei, 'u_alexei', 'Hey! Did you finish the database part?', const Duration(days: 1, hours: 3)),
          m(alexei, me, 'Almost! Just testing the login screen now.', const Duration(days: 1, hours: 2),
              readBy: [me, 'u_alexei']),
          m(alexei, 'u_alexei', "Nice, send me the APK when it's ready 👍", const Duration(days: 1, hours: 2)),
          m(alexei, me, 'Sure, tonight.', const Duration(days: 1, hours: 1), readBy: [me, 'u_alexei']),
          m(alexei, 'u_alexei', 'Привет! Ты завтра свободен? Давай встретимся в кафе после пар.',
              const Duration(minutes: 9)),
        ],
      ),
      DemoSeed(
        Chat(id: group, isGroup: true, name: 'BSCS Project Team 🚀', members: [me, 'u_ayesha', 'u_gulalai', 'u_sanam', 'u_bilal'], admins: [me], lastAt: now, unread: {me: 3}),
        [
          Message(id: 'seedg0', chatId: group, senderId: me, type: MsgType.system, text: 'created group "BSCS Project Team 🚀"', createdAt: now.subtract(const Duration(days: 4))),
          m(group, 'u_ayesha', 'Guys kal presentation hai, sab ready ho?', const Duration(hours: 3)),
          m(group, me, "Yes! Let's meet at 10 am in the lab.", const Duration(hours: 2, minutes: 50),
              readBy: [me, 'u_ayesha', 'u_sanam']),
          m(group, 'u_sanam', 'اسان جو پروجيڪٽ لڳ ڀڳ تيار آهي.', const Duration(hours: 2, minutes: 40)),
          m(group, 'u_gulalai', 'زه به سبا پوهنتون ته راشم.', const Duration(hours: 2, minutes: 30)),
          m(group, 'u_bilal', 'بہت ودھیا!', const Duration(minutes: 25)),
        ],
      ),
      DemoSeed(
        Chat(id: ayesha, isGroup: false, members: [me, 'u_ayesha'], lastAt: now),
        [
          m(ayesha, 'u_ayesha', 'Kal university aa rahe ho? Assignment submit karna hai.', const Duration(hours: 5)),
          m(ayesha, me, 'Haan, InshaAllah 9 baje tak.', const Duration(hours: 4, minutes: 55), readBy: [me, 'u_ayesha']),
          m(ayesha, 'u_ayesha', 'Acha theek hai, phir milte hain!', const Duration(hours: 4, minutes: 50)),
        ],
      ),
      DemoSeed(
        Chat(id: mehran, isGroup: false, members: [me, 'u_mehran'], lastAt: now, unread: {me: 1}),
        [m(mehran, 'u_mehran', 'سلام، تو چۆنے؟', const Duration(hours: 1))],
      ),
      DemoSeed(
        Chat(id: sofia, isGroup: false, members: [me, 'u_sofia'], lastAt: now),
        [
          m(sofia, me, 'Hola Sofía! How was Lahore?', const Duration(days: 2, hours: 1), readBy: [me, 'u_sofia']),
          Message(
            id: 'seedvoice',
            chatId: sofia,
            senderId: 'u_sofia',
            type: MsgType.voice,
            durationMs: 9000,
            transcript: '¡Hola! Te mando un audio porque estoy caminando. Lahore es increíble, la comida es deliciosa.',
            transcriptLang: 'es',
            transcriptState: TranscriptState.done,
            createdAt: now.subtract(const Duration(days: 2)),
            deliveredTo: [me, 'u_sofia'],
            readBy: [me, 'u_sofia'],
          ),
        ],
      ),
      DemoSeed(
        Chat(id: yuki, isGroup: false, members: [me, 'u_yuki'], lastAt: now),
        [
          m(yuki, 'u_yuki', 'こんにちは！元気ですか？', const Duration(days: 3, hours: 2)),
          m(yuki, me, "Hi Yuki! I'm good, thanks 😊", const Duration(days: 3, hours: 1), readBy: [me, 'u_yuki']),
        ],
      ),
    ];
  }

  static List<StatusItem> statuses(DateTime now) => [
        StatusItem(id: 'st1', ownerId: 'u_alexei', kind: StatusKind.text, text: 'Хорошего дня всем! ☀️', lang: 'ru', background: 0xFF7C5CFF, createdAt: now.subtract(const Duration(hours: 2))),
        StatusItem(id: 'st2', ownerId: 'u_gulalai', kind: StatusKind.text, text: 'ژوند ښکلی دی 🌸', lang: 'ps', background: 0xFFFF5C93, createdAt: now.subtract(const Duration(hours: 5))),
        StatusItem(id: 'st3', ownerId: 'u_sofia', kind: StatusKind.text, text: '¡Saludos desde Lahore! 🇵🇰', lang: 'es', background: 0xFF0EA5E9, createdAt: now.subtract(const Duration(hours: 9))),
      ];

  static List<CallSession> callHistory(String me, DateTime now) => [
        CallSession(id: 'c1', callerId: 'u_alexei', calleeId: me, video: true, state: CallState.missed, createdAt: now.subtract(const Duration(hours: 1))),
        CallSession(id: 'c2', callerId: me, calleeId: 'u_ayesha', video: false, state: CallState.ended, createdAt: now.subtract(const Duration(days: 1)), startedAt: now.subtract(const Duration(days: 1)), endedAt: now.subtract(const Duration(days: 1)).add(const Duration(minutes: 5, seconds: 12))),
        CallSession(id: 'c3', callerId: 'u_sofia', calleeId: me, video: true, state: CallState.ended, createdAt: now.subtract(const Duration(days: 2)), startedAt: now.subtract(const Duration(days: 2)), endedAt: now.subtract(const Duration(days: 2)).add(const Duration(minutes: 12, seconds: 40))),
      ];
}

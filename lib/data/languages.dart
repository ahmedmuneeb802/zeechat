import 'package:google_mlkit_translation/google_mlkit_translation.dart';

/// Which engine can translate a language.
///
/// * [cloud]: Google Cloud Translation (via the Zeechat server).
/// * [ai]: languages Google does not cover well (Saraiki, Hindko, Brahui,
///   Roman Urdu…). The server sends these to an LLM.
enum Engine { cloud, ai }

class AppLanguage {
  /// BCP-47 code used everywhere in the app and by the server.
  final String code;
  final String name;
  final String nativeName;
  final String flag;

  /// Locale for speech recognition (device STT and Google Speech-to-Text).
  final String speechLocale;
  final bool rtl;

  /// ML Kit code if the language can be translated fully offline.
  final String? offlineCode;
  final Engine engine;

  /// True for Pakistani regional languages (shown first in pickers).
  final bool pakistani;

  const AppLanguage(
    this.code,
    this.name,
    this.nativeName,
    this.flag,
    this.speechLocale, {
    this.rtl = false,
    this.offlineCode,
    this.engine = Engine.cloud,
    this.pakistani = false,
  });

  bool get offline => offlineCode != null;

  TranslateLanguage? get mlKit =>
      offlineCode == null ? null : BCP47Code.fromRawValue(offlineCode!);

  /// Romanized variants are written in Latin script.
  bool get roman => code.endsWith('-Latn');
}

class Languages {
  static const _defs = <AppLanguage>[
    // ── Pakistan ──────────────────────────────────────────────────────────
    AppLanguage('ur', 'Urdu', 'اردو', '🇵🇰', 'ur-PK', rtl: true, offlineCode: 'ur', pakistani: true),
    AppLanguage('ur-Latn', 'Roman Urdu', 'Urdu in English letters', '🇵🇰', 'ur-PK', engine: Engine.ai, pakistani: true),
    AppLanguage('ps-Latn', 'Roman Pashto', 'Pashto in English letters', '🇵🇰', 'ps-AF', engine: Engine.ai, pakistani: true),
    AppLanguage('sd-Latn', 'Roman Sindhi', 'Sindhi in English letters', '🇵🇰', 'sd-IN', engine: Engine.ai, pakistani: true),
    AppLanguage('pa-Latn', 'Roman Punjabi', 'Punjabi in English letters', '🇵🇰', 'pa-IN', engine: Engine.ai, pakistani: true),
    AppLanguage('bal-Latn', 'Roman Balochi', 'Balochi in English letters', '🇵🇰', 'ur-PK', engine: Engine.ai, pakistani: true),
    AppLanguage('pa-Arab', 'Punjabi (Shahmukhi)', 'پنجابی', '🇵🇰', 'pa-IN', rtl: true, pakistani: true),
    AppLanguage('sd', 'Sindhi', 'سنڌي', '🇵🇰', 'sd-IN', rtl: true, pakistani: true),
    AppLanguage('ps', 'Pashto', 'پښتو', '🇵🇰', 'ps-AF', rtl: true, pakistani: true),
    AppLanguage('bal', 'Balochi', 'بلوچی', '🇵🇰', 'ur-PK', rtl: true, pakistani: true),
    AppLanguage('skr', 'Saraiki', 'سرائیکی', '🇵🇰', 'ur-PK', rtl: true, engine: Engine.ai, pakistani: true),
    AppLanguage('hno', 'Hindko', 'ہندکو', '🇵🇰', 'ur-PK', rtl: true, engine: Engine.ai, pakistani: true),
    AppLanguage('brh', 'Brahui', 'براہوئی', '🇵🇰', 'ur-PK', rtl: true, engine: Engine.ai, pakistani: true),
    AppLanguage('ks', 'Kashmiri', 'کٲشُر', '🇵🇰', 'ur-PK', rtl: true, engine: Engine.ai, pakistani: true),
    AppLanguage('scl', 'Shina', 'ݜݨیاٗ', '🇵🇰', 'ur-PK', rtl: true, engine: Engine.ai, pakistani: true),
    AppLanguage('bft', 'Balti', 'بلتی', '🇵🇰', 'ur-PK', rtl: true, engine: Engine.ai, pakistani: true),
    AppLanguage('khw', 'Khowar', 'کھوار', '🇵🇰', 'ur-PK', rtl: true, engine: Engine.ai, pakistani: true),
    AppLanguage('bsk', 'Burushaski', 'بروشسکی', '🇵🇰', 'ur-PK', rtl: true, engine: Engine.ai, pakistani: true),
    AppLanguage('pa', 'Punjabi (Gurmukhi)', 'ਪੰਜਾਬੀ', '🇮🇳', 'pa-IN'),
    // ── World ─────────────────────────────────────────────────────────────
    AppLanguage('en', 'English', 'English', '🇬🇧', 'en-US', offlineCode: 'en'),
    AppLanguage('ar', 'Arabic', 'العربية', '🇸🇦', 'ar-SA', rtl: true, offlineCode: 'ar'),
    AppLanguage('hi', 'Hindi', 'हिन्दी', '🇮🇳', 'hi-IN', offlineCode: 'hi'),
    AppLanguage('hi-Latn', 'Roman Hindi', 'Hinglish', '🇮🇳', 'hi-IN', engine: Engine.ai),
    AppLanguage('fa', 'Persian', 'فارسی', '🇮🇷', 'fa-IR', rtl: true, offlineCode: 'fa'),
    AppLanguage('zh-CN', 'Chinese (Simplified)', '简体中文', '🇨🇳', 'zh-CN', offlineCode: 'zh'),
    AppLanguage('zh-TW', 'Chinese (Traditional)', '繁體中文', '🇹🇼', 'zh-TW'),
    AppLanguage('es', 'Spanish', 'Español', '🇪🇸', 'es-ES', offlineCode: 'es'),
    AppLanguage('fr', 'French', 'Français', '🇫🇷', 'fr-FR', offlineCode: 'fr'),
    AppLanguage('de', 'German', 'Deutsch', '🇩🇪', 'de-DE', offlineCode: 'de'),
    AppLanguage('ru', 'Russian', 'Русский', '🇷🇺', 'ru-RU', offlineCode: 'ru'),
    AppLanguage('tr', 'Turkish', 'Türkçe', '🇹🇷', 'tr-TR', offlineCode: 'tr'),
    AppLanguage('pt', 'Portuguese', 'Português', '🇧🇷', 'pt-BR', offlineCode: 'pt'),
    AppLanguage('it', 'Italian', 'Italiano', '🇮🇹', 'it-IT', offlineCode: 'it'),
    AppLanguage('ja', 'Japanese', '日本語', '🇯🇵', 'ja-JP', offlineCode: 'ja'),
    AppLanguage('ko', 'Korean', '한국어', '🇰🇷', 'ko-KR', offlineCode: 'ko'),
    AppLanguage('bn', 'Bengali', 'বাংলা', '🇧🇩', 'bn-BD', offlineCode: 'bn'),
    AppLanguage('id', 'Indonesian', 'Bahasa Indonesia', '🇮🇩', 'id-ID', offlineCode: 'id'),
    AppLanguage('ms', 'Malay', 'Bahasa Melayu', '🇲🇾', 'ms-MY', offlineCode: 'ms'),
    AppLanguage('th', 'Thai', 'ไทย', '🇹🇭', 'th-TH', offlineCode: 'th'),
    AppLanguage('vi', 'Vietnamese', 'Tiếng Việt', '🇻🇳', 'vi-VN', offlineCode: 'vi'),
    AppLanguage('nl', 'Dutch', 'Nederlands', '🇳🇱', 'nl-NL', offlineCode: 'nl'),
    AppLanguage('pl', 'Polish', 'Polski', '🇵🇱', 'pl-PL', offlineCode: 'pl'),
    AppLanguage('uk', 'Ukrainian', 'Українська', '🇺🇦', 'uk-UA', offlineCode: 'uk'),
    AppLanguage('sw', 'Swahili', 'Kiswahili', '🇰🇪', 'sw-KE', offlineCode: 'sw'),
    AppLanguage('ta', 'Tamil', 'தமிழ்', '🇮🇳', 'ta-IN', offlineCode: 'ta'),
    AppLanguage('te', 'Telugu', 'తెలుగు', '🇮🇳', 'te-IN', offlineCode: 'te'),
    AppLanguage('mr', 'Marathi', 'मराठी', '🇮🇳', 'mr-IN', offlineCode: 'mr'),
    AppLanguage('gu', 'Gujarati', 'ગુજરાતી', '🇮🇳', 'gu-IN', offlineCode: 'gu'),
    AppLanguage('kn', 'Kannada', 'ಕನ್ನಡ', '🇮🇳', 'kn-IN', offlineCode: 'kn'),
    AppLanguage('ml', 'Malayalam', 'മലയാളം', '🇮🇳', 'ml-IN'),
    AppLanguage('ne', 'Nepali', 'नेपाली', '🇳🇵', 'ne-NP'),
    AppLanguage('si', 'Sinhala', 'සිංහල', '🇱🇰', 'si-LK'),
    AppLanguage('he', 'Hebrew', 'עברית', '🇮🇱', 'he-IL', rtl: true, offlineCode: 'he'),
    AppLanguage('el', 'Greek', 'Ελληνικά', '🇬🇷', 'el-GR', offlineCode: 'el'),
    AppLanguage('sv', 'Swedish', 'Svenska', '🇸🇪', 'sv-SE', offlineCode: 'sv'),
    AppLanguage('no', 'Norwegian', 'Norsk', '🇳🇴', 'nb-NO', offlineCode: 'no'),
    AppLanguage('da', 'Danish', 'Dansk', '🇩🇰', 'da-DK', offlineCode: 'da'),
    AppLanguage('fi', 'Finnish', 'Suomi', '🇫🇮', 'fi-FI', offlineCode: 'fi'),
    AppLanguage('cs', 'Czech', 'Čeština', '🇨🇿', 'cs-CZ', offlineCode: 'cs'),
    AppLanguage('sk', 'Slovak', 'Slovenčina', '🇸🇰', 'sk-SK', offlineCode: 'sk'),
    AppLanguage('hu', 'Hungarian', 'Magyar', '🇭🇺', 'hu-HU', offlineCode: 'hu'),
    AppLanguage('ro', 'Romanian', 'Română', '🇷🇴', 'ro-RO', offlineCode: 'ro'),
    AppLanguage('bg', 'Bulgarian', 'Български', '🇧🇬', 'bg-BG', offlineCode: 'bg'),
    AppLanguage('hr', 'Croatian', 'Hrvatski', '🇭🇷', 'hr-HR', offlineCode: 'hr'),
    AppLanguage('sr', 'Serbian', 'Српски', '🇷🇸', 'sr-RS'),
    AppLanguage('bs', 'Bosnian', 'Bosanski', '🇧🇦', 'bs-BA'),
    AppLanguage('sl', 'Slovenian', 'Slovenščina', '🇸🇮', 'sl-SI', offlineCode: 'sl'),
    AppLanguage('mk', 'Macedonian', 'Македонски', '🇲🇰', 'mk-MK', offlineCode: 'mk'),
    AppLanguage('sq', 'Albanian', 'Shqip', '🇦🇱', 'sq-AL', offlineCode: 'sq'),
    AppLanguage('lt', 'Lithuanian', 'Lietuvių', '🇱🇹', 'lt-LT', offlineCode: 'lt'),
    AppLanguage('lv', 'Latvian', 'Latviešu', '🇱🇻', 'lv-LV', offlineCode: 'lv'),
    AppLanguage('et', 'Estonian', 'Eesti', '🇪🇪', 'et-EE', offlineCode: 'et'),
    AppLanguage('be', 'Belarusian', 'Беларуская', '🇧🇾', 'be-BY', offlineCode: 'be'),
    AppLanguage('ka', 'Georgian', 'ქართული', '🇬🇪', 'ka-GE', offlineCode: 'ka'),
    AppLanguage('hy', 'Armenian', 'Հայերեն', '🇦🇲', 'hy-AM'),
    AppLanguage('az', 'Azerbaijani', 'Azərbaycan', '🇦🇿', 'az-AZ'),
    AppLanguage('kk', 'Kazakh', 'Қазақ', '🇰🇿', 'kk-KZ'),
    AppLanguage('uz', 'Uzbek', 'Oʻzbek', '🇺🇿', 'uz-UZ'),
    AppLanguage('ky', 'Kyrgyz', 'Кыргызча', '🇰🇬', 'ky-KG'),
    AppLanguage('tg', 'Tajik', 'Тоҷикӣ', '🇹🇯', 'tg-TJ'),
    AppLanguage('tk', 'Turkmen', 'Türkmen', '🇹🇲', 'tk-TM'),
    AppLanguage('mn', 'Mongolian', 'Монгол', '🇲🇳', 'mn-MN'),
    AppLanguage('ug', 'Uyghur', 'ئۇيغۇرچە', '🌐', 'ug-CN', rtl: true),
    AppLanguage('ckb', 'Kurdish (Sorani)', 'کوردی', '🌐', 'ckb-IQ', rtl: true),
    AppLanguage('ku', 'Kurdish (Kurmanji)', 'Kurdî', '🌐', 'ku-TR'),
    AppLanguage('dv', 'Dhivehi', 'ދިވެހި', '🇲🇻', 'dv-MV', rtl: true),
    AppLanguage('yi', 'Yiddish', 'ייִדיש', '🌐', 'yi', rtl: true),
    AppLanguage('my', 'Burmese', 'မြန်မာ', '🇲🇲', 'my-MM'),
    AppLanguage('km', 'Khmer', 'ខ្មែរ', '🇰🇭', 'km-KH'),
    AppLanguage('lo', 'Lao', 'ລາວ', '🇱🇦', 'lo-LA'),
    AppLanguage('fil', 'Filipino', 'Filipino', '🇵🇭', 'fil-PH', offlineCode: 'tl'),
    AppLanguage('ceb', 'Cebuano', 'Cebuano', '🇵🇭', 'fil-PH'),
    AppLanguage('jv', 'Javanese', 'Basa Jawa', '🇮🇩', 'jv-ID'),
    AppLanguage('su', 'Sundanese', 'Basa Sunda', '🇮🇩', 'su-ID'),
    AppLanguage('as', 'Assamese', 'অসমীয়া', '🇮🇳', 'as-IN'),
    AppLanguage('or', 'Odia', 'ଓଡ଼ିଆ', '🇮🇳', 'or-IN'),
    AppLanguage('bho', 'Bhojpuri', 'भोजपुरी', '🇮🇳', 'hi-IN'),
    AppLanguage('mai', 'Maithili', 'मैथिली', '🇮🇳', 'hi-IN'),
    AppLanguage('sa', 'Sanskrit', 'संस्कृतम्', '🇮🇳', 'hi-IN'),
    AppLanguage('am', 'Amharic', 'አማርኛ', '🇪🇹', 'am-ET'),
    AppLanguage('ti', 'Tigrinya', 'ትግርኛ', '🇪🇷', 'ti-ET'),
    AppLanguage('om', 'Oromo', 'Afaan Oromoo', '🇪🇹', 'om-ET'),
    AppLanguage('so', 'Somali', 'Soomaali', '🇸🇴', 'so-SO'),
    AppLanguage('ha', 'Hausa', 'Hausa', '🇳🇬', 'ha-NG'),
    AppLanguage('yo', 'Yoruba', 'Yorùbá', '🇳🇬', 'yo-NG'),
    AppLanguage('ig', 'Igbo', 'Igbo', '🇳🇬', 'ig-NG'),
    AppLanguage('zu', 'Zulu', 'isiZulu', '🇿🇦', 'zu-ZA'),
    AppLanguage('xh', 'Xhosa', 'isiXhosa', '🇿🇦', 'xh-ZA'),
    AppLanguage('af', 'Afrikaans', 'Afrikaans', '🇿🇦', 'af-ZA', offlineCode: 'af'),
    AppLanguage('st', 'Sesotho', 'Sesotho', '🇱🇸', 'st-ZA'),
    AppLanguage('sn', 'Shona', 'chiShona', '🇿🇼', 'sn-ZW'),
    AppLanguage('ny', 'Chichewa', 'Chichewa', '🇲🇼', 'ny-MW'),
    AppLanguage('rw', 'Kinyarwanda', 'Ikinyarwanda', '🇷🇼', 'rw-RW'),
    AppLanguage('lg', 'Luganda', 'Luganda', '🇺🇬', 'lg-UG'),
    AppLanguage('ln', 'Lingala', 'Lingála', '🇨🇩', 'ln-CD'),
    AppLanguage('mg', 'Malagasy', 'Malagasy', '🇲🇬', 'mg-MG'),
    AppLanguage('ak', 'Twi', 'Twi', '🇬🇭', 'ak-GH'),
    AppLanguage('ee', 'Ewe', 'Eʋegbe', '🇬🇭', 'ee-GH'),
    AppLanguage('ht', 'Haitian Creole', 'Kreyòl', '🇭🇹', 'ht-HT', offlineCode: 'ht'),
    AppLanguage('qu', 'Quechua', 'Runa Simi', '🇵🇪', 'qu-PE'),
    AppLanguage('gn', 'Guarani', 'Avañeẽ', '🇵🇾', 'gn-PY'),
    AppLanguage('ay', 'Aymara', 'Aymar', '🇧🇴', 'ay-BO'),
    AppLanguage('haw', 'Hawaiian', 'ʻŌlelo Hawaiʻi', '🌐', 'haw-US'),
    AppLanguage('mi', 'Maori', 'Te Reo Māori', '🇳🇿', 'mi-NZ'),
    AppLanguage('sm', 'Samoan', 'Gagana Sāmoa', '🇼🇸', 'sm-WS'),
    AppLanguage('ca', 'Catalan', 'Català', '🌐', 'ca-ES', offlineCode: 'ca'),
    AppLanguage('eu', 'Basque', 'Euskara', '🌐', 'eu-ES'),
    AppLanguage('gl', 'Galician', 'Galego', '🌐', 'gl-ES', offlineCode: 'gl'),
    AppLanguage('cy', 'Welsh', 'Cymraeg', '🏴', 'cy-GB', offlineCode: 'cy'),
    AppLanguage('ga', 'Irish', 'Gaeilge', '🇮🇪', 'ga-IE', offlineCode: 'ga'),
    AppLanguage('gd', 'Scots Gaelic', 'Gàidhlig', '🌐', 'gd-GB'),
    AppLanguage('is', 'Icelandic', 'Íslenska', '🇮🇸', 'is-IS', offlineCode: 'is'),
    AppLanguage('mt', 'Maltese', 'Malti', '🇲🇹', 'mt-MT', offlineCode: 'mt'),
    AppLanguage('lb', 'Luxembourgish', 'Lëtzebuergesch', '🇱🇺', 'lb-LU'),
    AppLanguage('fy', 'Frisian', 'Frysk', '🌐', 'fy-NL'),
    AppLanguage('co', 'Corsican', 'Corsu', '🌐', 'co-FR'),
    AppLanguage('eo', 'Esperanto', 'Esperanto', '🌐', 'eo', offlineCode: 'eo'),
    AppLanguage('la', 'Latin', 'Latina', '🌐', 'la'),
    AppLanguage('tt', 'Tatar', 'Татар', '🌐', 'tt-RU'),
    AppLanguage('hmn', 'Hmong', 'Hmoob', '🌐', 'hmn'),
  ];

  static final List<AppLanguage> all = List.unmodifiable(_defs);
  static final Map<String, AppLanguage> _byCode = {for (final l in _defs) l.code: l};

  static AppLanguage byCode(String? code) =>
      _byCode[code] ?? _byCode[normalize(code)] ?? _byCode['en']!;

  static bool isSupported(String? code) => _byCode.containsKey(normalize(code));

  /// Maps codes from ML Kit / Google detection to our codes.
  static String? normalize(String? code) {
    if (code == null) return null;
    if (_byCode.containsKey(code)) return code;
    switch (code) {
      case 'zh':
      case 'zh-Hans':
        return 'zh-CN';
      case 'zh-Hant':
        return 'zh-TW';
      case 'iw':
        return 'he';
      case 'tl':
        return 'fil';
      case 'jw':
        return 'jv';
      case 'nb':
      case 'nn':
        return 'no';
      case 'pa-Guru':
        return 'pa';
      case 'ur-Arab':
        return 'ur';
    }
    final base = code.split(RegExp('[-_]')).first;
    return _byCode.containsKey(base) ? base : null;
  }

  static final int count = _defs.length;
}

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_language_id/google_mlkit_language_id.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

import '../data/languages.dart';
import 'ai_service.dart';
import 'backend/backend.dart';

/// Language detection + translation.
///
/// Translation uses Gemini (Firebase AI Logic) for every language. If it can't be
/// reached, on-device ML Kit handles the common languages it supports.
class TranslationService extends ChangeNotifier {
  TranslationService(this._backend, this._ai);
  final AiService _ai;
  final ZeeBackend _backend;

  final _cache = <String, String>{};
  final _detectCache = <String, String?>{};
  final _translators = <String, OnDeviceTranslator>{};
  final _modelManager = OnDeviceTranslatorModelManager();
  LanguageIdentifier? _identifier;

  static bool get onDeviceSupported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  String _key(String text, String from, String to) => '$from>$to|$text';

  /// Already-translated text, if any (lets the UI render without waiting).
  String? cached(String text, String from, String to) => _cache[_key(text.trim(), from, to)];

  /// Translates [text]. Returns null when no engine can do it.
  Future<String?> translate(String text, String from, String to) async {
    final t = text.trim();
    if (t.isEmpty) return text;
    if (from == to) return t;
    final key = _key(t, from, to);
    final hit = _cache[key];
    if (hit != null) return hit;

    var out = await _backend.translate(t, from, to);
    out ??= await _ai.translate(t, from, to);
    out ??= await _onDevice(t, from, to);
    if (out != null) {
      _cache[key] = out;
      notifyListeners();
    }
    return out;
  }

  Future<String?> _onDevice(String text, String from, String to) async {
    if (!onDeviceSupported) return null;
    final src = Languages.byCode(from).mlKit;
    final dst = Languages.byCode(to).mlKit;
    if (src == null || dst == null) return null;
    try {
      for (final l in [src, dst]) {
        if (l != TranslateLanguage.english && !await _modelManager.isModelDownloaded(l.bcpCode)) {
          await _modelManager.downloadModel(l.bcpCode, isWifiRequired: false);
        }
      }
      final tr = _translators.putIfAbsent(
        '${src.bcpCode}>${dst.bcpCode}',
        () => OnDeviceTranslator(sourceLanguage: src, targetLanguage: dst),
      );
      return await tr.translateText(text);
    } catch (e) {
      debugPrint('On-device translation failed: $e');
      return null;
    }
  }

  /// Detects the language of [text] (null if unsure / too short).
  Future<String?> detect(String text, {String? userLang}) async {
    final t = text.trim();
    if (t.length < 2 || !RegExp(r'\p{L}', unicode: true).hasMatch(t)) return null;
    if (_detectCache.containsKey(t)) return _detectCache[t];

    String? r;
    if (_backend.isDemo) r = await _backend.detectLanguage(t);
    final latin = _isLatin(t);
    // Romanized Pakistani languages (Roman Urdu, Pashto, Sindhi, Punjabi,
    // Balochi): the phone's detector calls them English, so check their words first.
    if (r == null && latin) r = romanGuess(t, userLang: userLang);
    var unsure = false;
    if (r == null && onDeviceSupported) {
      try {
        _identifier ??= LanguageIdentifier(confidenceThreshold: 0.2);
        final found = await _identifier!.identifyPossibleLanguages(t);
        final top = found.isEmpty ? null : found.first;
        if (top != null && top.languageTag != 'und') {
          r = top.languageTag == 'hi-Latn'
              ? (userLang == 'hi' ? 'hi-Latn' : 'ur-Latn')
              : Languages.normalize(top.languageTag);
          // Latin text the detector isn't sure about may be a romanized language.
          unsure = latin && top.confidence < 0.8;
        } else {
          unsure = latin;
        }
      } catch (_) {}
    }
    if ((r == null || unsure) && latin && t.split(RegExp(r'\s+')).length >= 2) {
      r = await _ai.detect(t) ?? r;
    }
    if (r == null && !_backend.isDemo) r = Languages.normalize(await _backend.detectLanguage(t));
    r ??= scriptGuess(t);
    _detectCache[t] = r;
    return r;
  }

  static bool _isLatin(String t) =>
      !RegExp(r'[^\u0000-ɏ\s\p{P}\p{S}\p{N}]', unicode: true).hasMatch(t);

  static const _romanUrduWords = {
    'hai', 'hain', 'ho', 'hun', 'hoon', 'kya', 'kia', 'nahi', 'nahin', 'acha', 'achha', 'theek', 'thik',
    'main', 'mein', 'mai', 'tum', 'aap', 'ap', 'kal', 'aaj', 'karna', 'karo', 'kar', 'raha', 'rahe', 'rahi',
    'bhi', 'ke', 'ki', 'ka', 'ko', 'se', 'yar', 'yaar', 'phir', 'kaise', 'kaisa', 'kyun', 'abhi', 'bohat',
    'bahut', 'sahi', 'baje', 'milte', 'chalo', 'haan', 'han', 'jee', 'ji', 'wala', 'wali', 'tha', 'thi',
    'gaya', 'gayi', 'hum', 'mera', 'meri', 'tera', 'teri', 'apna', 'kab', 'kahan', 'koi', 'kuch', 'sab',
    'shukriya', 'inshallah', 'mashallah', 'jaldi', 'aur', 'lekin', 'magar', 'karte', 'karti', 'karta',
  };

  static double _romanUrduScore(String t) => _score(t, _romanUrduWords);

  /// Words that mark each romanized language. Shared words (pa, da, ki…) are left
  /// out or only count together with distinctive ones.
  static const _romanWords = <String, Set<String>>{
    'ps-Latn': {
      'khudai', 'khudaye', 'khudaya', 'manana', 'mehrabani', 'pakhair', 'pakhir', 'sanga', 'tsanga', 'staso',
      'stasu', 'zama', 'zma', 'sta', 'wror', 'wrora', 'khor', 'khwar', 'mor', 'plar', 'raza', 'razai', 'kawam',
      'kawe', 'kawi', 'kaway', 'nishta', 'shta', 'ghwaram', 'ghwaro', 'ogora', 'kho', 'sok', 'chere', 'cherta',
      'kala', 'bia', 'biya', 'wayam', 'wayi', 'yam', 'yay', 'yey', 'aman', 'starray', 'starrey', 'stharay',
      'mung', 'tasu', 'taso', 'za', 'zay', 'zai', 'raghlay', 'raghle', 'lagya', 'sha', 'shwa', 'warta', 'dera',
      'ze', 'zo', 'da', 'pa', 'ta', 'ao', 'na', 'ye', 'kor', 'kaal',
    },
    'sd-Latn': {
      'aahyo', 'aahiyo', 'aahe', 'ahe', 'aahin', 'aahiyan', 'aahyan', 'kiyan', 'kehro', 'kehra', 'chha', 'chhaa',
      'munhinjo', 'muhinjo', 'muhenjo', 'tunhinjo', 'tuhinjo', 'tuhenjo', 'asaan', 'asan', 'tawhan', 'tavhan',
      'tawhaan', 'saeen', 'sain', 'aaun', 'aaon', 'wendo', 'wendi', 'achi', 'achan', 'kithe', 'keddanhan',
      'kedo', 'hiu', 'huyo', 'thiyo', 'thio', 'sutho', 'suhno', 'mitha', 'adda', 'ada', 'bhaa', 'jo', 'ji', 'ja',
    },
    'pa-Latn': {
      'tusi', 'tussi', 'tusin', 'sanu', 'sannu', 'tuhanu', 'tuhannu', 'tenu', 'tainu', 'menu', 'mainu', 'kida',
      'kiddan', 'kidda', 'kiddaan', 'hega', 'haiga', 'kitthe', 'kiven', 'kive', 'vich', 'wich', 'naal', 'karda',
      'kardi', 'oye', 'puttar', 'changa', 'changi', 'sohna', 'sohni', 'assi', 'asi', 'ae', 'aa', 'gal', 'nal',
      'jaana', 'jana', 'aaja', 'paaji', 'paji', 'veer', 'bebe', 'chalo',
    },
    'bal-Latn': {
      'washi', 'washen', 'chon', 'chone', 'chonay', 'chonen', 'mani', 'tai', 'tao', 'int', 'ant', 'kanag', 'kanan',
      'wati', 'gon', 'juvan', 'juwan', 'sharr', 'bayag', 'rawag', 'rawan', 'wash', 'man', 'haal', 'ganok',
      'wahd', 'zehgir', 'brath', 'gwahar', 'pith', 'math',
    },
  };

  /// Words that only one of these languages uses: one of them is enough.
  static const _strong = <String, Set<String>>{
    'ps-Latn': {'khudai', 'khudaye', 'manana', 'pakhair', 'tsanga', 'staso', 'nishta', 'ghwaram', 'starray', 'wror', 'kawam', 'ogora'},
    'sd-Latn': {'aahyo', 'aahiyo', 'munhinjo', 'muhinjo', 'tunhinjo', 'tuhinjo', 'tawhan', 'tavhan', 'keddanhan', 'aahiyan'},
    'pa-Latn': {'tusi', 'tussi', 'sanu', 'tuhanu', 'kiddan', 'haiga', 'kitthe', 'puttar', 'paaji'},
    'bal-Latn': {'washi', 'washen', 'chonay', 'chonen', 'kanag', 'juvan', 'juwan', 'bayag', 'rawag'},
  };

  static List<String> _words(String t) =>
      t.toLowerCase().split(RegExp(r"[^a-z']+")).where((w) => w.isNotEmpty).toList();

  static double _score(String t, Set<String> vocab) {
    final words = _words(t);
    if (words.isEmpty) return 0;
    final hits = words.where(vocab.contains).length;
    if (hits < 2 && words.length > 2) return 0;
    return hits / words.length;
  }

  /// Best guess among romanized Pakistani languages, or null.
  static String? romanGuess(String t, {String? userLang}) {
    final words = _words(t);
    if (words.isEmpty) return null;
    String? best;
    var bestScore = 0.0;
    for (final e in _romanWords.entries) {
      final strong = words.where(_strong[e.key]!.contains).length;
      var score = _score(t, e.value) + strong * 0.25;
      if (strong == 0 && score < 0.5) score = 0; // shared words alone aren't enough
      if (score > bestScore) {
        bestScore = score;
        best = e.key;
      }
    }
    final urdu = _romanUrduScore(t);
    if (urdu >= 0.3 && urdu >= bestScore) return userLang == 'hi' || userLang == 'hi-Latn' ? 'hi-Latn' : 'ur-Latn';
    return bestScore >= 0.3 ? best : null;
  }

  /// Script-based fallback when no detector is available.
  static String? scriptGuess(String t) {
    bool has(String re) => RegExp(re).hasMatch(t);
    if (has(r'[Ѐ-ӿ]')) return 'ru';
    if (has(r'[぀-ヿ]')) return 'ja';
    if (has(r'[가-힯]')) return 'ko';
    if (has(r'[一-鿿]')) return 'zh-CN';
    if (has(r'[ऀ-ॿ]')) return 'hi';
    if (has(r'[ঀ-৿]')) return 'bn';
    if (has(r'[਀-੿]')) return 'pa';
    if (has(r'[஀-௿]')) return 'ta';
    if (has(r'[฀-๿]')) return 'th';
    if (has(r'[Ͱ-Ͽ]')) return 'el';
    if (has(r'[֐-׿]')) return 'he';
    if (has(r'[؀-ۿ]')) {
      if (has('[ڪڀٻڄڏڙڻٺٽڦڃ]')) return 'sd';
      if (has('[ښږځڅډړټۍې]')) return 'ps';
      if (has('[ٹڈڑںےھ]')) return 'ur';
      if (has('[پچژگ]')) return 'fa';
      return 'ar';
    }
    if (_isLatin(t)) return romanGuess(t) ?? 'en';
    return null;
  }

  @override
  void dispose() {
    for (final t in _translators.values) {
      t.close();
    }
    _identifier?.close();
    super.dispose();
  }
}

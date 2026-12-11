import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../data/languages.dart';

/// On-device speech-to-text, used for live call captions.
///
/// Only text is produced: Zeechat never synthesises a voice.
class SpeechService extends ChangeNotifier {
  final _stt = SpeechToText();
  bool _ready = false;
  bool listening = false;
  double soundLevel = 0; // 0..1, drives waveform animations
  String? lastError;
  List<String> _localeIds = [];
  VoidCallback? _onDone;

  bool get available => _ready;

  Future<bool> init() async {
    if (_ready) return true;
    try {
      _ready = await _stt.initialize(
        onError: (e) {
          lastError = e.errorMsg;
          _finish();
        },
        onStatus: (status) {
          if (status == SpeechToText.doneStatus ||
              status == SpeechToText.notListeningStatus) {
            _finish();
          }
        },
      );
      if (_ready) {
        _localeIds = (await _stt.locales()).map((l) => l.localeId).toList();
      }
    } catch (e) {
      lastError = '$e';
      _ready = false;
    }
    return _ready;
  }

  /// Picks the best installed recogniser locale for [lang].
  String? _localeFor(AppLanguage lang) {
    final wanted = lang.speechLocale.replaceAll('-', '_').toLowerCase();
    String? prefixMatch;
    for (final id in _localeIds) {
      final norm = id.replaceAll('-', '_').toLowerCase();
      if (norm == wanted) return id;
      if (prefixMatch == null && norm.startsWith('${lang.code}_')) prefixMatch = id;
      if (prefixMatch == null && norm == lang.code) prefixMatch = id;
    }
    return prefixMatch ?? lang.speechLocale.replaceAll('-', '_');
  }

  Future<bool> start({
    required AppLanguage language,
    required void Function(String text, bool isFinal) onResult,
    VoidCallback? onDone,
    Duration pauseFor = const Duration(seconds: 3),
  }) async {
    if (!await init()) return false;
    if (_stt.isListening) await _stt.stop();
    _onDone = onDone;
    lastError = null;
    listening = true;
    notifyListeners();
    await _stt.listen(
      onResult: (SpeechRecognitionResult r) =>
          onResult(r.recognizedWords, r.finalResult),
      onSoundLevelChange: (level) {
        // Platforms report roughly -2..10 dB; normalise to 0..1.
        soundLevel = ((level + 2) / 12).clamp(0.0, 1.0);
        notifyListeners();
      },
      listenOptions: SpeechListenOptions(
        localeId: _localeFor(language),
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.dictation,
        pauseFor: pauseFor,
        listenFor: const Duration(minutes: 1),
      ),
    );
    return true;
  }

  Future<void> stop() async {
    if (_stt.isListening) await _stt.stop();
    _finish();
  }

  Future<void> cancel() async {
    _onDone = null;
    if (_stt.isListening) await _stt.cancel();
    _finish();
  }

  void _finish() {
    if (!listening) return;
    listening = false;
    soundLevel = 0;
    notifyListeners();
    final cb = _onDone;
    _onDone = null;
    cb?.call();
  }
}

import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

class RecordedVoice {
  final String path;
  final Uint8List bytes;
  final Duration duration;
  const RecordedVoice(this.path, this.bytes, this.duration);
}

/// Records real voice notes (16 kHz mono WAV, which Google Speech-to-Text
/// reads directly for transcription on the server).
class VoiceRecorder extends ChangeNotifier {
  final _rec = AudioRecorder();
  StreamSubscription<Amplitude>? _ampSub;
  Timer? _ticker;
  DateTime? _startedAt;
  bool recording = false;
  double level = 0;
  Duration elapsed = Duration.zero;

  Future<bool> start() async {
    if (recording) return true;
    try {
      if (!await _rec.hasPermission()) return false;
      final path = kIsWeb
          ? ''
          : '${(await getTemporaryDirectory()).path}/voice_${DateTime.now().millisecondsSinceEpoch}.wav';
      await _rec.start(
        const RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1),
        path: path,
      );
      recording = true;
      _startedAt = DateTime.now();
      elapsed = Duration.zero;
      _ampSub = _rec.onAmplitudeChanged(const Duration(milliseconds: 120)).listen((a) {
        level = ((a.current + 50) / 50).clamp(0.0, 1.0);
        notifyListeners();
      });
      _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
        elapsed = DateTime.now().difference(_startedAt!);
        notifyListeners();
      });
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Recording failed: $e');
      return false;
    }
  }

  Future<RecordedVoice?> stop() async {
    if (!recording) return null;
    final duration = DateTime.now().difference(_startedAt!);
    final path = await _rec.stop();
    _reset();
    if (path == null || duration.inMilliseconds < 700) return null;
    final bytes = await XFile(path).readAsBytes();
    return RecordedVoice(path, bytes, duration);
  }

  Future<void> cancel() async {
    if (!recording) return;
    await _rec.cancel();
    _reset();
  }

  void _reset() {
    recording = false;
    level = 0;
    _ampSub?.cancel();
    _ticker?.cancel();
    notifyListeners();
  }

  @override
  void dispose() {
    _ampSub?.cancel();
    _ticker?.cancel();
    _rec.dispose();
    super.dispose();
  }
}

/// One shared player so only one voice note plays at a time.
class VoicePlayer extends ChangeNotifier {
  VoicePlayer() {
    _player.onPositionChanged.listen((p) {
      position = p;
      notifyListeners();
    });
    _player.onDurationChanged.listen((d) {
      duration = d;
      notifyListeners();
    });
    _player.onPlayerComplete.listen((_) {
      playingId = null;
      position = Duration.zero;
      notifyListeners();
    });
  }

  final _player = AudioPlayer();
  String? playingId;
  bool paused = false;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;

  bool isPlaying(String id) => playingId == id && !paused;

  Future<void> toggle(String id, String source) async {
    try {
      if (playingId == id) {
        if (paused) {
          await _player.resume();
        } else {
          await _player.pause();
        }
        paused = !paused;
        notifyListeners();
        return;
      }
      await _player.stop();
      playingId = id;
      paused = false;
      position = Duration.zero;
      duration = Duration.zero;
      notifyListeners();
      final isUrl = source.startsWith('http') || source.startsWith('blob:') || kIsWeb;
      await _player.play(isUrl ? UrlSource(source) : DeviceFileSource(source));
    } catch (e) {
      debugPrint('Playback failed: $e');
      playingId = null;
      notifyListeners();
    }
  }

  Future<void> seek(double fraction) async {
    if (duration == Duration.zero) return;
    await _player.seek(duration * fraction);
  }

  Future<void> stop() async {
    await _player.stop();
    playingId = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }
}

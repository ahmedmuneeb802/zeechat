import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Short interface sounds (made for Zeechat by tool/make_assets.py).
class Sounds {
  static final _player = AudioPlayer()..setReleaseMode(ReleaseMode.stop);
  static bool enabled = true;
  static bool _ready = false;

  static Future<void> _play(String name) async {
    if (!enabled) return;
    try {
      if (!_ready) {
        _ready = true;
        // Don't take audio focus, so a playing voice note isn't interrupted.
        await _player.setAudioContext(
            AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers, respectSilence: true).build());
      }
      await _player.stop();
      await _player.play(AssetSource('sounds/$name.wav'), volume: 0.6);
    } catch (e) {
      debugPrint('Sound failed: $e');
    }
  }

  static Future<void> react() => _play('react');
  static Future<void> sent() => _play('sent');
  static Future<void> received() => _play('received');
}

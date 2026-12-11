import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../models/models.dart';
import 'backend/backend.dart';

/// Shares the phone's position while Zeechat is open, until the chosen time.
class LiveLocation {
  static final _subs = <String, StreamSubscription<Position>>{};
  static final _timers = <String, Timer>{};

  static bool isSharing(String messageId) => _subs.containsKey(messageId);

  /// Current position, or throws a [BackendException] explaining why not.
  static Future<Position> current() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const BackendException('Turn on location on your phone first');
    }
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
      throw const BackendException('Location permission is needed. Allow it in the phone’s settings.');
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 25)),
    );
  }

  static void start(ZeeBackend backend, Message m) {
    var last = DateTime.now();
    _subs[m.id] = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 10),
    ).listen((p) {
      final now = DateTime.now();
      if (now.difference(last).inSeconds < 15) return; // saves battery and free quota
      last = now;
      backend.updateLocation(m.chatId, m.id, p.latitude, p.longitude).ignore();
    }, onError: (_) => _end(m.id));
    _timers[m.id] = Timer(m.liveUntil!.difference(DateTime.now()), () => _end(m.id));
  }

  static void _end(String id) {
    _subs.remove(id)?.cancel();
    _timers.remove(id)?.cancel();
  }

  static Future<void> stop(ZeeBackend backend, Message m) async {
    _end(m.id);
    await backend.updateLocation(m.chatId, m.id, m.lat ?? 0, m.lng ?? 0, stop: true);
  }

  static void stopAll() => _subs.keys.toList().forEach(_end);
}

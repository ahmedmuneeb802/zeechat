import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/models.dart';
import 'backend/backend.dart';
import 'live_location.dart';
import 'sound_service.dart';

enum Stage { loading, signedOut, needsProfile, ready }

/// App-wide live state: who is signed in, their chats, statuses, calls and a
/// cache of other users' profiles.
class Session extends ChangeNotifier {
  Session(this.backend) {
    _authSub = backend.authState().listen(_onAuth);
  }

  final ZeeBackend backend;
  Stage stage = Stage.loading;
  AppUser? me;
  List<Chat> chats = [];
  List<StatusItem> statuses = [];
  List<CallSession> callHistory = [];
  CallSession? incomingCall;

  final _users = <String, AppUser>{};
  final _userSubs = <String, StreamSubscription>{};
  StreamSubscription? _authSub, _meSub, _chatsSub, _statusSub, _callsSub, _incomingSub;
  Timer? _typingTicker;

  String get uid => me?.uid ?? backend.uid ?? '';

  void _onAuth(String? uid) {
    _meSub?.cancel();
    if (uid == null) {
      _stopLive();
      me = null;
      stage = Stage.signedOut;
      notifyListeners();
      return;
    }
    _meSub = backend.watchUser(uid).listen((u) {
      final wasReady = stage == Stage.ready;
      me = u;
      stage = u == null ? Stage.needsProfile : Stage.ready;
      if (u != null) _users[u.uid] = u;
      if (stage == Stage.ready && !wasReady) _startLive();
      notifyListeners();
    }, onError: _liveError);
  }

  void _liveError(Object e) => debugPrint('Live update stopped: $e');

  bool Function(String chatId)? isMuted;

  void _announce(List<Chat> next) {
    for (final c in next) {
      final before = chat(c.id);
      if (c.unreadFor(uid) <= (before?.unreadFor(uid) ?? 0)) continue;
      backend.markDelivered(c.id).catchError(_liveError);
      if (chats.isNotEmpty && !(isMuted?.call(c.id) ?? false)) Sounds.received();
    }
  }

  void _startLive() {
    backend.setOnline(true);
    _chatsSub = backend.watchChats().listen((c) {
      _announce(c);
      chats = c;
      for (final chat in c) {
        for (final m in chat.members) {
          user(m);
        }
      }
      notifyListeners();
    }, onError: _liveError);
    _statusSub = backend.watchStatuses().listen((s) {
      statuses = s.where((x) => !x.expired).toList();
      notifyListeners();
    }, onError: _liveError);
    _callsSub = backend.watchCallHistory().listen((c) {
      callHistory = c;
      notifyListeners();
    }, onError: _liveError);
    _incomingSub = backend.incomingCalls().listen((c) {
      incomingCall = c;
      notifyListeners();
    }, onError: _liveError);
    // Typing indicators expire on their own; repaint every few seconds.
    _typingTicker = Timer.periodic(const Duration(seconds: 3), (_) {
      if (chats.any((c) => c.typing.isNotEmpty)) notifyListeners();
    });
  }

  void _stopLive() {
    for (final s in [_chatsSub, _statusSub, _callsSub, _incomingSub]) {
      s?.cancel();
    }
    _typingTicker?.cancel();
    for (final s in _userSubs.values) {
      s.cancel();
    }
    _userSubs.clear();
    _users.clear();
    LiveLocation.stopAll();
    incomingCall = null;
    chats = [];
    statuses = [];
    callHistory = [];
  }

  /// Cached profile; subscribes to live updates on first use.
  AppUser? user(String uid) {
    if (uid.isEmpty) return null;
    if (!_userSubs.containsKey(uid)) {
      _userSubs[uid] = backend.watchUser(uid).listen((u) {
        if (u != null) {
          _users[uid] = u;
          notifyListeners();
        }
      }, onError: _liveError);
    }
    return _users[uid];
  }

  String nameOf(String uid) {
    if (uid == this.uid) return 'You';
    return user(uid)?.name ?? '…';
  }

  Chat? chat(String id) => chats.where((c) => c.id == id).firstOrNull;

  String chatTitle(Chat c) => c.isGroup ? c.name : (user(c.otherId(uid))?.name ?? 'Zeechat user');

  /// The other person in a 1:1 chat.
  AppUser? peer(Chat c) => c.isGroup ? null : user(c.otherId(uid));

  int get unreadChats => chats.where((c) => c.unreadFor(uid) > 0).length;

  int get missedCalls => callHistory
      .where((c) => c.state == CallState.missed && c.calleeId == uid)
      .where((c) => DateTime.now().difference(c.createdAt).inHours < 24)
      .length;

  void dismissIncoming() {
    incomingCall = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _meSub?.cancel();
    _stopLive();
    for (final s in _userSubs.values) {
      s.cancel();
    }
    super.dispose();
  }
}

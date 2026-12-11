import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How translation behaves in a chat.
enum TrMode {
  /// Never translate or offer to.
  off,

  /// Detect the language and show a "Translate" button (default).
  manual,

  /// Translate automatically; tap to see the original.
  auto,
}

/// Translation target. [auto] = the language this chat is written in
/// ("the language we're talking"), [mine] = my own language, otherwise a code.
class TrTarget {
  static const auto = 'auto';
  static const mine = 'me';
}

/// A per-chat or per-group override. Null fields inherit the app-wide setting.
class ChatTranslation {
  final TrMode? mode;
  final String? target;
  final bool? captions;
  const ChatTranslation({this.mode, this.target, this.captions});

  bool get isInherited => mode == null && target == null && captions == null;

  Map<String, dynamic> toJson() => {'mode': mode?.name, 'target': target, 'captions': captions};

  factory ChatTranslation.fromJson(Map<String, dynamic> m) => ChatTranslation(
        mode: TrMode.values.asNameMap()[m['mode']],
        target: m['target'],
        captions: m['captions'],
      );
}

/// Device preferences: theme, translation (app / chat / group level) and
/// per-chat flags like pin, mute and archive.
class SettingsController extends ChangeNotifier {
  SettingsController(this._p);
  final SharedPreferences _p;

  static Future<SettingsController> load() async =>
      SettingsController(await SharedPreferences.getInstance());

  SharedPreferences get prefs => _p;

  // ── Appearance ──────────────────────────────────────────────────────────
  ThemeMode get themeMode => ThemeMode.values[_p.getInt('themeMode') ?? 0];
  set themeMode(ThemeMode m) {
    _p.setInt('themeMode', m.index);
    notifyListeners();
  }

  // ── App-wide translation ────────────────────────────────────────────────
  TrMode get trMode => TrMode.values.asNameMap()[_p.getString('tr.mode')] ?? TrMode.manual;
  set trMode(TrMode m) {
    _p.setString('tr.mode', m.name);
    notifyListeners();
  }

  String get trTarget => _p.getString('tr.target') ?? TrTarget.auto;
  set trTarget(String t) {
    _p.setString('tr.target', t);
    notifyListeners();
  }

  bool get voiceTranscripts => _p.getBool('tr.voice') ?? true;
  set voiceTranscripts(bool v) {
    _p.setBool('tr.voice', v);
    notifyListeners();
  }

  bool get callCaptions => _p.getBool('tr.calls') ?? true;
  set callCaptions(bool v) {
    _p.setBool('tr.calls', v);
    notifyListeners();
  }

  bool get translateStatus => _p.getBool('tr.status') ?? true;
  set translateStatus(bool v) {
    _p.setBool('tr.status', v);
    notifyListeners();
  }

  // ── Per chat / group translation ────────────────────────────────────────
  ChatTranslation chatTranslation(String chatId) {
    final raw = _p.getString('tr.chat.$chatId');
    return raw == null ? const ChatTranslation() : ChatTranslation.fromJson(jsonDecode(raw));
  }

  void setChatTranslation(String chatId, ChatTranslation t) {
    if (t.isInherited) {
      _p.remove('tr.chat.$chatId');
    } else {
      _p.setString('tr.chat.$chatId', jsonEncode(t.toJson()));
    }
    notifyListeners();
  }

  TrMode modeFor(String chatId) => chatTranslation(chatId).mode ?? trMode;
  String targetFor(String chatId) => chatTranslation(chatId).target ?? trTarget;
  bool captionsFor(String chatId) => chatTranslation(chatId).captions ?? callCaptions;

  // ── Chat list flags ─────────────────────────────────────────────────────
  Set<String> _set(String k) => (_p.getStringList(k) ?? const []).toSet();
  void _toggle(String k, String id) {
    final s = _set(k);
    s.contains(id) ? s.remove(id) : s.add(id);
    _p.setStringList(k, s.toList());
    notifyListeners();
  }

  bool isPinned(String id) => _set('pinned').contains(id);
  bool isMuted(String id) => _set('muted').contains(id);
  bool isArchived(String id) => _set('archived').contains(id);
  void togglePin(String id) => _toggle('pinned', id);
  void toggleMute(String id) => _toggle('muted', id);
  void toggleArchive(String id) => _toggle('archived', id);

  /// Messages hidden with "Delete for me".
  bool isHidden(String msgId) => _set('hidden').contains(msgId);
  void hideMessage(String msgId) => _toggle('hidden', msgId);

  Set<String> get starred => _set('starred');
  void toggleStar(String msgId) => _toggle('starred', msgId);

  // ── Privacy / misc ──────────────────────────────────────────────────────
  bool get readReceipts => _p.getBool('readReceipts') ?? true;
  set readReceipts(bool v) {
    _p.setBool('readReceipts', v);
    notifyListeners();
  }

  bool get sounds => _p.getBool('sounds') ?? true;
  set sounds(bool v) {
    _p.setBool('sounds', v);
    notifyListeners();
  }

  List<String> get recentEmoji => _p.getStringList('emoji') ?? const [];
  void addRecentEmoji(String e) =>
      _p.setStringList('emoji', [e, ...recentEmoji.where((x) => x != e)].take(16).toList());

  bool get enterToSend => _p.getBool('enterToSend') ?? false;
  set enterToSend(bool v) {
    _p.setBool('enterToSend', v);
    notifyListeners();
  }
}

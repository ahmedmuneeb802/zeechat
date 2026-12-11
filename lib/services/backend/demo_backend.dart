import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../models/models.dart';
import '../media_store.dart';
import 'backend.dart';
import 'demo_data.dart';

/// A value that can be watched: new listeners get the current value first.
class _Live<T> {
  _Live(this.value);
  T value;
  final _c = StreamController<T>.broadcast();
  Stream<T> get stream => Stream.multi((c) {
        c.add(value);
        final sub = _c.stream.listen(c.add);
        c.onCancel = sub.cancel;
      });

  void set(T v) {
    value = v;
    _c.add(v);
  }
}

/// In-memory backend used when Firebase isn't configured.
///
/// The OTP is shown on screen (as a mock WhatsApp message) instead of being
/// sent, and demo friends reply in Russian, Pashto, Sindhi, Punjabi, Balochi,
/// Roman Urdu, Spanish and Japanese so every translation feature can be
/// tried on one phone.
class DemoBackend implements ZeeBackend {
  DemoBackend(this._prefs) {
    final saved = _prefs.getString(_kProfile);
    if (saved != null) {
      final m = jsonDecode(saved) as Map<String, dynamic>;
      _users[me] = AppUser.fromMap(me, m).copyWith(online: true);
      _uid.set(me);
      _seed();
    }
  }

  static const me = 'me';
  static const _kProfile = 'demo.profile';
  final SharedPreferences _prefs;
  final _rand = Random();
  final _uuid = const Uuid();

  final _uid = _Live<String?>(null);
  final _users = <String, AppUser>{for (final u in DemoData.users) u.uid: u};
  final _userLive = <String, _Live<AppUser?>>{};
  final _chats = _Live<List<Chat>>([]);
  final _messages = <String, _Live<List<Message>>>{};
  final _statuses = _Live<List<StatusItem>>([]);
  final _calls = _Live<List<CallSession>>([]);
  final _callLive = <String, _Live<CallSession?>>{};
  final _captions = <String, _Live<List<Caption>>>{};
  final _incoming = _Live<CallSession?>(null);
  String? _pendingPhone;
  String? _pendingCode;
  bool _seeded = false;

  @override
  bool get isDemo => true;

  @override
  String? get uid => _uid.value;

  // ── Auth ────────────────────────────────────────────────────────────────

  @override
  Stream<String?> authState() => _uid.stream;

  @override
  Future<void> signInWithPassword(String e164, String password, {required bool create}) async =>
      throw const BackendException('Demo mode uses a code');

  @override
  Future<OtpRequest> sendOtp(String e164) async {
    await Future<void>.delayed(const Duration(milliseconds: 900));
    _pendingPhone = e164;
    _pendingCode = List.generate(6, (_) => _rand.nextInt(10)).join();
    return OtpRequest(phone: e164, channel: 'demo', demoCode: _pendingCode);
  }

  @override
  Future<void> verifyOtp(String e164, String code) async {
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (e164 != _pendingPhone || code != _pendingCode) {
      throw const BackendException('Incorrect code. Please check and try again.');
    }
    _users[me] = AppUser(uid: me, phone: e164, name: '', online: true);
    _uid.set(me);
  }

  @override
  Future<void> signOut() async {
    await _prefs.remove(_kProfile);
    _users.remove(me);
    _seeded = false;
    _chats.set([]);
    _messages.clear();
    _uid.set(null);
  }

  // ── Users ───────────────────────────────────────────────────────────────

  _Live<AppUser?> _liveUser(String id) => _userLive.putIfAbsent(id, () => _Live(_profileOrNull(id)));

  AppUser? _profileOrNull(String id) {
    final u = _users[id];
    return (u == null || u.name.isEmpty) ? null : u;
  }

  void _pushUser(String id) => _liveUser(id).set(_profileOrNull(id));

  @override
  Stream<AppUser?> watchUser(String uid) => _liveUser(uid).stream;

  @override
  Future<AppUser?> getUser(String uid) async => _users[uid];

  @override
  Future<void> saveProfile({
    required String name,
    required String about,
    required String lang,
    Uint8List? photo,
  }) async {
    final current = _users[me] ?? AppUser(uid: me, phone: _pendingPhone ?? '', name: name);
    final photoUrl = photo == null ? current.photoUrl : 'data:image/jpeg;base64,${base64Encode(photo)}';
    final u = AppUser(
      uid: me,
      phone: current.phone,
      name: name,
      about: about,
      lang: lang,
      photoUrl: photoUrl,
      online: true,
    );
    _users[me] = u;
    await _prefs.setString(_kProfile, jsonEncode(u.toMap()));
    _seed();
    _pushUser(me);
  }

  @override
  Future<AppUser?> findByPhone(String e164) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    for (final u in _users.values) {
      if (u.phone == e164 && u.uid != me) return u;
    }
    return null;
  }

  @override
  Future<List<AppUser>> suggestedUsers() async =>
      DemoData.users.map((u) => _users[u.uid]!).toList()..sort((a, b) => a.name.compareTo(b.name));

  @override
  Future<void> setOnline(bool online) async {}

  // ── Seed data ───────────────────────────────────────────────────────────

  void _seed() {
    if (_seeded) return;
    _seeded = true;
    final now = DateTime.now();
    final chats = <Chat>[];
    for (final s in DemoData.chats(me, now)) {
      final msgs = s.messages..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      _messages[s.chat.id] = _Live(msgs);
      final last = msgs.first;
      chats.add(s.chat.copyWith(
        lastText: _preview(last),
        lastSenderId: last.senderId,
        lastType: last.type,
        lastAt: last.createdAt,
      ));
    }
    _chats.set(chats..sort((a, b) => b.lastAt.compareTo(a.lastAt)));
    _statuses.set(DemoData.statuses(now));
    _calls.set(DemoData.callHistory(me, now));
  }

  static String _preview(Message m) => m.preview;

  // ── Chats ───────────────────────────────────────────────────────────────

  @override
  Stream<List<Chat>> watchChats() => _chats.stream;

  Chat? _chat(String id) => _chats.value.where((c) => c.id == id).firstOrNull;

  void _updateChat(String id, Chat Function(Chat c) f) {
    final list = [for (final c in _chats.value) c.id == id ? f(c) : c]
      ..sort((a, b) => b.lastAt.compareTo(a.lastAt));
    _chats.set(list);
  }

  @override
  Future<String> openDirectChat(String otherUid) async {
    final ids = [me, otherUid]..sort();
    final id = ids.join('_');
    if (_chat(id) == null) {
      _messages[id] = _Live([]);
      _chats.set([Chat(id: id, isGroup: false, members: ids, lastAt: DateTime.now()), ..._chats.value]);
    }
    return id;
  }

  @override
  Future<String> createGroup(String name, List<String> memberUids, Uint8List? photo) async {
    final id = 'g_${_uuid.v4().substring(0, 8)}';
    final members = {me, ...memberUids}.toList();
    final sys = Message(
      id: _uuid.v4(),
      chatId: id,
      senderId: me,
      type: MsgType.system,
      text: 'created group "$name"',
      createdAt: DateTime.now(),
    );
    _messages[id] = _Live([sys]);
    _chats.set([
      Chat(
        id: id,
        isGroup: true,
        name: name,
        photoUrl: photo == null ? null : 'data:image/jpeg;base64,${base64Encode(photo)}',
        members: members,
        admins: [me],
        lastText: 'Group created',
        lastType: MsgType.system,
        lastAt: DateTime.now(),
      ),
      ..._chats.value,
    ]);
    return id;
  }

  @override
  Future<void> addGroupMembers(String chatId, List<String> uids) async =>
      _updateChat(chatId, (c) => c.copyWith(members: {...c.members, ...uids}.toList()));

  @override
  Future<void> leaveGroup(String chatId) async {
    _chats.set(_chats.value.where((c) => c.id != chatId).toList());
  }

  _Live<List<Message>> _msgs(String chatId) => _messages.putIfAbsent(chatId, () => _Live([]));

  void _putMessage(Message m) {
    final live = _msgs(m.chatId);
    final list = [...live.value];
    final i = list.indexWhere((x) => x.id == m.id);
    if (i >= 0) {
      list[i] = m;
    } else {
      list.insert(0, m);
    }
    live.set(list);
  }

  void _editMessage(String chatId, String id, Message Function(Message m) f) {
    final live = _msgs(chatId);
    live.set([for (final m in live.value) m.id == id ? f(m) : m]);
  }

  @override
  Stream<List<Message>> watchMessages(String chatId, {int limit = 300}) => _msgs(chatId).stream;

  @override
  Future<void> sendMessage(Message draft, {Uint8List? media, String? mediaExt}) async {
    var m = draft.copyWith(pending: true);
    if (media != null) {
      final ext = mediaExt ?? 'bin';
      m = m.copyWith(mediaUrl: await MediaStore.save('${draft.id}.$ext', media, mime: mimeFor(ext)));
    }
    _putMessage(m);
    final chat = _chat(draft.chatId);
    _updateChat(
      draft.chatId,
      (c) => c.copyWith(lastText: _preview(m), lastSenderId: me, lastType: m.type, lastAt: m.createdAt),
    );
    await Future<void>.delayed(const Duration(milliseconds: 350));
    final others = chat?.members.where((x) => x != me).toList() ?? [];
    _editMessage(draft.chatId, draft.id, (x) => x.copyWith(pending: false, deliveredTo: [me, ...others]));
    if (chat != null && draft.type != MsgType.call) _simulateReply(chat, m);
  }

  void _simulateReply(Chat chat, Message sent) {
    final readId = sent.id;
    final others = chat.members.where((x) => x != me).toList();
    if (others.isEmpty) return;
    final from = others[_rand.nextInt(others.length)];
    Future.delayed(const Duration(milliseconds: 1400), () {
      _editMessage(chat.id, readId, (x) => x.copyWith(readBy: [me, ...others]));
      _updateChat(chat.id, (c) => c.copyWith(typing: {from: DateTime.now()}));
    });
    Future.delayed(Duration(milliseconds: 3600 + _rand.nextInt(1500)), () {
      final line = DemoData.replyFor(from, _rand);
      if (line == null) return;
      // A demo friend sends your own recording back, so you can hear and translate
      // a voice note from the receiver's side.
      final echo = sent.type == MsgType.voice && sent.mediaUrl != null;
      final reply = echo ? sent.copyWith(id: _uuid.v4(), senderId: from, createdAt: DateTime.now(), forwarded: true, pending: false, clearReply: true, reactions: {}) : Message(
        id: _uuid.v4(),
        chatId: chat.id,
        senderId: from,
        type: MsgType.text,
        text: line.text,
        lang: line.lang,
        createdAt: DateTime.now(),
      );
      _putMessage(reply);
      _updateChat(
        chat.id,
        (c) => c.copyWith(
          typing: {},
          lastText: reply.preview,
          lastSenderId: from,
          lastType: reply.type,
          lastAt: reply.createdAt,
          unread: {...c.unread, me: c.unreadFor(me) + 1},
        ),
      );
    });
  }

  @override
  Future<String?> resolveMedia(String url, {String? name}) async => url;

  @override
  Future<void> setTranscript(String chatId, String messageId, String text, String lang) async => _editMessage(chatId,
      messageId, (m) => m.copyWith(transcript: text, transcriptLang: lang, transcriptState: TranscriptState.done));

  @override
  Future<void> vote(String chatId, String messageId, int? option) async => _editMessage(chatId, messageId, (m) {
        final v = Map<String, int>.from(m.votes);
        option == null ? v.remove(me) : v[me] = option;
        return m.copyWith(votes: v);
      });

  @override
  Future<void> updateLocation(String chatId, String messageId, double lat, double lng, {bool stop = false}) async =>
      _editMessage(chatId, messageId, (m) => m.copyWith(lat: lat, lng: lng, liveUntil: stop ? DateTime.now() : null));

  @override
  Future<void> markDelivered(String chatId) async {}

  @override
  Future<void> react(String chatId, String messageId, String? emoji) async {
    _editMessage(chatId, messageId, (m) {
      final r = Map<String, String>.from(m.reactions);
      emoji == null ? r.remove(me) : r[me] = emoji;
      return m.copyWith(reactions: r);
    });
  }

  @override
  Future<void> deleteForEveryone(String chatId, String messageId) async =>
      _editMessage(chatId, messageId, (m) => m.copyWith(deleted: true, text: ''));

  @override
  Future<void> markRead(String chatId, {bool receipt = true}) async {
    if ((_chat(chatId)?.unreadFor(me) ?? 0) == 0) return;
    _updateChat(chatId, (c) => c.copyWith(unread: {...c.unread, me: 0}));
  }

  @override
  Future<void> setTyping(String chatId, bool typing) async {}

  // ── Status ──────────────────────────────────────────────────────────────

  @override
  Stream<List<StatusItem>> watchStatuses() => _statuses.stream;

  @override
  Future<void> postStatus(StatusItem status, {Uint8List? media}) async {
    final ext = status.kind == StatusKind.video ? 'mp4' : 'jpg';
    final s = media == null
        ? status
        : status.copyWith(mediaUrl: await MediaStore.save('${status.id}.$ext', media, mime: mimeFor(ext)));
    _statuses.set([..._statuses.value, s]);
    // A couple of friends "view" it.
    Future.delayed(const Duration(seconds: 4), () {
      _statuses.set([
        for (final x in _statuses.value) x.id == s.id ? x.copyWith(viewers: ['u_alexei', 'u_ayesha']) : x,
      ]);
    });
  }

  @override
  Future<void> markStatusViewed(String statusId) async {
    _statuses.set([
      for (final x in _statuses.value)
        x.id == statusId && !x.viewers.contains(me) ? x.copyWith(viewers: [...x.viewers, me]) : x,
    ]);
  }

  @override
  Future<void> deleteStatus(String statusId) async =>
      _statuses.set(_statuses.value.where((s) => s.id != statusId).toList());

  // ── Calls ───────────────────────────────────────────────────────────────

  @override
  Stream<CallSession?> incomingCalls() => _incoming.stream;

  @override
  Stream<List<CallSession>> watchCallHistory() => _calls.stream;

  _Live<CallSession?> _call(String id) => _callLive.putIfAbsent(id, () => _Live(null));

  void _setCall(CallSession c) {
    _call(c.id).set(c);
    final list = [c, ..._calls.value.where((x) => x.id != c.id)];
    _calls.set(list);
  }

  @override
  Future<String> createCall({required String peerUid, required bool video, String? chatId}) async {
    final id = _uuid.v4();
    final call = CallSession(
      id: id,
      callerId: me,
      calleeId: peerUid,
      chatId: chatId,
      video: video,
      state: CallState.ringing,
      createdAt: DateTime.now(),
    );
    _setCall(call);
    _captions[id] = _Live([]);
    // The demo friend picks up and starts talking (text captions only).
    Future.delayed(const Duration(milliseconds: 2600), () {
      final c = _call(id).value;
      if (c == null || c.state != CallState.ringing) return;
      _setCall(c.copyWith(state: CallState.accepted, startedAt: DateTime.now()));
      _peerTalk(id, peerUid, 0);
    });
    return id;
  }

  void _peerTalk(String callId, String peer, int n) {
    Future.delayed(Duration(milliseconds: 4200 + _rand.nextInt(2500)), () {
      final c = _call(callId).value;
      if (c == null || c.state != CallState.accepted) return;
      final line = DemoData.replyFor(peer, _rand);
      if (line != null) {
        addCaption(
          callId,
          Caption(id: _uuid.v4(), speakerId: peer, text: line.text, lang: line.lang, at: DateTime.now()),
        );
      }
      if (n < 30) _peerTalk(callId, peer, n + 1);
    });
  }

  @override
  Stream<CallSession?> watchCall(String callId) => _call(callId).stream;

  @override
  Future<void> updateCall(String callId, Map<String, dynamic> data) async {
    final c = _call(callId).value;
    if (c == null) return;
    final state = CallState.values.asNameMap()[data['state']];
    _setCall(c.copyWith(
      state: state,
      startedAt: data['startedAt'] == true ? DateTime.now() : null,
      endedAt: data['endedAt'] == true ? DateTime.now() : null,
    ));
  }

  @override
  Future<void> addIceCandidate(String callId, bool fromCaller, Map<String, dynamic> candidate) async {}

  @override
  Stream<List<Map<String, dynamic>>> watchIceCandidates(String callId, bool fromCaller) => const Stream.empty();

  @override
  Future<void> addCaption(String callId, Caption caption) async {
    final live = _captions.putIfAbsent(callId, () => _Live([]));
    live.set([...live.value, caption]);
  }

  @override
  Stream<List<Caption>> watchCaptions(String callId) => _captions.putIfAbsent(callId, () => _Live([])).stream;

  // ── Language ────────────────────────────────────────────────────────────

  @override
  Future<String?> translate(String text, String from, String to) async {
    final hit = DemoData.translations[text.trim()]?[to];
    if (hit != null) await Future<void>.delayed(const Duration(milliseconds: 350));
    return hit;
  }

  @override
  Future<String?> detectLanguage(String text) async => DemoData.langOf(text.trim());
}

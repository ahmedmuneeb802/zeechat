import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../models/models.dart';
import '../media_store.dart';
import 'backend.dart';

/// Live backend on Firebase's free (Spark) plan: Auth + Firestore only.
///
///   users/{uid}                     profile, presence
///   phones/{e164}                   phone -> uid lookup (get only, never listed)
///   chats/{chatId}                  members, last message, unread, typing
///   chats/{chatId}/messages/{id}
///   chats/{chatId}/media/{id}/chunks/{n}   attachments (no paid Storage needed)
///   statuses/{id}                   24-hour updates, visible to `audience`
///   calls/{id}                      WebRTC signalling and captions
class FirebaseBackend implements ZeeBackend {
  final _auth = FirebaseAuth.instance;
  final _db = FirebaseFirestore.instance;

  @override
  bool get isDemo => false;

  @override
  String? get uid => _auth.currentUser?.uid;

  String get _me {
    final id = uid;
    if (id == null) throw const BackendException('Not signed in');
    return id;
  }

  CollectionReference<Map<String, dynamic>> get _users => _db.collection('users');
  CollectionReference<Map<String, dynamic>> get _chats => _db.collection('chats');
  CollectionReference<Map<String, dynamic>> _messages(String chatId) =>
      _chats.doc(chatId).collection('messages');

  /// Firebase's email provider is used under the hood; the address is never shown
  /// or mailed (example.com is reserved).
  static String _emailFor(String e164) => 'p${e164.replaceAll(RegExp(r'[^0-9]'), '')}@zeechat.example.com';
  static String _phoneOf(User u) => '+${(u.email ?? '').split('@').first.replaceFirst('p', '')}';

  // ── Auth ────────────────────────────────────────────────────────────────

  @override
  Stream<String?> authState() => _auth.authStateChanges().map((u) => u?.uid);

  @override
  Future<OtpRequest> sendOtp(String e164) async => throw const BackendException('Not used in live mode');

  @override
  Future<void> verifyOtp(String e164, String code) async => throw const BackendException('Not used in live mode');

  @override
  Future<void> signInWithPassword(String e164, String password, {required bool create}) async {
    final email = _emailFor(e164);
    try {
      if (create) {
        await _auth.createUserWithEmailAndPassword(email: email, password: password);
      } else {
        await _auth.signInWithEmailAndPassword(email: email, password: password);
      }
    } on FirebaseAuthException catch (e) {
      throw BackendException(switch (e.code) {
        'email-already-in-use' => 'This number already has an account. Choose "I have an account".',
        'weak-password' => 'Use a stronger password (at least 8 characters).',
        'invalid-credential' || 'wrong-password' || 'user-not-found' => 'Wrong password, or no account for this number.',
        'network-request-failed' => 'No internet connection.',
        'too-many-requests' => 'Too many attempts. Please wait and try again.',
        'operation-not-allowed' => 'Turn on Email/Password sign-in in the Firebase console.',
        _ => e.message ?? 'Sign-in failed.',
      });
    }
  }

  @override
  Future<void> signOut() async {
    await setOnline(false);
    await _auth.signOut();
  }

  // ── Users ───────────────────────────────────────────────────────────────

  @override
  Stream<AppUser?> watchUser(String uid) => _users
      .doc(uid)
      .snapshots()
      // A missing document from the offline cache doesn't mean "no profile".
      .where((s) => s.exists || !s.metadata.isFromCache)
      .map((s) => s.exists && (s.data()?['name'] ?? '').toString().isNotEmpty
          ? AppUser.fromMap(s.id, s.data()!)
          : null);

  @override
  Future<AppUser?> getUser(String uid) async {
    final s = await _users.doc(uid).get();
    return s.exists ? AppUser.fromMap(s.id, s.data()!) : null;
  }

  @override
  Future<void> saveProfile({
    required String name,
    required String about,
    required String lang,
    Uint8List? photo,
  }) async {
    final phone = _phoneOf(_auth.currentUser!);
    final phoneRef = _db.collection('phones').doc(phone);
    if (!(await phoneRef.get()).exists) await phoneRef.set({'uid': _me});
    await _users.doc(_me).set({
      'phone': phone,
      'name': name,
      'about': about,
      'lang': lang,
      'photoUrl': ?_inlinePhoto(photo),
      'online': true,
      'lastSeen': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  static String? _inlinePhoto(Uint8List? b) {
    if (b == null) return null;
    if (b.length > 300 * 1024) throw const BackendException('That photo is too large. Pick a smaller one.');
    return 'data:image/jpeg;base64,${base64Encode(b)}';
  }

  @override
  Future<AppUser?> findByPhone(String e164) async {
    final p = await _db.collection('phones').doc(e164).get();
    final id = p.data()?['uid'] as String?;
    return id == null || id == _me ? null : getUser(id);
  }

  @override
  Future<List<AppUser>> suggestedUsers() async {
    final chats = await _chats.where('members', arrayContains: _me).limit(50).get();
    final ids = <String>{
      for (final c in chats.docs) ...List<String>.from(c.data()['members'] ?? const []),
    }..remove(_me);
    final users = await Future.wait(ids.map(getUser));
    return users.whereType<AppUser>().toList()..sort((a, b) => a.name.compareTo(b.name));
  }

  @override
  Future<void> setOnline(bool online) async {
    if (uid == null) return;
    try {
      await _users.doc(uid).update({'online': online, 'lastSeen': FieldValue.serverTimestamp()});
    } catch (_) {} // no profile yet
  }

  // ── Chats ───────────────────────────────────────────────────────────────

  @override
  Stream<List<Chat>> watchChats() => _chats
      .where('members', arrayContains: _me)
      .orderBy('lastAt', descending: true)
      .snapshots()
      .map((q) => q.docs.map((d) => Chat.fromMap(d.id, d.data())).toList());

  @override
  Future<String> openDirectChat(String otherUid) async {
    final ids = [_me, otherUid]..sort();
    final id = ids.join('_');
    final ref = _chats.doc(id);
    final snap = await ref.get();
    if (!snap.exists) {
      await ref.set({
        'isGroup': false,
        'members': ids,
        'lastText': '',
        'lastAt': FieldValue.serverTimestamp(),
        'unread': {for (final m in ids) m: 0},
      });
    }
    return id;
  }

  @override
  Future<String> createGroup(String name, List<String> memberUids, Uint8List? photo) async {
    final ref = _chats.doc();
    final photoUrl = _inlinePhoto(photo);
    final members = {_me, ...memberUids}.toList();
    await ref.set({
      'isGroup': true,
      'name': name,
      'photoUrl': photoUrl,
      'members': members,
      'admins': [_me],
      'createdBy': _me,
      'lastText': 'Group created',
      'lastType': MsgType.system.name,
      'lastAt': FieldValue.serverTimestamp(),
      'unread': {for (final m in members) m: 0},
    });
    await _messages(ref.id).add({
      'senderId': _me,
      'type': MsgType.system.name,
      'text': 'created group "$name"',
      'createdAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  @override
  Future<void> addGroupMembers(String chatId, List<String> uids) => _chats.doc(chatId).update({
        'members': FieldValue.arrayUnion(uids),
      });

  @override
  Future<void> leaveGroup(String chatId) => _chats.doc(chatId).update({
        'members': FieldValue.arrayRemove([_me]),
        'admins': FieldValue.arrayRemove([_me]),
      });

  @override
  Stream<List<Message>> watchMessages(String chatId, {int limit = 300}) => _messages(chatId)
      .orderBy('createdAt', descending: true)
      .limit(limit)
      .snapshots()
      .map((q) => q.docs.map((d) {
            final m = Message.fromMap(chatId, d.id, d.data());
            return d.metadata.hasPendingWrites ? m.copyWith(pending: true) : m;
          }).toList());

  // Attachments are split into chunks because a Firestore document is limited to 1 MB.
  static const _chunk = 700 * 1024;

  Future<String> _upload(DocumentReference<Map<String, dynamic>> media, Uint8List bytes, String ext) async {
    if (bytes.length > maxMediaBytes) throw const BackendException('Files can be up to 8 MB on the free plan.');
    final n = (bytes.length / _chunk).ceil();
    // All pieces at once: much faster than one after another.
    await Future.wait([
      for (var i = 0; i < n; i++)
        media.collection('chunks').doc('$i').set({
          'd': Blob(Uint8List.fromList(Uint8List.sublistView(bytes, i * _chunk, min(bytes.length, (i + 1) * _chunk)))),
        }),
    ]);
    await MediaStore.save('${media.id}.$ext', bytes, mime: mimeFor(ext));
    return 'fs:${media.path}|$n|$ext';
  }

  final _downloads = <String, Future<String?>>{};

  @override
  Future<String?> resolveMedia(String url, {String? name}) {
    // Never open other paths or addresses that a message could contain.
    if (!url.startsWith('fs:')) return Future.value(null);
    return _downloads[url] ??= _download(url);
  }

  Future<String?> _download(String url) async {
    try {
      final parts = url.substring(3).split('|');
      final ref = _db.doc(parts[0]);
      final ext = parts[2];
      final file = '${ref.id}.$ext';
      final cached = await MediaStore.find(file);
      if (cached != null) return cached;
      final n = int.parse(parts[1]);
      if (n > 20) return null;
      final out = BytesBuilder(copy: false);
      for (var i = 0; i < n; i++) {
        final d = (await ref.collection('chunks').doc('$i').get()).data();
        out.add((d!['d'] as Blob).bytes);
      }
      return await MediaStore.save(file, out.takeBytes(), mime: mimeFor(ext));
    } catch (_) {
      _downloads.remove(url)?.ignore(); // allow a retry
      return null;
    }
  }

  @override
  Future<void> sendMessage(Message draft, {Uint8List? media, String? mediaExt}) async {
    if (media != null && media.length > maxMediaBytes) {
      throw const BackendException('Files can be up to 8 MB on the free plan.');
    }
    final chatRef = _chats.doc(draft.chatId);
    final msgRef = _messages(draft.chatId).doc(draft.id);
    final data = draft.toMap()
      ..['createdAt'] = FieldValue.serverTimestamp()
      ..['deliveredTo'] = [_me]
      ..['readBy'] = [_me];
    final chat = await chatRef.get();
    final members = List<String>.from(chat.data()?['members'] ?? const []);
    // The message appears for everyone straight away; its attachment follows.
    final batch = _db.batch()
      ..set(msgRef, data)
      ..update(chatRef, {
        'lastText': draft.preview,
        'lastSenderId': _me,
        'lastType': draft.type.name,
        'lastAt': FieldValue.serverTimestamp(),
        for (final m in members)
          if (m != _me) 'unread.$m': FieldValue.increment(1),
        'typing.$_me': FieldValue.delete(),
      });
    await batch.commit();
    if (media == null) return;
    try {
      final url = await _upload(chatRef.collection('media').doc(draft.id), media, mediaExt ?? 'bin');
      await msgRef.update({'mediaUrl': url});
    } catch (e) {
      // Don't leave a message whose attachment never arrives.
      await msgRef.update({'deleted': true, 'text': ''}).catchError((Object _) {});
      throw const BackendException('The attachment could not be sent. Check your internet and try again.');
    }
  }

  @override
  Future<void> setTranscript(String chatId, String messageId, String text, String lang) =>
      _messages(chatId).doc(messageId).update(
          {'transcript': text, 'transcriptLang': lang, 'transcriptState': TranscriptState.done.name});

  @override
  Future<void> vote(String chatId, String messageId, int? option) =>
      _messages(chatId).doc(messageId).update({'votes.$_me': option ?? FieldValue.delete()});

  @override
  Future<void> updateLocation(String chatId, String messageId, double lat, double lng, {bool stop = false}) =>
      _messages(chatId).doc(messageId).update({
        'lat': lat,
        'lng': lng,
        if (stop) 'liveUntil': DateTime.now().millisecondsSinceEpoch,
      });

  @override
  Future<void> markDelivered(String chatId) => _stamp(chatId, read: false);

  Future<void> _stamp(String chatId, {required bool read}) async {
    final recent = await _messages(chatId).orderBy('createdAt', descending: true).limit(40).get();
    final batch = _db.batch();
    var any = false;
    for (final d in recent.docs) {
      final m = d.data();
      final done = List.from(m[read ? 'readBy' : 'deliveredTo'] ?? const []).contains(_me);
      if (m['senderId'] == _me || done) continue;
      batch.update(d.reference, {
        if (read) 'readBy': FieldValue.arrayUnion([_me]),
        'deliveredTo': FieldValue.arrayUnion([_me]),
      });
      any = true;
    }
    if (any) await batch.commit();
  }

  @override
  Future<void> react(String chatId, String messageId, String? emoji) =>
      _messages(chatId).doc(messageId).update({
        'reactions.$_me': emoji ?? FieldValue.delete(),
      });

  @override
  Future<void> deleteForEveryone(String chatId, String messageId) =>
      _messages(chatId).doc(messageId).update({
        'deleted': true,
        'text': '',
        'transcript': null,
        'fileName': null,
        'pollOptions': <String>[],
        'lat': null,
        'lng': null,
        'liveUntil': null,
        'mediaUrl': null,
      });

  @override
  Future<void> markRead(String chatId, {bool receipt = true}) async {
    await _chats.doc(chatId).update({'unread.$_me': 0});
    if (receipt) await _stamp(chatId, read: true);
  }

  @override
  Future<void> setTyping(String chatId, bool typing) => _chats.doc(chatId).update({
        'typing.$_me': typing ? FieldValue.serverTimestamp() : FieldValue.delete(),
      });

  // ── Status ──────────────────────────────────────────────────────────────

  @override
  Stream<List<StatusItem>> watchStatuses() => _db
      .collection('statuses')
      .where('audience', arrayContains: _me)
      .where('createdAt', isGreaterThan: Timestamp.fromDate(DateTime.now().subtract(const Duration(hours: 24))))
      .orderBy('createdAt')
      .snapshots()
      .map((q) => q.docs.map((d) => StatusItem.fromMap(d.id, d.data())).toList());

  @override
  Future<void> postStatus(StatusItem status, {Uint8List? media}) async {
    final ref = _db.collection('statuses').doc(status.id);
    // Only people you share a chat with can see your status.
    final chats = await _chats.where('members', arrayContains: _me).get();
    final audience = <String>{
      _me,
      for (final c in chats.docs) ...List<String>.from(c.data()['members'] ?? const []),
    }.toList();
    final data = status.toMap()
      ..['createdAt'] = FieldValue.serverTimestamp()
      ..['audience'] = audience;
    if (media != null) {
      final ext = status.kind == StatusKind.video ? 'mp4' : 'jpg';
      await ref.collection('access').doc('audience').set({'ownerId': _me, 'audience': audience});
      data['mediaUrl'] = await _upload(ref.collection('media').doc(status.id), media, ext);
    }
    await ref.set(data);
  }

  @override
  Future<void> markStatusViewed(String statusId) => _db.collection('statuses').doc(statusId).update({
        'viewers': FieldValue.arrayUnion([_me]),
      });

  @override
  Future<void> deleteStatus(String statusId) => _db.collection('statuses').doc(statusId).delete();

  // ── Calls ───────────────────────────────────────────────────────────────

  CollectionReference<Map<String, dynamic>> get _calls => _db.collection('calls');

  @override
  Stream<CallSession?> incomingCalls() => _calls
      .where('calleeId', isEqualTo: _me)
      .where('state', isEqualTo: CallState.ringing.name)
      .snapshots()
      .map((q) {
        final calls = q.docs
            .map((d) => CallSession.fromMap(d.id, d.data()))
            .where((c) => DateTime.now().difference(c.createdAt).inSeconds < 60)
            .toList();
        return calls.isEmpty ? null : calls.last;
      });

  @override
  Stream<List<CallSession>> watchCallHistory() => _calls
      .where('participants', arrayContains: _me)
      .orderBy('createdAt', descending: true)
      .limit(60)
      .snapshots()
      .map((q) => q.docs.map((d) => CallSession.fromMap(d.id, d.data())).toList());

  @override
  Future<String> createCall({required String peerUid, required bool video, String? chatId}) async {
    final ref = _calls.doc();
    await ref.set({
      'callerId': _me,
      'calleeId': peerUid,
      'participants': [_me, peerUid],
      'chatId': chatId,
      'video': video,
      'state': CallState.ringing.name,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  @override
  Stream<CallSession?> watchCall(String callId) => _calls
      .doc(callId)
      .snapshots()
      .map((s) => s.exists ? CallSession.fromMap(s.id, s.data()!) : null);

  @override
  Future<void> updateCall(String callId, Map<String, dynamic> data) {
    final d = Map<String, dynamic>.from(data);
    for (final k in ['startedAt', 'endedAt']) {
      if (d[k] == true) d[k] = FieldValue.serverTimestamp();
    }
    return _calls.doc(callId).update(d);
  }

  @override
  Future<void> addIceCandidate(String callId, bool fromCaller, Map<String, dynamic> candidate) =>
      _calls.doc(callId).collection(fromCaller ? 'callerIce' : 'calleeIce').add(candidate);

  @override
  Stream<List<Map<String, dynamic>>> watchIceCandidates(String callId, bool fromCaller) => _calls
      .doc(callId)
      .collection(fromCaller ? 'callerIce' : 'calleeIce')
      .snapshots()
      .map((q) => q.docChanges
          .where((c) => c.type == DocumentChangeType.added)
          .map((c) => c.doc.data()!)
          .toList());

  @override
  Future<void> addCaption(String callId, Caption caption) =>
      _calls.doc(callId).collection('captions').doc(caption.id).set({
        ...caption.toMap(),
        'at': FieldValue.serverTimestamp(),
      });

  @override
  Stream<List<Caption>> watchCaptions(String callId) => _calls
      .doc(callId)
      .collection('captions')
      .orderBy('at')
      .snapshots()
      .map((q) => q.docs.map((d) => Caption.fromMap(d.id, d.data())).toList());

  // ── Language ────────────────────────────────────────────────────────────

  @override
  Future<String?> translate(String text, String from, String to) async => null;

  @override
  Future<String?> detectLanguage(String text) async => null;
}

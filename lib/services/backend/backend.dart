import 'dart:typed_data';

import '../../models/models.dart';

/// Everything Zeechat needs from a server.
///
/// * [FirebaseBackend]: the real thing (Firebase Auth + Firestore + Storage +
///   Cloud Functions for WhatsApp OTP, translation and voice transcription).
/// * [DemoBackend]: in-memory stand-in used when Firebase isn't configured, so
///   the app can be run and demoed straight away.
abstract class ZeeBackend {
  bool get isDemo;

  // ── Auth ────────────────────────────────────────────────────────────────
  String? get uid;
  Stream<String?> authState();

  /// Live mode on the free plan: phone number + password (no SMS/WhatsApp code).
  Future<void> signInWithPassword(String e164, String password, {required bool create});

  /// Demo mode: makes a 6-digit code that is shown on screen.
  Future<OtpRequest> sendOtp(String e164);

  /// Verifies the code and signs the user in.
  Future<void> verifyOtp(String e164, String code);
  Future<void> signOut();

  // ── Users ───────────────────────────────────────────────────────────────
  Stream<AppUser?> watchUser(String uid);
  Future<AppUser?> getUser(String uid);
  Future<void> saveProfile({required String name, required String about, required String lang, Uint8List? photo});
  Future<AppUser?> findByPhone(String e164);

  /// People to show in "New chat" (demo directory, or users you already chat with).
  Future<List<AppUser>> suggestedUsers();
  Future<void> setOnline(bool online);

  // ── Chats & messages ────────────────────────────────────────────────────
  Stream<List<Chat>> watchChats();
  Future<String> openDirectChat(String otherUid);
  Future<String> createGroup(String name, List<String> memberUids, Uint8List? photo);
  Future<void> addGroupMembers(String chatId, List<String> uids);
  Future<void> leaveGroup(String chatId);
  Stream<List<Message>> watchMessages(String chatId, {int limit = 300});

  /// Sends [draft]. For voice/image, [media] holds the file bytes.
  Future<void> sendMessage(Message draft, {Uint8List? media, String? mediaExt});
  /// Local file path (or data/http URI) for a message's or status's media.
  Future<String?> resolveMedia(String url, {String? name});
  Future<void> setTranscript(String chatId, String messageId, String text, String lang);
  Future<void> vote(String chatId, String messageId, int? option);
  Future<void> updateLocation(String chatId, String messageId, double lat, double lng, {bool stop = false});
  Future<void> markDelivered(String chatId);
  Future<void> react(String chatId, String messageId, String? emoji);
  Future<void> deleteForEveryone(String chatId, String messageId);
  Future<void> markRead(String chatId, {bool receipt = true});
  Future<void> setTyping(String chatId, bool typing);

  // ── Status ──────────────────────────────────────────────────────────────
  Stream<List<StatusItem>> watchStatuses();
  Future<void> postStatus(StatusItem status, {Uint8List? media});
  Future<void> markStatusViewed(String statusId);
  Future<void> deleteStatus(String statusId);

  // ── Calls (WebRTC signalling + shared captions) ─────────────────────────
  Stream<CallSession?> incomingCalls();
  Stream<List<CallSession>> watchCallHistory();
  Future<String> createCall({required String peerUid, required bool video, String? chatId});
  Stream<CallSession?> watchCall(String callId);
  Future<void> updateCall(String callId, Map<String, dynamic> data);
  Future<void> addIceCandidate(String callId, bool fromCaller, Map<String, dynamic> candidate);
  Stream<List<Map<String, dynamic>>> watchIceCandidates(String callId, bool fromCaller);
  Future<void> addCaption(String callId, Caption caption);
  Stream<List<Caption>> watchCaptions(String callId);

  // ── Language services (server side) ─────────────────────────────────────
  /// Returns null if the server can't translate.
  Future<String?> translate(String text, String from, String to);
  Future<String?> detectLanguage(String text);
}

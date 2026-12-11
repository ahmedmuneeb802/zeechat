import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

DateTime _date(dynamic v) {
  if (v == null) return DateTime.now();
  if (v is DateTime) return v;
  if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
  // Firestore Timestamp (avoid importing cloud_firestore here).
  try {
    return (v as dynamic).toDate() as DateTime;
  } catch (_) {
    return DateTime.now();
  }
}

List<String> _strings(dynamic v) => v == null ? <String>[] : List<String>.from(v as List);

class AppUser {
  final String uid;
  final String phone;
  final String name;
  final String about;
  final String? photoUrl;

  /// The language this person reads and speaks (their "native" language).
  final String lang;
  final bool online;
  final DateTime? lastSeen;

  const AppUser({
    required this.uid,
    required this.phone,
    required this.name,
    this.about = 'Hey there! I am using Zeechat.',
    this.photoUrl,
    this.lang = 'en',
    this.online = false,
    this.lastSeen,
  });

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.characters.first.toUpperCase();
    return (parts[0].characters.first + parts[1].characters.first).toUpperCase();
  }

  Color get color => AppColors.avatarPalette[uid.hashCode.abs() % AppColors.avatarPalette.length];

  AppUser copyWith({String? name, String? about, String? photoUrl, String? lang, bool? online, DateTime? lastSeen}) =>
      AppUser(
        uid: uid,
        phone: phone,
        name: name ?? this.name,
        about: about ?? this.about,
        photoUrl: photoUrl ?? this.photoUrl,
        lang: lang ?? this.lang,
        online: online ?? this.online,
        lastSeen: lastSeen ?? this.lastSeen,
      );

  Map<String, dynamic> toMap() => {
        'phone': phone,
        'name': name,
        'about': about,
        'photoUrl': photoUrl,
        'lang': lang,
      };

  factory AppUser.fromMap(String uid, Map<String, dynamic> m) => AppUser(
        uid: uid,
        phone: m['phone'] ?? '',
        name: m['name'] ?? '',
        about: m['about'] ?? 'Hey there! I am using Zeechat.',
        photoUrl: m['photoUrl'],
        lang: m['lang'] ?? 'en',
        online: m['online'] == true,
        lastSeen: m['lastSeen'] == null ? null : _date(m['lastSeen']),
      );
}

enum MsgType { text, voice, image, video, file, poll, location, call, system }

enum TranscriptState { none, pending, done, failed }

class Message {
  final String id;
  final String chatId;
  final String senderId;
  final MsgType type;

  /// Text body, or image caption.
  final String text;

  /// Detected language of [text] (set by the sender's device).
  final String? lang;
  final String? mediaUrl;

  /// Local file / blob path while a voice note or image is being uploaded.
  final String? localPath;
  final int durationMs;

  /// Speech-to-text of a voice note (made on the server, never an AI voice).
  final String? transcript;
  final String? transcriptLang;
  final TranscriptState transcriptState;

  final String? replyToId;
  final String? replyText;
  final String? replySenderId;
  final Map<String, String> reactions;
  final DateTime createdAt;
  final List<String> deliveredTo;
  final List<String> readBy;
  final bool forwarded;
  final bool deleted;
  final bool callVideo;
  final bool callMissed;
  final bool pending;

  /// Documents and videos.
  final String? fileName;
  final int fileSize;

  /// Polls: options, and the option each member picked (uid -> index).
  final List<String> pollOptions;
  final Map<String, int> votes;

  /// Location; [liveUntil] is set while it is shared live.
  final double? lat;
  final double? lng;
  final DateTime? liveUntil;

  const Message({
    required this.id,
    required this.chatId,
    required this.senderId,
    required this.type,
    this.text = '',
    this.lang,
    this.mediaUrl,
    this.localPath,
    this.durationMs = 0,
    this.transcript,
    this.transcriptLang,
    this.transcriptState = TranscriptState.none,
    this.replyToId,
    this.replyText,
    this.replySenderId,
    this.reactions = const {},
    required this.createdAt,
    this.deliveredTo = const [],
    this.readBy = const [],
    this.forwarded = false,
    this.deleted = false,
    this.callVideo = false,
    this.callMissed = false,
    this.pending = false,
    this.fileName,
    this.fileSize = 0,
    this.pollOptions = const [],
    this.votes = const {},
    this.lat,
    this.lng,
    this.liveUntil,
  });

  static final _url = RegExp(r'((https?://)|(www\.))[^\s<>"]+', caseSensitive: false);

  /// First link in the text, if any.
  String? get link => deleted ? null : _url.firstMatch(text)?.group(0);

  bool get isLive => liveUntil != null && liveUntil!.isAfter(DateTime.now());

  /// One-line summary for chat lists, replies and notifications.
  String get preview => switch (type) {
        MsgType.voice => '🎤 Voice message',
        MsgType.image => text.isEmpty ? '📷 Photo' : '📷 $text',
        MsgType.video => text.isEmpty ? '🎬 Video' : '🎬 $text',
        MsgType.file => '📄 ${fileName ?? 'Document'}',
        MsgType.poll => '📊 $text',
        MsgType.location => liveUntil != null ? '📍 Live location' : '📍 Location',
        MsgType.call => callVideo ? '📹 Video call' : '📞 Voice call',
        _ => text,
      };

  /// Text that can be translated (body or voice transcript).
  String get translatableText => type == MsgType.voice ? (transcript ?? '') : text;
  String? get translatableLang => type == MsgType.voice ? transcriptLang : lang;

  Message copyWith({
    String? mediaUrl,
    String? transcript,
    String? transcriptLang,
    TranscriptState? transcriptState,
    Map<String, String>? reactions,
    List<String>? deliveredTo,
    List<String>? readBy,
    bool? deleted,
    bool? pending,
    String? text,
    String? lang,
    Map<String, int>? votes,
    double? lat,
    double? lng,
    DateTime? liveUntil,
    bool? forwarded,
    String? id,
    String? chatId,
    String? senderId,
    DateTime? createdAt,
    bool clearReply = false,
  }) =>
      Message(
        id: id ?? this.id,
        chatId: chatId ?? this.chatId,
        senderId: senderId ?? this.senderId,
        type: type,
        text: text ?? this.text,
        lang: lang ?? this.lang,
        mediaUrl: mediaUrl ?? this.mediaUrl,
        localPath: localPath,
        durationMs: durationMs,
        transcript: transcript ?? this.transcript,
        transcriptLang: transcriptLang ?? this.transcriptLang,
        transcriptState: transcriptState ?? this.transcriptState,
        replyToId: clearReply ? null : replyToId,
        replyText: clearReply ? null : replyText,
        replySenderId: clearReply ? null : replySenderId,
        reactions: reactions ?? this.reactions,
        createdAt: createdAt ?? this.createdAt,
        deliveredTo: deliveredTo ?? this.deliveredTo,
        readBy: readBy ?? this.readBy,
        forwarded: forwarded ?? this.forwarded,
        deleted: deleted ?? this.deleted,
        callVideo: callVideo,
        callMissed: callMissed,
        pending: pending ?? this.pending,
        fileName: fileName,
        fileSize: fileSize,
        pollOptions: pollOptions,
        votes: votes ?? this.votes,
        lat: lat ?? this.lat,
        lng: lng ?? this.lng,
        liveUntil: liveUntil ?? this.liveUntil,
      );

  Map<String, dynamic> toMap() => {
        'senderId': senderId,
        'type': type.name,
        'text': text,
        'lang': lang,
        'mediaUrl': mediaUrl,
        'durationMs': durationMs,
        'transcript': transcript,
        'transcriptLang': transcriptLang,
        'transcriptState': transcriptState.name,
        'replyToId': replyToId,
        'replyText': replyText,
        'replySenderId': replySenderId,
        'reactions': reactions,
        'deliveredTo': deliveredTo,
        'readBy': readBy,
        'forwarded': forwarded,
        'deleted': deleted,
        'callVideo': callVideo,
        'callMissed': callMissed,
        'fileName': fileName,
        'fileSize': fileSize,
        'pollOptions': pollOptions,
        'votes': votes,
        'lat': lat,
        'lng': lng,
        'liveUntil': liveUntil?.millisecondsSinceEpoch,
      };

  factory Message.fromMap(String chatId, String id, Map<String, dynamic> m) => Message(
        id: id,
        chatId: chatId,
        senderId: m['senderId'] ?? '',
        type: MsgType.values.asNameMap()[m['type']] ?? MsgType.text,
        text: m['text'] ?? '',
        lang: m['lang'],
        mediaUrl: m['mediaUrl'],
        durationMs: (m['durationMs'] ?? 0) as int,
        transcript: m['transcript'],
        transcriptLang: m['transcriptLang'],
        transcriptState: TranscriptState.values.asNameMap()[m['transcriptState']] ?? TranscriptState.none,
        replyToId: m['replyToId'],
        replyText: m['replyText'],
        replySenderId: m['replySenderId'],
        reactions: Map<String, String>.from(m['reactions'] ?? const {}),
        createdAt: _date(m['createdAt']),
        deliveredTo: _strings(m['deliveredTo']),
        readBy: _strings(m['readBy']),
        forwarded: m['forwarded'] == true,
        deleted: m['deleted'] == true,
        callVideo: m['callVideo'] == true,
        callMissed: m['callMissed'] == true,
        fileName: m['fileName'],
        fileSize: (m['fileSize'] as num? ?? 0).toInt(),
        pollOptions: _strings(m['pollOptions']),
        votes: (m['votes'] as Map? ?? const {}).map((k, v) => MapEntry(k as String, (v as num).toInt())),
        lat: (m['lat'] as num?)?.toDouble(),
        lng: (m['lng'] as num?)?.toDouble(),
        liveUntil: m['liveUntil'] == null ? null : _date(m['liveUntil']),
      );
}

class Chat {
  final String id;
  final bool isGroup;
  final String name; // groups only
  final String? photoUrl; // groups only
  final List<String> members;
  final List<String> admins;
  final String lastText;
  final String? lastSenderId;
  final MsgType lastType;
  final DateTime lastAt;
  final Map<String, int> unread;
  final Map<String, DateTime> typing;

  const Chat({
    required this.id,
    required this.isGroup,
    this.name = '',
    this.photoUrl,
    required this.members,
    this.admins = const [],
    this.lastText = '',
    this.lastSenderId,
    this.lastType = MsgType.text,
    required this.lastAt,
    this.unread = const {},
    this.typing = const {},
  });

  String otherId(String me) => members.firstWhere((m) => m != me, orElse: () => me);

  int unreadFor(String uid) => unread[uid] ?? 0;

  /// Users typing in the last 6 seconds, excluding [me].
  List<String> typingUsers(String me) {
    final now = DateTime.now();
    return typing.entries
        .where((e) => e.key != me && now.difference(e.value).inSeconds < 6)
        .map((e) => e.key)
        .toList();
  }

  Chat copyWith({
    String? lastText,
    String? lastSenderId,
    MsgType? lastType,
    DateTime? lastAt,
    Map<String, int>? unread,
    Map<String, DateTime>? typing,
    String? name,
    String? photoUrl,
    List<String>? members,
  }) =>
      Chat(
        id: id,
        isGroup: isGroup,
        name: name ?? this.name,
        photoUrl: photoUrl ?? this.photoUrl,
        members: members ?? this.members,
        admins: admins,
        lastText: lastText ?? this.lastText,
        lastSenderId: lastSenderId ?? this.lastSenderId,
        lastType: lastType ?? this.lastType,
        lastAt: lastAt ?? this.lastAt,
        unread: unread ?? this.unread,
        typing: typing ?? this.typing,
      );

  factory Chat.fromMap(String id, Map<String, dynamic> m) => Chat(
        id: id,
        isGroup: m['isGroup'] == true,
        name: m['name'] ?? '',
        photoUrl: m['photoUrl'],
        members: _strings(m['members']),
        admins: _strings(m['admins']),
        lastText: m['lastText'] ?? '',
        lastSenderId: m['lastSenderId'],
        lastType: MsgType.values.asNameMap()[m['lastType']] ?? MsgType.text,
        lastAt: _date(m['lastAt']),
        unread: Map<String, int>.from(
            (m['unread'] as Map? ?? const {}).map((k, v) => MapEntry(k as String, (v as num).toInt()))),
        typing: (m['typing'] as Map? ?? const {}).map((k, v) => MapEntry(k as String, _date(v))),
      );
}

enum StatusKind { text, image, video }

class StatusItem {
  final String id;
  final String ownerId;
  final StatusKind kind;
  final String text;
  final String? lang;
  final int background;
  final String? mediaUrl;
  final DateTime createdAt;
  final List<String> viewers;

  const StatusItem({
    required this.id,
    required this.ownerId,
    required this.kind,
    this.text = '',
    this.lang,
    this.background = 0xFF12B886,
    this.mediaUrl,
    required this.createdAt,
    this.viewers = const [],
  });

  bool get expired => DateTime.now().difference(createdAt).inHours >= 24;

  StatusItem copyWith({List<String>? viewers, String? mediaUrl}) => StatusItem(
        id: id,
        ownerId: ownerId,
        kind: kind,
        text: text,
        lang: lang,
        background: background,
        mediaUrl: mediaUrl ?? this.mediaUrl,
        createdAt: createdAt,
        viewers: viewers ?? this.viewers,
      );

  Map<String, dynamic> toMap() => {
        'ownerId': ownerId,
        'kind': kind.name,
        'text': text,
        'lang': lang,
        'background': background,
        'mediaUrl': mediaUrl,
        'viewers': viewers,
      };

  factory StatusItem.fromMap(String id, Map<String, dynamic> m) => StatusItem(
        id: id,
        ownerId: m['ownerId'] ?? '',
        kind: StatusKind.values.asNameMap()[m['kind']] ?? StatusKind.text,
        text: m['text'] ?? '',
        lang: m['lang'],
        background: (m['background'] ?? 0xFF12B886) as int,
        mediaUrl: m['mediaUrl'],
        createdAt: _date(m['createdAt']),
        viewers: _strings(m['viewers']),
      );
}

enum CallState { ringing, accepted, declined, ended, missed }

class CallSession {
  final String id;
  final String callerId;
  final String calleeId;
  final String? chatId;
  final bool video;
  final CallState state;
  final Map<String, dynamic>? offer;
  final Map<String, dynamic>? answer;
  final DateTime createdAt;
  final DateTime? startedAt;
  final DateTime? endedAt;

  const CallSession({
    required this.id,
    required this.callerId,
    required this.calleeId,
    this.chatId,
    required this.video,
    required this.state,
    this.offer,
    this.answer,
    required this.createdAt,
    this.startedAt,
    this.endedAt,
  });

  String peerOf(String me) => me == callerId ? calleeId : callerId;

  Duration get duration =>
      startedAt == null ? Duration.zero : (endedAt ?? DateTime.now()).difference(startedAt!);

  factory CallSession.fromMap(String id, Map<String, dynamic> m) => CallSession(
        id: id,
        callerId: m['callerId'] ?? '',
        calleeId: m['calleeId'] ?? '',
        chatId: m['chatId'],
        video: m['video'] == true,
        state: CallState.values.asNameMap()[m['state']] ?? CallState.ended,
        offer: (m['offer'] as Map?)?.cast<String, dynamic>(),
        answer: (m['answer'] as Map?)?.cast<String, dynamic>(),
        createdAt: _date(m['createdAt']),
        startedAt: m['startedAt'] == null ? null : _date(m['startedAt']),
        endedAt: m['endedAt'] == null ? null : _date(m['endedAt']),
      );

  CallSession copyWith({CallState? state, DateTime? startedAt, DateTime? endedAt}) => CallSession(
        id: id,
        callerId: callerId,
        calleeId: calleeId,
        chatId: chatId,
        video: video,
        state: state ?? this.state,
        offer: offer,
        answer: answer,
        createdAt: createdAt,
        startedAt: startedAt ?? this.startedAt,
        endedAt: endedAt ?? this.endedAt,
      );
}

/// One spoken sentence in a call, shared as text with the other person.
class Caption {
  final String id;
  final String speakerId;
  final String text;
  final String lang;
  final DateTime at;

  /// Translation made on the speaker's phone for the listener (saves a request).
  final String? translation;
  final String? translationLang;
  const Caption({
    required this.id,
    required this.speakerId,
    required this.text,
    required this.lang,
    required this.at,
    this.translation,
    this.translationLang,
  });

  Map<String, dynamic> toMap() => {
        'speakerId': speakerId,
        'text': text,
        'lang': lang,
        'translation': ?translation,
        'translationLang': ?translationLang,
      };

  factory Caption.fromMap(String id, Map<String, dynamic> m) => Caption(
        id: id,
        speakerId: m['speakerId'] ?? '',
        text: m['text'] ?? '',
        lang: m['lang'] ?? 'en',
        at: _date(m['at']),
        translation: m['translation'],
        translationLang: m['translationLang'],
      );
}

/// Result of asking the server to send an OTP.
class OtpRequest {
  final String phone;
  final String channel; // always 'demo' (live sign-in uses a password)
  /// Only in demo mode: the code is shown on screen instead of sent.
  final String? demoCode;
  const OtpRequest({required this.phone, required this.channel, this.demoCode});
}

class BackendException implements Exception {
  final String message;
  const BackendException(this.message);
  @override
  String toString() => message;
}

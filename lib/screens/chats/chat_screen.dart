import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../core/theme/app_theme.dart';
import '../../core/transitions.dart';
import '../../data/languages.dart';
import '../../models/models.dart';
import '../../services/ai_service.dart';
import '../../services/audio_service.dart';
import '../../services/backend/backend.dart';
import '../../services/live_location.dart';
import '../../services/media_store.dart';
import '../../services/session.dart';
import '../../services/settings_controller.dart';
import '../../services/sound_service.dart';
import '../../services/translation_service.dart';
import '../../widgets/avatars.dart';
import '../../widgets/common.dart';
import '../../widgets/emoji_sheet.dart';
import '../../widgets/translation_widgets.dart';
import '../home_shell.dart';
import '../ai/zee_ai_screen.dart';
import 'chat_info_screen.dart';
import 'message_bubble.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.chatId});
  final String chatId;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _uuid = const Uuid();
  late final ZeeBackend _backend;
  late final Stream<List<Message>> _stream;
  late final VoiceRecorder _recorder;
  late final bool _receipts;
  StreamSubscription? _readSub;
  Message? _replyTo;
  DateTime _lastTyping = DateTime(2000);
  bool _recordLocked = false;
  List<Message> _messages = const [];

  @override
  void initState() {
    super.initState();
    // Read providers here, never lazily: dispose() must not touch context.
    _backend = context.read<ZeeBackend>();
    _recorder = context.read<VoiceRecorder>();
    _receipts = context.read<SettingsController>().readReceipts;
    _stream = _backend.watchMessages(widget.chatId);
    _markRead();
    // Mark new incoming messages as read while the chat is open.
    _readSub = _stream.listen((msgs) {
      if (mounted) setState(() => _messages = msgs);
      final me = _backend.uid;
      if (msgs.isNotEmpty && msgs.first.senderId != me && !msgs.first.readBy.contains(me)) {
        _markRead();
      }
    });
  }

  @override
  void dispose() {
    _readSub?.cancel();
    if (_recorder.recording) _recorder.cancel();
    _backend.setTyping(widget.chatId, false).catchError((_) {});
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _markRead() {
    _backend.markRead(widget.chatId, receipt: _receipts).catchError((Object e) => debugPrint('markRead: $e'));
  }

  int _sending = 0;
  final _scroll = ScrollController();

  /// Sends with progress, sound and a clear error.
  Future<bool> _send(Message draft, {Uint8List? media, String? ext}) async {
    if (media != null && media.length > maxMediaBytes) {
      showSnack(context, 'Too big: files can be up to ${fileSizeLabel(maxMediaBytes)}');
      return false;
    }
    setState(() {
      _replyTo = null;
      if (media != null) _sending++;
    });
    try {
      await _backend.sendMessage(draft, media: media, mediaExt: ext);
      Sounds.sent();
      return true;
    } catch (e) {
      debugPrint('send failed: $e');
      if (mounted) showSnack(context, e is BackendException ? e.message : 'Not sent. Check your internet and try again.');
      return false;
    } finally {
      if (mounted && media != null) setState(() => _sending--);
    }
  }

  void _react(Message m, String? emoji) {
    if (emoji != null) Sounds.react();
    HapticFeedback.lightImpact();
    _backend.react(widget.chatId, m.id, emoji).catchError((Object e) => debugPrint('react: $e'));
  }

  void _onTyping(String v) {
    setState(() {});
    final now = DateTime.now();
    if (v.isNotEmpty && now.difference(_lastTyping).inSeconds > 3) {
      _lastTyping = now;
      _backend.setTyping(widget.chatId, true).catchError((_) {});
    }
  }

  Message _draft(MsgType type, {String text = '', String? lang}) {
    final r = _replyTo;
    return Message(
      id: _uuid.v4(),
      chatId: widget.chatId,
      senderId: _backend.uid!,
      type: type,
      text: text,
      lang: lang,
      createdAt: DateTime.now(),
      replyToId: r?.id,
      replyText: r == null ? null : _previewOf(r),
      replySenderId: r?.senderId,
    );
  }

  static String _previewOf(Message m) => m.preview;

  Future<void> _sendText() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    HapticFeedback.lightImpact();
    _input.clear();
    final me = context.read<Session>().me;
    final lang = await context.read<TranslationService>().detect(text, userLang: me?.lang);
    final draft = _draft(MsgType.text, text: text, lang: lang ?? me?.lang);
    if (!mounted) return;
    await _send(draft);
  }

  Future<void> _sendImage(ImageSource source) async {
    try {
      final file = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 78);
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      final caption = await _captionDialog(bytes);
      if (caption == null || !mounted) return;
      final me = context.read<Session>().me;
      final lang = caption.isEmpty ? null : await context.read<TranslationService>().detect(caption, userLang: me?.lang);
      final draft = _draft(MsgType.image, text: caption, lang: lang);
      if (!mounted) return;
      await _send(draft, media: bytes, ext: 'jpg');
    } catch (e) {
      if (mounted) showSnack(context, 'Could not send photo');
    }
  }

  Future<String?> _captionDialog(Uint8List bytes) {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        contentPadding: const EdgeInsets.all(12),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          ClipRRect(borderRadius: BorderRadius.circular(16), child: Image.memory(bytes, height: 260, fit: BoxFit.cover)),
          const SizedBox(height: 12),
          TextField(controller: ctrl, decoration: const InputDecoration(hintText: 'Add a caption…')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            icon: const Icon(Icons.send_rounded),
            label: const Text('Send'),
          ),
        ],
      ),
    );
  }

  // ── Voice notes ──────────────────────────────────────────────────────────

  Future<void> _startRecording({required bool locked}) async {
    HapticFeedback.mediumImpact();
    context.read<VoicePlayer>().stop();
    final ok = await _recorder.start();
    if (!ok && mounted) {
      showSnack(context, 'Microphone permission is needed for voice messages');
      return;
    }
    if (mounted) setState(() => _recordLocked = locked);
  }

  Future<void> _stopRecording({bool send = true}) async {
    if (!send) {
      await _recorder.cancel();
      setState(() => _recordLocked = false);
      return;
    }
    final voice = await _recorder.stop();
    setState(() => _recordLocked = false);
    if (voice == null || !mounted) return;
    HapticFeedback.lightImpact();
    final me = context.read<Session>().me;
    final r = _draft(MsgType.voice, lang: me?.lang);
    final draft = Message(
      id: r.id,
      chatId: r.chatId,
      senderId: r.senderId,
      type: MsgType.voice,
      lang: me?.lang,
      localPath: voice.path,
      durationMs: voice.duration.inMilliseconds,
      createdAt: r.createdAt,
      replyToId: r.replyToId,
      replyText: r.replyText,
      replySenderId: r.replySenderId,
    );
    // Live: write the text while the recording uploads, so receivers can read and
    // translate it as soon as possible.
    final text = _backend.isDemo ? null : context.read<AiService>().transcribe(draft, voice.path, lang: me?.lang ?? 'en');
    if (!await _send(draft, media: voice.bytes, ext: 'wav') || text == null) return;
    final t = await text;
    if (t != null) _backend.setTranscript(draft.chatId, draft.id, t.$1, t.$2).ignore();
  }

  // ── Message actions ─────────────────────────────────────────────────────

  void _actions(Message m, GlobalKey<TranslatableTextState> trKey) {
    HapticFeedback.mediumImpact();
    final settings = context.read<SettingsController>();
    final me = _backend.uid;
    final mine = m.senderId == me;
    if (m.deleted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SizedBox(
              width: double.infinity,
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                for (final (i, e) in quickReactions.indexed)
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: Duration(milliseconds: 260 + i * 45),
                    curve: Curves.easeOutBack,
                    builder: (_, v, c) => Transform.scale(scale: v, child: c),
                    child: Pressable(
                      onTap: () {
                        Navigator.pop(ctx);
                        _react(m, m.reactions[me] == e ? null : e);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: m.reactions[me] == e ? AppColors.primary.withValues(alpha: 0.25) : null,
                          shape: BoxShape.circle,
                        ),
                        child: Text(e, style: const TextStyle(fontSize: 27)),
                      ),
                    ),
                  ),
                IconButton.filledTonal(
                  tooltip: 'More emoji',
                  onPressed: () async {
                    Navigator.pop(ctx);
                    final e = await showEmojiSheet(context);
                    if (e != null && mounted) _react(m, e);
                  },
                  icon: const Icon(Icons.add_rounded),
                ),
              ]),
            ),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.reply_rounded),
            title: const Text('Reply'),
            onTap: () {
              Navigator.pop(ctx);
              setState(() => _replyTo = m);
              _focus.requestFocus();
            },
          ),
          if (!mine && trKey.currentState?.needsTranslation == true)
            ListTile(
              leading: const Icon(Icons.translate_rounded),
              title: Text(trKey.currentState!.showingTranslation ? 'Show original' : 'Translate'),
              onTap: () {
                Navigator.pop(ctx);
                trKey.currentState?.toggle();
              },
            ),
          if (m.translatableText.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.copy_rounded),
              title: const Text('Copy'),
              onTap: () {
                Clipboard.setData(ClipboardData(text: m.translatableText));
                Navigator.pop(ctx);
                showSnack(context, 'Copied');
              },
            ),
          ListTile(
            leading: Icon(settings.starred.contains(m.id) ? Icons.star_rounded : Icons.star_outline_rounded),
            title: Text(settings.starred.contains(m.id) ? 'Unstar' : 'Star'),
            onTap: () {
              settings.toggleStar(m.id);
              Navigator.pop(ctx);
            },
          ),
          if (const {MsgType.text, MsgType.image, MsgType.video, MsgType.file}.contains(m.type))
            ListTile(
              leading: const Icon(Icons.shortcut_rounded),
              title: const Text('Forward'),
              onTap: () {
                Navigator.pop(ctx);
                _forward(m);
              },
            ),
          if (m.translatableText.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.auto_awesome_rounded, color: AppColors.violet),
              title: const Text('Ask Zee AI'),
              onTap: () {
                Navigator.pop(ctx);
                Navigator.of(context).push(Routes.sharedAxis(ZeeAiScreen(prompt: 'About this message: "${m.translatableText}"\n')));
              },
            ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
            title: const Text('Delete for me', style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700)),
            onTap: () {
              Navigator.pop(ctx);
              settings.hideMessage(m.id);
            },
          ),
          if (mine && DateTime.now().difference(m.createdAt).inHours < 48)
            ListTile(
              leading: const Icon(Icons.delete_forever_rounded, color: AppColors.danger),
              title: const Text('Delete for everyone', style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700)),
              onTap: () {
                Navigator.pop(ctx);
                _deleteForAll(m);
              },
            ),
          const SizedBox(height: 10),
        ])),
      ),
    );
  }

  Future<void> _deleteForAll(Message m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete for everyone?'),
        content: const Text('This can’t be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      if (LiveLocation.isSharing(m.id)) await LiveLocation.stop(_backend, m);
      await _backend.deleteForEveryone(widget.chatId, m.id);
    } catch (_) {
      if (mounted) showSnack(context, 'Could not delete. Check your internet.');
    }
  }

  Future<void> _forward(Message m) async {
    final session = context.read<Session>();
    final target = await showModalBottomSheet<Chat>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SizedBox(
        height: MediaQuery.sizeOf(ctx).height * 0.6,
        child: ListView(children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text('Forward to…', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
          ),
          for (final c in session.chats)
            ListTile(
              leading: ChatAvatar(chat: c, size: 44, showOnline: false),
              title: Text(session.chatTitle(c)),
              onTap: () => Navigator.pop(ctx, c),
            ),
        ]),
      ),
    );
    if (target == null || !mounted) return;
    Uint8List? bytes;
    String? ext;
    if (m.mediaUrl != null) {
      final path = await _backend.resolveMedia(m.mediaUrl!);
      if (path == null) {
        if (mounted) showSnack(context, 'Could not load this attachment');
        return;
      }
      bytes = await XFile(path).readAsBytes();
      ext = m.type == MsgType.file ? (m.fileName ?? 'x.bin').split('.').last : m.type == MsgType.video ? 'mp4' : 'jpg';
      if (!mounted) return;
    }
    final ok = await _send(
      Message(
        id: _uuid.v4(),
        chatId: target.id,
        senderId: _backend.uid!,
        type: m.type,
        text: m.text,
        lang: m.lang,
        fileName: m.fileName,
        fileSize: m.fileSize,
        forwarded: true,
        createdAt: DateTime.now(),
      ),
      media: bytes,
      ext: ext,
    );
    if (!ok) return;
    if (mounted) showSnack(context, 'Forwarded to ${session.chatTitle(target)}');
  }

  // ── Build ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final session = context.watch<Session>();
    final settings = context.watch<SettingsController>();
    final chat = session.chat(widget.chatId);
    if (chat == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    }
    final me = session.uid;
    final myLang = session.me?.lang ?? 'en';
    final peer = session.peer(chat);
    final typing = chat.typingUsers(me);
    final title = session.chatTitle(chat);

    String subtitle;
    if (typing.isNotEmpty) {
      subtitle = chat.isGroup ? '${session.nameOf(typing.first).split(' ').first} is typing…' : 'typing…';
    } else if (chat.isGroup) {
      subtitle = chat.members.map((m) => session.nameOf(m).split(' ').first).join(', ');
    } else {
      subtitle = peer == null ? '' : lastSeenLabel(peer);
    }

    return Scaffold(
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: ListenableBuilder(
        listenable: _scroll,
        builder: (_, _) => AnimatedScale(
          scale: _scroll.hasClients && _scroll.offset > 500 ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 64),
            child: FloatingActionButton.small(
              heroTag: null,
              tooltip: 'Latest message',
              onPressed: () => _scroll.animateTo(0, duration: const Duration(milliseconds: 400), curve: Curves.easeOutCubic),
              child: const Icon(Icons.keyboard_arrow_down_rounded),
            ),
          ),
        ),
      ),
      appBar: AppBar(
        titleSpacing: 0,
        title: GestureDetector(
          onTap: () => Navigator.of(context).push(Routes.sharedAxis(ChatInfoScreen(chatId: chat.id))),
          child: Row(children: [
            Hero(tag: 'avatar-${chat.id}', child: ChatAvatar(chat: chat, size: 40, showOnline: false)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: Text(
                    subtitle,
                    key: ValueKey(subtitle),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: typing.isNotEmpty || (peer?.online ?? false) ? AppColors.primary : p.textMuted,
                    ),
                  ),
                ),
              ]),
            ),
          ]),
        ),
        actions: [
          if (!chat.isGroup) ...[
            IconButton(
              onPressed: () => startCall(context, peerUid: peer?.uid ?? chat.otherId(me), video: true, chatId: chat.id),
              icon: const Icon(Icons.videocam_rounded),
            ),
            IconButton(
              onPressed: () => startCall(context, peerUid: peer?.uid ?? chat.otherId(me), video: false, chatId: chat.id),
              icon: const Icon(Icons.call_rounded),
            ),
          ],
          IconButton(
            tooltip: 'Translation for this chat',
            onPressed: () => showChatTranslationSheet(
              context,
              chatId: chat.id,
              title: title,
              convLang: conversationLanguage(_messages, me, myLang),
              myLang: myLang,
            ),
            icon: Icon(Icons.translate_rounded,
                color: settings.modeFor(chat.id) == TrMode.off ? p.textMuted : AppColors.primary),
          ),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: Builder(
            builder: (context) {
              final all = _messages.where((m) => !settings.isHidden(m.id)).toList();
              final convLang = conversationLanguage(all, me, myLang);
              final setting = settings.targetFor(chat.id);
              final ctx = BubbleContext(
                me: me,
                myLang: myLang,
                isGroup: chat.isGroup,
                mode: settings.modeFor(chat.id),
                targetFor: (src) => resolveTarget(setting, src: src, convLang: convLang, myLang: myLang),
                showTranscripts: settings.voiceTranscripts,
                memberCount: chat.members.length,
              );
              return Column(children: [
                _TranslationBanner(
                  mode: ctx.mode,
                  target: describeTarget(setting, convLang: convLang, myLang: myLang),
                  onTap: () => showChatTranslationSheet(
                    context,
                    chatId: chat.id,
                    title: title,
                    convLang: convLang,
                    myLang: myLang,
                  ),
                ),
                Expanded(
                  child: CustomPaint(painter: _Wallpaper(p.textMuted.withValues(alpha: .07)), child: ListView.builder(
                    reverse: true,
                    controller: _scroll,
                    padding: const EdgeInsets.only(top: 8, bottom: 8),
                    physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                    itemCount: all.length + 1,
                    itemBuilder: (_, i) {
                      if (i == 0) {
                        return AnimatedSize(
                          duration: const Duration(milliseconds: 250),
                          child: typing.isEmpty
                              ? const SizedBox(width: double.infinity)
                              : Align(
                                  alignment: Alignment.centerLeft,
                                  child: Container(
                                    margin: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                    decoration: BoxDecoration(color: p.bubbleThem, borderRadius: BorderRadius.circular(20)),
                                    child: const TypingDots(),
                                  ),
                                ),
                        );
                      }
                      final idx = i - 1;
                      final m = all[idx];
                      final older = idx + 1 < all.length ? all[idx + 1] : null;
                      final newDay = older == null || !_sameDay(older.createdAt, m.createdAt);
                      final showTail = newDay || older.senderId != m.senderId || older.type == MsgType.system;
                      return Column(children: [
                        if (newDay) _DayChip(date: m.createdAt),
                        _SpringIn(
                          key: ValueKey('spring${m.id}'),
                          animate: idx < 2,
                          child: MessageBubble(
                            key: ValueKey(m.id),
                            message: m,
                            ctx: ctx,
                            showTail: showTail,
                            starred: settings.starred.contains(m.id),
                            onLongPress: (k) => _actions(m, k),
                            onReply: () {
                              HapticFeedback.selectionClick();
                              setState(() => _replyTo = m);
                              _focus.requestFocus();
                            },
                            onDoubleTap: () => _react(m, m.reactions[me] == '❤️' ? null : '❤️'),
                          ),
                        ),
                      ]);
                    },
                  )),
                ),
              ]);
            },
          ),
        ),
        if (_sending > 0) const LinearProgressIndicator(minHeight: 3, color: AppColors.primary),
        _composer(context, chat),
      ]),
    );
  }

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  Widget _composer(BuildContext context, Chat chat) {
    final p = Palette.of(context);
    final rec = context.watch<VoiceRecorder>();
    final session = context.read<Session>();
    final hasText = _input.text.trim().isNotEmpty;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: _replyTo == null
                ? const SizedBox(width: double.infinity)
                : Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: const Border(left: BorderSide(color: AppColors.primary, width: 4)),
                    ),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(session.nameOf(_replyTo!.senderId),
                              style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700)),
                          Text(_previewOf(_replyTo!), maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: p.textMuted)),
                        ]),
                      ),
                      IconButton(onPressed: () => setState(() => _replyTo = null), icon: const Icon(Icons.close_rounded)),
                    ]),
                  ),
          ),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                transitionBuilder: (c, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                    position: Tween(begin: const Offset(0.15, 0), end: Offset.zero).animate(a),
                    child: c,
                  ),
                ),
                child: rec.recording
                    ? Container(
                        key: const ValueKey('rec'),
                        height: 52,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(26)),
                        child: Row(children: [
                          IconButton(
                            onPressed: () => _stopRecording(send: false),
                            icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
                          ),
                          const _BlinkDot(),
                          const SizedBox(width: 8),
                          Text(_fmt(rec.elapsed), style: const TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ClipRect(
                              child: Waveform(level: rec.level, color: AppColors.primary, bars: 22, height: 26),
                            ),
                          ),
                          if (!_recordLocked)
                            Text('Release to send', style: TextStyle(color: p.textMuted, fontSize: 11.5)),
                          const SizedBox(width: 6),
                        ]),
                      )
                    : Container(
                        key: const ValueKey('text'),
                        decoration: BoxDecoration(
                          color: p.surface,
                          borderRadius: BorderRadius.circular(26),
                          border: Border.all(color: p.border),
                        ),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          IconButton(
                            onPressed: () => _attachSheet(),
                            icon: Icon(Icons.add_circle_outline_rounded, color: p.textMuted),
                          ),
                          Expanded(
                            child: TextField(
                              controller: _input,
                              focusNode: _focus,
                              onChanged: _onTyping,
                              minLines: 1,
                              maxLines: 5,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: const InputDecoration(
                                hintText: 'Message',
                                filled: false,
                                contentPadding: EdgeInsets.symmetric(vertical: 14),
                              ),
                            ),
                          ),
                          if (!hasText)
                            IconButton(
                              onPressed: () => _sendImage(ImageSource.camera),
                              icon: Icon(Icons.photo_camera_outlined, color: p.textMuted),
                            ),
                        ]),
                      ),
              ),
            ),
            const SizedBox(width: 6),
            GestureDetector(
              onLongPressStart: hasText || rec.recording ? null : (_) => _startRecording(locked: false),
              onLongPressEnd: hasText ? null : (_) => !_recordLocked && rec.recording ? _stopRecording() : null,
              child: GradientButton(
                size: 52,
                icon: hasText || rec.recording ? Icons.send_rounded : Icons.mic_rounded,
                onTap: () {
                  if (hasText) {
                    _sendText();
                  } else if (rec.recording) {
                    _stopRecording();
                  } else {
                    _startRecording(locked: true);
                  }
                },
              ),
            ),
          ]),
        ]),
      ),
    );
  }

  static String _fmt(Duration d) =>
      '${d.inMinutes}:${d.inSeconds.remainder(60).toString().padLeft(2, '0')}';

  void _attachSheet() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: SizedBox(width: double.infinity, child: Wrap(
            alignment: WrapAlignment.spaceAround,
            spacing: 26,
            runSpacing: 20,
            children: [
              for (final (icon, label, color, act) in <(IconData, String, Color, VoidCallback)>[
                (Icons.photo_rounded, 'Photo', AppColors.violet, () => _sendImage(ImageSource.gallery)),
                (Icons.photo_camera_rounded, 'Camera', AppColors.pink, () => _sendImage(ImageSource.camera)),
                (Icons.videocam_rounded, 'Video', AppColors.danger, _sendVideo),
                (Icons.insert_drive_file_rounded, 'Document', AppColors.secondary, _sendFile),
                (Icons.poll_rounded, 'Poll', AppColors.amber, _createPoll),
                (Icons.location_on_rounded, 'Location', AppColors.success, _shareLocation),
              ])
                SizedBox(
                  width: 78,
                  child: _AttachButton(
                    icon: icon,
                    label: label,
                    color: color,
                    onTap: () {
                      Navigator.pop(ctx);
                      act();
                    },
                  ),
                ),
            ],
          )),
        ),
      ),
    );
  }

  Message _attachment(MsgType type, {String text = '', String? name, int size = 0}) {
    final d = _draft(type, text: text);
    return Message(
      id: d.id,
      chatId: d.chatId,
      senderId: d.senderId,
      type: type,
      text: text,
      fileName: name,
      fileSize: size,
      createdAt: d.createdAt,
      replyToId: d.replyToId,
      replyText: d.replyText,
      replySenderId: d.replySenderId,
    );
  }

  Future<void> _sendVideo() async {
    try {
      final f = await ImagePicker().pickVideo(source: ImageSource.gallery, maxDuration: const Duration(minutes: 1));
      if (f == null || !mounted) return;
      if (await f.length() > maxMediaBytes) {
        if (mounted) showSnack(context, 'Too big: videos can be up to ${fileSizeLabel(maxMediaBytes)}');
        return;
      }
      final bytes = await f.readAsBytes();
      if (!mounted) return;
      await _send(_attachment(MsgType.video, name: f.name, size: bytes.length), media: bytes, ext: 'mp4');
    } catch (e) {
      if (mounted) showSnack(context, 'Could not send the video');
    }
  }

  Future<void> _sendFile() async {
    try {
      final picked = await FilePicker.pickFiles();
      if (picked.isEmpty || !mounted) return;
      for (final f in picked) {
        if ((await f.length() ?? 0) > maxMediaBytes) {
          if (mounted) showSnack(context, '${f.name} is bigger than ${fileSizeLabel(maxMediaBytes)}');
          continue;
        }
        final bytes = await f.readAsBytes();
        if (!mounted) return;
        final ext = (f.extension ?? 'bin').replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
        await _send(_attachment(MsgType.file, name: f.name, size: bytes.length), media: bytes, ext: ext.isEmpty ? 'bin' : ext);
      }
    } catch (e) {
      debugPrint('file: $e');
      if (mounted) showSnack(context, 'Could not send the document');
    }
  }

  Future<void> _createPoll() async {
    final r = await showModalBottomSheet<(String, List<String>)>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _PollSheet(),
    );
    if (r == null || !mounted) return;
    final d = _draft(MsgType.poll);
    await _send(Message(
      id: d.id,
      chatId: d.chatId,
      senderId: d.senderId,
      type: MsgType.poll,
      text: r.$1,
      pollOptions: r.$2,
      createdAt: d.createdAt,
    ));
  }

  Future<void> _shareLocation() async {
    final minutes = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.my_location_rounded, color: AppColors.success),
            title: const Text('Send my current location'),
            onTap: () => Navigator.pop(ctx, 0),
          ),
          for (final (t, n) in const [('15 minutes', 15), ('1 hour', 60), ('8 hours', 480)])
            ListTile(
              leading: const Icon(Icons.share_location_rounded, color: AppColors.secondary),
              title: Text('Share live location for $t'),
              subtitle: const Text('Updates while Zeechat is open'),
              onTap: () => Navigator.pop(ctx, n),
            ),
        ]),
      ),
    );
    if (minutes == null || !mounted) return;
    showSnack(context, 'Finding your location…');
    try {
      final pos = await LiveLocation.current();
      if (!mounted) return;
      final d = _draft(MsgType.location);
      final m = Message(
        id: d.id,
        chatId: d.chatId,
        senderId: d.senderId,
        type: MsgType.location,
        lat: pos.latitude,
        lng: pos.longitude,
        liveUntil: minutes == 0 ? null : DateTime.now().add(Duration(minutes: minutes)),
        createdAt: d.createdAt,
      );
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      if (await _send(m) && minutes > 0) LiveLocation.start(_backend, m);
    } catch (e) {
      if (mounted) showSnack(context, e is BackendException ? e.message : 'Could not get your location');
    }
  }
}

class _PollSheet extends StatefulWidget {
  const _PollSheet();

  @override
  State<_PollSheet> createState() => _PollSheetState();
}

class _PollSheetState extends State<_PollSheet> {
  final _q = TextEditingController();
  final _o = [TextEditingController(), TextEditingController()];

  @override
  void dispose() {
    for (final c in [_q, ..._o]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final options = _o.map((c) => c.text.trim()).where((t) => t.isNotEmpty).toSet().toList();
    final ok = _q.text.trim().isNotEmpty && options.length >= 2;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Create poll', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          TextField(controller: _q, onChanged: (_) => setState(() {}), maxLength: 120, decoration: const InputDecoration(hintText: 'Ask a question')),
          for (final (i, c) in _o.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextField(controller: c, onChanged: (_) => setState(() {}), decoration: InputDecoration(hintText: 'Option ${i + 1}')),
            ),
          if (_o.length < 8)
            TextButton.icon(
              onPressed: () => setState(() => _o.add(TextEditingController())),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add option'),
            ),
          const SizedBox(height: 8),
          PrimaryButton(label: 'Send poll', onTap: ok ? () => Navigator.pop(context, (_q.text.trim(), options)) : null),
        ]),
      ),
    );
  }
}

/// Faint pattern behind the messages.
class _Wallpaper extends CustomPainter {
  const _Wallpaper(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    var row = 0;
    for (double y = 20; y < size.height; y += 54, row++) {
      for (double x = row.isEven ? 18 : 48; x < size.width; x += 60) {
        if ((x ~/ 60 + row) % 3 == 0) {
          canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x - 9, y - 7, 18, 13), const Radius.circular(5)), paint);
        } else {
          canvas.drawCircle(Offset(x, y), (x ~/ 60 + row) % 3 == 1 ? 3 : 6, paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_Wallpaper old) => old.color != color;
}

class _AttachButton extends StatelessWidget {
  const _AttachButton({required this.icon, required this.label, required this.color, required this.onTap});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: Column(children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Icon(icon, color: Colors.white, size: 28),
          ),
          const SizedBox(height: 6),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        ]),
      );
}

class _TranslationBanner extends StatelessWidget {
  const _TranslationBanner({required this.mode, required this.target, required this.onTap});
  final TrMode mode;
  final String target;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final label = switch (mode) {
      TrMode.off => 'Translation off',
      TrMode.manual => 'Auto-detect on · Translate to $target',
      TrMode.auto => 'Auto-translating to $target',
    };
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: (mode == TrMode.off ? p.surfaceAlt : AppColors.primary.withValues(alpha: 0.1)),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(mode == TrMode.auto ? Icons.auto_awesome_rounded : Icons.translate_rounded,
              size: 14, color: mode == TrMode.off ? p.textMuted : AppColors.primary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: mode == TrMode.off ? p.textMuted : AppColors.primary)),
          ),
        ]),
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({required this.date});
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final label = timeLabel(date);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: BorderRadius.circular(12)),
      child: Text(label.contains(':') ? 'Today' : label,
          style: TextStyle(color: p.textMuted, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

/// Springs a new message into place.
class _SpringIn extends StatelessWidget {
  const _SpringIn({super.key, required this.child, required this.animate});
  final Widget child;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    // Always the same widget tree, so bubble state (open translations) survives
    // when the message moves down the list.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: animate ? 0 : 1, end: 1),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutBack,
      builder: (_, v, c) => Opacity(
        opacity: v.clamp(0, 1),
        child: Transform.translate(offset: Offset(0, (1 - v) * 24), child: Transform.scale(scale: 0.9 + 0.1 * v, child: c)),
      ),
      child: child,
    );
  }
}

class _BlinkDot extends StatefulWidget {
  const _BlinkDot();

  @override
  State<_BlinkDot> createState() => _BlinkDotState();
}

class _BlinkDotState extends State<_BlinkDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _c,
        child: Container(width: 10, height: 10, decoration: const BoxDecoration(color: AppColors.danger, shape: BoxShape.circle)),
      );
}

/// Helper used by other screens.
extension LanguageName on String {
  String get languageName => Languages.byCode(this).name;
}

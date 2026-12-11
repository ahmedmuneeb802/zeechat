import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../models/models.dart';
import '../../services/ai_service.dart';
import '../../services/audio_service.dart';
import '../../services/backend/backend.dart';
import '../../services/live_location.dart';
import '../../services/media_store.dart';
import '../../services/session.dart';
import '../../services/settings_controller.dart';
import '../../widgets/avatars.dart';
import '../../widgets/media_widgets.dart';
import '../../widgets/translation_widgets.dart';

/// Shared translation context for every bubble in a chat.
class BubbleContext {
  final String me;
  final String myLang;
  final bool isGroup;
  final TrMode mode;
  final String Function(String src) targetFor;
  final bool showTranscripts;
  final int memberCount;
  const BubbleContext({
    required this.me,
    required this.myLang,
    required this.isGroup,
    required this.mode,
    required this.targetFor,
    required this.showTranscripts,
    required this.memberCount,
  });
}

class MessageBubble extends StatefulWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.ctx,
    required this.onLongPress,
    required this.onReply,
    required this.onDoubleTap,
    this.showTail = true,
    this.starred = false,
  });

  final Message message;
  final BubbleContext ctx;
  final void Function(GlobalKey<TranslatableTextState> tr) onLongPress;
  final VoidCallback onReply;
  final VoidCallback onDoubleTap;
  final bool showTail;
  final bool starred;

  @override
  State<MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<MessageBubble> {
  final _trKey = GlobalKey<TranslatableTextState>();
  double _drag = 0;

  Message get m => widget.message;
  bool get _visual => !m.deleted && (m.type == MsgType.image || m.type == MsgType.video);
  bool get mine => m.senderId == widget.ctx.me;

  @override
  Widget build(BuildContext context) {
    if (m.type == MsgType.system) return _system(context);
    if (m.type == MsgType.call) return _call(context);

    final p = Palette.of(context);
    final session = context.watch<Session>();
    final maxW = MediaQuery.sizeOf(context).width * (_visual ? 0.7 : 0.8);
    final fg = mine ? Colors.white : p.text;
    final muted = mine ? Colors.white70 : p.textMuted;

    final bubble = Container(
      constraints: BoxConstraints(maxWidth: maxW, minWidth: 90),
      padding: EdgeInsets.fromLTRB(_visual ? 4 : 12, _visual ? 4 : 8,
          _visual ? 4 : 12, 6),
      decoration: BoxDecoration(
        gradient: mine ? AppColors.brandGradient : null,
        color: mine ? null : p.bubbleThem,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(20),
          topRight: const Radius.circular(20),
          bottomLeft: Radius.circular(mine || !widget.showTail ? 20 : 6),
          bottomRight: Radius.circular(!mine || !widget.showTail ? 20 : 6),
        ),
        boxShadow: [
          BoxShadow(
            color: (mine ? AppColors.primary : Colors.black).withValues(alpha: mine ? 0.25 : 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        if (widget.ctx.isGroup && !mine && widget.showTail)
          Padding(
            padding: EdgeInsets.only(bottom: 3, left: _visual ? 8 : 0, top: _visual ? 4 : 0),
            child: Text(session.nameOf(m.senderId),
                style: TextStyle(
                  color: session.user(m.senderId)?.color ?? AppColors.primary,
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                )),
          ),
        if (m.forwarded && !m.deleted)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.shortcut_rounded, size: 14, color: muted),
            const SizedBox(width: 3),
            Text('Forwarded', style: TextStyle(color: muted, fontSize: 11.5, fontStyle: FontStyle.italic)),
          ]),
        if (m.replyText != null && !m.deleted) _quote(context, session, mine),
        if (m.deleted)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.block_rounded, size: 16, color: muted),
            const SizedBox(width: 6),
            Text(mine ? 'You deleted this message' : 'This message was deleted',
                style: TextStyle(color: muted, fontStyle: FontStyle.italic)),
          ])
        else
          switch (m.type) {
            MsgType.voice => _voice(context, fg, muted),
            MsgType.image || MsgType.video => _image(context, fg, muted),
            MsgType.file => _file(context, fg, muted),
            MsgType.poll => _poll(context, fg, muted),
            MsgType.location => _location(context, fg, muted),
            _ => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [TranslatableText(
                key: _trKey,
                text: m.text,
                lang: m.lang,
                mode: widget.ctx.mode,
                enabled: !mine,
                targetFor: widget.ctx.targetFor,
                userLang: widget.ctx.myLang,
                mutedColor: muted,
                style: TextStyle(color: fg, fontSize: 15.5, height: 1.35),
              ),
              if (m.link != null) LinkCard(link: m.link!, fg: fg),
            ]),
          },
        const SizedBox(height: 3),
        Padding(
          padding: EdgeInsets.only(right: _visual ? 6 : 0, bottom: _visual ? 2 : 0),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Spacer(),
            if (widget.starred) Icon(Icons.star_rounded, size: 13, color: muted),
            Text(' ${clockLabel(m.createdAt)}', style: TextStyle(color: muted, fontSize: 11)),
            if (mine) ...[const SizedBox(width: 4), _ticks()],
          ]),
        ),
      ]),
    );

    final reactions = m.reactions.values.toList();
    final withReactions = Column(
      crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        bubble,
        if (reactions.isNotEmpty)
          Transform.translate(
            offset: const Offset(0, -6),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 400),
              curve: Curves.elasticOut,
              builder: (_, v, c) => Transform.scale(scale: v, child: c),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 10),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: p.border),
                ),
                child: Text(
                  '${reactions.toSet().join()}${reactions.length > 1 ? ' ${reactions.length}' : ''}',
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ),
          ),
      ],
    );

    // Swipe right to reply.
    return GestureDetector(
      onHorizontalDragUpdate: (d) => setState(() => _drag = (_drag + d.delta.dx).clamp(0, 80)),
      onHorizontalDragEnd: (_) {
        if (_drag > 56) widget.onReply();
        setState(() => _drag = 0);
      },
      onLongPress: () => widget.onLongPress(_trKey),
      onDoubleTap: widget.onDoubleTap,
      child: Stack(alignment: Alignment.centerLeft, children: [
        Opacity(
          opacity: (_drag / 56).clamp(0, 1),
          child: const Padding(
            padding: EdgeInsets.only(left: 12),
            child: Icon(Icons.reply_rounded, color: AppColors.primary),
          ),
        ),
        AnimatedContainer(
          duration: Duration(milliseconds: _drag == 0 ? 250 : 0),
          curve: Curves.easeOutBack,
          transform: Matrix4.translationValues(_drag, 0, 0),
          child: Padding(
            padding: EdgeInsets.fromLTRB(12, widget.showTail ? 6 : 1.5, 12, 1.5),
            child: Align(
              alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
              child: withReactions,
            ),
          ),
        ),
      ]),
    );
  }

  Widget _ticks() {
    if (m.pending) return const Icon(Icons.schedule_rounded, size: 14, color: Colors.white70);
    final others = widget.ctx.memberCount - 1;
    final read = m.readBy.where((u) => u != widget.ctx.me).length;
    final delivered = m.deliveredTo.where((u) => u != widget.ctx.me).length;
    if (others > 0 && read >= others) {
      return const Icon(Icons.done_all_rounded, size: 16, color: Color(0xFF7DF9FF));
    }
    if (delivered > 0) return const Icon(Icons.done_all_rounded, size: 16, color: Colors.white70);
    return const Icon(Icons.done_rounded, size: 16, color: Colors.white70);
  }

  Widget _quote(BuildContext context, Session session, bool mine) {
    final p = Palette.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      decoration: BoxDecoration(
        color: mine ? Colors.white.withValues(alpha: 0.18) : p.surfaceAlt,
        borderRadius: BorderRadius.circular(10),
        border: Border(left: BorderSide(color: mine ? Colors.white : AppColors.primary, width: 3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(session.nameOf(m.replySenderId ?? ''),
            style: TextStyle(
                color: mine ? Colors.white : AppColors.primary, fontWeight: FontWeight.w700, fontSize: 12)),
        Text(m.replyText!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: mine ? Colors.white70 : p.textMuted, fontSize: 13)),
      ]),
    );
  }

  Widget _image(BuildContext context, Color fg, Color muted) {
    const h = 240.0;
    final wait = Container(height: h, color: Colors.black12, child: const Center(child: CircularProgressIndicator()));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: m.type == MsgType.video
            ? GestureDetector(
                onTap: () async {
                  if (m.mediaUrl == null) return;
                  showSnack(context, 'Loading video…');
                  final path = await context.read<ZeeBackend>().resolveMedia(m.mediaUrl!);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                  if (path == null) {
                    showSnack(context, 'Could not load the video');
                    return;
                  }
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => VideoPage(path: path)));
                },
                child: Container(
                  height: 180,
                  color: Colors.black45,
                  alignment: Alignment.center,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 58),
                    Text('Video · ${fileSizeLabel(m.fileSize)}', style: const TextStyle(color: Colors.white)),
                  ]),
                ),
              )
            : MediaBuilder(
                url: m.mediaUrl,
                loading: wait,
                builder: (context, path) => GestureDetector(
                  onTap: () => openImage(context, path, heroTag: 'img-${m.id}'),
                  child: Hero(
                    tag: 'img-${m.id}',
                    child: Image(image: mediaImage(path)!, fit: BoxFit.cover, width: double.infinity, height: h),
                  ),
                ),
              ),
      ),
      if (m.text.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
          child: TranslatableText(
            key: _trKey,
            text: m.text,
            lang: m.lang,
            mode: widget.ctx.mode,
            enabled: !mine,
            targetFor: widget.ctx.targetFor,
            userLang: widget.ctx.myLang,
            mutedColor: muted,
            style: TextStyle(color: fg, fontSize: 15, height: 1.35),
          ),
        ),
    ]);
  }

  /// Real recorded audio, with the speech-to-text transcript (and its
  /// translation) shown underneath. No synthetic voice is ever played.
  Widget _voice(BuildContext context, Color fg, Color muted) {
    final player = context.watch<VoicePlayer>();
    final src = m.mediaUrl ?? m.localPath;
    final ai = context.watch<AiService>();
    final local = ai.transcriptOf(m.id);
    final playing = player.isPlaying(m.id);
    final active = player.playingId == m.id;
    final total = active && player.duration > Duration.zero ? player.duration : Duration(milliseconds: m.durationMs);
    final progress =
        active && total.inMilliseconds > 0 ? player.position.inMilliseconds / total.inMilliseconds : 0.0;
    final session = context.read<Session>();
    final sender = session.user(m.senderId);

    return SizedBox(
      width: 250,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Stack(clipBehavior: Clip.none, children: [
            UserAvatar(user: sender, uid: m.senderId, size: 40),
            Positioned(
              right: -3,
              bottom: -3,
              child: Icon(Icons.mic_rounded, size: 18, color: mine ? Colors.white : AppColors.primary),
            ),
          ]),
          const SizedBox(width: 6),
          IconButton(
            onPressed: src == null
                ? null
                : () async {
                    final path = await context.read<ZeeBackend>().resolveMedia(src);
                    if (path != null) {
                      await player.toggle(m.id, path);
                    } else if (context.mounted) {
                      showSnack(context, 'Could not load the voice message');
                    }
                  },
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: Icon(
                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                key: ValueKey(playing),
                size: 34,
                color: src == null ? muted : fg,
              ),
            ),
          ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              GestureDetector(
                onTapDown: (d) {
                  if (!active) return;
                  final box = context.findRenderObject() as RenderBox?;
                  if (box == null) return;
                  player.seek((d.localPosition.dx / 140).clamp(0.0, 1.0));
                },
                child: _VoiceBars(progress: progress, seed: m.id.hashCode, color: fg, muted: muted.withValues(alpha: 0.4)),
              ),
              const SizedBox(height: 4),
              Text(
                src == null
                    ? '${_fmt(total)} · ${m.id.startsWith('seed') ? 'sample without audio' : 'sending…'}'
                    : _fmt(active ? player.position : total),
                style: TextStyle(color: muted, fontSize: 11.5),
              ),
            ]),
          ),
        ]),
        if (widget.ctx.showTranscripts) ...[
          const SizedBox(height: 6),
          if ((m.transcript ?? local?.$1 ?? '').isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: (mine ? Colors.white : AppColors.primary).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(Icons.subject_rounded, size: 13, color: muted),
                  const SizedBox(width: 4),
                  Text('Transcript', style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w700)),
                ]),
                const SizedBox(height: 3),
                TranslatableText(
                  key: _trKey,
                  text: m.transcript ?? local!.$1,
                  lang: m.transcriptLang ?? local?.$2,
                  mode: widget.ctx.mode,
                  enabled: !mine,
                  targetFor: widget.ctx.targetFor,
                  userLang: widget.ctx.myLang,
                  mutedColor: muted,
                  style: TextStyle(color: fg, fontSize: 14, height: 1.35),
                ),
              ]),
            )
          else if (ai.isTranscribing(m.id))
            Row(children: [
              SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: muted)),
              const SizedBox(width: 8),
              Text('Writing what was said…', style: TextStyle(color: muted, fontSize: 12.5)),
            ])
          else if (src != null)
            GestureDetector(
              onTap: () => _transcribe(src),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.subject_rounded, size: 15, color: mine ? Colors.white : AppColors.primary),
                const SizedBox(width: 5),
                Text('Show text',
                    style: TextStyle(
                        color: mine ? Colors.white : AppColors.primary, fontWeight: FontWeight.w700, fontSize: 12.5)),
              ]),
            ),
        ],
      ]),
    );
  }

  Future<void> _transcribe(String src) async {
    final backend = context.read<ZeeBackend>();
    final ai = context.read<AiService>();
    final speaker = context.read<Session>().user(m.senderId);
    final path = await backend.resolveMedia(src);
    final lang = backend.isDemo ? widget.ctx.myLang : speaker?.lang ?? widget.ctx.myLang;
    final t = path == null ? null : await ai.transcribe(m, path, lang: lang);
    if (t != null && mine && !backend.isDemo) {
      backend.setTranscript(m.chatId, m.id, t.$1, t.$2).ignore();
    }
    if (t == null && mounted) showSnack(context, 'Couldn’t read this voice message. Speak clearly and check your internet.');
  }

  Widget _file(BuildContext context, Color fg, Color muted) {
    final look = fileLook(m.fileName);
    return InkWell(
      onTap: () => openDocument(context, m),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: mine ? Colors.white24 : look.$2.withValues(alpha: .15), borderRadius: BorderRadius.circular(14)),
          child: Icon(look.$1, color: mine ? Colors.white : look.$2, size: 28),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m.fileName ?? 'Document',
                maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg, fontWeight: FontWeight.w700)),
            Text('${fileSizeLabel(m.fileSize)} · Tap to open', style: TextStyle(color: muted, fontSize: 12)),
          ]),
        ),
      ]),
    );
  }

  Widget _poll(BuildContext context, Color fg, Color muted) {
    final total = m.votes.length;
    final myVote = m.votes[widget.ctx.me];
    final accent = mine ? Colors.white : AppColors.primary;
    return SizedBox(
      width: 250,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Icon(Icons.poll_rounded, color: accent, size: 18),
          const SizedBox(width: 6),
          Expanded(child: Text(m.text, style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 15.5))),
        ]),
        for (final (i, o) in m.pollOptions.indexed)
          Builder(builder: (context) {
            final n = m.votes.values.where((v) => v == i).length;
            return InkWell(
              onTap: () => context.read<ZeeBackend>().vote(m.chatId, m.id, myVote == i ? null : i).ignore(),
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(children: [
                  Row(children: [
                    Icon(myVote == i ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, color: accent, size: 20),
                    const SizedBox(width: 8),
                    Expanded(child: Text(o, style: TextStyle(color: fg))),
                    Text('$n', style: TextStyle(color: muted, fontWeight: FontWeight.w700)),
                  ]),
                  const SizedBox(height: 5),
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: total == 0 ? 0 : n / total),
                    duration: const Duration(milliseconds: 400),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, _) => LinearProgressIndicator(
                      value: v,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(4),
                      color: accent,
                      backgroundColor: accent.withValues(alpha: .2),
                    ),
                  ),
                ]),
              ),
            );
          }),
        const SizedBox(height: 8),
        Text('$total vote${total == 1 ? '' : 's'}', style: TextStyle(color: muted, fontSize: 12)),
      ]),
    );
  }

  Widget _location(BuildContext context, Color fg, Color muted) {
    final live = m.isLive;
    return SizedBox(
      width: 240,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        GestureDetector(
          onTap: m.lat == null ? null : () => openMap(context, m.lat!, m.lng!),
          child: Container(
            height: 110,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: LinearGradient(colors: [AppColors.success.withValues(alpha: .35), AppColors.secondary.withValues(alpha: .35)]),
            ),
            child: const Center(child: Icon(Icons.location_on_rounded, size: 52, color: AppColors.danger)),
          ),
        ),
        const SizedBox(height: 8),
        Text(
            m.liveUntil == null
                ? 'Location'
                : live
                    ? 'Live until ${clockLabel(m.liveUntil!)}'
                    : 'Live location ended',
            style: TextStyle(color: fg, fontWeight: FontWeight.w700)),
        Text('Tap the map pin to open Maps', style: TextStyle(color: muted, fontSize: 12)),
        if (live && mine)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.white, backgroundColor: Colors.white24),
            onPressed: () => LiveLocation.stop(context.read<ZeeBackend>(), m).ignore(),
            child: const Text('Stop sharing'),
          ),
      ]),
    );
  }

  static String _fmt(Duration d) =>
      '${d.inMinutes}:${d.inSeconds.remainder(60).toString().padLeft(2, '0')}';

  Widget _system(BuildContext context) {
    final p = Palette.of(context);
    final session = context.read<Session>();
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 40),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: BorderRadius.circular(12)),
        child: Text('${session.nameOf(m.senderId)} ${m.text}',
            textAlign: TextAlign.center, style: TextStyle(color: p.textMuted, fontSize: 12.5)),
      ),
    );
  }

  Widget _call(BuildContext context) {
    final p = Palette.of(context);
    final missed = m.callMissed;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: p.border)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: (missed ? AppColors.danger : AppColors.primary).withValues(alpha: 0.15),
            child: Icon(m.callVideo ? Icons.videocam_rounded : Icons.call_rounded,
                color: missed ? AppColors.danger : AppColors.primary, size: 18),
          ),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
                missed
                    ? 'Missed ${m.callVideo ? 'video' : 'voice'} call'
                    : '${m.callVideo ? 'Video' : 'Voice'} call',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(m.text.isEmpty ? clockLabel(m.createdAt) : '${m.text} · ${clockLabel(m.createdAt)}',
                style: TextStyle(color: p.textMuted, fontSize: 12)),
          ]),
        ]),
      ),
    );
  }
}

class _VoiceBars extends StatelessWidget {
  const _VoiceBars({required this.progress, required this.seed, required this.color, required this.muted});
  final double progress;
  final int seed;
  final Color color;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    const n = 28;
    return SizedBox(
      height: 26,
      child: Row(
        children: List.generate(n, (i) {
          final h = 0.25 + ((seed >> (i % 16)) ^ (i * 7)) % 10 / 13;
          return Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              margin: const EdgeInsets.symmetric(horizontal: 1),
              height: 26 * h.clamp(0.2, 1.0),
              decoration: BoxDecoration(
                color: i / n <= progress ? color : muted,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          );
        }),
      ),
    );
  }
}

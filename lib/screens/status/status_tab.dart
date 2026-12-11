import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import 'package:video_player/video_player.dart';

import '../../core/theme/app_theme.dart';
import '../../core/transitions.dart';
import '../../models/models.dart';
import '../../services/backend/backend.dart';
import '../../services/media_store.dart';
import '../../services/session.dart';
import '../../services/settings_controller.dart';
import '../../services/translation_service.dart';
import '../../widgets/avatars.dart';
import '../../widgets/common.dart';
import '../../widgets/media_widgets.dart';
import '../../widgets/translation_widgets.dart';
import '../auth/profile_setup_screen.dart';
import '../chats/chat_screen.dart';

class StatusTab extends StatelessWidget {
  const StatusTab({super.key});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final session = context.watch<Session>();
    final me = session.uid;
    final byOwner = <String, List<StatusItem>>{};
    for (final s in session.statuses) {
      byOwner.putIfAbsent(s.ownerId, () => []).add(s);
    }
    final mine = byOwner.remove(me) ?? [];
    final owners = byOwner.keys.toList()
      ..sort((a, b) => byOwner[b]!.last.createdAt.compareTo(byOwner[a]!.last.createdAt));
    final unseen = owners.where((o) => byOwner[o]!.any((s) => !s.viewers.contains(me))).toList();
    final seen = owners.where((o) => !unseen.contains(o)).toList();

    void view(List<String> list, int i) => Navigator.of(context).push(
          Routes.zoomFade(StatusViewer(owners: list, start: i)),
        );

    Widget ownerTile(String owner, List<String> list, int i) {
      final items = byOwner[owner]!;
      final u = session.user(owner);
      return FadeSlideIn(
        index: i,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          leading: StatusRing(
            count: items.length,
            seen: items.where((s) => s.viewers.contains(me)).length,
            child: UserAvatar(user: u, uid: owner, size: 50),
          ),
          title: Text(u?.name ?? '…', style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(timeLabel(items.last.createdAt), style: TextStyle(color: p.textMuted)),
          onTap: () => view(list, i),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 84),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          FloatingActionButton.small(
            heroTag: 'textStatus',
            backgroundColor: p.surfaceAlt,
            foregroundColor: p.text,
            onPressed: () => Navigator.of(context).push(Routes.slideUp(const TextStatusComposer())),
            child: const Icon(Icons.edit_rounded),
          ),
          const SizedBox(height: 12),
          GradientButton(icon: Icons.photo_camera_rounded, size: 58, onTap: () => postPhotoStatus(context)),
        ]),
      ),
      body: AuroraBackground(
        child: ListView(
          padding: EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top + 12, 0, 160),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text('Updates',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900)),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              child: Text('Status', style: TextStyle(color: p.textMuted, fontWeight: FontWeight.w700)),
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              leading: Stack(clipBehavior: Clip.none, children: [
                StatusRing(
                  count: mine.length,
                  seen: mine.length,
                  child: UserAvatar(user: session.me, size: 50),
                ),
                if (mine.isEmpty)
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: AppColors.brandGradient,
                        shape: BoxShape.circle,
                        border: Border.all(color: p.background, width: 2),
                      ),
                      child: const Icon(Icons.add_rounded, color: Colors.white, size: 20),
                    ),
                  ),
              ]),
              title: const Text('My status', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                mine.isEmpty
                    ? 'Tap to add status update'
                    : '${mine.length} update${mine.length > 1 ? 's' : ''} · ${timeLabel(mine.last.createdAt)}',
                style: TextStyle(color: p.textMuted),
              ),
              onTap: () => mine.isEmpty
                  ? Navigator.of(context).push(Routes.slideUp(const TextStatusComposer()))
                  : Navigator.of(context).push(Routes.zoomFade(StatusViewer(owners: [me], start: 0))),
            ),
            if (unseen.isNotEmpty) ...[
              _header(context, 'Recent updates'),
              for (final (i, o) in unseen.indexed) ownerTile(o, unseen, i),
            ],
            if (seen.isNotEmpty) ...[
              _header(context, 'Viewed updates'),
              for (final (i, o) in seen.indexed) ownerTile(o, seen, i),
            ],
            if (owners.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Text('No updates from your contacts yet.',
                    textAlign: TextAlign.center, style: TextStyle(color: p.textMuted)),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Row(children: [
                Icon(Icons.translate_rounded, size: 16, color: p.textMuted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Status text in other languages can be translated for you, too.',
                      style: TextStyle(color: p.textMuted, fontSize: 12.5)),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context, String t) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
        child: Text(t, style: TextStyle(color: Palette.of(context).textMuted, fontWeight: FontWeight.w700)),
      );
}

Future<void> postPhotoStatus(BuildContext context) async {
  final kind = await showModalBottomSheet<StatusKind>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(leading: const Icon(Icons.photo_rounded), title: const Text('Photo'), onTap: () => Navigator.pop(ctx, StatusKind.image)),
        ListTile(
          leading: const Icon(Icons.videocam_rounded),
          title: const Text('Video'),
          subtitle: Text('Up to 30 seconds and ${fileSizeLabel(maxMediaBytes)}'),
          onTap: () => Navigator.pop(ctx, StatusKind.video),
        ),
      ]),
    ),
  );
  if (kind == null || !context.mounted) return;
  try {
    Uint8List? bytes;
    if (kind == StatusKind.image) {
      bytes = await pickPhoto(context, maxWidth: 1440);
    } else {
      final source = await showModalBottomSheet<ImageSource>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(leading: const Icon(Icons.videocam_rounded), title: const Text('Record'), onTap: () => Navigator.pop(ctx, ImageSource.camera)),
            ListTile(leading: const Icon(Icons.video_library_rounded), title: const Text('Gallery'), onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
          ]),
        ),
      );
      if (source == null) return;
      final f = await ImagePicker().pickVideo(source: source, maxDuration: const Duration(seconds: 30));
      if (f == null || !context.mounted) return;
      if (await f.length() > maxMediaBytes) {
        if (context.mounted) showSnack(context, 'This video is bigger than ${fileSizeLabel(maxMediaBytes)}. Pick a shorter one.');
        return;
      }
      bytes = await f.readAsBytes();
    }
    if (bytes == null || !context.mounted) return;
    showSnack(context, 'Posting status…');
    final backend = context.read<ZeeBackend>();
    await backend.postStatus(
      StatusItem(id: const Uuid().v4(), ownerId: backend.uid!, kind: kind, createdAt: DateTime.now()),
      media: bytes,
    );
    if (context.mounted) showSnack(context, 'Status posted');
  } catch (e) {
    if (context.mounted) showSnack(context, e is BackendException ? e.message : 'Could not post the status');
  }
}

/// Plays a video status and drives the progress bar with its length.
class _StatusVideo extends StatefulWidget {
  const _StatusVideo({super.key, required this.path, required this.progress, required this.paused});
  final ValueNotifier<bool> paused;
  final String path;
  final AnimationController progress;

  @override
  State<_StatusVideo> createState() => _StatusVideoState();
}

class _StatusVideoState extends State<_StatusVideo> {
  late final VideoPlayerController _v = videoController(widget.path);

  @override
  void initState() {
    super.initState();
    widget.paused.addListener(_sync);
    _v.initialize().then((_) {
      if (!mounted) return;
      widget.progress.duration = _v.value.duration;
      widget.progress.forward(from: 0);
      _v.play();
      setState(() {});
    }).catchError((Object e) => debugPrint('status video: $e'));
  }

  // Holding the screen pauses the progress bar, so pause the video too.
  void _sync() {
    if (_v.value.isInitialized) widget.paused.value ? _v.pause() : _v.play();
  }

  @override
  void dispose() {
    widget.paused.removeListener(_sync);
    _v.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
        child: _v.value.isInitialized
            ? AspectRatio(aspectRatio: _v.value.aspectRatio, child: VideoPlayer(_v))
            : const CircularProgressIndicator(),
      );
}

/// Segmented ring around an avatar: one arc per update, grey when seen.
class StatusRing extends StatelessWidget {
  const StatusRing({super.key, required this.count, required this.seen, required this.child});
  final int count;
  final int seen;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (count == 0) return child;
    return CustomPaint(
      painter: _RingPainter(count, seen, Palette.of(context).textMuted.withValues(alpha: 0.5)),
      child: Padding(padding: const EdgeInsets.all(4), child: child),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.count, this.seen, this.seenColor);
  final int count;
  final int seen;
  final Color seenColor;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final gap = count > 1 ? 0.18 : 0.0;
    final sweep = (2 * pi - gap * count) / count;
    for (var i = 0; i < count; i++) {
      final unseen = i >= seen;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round;
      if (unseen) {
        paint.shader = AppColors.brandGradient.createShader(rect);
      } else {
        paint.color = seenColor;
      }
      canvas.drawArc(rect.deflate(1.3), -pi / 2 + i * (sweep + gap) + gap / 2, sweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.count != count || old.seen != seen;
}

/// Full-screen story viewer with progress bars.
class StatusViewer extends StatefulWidget {
  const StatusViewer({super.key, required this.owners, required this.start});
  final List<String> owners;
  final int start;

  @override
  State<StatusViewer> createState() => _StatusViewerState();
}

class _StatusViewerState extends State<StatusViewer> with SingleTickerProviderStateMixin {
  final _paused = ValueNotifier(false);
  late int _owner = widget.start;
  int _item = 0;
  late final AnimationController _progress =
      AnimationController(vsync: this, duration: const Duration(seconds: 6))
        ..addStatusListener((s) {
          if (s == AnimationStatus.completed) _next();
        });

  List<StatusItem> _items(Session s) =>
      s.statuses.where((x) => x.ownerId == widget.owners[_owner]).toList();

  @override
  void initState() {
    super.initState();
    final s = context.read<Session>();
    final items = _items(s);
    final firstUnseen = items.indexWhere((x) => !x.viewers.contains(s.uid));
    _item = firstUnseen < 0 ? 0 : firstUnseen;
    _show();
  }

  void _show() {
    final s = context.read<Session>();
    final items = _items(s);
    if (items.isEmpty) {
      Navigator.pop(context);
      return;
    }
    final it = items[_item.clamp(0, items.length - 1)];
    if (it.ownerId != s.uid) context.read<ZeeBackend>().markStatusViewed(it.id);
    _progress.stop();
    _progress.value = 0;
    _progress.duration = const Duration(seconds: 6);
    // Photos and videos start counting once they have loaded.
    if (it.kind != StatusKind.video) _progress.forward(from: 0);
  }

  void _next() {
    final items = _items(context.read<Session>());
    if (_item < items.length - 1) {
      setState(() => _item++);
    } else if (_owner < widget.owners.length - 1) {
      setState(() {
        _owner++;
        _item = 0;
      });
    } else {
      Navigator.pop(context);
      return;
    }
    _show();
  }

  void _prev() {
    if (_item > 0) {
      setState(() => _item--);
    } else if (_owner > 0) {
      setState(() {
        _owner--;
        _item = 0;
      });
    }
    _show();
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final settings = context.watch<SettingsController>();
    final items = _items(session);
    if (items.isEmpty) return const Scaffold(backgroundColor: Colors.black);
    final it = items[_item.clamp(0, items.length - 1)];
    final owner = session.user(it.ownerId);
    final mine = it.ownerId == session.uid;
    final myLang = session.me?.lang ?? 'en';

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTapUp: (d) => d.localPosition.dx < MediaQuery.sizeOf(context).width / 3 ? _prev() : _next(),
        onLongPressStart: (_) {
          _progress.stop();
          _paused.value = true;
        },
        onLongPressEnd: (_) {
          _progress.forward();
          _paused.value = false;
        },
        onVerticalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) > 300) Navigator.pop(context);
        },
        child: Stack(fit: StackFit.expand, children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 350),
            child: KeyedSubtree(
              key: ValueKey(it.id),
              child: it.kind != StatusKind.text
                  ? MediaBuilder(
                      url: it.mediaUrl,
                      builder: (_, path) => it.kind == StatusKind.video
                          ? _StatusVideo(key: ValueKey('v${it.id}'), path: path, progress: _progress, paused: _paused)
                          : Image(image: mediaImage(path)!, fit: BoxFit.contain),
                    )
                  : Container(
                      color: Color(it.background),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.all(32),
                      child: TranslatableText(
                        key: ValueKey('tr${it.id}'),
                        text: it.text,
                        lang: it.lang,
                        mode: settings.translateStatus ? settings.trMode == TrMode.off ? TrMode.manual : settings.trMode : TrMode.off,
                        enabled: !mine,
                        targetFor: (src) => resolveTarget(settings.trTarget == TrTarget.auto ? TrTarget.mine : settings.trTarget,
                            src: src, convLang: myLang, myLang: myLang),
                        mutedColor: Colors.white70,
                        accent: Colors.white,
                        style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w700, height: 1.3),
                      ),
                    ),
            ),
          ),
          SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                child: Row(children: [
                  for (var i = 0; i < items.length; i++)
                    Expanded(
                      child: Container(
                        height: 3,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(color: Colors.white30, borderRadius: BorderRadius.circular(2)),
                        child: i < _item
                            ? Container(color: Colors.white)
                            : i == _item
                                ? AnimatedBuilder(
                                    animation: _progress,
                                    builder: (_, _) => FractionallySizedBox(
                                      alignment: Alignment.centerLeft,
                                      widthFactor: _progress.value,
                                      child: Container(
                                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(2)),
                                      ),
                                    ),
                                  )
                                : null,
                      ),
                    ),
                ]),
              ),
              ListTile(
                leading: UserAvatar(user: owner, uid: it.ownerId, size: 40),
                title: Text(mine ? 'My status' : owner?.name ?? '',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                subtitle: Text(timeLabel(it.createdAt), style: const TextStyle(color: Colors.white70)),
                trailing: IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ),
              const Spacer(),
              if (mine)
                TextButton.icon(
                  onPressed: () {
                    _progress.stop();
                    showModalBottomSheet(
                      context: context,
                      builder: (_) => SafeArea(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          ListTile(title: Text('Viewed by ${it.viewers.length}', style: const TextStyle(fontWeight: FontWeight.w800))),
                          for (final v in it.viewers)
                            ListTile(
                              leading: UserAvatar(user: session.user(v), uid: v, size: 40),
                              title: Text(session.nameOf(v)),
                            ),
                          ListTile(
                            leading: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
                            title: const Text('Delete status', style: TextStyle(color: AppColors.danger)),
                            onTap: () {
                              context.read<ZeeBackend>().deleteStatus(it.id);
                              Navigator.pop(context);
                              Navigator.pop(context);
                            },
                          ),
                        ]),
                      ),
                    ).whenComplete(() {
                      if (mounted) _progress.forward();
                    });
                  },
                  icon: const Icon(Icons.remove_red_eye_rounded, color: Colors.white),
                  label: Text('${it.viewers.length}', style: const TextStyle(color: Colors.white, fontSize: 16)),
                )
              else
                TextButton.icon(
                  onPressed: () async {
                    final id = await context.read<ZeeBackend>().openDirectChat(it.ownerId);
                    if (!context.mounted) return;
                    Navigator.of(context).pushReplacement(Routes.sharedAxis(ChatScreen(chatId: id)));
                  },
                  icon: const Icon(Icons.keyboard_arrow_up_rounded, color: Colors.white),
                  label: const Text('Reply', style: TextStyle(color: Colors.white)),
                ),
              const SizedBox(height: 16),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Coloured full-screen text status.
class TextStatusComposer extends StatefulWidget {
  const TextStatusComposer({super.key});

  @override
  State<TextStatusComposer> createState() => _TextStatusComposerState();
}

class _TextStatusComposerState extends State<TextStatusComposer> {
  static const _colors = [0xFF12B886, 0xFF7C5CFF, 0xFF0EA5E9, 0xFFFF5C93, 0xFFFFB547, 0xFF1F2937, 0xFFEF4444];
  int _c = 0;
  final _ctrl = TextEditingController();
  bool _busy = false;

  Future<void> _post() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    setState(() => _busy = true);
    final backend = context.read<ZeeBackend>();
    final me = context.read<Session>().me;
    final lang = await context.read<TranslationService>().detect(text, userLang: me?.lang);
    await backend.postStatus(StatusItem(
      id: const Uuid().v4(),
      ownerId: backend.uid!,
      kind: StatusKind.text,
      text: text,
      lang: lang ?? me?.lang,
      background: _colors[_c],
      createdAt: DateTime.now(),
    ));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      color: Color(_colors[_c]),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          foregroundColor: Colors.white,
          actions: [
            IconButton(
              onPressed: () => setState(() => _c = (_c + 1) % _colors.length),
              icon: const Icon(Icons.palette_rounded),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton(
          backgroundColor: Colors.white,
          foregroundColor: Color(_colors[_c]),
          onPressed: _busy ? null : _post,
          child: _busy ? const CircularProgressIndicator() : const Icon(Icons.send_rounded),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: TextField(
              controller: _ctrl,
              autofocus: true,
              maxLines: null,
              maxLength: 700,
              textAlign: TextAlign.center,
              cursorColor: Colors.white,
              style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w700),
              decoration: const InputDecoration(
                filled: false,
                counterText: '',
                hintText: 'Type a status',
                hintStyle: TextStyle(color: Colors.white60),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

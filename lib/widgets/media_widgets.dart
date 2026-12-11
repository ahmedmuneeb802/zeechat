import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../core/theme/app_theme.dart';
import '../models/models.dart';
import '../services/backend/backend.dart';
import 'avatars.dart';

/// Image provider for a local path, data: URI or web address.
ImageProvider? mediaImage(String? path) {
  if (path == null || path.isEmpty) return null;
  if (path.startsWith('data:') || path.startsWith('http') || path.startsWith('blob:') || kIsWeb) return imageFrom(path);
  return FileImage(File(path));
}

/// Downloads a message's attachment once, then builds with its local path.
class MediaBuilder extends StatefulWidget {
  const MediaBuilder({super.key, required this.url, required this.builder, this.loading, this.failed});
  final String? url;
  final Widget Function(BuildContext context, String path) builder;
  final Widget? loading;
  final Widget? failed;

  @override
  State<MediaBuilder> createState() => _MediaBuilderState();
}

class _MediaBuilderState extends State<MediaBuilder> {
  Future<String?>? _path;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(MediaBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) _load();
  }

  void _load() => _path = widget.url == null ? null : context.read<ZeeBackend>().resolveMedia(widget.url!);

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
        future: _path,
        builder: (context, s) {
          if (s.data != null) return widget.builder(context, s.data!);
          if (_path != null && s.connectionState == ConnectionState.done) {
            return widget.failed ??
                Center(
                  child: IconButton(
                    tooltip: 'Try again',
                    onPressed: () => setState(_load),
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                );
          }
          return widget.loading ?? const Center(child: CircularProgressIndicator(strokeWidth: 2.5));
        },
      );
}

VideoPlayerController videoController(String path) =>
    kIsWeb || path.startsWith('http') ? VideoPlayerController.networkUrl(Uri.parse(path)) : VideoPlayerController.file(File(path));

/// Full-screen video with play/pause and a seek bar.
class VideoPage extends StatefulWidget {
  const VideoPage({super.key, required this.path});
  final String path;

  @override
  State<VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<VideoPage> {
  late final VideoPlayerController _v = videoController(widget.path);
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _v.initialize().then((_) {
      if (!mounted) return;
      setState(() {});
      _v.play();
    }).catchError((Object _) {
      if (mounted) setState(() => _failed = true);
    });
  }

  @override
  void dispose() {
    _v.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(foregroundColor: Colors.white),
        body: Center(
          child: _failed
              ? const Text('This video can’t be played here.', style: TextStyle(color: Colors.white))
              : !_v.value.isInitialized
                  ? const CircularProgressIndicator()
                  : ValueListenableBuilder(
                      valueListenable: _v,
                      builder: (_, v, _) => GestureDetector(
                        onTap: () => v.isPlaying ? _v.pause() : _v.play(),
                        child: Stack(alignment: Alignment.center, children: [
                          AspectRatio(aspectRatio: v.aspectRatio, child: VideoPlayer(_v)),
                          AnimatedOpacity(
                            opacity: v.isPlaying ? 0 : 1,
                            duration: const Duration(milliseconds: 200),
                            child: const Icon(Icons.play_circle_fill_rounded, size: 72, color: Colors.white),
                          ),
                          Positioned(left: 0, right: 0, bottom: 0, child: VideoProgressIndicator(_v, allowScrubbing: true)),
                        ]),
                      ),
                    ),
        ),
      );
}

void openImage(BuildContext context, String path, {String? heroTag}) {
  final img = mediaImage(path);
  if (img == null) return;
  Navigator.of(context).push(PageRouteBuilder(
    opaque: false,
    barrierColor: Colors.black,
    pageBuilder: (_, a, _) => FadeTransition(
      opacity: a,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(foregroundColor: Colors.white),
        body: Center(
          child: InteractiveViewer(
            maxScale: 5,
            child: heroTag == null ? Image(image: img) : Hero(tag: heroTag, child: Image(image: img)),
          ),
        ),
      ),
    ),
  ));
}

Future<void> openDocument(BuildContext context, Message m) async {
  if (m.mediaUrl == null) return;
  final path = await context.read<ZeeBackend>().resolveMedia(m.mediaUrl!);
  if (!context.mounted) return;
  if (path == null || kIsWeb) {
    showSnack(context, 'Could not open this file');
    return;
  }
  final r = await OpenFilex.open(path);
  if (r.type != ResultType.done && context.mounted) {
    showSnack(context, r.type == ResultType.noAppToOpen ? 'No app on this phone opens this file' : 'Could not open this file');
  }
}

/// Opens web links only (never other schemes from a message).
Future<void> openLink(BuildContext context, String link) async {
  final uri = Uri.tryParse(link.toLowerCase().startsWith('http') ? link : 'https://$link');
  if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) return;
  if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && context.mounted) {
    showSnack(context, 'Could not open the link');
  }
}

Future<void> openMap(BuildContext context, double lat, double lng) =>
    openLink(context, 'https://www.google.com/maps/search/?api=1&query=$lat,$lng');

class LinkCard extends StatelessWidget {
  const LinkCard({super.key, required this.link, required this.fg});
  final String link;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    final host = Uri.tryParse(link.toLowerCase().startsWith('http') ? link : 'https://$link')?.host ?? link;
    return GestureDetector(
      onTap: () => openLink(context, link),
      child: Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: fg.withValues(alpha: .1), borderRadius: BorderRadius.circular(14)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.link_rounded, color: fg, size: 20),
          const SizedBox(width: 8),
          Flexible(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(host, style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 13)),
              Text(link, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg.withValues(alpha: .7), fontSize: 11.5)),
            ]),
          ),
          const SizedBox(width: 6),
          Icon(Icons.open_in_new_rounded, color: fg.withValues(alpha: .7), size: 16),
        ]),
      ),
    );
  }
}

(IconData, Color) fileLook(String? name) {
  final ext = (name ?? '').split('.').last.toLowerCase();
  return switch (ext) {
    'pdf' => (Icons.picture_as_pdf_rounded, AppColors.danger),
    'doc' || 'docx' => (Icons.description_rounded, AppColors.secondary),
    'xls' || 'xlsx' || 'csv' => (Icons.table_chart_rounded, AppColors.success),
    'ppt' || 'pptx' => (Icons.slideshow_rounded, AppColors.amber),
    'zip' || 'rar' || '7z' => (Icons.folder_zip_rounded, AppColors.violet),
    'mp3' || 'm4a' || 'wav' => (Icons.audio_file_rounded, AppColors.pink),
    _ => (Icons.insert_drive_file_rounded, AppColors.cyan),
  };
}

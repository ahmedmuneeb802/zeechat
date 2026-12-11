import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../models/models.dart';
import '../../services/audio_service.dart';
import '../../services/backend/backend.dart';
import '../../services/media_store.dart';
import '../../services/session.dart';
import '../../services/settings_controller.dart';
import '../../widgets/avatars.dart';
import '../../widgets/media_widgets.dart';

/// Everything shared in a chat or group: media, documents, links and voice notes.
class SharedMediaScreen extends StatefulWidget {
  const SharedMediaScreen({super.key, required this.chatId});
  final String chatId;

  @override
  State<SharedMediaScreen> createState() => _SharedMediaScreenState();
}

class _SharedMediaScreenState extends State<SharedMediaScreen> {
  StreamSubscription? _sub;
  List<Message> _all = const [];

  @override
  void initState() {
    super.initState();
    _sub = context.read<ZeeBackend>().watchMessages(widget.chatId, limit: 2000).listen((m) {
      if (mounted) setState(() => _all = m);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final session = context.watch<Session>();
    final settings = context.watch<SettingsController>();
    final player = context.watch<VoicePlayer>();
    final msgs = _all.where((m) => !m.deleted && !settings.isHidden(m.id)).toList();
    List<Message> of(Set<MsgType> t) => msgs.where((m) => t.contains(m.type)).toList();
    final media = of({MsgType.image, MsgType.video});
    final docs = of({MsgType.file});
    final voice = of({MsgType.voice});
    final links = msgs.where((m) => m.link != null).toList();

    Widget empty(IconData icon, String t) => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 60, color: p.textMuted),
            const SizedBox(height: 10),
            Text(t, style: TextStyle(color: p.textMuted)),
          ]),
        );
    String by(Message m) => '${session.nameOf(m.senderId)} · ${timeLabel(m.createdAt)}';

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Media, links and docs'),
          bottom: TabBar(
            indicatorColor: AppColors.primary,
            labelColor: AppColors.primary,
            tabs: [
              Tab(text: 'Media ${media.length}'),
              Tab(text: 'Docs ${docs.length}'),
              Tab(text: 'Links ${links.length}'),
              Tab(text: 'Voice ${voice.length}'),
            ],
          ),
        ),
        body: TabBarView(children: [
          media.isEmpty
              ? empty(Icons.photo_library_outlined, 'No photos or videos yet')
              : GridView.builder(
                  padding: const EdgeInsets.all(4),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3, mainAxisSpacing: 4, crossAxisSpacing: 4),
                  itemCount: media.length,
                  itemBuilder: (_, i) {
                    final m = media[i];
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: ColoredBox(
                        color: p.surfaceAlt,
                        child: m.type == MsgType.video
                            ? InkWell(
                                onTap: () async {
                                  if (m.mediaUrl == null) return;
                                  final path = await context.read<ZeeBackend>().resolveMedia(m.mediaUrl!);
                                  if (!context.mounted) return;
                                  if (path == null) {
                                    showSnack(context, 'Could not load the video');
                                    return;
                                  }
                                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => VideoPage(path: path)));
                                },
                                child: const Center(child: Icon(Icons.play_circle_fill_rounded, size: 40)),
                              )
                            : MediaBuilder(
                                url: m.mediaUrl,
                                builder: (context, path) => GestureDetector(
                                  onTap: () => openImage(context, path),
                                  child: Image(image: mediaImage(path)!, fit: BoxFit.cover),
                                ),
                              ),
                      ),
                    );
                  },
                ),
          docs.isEmpty
              ? empty(Icons.description_outlined, 'No documents yet')
              : ListView(children: [
                  for (final m in docs)
                    ListTile(
                      leading: Icon(fileLook(m.fileName).$1, color: fileLook(m.fileName).$2, size: 34),
                      title: Text(m.fileName ?? 'Document', maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('${fileSizeLabel(m.fileSize)} · ${by(m)}'),
                      onTap: () => openDocument(context, m),
                    ),
                ]),
          links.isEmpty
              ? empty(Icons.link_rounded, 'No links yet')
              : ListView(children: [
                  for (final m in links)
                    ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.link_rounded)),
                      title: Text(m.link!, maxLines: 2, overflow: TextOverflow.ellipsis),
                      subtitle: Text(by(m)),
                      onTap: () => openLink(context, m.link!),
                    ),
                ]),
          voice.isEmpty
              ? empty(Icons.mic_none_rounded, 'No voice messages yet')
              : ListView(children: [
                  for (final m in voice)
                    ListTile(
                      leading: CircleAvatar(
                        child: Icon(player.isPlaying(m.id) ? Icons.pause_rounded : Icons.play_arrow_rounded),
                      ),
                      title: Text(m.transcript ?? 'Voice message', maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(by(m)),
                      onTap: m.mediaUrl == null
                          ? null
                          : () async {
                              final path = await context.read<ZeeBackend>().resolveMedia(m.mediaUrl!);
                              if (path != null) player.toggle(m.id, path);
                            },
                    ),
                ]),
        ]),
      ),
    );
  }
}

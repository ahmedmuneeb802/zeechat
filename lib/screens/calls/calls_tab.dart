import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/transitions.dart';
import '../../models/models.dart';
import '../../services/session.dart';
import '../../widgets/avatars.dart';
import '../../widgets/common.dart';
import '../chats/new_chat_screen.dart';
import '../home_shell.dart';

class CallsTab extends StatelessWidget {
  const CallsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final session = context.watch<Session>();
    final me = session.uid;
    final calls = session.callHistory;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 84),
        child: GradientButton(
          icon: Icons.add_call,
          size: 58,
          onTap: () async {
            final u = await Navigator.of(context).push<AppUser>(
              Routes.slideUp(const NewChatScreen(pickOnly: true, title: 'New call')),
            );
            if (u == null || !context.mounted) return;
            final video = await showModalBottomSheet<bool>(
              context: context,
              builder: (ctx) => SafeArea(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  ListTile(leading: const Icon(Icons.call_rounded), title: Text('Voice call ${u.name}'), onTap: () => Navigator.pop(ctx, false)),
                  ListTile(leading: const Icon(Icons.videocam_rounded), title: Text('Video call ${u.name}'), onTap: () => Navigator.pop(ctx, true)),
                ]),
              ),
            );
            if (video == null || !context.mounted) return;
            startCall(context, peerUid: u.uid, video: video);
          },
        ),
      ),
      body: AuroraBackground(
        child: ListView(
          padding: EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top + 12, 0, 160),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text('Calls', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900)),
            ),
            Container(
              margin: const EdgeInsets.fromLTRB(20, 14, 20, 10),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(24)),
              child: const Row(children: [
                Icon(Icons.closed_caption_rounded, color: Colors.white, size: 34),
                SizedBox(width: 14),
                Expanded(
                  child: Text(
                    'Hear the real voice, read the translation. Calls show live captions in each person’s own language.',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, height: 1.35),
                  ),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
              child: Text('Recent', style: TextStyle(color: p.textMuted, fontWeight: FontWeight.w700)),
            ),
            if (calls.isEmpty)
              Padding(
                padding: const EdgeInsets.all(30),
                child: Text('No calls yet', textAlign: TextAlign.center, style: TextStyle(color: p.textMuted)),
              ),
            for (final (i, c) in calls.indexed)
              Builder(builder: (_) {
                final peerId = c.peerOf(me);
                final peer = session.user(peerId);
                final outgoing = c.callerId == me;
                final missed = c.state == CallState.missed || c.state == CallState.declined || (c.startedAt == null && c.state == CallState.ended);
                return FadeSlideIn(
                  index: i,
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
                    leading: UserAvatar(user: peer, uid: peerId, size: 50),
                    title: Text(peer?.name ?? '…',
                        style: TextStyle(fontWeight: FontWeight.w700, color: missed && !outgoing ? AppColors.danger : null)),
                    subtitle: Row(children: [
                      Icon(
                        outgoing ? Icons.call_made_rounded : Icons.call_received_rounded,
                        size: 16,
                        color: missed ? AppColors.danger : AppColors.success,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${timeLabel(c.createdAt)}${c.startedAt != null && c.endedAt != null ? ' · ${formatDuration(c.duration)}' : ''}',
                        style: TextStyle(color: p.textMuted),
                      ),
                    ]),
                    trailing: IconButton(
                      icon: Icon(c.video ? Icons.videocam_rounded : Icons.call_rounded, color: AppColors.primary),
                      onPressed: () => startCall(context, peerUid: peerId, video: c.video, chatId: c.chatId),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

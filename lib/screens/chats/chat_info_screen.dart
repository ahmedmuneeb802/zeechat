import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/transitions.dart';
import '../../data/countries.dart';
import '../../data/languages.dart';
import '../../models/models.dart';
import '../../services/backend/backend.dart';
import '../../services/session.dart';
import '../../services/settings_controller.dart';
import '../../widgets/avatars.dart';
import '../../widgets/translation_widgets.dart';
import '../home_shell.dart';
import 'new_chat_screen.dart';
import 'shared_media_screen.dart';

/// Contact / group info with per-chat translation settings.
class ChatInfoScreen extends StatelessWidget {
  const ChatInfoScreen({super.key, required this.chatId});
  final String chatId;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final session = context.watch<Session>();
    final settings = context.watch<SettingsController>();
    final backend = context.read<ZeeBackend>();
    final chat = session.chat(chatId);
    if (chat == null) return const Scaffold();
    final peer = session.peer(chat);
    final myLang = session.me?.lang ?? 'en';
    final title = session.chatTitle(chat);
    final mode = settings.modeFor(chat.id);
    final custom = !settings.chatTranslation(chat.id).isInherited;

    Widget section(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 6),
          child: Text(t, style: TextStyle(color: p.textMuted, fontWeight: FontWeight.w700, fontSize: 12.5, letterSpacing: 0.6)),
        );

    return Scaffold(
      body: CustomScrollView(slivers: [
        SliverAppBar(
          pinned: true,
          expandedHeight: 300,
          flexibleSpace: FlexibleSpaceBar(
            background: SafeArea(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                const SizedBox(height: 30),
                Hero(tag: 'avatar-${chat.id}', child: ChatAvatar(chat: chat, size: 120, showOnline: false)),
                const SizedBox(height: 14),
                Text(title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(
                  chat.isGroup ? 'Group · ${chat.members.length} members' : prettyPhone(peer?.phone ?? ''),
                  style: TextStyle(color: p.textMuted),
                ),
              ]),
            ),
          ),
        ),
        SliverList.list(children: [
          if (!chat.isGroup && peer != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(children: [
                _Big(icon: Icons.call_rounded, label: 'Audio', onTap: () => startCall(context, peerUid: peer.uid, video: false, chatId: chat.id)),
                _Big(icon: Icons.videocam_rounded, label: 'Video', onTap: () => startCall(context, peerUid: peer.uid, video: true, chatId: chat.id)),
              ]),
            ),
          if (peer != null) ...[
            section('ABOUT'),
            ListTile(title: Text(peer.about), subtitle: Text(lastSeenLabel(peer))),
            ListTile(
              leading: Text(Languages.byCode(peer.lang).flag, style: const TextStyle(fontSize: 24)),
              title: Text('Speaks ${Languages.byCode(peer.lang).name}'),
              subtitle: const Text('Their messages can be translated for you'),
            ),
          ],
          section('SHARED'),
          ListTile(
            leading: const Icon(Icons.perm_media_rounded, color: AppColors.primary),
            title: const Text('Media, links and docs'),
            subtitle: const Text('Photos, videos, documents, links, voice notes'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(Routes.sharedAxis(SharedMediaScreen(chatId: chat.id))),
          ),
          section(chat.isGroup ? 'GROUP TRANSLATION' : 'CHAT TRANSLATION'),
          ListTile(
            leading: const Icon(Icons.translate_rounded, color: AppColors.primary),
            title: Text(switch (mode) {
              TrMode.off => 'Off',
              TrMode.manual => 'Detect & show Translate button',
              TrMode.auto => 'Translate automatically',
            }),
            subtitle: Text(
              '${custom ? 'Custom for this ${chat.isGroup ? 'group' : 'chat'}' : 'Same as app setting'} · into ${describeTarget(settings.targetFor(chat.id), convLang: myLang, myLang: myLang).replaceAll(RegExp(r' \(.*\)'), '')}',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => showChatTranslationSheet(context, chatId: chat.id, title: title, convLang: myLang, myLang: myLang),
          ),
          section('NOTIFICATIONS'),
          SwitchListTile(
            secondary: const Icon(Icons.volume_off_rounded),
            title: const Text('Mute notifications'),
            value: settings.isMuted(chat.id),
            onChanged: (_) => settings.toggleMute(chat.id),
          ),
          if (chat.isGroup) ...[
            section('${chat.members.length} MEMBERS'),
            if (chat.admins.contains(session.uid))
              ListTile(
                leading: const CircleAvatar(backgroundColor: AppColors.primary, child: Icon(Icons.person_add_rounded, color: Colors.white)),
                title: const Text('Add members'),
                onTap: () async {
                  final u = await Navigator.of(context).push<AppUser>(
                    Routes.sharedAxis(const NewChatScreen(pickOnly: true, title: 'Add member')),
                  );
                  if (u != null) backend.addGroupMembers(chat.id, [u.uid]);
                },
              ),
            for (final id in chat.members)
              Builder(builder: (_) {
                final u = session.user(id);
                return ListTile(
                  leading: UserAvatar(user: u, uid: id, size: 44),
                  title: Text(id == session.uid ? 'You' : u?.name ?? '…'),
                  subtitle: u == null ? null : Text('${Languages.byCode(u.lang).flag} ${Languages.byCode(u.lang).name}'),
                  trailing: chat.admins.contains(id)
                      ? Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text('Admin', style: TextStyle(color: AppColors.primary, fontSize: 11.5)),
                        )
                      : null,
                );
              }),
            ListTile(
              leading: const Icon(Icons.logout_rounded, color: AppColors.danger),
              title: const Text('Exit group', style: TextStyle(color: AppColors.danger)),
              onTap: () async {
                await backend.leaveGroup(chat.id);
                if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
              },
            ),
          ],
          const SizedBox(height: 40),
        ]),
      ]),
    );
  }
}

class _Big extends StatelessWidget {
  const _Big({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: p.border)),
            child: Column(children: [
              Icon(icon, color: AppColors.primary),
              const SizedBox(height: 4),
              Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      ),
    );
  }
}

import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/transitions.dart';
import '../../models/models.dart';
import '../../services/backend/backend.dart';
import '../../services/session.dart';
import '../../services/settings_controller.dart';
import '../../widgets/avatars.dart';
import '../../widgets/common.dart';
import '../ai/zee_ai_screen.dart';
import 'chat_screen.dart';
import 'new_chat_screen.dart';

enum _Filter { all, unread, groups }

class ChatsTab extends StatefulWidget {
  const ChatsTab({super.key});

  @override
  State<ChatsTab> createState() => _ChatsTabState();
}

class _ChatsTabState extends State<ChatsTab> {
  _Filter _filter = _Filter.all;
  String _q = '';
  bool _showArchived = false;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final session = context.watch<Session>();
    final settings = context.watch<SettingsController>();
    final demo = context.read<ZeeBackend>().isDemo;
    final q = _q.toLowerCase();

    final archived = session.chats.where((c) => settings.isArchived(c.id)).toList();
    var list = session.chats.where((c) => settings.isArchived(c.id) == _showArchived).where((c) {
      if (_filter == _Filter.unread && c.unreadFor(session.uid) == 0) return false;
      if (_filter == _Filter.groups && !c.isGroup) return false;
      if (q.isNotEmpty &&
          !session.chatTitle(c).toLowerCase().contains(q) &&
          !c.lastText.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();
    list.sort((a, b) {
      final pa = settings.isPinned(a.id) ? 1 : 0;
      final pb = settings.isPinned(b.id) ? 1 : 0;
      if (pa != pb) return pb - pa;
      return b.lastAt.compareTo(a.lastAt);
    });

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 84),
        child: GradientButton(
          icon: Icons.add_comment_rounded,
          size: 58,
          onTap: () => Navigator.of(context).push(Routes.slideUp(const NewChatScreen())),
        ),
      ),
      body: AuroraBackground(
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 12, 12, 8),
                child: Row(children: [
                  if (_showArchived)
                    IconButton(
                      onPressed: () => setState(() => _showArchived = false),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                  Expanded(
                    child: ShaderMask(
                      shaderCallback: (r) => AppColors.brandGradient.createShader(r),
                      child: Text(_showArchived ? 'Archived' : 'Zeechat',
                          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                                letterSpacing: -0.5,
                              )),
                    ),
                  ),
                  if (demo)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.amber.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text('DEMO',
                          style: TextStyle(color: AppColors.amber, fontWeight: FontWeight.w800, fontSize: 11)),
                    ),
                ]),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: TextField(
                  onChanged: (v) => setState(() => _q = v),
                  decoration: const InputDecoration(
                    hintText: 'Search chats',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                ),
              ),
            ),
            if (!_showArchived)
              SliverToBoxAdapter(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                  child: Row(children: [
                    for (final f in _Filter.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _Chip(
                          label: switch (f) {
                            _Filter.all => 'All',
                            _Filter.unread => 'Unread ${session.unreadChats > 0 ? session.unreadChats : ''}'.trim(),
                            _Filter.groups => 'Groups',
                          },
                          selected: _filter == f,
                          onTap: () => setState(() => _filter = f),
                        ),
                      ),
                  ]),
                ),
              ),
            if (!_showArchived && q.isEmpty && _filter == _Filter.all)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                  child: Pressable(
                    onTap: () => Navigator.of(context).push(Routes.zoomFade(const ZeeAiScreen())),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: p.surface,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: AppColors.violet.withValues(alpha: .35)),
                      ),
                      child: Row(children: [
                        const ZeeOrb(size: 46),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Text('Zee AI', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                            Text('Ask, write, translate, learn', style: TextStyle(color: p.textMuted, fontSize: 13)),
                          ]),
                        ),
                        Icon(Icons.chevron_right_rounded, color: p.textMuted),
                      ]),
                    ),
                  ),
                ),
              ),
            if (!_showArchived && archived.isNotEmpty)
              SliverToBoxAdapter(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 28),
                  leading: Icon(Icons.archive_outlined, color: p.textMuted),
                  title: const Text('Archived', style: TextStyle(fontWeight: FontWeight.w700)),
                  trailing: Text('${archived.length}', style: const TextStyle(color: AppColors.primary)),
                  onTap: () => setState(() => _showArchived = true),
                ),
              ),
            if (list.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(40),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.forum_outlined, size: 64, color: p.textMuted),
                      const SizedBox(height: 12),
                      Text(session.chats.isEmpty ? 'Start chatting with the + button' : 'No chats here',
                          style: TextStyle(color: p.textMuted)),
                    ]),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.only(bottom: 140),
                sliver: SliverList.builder(
                  itemCount: list.length,
                  itemBuilder: (_, i) => FadeSlideIn(
                    key: ValueKey(list[i].id),
                    index: i,
                    child: _ChatTile(chat: list[i]),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: BoxDecoration(
          gradient: selected ? AppColors.brandGradient : null,
          color: selected ? null : p.surfaceAlt,
          borderRadius: BorderRadius.circular(30),
        ),
        child: Text(label,
            style: TextStyle(
              color: selected ? Colors.white : p.text,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            )),
      ),
    );
  }
}

class _ChatTile extends StatelessWidget {
  const _ChatTile({required this.chat});
  final Chat chat;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final session = context.watch<Session>();
    final settings = context.watch<SettingsController>();
    final unread = chat.unreadFor(session.uid);
    final typing = chat.typingUsers(session.uid);
    final pinned = settings.isPinned(chat.id);
    final muted = settings.isMuted(chat.id);
    final tr = settings.chatTranslation(chat.id);

    String preview;
    if (typing.isNotEmpty) {
      preview = chat.isGroup ? '${session.nameOf(typing.first).split(' ').first} is typing…' : 'typing…';
    } else {
      final who = chat.lastSenderId == null
          ? ''
          : chat.lastSenderId == session.uid
              ? 'You: '
              : chat.isGroup && chat.lastType != MsgType.system
                  ? '${session.nameOf(chat.lastSenderId!).split(' ').first}: '
                  : '';
      preview = chat.lastType == MsgType.system ? chat.lastText : '$who${chat.lastText}';
    }

    return OpenContainer(
      transitionType: ContainerTransitionType.fadeThrough,
      transitionDuration: const Duration(milliseconds: 480),
      closedColor: Colors.transparent,
      openColor: p.background,
      middleColor: p.background,
      closedElevation: 0,
      openElevation: 0,
      closedBuilder: (context, open) => Dismissible(
        key: ValueKey('d${chat.id}'),
        confirmDismiss: (dir) async {
          HapticFeedback.mediumImpact();
          if (dir == DismissDirection.startToEnd) {
            settings.togglePin(chat.id);
          } else {
            settings.toggleArchive(chat.id);
            if (context.mounted) {
              showSnack(context, settings.isArchived(chat.id) ? 'Chat archived' : 'Chat unarchived');
            }
          }
          return false;
        },
        background: _swipeBg(Icons.push_pin_rounded, pinned ? 'Unpin' : 'Pin', AppColors.secondary, Alignment.centerLeft),
        secondaryBackground: _swipeBg(Icons.archive_rounded, settings.isArchived(chat.id) ? 'Unarchive' : 'Archive',
            AppColors.primary, Alignment.centerRight),
        child: InkWell(
          onTap: open,
          onLongPress: () => _actions(context, settings),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Row(children: [
              ChatAvatar(chat: chat, size: 56),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Text(session.chatTitle(chat),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    ),
                    Text(chat.lastText.isEmpty && chat.lastSenderId == null ? '' : timeLabel(chat.lastAt),
                        style: TextStyle(
                          fontSize: 12,
                          color: unread > 0 ? AppColors.primary : p.textMuted,
                          fontWeight: unread > 0 ? FontWeight.w700 : FontWeight.w500,
                        )),
                  ]),
                  const SizedBox(height: 4),
                  Row(children: [
                    if (tr.mode == TrMode.auto) ...[
                      const Icon(Icons.translate_rounded, size: 14, color: AppColors.primary),
                      const SizedBox(width: 4),
                    ],
                    Expanded(
                      child: Text(
                        preview,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: typing.isNotEmpty ? AppColors.primary : p.textMuted,
                          fontWeight: typing.isNotEmpty || unread > 0 ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ),
                    if (muted) Icon(Icons.volume_off_rounded, size: 16, color: p.textMuted),
                    if (pinned) Icon(Icons.push_pin_rounded, size: 16, color: p.textMuted),
                    AnimatedScale(
                      scale: unread > 0 ? 1 : 0,
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOutBack,
                      child: Container(
                        margin: const EdgeInsets.only(left: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        constraints: const BoxConstraints(minWidth: 22),
                        decoration: BoxDecoration(
                          color: muted ? p.textMuted : AppColors.primary,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text('$unread',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ]),
                ]),
              ),
            ]),
          ),
        ),
      ),
      openBuilder: (_, _) => ChatScreen(chatId: chat.id),
    );
  }

  Widget _swipeBg(IconData icon, String label, Color color, Alignment align) => Container(
        color: color.withValues(alpha: 0.15),
        alignment: align,
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: color),
          Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
        ]),
      );

  void _actions(BuildContext context, SettingsController s) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.push_pin_outlined),
            title: Text(s.isPinned(chat.id) ? 'Unpin chat' : 'Pin chat'),
            onTap: () {
              s.togglePin(chat.id);
              Navigator.pop(ctx);
            },
          ),
          ListTile(
            leading: const Icon(Icons.volume_off_outlined),
            title: Text(s.isMuted(chat.id) ? 'Unmute notifications' : 'Mute notifications'),
            onTap: () {
              s.toggleMute(chat.id);
              Navigator.pop(ctx);
            },
          ),
          ListTile(
            leading: const Icon(Icons.archive_outlined),
            title: Text(s.isArchived(chat.id) ? 'Unarchive chat' : 'Archive chat'),
            onTap: () {
              s.toggleArchive(chat.id);
              Navigator.pop(ctx);
            },
          ),
          ListTile(
            leading: const Icon(Icons.mark_chat_read_outlined),
            title: const Text('Mark as read'),
            onTap: () {
              context.read<ZeeBackend>().markRead(chat.id);
              Navigator.pop(ctx);
            },
          ),
        ]),
      ),
    );
  }
}

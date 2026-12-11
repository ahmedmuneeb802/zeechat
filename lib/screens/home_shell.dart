import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import '../core/transitions.dart';
import '../services/session.dart';
import '../widgets/floating_nav_bar.dart';
import 'calls/call_screen.dart';
import 'calls/calls_tab.dart';
import 'chats/chats_tab.dart';
import 'settings/settings_tab.dart';
import 'status/status_tab.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  bool _navVisible = true;
  String? _shownCall;

  static const _tabs = [ChatsTab(), StatusTab(), CallsTab(), SettingsTab()];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final incoming = context.watch<Session>().incomingCall;
    if (incoming != null && incoming.id != _shownCall) {
      _shownCall = incoming.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        context.read<Session>().dismissIncoming();
        Navigator.of(context).push(Routes.zoomFade(CallScreen.incoming(call: incoming)));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    return Scaffold(
      extendBody: true,
      body: NotificationListener<UserScrollNotification>(
        onNotification: (n) {
          if (n.metrics.axis != Axis.vertical) return false;
          final show = n.direction != ScrollDirection.reverse;
          if (n.direction != ScrollDirection.idle && show != _navVisible) setState(() => _navVisible = show);
          return false;
        },
        child: PageTransitionSwitcher(
          duration: const Duration(milliseconds: 420),
          transitionBuilder: (child, a, s) => FadeThroughTransition(
            animation: a,
            secondaryAnimation: s,
            fillColor: Colors.transparent,
            child: child,
          ),
          child: KeyedSubtree(key: ValueKey(_index), child: _tabs[_index]),
        ),
      ),
      bottomNavigationBar: FloatingNavBar(
        index: _index,
        visible: _navVisible,
        onChanged: (i) => setState(() {
          _index = i;
          _navVisible = true;
        }),
        items: [
          NavItem(Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, 'Chats', badge: session.unreadChats),
          NavItem(Icons.donut_large_rounded, Icons.donut_large_rounded, 'Updates',
              badge: _unseenStatuses(session) > 0 ? 1 : 0),
          NavItem(Icons.call_outlined, Icons.call_rounded, 'Calls', badge: session.missedCalls),
          const NavItem(Icons.settings_outlined, Icons.settings_rounded, 'Settings'),
        ],
      ),
    );
  }

  int _unseenStatuses(Session s) =>
      s.statuses.where((x) => x.ownerId != s.uid && !x.viewers.contains(s.uid)).length;
}

/// Opens a 1:1 call with [peerUid].
Future<void> startCall(BuildContext context, {required String peerUid, required bool video, String? chatId}) {
  return Navigator.of(context).push(
    Routes.zoomFade(CallScreen.outgoing(peerUid: peerUid, video: video, chatId: chatId)),
  );
}

/// Badge dot for unseen statuses (used by tabs).
bool hasUnseen(Session s, String ownerId) =>
    s.statuses.any((x) => x.ownerId == ownerId && !x.viewers.contains(s.uid));


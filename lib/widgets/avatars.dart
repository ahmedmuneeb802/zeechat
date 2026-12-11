import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../models/models.dart';
import '../services/session.dart';

/// Resolves http(s) and data: URIs to an image provider.
ImageProvider? imageFrom(String? url) {
  if (url == null || url.isEmpty) return null;
  if (url.startsWith('data:')) {
    return MemoryImage(base64Decode(url.substring(url.indexOf(',') + 1)));
  }
  return NetworkImage(url);
}

/// Profile picture (or initials) with an optional online dot.
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.user, this.size = 52, this.showOnline = false, this.uid});

  final AppUser? user;
  final String? uid;
  final double size;
  final bool showOnline;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final u = user;
    final color =
        u?.color ?? AppColors.avatarPalette[(uid ?? '').hashCode.abs() % AppColors.avatarPalette.length];
    final img = imageFrom(u?.photoUrl);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(clipBehavior: Clip.none, children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: img == null
                ? LinearGradient(
                    colors: [color, Color.lerp(color, Colors.black, 0.25)!],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            image: img == null ? null : DecorationImage(image: img, fit: BoxFit.cover),
          ),
          alignment: Alignment.center,
          child: img != null
              ? null
              : u == null
                  ? Icon(Icons.person_rounded, color: Colors.white, size: size * 0.55)
                  : Text(u.initials,
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.34)),
        ),
        if (showOnline && (u?.online ?? false))
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: size * 0.27,
              height: size * 0.27,
              decoration: BoxDecoration(
                color: AppColors.success,
                shape: BoxShape.circle,
                border: Border.all(color: p.background, width: 2.5),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Avatar for a chat: the peer's photo, or the group's photo/icon.
class ChatAvatar extends StatelessWidget {
  const ChatAvatar({super.key, required this.chat, this.size = 52, this.showOnline = true});
  final Chat chat;
  final double size;
  final bool showOnline;

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    if (!chat.isGroup) {
      final id = chat.otherId(session.uid);
      return UserAvatar(user: session.user(id), uid: id, size: size, showOnline: showOnline);
    }
    final img = imageFrom(chat.photoUrl);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: img == null ? AppColors.auroraGradient : null,
        image: img == null ? null : DecorationImage(image: img, fit: BoxFit.cover),
      ),
      child: img == null ? Icon(Icons.groups_rounded, color: Colors.white, size: size * 0.52) : null,
    );
  }
}

String timeLabel(DateTime t) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return clockLabel(t);
  if (diff == 1) return 'Yesterday';
  if (diff < 7) return const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][t.weekday - 1];
  return '${t.day}/${t.month}/${t.year % 100}';
}

String clockLabel(DateTime t) {
  final m = t.minute.toString().padLeft(2, '0');
  return '${t.hour % 12 == 0 ? 12 : t.hour % 12}:$m ${t.hour < 12 ? 'AM' : 'PM'}';
}

String lastSeenLabel(AppUser u) {
  if (u.online) return 'online';
  final t = u.lastSeen;
  if (t == null) return 'tap here for contact info';
  final d = timeLabel(t);
  return d.contains(':') ? 'last seen today at $d' : 'last seen $d';
}

void showSnack(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

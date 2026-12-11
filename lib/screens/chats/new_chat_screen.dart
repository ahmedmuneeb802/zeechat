import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/transitions.dart';
import '../../data/countries.dart';
import '../../data/languages.dart';
import '../../models/models.dart';
import '../../services/backend/backend.dart';
import '../../widgets/avatars.dart';
import '../../widgets/common.dart';
import '../auth/profile_setup_screen.dart';
import 'chat_screen.dart';

/// Start a chat: find someone by phone number, pick a suggestion, or make a group.
class NewChatScreen extends StatefulWidget {
  const NewChatScreen({super.key, this.pickOnly = false, this.title});

  /// When true, returns the selected user instead of opening a chat.
  final bool pickOnly;
  final String? title;

  @override
  State<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends State<NewChatScreen> {
  late final Future<List<AppUser>> _users = context.read<ZeeBackend>().suggestedUsers();
  String _q = '';

  Future<void> _open(AppUser u) async {
    if (widget.pickOnly) {
      Navigator.pop(context, u);
      return;
    }
    final id = await context.read<ZeeBackend>().openDirectChat(u.uid);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(Routes.sharedAxis(ChatScreen(chatId: id)));
  }

  Future<void> _byPhone() async {
    final u = await showDialog<AppUser>(context: context, builder: (_) => const _PhoneLookupDialog());
    if (u != null) _open(u);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title ?? 'New chat')),
      body: FutureBuilder<List<AppUser>>(
        future: _users,
        builder: (context, snap) {
          final users = (snap.data ?? [])
              .where((u) => _q.isEmpty || u.name.toLowerCase().contains(_q.toLowerCase()) || u.phone.contains(_q))
              .toList();
          return ListView(
            padding: const EdgeInsets.only(bottom: 40),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: TextField(
                  onChanged: (v) => setState(() => _q = v),
                  decoration: const InputDecoration(hintText: 'Search name or number', prefixIcon: Icon(Icons.search_rounded)),
                ),
              ),
              if (!widget.pickOnly) ...[
                _Action(icon: Icons.group_add_rounded, label: 'New group', onTap: () {
                  Navigator.of(context).pushReplacement(Routes.sharedAxis(const NewGroupScreen()));
                }),
                _Action(icon: Icons.dialpad_rounded, label: 'Chat with a phone number', onTap: _byPhone),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
                child: Text('ON ZEECHAT',
                    style: TextStyle(color: p.textMuted, fontWeight: FontWeight.w700, fontSize: 12, letterSpacing: 0.8)),
              ),
              if (snap.connectionState != ConnectionState.done)
                const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))
              else if (users.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('Nobody yet. Use "Chat with a phone number" to find a friend.',
                      style: TextStyle(color: p.textMuted)),
                ),
              for (final (i, u) in users.indexed)
                FadeSlideIn(
                  index: i,
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
                    leading: UserAvatar(user: u, size: 48, showOnline: true),
                    title: Text(u.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(u.about, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.textMuted)),
                    trailing: _LangTag(code: u.lang),
                    onTap: () => _open(u),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _LangTag extends StatelessWidget {
  const _LangTag({required this.code});
  final String code;

  @override
  Widget build(BuildContext context) {
    final l = Languages.byCode(code);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text('${l.flag} ${l.name}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
        leading: Container(
          width: 48,
          height: 48,
          decoration: const BoxDecoration(gradient: AppColors.brandGradient, shape: BoxShape.circle),
          child: Icon(icon, color: Colors.white),
        ),
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        onTap: onTap,
      );
}

class _PhoneLookupDialog extends StatefulWidget {
  const _PhoneLookupDialog();

  @override
  State<_PhoneLookupDialog> createState() => _PhoneLookupDialogState();
}

class _PhoneLookupDialogState extends State<_PhoneLookupDialog> {
  final _ctrl = TextEditingController();
  Country _country = countries.first;
  String? _error;
  bool _busy = false;

  Future<void> _find() async {
    final check = checkPhone(_ctrl.text, _country);
    if (!check.valid) {
      setState(() => _error = check.error);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    AppUser? u;
    try {
      u = await context.read<ZeeBackend>().findByPhone(check.e164!);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Could not search. Check your internet.';
        });
      }
      return;
    }
    if (!mounted) return;
    if (u == null) {
      setState(() {
        _busy = false;
        _error = '${prettyPhone(check.e164!)} is not on Zeechat yet. Invite them!';
      });
    } else {
      Navigator.pop(context, u);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Chat with a phone number'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        DropdownButtonFormField<Country>(
          initialValue: _country,
          isExpanded: true,
          items: [
            for (final c in countries)
              DropdownMenuItem(value: c, child: Text('${c.flag}  ${c.name} (${c.dialCode})', overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (c) => setState(() => _country = c ?? _country),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _ctrl,
          autofocus: true,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(hintText: 'Phone number', errorText: _error, errorMaxLines: 3),
          onSubmitted: (_) => _find(),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _busy ? null : _find, child: Text(_busy ? 'Searching…' : 'Find')),
      ],
    );
  }
}

/// Create a group: pick members, then name + photo.
class NewGroupScreen extends StatefulWidget {
  const NewGroupScreen({super.key});

  @override
  State<NewGroupScreen> createState() => _NewGroupScreenState();
}

class _NewGroupScreenState extends State<NewGroupScreen> {
  late final Future<List<AppUser>> _users = context.read<ZeeBackend>().suggestedUsers();
  final _selected = <AppUser>[];
  final _name = TextEditingController();
  Uint8List? _photo;
  bool _naming = false;
  bool _busy = false;

  Future<void> _create() async {
    if (_name.text.trim().isEmpty) return;
    setState(() => _busy = true);
    final id = await context.read<ZeeBackend>().createGroup(
          _name.text.trim(),
          _selected.map((u) => u.uid).toList(),
          _photo,
        );
    if (!mounted) return;
    Navigator.of(context).pushReplacement(Routes.sharedAxis(ChatScreen(chatId: id)));
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(_naming ? 'New group' : 'Add members'),
        leading: _naming ? BackButton(onPressed: () => setState(() => _naming = false)) : null,
      ),
      floatingActionButton: _selected.isEmpty || _busy
          ? null
          : FloatingActionButton(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              onPressed: _naming ? _create : () => setState(() => _naming = true),
              child: Icon(_naming ? Icons.check_rounded : Icons.arrow_forward_rounded),
            ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        child: _naming
            ? ListView(
                key: const ValueKey('name'),
                padding: const EdgeInsets.all(24),
                children: [
                  Row(children: [
                    Pressable(
                      onTap: () async {
                        final b = await pickPhoto(context, maxWidth: 400);
                        if (b != null) setState(() => _photo = b);
                      },
                      child: CircleAvatar(
                        radius: 32,
                        backgroundColor: p.surfaceAlt,
                        backgroundImage: _photo == null ? null : MemoryImage(_photo!),
                        child: _photo == null ? Icon(Icons.add_a_photo_rounded, color: p.textMuted) : null,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: TextField(
                        controller: _name,
                        autofocus: true,
                        maxLength: 40,
                        decoration: const InputDecoration(hintText: 'Group name'),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 20),
                  Text('Members: ${_selected.length}', style: TextStyle(color: p.textMuted)),
                  const SizedBox(height: 12),
                  Wrap(spacing: 14, runSpacing: 14, children: [
                    for (final u in _selected)
                      Column(mainAxisSize: MainAxisSize.min, children: [
                        UserAvatar(user: u, size: 52),
                        const SizedBox(height: 4),
                        Text(u.name.split(' ').first, style: const TextStyle(fontSize: 12)),
                      ]),
                  ]),
                  const SizedBox(height: 20),
                  Text(
                    'Everyone reads the group in their own language: Zeechat detects each message and offers a translation.',
                    style: TextStyle(color: p.textMuted, fontSize: 12.5),
                  ),
                ],
              )
            : FutureBuilder<List<AppUser>>(
                key: const ValueKey('pick'),
                future: _users,
                builder: (_, snap) => ListView(children: [
                  AnimatedSize(
                    duration: const Duration(milliseconds: 250),
                    child: _selected.isEmpty
                        ? const SizedBox(width: double.infinity)
                        : SizedBox(
                            height: 92,
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              children: [
                                for (final u in _selected)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 12),
                                    child: GestureDetector(
                                      onTap: () => setState(() => _selected.remove(u)),
                                      child: Column(children: [
                                        UserAvatar(user: u, size: 50),
                                        Text(u.name.split(' ').first, style: const TextStyle(fontSize: 12)),
                                      ]),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                  ),
                  for (final u in snap.data ?? <AppUser>[])
                    CheckboxListTile(
                      value: _selected.contains(u),
                      activeColor: AppColors.primary,
                      secondary: UserAvatar(user: u, size: 44),
                      title: Text(u.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(Languages.byCode(u.lang).name),
                      onChanged: (v) => setState(() => v! ? _selected.add(u) : _selected.remove(u)),
                    ),
                ]),
              ),
      ),
    );
  }
}

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/languages.dart';
import '../../services/backend/backend.dart';
import '../../services/session.dart';
import '../../widgets/avatars.dart';
import '../../widgets/common.dart';
import '../../widgets/language_picker.dart';

/// Picks a photo from the camera or gallery (compressed for upload).
Future<Uint8List?> pickPhoto(BuildContext context, {double maxWidth = 640}) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: const Icon(Icons.photo_camera_rounded),
          title: const Text('Camera'),
          onTap: () => Navigator.pop(ctx, ImageSource.camera),
        ),
        ListTile(
          leading: const Icon(Icons.photo_library_rounded),
          title: const Text('Gallery'),
          onTap: () => Navigator.pop(ctx, ImageSource.gallery),
        ),
      ]),
    ),
  );
  if (source == null) return null;
  try {
    final file = await ImagePicker().pickImage(source: source, maxWidth: maxWidth, imageQuality: 80);
    return await file?.readAsBytes();
  } catch (_) {
    return null;
  }
}

/// Step 3: name, profile photo and the language you read.
class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key, this.editing = false});
  final bool editing;

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  late final _name = TextEditingController(text: context.read<Session>().me?.name ?? '');
  late final _about =
      TextEditingController(text: context.read<Session>().me?.about ?? 'Hey there! I am using Zeechat.');
  late String _lang = context.read<Session>().me?.lang ?? 'ur-Latn';
  Uint8List? _photo;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _about.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.length < 2) {
      setState(() => _error = 'Please type your name');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<ZeeBackend>().saveProfile(
            name: name,
            about: _about.text.trim().isEmpty ? 'Hey there! I am using Zeechat.' : _about.text.trim(),
            lang: _lang,
            photo: _photo,
          );
      if (widget.editing && mounted) Navigator.pop(context);
    } catch (e) {
      setState(() {
        _busy = false;
        _error = 'Could not save your profile: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final me = context.watch<Session>().me;
    final lang = Languages.byCode(_lang);
    final existing = imageFrom(me?.photoUrl);
    final ImageProvider? img = _photo != null ? MemoryImage(_photo!) : existing;

    return Scaffold(
      appBar: AppBar(title: Text(widget.editing ? 'Edit profile' : 'Profile info')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          children: [
            if (!widget.editing)
              Text('Add your name and an optional profile photo.',
                  textAlign: TextAlign.center, style: TextStyle(color: p.textMuted)),
            const SizedBox(height: 24),
            Center(
              child: Pressable(
                onTap: () async {
                  final b = await pickPhoto(context, maxWidth: 400);
                  if (b != null) setState(() => _photo = b);
                },
                child: Stack(children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    width: 128,
                    height: 128,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p.surfaceAlt,
                      image: img == null ? null : DecorationImage(image: img, fit: BoxFit.cover),
                    ),
                    child: img == null ? Icon(Icons.add_a_photo_rounded, size: 42, color: p.textMuted) : null,
                  ),
                  Positioned(
                    right: 4,
                    bottom: 4,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        gradient: AppColors.brandGradient,
                        shape: BoxShape.circle,
                        border: Border.all(color: p.background, width: 3),
                      ),
                      child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 18),
                    ),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 28),
            TextField(
              controller: _name,
              maxLength: 25,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(hintText: 'Your name', prefixIcon: Icon(Icons.person_rounded)),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _about,
              maxLength: 139,
              decoration: const InputDecoration(hintText: 'About', prefixIcon: Icon(Icons.info_outline_rounded)),
            ),
            const SizedBox(height: 6),
            Text('Language you speak and read', style: TextStyle(color: p.textMuted, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Pressable(
              onTap: () async {
                final c = await showLanguagePicker(context, selected: _lang, title: 'Your language');
                if (c != null) setState(() => _lang = c);
              },
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: p.surfaceAlt,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(children: [
                  Text(lang.flag, style: const TextStyle(fontSize: 26)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(lang.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      Text(lang.nativeName, style: TextStyle(color: p.textMuted)),
                    ]),
                  ),
                  Icon(Icons.keyboard_arrow_down_rounded, color: p.textMuted),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Messages, voice notes and calls in other languages can be translated into this one. '
              'You can change it per chat later.',
              style: TextStyle(color: p.textMuted, fontSize: 12.5, height: 1.4),
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Text(_error!, style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 28),
            _busy
                ? const Center(child: CircularProgressIndicator())
                : PrimaryButton(
                    label: widget.editing ? 'Save' : 'Create account',
                    icon: widget.editing ? Icons.check_rounded : Icons.arrow_forward_rounded,
                    onTap: _save,
                  ),
          ],
        ),
      ),
    );
  }
}

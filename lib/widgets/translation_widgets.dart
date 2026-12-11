import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../data/languages.dart';
import '../models/models.dart';
import '../services/settings_controller.dart';
import '../services/translation_service.dart';
import 'common.dart';
import 'language_picker.dart';

/// "The language we're talking": the language I've been writing in most in
/// this chat (falls back to my own language).
String conversationLanguage(List<Message> messages, String me, String myLang) {
  final counts = <String, int>{};
  var seen = 0;
  for (final m in messages) {
    if (seen >= 40) break;
    if (m.senderId != me || m.lang == null || m.type != MsgType.text) continue;
    if (m.text.trim().length < 2) continue;
    counts[m.lang!] = (counts[m.lang!] ?? 0) + 1;
    seen++;
  }
  if (counts.isEmpty) return myLang;
  return counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
}

/// Turns a target setting ('auto' / 'me' / code) into a language code for a
/// message written in [src].
String resolveTarget(String setting, {required String src, required String convLang, required String myLang}) {
  if (setting == TrTarget.mine) return myLang;
  // Messages already in the chat's language need no translation.
  if (setting == TrTarget.auto) return convLang;
  return setting;
}

String describeTarget(String setting, {required String convLang, required String myLang}) {
  if (setting == TrTarget.auto) return 'Chat language (${Languages.byCode(convLang).name})';
  if (setting == TrTarget.mine) return 'My language (${Languages.byCode(myLang).name})';
  return Languages.byCode(setting).name;
}

/// Text that detects its own language and, depending on [mode], offers a
/// "Translate" button or shows the translation directly.
class TranslatableText extends StatefulWidget {
  const TranslatableText({
    super.key,
    required this.text,
    required this.lang,
    required this.mode,
    required this.targetFor,
    required this.style,
    this.enabled = true,
    this.mutedColor,
    this.userLang,
    this.compact = false,
    this.accent = AppColors.primary,
  });

  final String text;
  final String? lang;
  final TrMode mode;
  final String Function(String src) targetFor;
  final TextStyle style;

  /// False for my own messages (no translate button on what I wrote).
  final bool enabled;
  final Color? mutedColor;
  final String? userLang;
  final bool compact;

  /// Colour of the Translate chip and labels (white on coloured backgrounds).
  final Color accent;

  @override
  State<TranslatableText> createState() => TranslatableTextState();
}

class TranslatableTextState extends State<TranslatableText> {
  String? _src;
  String? _translated;
  bool _loading = false;
  bool _failed = false;
  bool _open = false; // manual mode: translation expanded
  bool _original = false; // auto mode: showing original

  @override
  void initState() {
    super.initState();
    _src = Languages.normalize(widget.lang);
    if (_src == null && widget.enabled) _detect();
    _maybeAuto();
  }

  @override
  void didUpdateWidget(covariant TranslatableText oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget;
    if (old.text != widget.text || old.lang != widget.lang) {
      _src = Languages.normalize(widget.lang);
      _translated = null;
      if (_src == null && widget.enabled) _detect();
    }
    if (old.mode != widget.mode || old.targetFor(_src ?? '') != widget.targetFor(_src ?? '')) {
      _translated = null;
      _failed = false;
    }
    _maybeAuto();
  }

  Future<void> _detect() async {
    final d = await context.read<TranslationService>().detect(widget.text, userLang: widget.userLang);
    if (!mounted) return;
    setState(() => _src = d);
    _maybeAuto();
  }

  String? get _target => _src == null ? null : widget.targetFor(_src!);

  bool get needsTranslation =>
      widget.enabled &&
      widget.mode != TrMode.off &&
      _src != null &&
      _target != null &&
      _target != _src &&
      widget.text.trim().isNotEmpty;

  void _maybeAuto() {
    if (widget.mode == TrMode.auto && needsTranslation && _translated == null && !_loading && !_failed) {
      WidgetsBinding.instance.addPostFrameCallback((_) => translate());
    }
  }

  /// Public so long-press menus can trigger it.
  Future<void> translate() async {
    if (!needsTranslation) return;
    final svc = context.read<TranslationService>();
    final cached = svc.cached(widget.text, _src!, _target!);
    setState(() {
      _open = true;
      _original = false;
      _failed = false;
      _translated = cached;
      _loading = cached == null;
    });
    if (cached != null) return;
    final out = await svc.translate(widget.text, _src!, _target!);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _translated = out;
      _failed = out == null;
    });
  }

  void toggle() {
    if (widget.mode == TrMode.auto) {
      setState(() => _original = !_original);
    } else if (_open) {
      setState(() => _open = false);
    } else {
      translate();
    }
  }

  bool get showingTranslation => widget.mode == TrMode.auto ? !_original : _open;

  @override
  Widget build(BuildContext context) {
    final muted = widget.mutedColor ?? Palette.of(context).textMuted;
    final srcLang = _src == null ? null : Languages.byCode(_src);
    final dst = _target == null ? null : Languages.byCode(_target);
    TextDirection dir(AppLanguage? l) => l?.rtl ?? false ? TextDirection.rtl : TextDirection.ltr;

    final original = Text(widget.text, style: widget.style, textDirection: dir(srcLang));
    if (!needsTranslation) return original;

    Widget meta(String label, {VoidCallback? onTap, IconData icon = Icons.translate_rounded}) => GestureDetector(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 13, color: widget.accent),
              const SizedBox(width: 4),
              Flexible(
                child: Text(label,
                    style: TextStyle(color: muted, fontSize: 11.5, fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
        );

    final pair = '${srcLang!.name} → ${dst!.name}';

    if (widget.mode == TrMode.auto) {
      final showTr = !_original && _translated != null;
      return AnimatedSize(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        alignment: AlignmentDirectional.topStart,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: showTr
                ? Text(_translated!, key: const ValueKey('t'), style: widget.style, textDirection: dir(dst))
                : KeyedSubtree(key: const ValueKey('o'), child: original),
          ),
          if (_loading)
            const Padding(padding: EdgeInsets.only(top: 6), child: TypingDots())
          else if (_failed)
            meta('Translation unavailable · Retry', onTap: translate, icon: Icons.cloud_off_rounded)
          else
            meta(showTr ? 'Translated from ${srcLang.name} · See original' : 'Original · See translation',
                onTap: toggle),
        ]),
      );
    }

    // Manual: original stays, translation slides open below it.
    return AnimatedSize(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      alignment: AlignmentDirectional.topStart,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        original,
        if (!_open)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _TranslateChip(label: widget.compact ? 'Translate' : 'Translate · $pair', onTap: translate, color: widget.accent),
          )
        else if (_loading)
          const Padding(padding: EdgeInsets.only(top: 8), child: TypingDots())
        else if (_failed)
          meta('Can’t translate ${srcLang.name} right now · Retry', onTap: translate, icon: Icons.cloud_off_rounded)
        else ...[
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.only(left: 10),
            decoration: BoxDecoration(
              border: BorderDirectional(start: BorderSide(color: widget.accent, width: 3)),
            ),
            child: Text(_translated ?? '', style: widget.style, textDirection: dir(dst)),
          ),
          meta('$pair · Hide', onTap: toggle),
        ],
      ]),
    );
  }
}

class _TranslateChip extends StatelessWidget {
  const _TranslateChip({required this.label, required this.onTap, required this.color});
  final String label;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutBack,
      builder: (_, v, c) => Transform.scale(scale: v, alignment: AlignmentDirectional.centerStart, child: c),
      child: Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.translate_rounded, size: 14, color: color),
            const SizedBox(width: 5),
            Flexible(
              child: Text(label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Sheet to set translation for one chat/group (overrides the app setting).
Future<void> showChatTranslationSheet(
  BuildContext context, {
  required String chatId,
  required String title,
  required String convLang,
  required String myLang,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => _ChatTranslationSheet(chatId: chatId, title: title, convLang: convLang, myLang: myLang),
  );
}

class _ChatTranslationSheet extends StatelessWidget {
  const _ChatTranslationSheet({required this.chatId, required this.title, required this.convLang, required this.myLang});
  final String chatId, title, convLang, myLang;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsController>();
    final p = Palette.of(context);
    final ct = s.chatTranslation(chatId);
    final mode = s.modeFor(chatId);
    final target = s.targetFor(chatId);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Translation for $title',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(ct.isInherited ? 'Using your app-wide setting' : 'Custom setting for this chat',
              style: TextStyle(color: p.textMuted)),
          const SizedBox(height: 18),
          SegmentedButton<TrMode>(
            segments: const [
              ButtonSegment(value: TrMode.off, label: Text('Off'), icon: Icon(Icons.block_rounded)),
              ButtonSegment(value: TrMode.manual, label: Text('Button'), icon: Icon(Icons.touch_app_rounded)),
              ButtonSegment(value: TrMode.auto, label: Text('Auto'), icon: Icon(Icons.auto_awesome_rounded)),
            ],
            selected: {mode},
            onSelectionChanged: (v) => s.setChatTranslation(
              chatId,
              ChatTranslation(mode: v.first, target: ct.target, captions: ct.captions),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            switch (mode) {
              TrMode.off => 'Messages are never translated in this chat.',
              TrMode.manual => 'Zeechat detects other languages and shows a Translate button.',
              TrMode.auto => 'Messages in other languages are translated automatically. Tap to see the original.',
            },
            style: TextStyle(color: p.textMuted, fontSize: 12.5),
          ),
          const SizedBox(height: 14),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.language_rounded, color: AppColors.primary),
            title: const Text('Translate into', style: TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(describeTarget(target, convLang: convLang, myLang: myLang)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              final v = await pickTargetLanguage(context, selected: target, convLang: convLang, myLang: myLang);
              if (v != null) {
                s.setChatTranslation(chatId, ChatTranslation(mode: ct.mode, target: v, captions: ct.captions));
              }
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.closed_caption_rounded, color: AppColors.primary),
            title: const Text('Translated captions in calls', style: TextStyle(fontWeight: FontWeight.w600)),
            value: s.captionsFor(chatId),
            onChanged: (v) => s.setChatTranslation(chatId, ChatTranslation(mode: ct.mode, target: ct.target, captions: v)),
          ),
          if (!ct.isInherited)
            TextButton.icon(
              onPressed: () => s.setChatTranslation(chatId, const ChatTranslation()),
              icon: const Icon(Icons.restart_alt_rounded),
              label: const Text('Use app-wide setting'),
            ),
        ]),
      ),
    );
  }
}

Future<String?> pickTargetLanguage(
  BuildContext context, {
  required String selected,
  String? convLang,
  required String myLang,
}) =>
    showLanguagePicker(
      context,
      selected: selected,
      title: 'Translate into',
      extra: [
        (
          value: TrTarget.auto,
          title: 'Language of the chat',
          subtitle: convLang == null
              ? 'Whatever language you are chatting in'
              : 'Currently ${Languages.byCode(convLang).name}',
          icon: Icons.auto_awesome_rounded,
        ),
        (
          value: TrTarget.mine,
          title: 'My language',
          subtitle: Languages.byCode(myLang).name,
          icon: Icons.person_rounded,
        ),
      ],
    );

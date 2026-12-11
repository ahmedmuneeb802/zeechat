import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../data/languages.dart';

/// An extra row shown above the language list (e.g. "Auto").
typedef PickerOption = ({String value, String title, String subtitle, IconData icon});

/// Searchable sheet with all 130+ languages, Pakistani languages first.
/// Returns the chosen language code (or an [extra] option's value).
Future<String?> showLanguagePicker(
  BuildContext context, {
  String? selected,
  String title = 'Choose language',
  List<PickerOption> extra = const [],
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _LanguagePickerSheet(selected: selected, title: title, extra: extra),
  );
}

class _LanguagePickerSheet extends StatefulWidget {
  const _LanguagePickerSheet({this.selected, required this.title, this.extra = const []});
  final String? selected;
  final String title;
  final List<PickerOption> extra;

  @override
  State<_LanguagePickerSheet> createState() => _LanguagePickerSheetState();
}

class _LanguagePickerSheetState extends State<_LanguagePickerSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final q = _q.toLowerCase().trim();
    bool match(AppLanguage l) =>
        q.isEmpty || l.name.toLowerCase().contains(q) || l.nativeName.toLowerCase().contains(q) || l.code == q;
    final pk = Languages.all.where((l) => l.pakistani && match(l)).toList();
    final world = Languages.all.where((l) => !l.pakistani && match(l)).toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    Widget header(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
          child: Text(t,
              style: TextStyle(color: p.textMuted, fontWeight: FontWeight.w700, fontSize: 12, letterSpacing: 0.8)),
        );

    Widget check(bool sel) => AnimatedScale(
          scale: sel ? 1 : 0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutBack,
          child: const Icon(Icons.check_circle_rounded, color: AppColors.primary),
        );

    Widget tile(AppLanguage l) => ListTile(
          leading: Text(l.flag, style: const TextStyle(fontSize: 24)),
          title: Text(l.name, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(
            l.engine == Engine.ai ? '${l.nativeName}  ·  AI translation' : l.nativeName,
            style: TextStyle(color: p.textMuted),
          ),
          trailing: check(l.code == widget.selected),
          onTap: () => Navigator.pop(context, l.code),
        );

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.82,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Text(widget.title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: TextField(
            onChanged: (v) => setState(() => _q = v),
            decoration: InputDecoration(
              hintText: 'Search ${Languages.count} languages',
              prefixIcon: const Icon(Icons.search_rounded),
            ),
          ),
        ),
        Expanded(
          child: ListView(children: [
            if (q.isEmpty)
              for (final e in widget.extra)
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                    child: Icon(e.icon, color: AppColors.primary),
                  ),
                  title: Text(e.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(e.subtitle, style: TextStyle(color: p.textMuted)),
                  trailing: check(widget.selected == e.value),
                  onTap: () => Navigator.pop(context, e.value),
                ),
            if (pk.isNotEmpty) header('PAKISTAN'),
            ...pk.map(tile),
            if (world.isNotEmpty) header('ALL LANGUAGES'),
            ...world.map(tile),
          ]),
        ),
      ]),
    );
  }
}

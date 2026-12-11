import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/transitions.dart';
import '../../data/countries.dart';
import '../../data/languages.dart';
import '../../services/backend/backend.dart';
import '../../services/session.dart';
import '../../services/settings_controller.dart';
import '../../services/sound_service.dart';
import '../../widgets/avatars.dart';
import '../../widgets/common.dart';
import '../../widgets/language_picker.dart';
import '../../widgets/translation_widgets.dart';
import '../auth/profile_setup_screen.dart';

class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final session = context.watch<Session>();
    final s = context.watch<SettingsController>();
    final backend = context.read<ZeeBackend>();
    final me = session.me;
    final myLang = me?.lang ?? 'en';

    Widget section(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 8),
          child: Text(t, style: TextStyle(color: p.textMuted, fontWeight: FontWeight.w700, fontSize: 12.5, letterSpacing: 0.6)),
        );

    Widget card(List<Widget> children) => Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: p.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(children: children),
        );

    return AuroraBackground(
      child: ListView(
        padding: EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top + 12, 0, 150),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text('Settings', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900)),
          ),
          const SizedBox(height: 14),
          FadeSlideIn(
            child: Pressable(
              onTap: () => Navigator.of(context).push(Routes.sharedAxis(const ProfileSetupScreen(editing: true))),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: AppColors.brandGradient,
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 10))],
                ),
                child: Row(children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: const BoxDecoration(color: Colors.white30, shape: BoxShape.circle),
                    child: UserAvatar(user: me, size: 66),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(me?.name ?? '', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(me?.about ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70)),
                      const SizedBox(height: 4),
                      Text(prettyPhone(me?.phone ?? ''), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                  const Icon(Icons.edit_rounded, color: Colors.white),
                ]),
              ),
            ),
          ),
          section('MY LANGUAGE'),
          card([
            ListTile(
              leading: Text(Languages.byCode(myLang).flag, style: const TextStyle(fontSize: 26)),
              title: Text(Languages.byCode(myLang).name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('The language you speak and read'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                final c = await showLanguagePicker(context, selected: myLang, title: 'Your language');
                if (c != null && me != null) {
                  await backend.saveProfile(name: me.name, about: me.about, lang: c);
                }
              },
            ),
          ]),
          section('TRANSLATION · WHOLE APP'),
          card([
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
              child: SizedBox(
                width: double.infinity,
                child: SegmentedButton<TrMode>(
                  segments: const [
                    ButtonSegment(value: TrMode.off, label: Text('Off')),
                    ButtonSegment(value: TrMode.manual, label: Text('Button')),
                    ButtonSegment(value: TrMode.auto, label: Text('Auto')),
                  ],
                  selected: {s.trMode},
                  onSelectionChanged: (v) => s.trMode = v.first,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                switch (s.trMode) {
                  TrMode.off => 'No translation anywhere unless a chat turns it on.',
                  TrMode.manual => 'Zeechat detects when someone writes in another language and shows a Translate button.',
                  TrMode.auto => 'Messages in other languages are translated as they arrive.',
                },
                style: TextStyle(color: p.textMuted, fontSize: 12.5),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.language_rounded, color: AppColors.primary),
              title: const Text('Translate into'),
              subtitle: Text(switch (s.trTarget) {
                TrTarget.auto => 'The language of each chat (e.g. Roman English / Roman Urdu)',
                TrTarget.mine => 'My language (${Languages.byCode(myLang).name})',
                _ => Languages.byCode(s.trTarget).name,
              }),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                final v = await pickTargetLanguage(context, selected: s.trTarget, myLang: myLang);
                if (v != null) s.trTarget = v;
              },
            ),
            SwitchListTile(
              secondary: const Icon(Icons.graphic_eq_rounded, color: AppColors.primary),
              title: const Text('Voice note transcripts'),
              subtitle: const Text('Show the text of voice notes under the real audio'),
              value: s.voiceTranscripts,
              onChanged: (v) => s.voiceTranscripts = v,
            ),
            SwitchListTile(
              secondary: const Icon(Icons.closed_caption_rounded, color: AppColors.primary),
              title: const Text('Call captions'),
              subtitle: const Text('Read translated text during audio & video calls'),
              value: s.callCaptions,
              onChanged: (v) => s.callCaptions = v,
            ),
            SwitchListTile(
              secondary: const Icon(Icons.donut_large_rounded, color: AppColors.primary),
              title: const Text('Translate status updates'),
              value: s.translateStatus,
              onChanged: (v) => s.translateStatus = v,
            ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
            child: Text('Each chat or group can override this. Open a chat and tap the translate icon.',
                style: TextStyle(color: p.textMuted, fontSize: 12)),
          ),
          section('SUPPORTED LANGUAGES'),
          card([
            ListTile(
              leading: const Icon(Icons.public_rounded, color: AppColors.primary),
              title: Text('${Languages.count} languages'),
              subtitle: Text(
                'Including ${Languages.all.where((l) => l.pakistani).map((l) => l.name.split(' ').first).toSet().join(', ')}',
              ),
              onTap: () => showLanguagePicker(context, title: 'Supported languages'),
            ),
          ]),
          section('PRIVACY & CHATS'),
          card([
            SwitchListTile(
              secondary: const Icon(Icons.music_note_rounded),
              title: const Text('In-app sounds'),
              subtitle: const Text('Reactions, sent and received messages'),
              value: s.sounds,
              onChanged: (v) {
                s.sounds = v;
                Sounds.enabled = v;
              },
            ),
            SwitchListTile(
              secondary: const Icon(Icons.done_all_rounded),
              title: const Text('Read receipts'),
              value: s.readReceipts,
              onChanged: (v) => s.readReceipts = v,
            ),
            ListTile(
              leading: const Icon(Icons.dark_mode_rounded),
              title: const Text('Theme'),
              trailing: SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto_rounded)),
                  ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_rounded)),
                  ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_rounded)),
                ],
                selected: {s.themeMode},
                onSelectionChanged: (v) => s.themeMode = v.first,
              ),
            ),
          ]),
          section('ACCOUNT'),
          card([
            if (backend.isDemo)
              const ListTile(
                leading: Icon(Icons.science_rounded, color: AppColors.amber),
                title: Text('Demo mode'),
                subtitle: Text('Connect Firebase to chat with real friends (see README).'),
              ),
            ListTile(
              leading: const Icon(Icons.logout_rounded, color: AppColors.danger),
              title: const Text('Log out', style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600)),
              onTap: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Log out of Zeechat?'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Log out')),
                    ],
                  ),
                );
                if (ok == true) await backend.signOut();
              },
            ),
          ]),
          const SizedBox(height: 20),
          Center(child: Text('Zeechat 1.0', style: TextStyle(color: p.textMuted, fontSize: 12))),
        ],
      ),
    );
  }
}

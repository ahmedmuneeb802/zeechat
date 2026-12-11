import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/transitions.dart';
import '../../data/languages.dart';
import '../../services/backend/backend.dart';
import '../../widgets/common.dart';
import 'phone_screen.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  static const _greetings = [
    'Hello', 'السلام علیکم', 'Salam, kya haal hai?', 'تاسو څنګه یاست؟', 'ڪيئن آهيو؟', 'کی حال اے؟',
    'Привет', 'Hola', '你好', 'Bonjour', 'こんにちは', 'Merhaba', 'नमस्ते',
  ];
  int _i = 0;
  late final Timer _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 1700), (_) => setState(() => _i = (_i + 1) % _greetings.length));
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final demo = context.read<ZeeBackend>().isDemo;
    return Scaffold(
      body: AuroraBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(children: [
              const Spacer(flex: 2),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.6, end: 1),
                duration: const Duration(milliseconds: 900),
                curve: Curves.elasticOut,
                builder: (_, v, c) => Transform.scale(scale: v, child: c),
                child: Container(
                  width: 112,
                  height: 112,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(36),
                    boxShadow: [
                      BoxShadow(color: AppColors.primary.withValues(alpha: 0.45), blurRadius: 40, offset: const Offset(0, 16)),
                    ],
                  ),
                  child: Image.asset('assets/icon/zeechat.png'),
                ),
              ),
              const SizedBox(height: 28),
              Text('Zeechat',
                  style: Theme.of(context).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w900, letterSpacing: -1)),
              const SizedBox(height: 12),
              SizedBox(
                height: 40,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 500),
                  transitionBuilder: (c, a) => FadeTransition(
                    opacity: a,
                    child: SlideTransition(
                      position: Tween(begin: const Offset(0, 0.5), end: Offset.zero).animate(a),
                      child: c,
                    ),
                  ),
                  child: Text(
                    _greetings[_i],
                    key: ValueKey(_i),
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: AppColors.primary),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Chat, send voice notes and call anyone.\nZeechat translates ${Languages.count}+ languages, including Urdu, Sindhi, Punjabi, Pashto and Balochi.',
                textAlign: TextAlign.center,
                style: TextStyle(color: p.textMuted, height: 1.5, fontSize: 15),
              ),
              const Spacer(flex: 3),
              if (demo)
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.amber.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Row(children: [
                    Icon(Icons.science_rounded, color: AppColors.amber, size: 20),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text('Demo mode: Firebase isn’t configured, so codes are shown on screen and friends are simulated.',
                          style: TextStyle(fontSize: 12.5)),
                    ),
                  ]),
                ),
              Text(
                'Tap "Agree & continue" to accept the Terms of Service and Privacy Policy.',
                textAlign: TextAlign.center,
                style: TextStyle(color: p.textMuted, fontSize: 12.5),
              ),
              const SizedBox(height: 14),
              PrimaryButton(
                label: 'Agree & continue',
                icon: Icons.arrow_forward_rounded,
                onTap: () => Navigator.of(context).push(Routes.sharedAxis(const PhoneScreen())),
              ),
              const SizedBox(height: 24),
            ]),
          ),
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:animations/animations.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'core/theme/app_theme.dart';
import 'app_check_token.dart';
import 'firebase_options.dart';
import 'screens/auth/welcome_screen.dart';
import 'screens/auth/profile_setup_screen.dart';
import 'screens/home_shell.dart';
import 'screens/splash_screen.dart';
import 'services/ai_service.dart';
import 'services/audio_service.dart';
import 'services/backend/backend.dart';
import 'services/backend/demo_backend.dart';
import 'services/backend/firebase_backend.dart';
import 'services/session.dart';
import 'services/settings_controller.dart';
import 'services/sound_service.dart';
import 'services/speech_service.dart';
import 'services/translation_service.dart';

/// Force demo mode even when Firebase is configured: --dart-define=ZEE_DEMO=true
const forceDemo = bool.fromEnvironment('ZEE_DEMO');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: Colors.transparent,
  ));

  // Draw first: slow phones must never sit on the native icon while services load.
  runApp(const _Boot());
}

/// Starts the services behind the logo, and shows what went wrong if they can't.
class _Boot extends StatefulWidget {
  const _Boot();

  @override
  State<_Boot> createState() => _BootState();
}

class _BootState extends State<_Boot> {
  SettingsController? _settings;
  ZeeBackend? _backend;
  String? _error;
  String _step = 'settings';

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      _step = 'settings';
      final settings = await SettingsController.load().timeout(const Duration(seconds: 20));
      Sounds.enabled = settings.sounds;
      _step = 'Firebase';
      final backend = await _connect(settings).timeout(const Duration(seconds: 30));
      if (!mounted) return;
      setState(() {
        _settings = settings;
        _backend = backend;
      });
    } catch (e) {
      debugPrint('Startup failed at $_step: $e');
      if (mounted) setState(() => _error = '$_step: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings, backend = _backend;
    if (settings == null || backend == null) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: const Color(0xFF0B1014),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Image.asset('assets/icon/zeechat.png', width: 112),
                if (_error != null) ...[
                  const SizedBox(height: 24),
                  const Text('Zeechat couldn’t start', style: TextStyle(color: Colors.white, fontSize: 18)),
                  const SizedBox(height: 8),
                  Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white60, fontSize: 12)),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () {
                      setState(() => _error = null);
                      _start();
                    },
                    child: const Text('Try again'),
                  ),
                ],
              ]),
            ),
          ),
        ),
      );
    }
    return MultiProvider(
      providers: [
        Provider<ZeeBackend>.value(value: backend),
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider(create: (_) => Session(backend)..isMuted = settings.isMuted),
        ChangeNotifierProvider(create: (_) => AiService(backend, settings.prefs)),
        ChangeNotifierProvider(create: (c) => TranslationService(backend, c.read<AiService>())),
        ChangeNotifierProvider(create: (_) => SpeechService()),
        ChangeNotifierProvider(create: (_) => VoiceRecorder()),
        ChangeNotifierProvider(create: (_) => VoicePlayer()),
      ],
      child: const ZeechatApp(),
    );
  }
}

/// Uses Firebase when it has been connected, otherwise demo mode.
Future<ZeeBackend> _connect(SettingsController settings) async {
  if (forceDemo) return DemoBackend(settings.prefs);
  final FirebaseOptions options;
  try {
    options = DefaultFirebaseOptions.currentPlatform;
  } on UnsupportedError catch (e) {
    debugPrint('Starting in demo mode: $e');
    return DemoBackend(settings.prefs);
  }
  if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: options);
  // Firebase AI Logic only answers approved copies of the app. Don't wait for it:
  // chats work without it.
  unawaited(FirebaseAppCheck.instance
      // Shared test token so APKs shared outside the Play Store can use the AI.
      .activate(providerAndroid: const AndroidDebugProvider(debugToken: appCheckToken))
      .catchError((Object e) => debugPrint('App Check not active: $e')));
  return FirebaseBackend();
}

class ZeechatApp extends StatefulWidget {
  const ZeechatApp({super.key});

  @override
  State<ZeechatApp> createState() => _ZeechatAppState();
}

class _ZeechatAppState extends State<ZeechatApp> with WidgetsBindingObserver {
  bool _opening = true;

  @override
  void initState() {
    super.initState();
    Timer(const Duration(milliseconds: 2100), () {
      if (mounted) setState(() => _opening = false);
    });
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final backend = context.read<ZeeBackend>();
    if (backend.uid == null) return;
    backend.setOnline(state == AppLifecycleState.resumed);
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final stage = context.select<Session, Stage>((s) => s.stage);
    final Widget page = switch (_opening ? Stage.loading : stage) {
      Stage.loading => const SplashScreen(key: ValueKey('splash')),
      Stage.signedOut => const WelcomeScreen(key: ValueKey('welcome')),
      Stage.needsProfile => const ProfileSetupScreen(key: ValueKey('profile')),
      Stage.ready => const HomeShell(key: ValueKey('home')),
    };
    return MaterialApp(
      title: 'Zeechat',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: settings.themeMode,
      themeAnimationDuration: const Duration(milliseconds: 400),
      home: PageTransitionSwitcher(
        duration: const Duration(milliseconds: 650),
        transitionBuilder: (child, a, s) => FadeThroughTransition(
          animation: a,
          secondaryAnimation: s,
          child: child,
        ),
        child: page,
      ),
    );
  }
}

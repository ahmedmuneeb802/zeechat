import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/countries.dart';
import '../../models/models.dart';
import '../../services/backend/backend.dart';

/// Step 2: enter the 6-digit code that was sent on WhatsApp.
class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key, required this.request});
  final OtpRequest request;

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> with SingleTickerProviderStateMixin {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  late OtpRequest _req = widget.request;
  String? _error;
  bool _busy = false;
  int _seconds = 60;
  Timer? _timer;
  bool _showBanner = false;
  late final AnimationController _shake =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 450));

  @override
  void initState() {
    super.initState();
    _startTimer();
    if (_req.demoCode != null) {
      Future.delayed(const Duration(milliseconds: 900), () {
        if (mounted) setState(() => _showBanner = true);
      });
    }
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _seconds = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_seconds == 0) {
        t.cancel();
      } else {
        setState(() => _seconds--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _shake.dispose();
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_ctrl.text.length != 6 || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<ZeeBackend>().verifyOtp(_req.phone, _ctrl.text);
      if (!mounted) return;
      // Session switches to profile setup / home; clear the auth pages.
      Navigator.of(context).popUntil((r) => r.isFirst);
    } on BackendException catch (e) {
      _fail(e.message);
    } catch (_) {
      _fail('Verification failed. Please try again.');
    }
  }

  void _fail(String msg) {
    if (!mounted) return;
    HapticFeedback.heavyImpact();
    _shake.forward(from: 0);
    setState(() {
      _busy = false;
      _error = msg;
      _ctrl.clear();
    });
    _focus.requestFocus();
  }

  Future<void> _resend() async {
    try {
      final r = await context.read<ZeeBackend>().sendOtp(_req.phone);
      if (!mounted) return;
      setState(() {
        _req = r;
        _error = null;
        _showBanner = r.demoCode != null;
      });
      _startTimer();
    } on BackendException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Scaffold(
      appBar: AppBar(),
      body: Stack(children: [
        SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: const Color(0xFF25D366).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(Icons.chat_rounded, color: Color(0xFF25D366), size: 32),
              ),
              const SizedBox(height: 20),
              Text('Verify your number',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Text.rich(
                TextSpan(children: [
                  const TextSpan(text: 'We sent a 6-digit code on WhatsApp to '),
                  TextSpan(
                      text: prettyPhone(_req.phone),
                      style: TextStyle(fontWeight: FontWeight.w800, color: p.text)),
                  const TextSpan(text: '. Wrong number? '),
                ]),
                style: TextStyle(color: p.textMuted, height: 1.45),
              ),
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: const Text('Edit number',
                    style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 34),
              AnimatedBuilder(
                animation: _shake,
                builder: (_, c) => Transform.translate(
                  offset: Offset(sin(_shake.value * pi * 6) * 12 * (1 - _shake.value), 0),
                  child: c,
                ),
                child: _CodeBoxes(
                  controller: _ctrl,
                  focus: _focus,
                  error: _error != null,
                  onChanged: (v) {
                    setState(() => _error = null);
                    if (v.length == 6) _verify();
                  },
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 250),
                child: _error == null
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: Text(_error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600)),
                      ),
              ),
              const SizedBox(height: 28),
              if (_busy)
                const Center(child: CircularProgressIndicator())
              else
                Center(
                  child: _seconds > 0
                      ? Text('Resend code in 0:${_seconds.toString().padLeft(2, '0')}',
                          style: TextStyle(color: p.textMuted))
                      : TextButton.icon(
                          onPressed: _resend,
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Resend code on WhatsApp'),
                        ),
                ),
            ],
          ),
        ),
        // Demo mode: show the code as an incoming WhatsApp notification.
        AnimatedPositioned(
          duration: const Duration(milliseconds: 550),
          curve: Curves.easeOutBack,
          top: _showBanner ? MediaQuery.paddingOf(context).top + 8 : -140,
          left: 12,
          right: 12,
          child: GestureDetector(
            onTap: () {
              _ctrl.text = _req.demoCode ?? '';
              setState(() => _showBanner = false);
              _verify();
            },
            child: Material(
              elevation: 12,
              borderRadius: BorderRadius.circular(20),
              color: p.surface,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: const Color(0xFF25D366), borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.chat_rounded, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('WhatsApp · Zeechat (demo)', style: TextStyle(color: p.textMuted, fontSize: 12)),
                      const SizedBox(height: 2),
                      Text('${_req.demoCode} is your Zeechat verification code.',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      const Text('Tap to fill', style: TextStyle(color: AppColors.primary, fontSize: 12)),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _CodeBoxes extends StatelessWidget {
  const _CodeBoxes({required this.controller, required this.focus, required this.onChanged, required this.error});
  final TextEditingController controller;
  final FocusNode focus;
  final ValueChanged<String> onChanged;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Stack(children: [
      // Invisible field that owns the keyboard (and SMS/autofill suggestions).
      Opacity(
        opacity: 0,
        child: TextField(
          controller: controller,
          focusNode: focus,
          autofocus: true,
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.oneTimeCode],
          maxLength: 6,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: onChanged,
        ),
      ),
      GestureDetector(
        onTap: focus.requestFocus,
        child: ValueListenableBuilder(
          valueListenable: controller,
          builder: (_, v, _) => Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(6, (i) {
              final filled = i < v.text.length;
              final active = i == v.text.length;
              return Expanded(
                child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 4),
                height: 58,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: p.surfaceAlt,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: error
                        ? AppColors.danger
                        : active
                            ? AppColors.primary
                            : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: AnimatedScale(
                  scale: filled ? 1 : 0.4,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutBack,
                  child: Text(filled ? v.text[i] : '',
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                ),
              ));
            }),
          ),
        ),
      ),
    ]);
  }
}

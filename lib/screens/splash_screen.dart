import 'dart:math';

import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

/// Opening animation: the logo springs in, ripples spread and the name appears
/// letter by letter. Continues from the native splash (same colour and logo).
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1900))..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _part(double a, double b, Curve curve) => curve.transform(((_c.value - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B1014),
      body: Center(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) {
            final pop = 0.8 + 0.2 * _part(0, .5, Curves.elasticOut);
            return Column(mainAxisSize: MainAxisSize.min, children: [
              CustomPaint(
                painter: _Ripples(_c.value),
                child: Transform.rotate(
                  angle: (1 - _part(0, .4, Curves.easeOutBack)) * -pi / 14,
                  child: Transform.scale(scale: pop, child: Image.asset('assets/icon/zeechat.png', width: 112)),
                ),
              ),
              const SizedBox(height: 30),
              Row(mainAxisSize: MainAxisSize.min, children: [
                for (final (i, ch) in 'Zeechat'.split('').indexed)
                  Builder(builder: (_) {
                    final v = _part(.28 + i * .05, .55 + i * .05, Curves.easeOutCubic);
                    return Opacity(
                      opacity: v,
                      child: Transform.translate(
                        offset: Offset(0, 22 * (1 - v)),
                        child: Text(ch,
                            style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w900)),
                      ),
                    );
                  }),
              ]),
              const SizedBox(height: 8),
              Opacity(
                opacity: _part(.65, .9, Curves.easeOut),
                child: const Text('Every language. One chat.', style: TextStyle(color: Colors.white60, fontSize: 14)),
              ),
            ]);
          },
        ),
      ),
    );
  }
}

class _Ripples extends CustomPainter {
  _Ripples(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < 3; i++) {
      final v = ((t - .12 - i * .14) / .6).clamp(0.0, 1.0);
      if (v == 0 || v == 1) continue;
      canvas.drawCircle(
        size.center(Offset.zero),
        56 + 110 * Curves.easeOut.transform(v),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = AppColors.primary.withValues(alpha: .5 * (1 - v)),
      );
    }
  }

  @override
  bool shouldRepaint(_Ripples old) => old.t != t;
}

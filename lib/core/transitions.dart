import 'package:animations/animations.dart';
import 'package:flutter/material.dart';

/// Route helpers for the app's motion language.
class Routes {
  /// Shared-axis (horizontal) — used for drilling into settings-style pages.
  static Route<T> sharedAxis<T>(Widget page) => PageRouteBuilder<T>(
        transitionDuration: const Duration(milliseconds: 450),
        reverseTransitionDuration: const Duration(milliseconds: 380),
        pageBuilder: (_, _, _) => page,
        transitionsBuilder: (_, a, s, child) => SharedAxisTransition(
          animation: a,
          secondaryAnimation: s,
          transitionType: SharedAxisTransitionType.horizontal,
          child: child,
        ),
      );

  /// Scales up from the centre with a fade — used for calls & full-screen modes.
  static Route<T> zoomFade<T>(Widget page) => PageRouteBuilder<T>(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 520),
        reverseTransitionDuration: const Duration(milliseconds: 380),
        pageBuilder: (_, _, _) => page,
        transitionsBuilder: (_, a, _, child) {
          final curved = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween(begin: 0.88, end: 1.0).animate(curved),
              child: child,
            ),
          );
        },
      );

  /// Slides up from the bottom — used for sheets-as-pages.
  static Route<T> slideUp<T>(Widget page) => PageRouteBuilder<T>(
        transitionDuration: const Duration(milliseconds: 480),
        reverseTransitionDuration: const Duration(milliseconds: 360),
        pageBuilder: (_, _, _) => page,
        transitionsBuilder: (_, a, _, child) {
          final curved = CurvedAnimation(parent: a, curve: Curves.easeOutQuart);
          return SlideTransition(
            position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(curved),
            child: child,
          );
        },
      );
}

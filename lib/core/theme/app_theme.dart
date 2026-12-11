import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Brand colours shared by light and dark themes.
class AppColors {
  /// Zeechat emerald.
  static const primary = Color(0xFF12B886);
  /// Zeechat sky.
  static const secondary = Color(0xFF0EA5E9);
  static const cyan = Color(0xFF22D3EE);
  static const violet = Color(0xFF7C5CFF);
  static const pink = Color(0xFFFF5C93);
  static const amber = Color(0xFFFFB547);
  static const danger = Color(0xFFFF4D6A);
  static const success = Color(0xFF2ED47A);

  static const brandGradient = LinearGradient(
    colors: [primary, secondary],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const auroraGradient = LinearGradient(
    colors: [primary, Color(0xFF0FB5AE), secondary],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const callGradient = LinearGradient(
    colors: [Color(0xFF071A17), Color(0xFF0B2B2A), Color(0xFF0A2238)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  /// Avatar colours, picked by contact.
  static const avatarPalette = [
    Color(0xFFFF7A7A),
    Color(0xFFFFB547),
    Color(0xFF2ED47A),
    Color(0xFF4FACFE),
    Color(0xFF7B61FF),
    Color(0xFFFF5C93),
    Color(0xFF00C2D1),
    Color(0xFFB86BFF),
  ];
}

/// Surface colours that differ between light and dark mode.
class Palette {
  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color border;
  final Color text;
  final Color textMuted;
  final Color bubbleThem;
  final Color glass;

  const Palette({
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.text,
    required this.textMuted,
    required this.bubbleThem,
    required this.glass,
  });

  static const dark = Palette(
    background: Color(0xFF0B1014),
    surface: Color(0xFF131B21),
    surfaceAlt: Color(0xFF1C262E),
    border: Color(0x1FFFFFFF),
    text: Color(0xFFEDF3F2),
    textMuted: Color(0xFF8A9AA3),
    bubbleThem: Color(0xFF1C262E),
    glass: Color(0xB3131B21),
  );

  static const light = Palette(
    background: Color(0xFFF3F6F5),
    surface: Colors.white,
    surfaceAlt: Color(0xFFE9EFEE),
    border: Color(0x14000000),
    text: Color(0xFF14142B),
    textMuted: Color(0xFF6E7191),
    bubbleThem: Colors.white,
    glass: Color(0xCCFFFFFF),
  );

  static Palette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

class AppTheme {
  static ThemeData light() => _build(Brightness.light, Palette.light);
  static ThemeData dark() => _build(Brightness.dark, Palette.dark);

  static ThemeData _build(Brightness brightness, Palette p) {
    final base = ThemeData(
      brightness: brightness,
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        brightness: brightness,
        primary: AppColors.primary,
        secondary: AppColors.secondary,
        surface: p.surface,
      ),
      scaffoldBackgroundColor: p.background,
    );

    final textTheme = base.textTheme
        .apply(bodyColor: p.text, displayColor: p.text);

    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        systemOverlayStyle: (brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
            .copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent),
        foregroundColor: p.text,
        titleTextStyle: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surfaceAlt,
        hintStyle: TextStyle(color: p.textMuted),
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: BorderSide.none,
        ),
      ),
      dividerTheme: DividerThemeData(color: p.border, thickness: 1),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.surfaceAlt,
        contentTextStyle: TextStyle(color: p.text),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.white : null,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? AppColors.primary : null,
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: ZoomPageTransitionsBuilder(),
          TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
        },
      ),
    );
  }
}

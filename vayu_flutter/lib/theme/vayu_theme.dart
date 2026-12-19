import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

enum AiOrbState { ready, listening, thinking, speaking }

class VayuColors {
  // Reference Pastel-Aurora Spectrum
  static const lavender = Color(0xFF6C63FF);
  static const indigo = Color(0xFF6366F1);
  static const purple = Color(0xFF8B5CF6);
  static const pink = Color(0xFFEC4899);
  static const peach = Color(0xFFFB923C);
  static const cyan = Color(0xFF38BDF8);
  static const blue = Color(0xFF3B82F6);

  // Soft Card Washes
  static const pastelLavender = Color(0xFFEEECFF);
  static const pastelPeach = Color(0xFFFFEDE5);
  static const pastelPink = Color(0xFFFCE7F3);
  static const pastelCyan = Color(0xFFE0F7FF);

  // Premium Light Mode (Default — matched to reference)
  static const lightBg = Color(0xFFF6F7FB);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightSurfaceElevated = Color(0xFFF0F1F8);
  static const lightBorder = Color(0xFFE8EAF3);
  static const lightAccent = Color(0xFF6C63FF);
  static const lightAccentSecondary = Color(0xFFEC4899);
  static const lightText = Color(0xFF151722);
  static const lightMuted = Color(0xFF7B8094);

  // Dark Mode — Obsidian Black + Electric Violet-Pink Aurora
  static const darkBg = Color(0xFF060609);
  static const darkSurface = Color(0xFF121218);
  static const darkSurfaceElevated = Color(0xFF1B1A26);
  static const darkBorder = Color(0xFF272736);
  static const darkAccent = Color(0xFF8B5CF6);
  static const darkAccentSecondary = Color(0xFFEC4899);
  static const darkText = Color(0xFFF8F9FC);
  static const darkMuted = Color(0xFF9CA3B4);

  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF6C63FF), Color(0xFFA855F7), Color(0xFFEC4899)],
  );

  static const LinearGradient buttonGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFF6C63FF), Color(0xFF8B5CF6)],
  );

  static const LinearGradient darkHeroGradient = LinearGradient(
    begin: Alignment.bottomLeft,
    end: Alignment.topRight,
    colors: [
      Color(0xFF43252C),
      Color(0xFF2B1A40),
      Color(0xFF161327),
      Color(0xFF0F0E18),
    ],
    stops: [0.0, 0.34, 0.70, 1.0],
  );

  static const LinearGradient darkCtaGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFF6D5DFB), Color(0xFF9C4DF4), Color(0xFFEC4899)],
  );

  static const LinearGradient darkPillGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF7B61FF), Color(0xFFA855F7)],
  );

  static const List<Color> orbSpectrum = [
    Color(0xFFFB923C),
    Color(0xFFEC4899),
    Color(0xFF8B5CF6),
    Color(0xFF60A5FA),
  ];
}

class VayuDecorations {
  static BoxDecoration card(bool isDark, {double radius = 20}) {
    return BoxDecoration(
      color: isDark ? VayuColors.darkSurface : VayuColors.lightSurface,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: isDark ? VayuColors.darkBorder : VayuColors.lightBorder,
      ),
      boxShadow: [
        BoxShadow(
          color: isDark
              ? Colors.black.withValues(alpha: 0.25)
              : const Color(0xFF6C63FF).withValues(alpha: 0.05),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ],
    );
  }
}

class VayuTheme {
  static ThemeData light() {
    final base = ThemeData.light(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: VayuColors.lightBg,
      colorScheme: const ColorScheme.light(
        surface: VayuColors.lightSurface,
        primary: VayuColors.lightAccent,
        secondary: VayuColors.pink,
        tertiary: VayuColors.peach,
        onPrimary: Colors.white,
        onSurface: VayuColors.lightText,
      ),
      textTheme: GoogleFonts.interTextTheme(base.textTheme).apply(
        bodyColor: VayuColors.lightText,
        displayColor: VayuColors.lightText,
      ),
      dividerColor: VayuColors.lightBorder,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
        },
      ),
    );
  }

  static ThemeData dark() {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: VayuColors.darkBg,
      colorScheme: const ColorScheme.dark(
        surface: VayuColors.darkSurface,
        primary: VayuColors.darkAccent,
        secondary: VayuColors.darkAccentSecondary,
        tertiary: VayuColors.peach,
        onPrimary: Colors.white,
        onSurface: VayuColors.darkText,
      ),
      textTheme: GoogleFonts.interTextTheme(base.textTheme).apply(
        bodyColor: VayuColors.darkText,
        displayColor: VayuColors.darkText,
      ),
      dividerColor: VayuColors.darkBorder,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
        },
      ),
    );
  }
}

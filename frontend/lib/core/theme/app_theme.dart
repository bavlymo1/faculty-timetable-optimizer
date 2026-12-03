import 'package:flutter/material.dart';

abstract final class AppColors {
  static const Color primary = Color(0xFF1E3A5F);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color primaryContainer = Color(0xFFEBF1FF);
  static const Color onPrimaryContainer = Color(0xFF001C3B);

  static const Color secondary = Color(0xFF64748B);
  static const Color accent = Color(0xFF0F766E);
  static const Color onAccent = Color(0xFFFFFFFF);
  static const Color accentContainer = Color(0xFFE6F4F2);
  static const Color onAccentContainer = Color(0xFF003733);

  static const Color background = Color(0xFFF8FAFC);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color onSurface = Color(0xFF0F172A);
  static const Color surfaceVariant = Color(0xFFF1F5F9);
  static const Color onSurfaceVariant = Color(0xFF475569);

  static const Color muted = Color(0xFF64748B);
  static const Color border = Color(0xFFE2E8F0);
  static const Color outline = Color(0xFFCBD5E1);

  static const Color success = Color(0xFF15803D);
  static const Color successContainer = Color(0xFFDCFCE7);
  static const Color onSuccessContainer = Color(0xFF14532D);

  static const Color error = Color(0xFFDC2626);
  static const Color errorContainer = Color(0xFFFEE2E2);
  static const Color onErrorContainer = Color(0xFF7F1D1D);
}

abstract final class AppTheme {
  static const List<String> _interFallback = <String>[
    'Segoe UI',
    'Roboto',
    'Helvetica Neue',
    'Arial',
    'sans-serif',
  ];

  static const TextStyle monoSmall = TextStyle(
    fontFamily: 'JetBrains Mono',
    fontFamilyFallback: <String>[
      'Cascadia Mono',
      'Consolas',
      'Courier New',
      'monospace',
    ],
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 16 / 12,
    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
    color: AppColors.onSurface,
  );

  static TextStyle _inter(
    double size,
    FontWeight weight,
    double lineHeight, {
    double letterSpacing = 0,
    Color color = AppColors.onSurface,
  }) => TextStyle(
    fontFamily: 'Inter',
    fontFamilyFallback: _interFallback,
    fontSize: size,
    fontWeight: weight,
    height: lineHeight / size,
    letterSpacing: letterSpacing,
    color: color,
  );

  static final ThemeData lightTheme = ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: AppColors.background,
    fontFamily: 'Inter',
    fontFamilyFallback: _interFallback,
    colorScheme: const ColorScheme.light(
      primary: AppColors.primary,
      onPrimary: AppColors.onPrimary,
      primaryContainer: AppColors.primaryContainer,
      onPrimaryContainer: AppColors.onPrimaryContainer,
      secondary: AppColors.accent,
      onSecondary: AppColors.onAccent,
      secondaryContainer: AppColors.accentContainer,
      onSecondaryContainer: AppColors.onAccentContainer,
      tertiary: AppColors.secondary,
      surface: AppColors.surface,
      onSurface: AppColors.onSurface,
      surfaceContainerHighest: AppColors.surfaceVariant,
      onSurfaceVariant: AppColors.onSurfaceVariant,
      error: AppColors.error,
      errorContainer: AppColors.errorContainer,
      onErrorContainer: AppColors.onErrorContainer,
      outline: AppColors.outline,
      outlineVariant: AppColors.border,
    ),
    textTheme: TextTheme(
      headlineLarge: _inter(24, FontWeight.w600, 32, letterSpacing: -0.25),
      headlineMedium: _inter(20, FontWeight.w600, 28, letterSpacing: -0.2),
      headlineSmall: _inter(16, FontWeight.w600, 24),
      titleMedium: _inter(15, FontWeight.w600, 22),
      titleSmall: _inter(14, FontWeight.w600, 20),
      bodyLarge: _inter(15, FontWeight.w400, 22),
      bodyMedium: _inter(14, FontWeight.w400, 20),
      bodySmall: _inter(
        13,
        FontWeight.w400,
        18,
        color: AppColors.onSurfaceVariant,
      ),
      labelLarge: _inter(14, FontWeight.w500, 20),
      labelMedium: _inter(
        12,
        FontWeight.w500,
        16,
        letterSpacing: 0.25,
        color: AppColors.onSurfaceVariant,
      ),
      labelSmall: _inter(
        11,
        FontWeight.w500,
        16,
        letterSpacing: 0.3,
        color: AppColors.muted,
      ),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: AppColors.border),
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: AppColors.border,
      thickness: 1,
      space: 1,
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: AppColors.onSurfaceVariant,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
    ),
  );
}

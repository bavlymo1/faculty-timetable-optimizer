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

  static const Color warning = Color(0xFFD97706);
  static const Color warningContainer = Color(0xFFFEF3C7);
  static const Color onWarningContainer = Color(0xFF78350F);

  static const Color error = Color(0xFFDC2626);
  static const Color errorContainer = Color(0xFFFEE2E2);
  static const Color onErrorContainer = Color(0xFF7F1D1D);

  static const Color courseNavy = Color(0xFFEBF1FF);
  static const Color onCourseNavy = Color(0xFF1E3A5F);
  static const Color courseTeal = Color(0xFFE6F4F2);
  static const Color onCourseTeal = Color(0xFF0F766E);
  static const Color courseIndigo = Color(0xFFEEF2FF);
  static const Color onCourseIndigo = Color(0xFF3730A3);
  static const Color courseSlate = Color(0xFFF1F5F9);
  static const Color onCourseSlate = Color(0xFF334155);
}

abstract final class AppTheme {
  static const List<String> _interFallback = <String>[
    'Segoe UI',
    'Roboto',
    'Helvetica Neue',
    'Arial',
    'sans-serif',
  ];

  static const List<String> _monoFallback = <String>[
    'Cascadia Mono',
    'Consolas',
    'Courier New',
    'monospace',
  ];

  static const TextStyle monoSmall = TextStyle(
    fontFamily: 'JetBrains Mono',
    fontFamilyFallback: _monoFallback,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 16 / 12,
    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
    color: AppColors.onSurface,
  );

  static const TextStyle monoMedium = TextStyle(
    fontFamily: 'JetBrains Mono',
    fontFamilyFallback: _monoFallback,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    height: 18 / 13,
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

  static OutlineInputBorder _inputBorder(Color color, {double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide(color: color, width: width),
      );

  static ButtonStyle get compactPrimaryButtonStyle => FilledButton.styleFrom(
    backgroundColor: AppColors.primary,
    foregroundColor: AppColors.onPrimary,
    disabledBackgroundColor: AppColors.surfaceVariant,
    disabledForegroundColor: AppColors.onSurfaceVariant,
    elevation: 0,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    minimumSize: const Size(0, 32),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    visualDensity: VisualDensity.compact,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    textStyle: _inter(12, FontWeight.w500, 16, letterSpacing: 0.25),
  );

  static ButtonStyle get compactOutlinedButtonStyle => OutlinedButton.styleFrom(
    foregroundColor: AppColors.onSurface,
    backgroundColor: AppColors.surface,
    disabledForegroundColor: AppColors.muted,
    side: const BorderSide(color: AppColors.border),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    minimumSize: const Size(0, 32),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    visualDensity: VisualDensity.compact,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    textStyle: _inter(12, FontWeight.w500, 16, letterSpacing: 0.25),
  );

  static ButtonStyle get compactDangerOutlinedButtonStyle =>
      compactOutlinedButtonStyle.copyWith(
        foregroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.disabled)) {
            return AppColors.muted;
          }
          return AppColors.error;
        }),
      );

  static ButtonStyle get compactIconButtonStyle => IconButton.styleFrom(
    foregroundColor: AppColors.onSurfaceVariant,
    minimumSize: const Size(28, 28),
    fixedSize: const Size(28, 28),
    padding: EdgeInsets.zero,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    visualDensity: VisualDensity.compact,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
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
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      border: _inputBorder(AppColors.border),
      enabledBorder: _inputBorder(AppColors.border),
      disabledBorder: _inputBorder(AppColors.border),
      focusedBorder: _inputBorder(AppColors.primary, width: 1.5),
      errorBorder: _inputBorder(AppColors.error),
      focusedErrorBorder: _inputBorder(AppColors.error, width: 1.5),
      labelStyle: _inter(
        13,
        FontWeight.w500,
        18,
        color: AppColors.onSurfaceVariant,
      ),
      hintStyle: _inter(13, FontWeight.w400, 18, color: AppColors.muted),
      errorStyle: _inter(12, FontWeight.w400, 16, color: AppColors.error),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.onPrimary,
        disabledBackgroundColor: AppColors.surfaceVariant,
        disabledForegroundColor: AppColors.muted,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        textStyle: _inter(14, FontWeight.w500, 20),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.onSurface,
        disabledForegroundColor: AppColors.muted,
        side: const BorderSide(color: AppColors.border),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        textStyle: _inter(14, FontWeight.w500, 20),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: AppColors.primary,
      unselectedLabelColor: AppColors.onSurfaceVariant,
      indicatorColor: AppColors.primary,
      indicatorSize: TabBarIndicatorSize.tab,
      indicator: const UnderlineTabIndicator(
        borderSide: BorderSide(color: AppColors.primary, width: 2),
      ),
      overlayColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.hovered)) {
          return AppColors.primary.withValues(alpha: 0.05);
        }
        return Colors.transparent;
      }),
      dividerColor: AppColors.border,
      dividerHeight: 1,
      labelStyle: _inter(14, FontWeight.w500, 20),
      unselectedLabelStyle: _inter(14, FontWeight.w500, 20),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: AppColors.border),
      ),
      titleTextStyle: _inter(16, FontWeight.w600, 24),
      contentTextStyle: _inter(
        14,
        FontWeight.w400,
        20,
        color: AppColors.onSurfaceVariant,
      ),
    ),
  );
}

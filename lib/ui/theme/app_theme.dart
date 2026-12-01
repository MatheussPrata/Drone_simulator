import 'package:flutter/material.dart';

/// Tokens de cor do design system do Drone Simulator.
class AppColors {
  const AppColors._();

  static const Color background = Color(0xFF101418);
  static const Color backgroundDeep = Color(0xFF0C1219);
  static const Color surface = Color(0xFF1E2630);
  static const Color surfaceElevated = Color(0xFF141B24);

  static const Color primary = Colors.cyanAccent;
  static const Color secondary = Colors.orangeAccent;
  static const Color success = Colors.lightGreenAccent;
  static const Color warning = Colors.amberAccent;
  static const Color danger = Colors.redAccent;

  static const Color textPrimary = Colors.white;
  static const Color textSecondary = Colors.white70;
  static const Color textMuted = Colors.white54;
  static const Color textDisabled = Colors.white38;
  static const Color divider = Colors.white12;
}

/// Tokens tipográficos do design system.
///
/// Nenhum estilo definido aqui usa fonte menor que [minFontSize] para manter
/// legibilidade em telas pequenas (640x360) e áreas de toque confortáveis.
class AppTypography {
  const AppTypography._();

  static const double minFontSize = 11.0;

  static const TextStyle display = TextStyle(
    fontSize: 20.0,
    fontWeight: FontWeight.w800,
    letterSpacing: 1.1,
    color: AppColors.textPrimary,
  );

  static const TextStyle title = TextStyle(
    fontSize: 16.0,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.6,
    color: AppColors.textPrimary,
  );

  static const TextStyle subtitle = TextStyle(
    fontSize: 13.0,
    fontWeight: FontWeight.w600,
    color: AppColors.textSecondary,
  );

  static const TextStyle body = TextStyle(
    fontSize: 12.0,
    fontWeight: FontWeight.w400,
    color: AppColors.textPrimary,
  );

  static const TextStyle label = TextStyle(
    fontSize: 11.0,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.8,
    color: AppColors.textSecondary,
  );

  static const TextStyle caption = TextStyle(
    fontSize: 11.0,
    fontWeight: FontWeight.w400,
    color: AppColors.textMuted,
  );

  static TextTheme get textTheme => const TextTheme(
        displayLarge: display,
        displayMedium: display,
        displaySmall: display,
        headlineLarge: title,
        headlineMedium: title,
        headlineSmall: title,
        titleLarge: title,
        titleMedium: subtitle,
        titleSmall: subtitle,
        bodyLarge: body,
        bodyMedium: body,
        bodySmall: caption,
        labelLarge: label,
        labelMedium: label,
        labelSmall: label,
      );
}

/// Tema escuro oficial da aplicação, construído a partir dos tokens acima.
class AppTheme {
  const AppTheme._();

  static ThemeData get darkTheme => ThemeData.dark().copyWith(
        scaffoldBackgroundColor: AppColors.background,
        colorScheme: const ColorScheme.dark(
          primary: AppColors.primary,
          secondary: AppColors.secondary,
          surface: AppColors.surface,
          error: AppColors.danger,
        ),
        textTheme: AppTypography.textTheme,
        snackBarTheme: const SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          contentTextStyle: TextStyle(
            fontSize: 12.0,
            color: AppColors.textPrimary,
          ),
        ),
        progressIndicatorTheme: const ProgressIndicatorThemeData(
          color: AppColors.primary,
        ),
      );
}

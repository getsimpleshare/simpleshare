import 'package:flutter/material.dart';

/// Centralized emerald brand tokens and theme-aware semantic palette.
class AppColors {
  const AppColors._();

  static const Color primary = Color(0xFF087A46);
  static const Color deepForest = Color(0xFF06452D);
  static const Color emerald = Color(0xFF0DAA65);
  static const Color softMint = Color(0xFFE7F5ED);

  static const Color background = Color(0xFFF8FAF8);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceSubtle = Color(0xFFF1F6F3);

  static const Color textPrimary = Color(0xFF17251D);
  static const Color textSecondary = Color(0xFF718078);
  static const Color border = Color(0xFFE5EBE6);
  static const Color borderStrong = Color(0xFFCFD9D2);

  static const Color success = Color(0xFF15945A);
  static const Color successSoft = Color(0xFFE7F5ED);
  static const Color warning = Color(0xFFD99A32);
  static const Color warningSoft = Color(0xFFFDF6E7);
  static const Color error = Color(0xFFD94B4B);
  static const Color errorSoft = Color(0xFFFDECEC);

  /// Returns the active [AppPalette] for [context], falling back to light tokens
  /// when rendered outside a themed subtree.
  static AppPalette of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<AppPalette>() ??
        (theme.brightness == Brightness.dark
            ? AppPalette.dark
            : AppPalette.light);
  }
}

/// Theme-adaptive color tokens shared across light and dark mode on Windows and Android.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.brightness,
    required this.primary,
    required this.primaryFill,
    required this.deepForest,
    required this.emerald,
    required this.softMint,
    required this.background,
    required this.surface,
    required this.surfaceSubtle,
    required this.textPrimary,
    required this.textSecondary,
    required this.border,
    required this.borderStrong,
    required this.success,
    required this.successSoft,
    required this.warning,
    required this.warningSoft,
    required this.error,
    required this.errorSoft,
    required this.snackBarBackground,
    required this.snackBarForeground,
  });

  final Brightness brightness;

  /// Foreground brand accent (icons, labels, progress, active links).
  final Color primary;

  /// Solid emerald surface supporting crisp white foreground text/icons.
  final Color primaryFill;

  /// High-contrast emerald ink used on [softMint] containers and selected pills.
  final Color deepForest;
  final Color emerald;
  final Color softMint;

  final Color background;
  final Color surface;
  final Color surfaceSubtle;

  final Color textPrimary;
  final Color textSecondary;
  final Color border;
  final Color borderStrong;

  final Color success;
  final Color successSoft;
  final Color warning;
  final Color warningSoft;
  final Color error;
  final Color errorSoft;

  final Color snackBarBackground;
  final Color snackBarForeground;

  static const AppPalette light = AppPalette(
    brightness: Brightness.light,
    primary: AppColors.primary,
    primaryFill: AppColors.primary,
    deepForest: AppColors.deepForest,
    emerald: AppColors.emerald,
    softMint: AppColors.softMint,
    background: AppColors.background,
    surface: AppColors.surface,
    surfaceSubtle: AppColors.surfaceSubtle,
    textPrimary: AppColors.textPrimary,
    textSecondary: AppColors.textSecondary,
    border: AppColors.border,
    borderStrong: AppColors.borderStrong,
    success: AppColors.success,
    successSoft: AppColors.successSoft,
    warning: AppColors.warning,
    warningSoft: AppColors.warningSoft,
    error: AppColors.error,
    errorSoft: AppColors.errorSoft,
    snackBarBackground: AppColors.deepForest,
    snackBarForeground: Colors.white,
  );

  static const AppPalette dark = AppPalette(
    brightness: Brightness.dark,
    primary: Color(0xFF24C77D),
    primaryFill: Color(0xFF087A46),
    deepForest: Color(0xFFC5F0D6),
    emerald: Color(0xFF1ED381),
    softMint: Color(0xFF103322),
    background: Color(0xFF0A110D),
    surface: Color(0xFF111C16),
    surfaceSubtle: Color(0xFF17261E),
    textPrimary: Color(0xFFEAF3ED),
    textSecondary: Color(0xFF93A89C),
    border: Color(0xFF22342A),
    borderStrong: Color(0xFF2E4739),
    success: Color(0xFF34C782),
    successSoft: Color(0xFF103322),
    warning: Color(0xFFEAB04D),
    warningSoft: Color(0xFF2D2312),
    error: Color(0xFFF06A6A),
    errorSoft: Color(0xFF311819),
    snackBarBackground: Color(0xFF1B2E24),
    snackBarForeground: Color(0xFFEAF3ED),
  );

  @override
  AppPalette copyWith({
    Brightness? brightness,
    Color? primary,
    Color? primaryFill,
    Color? deepForest,
    Color? emerald,
    Color? softMint,
    Color? background,
    Color? surface,
    Color? surfaceSubtle,
    Color? textPrimary,
    Color? textSecondary,
    Color? border,
    Color? borderStrong,
    Color? success,
    Color? successSoft,
    Color? warning,
    Color? warningSoft,
    Color? error,
    Color? errorSoft,
    Color? snackBarBackground,
    Color? snackBarForeground,
  }) {
    return AppPalette(
      brightness: brightness ?? this.brightness,
      primary: primary ?? this.primary,
      primaryFill: primaryFill ?? this.primaryFill,
      deepForest: deepForest ?? this.deepForest,
      emerald: emerald ?? this.emerald,
      softMint: softMint ?? this.softMint,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      success: success ?? this.success,
      successSoft: successSoft ?? this.successSoft,
      warning: warning ?? this.warning,
      warningSoft: warningSoft ?? this.warningSoft,
      error: error ?? this.error,
      errorSoft: errorSoft ?? this.errorSoft,
      snackBarBackground: snackBarBackground ?? this.snackBarBackground,
      snackBarForeground: snackBarForeground ?? this.snackBarForeground,
    );
  }

  @override
  AppPalette lerp(covariant ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      brightness: t < 0.5 ? brightness : other.brightness,
      primary: Color.lerp(primary, other.primary, t)!,
      primaryFill: Color.lerp(primaryFill, other.primaryFill, t)!,
      deepForest: Color.lerp(deepForest, other.deepForest, t)!,
      emerald: Color.lerp(emerald, other.emerald, t)!,
      softMint: Color.lerp(softMint, other.softMint, t)!,
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      success: Color.lerp(success, other.success, t)!,
      successSoft: Color.lerp(successSoft, other.successSoft, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningSoft: Color.lerp(warningSoft, other.warningSoft, t)!,
      error: Color.lerp(error, other.error, t)!,
      errorSoft: Color.lerp(errorSoft, other.errorSoft, t)!,
      snackBarBackground: Color.lerp(
        snackBarBackground,
        other.snackBarBackground,
        t,
      )!,
      snackBarForeground: Color.lerp(
        snackBarForeground,
        other.snackBarForeground,
        t,
      )!,
    );
  }
}

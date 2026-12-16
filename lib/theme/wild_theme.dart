import 'package:flutter/material.dart';

/// Semantic color tokens built around the 5 core palette colors
/// (`background`, `primary`, `secondary`, `accent`, `foreground`).
abstract final class AppColors {
  // ── 5 Core Palette Colors ──────────────────────────────────────────────────
  static const background = Color(0xFF161C19);
  static const primary = Color(0xFFE85D2A);
  static const secondary = Color(0xFF3D8B5E);
  static const accent = Color(0xFFE5A93B);
  static const foreground = Color(0xFFF4EFE6);

  // ── Derived Surface, Border & Text Roles (alpha/tonal steps of the 5) ─────
  static const supportBackground = Color(0xFF0E1310);
  static const surface = Color(0xFF1E2622);
  static const border = Color(0x29F4EFE6); // 16% foreground
  static const mutedForeground = Color(0xB3F4EFE6); // 70% foreground
  static const onPrimary = foreground;
  static const error = primary;

  // ── Overlay & Scrim Roles ─────────────────────────────────────────────────
  static const surfaceOverlay = Color(0xEB161C19); // 92% background
  static const backdropScrim = Color(0x66161C19); // 40% background
  static const scrimTransparent = Color(0x00161C19);
  static const scrimStrong = Color(0xCC0E1310);
  static const shadow = Color(0x88000000);

  // ── Gameplay HUD & Board Roles ────────────────────────────────────────────
  static const statHealth = primary;
  static const statStamina = accent;
  static const statMana = secondary;
  static const selectionHighlight = foreground;

  // ── Third-party SSO Brand Guidelines ──────────────────────────────────────
  static const appleButtonBg = Colors.black;
  static const appleButtonFg = Colors.white;
  static const googleButtonBg = Colors.white;
  static const googleButtonFg = Colors.black87;
}

/// Application-wide Material 3 theme built on [AppColors].
abstract final class AppTheme {
  static ThemeData get darkTheme {
    const colorScheme = ColorScheme(
      brightness: Brightness.dark,
      primary: AppColors.primary,
      onPrimary: AppColors.onPrimary,
      primaryContainer: AppColors.surface,
      onPrimaryContainer: AppColors.foreground,
      secondary: AppColors.secondary,
      onSecondary: AppColors.onPrimary,
      secondaryContainer: AppColors.surface,
      onSecondaryContainer: AppColors.foreground,
      tertiary: AppColors.accent,
      onTertiary: AppColors.supportBackground,
      tertiaryContainer: AppColors.surface,
      onTertiaryContainer: AppColors.foreground,
      error: AppColors.error,
      onError: AppColors.onPrimary,
      surface: AppColors.background,
      onSurface: AppColors.foreground,
      surfaceContainerHighest: AppColors.surface,
      onSurfaceVariant: AppColors.mutedForeground,
      outline: AppColors.border,
      outlineVariant: AppColors.border,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.background,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.foreground,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.border, width: 1),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.border, width: 1),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.border,
        thickness: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.supportBackground,
        labelStyle: const TextStyle(color: AppColors.mutedForeground),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.accent),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: AppColors.onPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.foreground,
          side: const BorderSide(color: AppColors.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.accent,
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: AppColors.surface,
        contentTextStyle: TextStyle(color: AppColors.foreground),
      ),
    );
  }
}

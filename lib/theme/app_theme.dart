import "package:flutter/material.dart";
import "app_colors.dart";
import "app_typography.dart";

/// Central ThemeData. Widgets in lib/screens and lib/widgets should take colour
/// and type from here (through Theme.of(context) or the Ashray* token
/// classes) rather than hard-coding Material defaults.
///
/// The accessibility floor lives here and is not left to individual screens:
///  - minimum tap target of 48x48, above the 44px WCAG minimum
///  - visible focus indicators (focusRing colour, 2px, never removed)
///  - text scaling is never clamped in MaterialApp (see main.dart)
class AshrayTheme {
  AshrayTheme._();

  static ThemeData get light {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: AshrayColors.paper,
      colorScheme: const ColorScheme.light(
        primary: AshrayColors.teal,
        onPrimary: Colors.white,
        secondary: AshrayColors.marigold,
        onSecondary: AshrayColors.ink,
        surface: AshrayColors.surface,
        onSurface: AshrayColors.ink,
        error: AshrayColors.urgent,
        onError: Colors.white,
      ),
      fontFamily: AshrayType.body,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      dividerColor: AshrayColors.divider,
    );

    return base.copyWith(
      textTheme: base.textTheme.copyWith(
        headlineMedium: AshrayType.heroTitle,
        headlineSmall: AshrayType.screenTitle,
        titleLarge: AshrayType.cardTitle,
        bodyLarge: AshrayType.body1,
        bodyMedium: AshrayType.body2,
        labelLarge: AshrayType.label,
        bodySmall: AshrayType.caption,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AshrayColors.paper,
        foregroundColor: AshrayColors.ink,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: AshrayType.screenTitle,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AshrayColors.teal,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AshrayColors.tealSoft,
          minimumSize: const Size.fromHeight(52),
          textStyle: AshrayType.button,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        ).copyWith(
          overlayColor: WidgetStateProperty.all(
            AshrayColors.tealDark.withValues(alpha: 0.12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AshrayColors.teal,
          minimumSize: const Size.fromHeight(52),
          side: const BorderSide(color: AshrayColors.teal, width: 1.5),
          textStyle: AshrayType.button,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AshrayColors.teal,
          minimumSize: const Size(48, 48),
          textStyle: AshrayType.label,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AshrayColors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AshrayColors.divider),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AshrayColors.divider),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(
            color: AshrayColors.focusRing,
            width: 2,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AshrayColors.urgent, width: 1.5),
        ),
        labelStyle: AshrayType.body2,
        hintStyle: AshrayType.body2,
      ),
      cardTheme: CardThemeData(
        color: AshrayColors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AshrayColors.divider),
        ),
        margin: EdgeInsets.zero,
      ),
      focusColor: AshrayColors.focusRing,
      splashFactory: InkRipple.splashFactory,
    );
  }
}

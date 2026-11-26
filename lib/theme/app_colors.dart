/// Colour tokens.
///
/// The palette pairs a calm teal (shelter) with a warm marigold (the guiding
/// light), matching the app's name and the Sarthi's role as a guide. Every
/// colour is named so usage reads as a system rather than ad hoc hex values.
library;

import "package:flutter/material.dart";

class AshrayColors {
  AshrayColors._();

  // --- Base surface ---
  /// Warm paper white used as the page background.
  static const Color paper = Color(0xFFFBF9F5);
  static const Color paperDim = Color(0xFFF1ECE3);
  static const Color surface = Color(0xFFFFFFFF);

  // --- Ink ---
  static const Color ink = Color(0xFF1E2A28);
  static const Color inkSoft = Color(0xFF4B5B58);
  static const Color inkFaint = Color(0xFF7C8A87);

  // --- Primary: teal ---
  static const Color teal = Color(0xFF0F6A66);
  static const Color tealDark = Color(0xFF0A4C49);
  static const Color tealLight = Color(0xFFDCEEEC);
  static const Color tealSoft = Color(0xFFB6DEDA);

  // --- Accent: marigold ---
  static const Color marigold = Color(0xFFF2994A);
  static const Color marigoldDark = Color(0xFFC9762E);
  static const Color marigoldLight = Color(0xFFFDEBD8);

  // --- Status: needs attention or urgent ---
  // Kept warm rather than alarmist, and not used for plain error copy.
  static const Color urgent = Color(0xFFD9634B);
  static const Color urgentLight = Color(0xFFFBE3DD);

  // --- Status: confirmed or success ---
  static const Color sage = Color(0xFF5E9270);
  static const Color sageLight = Color(0xFFE1EEE3);

  // --- Status: pending or in progress ---
  static const Color amber = Color(0xFFDCA83B);
  static const Color amberLight = Color(0xFFFAF0D8);

  // --- Focus ---
  /// High-contrast focus ring colour, distinct from the marigold accent so a
  /// focus indicator is never mistaken for a decorative highlight.
  static const Color focusRing = Color(0xFF1653C9);

  static const Color divider = Color(0xFFE4DED2);
}

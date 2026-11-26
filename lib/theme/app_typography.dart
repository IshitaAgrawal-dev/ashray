/// Typography tokens.
///
/// Display face: Baloo 2. It is rounded and warm and has a Devanagari
/// companion cut, which suits a Delhi NCR audience. It is used sparingly
/// (headlines, call to action labels, status pills).
///
/// Body and UI face: Inter. It has a tall x-height and reads well at small
/// sizes and for low-vision users, so it carries everything a candidate has to
/// read under pressure.
///
/// Fonts are bundled locally (see pubspec.yaml and the README) so the app never
/// fetches a font over the network at runtime.
library;

import "package:flutter/material.dart";
import "app_colors.dart";

class AshrayType {
  AshrayType._();

  static const String display = "Baloo2";
  static const String body = "Inter";

  static const TextStyle heroTitle = TextStyle(
    fontFamily: display,
    fontSize: 30,
    height: 1.2,
    fontWeight: FontWeight.w700,
    color: AshrayColors.ink,
  );

  static const TextStyle screenTitle = TextStyle(
    fontFamily: display,
    fontSize: 24,
    height: 1.25,
    fontWeight: FontWeight.w600,
    color: AshrayColors.ink,
  );

  static const TextStyle cardTitle = TextStyle(
    fontFamily: display,
    fontSize: 18,
    height: 1.3,
    fontWeight: FontWeight.w600,
    color: AshrayColors.ink,
  );

  static const TextStyle body1 = TextStyle(
    fontFamily: body,
    fontSize: 16,
    height: 1.5,
    fontWeight: FontWeight.w400,
    color: AshrayColors.ink,
  );

  static const TextStyle body2 = TextStyle(
    fontFamily: body,
    fontSize: 14,
    height: 1.45,
    fontWeight: FontWeight.w400,
    color: AshrayColors.inkSoft,
  );

  static const TextStyle label = TextStyle(
    fontFamily: body,
    fontSize: 14,
    height: 1.3,
    fontWeight: FontWeight.w600,
    color: AshrayColors.ink,
  );

  static const TextStyle caption = TextStyle(
    fontFamily: body,
    fontSize: 12,
    height: 1.3,
    fontWeight: FontWeight.w500,
    color: AshrayColors.inkFaint,
    letterSpacing: 0.2,
  );

  static const TextStyle button = TextStyle(
    fontFamily: display,
    fontSize: 16,
    height: 1.2,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.1,
  );
}

/// Rule-based extractor for the spoken "Raise a Sarthi Request" flow. It is
/// deliberately not free-form language understanding: it matches keywords
/// against the fixed support-type and zone lists and applies a small
/// date/time regex. When it cannot confidently extract a field it reports it
/// through [ExtractedRequestFields.missingFields] instead of guessing, and the
/// confirmation screen surfaces that.
///
/// It has no Flutter imports so it can be unit tested like the matching
/// engine.
library;

import "../core/coverage_zones.dart";
import "../models/enums.dart";

enum MissingField { supportType, coverageZone, date, time }

class ExtractedRequestFields {
  final SupportType? supportType;
  final CoverageZone? coverageZone;
  final DateTime? datetime;
  final List<MissingField> missingFields;

  const ExtractedRequestFields({
    required this.supportType,
    required this.coverageZone,
    required this.datetime,
    required this.missingFields,
  });

  bool get isComplete => missingFields.isEmpty;
}

class FieldExtractor {
  FieldExtractor._();

  static const _months = <String, int>{
    "january": 1,
    "february": 2,
    "march": 3,
    "april": 4,
    "may": 5,
    "june": 6,
    "july": 7,
    "august": 8,
    "september": 9,
    "october": 10,
    "november": 11,
    "december": 12,
  };

  static final RegExp _dayMonthPattern = RegExp(
    r"\b(\d{1,2})(?:st|nd|rd|th)?\s+of\s+(" "${_months.keys.join('|')}" r")\b"
    r"|\b(" "${_months.keys.join('|')}" r")\s+(\d{1,2})(?:st|nd|rd|th)?\b",
    caseSensitive: false,
  );

  static final RegExp _yearPattern = RegExp(r"\b(20\d{2})\b");

  static final RegExp _timePattern = RegExp(
    r"\b(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b",
    caseSensitive: false,
  );

  /// [referenceNow] defaults to DateTime.now(); tests pass it explicitly so the
  /// results are deterministic.
  static ExtractedRequestFields extract(
    String transcript, {
    DateTime? referenceNow,
  }) {
    final now = referenceNow ?? DateTime.now();
    final lower = transcript.toLowerCase();

    final supportType = _matchSupportType(lower);
    final coverageZone = _matchCoverageZone(lower);
    final datetime = _matchDateTime(lower, now);

    final missing = <MissingField>[
      if (supportType == null) MissingField.supportType,
      if (coverageZone == null) MissingField.coverageZone,
      if (datetime == null) ...[MissingField.date, MissingField.time],
    ];

    return ExtractedRequestFields(
      supportType: supportType,
      coverageZone: coverageZone,
      datetime: datetime,
      missingFields: missing,
    );
  }

  static SupportType? _matchSupportType(String lower) {
    for (final type in SupportType.values) {
      for (final kw in type.keywords) {
        if (lower.contains(kw)) return type;
      }
    }
    return null;
  }

  static CoverageZone? _matchCoverageZone(String lower) {
    for (final zone in CoverageZone.values) {
      for (final kw in zone.keywords) {
        if (lower.contains(kw)) return zone;
      }
    }
    return null;
  }

  static DateTime? _matchDateTime(String lower, DateTime now) {
    final dayMonthMatch = _dayMonthPattern.firstMatch(lower);
    if (dayMonthMatch == null) return null;

    int day;
    int month;
    if (dayMonthMatch.group(1) != null) {
      // "15th of September"
      day = int.parse(dayMonthMatch.group(1)!);
      month = _months[dayMonthMatch.group(2)!.toLowerCase()]!;
    } else {
      // "September 15th"
      month = _months[dayMonthMatch.group(3)!.toLowerCase()]!;
      day = int.parse(dayMonthMatch.group(4)!);
    }

    final yearMatch = _yearPattern.firstMatch(lower);
    var year = yearMatch != null ? int.parse(yearMatch.group(1)!) : now.year;

    final timeMatch = _timePattern.firstMatch(lower);
    if (timeMatch == null) return null;

    var hour = int.parse(timeMatch.group(1)!);
    final minute =
        timeMatch.group(2) != null ? int.parse(timeMatch.group(2)!) : 0;
    final meridiem = timeMatch.group(3)!.toLowerCase();
    if (meridiem == "pm" && hour != 12) hour += 12;
    if (meridiem == "am" && hour == 12) hour = 0;

    if (day < 1 || day > 31 || hour > 23 || minute > 59) return null;

    var candidate = DateTime(year, month, day, hour, minute);

    // If no year was spoken and the date has already passed, assume next year's
    // occurrence. An exam request for "September 15th" said in October should
    // not silently resolve to last month.
    if (yearMatch == null && candidate.isBefore(now)) {
      candidate = DateTime(year + 1, month, day, hour, minute);
    }

    return candidate;
  }

  /// Spoken and visual confirmation text, for example "You said: reading
  /// assistant, September 15th, 10:00 AM, DU North Campus. Is this correct?".
  /// Anything that was not extracted is called out instead of omitted.
  static String confirmationSummary(ExtractedRequestFields fields) {
    final parts = <String>[];
    if (fields.supportType != null) {
      parts.add(fields.supportType!.displayLabel.toLowerCase());
    }
    if (fields.datetime != null) {
      final d = fields.datetime!;
      const monthNames = [
        "January",
        "February",
        "March",
        "April",
        "May",
        "June",
        "July",
        "August",
        "September",
        "October",
        "November",
        "December",
      ];
      final hour12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
      final meridiem = d.hour < 12 ? "AM" : "PM";
      final minuteStr = d.minute.toString().padLeft(2, "0");
      parts.add(
        "${monthNames[d.month - 1]} ${d.day}, $hour12:$minuteStr $meridiem",
      );
    }
    if (fields.coverageZone != null) {
      parts.add(fields.coverageZone!.displayLabel);
    }

    final said = parts.isEmpty ? "nothing I could make out" : parts.join(", ");
    return "You said: $said. Is this correct?";
  }

  /// One line per missing field, meant to be read aloud and shown on screen.
  /// Fields are never silently guessed or dropped.
  static List<String> missingFieldPrompts(ExtractedRequestFields fields) {
    return fields.missingFields.map((f) {
      return switch (f) {
        MissingField.supportType =>
          "I didn't catch what kind of support you need. Please say or select one.",
        MissingField.coverageZone =>
          "I didn't catch the location. Please say or select one.",
        MissingField.date =>
          "I didn't catch a date. Please say or select one.",
        MissingField.time =>
          "I didn't catch a time. Please say or select one.",
      };
    }).toSet().toList(); // dedupe: date+time both missing share one cause
  }
}

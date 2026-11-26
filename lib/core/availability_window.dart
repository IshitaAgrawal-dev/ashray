/// A recurring weekly availability slot for a provider, for example
/// "Mondays, 09:00 to 13:00". It has no Flutter imports so the matching
/// engine can use it directly.
library;

class AvailabilityWindow {
  /// 1 = Monday ... 7 = Sunday (ISO-8601 weekday numbering).
  final int weekday;

  /// Minutes since midnight, local time. 9:00 AM -> 540.
  final int startMinute;
  final int endMinute;

  const AvailabilityWindow({
    required this.weekday,
    required this.startMinute,
    required this.endMinute,
  }) : assert(
          weekday >= 1 && weekday <= 7,
          "weekday must be 1 (Mon) - 7 (Sun)",
        ),
        assert(
          startMinute >= 0 && startMinute < 24 * 60,
          "startMinute out of range",
        ),
        assert(
          endMinute > startMinute && endMinute <= 24 * 60,
          "endMinute must be after startMinute and within the same day",
        );

  /// Whether this window covers the given moment in time.
  bool covers(DateTime moment) {
    if (moment.weekday != weekday) return false;
    final minuteOfDay = moment.hour * 60 + moment.minute;
    return minuteOfDay >= startMinute && minuteOfDay < endMinute;
  }

  Map<String, dynamic> toMap() => {
        "weekday": weekday,
        "startMinute": startMinute,
        "endMinute": endMinute,
      };

  factory AvailabilityWindow.fromMap(Map<String, dynamic> map) =>
      AvailabilityWindow(
        weekday: map["weekday"] as int,
        startMinute: map["startMinute"] as int,
        endMinute: map["endMinute"] as int,
      );

  @override
  bool operator ==(Object other) =>
      other is AvailabilityWindow &&
      other.weekday == weekday &&
      other.startMinute == startMinute &&
      other.endMinute == endMinute;

  @override
  int get hashCode => Object.hash(weekday, startMinute, endMinute);
}

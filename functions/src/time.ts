/**
 * The app serves Delhi NCR only (see lib/core/coverage_zones.dart), and a
 * request's datetime is stored as a wall-clock ISO string with no offset, which
 * is what Dart's DateTime.toIso8601String() writes for a local DateTime, for
 * example "2026-09-07T10:00:00.000". On a UTC Cloud Functions runtime,
 * `new Date("2026-09-07T10:00:00.000")` parses that as 10:00 UTC. The
 * getDay()/getHours() availability check in matching.ts relies on the same
 * thing (wall-clock in, wall-clock out).
 *
 * That convention breaks any comparison against the real current time.
 * Date.now() is a true UTC instant, so "10:00 IST" read as "10:00 UTC" looks
 * 5.5 hours later than it really is. This function returns "now" expressed the
 * same way request datetimes are, so the two can be compared:
 *
 *   new Date(request.datetime).getTime() > wallClockNow().getTime()
 *
 * Use it for every "is this in the future" or "how many hours away" check on
 * a request datetime, and never compare one to Date.now() directly. The late
 * cancellation check in cancellation.ts once did exactly that and was off by
 * 5.5 hours for users in India.
 */
export const APP_UTC_OFFSET_MINUTES = 330; // IST, UTC+05:30, no DST

export function wallClockNow(): Date {
  return new Date(Date.now() + APP_UTC_OFFSET_MINUTES * 60000);
}

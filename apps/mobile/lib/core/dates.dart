import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'currencies.dart' show settingsProvider;

/// "Today" and the clock in the person's settings time zone, not the phone's. Mirrors `todayIn` in
/// `packages/shared/src/dates.ts` (the web's `useToday`). A phone has no time zone database in Dart, so the zones the
/// settings picker offers (`commonTimeZones`, plus a few aliases) are worked out from their rules: a fixed offset, and
/// for the DST zones the rule's start and end. A zone not known here falls back to the phone's own clock.

/// Zone the app assumes before the settings have loaded.
const fallbackTimeZone = 'Asia/Kolkata';

enum _Rule { none, us, eu, au, nz, egypt }

const _zones = <String, ({int std, _Rule rule})>{
  'Asia/Kolkata': (std: 330, rule: _Rule.none),
  'Asia/Calcutta': (std: 330, rule: _Rule.none),
  'Asia/Dubai': (std: 240, rule: _Rule.none),
  'Asia/Singapore': (std: 480, rule: _Rule.none),
  'Asia/Hong_Kong': (std: 480, rule: _Rule.none),
  'Asia/Tokyo': (std: 540, rule: _Rule.none),
  'Asia/Karachi': (std: 300, rule: _Rule.none),
  'Asia/Dhaka': (std: 360, rule: _Rule.none),
  'Asia/Colombo': (std: 330, rule: _Rule.none),
  'Asia/Kathmandu': (std: 345, rule: _Rule.none),
  'Asia/Bangkok': (std: 420, rule: _Rule.none),
  'Asia/Jakarta': (std: 420, rule: _Rule.none),
  'Asia/Manila': (std: 480, rule: _Rule.none),
  'Asia/Seoul': (std: 540, rule: _Rule.none),
  'Asia/Riyadh': (std: 180, rule: _Rule.none),
  'Europe/London': (std: 0, rule: _Rule.eu),
  'Europe/Dublin': (std: 0, rule: _Rule.eu),
  'Europe/Paris': (std: 60, rule: _Rule.eu),
  'Europe/Berlin': (std: 60, rule: _Rule.eu),
  'Europe/Madrid': (std: 60, rule: _Rule.eu),
  'Europe/Rome': (std: 60, rule: _Rule.eu),
  'Europe/Amsterdam': (std: 60, rule: _Rule.eu),
  'Europe/Moscow': (std: 180, rule: _Rule.none),
  'Africa/Cairo': (std: 120, rule: _Rule.egypt),
  'Africa/Johannesburg': (std: 120, rule: _Rule.none),
  'Africa/Lagos': (std: 60, rule: _Rule.none),
  'America/New_York': (std: -300, rule: _Rule.us),
  'America/Toronto': (std: -300, rule: _Rule.us),
  'America/Chicago': (std: -360, rule: _Rule.us),
  'America/Denver': (std: -420, rule: _Rule.us),
  'America/Los_Angeles': (std: -480, rule: _Rule.us),
  'America/Sao_Paulo': (std: -180, rule: _Rule.none),
  'America/Mexico_City': (std: -360, rule: _Rule.none),
  'Australia/Sydney': (std: 600, rule: _Rule.au),
  'Australia/Perth': (std: 480, rule: _Rule.none),
  'Pacific/Auckland': (std: 720, rule: _Rule.nz),
  'UTC': (std: 0, rule: _Rule.none),
  'Etc/UTC': (std: 0, rule: _Rule.none),
};

/// The nth (1 = first, -1 = last) [weekday] (DateTime.monday ... sunday) of a month, as a UTC midnight.
DateTime _nth(int year, int month, int weekday, int nth) {
  if (nth > 0) {
    final first = DateTime.utc(year, month);
    final shift = (weekday - first.weekday + 7) % 7;
    return DateTime.utc(year, month, 1 + shift + 7 * (nth - 1));
  }
  final last = DateTime.utc(year, month + 1, 0);
  final shift = (last.weekday - weekday + 7) % 7;
  return DateTime.utc(year, month, last.day - shift);
}

/// Whether DST is on at the UTC instant [t] for a zone with standard offset [std] minutes.
bool _dst(_Rule rule, int std, DateTime t) {
  final y = t.year;
  const h = Duration(hours: 1);
  final off = Duration(minutes: std);
  switch (rule) {
    case _Rule.none:
      return false;
    case _Rule.us:
      final start = _nth(y, 3, DateTime.sunday, 2).add(h * 2).subtract(off);
      final end = _nth(y, 11, DateTime.sunday, 1).add(h * 2).subtract(off + h);
      return !t.isBefore(start) && t.isBefore(end);
    case _Rule.eu:
      final start = _nth(y, 3, DateTime.sunday, -1).add(h);
      final end = _nth(y, 10, DateTime.sunday, -1).add(h);
      return !t.isBefore(start) && t.isBefore(end);
    case _Rule.au:
      final end = _nth(y, 4, DateTime.sunday, 1).add(h * 2).subtract(off);
      final start = _nth(y, 10, DateTime.sunday, 1).add(h * 2).subtract(off);
      return t.isBefore(end) || !t.isBefore(start);
    case _Rule.nz:
      final end = _nth(y, 4, DateTime.sunday, 1).add(h * 2).subtract(off);
      final start = _nth(y, 9, DateTime.sunday, -1).add(h * 2).subtract(off);
      return t.isBefore(end) || !t.isBefore(start);
    case _Rule.egypt:
      final start = _nth(y, 4, DateTime.friday, -1).subtract(off);
      final end = _nth(
        y,
        10,
        DateTime.thursday,
        -1,
      ).add(h * 24).subtract(off + h);
      return !t.isBefore(start) && t.isBefore(end);
  }
}

/// The zone's offset from UTC at [at], in minutes; null for a zone this file does not know.
int? zoneOffsetMinutes(String? zone, DateTime at) {
  final z = _zones[zone ?? fallbackTimeZone];
  if (z == null) return null;
  final utc = at.toUtc();
  return z.std + (_dst(z.rule, z.std, utc) ? 60 : 0);
}

/// The wall clock in [zone] at [at] (default now) as a plain [DateTime] (not UTC, no zone): read its year, month, day,
/// hour. An unknown zone gives the phone's own clock. Use it where `DateTime.now()` was meant as "the person's day".
DateTime zonedNow(String? zone, {DateTime? now}) {
  final at = now ?? DateTime.now();
  final off = zoneOffsetMinutes(zone, at);
  if (off == null) return at.toLocal();
  final w = at.toUtc().add(Duration(minutes: off));
  return DateTime(w.year, w.month, w.day, w.hour, w.minute, w.second);
}

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Today's date in [timezone] as YYYY-MM-DD (the shared package's `todayIn`).
String todayIn(String? timezone, {DateTime? now}) =>
    _ymd(zonedNow(timezone, now: now));

/// The month in [timezone] as YYYY-MM (`currentMonthIn`).
String currentMonthIn(String? timezone, {DateTime? now}) =>
    todayIn(timezone, now: now).substring(0, 7);

/// The calendar day of a moment (Unix ms) in [timezone].
String dayIn(int atMs, String? timezone) => todayIn(
  timezone,
  now: DateTime.fromMillisecondsSinceEpoch(atMs, isUtc: true),
);

/// The time of day of a moment in [timezone], "2:32 pm".
String timeOfDay(int atMs, String? timezone) {
  final d = zonedNow(
    timezone,
    now: DateTime.fromMillisecondsSinceEpoch(atMs, isUtc: true),
  );
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'am' : 'pm'}';
}

/// The clock the app reads for "now". Tests override it to stand near midnight.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// The time zone of the settings, the fallback until they have loaded.
final timeZoneProvider = Provider.autoDispose<String>(
  (ref) => ref.watch(settingsProvider).value?.timezone ?? fallbackTimeZone,
);

/// The wall clock in the settings time zone (see [zonedNow]). Read it where a screen needs today, this month or this
/// week. Auto-disposed, so each screen that mounts reads the clock afresh. The tabs stay mounted for the whole
/// session, so it also renews itself at the next local midnight in that zone, and the app invalidates it on resume:
/// "today", the default date of a new entry and the month of Plan and Budgets never stay on yesterday (audit D5).
final zonedNowProvider = Provider.autoDispose<DateTime>((ref) {
  final zone = ref.watch(timeZoneProvider);
  final clock = ref.read(clockProvider);
  final now = zonedNow(zone, now: clock());
  final today = _ymd(now);
  Timer? timer;
  // The wait is worked out on wall-clock values, which a DST change inside the wait can leave an hour off. So it is
  // never trusted for long: at most an hour, and every firing looks at the clock again. The value is renewed only
  // when the zone's day has really changed (no hourly rebuild for the screens watching it).
  void arm() {
    final cur = zonedNow(zone, now: clock());
    if (_ymd(cur) != today) return ref.invalidateSelf();
    final midnight = cur.isUtc ? DateTime.utc(cur.year, cur.month, cur.day + 1) : DateTime(cur.year, cur.month, cur.day + 1);
    var wait = midnight.difference(cur);
    if (wait < const Duration(seconds: 1)) wait = const Duration(seconds: 1);
    if (wait > const Duration(hours: 1)) wait = const Duration(hours: 1);
    timer = Timer(wait, arm);
  }

  arm();
  ref.onDispose(() => timer?.cancel());
  return now;
});

/// Today in the settings time zone, YYYY-MM-DD.
final todayProvider = Provider.autoDispose<String>(
  (ref) => _ymd(ref.watch(zonedNowProvider)),
);

/// [zonedNowProvider]'s value for code that has a [BuildContext] but is not a consumer widget. Without a provider
/// scope (a bare widget test) it reads the fallback zone.
DateTime zonedNowOf(BuildContext context) {
  try {
    return ProviderScope.containerOf(
      context,
      listen: false,
    ).read(zonedNowProvider);
  } on StateError {
    return zonedNow(fallbackTimeZone);
  }
}

/// The one way a calendar day is written: "19 Nov", with the year when it is not the year of [now] ("19 Nov 2025").
/// Day headers, receipts, bills, notifications, weekly recap and filters all go through here (design system, P7).
/// [now] is the person's today (pass `zonedNowOf(context)` or the `zonedNowProvider` value); without it the phone's
/// clock. [weekday] adds the short weekday ("Mon 3 Nov") where one week is on screen.
String shortDay(DateTime d, {DateTime? now, bool weekday = false, bool? year}) {
  final n = now ?? clock.now();
  final withYear = year ?? d.year != n.year;
  return DateFormat('${weekday ? 'EEE ' : ''}d MMM${withYear ? ' y' : ''}').format(d);
}

/// "1 Nov \u2013 8 Nov", or one day when both ends are the same day. When the ends fall in different years, or either
/// is outside the current year, both carry the year ("28 Dec 2025 \u2013 3 Jan 2026").
String dayRangeText(DateTime from, DateTime to, {DateTime? now}) {
  final n = now ?? clock.now();
  final sameDay = from.year == to.year && from.month == to.month && from.day == to.day;
  if (sameDay) return shortDay(from, now: n);
  final withYear = from.year != to.year || from.year != n.year;
  return '${shortDay(from, now: n, year: withYear)} \u2013 ${shortDay(to, now: n, year: withYear)}';
}

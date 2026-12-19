import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/dates.dart';

DateTime z(int y, int mo, int d, [int h = 0, int mi = 0, int s = 0]) => DateTime.utc(y, mo, d, h, mi, s);

void main() {
  group('todayIn: the person\'s day, not the phone\'s', () {
    test('Kolkata midnight edge: 18:29:59Z is still the day before, 18:30Z is the next day', () {
      expect(todayIn('Asia/Kolkata', now: z(2026, 12, 12, 18, 29, 59)), '2026-12-12');
      expect(todayIn('Asia/Kolkata', now: z(2026, 12, 12, 18, 30)), '2026-12-13');
    });

    test('a null zone reads as Kolkata, the zone before settings load', () {
      expect(todayIn(null, now: z(2026, 12, 12, 18, 30)), '2026-12-13');
    });

    test('the month rolls over at the zone\'s midnight, not UTC\'s', () {
      expect(currentMonthIn('Asia/Kolkata', now: z(2026, 11, 30, 18, 30)), '2026-12');
      expect(currentMonthIn('UTC', now: z(2026, 11, 30, 18, 30)), '2026-11');
    });

    test('a zone behind UTC is still on the day before', () {
      expect(todayIn('America/Los_Angeles', now: z(2026, 12, 13, 5)), '2026-12-12');
    });
  });

  group('DST zones follow their rules', () {
    test('New York: EST in winter, EDT in summer, the switch at 2 am local', () {
      expect(zoneOffsetMinutes('America/New_York', z(2026, 12, 1)), -300);
      expect(zoneOffsetMinutes('America/New_York', z(2026, 7, 1)), -240);
      // 2026-03-08 07:00Z is 2:00 EST, when the clocks jump to 3:00 EDT.
      expect(zonedNow('America/New_York', now: z(2026, 3, 8, 6, 59)).hour, 1);
      expect(zonedNow('America/New_York', now: z(2026, 3, 8, 7)).hour, 3);
      expect(todayIn('America/New_York', now: z(2026, 7, 1, 3, 59, 59)), '2026-06-30');
      expect(todayIn('America/New_York', now: z(2026, 7, 1, 4)), '2026-07-01');
      expect(todayIn('America/New_York', now: z(2026, 12, 1, 4, 59, 59)), '2026-11-30');
      expect(todayIn('America/New_York', now: z(2026, 12, 1, 5)), '2026-12-01');
    });

    test('London: BST from the last Sunday of March 01:00Z to the last Sunday of October', () {
      expect(zonedNow('Europe/London', now: z(2026, 3, 29, 0, 59)).hour, 0);
      expect(zonedNow('Europe/London', now: z(2026, 3, 29, 1)).hour, 2);
      expect(zonedNow('Europe/London', now: z(2026, 10, 25, 0, 59)).hour, 1);
      expect(zonedNow('Europe/London', now: z(2026, 10, 25, 1)).hour, 1);
    });

    test('Sydney: DST in January (southern summer), not in July', () {
      expect(zoneOffsetMinutes('Australia/Sydney', z(2026, 1, 15, 12)), 660);
      expect(zoneOffsetMinutes('Australia/Sydney', z(2026, 7, 15, 12)), 600);
    });
  });

  group('an unknown zone falls back to the phone\'s clock', () {
    test('no offset is known and the local wall clock is returned', () {
      final at = z(2026, 12, 12, 18, 30);
      expect(zoneOffsetMinutes('Mars/Olympus', at), isNull);
      expect(zonedNow('Mars/Olympus', now: at), at.toLocal());
      final l = at.toLocal();
      expect(todayIn('Mars/Olympus', now: at), '${l.year}-${l.month.toString().padLeft(2, '0')}-${l.day.toString().padLeft(2, '0')}');
    });
  });

  group('dayIn and timeOfDay', () {
    // 2026-12-12 09:02 UTC is 2:32 pm in Kolkata.
    final at = z(2026, 12, 12, 9, 2).millisecondsSinceEpoch;
    test('the time of day in the zone, "2:32 pm"', () {
      expect(timeOfDay(at, 'Asia/Kolkata'), '2:32 pm');
      expect(timeOfDay(at, 'UTC'), '9:02 am');
      expect(timeOfDay(z(2026, 12, 12, 0, 5).millisecondsSinceEpoch, 'UTC'), '12:05 am');
      expect(timeOfDay(z(2026, 12, 12, 12, 0).millisecondsSinceEpoch, 'UTC'), '12:00 pm');
    });
    test('the day of a moment can differ from UTC', () {
      final late = z(2026, 12, 12, 20).millisecondsSinceEpoch;
      expect(dayIn(late, 'Asia/Kolkata'), '2026-12-13');
      expect(dayIn(late, 'UTC'), '2026-12-12');
    });
  });

  group('providers', () {
    test('todayProvider reads the clock and the zone', () {
      final c = ProviderContainer(
        overrides: [
          clockProvider.overrideWithValue(() => z(2026, 12, 12, 18, 30)),
          timeZoneProvider.overrideWithValue('Asia/Kolkata'),
        ],
      );
      addTearDown(c.dispose);
      expect(c.read(todayProvider), '2026-12-13');
      expect(c.read(zonedNowProvider).hour, 0);
    });
  });

  group('one day format (P7): "19 Nov", the year only when it is not this one', () {
    final now = DateTime(2026, 12, 19);
    test('shortDay', () {
      expect(shortDay(DateTime(2026, 11, 19), now: now), '19 Nov');
      expect(shortDay(DateTime(2025, 11, 19), now: now), '19 Nov 2025');
    });
    test('dayRangeText joins with an en dash and collapses one day', () {
      expect(dayRangeText(DateTime(2026, 11, 1), DateTime(2026, 11, 8), now: now), '1 Nov \u2013 8 Nov');
      expect(dayRangeText(DateTime(2026, 11, 3), DateTime(2026, 11, 3), now: now), '3 Nov');
      expect(dayRangeText(DateTime(2025, 12, 30), DateTime(2026, 1, 5), now: now), '30 Dec 2025 \u2013 5 Jan 2026');
      expect(dayRangeText(DateTime(2025, 12, 28), DateTime(2026, 1, 3), now: now), '28 Dec 2025 \u2013 3 Jan 2026');
      expect(dayRangeText(DateTime(2025, 3, 1), DateTime(2025, 3, 8), now: now), '1 Mar 2025 \u2013 8 Mar 2025');
    });
    test('weekday option', () {
      expect(shortDay(DateTime(2026, 11, 3), now: now, weekday: true), 'Tue 3 Nov');
    });
  });
}

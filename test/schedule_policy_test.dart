import 'package:flutter_test/flutter_test.dart';
import 'package:stock_agent/services/schedule_policy.dart';

// Helpers — all times expressed in UTC so we can control what ET looks like
// without actually initialising the timezone package (tests run in a plain
// Dart vm where tz.initializeTimeZones() is not called).  SchedulePolicy
// falls back to local time when the tz database isn't initialised, so we
// just pass DateTime values that ARE already the right ET wall-clock time.

/// Build a DateTime that looks like a specific ET wall-clock time to the
/// fallback path inside SchedulePolicy (which uses .toLocal() → now).
DateTime et(int year, int month, int day, int hour, int minute) =>
    DateTime(year, month, day, hour, minute);

void main() {
  group('SchedulePolicy.isWeekend', () {
    test('Saturday is a weekend', () {
      // 2025-01-04 is a Saturday
      expect(SchedulePolicy.isWeekend(et(2025, 1, 4, 10, 0)), isTrue);
    });

    test('Sunday is a weekend', () {
      // 2025-01-05 is a Sunday
      expect(SchedulePolicy.isWeekend(et(2025, 1, 5, 10, 0)), isTrue);
    });

    test('Monday is not a weekend', () {
      // 2025-01-06 is a Monday
      expect(SchedulePolicy.isWeekend(et(2025, 1, 6, 10, 0)), isFalse);
    });
  });

  group('SchedulePolicy.marketsClosedToday', () {
    test('weekend returns true', () {
      expect(SchedulePolicy.marketsClosedToday(et(2025, 1, 4, 10, 0)), isTrue);
    });

    test('NYSE holiday (2025-01-01) returns true', () {
      expect(SchedulePolicy.marketsClosedToday(et(2025, 1, 1, 10, 0)), isTrue);
    });

    test('regular weekday returns false', () {
      // 2025-01-06 is a regular Monday
      expect(SchedulePolicy.marketsClosedToday(et(2025, 1, 6, 10, 0)), isFalse);
    });

    test('2026 holiday (2026-01-01) returns true', () {
      expect(SchedulePolicy.marketsClosedToday(et(2026, 1, 1, 10, 0)), isTrue);
    });
  });

  group('SchedulePolicy.shouldRunNow – first run (no lastRun)', () {
    test('returns true during market hours with no prior run', () {
      // Monday 10:00 ET
      expect(
        SchedulePolicy.shouldRunNow(et(2025, 1, 6, 10, 0), null),
        isTrue,
      );
    });

    test('returns true during sleep window with no prior run — sleep wins', () {
      // 02:00 ET — sleep window
      expect(
        SchedulePolicy.shouldRunNow(et(2025, 1, 6, 2, 0), null),
        isFalse,
      );
    });
  });

  group('SchedulePolicy.shouldRunNow – market hours (90-min interval)', () {
    test('fires after 90 minutes', () {
      final last = et(2025, 1, 6, 9, 30);
      final now = et(2025, 1, 6, 11, 0); // exactly 90 min later
      expect(SchedulePolicy.shouldRunNow(now, last), isTrue);
    });

    test('does NOT fire after only 60 minutes during market hours', () {
      final last = et(2025, 1, 6, 9, 30);
      final now = et(2025, 1, 6, 10, 30);
      expect(SchedulePolicy.shouldRunNow(now, last), isFalse);
    });
  });

  group('SchedulePolicy.shouldRunNow – closed hours (3-hour interval)', () {
    test('fires after 3 hours when markets are closed', () {
      // Saturday afternoon
      final last = et(2025, 1, 4, 12, 0);
      final now = et(2025, 1, 4, 15, 0); // 3 hours later
      expect(SchedulePolicy.shouldRunNow(now, last), isTrue);
    });

    test('does NOT fire after 2 hours on a closed day', () {
      final last = et(2025, 1, 4, 12, 0);
      final now = et(2025, 1, 4, 14, 0); // 2 hours later
      expect(SchedulePolicy.shouldRunNow(now, last), isFalse);
    });

    test('fires after 3 hours post-market on a weekday', () {
      // 18:30 ET is post-market
      final last = et(2025, 1, 6, 17, 0);
      final now = et(2025, 1, 6, 20, 0);
      expect(SchedulePolicy.shouldRunNow(now, last), isTrue);
    });
  });

  group('SchedulePolicy.shouldRunNow – night slot (22:00 ET)', () {
    test('fires once at 22:00 if not already run post-22:00 today', () {
      final last = et(2025, 1, 6, 20, 0); // last run at 20:00
      final now = et(2025, 1, 6, 22, 15); // 22:15 — inside night slot
      expect(SchedulePolicy.shouldRunNow(now, last), isTrue);
    });

    test('does NOT fire again at 22:15 if already ran at 22:00 today', () {
      final last = et(2025, 1, 6, 22, 0);
      final now = et(2025, 1, 6, 22, 15);
      expect(SchedulePolicy.shouldRunNow(now, last), isFalse);
    });
  });

  group('SchedulePolicy.shouldRunNow – sleep window', () {
    test('does not fire at 01:00 ET', () {
      final last = et(2025, 1, 5, 22, 0);
      final now = et(2025, 1, 6, 1, 0);
      expect(SchedulePolicy.shouldRunNow(now, last), isFalse);
    });

    test('does not fire at 23:00 ET', () {
      final last = et(2025, 1, 6, 10, 0);
      final now = et(2025, 1, 6, 23, 0);
      expect(SchedulePolicy.shouldRunNow(now, last), isFalse);
    });
  });

  group('SchedulePolicy.expectedCallsPerDay', () {
    test('returns 8 on a market day', () {
      // Regular weekday
      expect(SchedulePolicy.expectedCallsPerDay(et(2025, 1, 6, 12, 0)), 8);
    });

    test('returns 6 on a closed day', () {
      // Saturday
      expect(SchedulePolicy.expectedCallsPerDay(et(2025, 1, 4, 12, 0)), 6);
    });
  });

  group('SchedulePolicy.describe', () {
    test('mentions 90 minutes on a market day', () {
      final desc = SchedulePolicy.describe(et(2025, 1, 6, 10, 0));
      expect(desc, contains('90 minutes'));
    });

    test('mentions every 3 hours on a weekend', () {
      final desc = SchedulePolicy.describe(et(2025, 1, 4, 10, 0));
      expect(desc, contains('3 hours'));
    });
  });
}

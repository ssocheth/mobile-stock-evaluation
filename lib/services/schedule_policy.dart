import 'package:timezone/timezone.dart' as tz;

/// Decides whether the hourly background worker should actually call /analyze
/// at any given moment, given the user's policy:
///
///   * Stock hours (Mon–Fri, 09:30–16:00 US/Eastern):   every 90 minutes
///   * Markets closed (weekend, holiday, after hours):   every 3 hours
///   * Night (22:00–08:59 ET):                            one refresh at 22:00
///     and silence otherwise
///
/// The WorkManager ticker fires every 15 minutes and asks this policy whether
/// it's time to spend tokens. That keeps logic in one pure-Dart place that's
/// easy to unit test.
class SchedulePolicy {
  static const Duration marketHoursInterval = Duration(minutes: 90);
  static const Duration marketsClosedInterval = Duration(hours: 3);

  /// US market closures for 2025–2027 (NYSE/Nasdaq full closures only).
  /// We include early-close days as normal market days because the 90-min
  /// cadence still makes sense in those windows.
  static const _holidayDates = <String>{
    // 2025
    '2025-01-01', '2025-01-09', '2025-01-20', '2025-02-17',
    '2025-04-18', '2025-05-26', '2025-06-19', '2025-07-04',
    '2025-09-01', '2025-11-27', '2025-12-25',
    // 2026
    '2026-01-01', '2026-01-19', '2026-02-16', '2026-04-03',
    '2026-05-25', '2026-06-19', '2026-07-03', '2026-09-07',
    '2026-11-26', '2026-12-25',
    // 2027
    '2027-01-01', '2027-01-18', '2027-02-15', '2027-03-26',
    '2027-05-31', '2027-06-18', '2027-07-05', '2027-09-06',
    '2027-11-25', '2027-12-24',
  };

  /// Convert an instant to wall-clock time in US/Eastern. Falls back to local
  /// time if the timezone database hasn't been initialized for some reason.
  static DateTime _toEastern(DateTime now) {
    try {
      final eastern = tz.getLocation('America/New_York');
      return tz.TZDateTime.from(now, eastern);
    } catch (_) {
      return now;
    }
  }

  static bool _isHoliday(DateTime nowEt) {
    final key =
        '${nowEt.year}-${nowEt.month.toString().padLeft(2, '0')}-${nowEt.day.toString().padLeft(2, '0')}';
    return _holidayDates.contains(key);
  }

  static bool isWeekend(DateTime nowEt) =>
      nowEt.weekday == DateTime.saturday || nowEt.weekday == DateTime.sunday;

  static bool marketsClosedToday(DateTime nowEt) =>
      isWeekend(nowEt) || _isHoliday(nowEt);

  static bool _isMarketHours(DateTime nowEt) {
    if (marketsClosedToday(nowEt)) return false;
    final minutesSinceMidnight = nowEt.hour * 60 + nowEt.minute;
    const openMinutes = 9 * 60 + 30; // 09:30
    const closeMinutes = 16 * 60; // 16:00
    return minutesSinceMidnight >= openMinutes &&
        minutesSinceMidnight < closeMinutes;
  }

  /// True between 22:00–22:29 ET. That's the one slot per day when the night
  /// refresh fires (if it hasn't already today).
  static bool _isNightSlot(DateTime nowEt) =>
      nowEt.hour == 22 && nowEt.minute < 30;

  /// True for the dead window where we don't refresh at all.
  static bool _isSleepWindow(DateTime nowEt) {
    if (nowEt.hour < 9) return true; // 00:00 – 08:59
    if (nowEt.hour == 22 && nowEt.minute >= 30) return true; // 22:30 – 22:59
    if (nowEt.hour > 22) return true; // 23:00 – 23:59
    return false;
  }

  /// The decision the background worker actually consults.
  static bool shouldRunNow(DateTime now, DateTime? lastRun) {
    final nowEt = _toEastern(now);
    final lastRunEt = lastRun == null ? null : _toEastern(lastRun);

    if (_isNightSlot(nowEt)) {
      // 22:00 ET slot: fire once if we haven't already today.
      if (lastRunEt == null) return true;
      final ranTodayPostTen = lastRunEt.year == nowEt.year &&
          lastRunEt.month == nowEt.month &&
          lastRunEt.day == nowEt.day &&
          lastRunEt.hour >= 22;
      return !ranTodayPostTen;
    }

    if (_isSleepWindow(nowEt)) return false;

    final interval = _isMarketHours(nowEt)
        ? marketHoursInterval
        : marketsClosedInterval;

    if (lastRunEt == null) return true;
    return now.difference(lastRun!).abs() >= interval;
  }

  /// Human-readable description for the Settings screen.
  static String describe(DateTime now) {
    final nowEt = _toEastern(now);
    if (marketsClosedToday(nowEt)) {
      return 'Markets are closed today. Refreshing every 3 hours, plus one final pass at 10 PM ET. No refreshes between 10:30 PM and 9 AM.';
    }
    return 'Refreshing every 90 minutes during market hours (9:30 AM – 4:00 PM ET), every 3 hours outside that, plus one final pass at 10 PM. No refreshes between 10:30 PM and 9 AM.';
  }

  /// Expected number of /analyze calls per day under this policy.
  static int expectedCallsPerDay(DateTime nowEt) {
    if (marketsClosedToday(nowEt)) {
      // 09:00 – 21:00 in 3-hour steps = 5 calls, plus 22:00 night call = 6.
      return 6;
    }
    // Market: 09:30, 11:00, 12:30, 14:00, 15:30 = 5 calls.
    // Post-market within window: ~18:30 and ~21:30 (3h cadence) = 2 calls.
    // Night: 22:00 = 1 call. Total = 8.
    return 8;
  }
}

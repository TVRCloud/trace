import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/models.dart';
import 'home.dart';
import 'prefs.dart';
import 'providers.dart';
import 'spend_limit.dart';

/// Days to look back, and the days the calendar shows (five weeks).
const streakWindowDays = 90;
const streakCalendarDays = 35;

/// Streak lengths worth a small celebration, in days.
const streakMilestones = [7, 14, 30, 60, 90];

/// What a "kept" day means: spending stayed within the daily limit (a day
/// with no spending always counts), or, with no daily limit set, a day with
/// no spending at all.
enum StreakMode { underLimit, noSpend }

/// One calendar day of the streak.
class StreakDay {
  const StreakDay({
    required this.day,
    required this.spent,
    required this.kept,
    required this.counted,
    required this.today,
  });
  final DateTime day;

  /// Paise spent that day (expenses only).
  final int spent;
  final bool kept;

  /// False for days before there is any history to judge them by.
  final bool counted;
  final bool today;
}

/// The run of kept days ending today.
class Streak {
  const Streak({
    required this.current,
    required this.best,
    required this.days,
    required this.mode,
    required this.frozen,
    required this.keptInCalendar,
    required this.brokenInCalendar,
  });

  /// Kept days in a row up to now. Today counts while it is still kept.
  final int current;

  /// The longest run seen (the stored best is folded in by [streakProvider]).
  final int best;

  /// The last [streakCalendarDays] days, oldest first, today last.
  final List<StreakDay> days;
  final StreakMode mode;

  /// The limit is paused: today is left out so a trip does not end the run.
  final bool frozen;
  final int keptInCalendar;
  final int brokenInCalendar;

  bool get hasHistory => days.any((d) => d.counted);

  /// The next milestone above [current], or null past the last one.
  int? get nextMilestone {
    for (final m in streakMilestones) {
      if (m > current) return m;
    }
    return null;
  }

  /// The last milestone reached, or 0.
  int get reachedMilestone {
    var r = 0;
    for (final m in streakMilestones) {
      if (current >= m) r = m;
    }
    return r;
  }

  /// 0 to 1 toward [nextMilestone]; 1 once past the last.
  double get progressToNext {
    final next = nextMilestone;
    if (next == null) return 1;
    var prev = 0;
    for (final m in streakMilestones) {
      if (m < next) prev = m;
    }
    return ((current - prev) / (next - prev)).clamp(0.0, 1.0);
  }

  String get unit => current == 1 ? 'day' : 'days';

  /// "days under your limit" or "no-spend days", for the line under the number.
  String get caption => mode == StreakMode.underLimit ? 'under your daily limit' : 'with no spending';
}

DateTime _day(DateTime d) {
  final l = d.toLocal();
  return DateTime(l.year, l.month, l.day);
}

/// Works out the streak from expenses. Pure, so it is tested without a server.
///
/// [from] is the first day there is history to judge (earlier days are not
/// counted, so a new account does not start with a 90 day streak). Days are
/// local days. [dailyLimit] is paise, null for none; [dailyLimitOn] gives the
/// limit that was in force on a given day (a limit change must not rewrite
/// the past) and wins over [dailyLimit] when both are given. While [paused], today is
/// skipped: it neither extends nor ends the run. Categories in [excluded]
/// (lower case) do not count, like the limit's own "doesn't count" list;
/// recurring bills are not marked in the ledger, so they do count here.
Streak computeStreak(
  Iterable<LedgerTransaction> transactions, {
  required DateTime today,
  required DateTime from,
  int? dailyLimit,
  int? Function(DateTime day)? dailyLimitOn,
  bool paused = false,
  Set<String> excluded = const {},
}) {
  final spentOn = <DateTime, int>{};
  for (final t in transactions) {
    if (t.type != 'expense' || excluded.contains(t.category.toLowerCase())) {
      continue;
    }
    final d = _day(t.date);
    spentOn[d] = (spentOn[d] ?? 0) + t.amount;
  }
  final t0 = _day(today);
  final start = _day(from);
  int? limitFor(DateTime d) => dailyLimitOn == null ? dailyLimit : dailyLimitOn(d);
  final mode = limitFor(t0) == null ? StreakMode.noSpend : StreakMode.underLimit;
  bool kept(DateTime d, int spent) {
    final limit = limitFor(d);
    return limit == null ? spent == 0 : spent <= limit;
  }

  var run = 0;
  var best = 0;
  // Walk forward a day at a time (DateTime(y, m, d + 1) survives DST).
  for (var d = start; !d.isAfter(t0); d = DateTime(d.year, d.month, d.day + 1)) {
    if (paused && d == t0) continue;
    if (kept(d, spentOn[d] ?? 0)) {
      run++;
      if (run > best) best = run;
    } else {
      run = 0;
    }
  }

  final days = <StreakDay>[];
  var keptCount = 0;
  var brokenCount = 0;
  for (var i = streakCalendarDays - 1; i >= 0; i--) {
    final d = DateTime(t0.year, t0.month, t0.day - i);
    final spent = spentOn[d] ?? 0;
    final counted = !d.isBefore(start);
    final k = counted && kept(d, spent);
    if (counted) {
      if (k) {
        keptCount++;
      } else {
        brokenCount++;
      }
    }
    days.add(StreakDay(day: d, spent: spent, kept: k, counted: counted, today: d == t0));
  }
  return Streak(
    current: run,
    best: best,
    days: days,
    mode: mode,
    frozen: paused,
    keptInCalendar: keptCount,
    brokenInCalendar: brokenCount,
  );
}

const _kStreakVisible = 'pref.streakVisible.v1';
const _kStreakSince = 'pref.streakSince.v1';
const _kStreakBest = 'pref.streakBest.v1';
const _kStreakCelebrated = 'pref.streakCelebrated.v1';

/// Show the streak on the Home limit card. On by default; Settings turns it off.
final streakVisibleProvider = NotifierProvider<BoolPref, bool>(() => BoolPref(_kStreakVisible, true));

/// Highest milestone already celebrated, so the burst plays once per milestone.
final streakCelebratedProvider = NotifierProvider<IntPref, int>(() => IntPref(_kStreakCelebrated, 0));

/// Test seam: "now".
final streakClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// The streak, built from the last [streakWindowDays] days of expenses the
/// server already serves (no new endpoint: the server keeps no streak). Null
/// when there is no spend limit to count against, or the load failed (the
/// card then simply has no streak line).
final streakProvider = FutureProvider.autoDispose<Streak?>((ref) async {
  final home = ref.watch(homeProvider).value;
  final limit = home?.spendLimit;
  if (limit == null) return null;
  final now = ref.read(streakClockProvider)();
  final today = _day(now);
  final windowStart = DateTime(today.year, today.month, today.day - (streakWindowDays - 1));
  final fetch = ref.read(transactionFetcherProvider);

  final all = <LedgerTransaction>[];
  var total = 0;
  const pageSize = 100;
  for (var page = 0; page < 5; page++) {
    final r = await fetch(
      skip: page * pageSize,
      limit: pageSize,
      type: 'expense',
      dateFrom: windowStart,
      dateTo: today,
    );
    all.addAll(r.data);
    total = r.total;
    if (r.data.length < pageSize || all.length >= total) break;
  }

  // Earliest day with evidence the person was using the app: the first time
  // a streak was worked out, or an older expense. Never before the window.
  final prefs = ref.read(prefsProvider);
  final stored = DateTime.tryParse(prefs?.getString(_kStreakSince) ?? '');
  final firstSeen = stored == null ? today : _day(stored);
  if (stored == null) prefs?.setString(_kStreakSince, today.toIso8601String());
  var from = firstSeen;
  if (all.isNotEmpty) {
    final oldest = all.map((t) => _day(t.date)).reduce((a, b) => a.isBefore(b) ? a : b);
    if (oldest.isBefore(from)) from = oldest;
  }
  // More expenses than pages: only trust the days the pages cover.
  if (all.length < total && all.isNotEmpty) {
    final oldest = all.map((t) => _day(t.date)).reduce((a, b) => a.isBefore(b) ? a : b);
    final bound = DateTime(oldest.year, oldest.month, oldest.day + 1);
    if (bound.isAfter(from)) from = bound;
  }
  if (from.isBefore(windowStart)) from = windowStart;

  final s = computeStreak(
    all,
    today: today,
    from: from,
    dailyLimitOn: (d) => limit.limitOn(d, today: today).daily,
    paused: limit.paused,
    excluded: {for (final e in limit.excludeCategories) e.toLowerCase()},
  );
  // Remember the best ever, since the window forgets old runs.
  final storedBest = prefs?.getInt(_kStreakBest) ?? 0;
  final best = s.best > storedBest ? s.best : storedBest;
  if (best > storedBest) prefs?.setInt(_kStreakBest, best);
  return Streak(
    current: s.current,
    best: best,
    days: s.days,
    mode: s.mode,
    frozen: s.frozen,
    keptInCalendar: s.keptInCalendar,
    brokenInCalendar: s.brokenInCalendar,
  );
});

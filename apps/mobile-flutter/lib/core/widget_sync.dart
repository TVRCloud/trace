import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'analytics.dart';
import 'api/models.dart';
import 'api/stats_api.dart';
import 'category_style.dart';
import 'currencies.dart';
import 'home.dart';
import 'money.dart';
import 'native/widget_native.dart';
import 'prefs.dart';
import 'providers.dart';
import 'spend_limit.dart';

/// Overridden in `main()` with the real bridge; tests and previews get one that does nothing.
final widgetNativeProvider = Provider<WidgetNative>((ref) => const NoopWidgetNative());

String _dayKey(DateTime t) {
  final d = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}';
}

/// What the home screen widget should show for [home], fetched from the server at [fetchedAt]. "Left today" comes
/// from the daily spend limit (null with none, or while it is paused, then the widget shows this month's spending).
/// Amounts are minor units of [currency], the base currency, with its own digits after the point. [hidden] is the person's Hide balance choice:
/// the widget shows no amounts while it is on. The app lock does not hide them.
WidgetData buildWidgetData(
  HomeData home, {
  required DateTime fetchedAt,
  required String currency,
  required bool hidden,
}) {
  final limit = home.spendLimit;
  final today = limit?.today;
  final daily = limit != null && !limit.paused && today != null && today.hasLimit ? today : null;
  return WidgetData(
    leftTodayMinor: daily?.left,
    dailyLimitMinor: daily?.left == null ? null : daily?.limit,
    spentMonthMinor: home.summary.stats.expense,
    currencyCode: currency,
    currencyExponent: currencyExponent(currency),
    alertAtPercent: (limit?.alertAt ?? 80).clamp(1, 100),
    updatedAtMillis: fetchedAt.millisecondsSinceEpoch,
    dayKey: _dayKey(fetchedAt),
    hidden: hidden,
  );
}

String _monthKey(DateTime t) {
  final d = t.toLocal();
  return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';
}

/// What the Recent activity widget lists: the newest [maxRecentRows] transactions of [home], newest first, each with
/// a merchant or category title and its local day. Amounts are the base-currency figures of the ledger.
const maxRecentRows = 8;

WidgetRecentData buildRecentData(
  HomeData home, {
  required DateTime fetchedAt,
  required String currency,
  required bool hidden,
}) {
  String title(LedgerTransaction t) {
    if (t.type == 'transfer') return 'Transfer';
    final d = t.description.trim();
    final text = d.isNotEmpty ? d : categoryLabel(t.category);
    return text.length > 40 ? text.substring(0, 40) : text;
  }

  return WidgetRecentData(
    rows: [
      for (final t in home.latest.take(maxRecentRows))
        WidgetRecentRow(
          title: title(t),
          category: t.type == 'transfer' ? 'Transfer' : categoryLabel(t.category),
          dayKey: _dayKey(t.date),
          amountMinor: t.amount.abs(),
          kind: t.type == 'income' || t.type == 'transfer' ? t.type : 'expense',
        ),
    ],
    currencyCode: currency,
    currencyExponent: currencyExponent(currency),
    updatedAtMillis: fetchedAt.millisecondsSinceEpoch,
    hidden: hidden,
  );
}

/// A merchant or, without one, the category; "Transfer" for a transfer; at most 40 characters.
String _rowTitle(LedgerTransaction t) {
  if (t.type == 'transfer') return 'Transfer';
  final d = t.description.trim();
  final text = d.isNotEmpty ? d : categoryLabel(t.category);
  return text.length > 40 ? text.substring(0, 40) : text;
}

/// How many expenses and days the Spent widget keeps.
const maxSpentRows = 20;
const maxSpentWeek = 7;

/// Today's expenses out of Home's newest transactions: what "spent today" counts (expenses, no recurring payments, no
/// excluded categories, never transfers) on the phone's local day, at most [maxSpentRows]. [asked] is how many the
/// request asked for (0 when unknown): the list is complete (all of today's) when Home returned fewer than that, or one
/// of them is from an earlier day; only then is it sorted biggest first (a cut list in that order would be a wrong
/// "biggest"), else it stays newest first. Twin of `WidgetBuilder.todayRows`.
({List<WidgetMonthRow> rows, bool complete}) buildTodayRows(HomeData home, {required DateTime fetchedAt, required int asked}) {
  final today = _dayKey(fetchedAt);
  final excluded = home.spendLimit?.excludeCategories ?? const <String>[];
  final complete = home.latest.length < asked || home.latest.any((t) => _dayKey(t.date).compareTo(today) < 0);
  final rows = [
    for (final t in home.latest)
      if (t.type == 'expense' &&
          (t.recurringId ?? '').isEmpty &&
          !excluded.contains(t.category) &&
          _dayKey(t.date) == today)
        WidgetMonthRow(title: _rowTitle(t), category: categoryLabel(t.category), amountMinor: t.amount.abs()),
  ];
  if (complete) {
    final order = [for (var i = 0; i < rows.length; i++) i]
      ..sort((a, b) => rows[a].amountMinor != rows[b].amountMinor ? rows[b].amountMinor.compareTo(rows[a].amountMinor) : a.compareTo(b));
    return (rows: [for (final i in order.take(maxSpentRows)) rows[i]], complete: true);
  }
  return (rows: rows.take(maxSpentRows).toList(), complete: false);
}

/// The last days of this month up to today (oldest first, at most 7): the expense of each from a stats answer's
/// `daily`. Empty with no answer or one that does not reach today. Days of the month before are not asked for: the
/// strip is the month so far, shorter in its first days. Twin of `WidgetBuilder.week`.
List<int> buildWeek(List<DayTotal>? daily, DateTime fetchedAt) {
  final day = fetchedAt.toLocal().day;
  if (daily == null) return const [];
  final byDay = <int, int>{for (final d in daily) d.day: d.expense};
  final top = byDay.keys.fold<int>(0, (m, d) => d > m ? d : m);
  if (top < day) return const [];
  return [
    for (var d = (day - maxSpentWeek + 1) < 1 ? 1 : day - maxSpentWeek + 1; d <= day; d++) (byDay[d] ?? 0) < 0 ? 0 : (byDay[d] ?? 0),
  ];
}

/// What the Spent widget shows: today's spending ([HomeData.spendLimit] `today.spent`, the figure Left today counts:
/// this local day's expenses, recurring payments and the limit's excluded categories left out, no transfers) and the
/// month's spending under it. Today is null when the server sends no `spendLimit`; the widget then shows the month
/// alone. The taller layouts read Left today's figures, today's expenses ([buildTodayRows]) and the last days
/// ([daily], from one stats request made only while a large widget is placed).
WidgetMonthData buildMonthData(
  HomeData home, {
  required DateTime fetchedAt,
  required String currency,
  required bool hidden,
  int? asked,
  List<DayTotal>? daily,
}) {
  final limit = home.spendLimit;
  final today = limit?.today;
  final dailyLimit = limit != null && !limit.paused && today != null && today.hasLimit ? today : null;
  final today5 = buildTodayRows(home, fetchedAt: fetchedAt, asked: asked ?? home.asked);
  return WidgetMonthData(
    spentTodayMinor: limit?.today.spent,
    spentMonthMinor: home.summary.stats.expense,
    currencyCode: currency,
    currencyExponent: currencyExponent(currency),
    updatedAtMillis: fetchedAt.millisecondsSinceEpoch,
    dayKey: _dayKey(fetchedAt),
    monthKey: _monthKey(fetchedAt),
    hidden: hidden,
    leftTodayMinor: dailyLimit?.left,
    dailyLimitMinor: dailyLimit?.left == null ? null : dailyLimit?.limit,
    alertAtPercent: (limit?.alertAt ?? 80).clamp(1, 100),
    rows: today5.rows,
    rowsComplete: today5.complete,
    week: buildWeek(daily, fetchedAt),
  );
}

String _recentKey(WidgetRecentData d) => [
  d.currencyCode,
  d.currencyExponent,
  d.updatedAtMillis,
  d.hidden,
  for (final r in d.rows) '${r.title}\u0001${r.category}\u0001${r.dayKey}\u0001${r.amountMinor}\u0001${r.kind}',
].join('\u0002');

String _monthDataKey(WidgetMonthData d) => [
  d.leftTodayMinor,
  d.dailyLimitMinor,
  d.alertAtPercent,
  d.rowsComplete,
  d.week.join(','),
  for (final r in d.rows) '${r.title}\u0001${r.category}\u0001${r.amountMinor}',
  d.spentTodayMinor,
  d.spentMonthMinor,
  d.currencyCode,
  d.currencyExponent,
  d.updatedAtMillis,
  d.dayKey,
  d.monthKey,
  d.hidden,
].join('\u0002');

bool _same(WidgetData a, WidgetData b) =>
    a.leftTodayMinor == b.leftTodayMinor &&
    a.dailyLimitMinor == b.dailyLimitMinor &&
    a.spentMonthMinor == b.spentMonthMinor &&
    a.currencyCode == b.currencyCode &&
    a.currencyExponent == b.currencyExponent &&
    a.alertAtPercent == b.alertAtPercent &&
    a.updatedAtMillis == b.updatedAtMillis &&
    a.dayKey == b.dayKey &&
    a.hidden == b.hidden;

/// Keeps the widget in step with the app: writes the numbers when Home data comes from the server, rewrites the
/// privacy flag the moment Hide balance changes, and deletes everything when the phone is
/// disconnected. Native does the drawing; nothing here waits on it.
class WidgetSync {
  WidgetSync(this._ref);
  final Ref _ref;
  WidgetData? _last;
  WidgetRecentData? _lastRecent;
  WidgetMonthData? _lastMonth;
  bool? _lastHidden;

  WidgetNative get _native => _ref.read(widgetNativeProvider);

  bool get _hidden => _ref.read(balanceHiddenProvider) || _ref.read(hideBalanceOnOpenProvider);

  void _run(Future<void> Function() f) {
    // A widget that cannot be written must not show up as an error anywhere.
    unawaited(f().catchError((Object _) {}));
  }

  /// Sends the numbers of every widget (with the current flags) when there are fresh ones.
  void sendNumbers() {
    if (!_ref.read(sessionProvider)) return;
    final home = _ref.read(homeProvider).value;
    final fetched = _ref.read(homeUpdatedProvider);
    // Only numbers that came from the server: the saved copy has no known age.
    if (home == null || fetched == null) return;
    _sendLeftToday(home, fetched);
    _sendRecent(home, fetched);
    sendMonth();
  }

  void _sendLeftToday(HomeData home, DateTime fetched) {
    final data = buildWidgetData(
      home,
      fetchedAt: fetched,
      currency: baseCurrencyCode,
      hidden: _hidden,
    );
    final last = _last;
    if (last != null && _same(last, data)) return;
    _last = data;
    _lastHidden = data.hidden;
    _run(() => _native.update(data));
  }

  void _sendRecent(HomeData home, DateTime fetched) {
    final data = buildRecentData(home, fetchedAt: fetched, currency: baseCurrencyCode, hidden: _hidden);
    final last = _lastRecent;
    if (last != null && _recentKey(last) == _recentKey(data)) return;
    _lastRecent = data;
    _run(() => _native.updateRecent(data));
  }

  /// Sends the Spent figures from Home: today and this month, Left today's figures and today's expenses. From the
  /// third layout it also asks for the last days (one stats request, made only while a widget big enough is placed),
  /// and for the largest it asks Home for more transactions (the next Home request).
  void sendMonth() {
    if (!_ref.read(sessionProvider)) return;
    final home = _ref.read(homeProvider).value;
    final fetched = _ref.read(homeUpdatedProvider);
    if (home == null || fetched == null) return;
    _run(() async {
      var tier = 0;
      try {
        tier = await _native.spentTier();
      } catch (_) {}
      _wantMore(tier);
      List<DayTotal>? daily;
      if (tier >= 3) {
        try {
          final now = fetched.toLocal(); // the month `buildWeek` reads the day of
          daily = (await _ref.read(statsApiProvider).fetch(anchor: MonthRef(now.year, now.month))).daily;
        } catch (_) {
          daily = null; // the strip is left out, nothing else suffers
        }
      }
      // The session may have ended, or newer numbers arrived, while those answered.
      if (!_ref.read(sessionProvider) || _ref.read(homeUpdatedProvider) != fetched) return;
      final data = buildMonthData(home, fetchedAt: fetched, currency: baseCurrencyCode, hidden: _hidden, daily: daily);
      final last = _lastMonth;
      if (last != null && _monthDataKey(last) == _monthDataKey(data) && last.hidden == data.hidden) return;
      _lastMonth = data;
      await _native.updateMonth(data);
    });
  }

  /// The largest layout lists 20 expenses: ask Home for 20 newest while it is placed, 8 otherwise.
  void _wantMore(int tier) {
    final want = tier >= 4 ? homeLatestForSpent : homeLatestCount;
    if (_ref.read(homeLatestWantedProvider) == want) return;
    _ref.read(homeLatestWantedProvider.notifier).set(want);
    if (tier >= 4) unawaited(_ref.read(homeProvider.notifier).refresh());
  }

  /// Sends only the flags, when they changed.
  void sendFlags() {
    if (!_ref.read(sessionProvider)) return;
    final hidden = _hidden;
    if (hidden == _lastHidden) return;
    _lastHidden = hidden;
    final last = _last;
    if (last != null) {
      _last = WidgetData(
        leftTodayMinor: last.leftTodayMinor,
        dailyLimitMinor: last.dailyLimitMinor,
        spentMonthMinor: last.spentMonthMinor,
        currencyCode: last.currencyCode,
        currencyExponent: last.currencyExponent,
        alertAtPercent: last.alertAtPercent,
        updatedAtMillis: last.updatedAtMillis,
        dayKey: last.dayKey,
        hidden: hidden,
          );
    }
    final recent = _lastRecent;
    if (recent != null) {
      _lastRecent = WidgetRecentData(
        rows: recent.rows,
        currencyCode: recent.currencyCode,
        currencyExponent: recent.currencyExponent,
        updatedAtMillis: recent.updatedAtMillis,
        hidden: hidden,
          );
    }
    final month = _lastMonth;
    if (month != null) {
      _lastMonth = WidgetMonthData(
        spentTodayMinor: month.spentTodayMinor,
        spentMonthMinor: month.spentMonthMinor,
        currencyCode: month.currencyCode,
        currencyExponent: month.currencyExponent,
        updatedAtMillis: month.updatedAtMillis,
        dayKey: month.dayKey,
        monthKey: month.monthKey,
        hidden: hidden,
        leftTodayMinor: month.leftTodayMinor,
        dailyLimitMinor: month.dailyLimitMinor,
        alertAtPercent: month.alertAtPercent,
        rows: month.rows,
        rowsComplete: month.rowsComplete,
        week: month.week,
          );
    }
    _run(() => _native.setFlags(hidden: hidden));
  }

  /// Disconnect: no widget outlives the account (native clears all of them), and an action waiting from one is dropped.
  void clear() {
    _ref.read(widgetLaunchProvider.notifier).consume();
    _last = null;
    _lastRecent = null;
    _lastMonth = null;
    _lastHidden = null;
    _run(_native.clear);
  }
}

/// Starts the sync on first read (the app root reads it once) and keeps it alive.
final widgetSyncProvider = Provider<WidgetSync>((ref) {
  final sync = WidgetSync(ref);
  ref.listen(homeProvider, (_, _) => sync.sendNumbers());
  ref.listen(homeUpdatedProvider, (_, _) => sync.sendNumbers());
  ref.listen(baseCurrencyProvider, (_, _) => sync.sendNumbers());
  ref.listen(balanceHiddenProvider, (_, _) => sync.sendFlags());
  ref.listen(hideBalanceOnOpenProvider, (_, _) => sync.sendFlags());
  ref.listen(sessionProvider, (prev, next) {
    if (next) {
      // Flags first: they reach `widget_meta` (the background job's copy) before any numbers go out.
      sync.sendFlags();
      sync.sendNumbers();
    } else if (prev ?? false) {
      sync.clear();
    }
  });
  sync.sendFlags();
  sync.sendNumbers();
  return sync;
});

/// True once a widget button or row opened the app and what it asked for has not been shown yet: the add sheet
/// (expense, income or transfer), Activity or Budgets. The app opens it when it is unlocked and signed in, so a
/// locked phone shows the lock screen first. Only the action name travels, never a figure.
class WidgetLaunchPending extends Notifier<bool> {
  static const launchActions = {'add', 'income', 'transfer', 'activity', 'budgets'};

  /// An Add older than this is not opened: the person tapped it long ago (the start-up check of the stored key
  /// never answered, say) and would not expect a sheet when they connect much later.
  static const maxAge = Duration(seconds: 30);

  DateTime? _since;

  /// What was asked: `add` (an expense), `income`, `transfer`, `activity` or `budgets`. Null when nothing waits.
  String? action;

  @override
  bool build() => false;

  /// Whether the waiting Add is too old to open. Clears it when so.
  bool expired({DateTime? now}) {
    final since = _since;
    if (!state || since == null || (now ?? DateTime.now()).difference(since) <= maxAge) return false;
    consume();
    return true;
  }

  /// Asks native whether the widget opened the app (once per answer). Call on start and on every resume.
  Future<void> check() async {
    String? asked;
    try {
      asked = await ref.read(widgetNativeProvider).takeLaunchAction();
    } catch (_) {
      return;
    }
    if (asked != null && launchActions.contains(asked)) {
      action = asked;
      _since = DateTime.now();
      state = true;
    }
  }

  void consume() {
    _since = null;
    action = null;
    state = false;
  }
}

final widgetLaunchProvider = NotifierProvider<WidgetLaunchPending, bool>(WidgetLaunchPending.new);

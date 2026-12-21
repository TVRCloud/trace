import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/models.dart';
import 'category_style.dart';
import 'currencies.dart';
import 'home.dart';
import 'review.dart' show categoryNameOf;
import 'money.dart';
import 'native/widget_native.dart';
import 'prefs.dart';
import 'providers.dart';
import 'today_data.dart';

/// Overridden in `main()` with the real bridge; tests and previews get one that does nothing.
final widgetNativeProvider = Provider<WidgetNative>(
  (ref) => const NoopWidgetNative(),
);

/// Whether the launcher can pin the Today widget from the app (false on a phone with no widget bridge). Read again after a pin request and on resume.
final canPinTodayProvider = FutureProvider.autoDispose<bool>(
  (ref) => ref.read(widgetNativeProvider).canPinToday(),
);

String _dayKey(DateTime t) {
  final d = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}';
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
    if (t.type == 'transfer') return 'Moved';
    final d = t.description.trim();
    final text = d.isNotEmpty ? d : categoryLabel(_categoryOf(home, t));
    return text.length > 40 ? text.substring(0, 40) : text;
  }

  return WidgetRecentData(
    rows: [
      for (final t in home.latest.take(maxRecentRows))
        WidgetRecentRow(
          title: title(t),
          category: t.type == 'transfer'
              ? 'Moved'
              : categoryLabel(_categoryOf(home, t)),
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

/// The name of a transaction's category ("" for a transfer or an unknown id).
String _categoryOf(HomeData home, LedgerTransaction t) => categoryNameOf(home.categories, t.categoryId);

String _recentKey(WidgetRecentData d) => [
  d.currencyCode,
  d.currencyExponent,
  d.updatedAtMillis,
  d.hidden,
  for (final r in d.rows)
    '${r.title}\u0001${r.category}\u0001${r.dayKey}\u0001${r.amountMinor}\u0001${r.kind}',
].join('\u0002');

/// Keeps the widget in step with the app: writes the numbers when Home data comes from the server, rewrites the
/// privacy flag the moment Hide balance changes, and deletes everything when the phone is
/// disconnected. Native does the drawing; nothing here waits on it.
class WidgetSync {
  WidgetSync(this._ref);
  final Ref _ref;
  WidgetRecentData? _lastRecent;
  WidgetTodayData? _lastToday;

  WidgetNative get _native => _ref.read(widgetNativeProvider);

  bool get _hidden =>
      _ref.read(balanceHiddenProvider) || _ref.read(hideBalanceOnOpenProvider);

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
    _sendRecent(home, fetched);
    _sendToday(home, fetched);
  }

  void _sendRecent(HomeData home, DateTime fetched) {
    final data = buildRecentData(
      home,
      fetchedAt: fetched,
      currency: baseCurrencyCode,
      hidden: _hidden,
    );
    final last = _lastRecent;
    if (last != null && _recentKey(last) == _recentKey(data)) return;
    _lastRecent = data;
    _run(() => _native.updateRecent(data));
  }

  void _sendToday(HomeData home, DateTime fetched) {
    final data = buildTodayData(
      home.overview,
      fetchedAt: fetched,
      currency: baseCurrencyCode,
      hidden: _hidden,
    );
    final last = _lastToday;
    if (last != null && todayKey(last) == todayKey(data)) return;
    _lastToday = data;
    _run(() => _native.updateToday(data));
  }

  bool? _lastHidden;

  /// Sends only the flags, when they changed.
  void sendFlags() {
    if (!_ref.read(sessionProvider)) return;
    final hidden = _hidden;
    if (hidden == _lastHidden) return;
    _lastHidden = hidden;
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
    final today = _lastToday;
    if (today != null) _lastToday = withHidden(today, hidden);
    _run(() => _native.setFlags(hidden: hidden));
  }

  /// Disconnect: no widget outlives the account (native clears all of them), and an action waiting from one is dropped.
  void clear() {
    _ref.read(widgetLaunchProvider.notifier).consume();
    _lastRecent = null;
    _lastToday = null;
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
  static const launchActions = {
    'add',
    'income',
    'transfer',
    'activity',
    'budgets',
  };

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
    if (!state ||
        since == null ||
        (now ?? DateTime.now()).difference(since) <= maxAge) {
      return false;
    }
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

final widgetLaunchProvider = NotifierProvider<WidgetLaunchPending, bool>(
  WidgetLaunchPending.new,
);

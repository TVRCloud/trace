import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accounts.dart';
import '../accounts_trend.dart';
import '../budgets.dart';
import '../categories.dart';
import '../credit_cards.dart';
import '../currencies.dart';
import '../home.dart';
import '../notifications.dart';
import '../plan.dart';
import '../providers.dart';
import '../recurring.dart';
import '../review.dart';
import '../weekly_review.dart';

/// What changed, in the words the app uses when it asks for a refresh.
abstract final class Resource {
  static const transactions = 'transactions';
  static const accounts = 'accounts';
  static const budgets = 'budgets';
  static const captures = 'captures';
  static const categories = 'categories';
  static const settings = 'settings';
  static const recurring = 'recurring';
  static const notifications = 'notifications';
  static const plan = 'plan';

  /// What a resume or a full refresh covers.
  static const all = {
    transactions,
    accounts,
    budgets,
    captures,
    categories,
    settings,
    recurring,
    notifications,
    plan,
  };
}

/// Bumped by every refresh round that moved money or names. Providers that live in a feature (so core may not import
/// them), such as Trends, watch it and read again while they are open.
class DataVersion extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final dataVersionProvider = NotifierProvider<DataVersion, int>(DataVersion.new);

/// Turns "this changed" into refreshes of what the app shows. Trace has no change stream, so the app asks for this
/// itself: after a delivered capture, when it returns to the foreground and after its own writes.
///
/// Two ways in. [request] is for bursts (captures, resume, a pending list flush): every call restarts a short timer and
/// one refresh per affected provider runs when it fires. [afterWrite] is for the app's own saves: it runs at once and
/// completes when the refreshes have finished, so a screen can keep its button busy until the data is new. A refresh
/// keeps the old data on screen (no skeletons). A provider nobody has opened loads fresh on first use anyway.
class RealtimeDispatcher {
  RealtimeDispatcher(this._ref, {this.debounce = const Duration(milliseconds: 600)}) {
    _ref.onDispose(() {
      _disposed = true;
      _timer?.cancel();
    });
  }

  final Ref _ref;
  final Duration debounce;
  Timer? _timer;
  bool _disposed = false;
  bool _full = false;
  final Set<String> _pending = {};

  /// How many times each resource was asked for (tests read this).
  final Map<String, int> seen = {};

  /// How many refresh rounds actually ran (tests read this).
  int rounds = 0;

  /// Ask for a refresh of what depends on [resources]; null means everything.
  void request(Iterable<String>? resources, {Duration? delay}) {
    if (_disposed) return;
    if (resources == null) {
      _full = true;
    } else {
      for (final r in resources) {
        seen[r] = (seen[r] ?? 0) + 1;
        _pending.add(r);
      }
      if (_pending.isEmpty && !_full) return;
    }
    _timer?.cancel();
    _timer = Timer(delay ?? debounce, () => _flush());
  }

  void requestFull({Duration? delay}) => request(null, delay: delay);

  /// The app's own write is done: refresh everything that shows [resources] now (no debounce; a waiting debounced
  /// request is merged in and its timer dropped) and complete when the refreshes have finished. Never throws: a
  /// refresh that fails leaves the screen's data and its stale line.
  Future<void> afterWrite(Iterable<String> resources) {
    if (_disposed) return Future.value();
    for (final r in resources) {
      seen[r] = (seen[r] ?? 0) + 1;
      _pending.add(r);
    }
    _timer?.cancel();
    _timer = null;
    return _flush(markStale: true);
  }

  /// [markStale]: only rounds that follow the app's own write say "may be old" on a failed Activity refresh; a resume
  /// or a delivered capture offline stays quiet.
  Future<void> _flush({bool markStale = false}) async {
    if (_disposed) return;
    final full = _full;
    final r = full ? Resource.all : {..._pending};
    _full = false;
    _pending.clear();
    if (r.isEmpty) return;
    final spending = r.contains(Resource.transactions) || r.contains(Resource.captures);
    final accounts = spending || r.contains(Resource.accounts);
    final categories = r.contains(Resource.categories);
    final settings = r.contains(Resource.settings);
    final recurring = spending || r.contains(Resource.recurring);
    final budgets = spending || categories || settings || r.contains(Resource.budgets);
    final plan = accounts || budgets || recurring || r.contains(Resource.plan);
    final notifications = r.contains(Resource.notifications);
    rounds++;
    try {
      final jobs = <Future<void>>[];
      void wait(Future<Object?> f) => jobs.add(f.then<void>((_) {}).catchError((_) {}));

      // Names and the time zone first: the fetches below read them.
      if (categories && _ref.read(categoriesProvider.exists)) {
        _ref.invalidate(categoriesProvider);
        wait(_ref.read(categoriesProvider.future));
      }
      // Settings are read again only by a full refresh (resume: a change made on the web). After the app's own save
      // the controller already holds the server's answer, and reading it again could only bring an older one.
      if (full && _ref.read(settingsProvider.exists)) {
        _ref.invalidate(settingsProvider);
        wait(_ref.read(settingsProvider.future));
      }
      if (spending) {
        _ref.invalidate(reviewInboxProvider);
        _ref.invalidate(reviewCountsProvider);
        if (_ref.read(reviewInboxProvider.exists)) wait(_ref.read(reviewInboxProvider.future));
      }
      if (accounts) {
        // One shared accounts fetch feeds Home, the pickers and the Accounts manager: forget its kept answer first.
        if (_ref.read(accountsLoaderProvider.exists)) _ref.read(accountsLoaderProvider).clear();
        _ref.invalidate(accountsProvider);
        _ref.invalidate(managedAccountsProvider);
        _ref.invalidate(creditSummaryProvider);
        _ref.invalidate(accountsTrendProvider);
      }
      if (budgets) _ref.invalidate(budgetsProvider);
      // The money plan reads transactions, accounts (savings), budgets and recurring bills (ADR 0036).
      if (plan) _ref.invalidate(planProvider);
      if (spending || categories || settings) _ref.invalidate(weeklyReviewProvider);
      if (recurring || categories) _ref.invalidate(recurringProvider);
      if (notifications) _ref.invalidate(notificationsProvider);
      if (spending || accounts || categories || settings) _ref.read(dataVersionProvider.notifier).bump();
      // Home carries the overview, the bell dot, the accounts and the category names.
      if (_ref.read(homeProvider.exists)) wait(_ref.read(homeProvider.notifier).refresh());
      if ((spending || categories) && _ref.read(activityFeedProvider.exists)) {
        final s = _ref.read(activityFeedProvider);
        if (s.items.isNotEmpty || !s.loading) wait(_ref.read(activityFeedProvider.notifier).refresh(quiet: true, markStale: markStale));
      }
      await Future.wait(jobs);
    } catch (_) {
      // Refresh is best effort; screens keep their data.
    }
  }
}

final realtimeDispatcherProvider = Provider<RealtimeDispatcher>((ref) => RealtimeDispatcher(ref));

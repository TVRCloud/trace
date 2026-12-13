import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accounts.dart';
import '../budgets.dart';
import '../credit_cards.dart';
import '../home.dart';
import '../plan.dart';
import '../providers.dart';
import '../recurring.dart';
import '../weekly_review.dart';

/// What changed, in the words the app uses when it asks for a refresh.
abstract final class Resource {
  static const transactions = 'transactions';
  static const accounts = 'accounts';
  static const budgets = 'budgets';
  static const captures = 'captures';
  static const all = {transactions, accounts, budgets, captures};
}

/// Turns "this changed" into refreshes of what the app shows. Trace has no change stream, so the app asks for this
/// itself: after a delivered capture, when it returns to the foreground and after its own writes. Bursts are
/// coalesced (every request restarts a short timer; one refresh per affected provider runs when it fires), and a
/// refresh keeps the old data on screen (no skeletons). A provider nobody has opened loads fresh on first use anyway.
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
    _timer = Timer(delay ?? debounce, _flush);
  }

  void requestFull({Duration? delay}) => request(null, delay: delay);

  Future<void> _flush() async {
    if (_disposed) return;
    final full = _full;
    final r = full ? Resource.all : {..._pending};
    _full = false;
    _pending.clear();
    final spending = full || r.contains(Resource.transactions) || r.contains(Resource.captures);
    final accounts = spending || r.contains(Resource.accounts);
    final budgets = spending || r.contains(Resource.budgets);
    if (!(spending || accounts || budgets)) return;
    rounds++;
    try {
      if (spending) _ref.invalidate(reviewInboxProvider);
      if (accounts) {
        // One shared accounts fetch feeds Home, the pickers and the Accounts manager: forget its kept answer first.
        if (_ref.read(accountsLoaderProvider.exists)) _ref.read(accountsLoaderProvider).clear();
        _ref.invalidate(accountsProvider);
        _ref.invalidate(managedAccountsProvider);
        _ref.invalidate(creditSummaryProvider);
      }
      if (budgets) _ref.invalidate(budgetsProvider);
      // The money plan reads transactions, accounts (savings) and budgets (ADR 0036).
      if (budgets || accounts) _ref.invalidate(planProvider);
      if (spending) _ref.invalidate(weeklyReviewProvider);
      if (spending) _ref.invalidate(recurringProvider);
      final jobs = <Future<void>>[];
      if (accounts && _ref.read(homeProvider.exists)) jobs.add(_ref.read(homeProvider.notifier).refresh());
      if (spending && _ref.read(activityFeedProvider.exists)) {
        final s = _ref.read(activityFeedProvider);
        if (s.items.isNotEmpty || !s.loading) jobs.add(_ref.read(activityFeedProvider.notifier).refresh(quiet: true));
      }
      await Future.wait(jobs.map((j) => j.catchError((_) {})));
    } catch (_) {
      // Refresh is best effort; screens keep their data.
    }
  }
}

final realtimeDispatcherProvider = Provider<RealtimeDispatcher>((ref) => RealtimeDispatcher(ref));

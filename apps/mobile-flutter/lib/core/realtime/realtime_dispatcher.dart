import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accounts.dart';
import '../anomalies.dart';
import '../bank_sync.dart';
import '../analytics.dart';
import '../bills.dart';
import '../weekly_review.dart';
import '../budgets.dart';
import '../cash.dart';
import '../api/envelopes_api.dart' show monthKey;
import '../envelopes.dart';
import '../forecast.dart';
import '../tax.dart';
import '../credit_cards.dart';
import '../rewards.dart';
import '../goals.dart';
import '../holdings.dart';
import '../home.dart';
import '../notifications.dart';
import '../refunds.dart';
import '../loans.dart';
import '../net_worth.dart';
import '../providers.dart';
import '../recurring.dart';
import '../sinking_funds.dart';
import '../subscriptions.dart';

/// Resource names the server sends in `data-changed` and `/changes`.
abstract final class Resource {
  static const transactions = 'transactions';
  static const accounts = 'accounts';
  static const budgets = 'budgets';
  static const envelopes = 'envelopes';
  static const goals = 'goals';
  static const loans = 'loans';
  static const statements = 'statements';
  static const repayments = 'repayments';
  static const notifications = 'notifications';
  static const subscriptions = 'subscriptions';
  static const sinkingFunds = 'sinkingFunds';
  static const netWorth = 'netWorth';
  static const holdings = 'holdings';
  static const captures = 'captures';
  static const anomalies = 'anomalies';
  static const aa = 'aa';
  static const all = {
    transactions,
    accounts,
    budgets,
    envelopes,
    goals,
    loans,
    statements,
    repayments,
    notifications,
    subscriptions,
    sinkingFunds,
    netWorth,
    holdings,
    captures,
    anomalies,
    aa,
  };
}

/// Turns "this resource changed" into refreshes of what the app shows.
/// Bursts are coalesced: every request restarts a short timer and one
/// refresh per affected provider runs when it fires. Refreshes keep the old
/// data on screen (no skeletons).
class RealtimeDispatcher {
  RealtimeDispatcher(
    this._ref, {
    this.debounce = const Duration(milliseconds: 600),
  }) {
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

  /// How many events were seen per resource (including ones that need no
  /// refresh); for diagnostics and tests.
  final Map<String, int> seen = {};

  /// Number of refresh rounds actually run.
  int rounds = 0;

  /// Ask for a refresh covering [resources] (a full refresh when null).
  /// [delay] overrides the debounce window for this request.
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
    final resources = {..._pending};
    _full = false;
    _pending.clear();
    final r = full ? Resource.all : resources;
    final home =
        full ||
        r.contains(Resource.transactions) ||
        r.contains(Resource.accounts) ||
        r.contains(Resource.captures);
    final feed = full || r.contains(Resource.transactions);
    final inbox =
        full ||
        r.contains(Resource.transactions) ||
        r.contains(Resource.captures);
    final accounts =
        full ||
        r.contains(Resource.transactions) ||
        r.contains(Resource.accounts);
    // Budgets move with spending too, so a new transaction refreshes them.
    final budgets =
        full ||
        r.contains(Resource.budgets) ||
        r.contains(Resource.transactions);
    // Envelope plans move with their own event and with spending; only for the month somebody has open.
    final envelopePlans =
        (full || r.contains(Resource.envelopes) || r.contains(Resource.transactions)) &&
        _ref.exists(envelopesProvider(monthKey(_ref.read(envelopesMonthProvider))));
    // Only a goals list somebody has opened; it loads fresh on first use anyway.
    final goals =
        (full || r.contains(Resource.goals)) && _ref.exists(goalsProvider);
    // The Alerts bell reads the inbox count, which the app keeps loaded while signed in.
    final notifications =
        (full || r.contains(Resource.notifications)) &&
        _ref.exists(notificationsProvider);
    // Card dues move with spending, accounts and statements. Only for a cards
    // screen somebody has opened; it loads fresh on first use anyway.
    final cards =
        (full ||
            r.contains(Resource.transactions) ||
            r.contains(Resource.accounts) ||
            r.contains(Resource.statements)) &&
        _ref.exists(creditSummaryProvider);
    // Same for loans; a payment changes the loan's remaining amount too.
    final loans =
        (full ||
            r.contains(Resource.loans) ||
            r.contains(Resource.repayments)) &&
        _ref.exists(loansProvider);
    // A series is rows on the transactions collection.
    final recurring =
        (full || r.contains(Resource.transactions)) &&
        _ref.exists(recurringListProvider);
    // The server finds subscriptions again from expense history on every read.
    final subs =
        (full ||
            r.contains(Resource.transactions) ||
            r.contains(Resource.subscriptions)) &&
        _ref.exists(subscriptionsProvider);
    // Bills are read from recurring payments, loans and card statements.
    final bills =
        (full ||
            r.contains(Resource.transactions) ||
            r.contains(Resource.loans) ||
            r.contains(Resource.repayments) ||
            r.contains(Resource.accounts) ||
            r.contains(Resource.statements)) &&
        _ref.exists(billsProvider);
    // A cash spend or an ATM withdrawal moves the balance; an account change can too.
    final cash =
        (full || r.contains(Resource.transactions) || r.contains(Resource.accounts)) && _ref.exists(cashProvider);
    // The forecast reads balances, recurring payments, card dues, loans and
    // subscriptions; only for a forecast somebody has opened.
    final forecast =
        (full ||
            r.contains(Resource.transactions) ||
            r.contains(Resource.accounts) ||
            r.contains(Resource.loans) ||
            r.contains(Resource.repayments) ||
            r.contains(Resource.statements) ||
            r.contains(Resource.subscriptions)) &&
        [for (final d in forecastWindows) _ref.exists(forecastProvider(d))].contains(true);
    // Net worth is built from balances, loans and the manual assets.
    final worth =
        (full ||
            r.contains(Resource.transactions) ||
            r.contains(Resource.accounts) ||
            r.contains(Resource.loans) ||
            r.contains(Resource.repayments) ||
            r.contains(Resource.holdings) ||
            r.contains(Resource.netWorth)) &&
        _ref.exists(netWorthProvider);
    // The manual assets list only changes on the netWorth event.
    final assets = r.contains(Resource.netWorth) && _ref.exists(manualAssetsProvider);
    // Holdings change with their own event; only for a list somebody has opened.
    final holdings = (full || r.contains(Resource.holdings)) && _ref.exists(holdingsProvider);
    // A refund match is a field on a transaction; only for the list somebody
    // has opened.
    final refunds =
        (full || r.contains(Resource.transactions)) &&
        _ref.exists(refundSuggestionsProvider);
    // Funds change with their own event; the savings rate moves with spending.
    // Only for screens somebody has opened.
    final funds =
        (full || r.contains(Resource.sinkingFunds)) &&
        _ref.exists(sinkingFundsProvider);
    final rate =
        (full ||
            r.contains(Resource.transactions) ||
            r.contains(Resource.sinkingFunds)) &&
        _ref.exists(savingsRateProvider);
    // The tax year is read from income and spending (and from which categories count); only while the Tax screen is
    // open. The Plan tile's copy is not reloaded on events: it is refreshed by opening the screen or pulling to refresh.
    final tax = (full || r.contains(Resource.transactions)) && _ref.exists(taxYearProvider);
    // Unusual-spending alerts: the inbox and the Plan tile's count, only while one of them is alive.
    final anomalies =
        (full || r.contains(Resource.anomalies)) &&
        (_ref.exists(anomaliesProvider) || _ref.exists(anomalyOpenCountProvider));
    // Bank links change on the server (a status read, an hourly sync); only for a Bank sync screen somebody has opened.
    final bank = (full || r.contains(Resource.aa)) && _ref.exists(bankSyncProvider);
    if (!(home ||
        feed ||
        inbox ||
        accounts ||
        budgets ||
        envelopePlans ||
        goals ||
        notifications ||
        cards ||
        loans ||
        recurring ||
        subs ||
        bills ||
        cash ||
        forecast ||
        refunds ||
        funds ||
        rate ||
        worth ||
        tax ||
        anomalies ||
        holdings ||
        bank ||
        assets)) {
      return; // no open screen needs a refresh
    }
    rounds++;
    try {
      if (inbox) _ref.invalidate(reviewInboxProvider);
      if (accounts) {
        _ref.invalidate(accountsProvider);
        _ref.invalidate(managedAccountsProvider);
      }
      if (budgets) _ref.invalidate(budgetsProvider);
      if (envelopePlans) _ref.invalidate(envelopesProvider);
      // Spending moved, so the analytics numbers did too.
      if (full || r.contains(Resource.transactions)) {
        _ref.invalidate(analyticsProvider);
        _ref.invalidate(merchantsProvider);
        // The weekly review is read from the same spending.
        _ref.invalidate(weeklyReviewProvider);
      }
      if (goals) _ref.invalidate(goalsProvider);
      if (notifications) _ref.invalidate(notificationsProvider);
      if (cards) {
        _ref.invalidate(creditSummaryProvider);
        _ref.invalidate(cardStatementsProvider);
        // A rewards rule is a field of the account and the estimate follows
        // spending, so both ride on the same refresh.
        _ref.invalidate(cardRewardsProvider);
        _ref.invalidate(rewardsOverviewProvider);
      }
      if (loans) {
        _ref.invalidate(loansProvider);
        _ref.invalidate(loanRepaymentsProvider);
      }
      if (recurring) {
        _ref.invalidate(recurringListProvider);
        _ref.invalidate(recurringDetailProvider);
      }
      if (subs) _ref.invalidate(subscriptionsProvider);
      if (bills) _ref.invalidate(billsProvider);
      if (cash) _ref.invalidate(cashProvider);
      if (forecast) _ref.invalidate(forecastProvider);
      if (worth) _ref.invalidate(netWorthProvider);
      if (assets) _ref.invalidate(manualAssetsProvider);
      if (holdings) {
        _ref.invalidate(holdingsProvider);
        _ref.invalidate(holdingDetailProvider);
      }
      if (refunds) _ref.invalidate(refundSuggestionsProvider);
      if (funds) _ref.invalidate(sinkingFundsProvider);
      if (rate) _ref.invalidate(savingsRateProvider);
      if (tax) _ref.invalidate(taxSummaryProvider);
      if (anomalies) {
        // `refresh`, not invalidate: an answer still on its way must survive the reload.
        if (_ref.exists(anomaliesProvider)) unawaited(_ref.read(anomaliesProvider.notifier).refresh().catchError((_) {}));
        _ref.invalidate(anomalyOpenCountProvider);
      }
      if (bank) _ref.invalidate(bankSyncProvider);
      final jobs = <Future<void>>[];
      // A provider nobody has opened yet loads fresh on first use anyway.
      if (home && _ref.exists(homeProvider)) {
        jobs.add(_ref.read(homeProvider.notifier).refresh());
      }
      if (feed && _ref.exists(activityFeedProvider)) {
        final s = _ref.read(activityFeedProvider);
        if (s.items.isNotEmpty || !s.loading) {
          jobs.add(
            _ref.read(activityFeedProvider.notifier).refresh(quiet: true),
          );
        }
      }
      await Future.wait(jobs.map((j) => j.catchError((_) {})));
    } catch (_) {
      // Refresh is best effort; screens keep their data.
    }
  }
}

final realtimeDispatcherProvider = Provider<RealtimeDispatcher>(
  (ref) => RealtimeDispatcher(ref),
);

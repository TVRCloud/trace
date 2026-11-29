import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/accounts.dart';
import '../core/analytics.dart';
import '../core/anomalies.dart';
import '../core/bank_sync.dart';
import '../core/bills.dart';
import '../core/budgets.dart';
import '../core/cash.dart';
import '../core/credit_cards.dart';
import '../core/currencies.dart';
import '../core/envelopes.dart';
import '../core/forecast.dart';
import '../core/goals.dart';
import '../core/holdings.dart';
import '../core/home.dart';
import '../core/household.dart';
import '../core/loans.dart';
import '../core/net_worth.dart';
import '../core/notifications.dart';
import '../core/prefs.dart';
import '../core/providers.dart';
import '../core/recurring.dart';
import '../core/refunds.dart';
import '../core/rewards.dart';
import '../core/rules.dart';
import '../core/sinking_funds.dart';
import '../core/streak.dart';
import '../core/spend_trend.dart';
import '../core/subscriptions.dart';
import '../core/tax.dart';
import '../core/txn_extras.dart';
import '../core/weekly_review.dart';
import '../core/widget_sync.dart';
import '../features/activity/ledger_detail_sheet.dart' show ledgerProvenanceProvider, ledgerSplitsProvider;

/// Drops everything the app holds in memory about the account it was signed in to, so nothing of the old account
/// shows (or is kept) when the phone is disconnected or a different key replaces the old one. Providers that load
/// from the server load again for the new account on their next use; the ones that keep state (the Activity feed,
/// the Tax screen's opened flag) start over.
///
/// Takes the [ProviderContainer] (`ProviderScope.containerOf(context)`), not a `WidgetRef`: a screen is usually gone
/// before Disconnect is done (the router leaves Settings the moment the session ends), and a `WidgetRef` must not be
/// used after that. Take the container before the first `await`.
///
/// Call it AFTER the session is set to false and the cached key header and API client are dropped, so that nothing
/// reloading asks the server with the old key. The remembered base currency is forgotten here too, then its table is
/// dropped (a fetch still in flight cannot write the old base back: see `forgetBaseCurrency`). Search history, the
/// decoded images in memory and the capture status are dropped as well.
///
/// Add a provider here whenever one is added that holds account data and is not rebuilt by `reviewApiProvider`
/// (a notifier that reads the client once, or keeps its own state).
void resetAccountData(ProviderContainer ref) {
  // Home and what hangs off it.
  ref.invalidate(homeProvider);
  ref.invalidate(homeStaleProvider);
  ref.invalidate(homeUpdatedProvider);
  ref.invalidate(streakProvider);
  ref.invalidate(spendTrendProvider);
  // Lists and feeds.
  ref.invalidate(accountsProvider);
  ref.invalidate(managedAccountsProvider);
  ref.invalidate(reviewInboxProvider);
  ref.invalidate(activityFeedProvider);
  ref.invalidate(notificationsProvider);
  // Money.
  ref.invalidate(budgetsProvider);
  ref.invalidate(envelopesProvider);
  ref.invalidate(envelopesMonthProvider);
  ref.invalidate(moveKeysProvider);
  ref.invalidate(uncertainCopiesProvider);
  ref.invalidate(goalsProvider);
  ref.invalidate(loansProvider);
  ref.invalidate(loanRepaymentsProvider);
  ref.invalidate(cashProvider);
  ref.invalidate(sinkingFundsProvider);
  ref.invalidate(savingsRateProvider);
  ref.invalidate(netWorthProvider);
  ref.invalidate(manualAssetsProvider);
  ref.invalidate(holdingsProvider);
  ref.invalidate(holdingDetailProvider);
  ref.invalidate(creditSummaryProvider);
  ref.invalidate(cardStatementsProvider);
  ref.invalidate(cardRewardsProvider);
  ref.invalidate(rewardsOverviewProvider);
  ref.invalidate(recurringListProvider);
  ref.invalidate(recurringDetailProvider);
  ref.invalidate(subscriptionsProvider);
  ref.invalidate(billsProvider);
  ref.invalidate(refundSuggestionsProvider);
  ref.invalidate(rulesProvider);
  ref.invalidate(bankSyncProvider);
  // Households: what you share, what is shared with you, and the invite code held in memory.
  ref.invalidate(householdProvider);
  ref.invalidate(shareCodeProvider);
  ref.invalidate(actionKeysProvider);
  ref.invalidate(sharedAccountsProvider);
  ref.invalidate(sharedSummaryProvider);
  ref.invalidate(sharedBudgetsProvider);
  ref.invalidate(sharedLedgerProvider);
  // Insight screens.
  ref.invalidate(analyticsProvider);
  ref.invalidate(merchantsProvider);
  ref.invalidate(forecastProvider);
  ref.invalidate(weeklyReviewProvider);
  ref.invalidate(taxSummaryProvider);
  ref.invalidate(taxOpenedProvider);
  // Unusual-spending alerts and their settings.
  ref.invalidate(anomaliesProvider);
  ref.invalidate(anomalyOpenCountProvider);
  ref.invalidate(anomalySettingsProvider);
  // Transaction details: provenance, receipt photos, tag suggestions, split lines.
  ref.invalidate(ledgerProvenanceProvider);
  ref.invalidate(ledgerSplitsProvider);
  ref.invalidate(receiptImageProvider);
  ref.invalidate(transactionReceiptsProvider);
  ref.invalidate(tagSuggestionsProvider);
  // What the device itself keeps about the connection and the capture log.
  ref.invalidate(credentialStatusProvider);
  ref.invalidate(captureStatusProvider);
  ref.invalidate(outboxLogProvider);
  ref.read(outboxTickProvider.notifier).bump();
  // The home screen widget shows nothing of the old account: its stored numbers go (the widget says "Not connected").
  // Through WidgetSync so what it remembers having sent is forgotten too (the next connect writes again).
  try {
    ref.read(widgetSyncProvider).clear();
  } on Object {
    // No native side (a plain unit test): nothing is stored.
  }
  // Typed searches of the old account.
  ref.read(searchHistoryProvider.notifier).clear();
  // Receipt photos are decoded in the image cache as well as held as bytes.
  try {
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  } on Object {
    // No binding (a plain unit test): nothing is decoded.
  }
  // The base currency: forgotten first, then its table dropped.
  forgetBaseCurrency(ref.read(prefsProvider));
  ref.invalidate(currenciesProvider);
}

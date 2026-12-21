import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/review_pending.dart';
import '../core/budgets.dart';
import '../core/credit_cards.dart';
import '../core/currencies.dart';
import '../core/home.dart';
import '../core/notifications.dart';
import '../core/plan.dart';
import '../core/prefs.dart';
import '../core/providers.dart';
import '../core/review.dart';
import '../core/spend_trend.dart';
import '../core/categories.dart';
import '../core/widget_sync.dart';
import '../features/home/needs_you.dart' show needsYouRowsProvider;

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
  ref.invalidate(spendTrendProvider);
  // The rows Needs you showed (its remembered height) belong to the old account too.
  ref.read(needsYouRowsProvider.notifier).forget();
  // Lists and feeds.
  ref.invalidate(accountsProvider);
  ref.invalidate(reviewInboxProvider);
  ref.invalidate(reviewPendingProvider);
  ref.invalidate(reviewCountsProvider);
  ref.invalidate(activityFeedProvider);
  ref.invalidate(budgetsProvider);
  ref.invalidate(planProvider);
  ref.invalidate(planMonthProvider);
  ref.invalidate(creditSummaryProvider);
  ref.invalidate(hasUnreadProvider);
  ref.invalidate(notificationsProvider);
  ref.invalidate(notificationSettingsProvider);
  // Categories of the old account.
  ref.invalidate(categoriesProvider);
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
  ref.invalidate(settingsProvider);
}

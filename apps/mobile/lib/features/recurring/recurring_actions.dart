import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/recurring_api.dart';
import '../../core/money.dart';
import '../../core/offline/save_runner.dart';
import '../../core/realtime/realtime_dispatcher.dart';
import '../../core/recurring.dart';
import '../../shared/haptics.dart';

/// Adds the next occurrence of [s] now (`POST /api/recurring/{id}/post`), refreshes what a new transaction changes
/// (accounts, Home, Activity) and the series list, and says what happened in a snackbar. Safe to call with a
/// context that is about to go away: everything it needs is read before the first await.
Future<void> addSeriesNow(
  BuildContext context,
  RecurringSeries s, {
  required String title,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final messenger = ScaffoldMessenger.of(context);
  // Through the shared save helper: a weak connection is retried. The due date being added goes with every try
  // (X-Occurrence), so a repeat of it can never add the next occurrence too; the server answers the transaction already
  // added. Every error ends in a plain snackbar, never a stuck row.
  final occurrence = s.nextDue;
  final outcome = await container
      .read(saveRunnerProvider)
      .run(() => container.read(recurringApiProvider).post(s.id, occurrence: occurrence));
  if (outcome case Saved<RecurringPost>(:final value)) {
    final result = value;
    Haptics.success();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            result == null || result.posted
                ? 'Added ${formatPaise(s.amount)} for $title'
                : '$title was already added',
          ),
        ),
      );
    // The message is already up; the row stays busy until the fresh list lands.
    // A new transaction: accounts, Home, Activity, Review, budgets and plan read again with the list.
    await _reloadList(container);
    return;
  }
  Haptics.warn();
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(_failText(outcome))));
  await _reloadList(container, failed: true);
}

/// Reloads the series list and waits for it, so the row's Add and Skip stay busy until the fresh list is on screen
/// (a second tap before that would act on the old due date). A failed reload keeps the old list.
Future<void> _reloadList(ProviderContainer container, {bool failed = false}) async {
  // A write that went through was refreshed by the API client; a failed one may have landed unseen, so ask again.
  final dispatcher = container.read(realtimeDispatcherProvider);
  await (failed ? dispatcher.afterWrite(const [Resource.recurring]) : dispatcher.settled());
  try {
    await container.read(recurringProvider.future);
  } catch (_) {}
}

String _failText(SaveResult<Object?> r) => switch (r) {
  SaveFailed(:final message) => message,
  SaveConflict() => 'This one already moved on. Showing the latest.',
  SaveOffline() => "Couldn't reach the server. Check your connection and try again.",
  _ => 'Something went wrong. Try again.',
};

/// Moves [s] on without adding anything (`POST /api/recurring/{id}/skip`). A skip cannot be undone, so the
/// snackbar only says what happened.
Future<void> skipSeriesOnce(
  BuildContext context,
  RecurringSeries s, {
  required String title,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final messenger = ScaffoldMessenger.of(context);
  // Retried like every other write. The due date being skipped goes with every try (X-Occurrence), so a repeat of it
  // can never move the series on twice.
  final occurrence = s.nextDue;
  final outcome = await container
      .read(saveRunnerProvider)
      .run(() => container.read(recurringApiProvider).skip(s.id, occurrence: occurrence));
  if (outcome is Saved) {
    Haptics.success();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Skipped $title this time')));
  } else {
    Haptics.warn();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(_failText(outcome))));
  }
  // The message is already up; the row stays busy until the fresh list lands.
  await _reloadList(container, failed: outcome is! Saved);
}

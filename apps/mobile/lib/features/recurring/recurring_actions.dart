import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/recurring_api.dart';
import '../../core/money.dart';
import '../../core/offline/save_runner.dart';
import '../../core/recurring.dart';
import '../../shared/haptics.dart';
import '../activity/add_transaction_sheet.dart' show refreshLedger;

/// The words a series goes by: payee, else note, else [fallback] (the category name or "Transfer").
String seriesTitle(RecurringSeries s, String fallback) => s.label ?? fallback;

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
  // Through the shared save helper: a weak connection is retried (the server adds the occurrence once), and every
  // error ends in a plain snackbar, never a stuck row.
  final outcome = await container.read(saveRunnerProvider).run(() => container.read(recurringApiProvider).post(s.id));
  if (outcome case Saved<RecurringPost>(:final value)) {
    final result = value;
    Haptics.success();
    refreshLedger(container);
    container.invalidate(recurringProvider);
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
    return;
  }
  Haptics.warn();
  container.invalidate(recurringProvider);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(_failText(outcome))));
}

String _failText(SaveResult<Object?> r) => switch (r) {
  SaveFailed(:final message) => message,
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
  // A skip moves the series on each time it lands, so it is never sent twice on its own: no automatic retry, but
  // every error is still caught.
  final outcome = await SaveRunner(delays: const []).run(() => container.read(recurringApiProvider).skip(s.id));
  container.invalidate(recurringProvider);
  if (outcome is Saved) {
    Haptics.success();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Skipped $title this time')));
    return;
  }
  Haptics.warn();
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(_failText(outcome))));
}

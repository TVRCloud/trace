import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_error.dart';
import '../../core/api/recurring_api.dart';
import '../../core/money.dart';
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
  try {
    final result = await container.read(recurringApiProvider).post(s.id);
    Haptics.success();
    refreshLedger(container);
    container.invalidate(recurringProvider);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            result.posted
                ? 'Added ${formatPaise(s.amount)} for $title'
                : '$title was already added',
          ),
        ),
      );
  } on ApiException catch (e) {
    Haptics.warn();
    container.invalidate(recurringProvider);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(e.plainMessage)));
  }
}

/// Moves [s] on without adding anything (`POST /api/recurring/{id}/skip`). A skip cannot be undone, so the
/// snackbar only says what happened.
Future<void> skipSeriesOnce(
  BuildContext context,
  RecurringSeries s, {
  required String title,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final messenger = ScaffoldMessenger.of(context);
  try {
    await container.read(recurringApiProvider).skip(s.id);
    Haptics.success();
    container.invalidate(recurringProvider);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Skipped $title this time')));
  } on ApiException catch (e) {
    Haptics.warn();
    container.invalidate(recurringProvider);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(e.plainMessage)));
  }
}

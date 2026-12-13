import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/accounts.dart';
import '../../core/api/api_error.dart';
import '../../core/api/models.dart';
import '../../core/api/transactions_api.dart';
import '../../core/home.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import 'add_transaction_sheet.dart';

/// What was added, so the caller can say so in a toast. The id lets the toast offer Undo (a delete).
class AddedTransaction {
  const AddedTransaction({required this.id, required this.amount, required this.type, this.toName, this.queued = false});
  final String id;
  final int amount;
  final String type;
  final String? toName;

  /// Kept on the phone to send when the connection is back ("Save when connection is back"): no Undo yet.
  final bool queued;

  bool get isTransfer => type == 'transfer';
}

/// Opens the add form. [kind] opens it on `expense`, `income` or `transfer`;
/// [fromAccountId] preselects the account money leaves (or the account of a
/// debit or credit). Returns what was added, or null when cancelled.
Future<AddedTransaction?> showAddTransaction(
  BuildContext context, {
  String kind = 'expense',
  String? fromAccountId,
  String? toAccountId,
  int? amount,
  String? categoryId,
  String? payee,
  Map<String, Object?>? draft,
}) => showAppSheet<AddedTransaction>(
  context,
  guardDiscard: true,
  builder: (_) => AddTransactionSheet(
    initialKind: kind,
    fromAccountId: fromAccountId,
    toAccountId: toAccountId,
    initialAmount: amount,
    initialCategoryId: categoryId,
    initialPayee: payee,
    draft: draft,
  ),
);

/// Opens the same sheet on an existing transaction to change any field. True when it was saved.
Future<bool?> showEditTransaction(BuildContext context, LedgerTransaction txn, {Map<String, Object?>? draft}) =>
    showAppSheet<bool>(context, guardDiscard: true, builder: (_) => AddTransactionSheet(edit: txn, draft: draft));

/// Reopens a save that waited on this phone and was refused ("Couldn't save, tap to fix") with the values it had.
/// [current] is the row as the server has it now, after "Changed on another device". True when it was saved.
Future<bool> reopenTransactionDraft(
  BuildContext context,
  Map<String, Object?> draft, {
  Map<String, Object?>? current,
}) async {
  final base = current != null ? LedgerTransaction.fromJson(Map<String, dynamic>.from(current)) : null;
  if (base != null) return await showEditTransaction(context, base, draft: draft) ?? false;
  return await showAddTransaction(context, draft: draft) != null;
}

/// The whole add flow for an entry point (Home, Activity, an account): the sheet, then a toast saying what was
/// added. The toast has Undo, which deletes the new row again.
/// [toAccountId] and [amount] fill a transfer in advance (Plan's "Record a transfer"); [categoryId] and [payee] fill
/// an entry in advance too (the receipt's "Add again"). Returns whether something was added (or kept on the phone to
/// send later).
Future<bool> addTransactionFlow(
  BuildContext context, {
  String kind = 'expense',
  String? fromAccountId,
  String? toAccountId,
  int? amount,
  String? categoryId,
  String? payee,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  Haptics.select();
  final added = await showAddTransaction(
    context,
    kind: kind,
    fromAccountId: fromAccountId,
    toAccountId: toAccountId,
    amount: amount,
    categoryId: categoryId,
    payee: payee,
  );
  if (added == null) return false;
  if (added.queued) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text(queuedText)));
    return true;
  }
  final text = added.isTransfer
      ? 'Moved ${formatPaise(added.amount)}${added.toName == null ? '' : ' to ${added.toName}'}'
      : 'Added ${formatPaise(added.amount)}';
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            try {
              await container.read(transactionsApiProvider).delete(added.id);
              Haptics.success();
              refreshLedger(container);
            } on ApiException catch (e) {
              Haptics.warn();
              messenger
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(content: Text(e.plainMessage)));
            }
          },
        ),
      ),
    );
  return true;
}

/// The toast after "Save when connection is back".
const queuedText = "Saved on this phone. It's sent when the connection is back.";

/// Refreshes everything a transaction write changes, for code that has a container, not a widget ref (the Undo on
/// a toast outlives the sheet).
void refreshLedger(ProviderContainer c) {
  c.invalidate(accountsProvider);
  c.invalidate(managedAccountsProvider);
  unawaited(c.read(homeProvider.notifier).refresh());
  if (c.read(activityFeedProvider.exists)) {
    unawaited(c.read(activityFeedProvider.notifier).refresh(quiet: true));
  }
}

/// Refreshes everything a transaction write changes. Doing it here makes the acting screen right at once.
void refreshAfterLedgerWrite(WidgetRef ref) {
  ref.invalidate(accountsProvider);
  ref.invalidate(managedAccountsProvider);
  unawaited(ref.read(homeProvider.notifier).refresh());
  if (ref.read(activityFeedProvider.exists)) {
    unawaited(ref.read(activityFeedProvider.notifier).refresh(quiet: true));
  }
}

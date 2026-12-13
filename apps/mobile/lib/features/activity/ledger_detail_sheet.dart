import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/models.dart';
import '../../core/api/idempotency.dart';
import '../../core/api/transactions_api.dart';
import '../../core/categories.dart';
import '../../core/dates.dart';
import '../../core/home.dart';
import '../../core/institutions.dart';
import '../../core/money.dart';
import '../../core/offline/save_runner.dart';
import '../../core/providers.dart';
import '../../core/receipt_text.dart';
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import '../accounts/account_sheet.dart' show showAccountSheet;
import 'add_transaction_sheet.dart' show addTransactionFlow, refreshAfterLedgerWrite, refreshLedger, showEditTransaction;
import 'ledger_receipt_parts.dart';
import 'ledger_row.dart';

Future<void> showLedgerDetail(BuildContext context, LedgerTransaction txn) =>
    showAppSheet<void>(context, detents: false, builder: (_) => LedgerDetailSheet(txn: txn));

/// Transaction detail, read like a receipt (the web's, in the same order and words): the amount hero, the account(s)
/// the money touched, the lines (category and its month so far, note, where it came from, review, last change,
/// reference) and the actions. Confirm leads while a captured payment waits for review, otherwise Edit; Add again
/// opens New entry filled the same; Delete is quiet and its toast has Undo (restore).
class LedgerDetailSheet extends ConsumerStatefulWidget {
  const LedgerDetailSheet({super.key, required this.txn, this.onClose});
  final LedgerTransaction txn;

  /// Called instead of popping the route, when the details sit in a pane (Activity on a wide window) and not in a sheet.
  final VoidCallback? onClose;

  @override
  ConsumerState<LedgerDetailSheet> createState() => _LedgerDetailSheetState();
}

class _LedgerDetailSheetState extends ConsumerState<LedgerDetailSheet> {
  bool _busy = false;
  String? _error;

  /// Set once Confirm went through, so the sheet shows "Confirmed" without waiting for the list to reload.
  bool _confirmed = false;
  String? _confirmKey;

  LedgerTransaction get txn => widget.txn;

  void _close(NavigatorState nav) => widget.onClose != null ? widget.onClose!() : nav.pop();

  Future<void> _edit() async {
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    Haptics.select();
    final saved = await showEditTransaction(context, txn);
    if (saved != true) return;
    // The row on screen is now out of date: close, the list already refreshed.
    _close(nav);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Saved')));
  }

  Future<void> _delete() async {
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final transfer = txn.type == 'transfer';
    final ok = await confirmDestructive(
      context,
      title: 'Delete this ${transfer ? 'transfer' : 'transaction'}?',
      body:
          'This removes ${ref.read(balanceHiddenProvider) ? hiddenMoney() : formatPaise(txn.amount)} and its effect on the account balance${transfer ? 's' : ''}. You can undo it right after.',
      action: 'Delete',
    );
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Retried on a weak connection; a delete that finds it already gone counts as done (ticket 56).
      await ref.read(saveRunnerProvider).orThrow(() => ref.read(transactionsApiProvider).delete(txn.id), deleting: true);
      Haptics.success();
      if (!mounted) return;
      refreshAfterLedgerWrite(ref);
      _close(nav);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text('Deleted'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () async {
                try {
                  await container.read(transactionsApiProvider).restore(txn.id);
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
    } catch (e) {
      Haptics.warn();
      if (mounted) setState(() => _error = e is ApiException ? e.plainMessage : 'Something went wrong. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final key = _confirmKey ??= newIdempotencyKey();
      await ref.read(saveRunnerProvider).orThrow(() => ref.read(reviewApiProvider).confirm(txn.id, idempotencyKey: key));
      Haptics.success();
      container.invalidate(reviewInboxProvider);
      unawaited(container.read(homeProvider.notifier).refresh());
      if (mounted) {
        refreshAfterLedgerWrite(ref);
        setState(() => _confirmed = true);
      }
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Confirmed')));
    } catch (e) {
      Haptics.warn();
      if (mounted) setState(() => _error = e is ApiException ? e.plainMessage : 'Something went wrong. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addAgain(List<Account> accounts, List<Category> categories) async {
    final nav = Navigator.of(context);
    final preset = duplicatePreset(
      txn,
      accountIds: {for (final a in accounts) a.id},
      categoryIds: {for (final c in categories) if (c.archivedAt == null) c.id},
    );
    final added = await addTransactionFlow(
      context,
      kind: preset.type,
      fromAccountId: preset.accountId,
      toAccountId: preset.toAccountId,
      amount: preset.amount,
      categoryId: preset.categoryId,
      payee: preset.payee,
    );
    if (added && mounted) _close(nav);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final accountsAsync = ref.watch(accountsProvider);
    final accounts = accountsAsync.value;
    final categories = ref.watch(categoriesProvider).value ?? const <Category>[];
    final hidden = ref.watch(balanceHiddenProvider);
    final zone = ref.watch(timeZoneProvider);
    final today = ref.watch(todayProvider);
    // The Overview only if it is already in memory (its month by category): never a request of its own here.
    final overview = ref.exists(homeProvider) ? ref.watch(homeProvider).value?.overview : null;
    final category = categoryById(categories, txn.categoryId);
    final title = ledgerTitle(txn, category: category);
    final transfer = txn.type == 'transfer';
    final bank = accounts?.where((a) => a.id == txn.accountId).firstOrNull;
    final waiting = txn.reviewStatus == 'unreviewed' && !_confirmed;
    final reviewed = txn.reviewStatus != null;
    final categoryContext = categoryMonthText(overview, txn, category?.name, hidden: hidden);
    final note = txn.note;
    final changed = wasEdited(txn) ? momentText(txn.updatedAt, today, zone) : null;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;

    Widget action(Widget child) => large ? SizedBox(width: double.infinity, child: child) : Expanded(child: child);
    ButtonStyle big(ButtonStyle? base) => (base ?? const ButtonStyle()).copyWith(
      minimumSize: const WidgetStatePropertyAll(Size(64, 52)),
    );
    final confirmButton = action(
      FilledButton(
        key: const Key('receiptConfirm'),
        style: big(null),
        onPressed: _busy ? null : _confirm,
        child: _busy
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4))
            : const Text('Confirm'),
      ),
    );
    const editIcon = Icon(LucideIcons.pencil, size: 18);
    final editButton = action(
      waiting
          ? OutlinedButton.icon(
              key: const Key('receiptEdit'),
              style: big(null),
              onPressed: _busy ? null : _edit,
              icon: editIcon,
              label: const Text('Edit'),
            )
          : FilledButton.icon(
              key: const Key('receiptEdit'),
              style: big(null),
              onPressed: _busy ? null : _edit,
              icon: editIcon,
              label: const Text('Edit'),
            ),
    );
    void again() => _addAgain(accounts ?? const [], categories);
    const againIcon = Icon(LucideIcons.copyPlus, size: 18);
    final againOutlined = action(
      OutlinedButton.icon(
        key: const Key('receiptAddAgain'),
        style: big(null),
        onPressed: _busy ? null : again,
        icon: againIcon,
        label: const Text('Add again'),
      ),
    );
    final againQuiet = TextButton.icon(
      key: const Key('receiptAddAgain'),
      style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: c.ink2),
      onPressed: _busy ? null : again,
      icon: againIcon,
      label: const Text('Add again'),
    );
    final deleteButton = TextButton.icon(
      key: const Key('receiptDelete'),
      style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: c.expense),
      onPressed: _busy ? null : _delete,
      icon: const Icon(LucideIcons.trash2, size: 18),
      label: const Text('Delete'),
    );
    Widget buttons(List<Widget> kids) => large
        ? Column(children: [for (final (i, k) in kids.indexed) ...[if (i > 0) const SizedBox(height: AppSpace.s), k]])
        : Row(children: [for (final (i, k) in kids.indexed) ...[if (i > 0) const SizedBox(width: AppSpace.s), k]]);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(
          title: 'Transaction',
          trailing: SheetAction('Done', strong: true, onPressed: () => _close(Navigator.of(context))),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.fromLTRB(
              AppSpace.gutter,
              AppSpace.s,
              AppSpace.gutter,
              AppSpace.l + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              ReceiptHero(
                txn: txn,
                title: title,
                categoryName: category?.name,
                category: category,
                when: whenText(txn.localDate, txn.occurredAt, today, zone),
                hidden: hidden,
              ),
              ReceiptAccounts(
                txn: txn,
                accounts: accounts,
                hidden: hidden,
                onOpen: (a) => showAccountSheet(context, account: a),
              ),
              const SizedBox(height: AppSpace.l),
              ReceiptLines(
                lines: [
                  if (!transfer)
                    ReceiptLine(label: 'Category', text: category?.name ?? 'Other', detail: categoryContext),
                  if (note != null && note.isNotEmpty) ReceiptLine(label: 'Note', text: note),
                  ReceiptLine(label: 'Added', text: sourceText(txn.source, bank: bank == null ? null : institutionById(bank.institution)?.short)),
                  if (reviewed)
                    ReceiptLine(
                      label: 'Review',
                      text: waiting ? reviewWaitingText : reviewConfirmedText,
                      child: Row(
                        children: [
                          Icon(
                            waiting ? LucideIcons.circleDashed : LucideIcons.circleCheck,
                            size: 18,
                            color: waiting ? c.amber : c.income,
                          ),
                          const SizedBox(width: AppSpace.s),
                          Flexible(child: Text(waiting ? reviewWaitingText : reviewConfirmedText, style: t.bodyLarge)),
                        ],
                      ),
                    ),
                  if (changed != null) ReceiptLine(label: 'Last changed', text: changed),
                  ReceiptLine(label: 'Reference', child: ReferenceCopy(id: txn.id)),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpace.m),
                InlineMessage(message: _error!, icon: Icons.error_outline, warn: true),
              ],
              const SizedBox(height: AppSpace.l),
              if (waiting) ...[
                buttons([confirmButton, editButton]),
                const SizedBox(height: AppSpace.xs),
                Wrap(alignment: WrapAlignment.spaceBetween, children: [againQuiet, deleteButton]),
              ] else ...[
                buttons([editButton, againOutlined]),
                const SizedBox(height: AppSpace.xs),
                Align(alignment: Alignment.centerRight, child: deleteButton),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

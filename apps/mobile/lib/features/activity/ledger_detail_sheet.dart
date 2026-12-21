import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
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
import '../../core/offline/connectivity.dart';
import '../../core/offline/save_runner.dart';
import '../../core/providers.dart';
import '../../core/receipt_text.dart';
import '../../shared/haptics.dart';
import '../../shared/menu.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets/messages.dart';
import '../../theme/tokens.dart';
import '../accounts/account_sheet.dart' show showAccountSheet;
import 'add_transaction_flow.dart';
import 'ledger_receipt_parts.dart';
import 'ledger_row.dart';

/// Why Delete and Undo wait: neither is ever queued (the same words as the web).
const deleteOfflineText = 'Connect to the internet to delete it.';
const undoOfflineText = 'Connect to the internet to undo it.';

Future<void> showLedgerDetail(BuildContext context, LedgerTransaction txn) =>
    showAppSheet<void>(context, detents: false, builder: (_) => LedgerDetailSheet(txn: txn));

/// Transaction detail as an Apple-style grouped list (direction B): a small centred hero, then one inset group of
/// rows (Category, Account or From and To, Note, where it came from). Add again and a ••• menu (Edit all details,
/// Copy reference, Delete with Undo) sit top right. Confirm shows only while a captured payment waits for review.
/// A row opens what it shows: the account, or the edit form for category and note.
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

  /// The row as the server has it after Confirm (read when Edit opens): its `updatedAt` is what an edit must send as
  /// its base, and the one the sheet was opened with is older (audit D10).
  LedgerTransaction? _confirmedRow;

  LedgerTransaction get txn => _confirmedRow ?? widget.txn;

  void _close(NavigatorState nav) => widget.onClose != null ? widget.onClose!() : nav.pop();

  Future<void> _edit() async {
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    Haptics.select();
    if (_confirmed && _confirmedRow == null) {
      // Confirm changed the row on the server: edit the latest, or the save would meet a 409.
      try {
        final row = await ref.read(transactionsApiProvider).get(txn.id);
        if (mounted) _confirmedRow = row;
      } on Object {
        // The edit sheet then starts from the row as opened.
      }
      if (!mounted) return;
    }
    final saved = await showEditTransaction(context, txn);
    if (saved != true || !mounted) return;
    // The row on screen is now out of date: close, the list already refreshed.
    _close(nav);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Saved')));
  }

  Future<void> _copyReference() async {
    final messenger = ScaffoldMessenger.of(context);
    Haptics.select();
    await Clipboard.setData(ClipboardData(text: txn.id));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Reference copied')));
  }

  Future<void> _delete() async {
    // A second activation while the first runs would send a second DELETE and pop twice.
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    // A delete is never queued: offline it says why, before doing anything.
    if (ref.read(connectivityProvider)) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text(deleteOfflineText)));
      return;
    }
    final nav = Navigator.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    // No dialog: a delete can be undone, so it happens at once and the snackbar offers Undo (lib/shared/CLAUDE.md).
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Retried on a weak connection; a delete that finds it already gone counts as done (ticket 56).
      await ref.read(saveRunnerProvider).orThrow(() => ref.read(transactionsApiProvider).delete(txn.id), deleting: true);
      Haptics.success();
      if (!mounted) return;
      unawaited(refreshLedger(container));
      _close(nav);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text('Deleted'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () async {
                // Undo is never queued either: offline, say why instead of showing a network error.
                if (container.read(connectivityProvider)) {
                  messenger
                    ..hideCurrentSnackBar()
                    ..showSnackBar(const SnackBar(content: Text(undoOfflineText)));
                  return;
                }
                try {
                  await container.read(transactionsApiProvider).restore(txn.id);
                  Haptics.success();
                  unawaited(refreshLedger(container));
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
      if (mounted) setState(() => _confirmed = true);
      unawaited(refreshLedger(container));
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
    final offline = ref.watch(connectivityProvider);
    final zone = ref.watch(timeZoneProvider);
    final today = ref.watch(todayProvider);
    // The Overview only if it is already in memory (its month by category): never a request of its own here.
    final overview = ref.read(homeProvider.exists) ? ref.watch(homeProvider).value?.overview : null;
    final category = categoryById(categories, txn.categoryId);
    final title = ledgerTitle(txn, category: category);
    final transfer = txn.type == 'transfer';
    final bank = accounts?.where((a) => a.id == txn.accountId).firstOrNull;
    final waiting = txn.reviewStatus == 'unreviewed' && !_confirmed;
    final categoryContext = categoryMonthText(overview, txn, category?.name, hidden: hidden);
    final note = txn.note;
    final hasNote = note != null && note.isNotEmpty;
    final source = sourceRow(txn.source, bank: bank == null ? null : institutionById(bank.institution)?.short);
    final changed = wasEdited(txn) ? momentText(txn.updatedAt, today, zone) : null;
    final loading = accounts == null;
    Account? find(String? id) => accounts?.where((a) => a.id == id).firstOrNull;

    ReceiptRow accountRow(String label, String? id) {
      final a = find(id);
      return ReceiptRow(
        label: label,
        spoken: spokenAccount(a, loading: loading),
        hint: a == null ? null : 'Open account',
        onTap: a == null ? null : () => showAccountSheet(context, account: a),
        child: ReceiptAccountValue(account: a, loading: loading),
      );
    }

    void again() => _addAgain(accounts ?? const [], categories);
    final bar = Row(
      children: [
        // In a sheet and in a pane alike: a pane closes through onClose, a sheet pops.
        IconButton(
          key: const Key('receiptClose'),
          tooltip: 'Close',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: () => _close(Navigator.of(context)),
          icon: const Icon(LucideIcons.x, size: 20),
        ),
        const Spacer(),
        IconButton(
          key: const Key('receiptAddAgain'),
          tooltip: 'Add again',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: _busy ? null : again,
          icon: Icon(LucideIcons.copyPlus, size: 20, color: c.ink2),
        ),
        AppMenuButton(
          key: const Key('receiptMenu'),
          enabled: !_busy,
          semanticLabel: 'Transaction actions',
          items: [
            AppMenuItem(key: const Key('receiptEdit'), icon: LucideIcons.pencil, label: 'Edit all details', onTap: _edit),
            AppMenuItem(
              key: const Key('receiptCopy'),
              icon: LucideIcons.copy,
              label: 'Copy reference ${shortReference(txn.id)}',
              onTap: _copyReference,
            ),
            if (changed != null) AppMenuNote('Changed $changed', key: const Key('receiptChanged')),
            AppMenuItem(
              key: const Key('receiptDelete'),
              icon: LucideIcons.trash2,
              label: 'Delete',
              destructive: true,
              enabled: !offline && !_busy,
              reason: offline ? deleteOfflineText : null,
              onTap: _delete,
            ),
          ],
        ),
      ],
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs), child: bar),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            // The same 48 dp bar and 16 below it as every sheet header.
            padding: EdgeInsets.fromLTRB(
              AppSpace.gutter,
              SheetHeader.gap,
              AppSpace.gutter,
              AppSpace.l + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              ReceiptHero(
                txn: txn,
                title: title,
                category: category,
                when: whenText(txn.localDate, txn.occurredAt, today, zone),
                hidden: hidden,
                waiting: waiting,
              ),
              const SizedBox(height: AppSpace.l),
              ReceiptGroup(
                rows: [
                  if (!transfer)
                    ReceiptRow(
                      label: 'Category',
                      text: category?.name ?? 'Other',
                      onTap: _busy ? null : _edit,
                      hint: 'Edit',
                    ),
                  accountRow(accountLabel(txn.type), txn.accountId),
                  if (transfer) accountRow('To', txn.toAccountId),
                  ReceiptRow(
                    label: 'Note',
                    text: hasNote ? note : 'Add',
                    hint: 'Edit',
                    onTap: _busy ? null : _edit,
                    child: Text(
                      hasNote ? note : 'Add',
                      style: t.bodyLarge?.copyWith(color: hasNote ? null : c.link),
                    ),
                  ),
                  ReceiptRow(label: source.label, text: source.value),
                ],
              ),
              if (categoryContext != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, 0),
                  child: Text(categoryContext, style: t.bodySmall?.copyWith(color: c.ink2)),
                ),
              if (_error != null) ...[
                const SizedBox(height: AppSpace.m),
                InlineMessage(message: _error!, icon: LucideIcons.circleAlert, warn: true),
              ],
              if (waiting) ...[
                const SizedBox(height: AppSpace.gutter),
                FilledButton(
                  key: const Key('receiptConfirm'),
                  style: const ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(64, 52))),
                  onPressed: _busy ? null : _confirm,
                  child: _busy
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4))
                      : const Text('Confirm'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

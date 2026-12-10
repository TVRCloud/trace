import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/offline/save_runner.dart';
import '../../core/api/api_error.dart';
import '../../core/api/models.dart';
import '../../core/api/transactions_api.dart';
import '../../core/categories.dart';
import '../../core/labels.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import '../../shared/motion.dart' show displayMoney;
import 'add_transaction_sheet.dart' show refreshAfterLedgerWrite, refreshLedger, showEditTransaction;
import 'ledger_row.dart';

Future<void> showLedgerDetail(BuildContext context, LedgerTransaction txn) =>
    showAppSheet<void>(context, detents: false, builder: (_) => LedgerDetailSheet(txn: txn));

/// Transaction detail: who, the amount, then the facts as label/value rows, with Edit and Delete (Undo restores).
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
          'This removes ${formatPaise(txn.amount)} and its effect on the account balance${transfer ? 's' : ''}. You can undo it right after.',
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

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final categories = ref.watch(categoriesProvider).value ?? const <Category>[];
    Account? accountOf(String? id) => id == null ? null : accounts.where((a) => a.id == id).firstOrNull;
    final category = categoryById(categories, txn.categoryId);
    final title = ledgerTitle(txn, category: category);
    final transfer = txn.type == 'transfer';
    final credit = txn.type == 'income';
    final when = DateFormat('d MMM y, HH:mm').format(txn.date.toLocal());
    final from = accountOf(txn.accountId);
    final to = accountOf(txn.toAccountId);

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
              Center(
                child: transfer
                    ? CategoryTile.of(null, size: 64, icon: Icons.swap_horiz_rounded)
                    : CategoryTile.of(
                        category,
                        size: 64,
                        icon: credit ? Icons.arrow_downward_rounded : null,
                        color: credit ? c.income : null,
                      ),
              ),
              const SizedBox(height: AppSpace.m),
              Text(
                title,
                style: t.titleMedium,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: AppSpace.xs),
              Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: transfer
                      ? Semantics(
                          label: 'Transfer, ${spokenPaise(txn.amount)}',
                          excludeSemantics: true,
                          child: Text(formatPaise(txn.amount), style: displayMoney(context, size: 44)),
                        )
                      : AmountText(paise: txn.amount, isCredit: credit, counterparty: title, size: 44),
                ),
              ),
              const SizedBox(height: AppSpace.xs),
              Text(
                transfer ? transferPath(from?.name, to?.name) : ledgerStatus(txn.type),
                textAlign: TextAlign.center,
                style: t.bodyMedium,
              ),
              GroupedSection(
                header: 'Details',
                dividerIndent: AppSpace.gutter,
                children: [
                  ListRow(title: transfer ? 'From' : 'Account', value: from?.name ?? '—'),
                  if (transfer) ListRow(title: 'To', value: to?.name ?? '—'),
                  if (!transfer) ListRow(title: 'Category', value: category?.name ?? '—'),
                  if (txn.payee != null && txn.payee!.isNotEmpty) ListRow(title: 'Payee', value: txn.payee),
                  if (txn.note != null && txn.note!.isNotEmpty) ListRow(title: 'Note', value: txn.note),
                  ListRow(title: 'Date', value: when),
                  ListRow(title: 'Source', value: sourceShort(txn.source)),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpace.m),
                InlineMessage(message: _error!, icon: Icons.error_outline, warn: true),
              ],
              GroupedSection(
                dividerIndent: AppSpace.gutter,
                children: [
                  ListRow(title: 'Edit', chevron: true, onTap: _busy ? null : _edit),
                  ListRow(title: 'Delete', destructive: true, onTap: _busy ? null : _delete),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/api/api_error.dart';
import '../../core/api/idempotency.dart';
import '../../core/api/models.dart';
import '../../core/api/transactions_api.dart';
import '../../core/api/txn_extras_api.dart';
import '../../core/category_style.dart';
import '../../core/currencies.dart';
import '../../core/api/transfers_api.dart';
import '../../core/labels.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/txn_extras.dart';
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../shared/motion.dart';
import '../../theme/tokens.dart';
import '../tax/deductible_row.dart';
import 'add_transaction_sheet.dart' show refreshAfterLedgerWrite, showEditTransfer;
import 'edit_transaction_sheet.dart';
import '../txn_extras/receipt_widgets.dart';
import '../txn_extras/split_editor.dart';
import '../txn_extras/tag_widgets.dart';
import 'foreign_amount.dart';
import 'ledger_row.dart';

Future<void> showLedgerDetail(BuildContext context, LedgerTransaction txn) =>
    showAppSheet<void>(context, detents: false, builder: (_) => LedgerDetailSheet(txn: txn));

/// Where a transaction came from (the original bank message), when it was
/// captured. Manual entries have none.
final ledgerProvenanceProvider = FutureProvider.autoDispose.family<Provenance, String>(
  (ref, id) => ref.watch(reviewApiProvider).provenance(id),
);

/// The lines of the split purchase this row belongs to (only asked for a row
/// that has a `splitGroupId`).
final ledgerSplitsProvider = FutureProvider.autoDispose.family<SplitInfo, String>(
  (ref, id) => ref.watch(txnExtrasApiProvider).splits(id),
);

/// Transaction detail: who, the amount, then the facts as label/value rows
/// and the original message, with Edit and Delete.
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

  // One key per sheet: a retry of the same delete is applied once.
  final String _deleteKey = newIdempotencyKey();

  // The person's own tags (link tags stay out of sight); changed here.
  late List<String> _tags = userTags(widget.txn.tags);

  // One key per set of lines or tags, so a retried save is applied once.
  final Map<String, String> _splitKeys = {};
  final Map<String, String> _tagKeys = {};

  LedgerTransaction get txn => widget.txn;

  void _close(NavigatorState nav) => widget.onClose != null ? widget.onClose!() : nav.pop();

  Future<void> _editTags() async {
    final next = await showTagsSheet(
      context,
      _tags,
      save: (tags) async {
        final key = _tagKeys.putIfAbsent(tags.join(','), newIdempotencyKey);
        try {
          await ref.read(transactionsApiProvider).update(txn.id, tags: tags, idempotencyKey: key);
          return null;
        } on ApiException catch (e) {
          return extrasErrorMessage(e, what: 'tags');
        }
      },
    );
    if (next == null || !mounted) return;
    setState(() => _tags = next);
    refreshAfterLedgerWrite(ref);
  }

  Future<void> _editSplit(SplitInfo? current) async {
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final total = current?.total ?? txn.amount;
    final saved = await showSplitEditor(
      context,
      total: total,
      initial: current != null && current.isSplit
          ? current.lines
          : [SplitLine(category: txn.category, amount: txn.amount)],
      save: (lines) async {
        final key = _splitKeys.putIfAbsent(
          lines.map((l) => '${l.category}:${l.amount}:${l.description ?? ''}').join('|'),
          newIdempotencyKey,
        );
        try {
          await ref.read(txnExtrasApiProvider).replaceSplits(txn.id, lines, idempotencyKey: key);
          return null;
        } on ApiException catch (e) {
          return extrasErrorMessage(e, what: 'splits');
        }
      },
    );
    if (saved == null || !mounted) return;
    refreshAfterLedgerWrite(ref);
    // The row on screen is now out of date: close, the list already refreshed.
    _close(nav);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Split saved')));
  }

  Future<void> _edit() async {
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    Haptics.select();
    final saved = txn.type == 'transfer'
        ? await showEditTransfer(context, txn)
        : await showEditTransaction(context, txn);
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
    final transfer = txn.type == 'transfer';
    final ok = await confirmDestructive(
      context,
      title: 'Delete this ${transfer ? 'transfer' : 'transaction'}?',
      body:
          'This removes ${txn.isForeign ? '${foreignText(txn)} (${formatPaise(txn.amount)})' : formatPaise(txn.amount)} and reverses its effect on the account balance${transfer ? 's' : ''}. It cannot be undone.',
      action: 'Delete',
    );
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (transfer) {
        await ref.read(transfersApiProvider).delete(txn.id, idempotencyKey: _deleteKey);
      } else {
        await ref.read(transactionsApiProvider).delete(txn.id, idempotencyKey: _deleteKey);
      }
      Haptics.success();
      if (!mounted) return;
      refreshAfterLedgerWrite(ref);
      _close(nav);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Deleted')));
    } on ApiException catch (e) {
      Haptics.warn();
      if (mounted) setState(() => _error = transfer ? transferErrorMessage(e) : e.userMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Tags, the split lines (for an expense) and the receipts.
  List<Widget> _extras(BuildContext context) {
    final expense = txn.type == 'expense';
    final isSplit = txn.splitGroupId != null;
    final hidden = ref.watch(balanceHiddenProvider);
    String money(int paise) => hidden ? '••••' : formatPaise(paise);
    // Split lines are base-currency amounts: with a base the app cannot hold (yen, dinar) it writes none, the
    // same rule as the add sheet. The server also cannot split a recurring instalment or a foreign-currency spend.
    final table = ref.watch(currenciesProvider).value;
    final baseOk = table?.baseSupported ?? currencyExponent(baseCurrencyCode) == 2;
    final String? noSplit = !baseOk
        ? "Splitting isn't available while your currency (${table?.base ?? baseCurrencyCode}) can't be used for amounts from the app yet."
        : isSplit
        ? null
        : txn.recurringId != null
        ? "A payment in a repeating series can't be split."
        : txn.originalCurrency != null
        ? "A spend in another currency can't be split."
        : null;
    final splits = isSplit ? ref.watch(ledgerSplitsProvider(txn.id)) : null;
    final info = splits?.value;
    return [
      GroupedSection(
        header: 'Tags',
        dividerIndent: AppSpace.gutter,
        children: [
          if (_tags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(AppSpace.gutter),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TagRow(tags: _tags),
              ),
            ),
          ListRow(title: _tags.isEmpty ? 'Add tags' : 'Edit tags', chevron: true, onTap: _busy ? null : _editTags),
        ],
      ),
      if (expense)
        GroupedSection(
          header: 'Split',
          dividerIndent: AppSpace.gutter,
          footer: noSplit ?? (info != null && info.isSplit ? 'Together ${money(info.total)}' : null),
          children: [
            if (isSplit)
              switch (splits!) {
                AsyncData(:final value) when value.isSplit => Column(
                  children: [
                    for (final l in value.lines)
                      ListRow(
                        title: categoryLabel(l.category),
                        subtitle: l.description,
                        value: money(l.amount),
                        leading: CategoryTile(category: l.category, size: AppSizes.tileSm),
                      ),
                  ],
                ),
                AsyncError() => Padding(
                  padding: const EdgeInsets.all(AppSpace.gutter),
                  child: InlineMessage(
                    icon: Icons.cloud_off_outlined,
                    message: "Couldn't load the split.",
                    action: TextButton(
                      onPressed: () => ref.invalidate(ledgerSplitsProvider(txn.id)),
                      child: const Text('Try again'),
                    ),
                  ),
                ),
                AsyncData() => const SizedBox.shrink(),
                _ => const Padding(padding: EdgeInsets.all(AppSpace.gutter), child: Skeleton(height: 56)),
              },
            ListRow(
              title: isSplit ? 'Edit split' : 'Split across categories',
              chevron: noSplit == null,
              onTap: _busy || noSplit != null || (isSplit && info == null) ? null : () => _editSplit(info),
            ),
          ],
        ),
      GroupedSection(
        header: 'Receipts',
        dividerIndent: AppSpace.gutter,
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpace.gutter),
            child: SizedBox(
              width: double.infinity,
              child: ReceiptsSection(transactionId: txn.id),
            ),
          ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    Account? accountOf(String? id) => id == null ? null : accounts.where((a) => a.id == id).firstOrNull;
    final hidden = ref.watch(balanceHiddenProvider);
    final title = ledgerTitle(txn);
    final transfer = txn.type == 'transfer';
    final credit = txn.type == 'income';
    final when = DateFormat('d MMM y, HH:mm').format(txn.date.toLocal());
    final captured = txn.source != 'manual';
    final from = accountOf(txn.account);
    final to = accountOf(txn.transferTo);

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
                    ? const CategoryTile(category: 'transfer', size: 64)
                    : CategoryTile(
                        category: txn.category,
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
                      : (txn.isForeign
                            ? Semantics(
                                label: hidden
                                    ? '${credit ? 'Credit' : 'Debit'}, amount hidden, $title'
                                    : foreignSemantics(txn, isCredit: credit, counterparty: title),
                                excludeSemantics: true,
                                child: Text(
                                  hidden
                                      ? '••••'
                                      : formatSignedMinor(
                                          txn.originalAmount!,
                                          txn.originalCurrency!,
                                          isCredit: credit,
                                          exponent: txn.originalExponent,
                                        ),
                                  style: displayMoney(context, size: 44, color: credit ? c.income : c.expense),
                                ),
                              )
                            : AmountText(paise: txn.amount, isCredit: credit, counterparty: title, size: 44)),
                ),
              ),
              const SizedBox(height: AppSpace.xs),
              Text(
                transfer
                    ? transferPath(from?.name, to?.name)
                    : (txn.isForeign
                          ? '≈ ${hidden ? '••••' : formatPaise(txn.amount)} · ${ledgerStatus(txn.type)}'
                          : ledgerStatus(txn.type)),
                textAlign: TextAlign.center,
                style: t.bodyMedium,
              ),
              GroupedSection(
                header: 'Details',
                dividerIndent: AppSpace.gutter,
                children: [
                  ListRow(title: transfer ? 'From' : 'Account', value: from?.name ?? '—'),
                  if (transfer) ListRow(title: 'To', value: to?.name ?? '—'),
                  if (!transfer) ListRow(title: 'Category', value: txn.category.replaceAll('_', ' ')),
                  if (txn.isForeign && !transfer) ...[
                    ListRow(title: 'Paid in', value: '${txn.originalCurrency} · ${hidden ? '••••' : foreignText(txn)}'),
                    ListRow(title: 'Converted', value: hidden ? '••••' : formatPaise(txn.amount)),
                    if (foreignRateText(txn) != null)
                      ListRow(title: 'Rate', value: foreignRateText(txn), subtitle: foreignRateSource(txn)),
                  ],
                  ListRow(title: 'Date', value: when),
                  ListRow(title: 'Source', value: sourceShort(txn.source)),
                  if (txn.type == 'expense') TaxDeductibleRow(txn: txn),
                ],
              ),
              if (!transfer) ..._extras(context),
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
              if (captured) ...[
                const SizedBox(height: AppSpace.l),
                switch (ref.watch(ledgerProvenanceProvider(txn.id))) {
                  AsyncData(:final value) => RawTextBlock(
                    mask: true,
                    text: value.transaction.sourceCapture?.text ?? value.captures.firstOrNull?.text,
                    label: 'Original message',
                  ),
                  AsyncError() => InlineMessage(
                    icon: Icons.cloud_off_outlined,
                    message: "Couldn't load the original message.",
                    action: TextButton(
                      onPressed: () => ref.invalidate(ledgerProvenanceProvider(txn.id)),
                      child: const Text('Try again'),
                    ),
                  ),
                  _ => const Skeleton(height: 72),
                },
              ],
            ],
          ),
        ),
      ],
    );
  }
}

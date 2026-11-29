import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/idempotency.dart';
import '../../core/api/models.dart';
import '../../core/api/transactions_api.dart';
import '../../core/labels.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/txn_extras.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import '../review/txn_form.dart' show pickTxnDate;
import 'add_transaction_sheet.dart' show refreshAfterLedgerWrite;
import '../txn_extras/tag_widgets.dart';
import 'txn_sheet_parts.dart';

/// Opens the edit form for [txn]. True when it was saved.
Future<bool?> showEditTransaction(BuildContext context, LedgerTransaction txn) =>
    showAppSheet<bool>(context, guardDiscard: true, builder: (_) => EditTransactionSheet(txn: txn));

/// Edit what the server lets a transaction change: merchant, category and
/// date. The amount, type and account are shown but fixed: changing them
/// would need a balance reversal, so the web app has the same rule. The
/// footer says how to change them anyway (delete and add again).
class EditTransactionSheet extends ConsumerStatefulWidget {
  const EditTransactionSheet({super.key, required this.txn});
  final LedgerTransaction txn;

  @override
  ConsumerState<EditTransactionSheet> createState() => _EditTransactionSheetState();
}

class _EditTransactionSheetState extends ConsumerState<EditTransactionSheet> {
  late final TextEditingController _description = TextEditingController(text: widget.txn.description)
    ..addListener(_onChange);
  late final TextEditingController _category = TextEditingController(text: widget.txn.category)..addListener(_onChange);
  late DateTime _date = widget.txn.date.toLocal();
  // Only the person's own tags: the server keeps its link tags by itself.
  late final List<String> _tags0 = userTags(widget.txn.tags);
  late List<String> _tags = [..._tags0];
  SubmitPhase _phase = SubmitPhase.idle;
  String? _error;
  final Map<String, String> _keys = {};

  LedgerTransaction get t => widget.txn;
  bool get _busy => _phase != SubmitPhase.idle;

  @override
  void dispose() {
    _description.dispose();
    _category.dispose();
    super.dispose();
  }

  bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  bool get _descChanged => _description.text.trim() != t.description;
  bool get _catChanged => _category.text.trim().isNotEmpty && _category.text.trim() != t.category;
  bool get _dateChanged => !_sameDay(_date, t.date.toLocal());
  bool get _tagsChanged => _tags.join('\u0000') != _tags0.join('\u0000');
  bool get _changed => _descChanged || _catChanged || _dateChanged || _tagsChanged;
  bool get _canSave => !_busy && _changed && _category.text.trim().isNotEmpty;

  void _onChange() {
    if (!mounted) return;
    SheetDiscardGuard.setDirty(context, _changed);
    setState(() {});
  }

  Future<void> _pickDate() async {
    final d = await pickTxnDate(context, _date);
    if (d != null) {
      _date = d;
      _onChange();
    }
  }

  Future<void> _save() async {
    if (!_canSave) return;
    final sig =
        '${_descChanged ? _description.text.trim() : ''}|${_catChanged ? _category.text.trim() : ''}|${_dateChanged ? _date.toIso8601String() : ''}|${_tagsChanged ? _tags.join(',') : ''}';
    final key = _keys.putIfAbsent(sig, newIdempotencyKey);
    FocusScope.of(context).unfocus();
    setState(() {
      _phase = SubmitPhase.busy;
      _error = null;
    });
    try {
      await ref
          .read(transactionsApiProvider)
          .update(
            t.id,
            description: _descChanged ? _description.text : null,
            category: _catChanged ? _category.text : null,
            date: _dateChanged ? _date : null,
            tags: _tagsChanged ? _tags : null,
            idempotencyKey: key,
          );
      Haptics.success();
      if (!mounted) return;
      refreshAfterLedgerWrite(ref);
      SheetDiscardGuard.setDirty(context, false);
      setState(() => _phase = SubmitPhase.done);
      await Future<void>.delayed(doneHold(context));
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      Haptics.warn();
      if (mounted) {
        setState(() {
          _phase = SubmitPhase.idle;
          _error = e.userMessage;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final c = context.colors;
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final account = accounts.where((a) => a.id == t.account).firstOrNull;
    final income = t.type == 'income';
    final tint = txnTint(context, income);

    return Column(
      children: [
        SheetHeader(
          title: 'Edit transaction',
          leading: SheetAction('Cancel', onPressed: _busy ? null : () => Navigator.of(context).maybePop()),
        ),
        Expanded(
          child: PinnedActions(
            inSheet: true,
            actions: [
              if (_error != null) InlineMessage(message: _error!, icon: Icons.error_outline, warn: true),
              SheetPrimaryButton(
                label: 'Save',
                busyLabel: 'Saving…',
                phase: _phase,
                tint: tint,
                onPressed: _canSave ? _save : null,
              ),
            ],
            body: ListView(
              padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.l),
              children: [
                // The amount is fixed: drawn as the hero without a press.
                MergeSemantics(
                  child: AmountHero(
                    text: t.isForeign
                        ? minorToInput(t.originalAmount!, t.originalExponent ?? currencyExponent(t.originalCurrency!))
                        : paiseToInput(t.amount),
                    symbol: t.isForeign ? currencySymbol(t.originalCurrency!) : null,
                    income: income,
                    locked: true,
                    semanticLabel: t.isForeign
                        ? '${ledgerStatus(t.type)}, ${spokenMinor(t.originalAmount!, t.originalCurrency!, exponent: t.originalExponent)}, about ${spokenPaise(t.amount)}. Fixed'
                        : '${ledgerStatus(t.type)}, ${spokenPaise(t.amount)}. Fixed',
                    below: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(LucideIcons.lock, size: 13, color: c.ink3),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            [
                              if (t.isForeign) '≈ ${formatPaise(t.amount)}',
                              ledgerStatus(t.type),
                              if (account != null) account.name,
                            ].join(' · '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: tt.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.l),
                TextField(
                  controller: _description,
                  enabled: !_busy,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    hintText: 'Merchant',
                    prefixIcon: Icon(LucideIcons.store, size: 18),
                  ),
                ),
                const SizedBox(height: AppSpace.m),
                Align(
                  alignment: Alignment.centerLeft,
                  child: InfoChip(
                    icon: LucideIcons.calendar,
                    label: DateFormat('d MMM y').format(_date),
                    semanticLabel: 'Date, ${DateFormat.yMMMMd().format(_date)}',
                    onTap: _busy ? null : _pickDate,
                  ),
                ),
                const SizedBox(height: AppSpace.l),
                CategoryGrid(
                  options: income ? incomeCategories : expenseCategories,
                  controller: _category,
                  enabled: !_busy,
                ),
                const SizedBox(height: AppSpace.l),
                TagEditor(
                  tags: _tags,
                  enabled: !_busy,
                  onChanged: (v) {
                    setState(() => _tags = v);
                    SheetDiscardGuard.setDirty(context, _changed);
                  },
                ),
                const SizedBox(height: AppSpace.l),
                Text(
                  t.isForeign
                      ? "The amount, currency, rate, type and account can't be changed here. To change them, delete this and add it again."
                      : "The amount, type and account can't be changed here. To change them, delete this and add it again.",
                  style: tt.bodySmall?.copyWith(color: c.ink3),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

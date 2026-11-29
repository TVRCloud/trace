import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/api/household_api.dart';
import '../../core/api/idempotency.dart';
import '../../core/category_style.dart';
import '../../core/household.dart';
import '../../core/labels.dart';
import '../../core/money.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../budgets/budget_sheet.dart' show budgetCategories;

/// What an editor can add: income or an expense on one shared account, in the owner's currency. Returns the saved
/// row, or null when closed. There is nothing else to set: editors cannot tag, split, transfer or use another currency.
/// True when a row was added.
Future<bool?> showAddSharedSheet(
  BuildContext context, {
  required String ownerId,
  required SharedAccounts data,
}) => showAppSheet<bool>(
  context,
  detents: false,
  guardDiscard: true,
  discardMessage: 'Discard this transaction?',
  builder: (_) => AddSharedSheet(ownerId: ownerId, data: data),
);

const _incomeCategories = ['salary', 'income', 'other'];

class AddSharedSheet extends ConsumerStatefulWidget {
  const AddSharedSheet({super.key, required this.ownerId, required this.data});
  final String ownerId;
  final SharedAccounts data;

  @override
  ConsumerState<AddSharedSheet> createState() => _AddSharedSheetState();
}

class _AddSharedSheetState extends ConsumerState<AddSharedSheet> {
  final _amount = TextEditingController();
  final _description = TextEditingController();
  final _note = TextEditingController();
  late String _accountId = widget.data.accounts.isEmpty
      ? ''
      : widget.data.accounts.first.id;
  bool _income = false;
  String? _category;
  DateTime _date = DateTime.now();
  String? _error;
  int _shake = 0;
  SavePhase _phase = SavePhase.idle;
  String _key = newIdempotencyKey();
  String? _keyFor;

  int get _exponent => currencyExponent(widget.data.currency);
  bool get _busy => _phase != SavePhase.idle;
  List<String> get _categories =>
      _income ? _incomeCategories : budgetCategories;

  @override
  void initState() {
    super.initState();
    for (final c in [_amount, _description, _note]) {
      c.addListener(_changed);
    }
  }

  @override
  void dispose() {
    for (final c in [_amount, _description, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    SheetDiscardGuard.setDirty(
      context,
      _amount.text.isNotEmpty ||
          _description.text.isNotEmpty ||
          _note.text.isNotEmpty,
    );
    setState(() => _error = null);
  }

  void _fail(String message) {
    Haptics.warn();
    setState(() {
      _phase = SavePhase.idle;
      _error = message;
      _shake++;
    });
    SheetDiscardGuard.setDirty(context, _dirty);
  }

  bool get _dirty =>
      _amount.text.isNotEmpty ||
      _description.text.isNotEmpty ||
      _note.text.isNotEmpty;

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
    );
    if (day != null && mounted) setState(() => _date = day);
  }

  Future<void> _save() async {
    final minor = parseToMinor(_amount.text, _exponent);
    if (minor == null) {
      // Too big is told apart from not an amount at all.
      final big = parseToMinor(_amount.text, _exponent, capped: false);
      return _fail(
        big == null ? 'Type an amount above zero' : 'That amount is too large',
      );
    }
    if (_accountId.isEmpty) return _fail('Pick an account');
    final category = _category;
    if (category == null) return _fail('Pick a category');
    final description = _description.text.trim();
    final note = _note.text.trim();
    final signature =
        '$_accountId|$_income|$minor|$category|$description|$note|${_date.toIso8601String()}';
    if (_keyFor != signature) {
      _key = newIdempotencyKey();
      _keyFor = signature;
    }
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    // Nothing to discard once it is on its way: the sheet stays until the server has answered.
    SheetDiscardGuard.setDirty(context, false);
    try {
      await ref
          .read(sharedLedgerProvider(widget.ownerId).notifier)
          .add(
            accountId: _accountId,
            type: _income ? 'income' : 'expense',
            amount: minor,
            category: category,
            description: description.isEmpty ? null : description,
            note: note.isEmpty ? null : note,
            date: _date,
            key: _key,
          );
      if (!mounted) return;
      Haptics.success();
      SheetDiscardGuard.setDirty(context, false);
      setState(() => _phase = SavePhase.done);
      await Future<void>.delayed(
        Motion.of(context, const Duration(milliseconds: 420)),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) _fail(householdMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final big = displayMoney(context, size: 48);
    return PopScope(
      canPop: !_busy,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetHeader(
              title: 'Add to ${widget.data.owner.label}',
              leading: SheetAction(
                'Cancel',
                onPressed: _busy
                    ? null
                    : () => Navigator.of(context).maybePop(),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.gutter,
                  AppSpace.s,
                  AppSpace.gutter,
                  AppSpace.l,
                ),
                children: [
                  SegmentedPills<bool>(
                    values: const [false, true],
                    labelOf: (v) => v ? 'Income' : 'Expense',
                    selected: _income,
                    onChanged: (v) => setState(() {
                      if (_busy) return;
                      _income = v;
                      _category = null;
                      _error = null;
                    }),
                  ),
                  const SizedBox(height: AppSpace.l),
                  Semantics(
                    label: 'Amount in ${widget.data.currency}',
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ExcludeSemantics(
                            child: Text(
                              currencySymbol(widget.data.currency),
                              style: moneyStyle(
                                context,
                                size: 32,
                                color: c.ink3,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpace.xs),
                          IntrinsicWidth(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minWidth: 40),
                              child: TextField(
                                key: const ValueKey('shared-amount'),
                                controller: _amount,
                                enabled: !_busy,
                                keyboardType: TextInputType.numberWithOptions(
                                  decimal: _exponent > 0,
                                ),
                                inputFormatters: [
                                  FilteringTextInputFormatter.allow(
                                    RegExp(
                                      _exponent == 0
                                          ? r'^\d{0,12}$'
                                          : '^\\d{0,12}(\\.\\d{0,$_exponent})?\$',
                                    ),
                                  ),
                                ],
                                textAlign: TextAlign.center,
                                style: big,
                                cursorColor: c.link,
                                decoration: InputDecoration(
                                  isCollapsed: true,
                                  filled: false,
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  disabledBorder: InputBorder.none,
                                  contentPadding: EdgeInsets.zero,
                                  hintText: '0',
                                  hintStyle: big.copyWith(
                                    color: c.ink3.withValues(alpha: 0.55),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Text(
                    'In ${widget.data.currency}, the owner\'s currency',
                    style: t.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpace.l),
                  Semantics(
                    header: true,
                    child: Text('Account', style: t.titleSmall),
                  ),
                  const SizedBox(height: AppSpace.s),
                  GroupedSection(
                    dividerIndent: AppSpace.gutter,
                    children: [
                      for (final a in widget.data.accounts)
                        Semantics(
                          selected: a.id == _accountId,
                          child: ListRow(
                            key: ValueKey('add-account-${a.id}'),
                            leading: RowIcon(
                              accountIcon(a.type),
                              color: RowColors.blue,
                            ),
                            title: a.name,
                            trailing: Icon(
                              a.id == _accountId
                                  ? Icons.check_circle_rounded
                                  : Icons.circle_outlined,
                              color: a.id == _accountId ? c.link : c.ink3,
                            ),
                            onTap: _busy
                                ? null
                                : () {
                                    Haptics.select();
                                    setState(() => _accountId = a.id);
                                  },
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.l),
                  Semantics(
                    header: true,
                    child: Text('Category', style: t.titleSmall),
                  ),
                  const SizedBox(height: AppSpace.s),
                  Wrap(
                    spacing: AppSpace.s,
                    runSpacing: AppSpace.s,
                    children: [
                      for (final cat in _categories)
                        ChoiceChip(
                          key: ValueKey('cat-$cat'),
                          label: Text(categoryLabel(cat)),
                          selected: _category == cat,
                          onSelected: _busy
                              ? null
                              : (_) {
                                  Haptics.select();
                                  setState(() => _category = cat);
                                },
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.l),
                  TextField(
                    controller: _description,
                    enabled: !_busy,
                    maxLength: 120,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'What was it for (optional)',
                    ),
                  ),
                  const SizedBox(height: AppSpace.s),
                  TextField(
                    controller: _note,
                    enabled: !_busy,
                    maxLength: 300,
                    decoration: const InputDecoration(
                      labelText: 'Note for the owner (optional)',
                    ),
                  ),
                  const SizedBox(height: AppSpace.s),
                  GroupedSection(
                    dividerIndent: AppSpace.gutter,
                    children: [
                      ListRow(
                        key: const ValueKey('add-date'),
                        title: 'Date',
                        value: DateFormat('d MMM yyyy').format(_date),
                        chevron: true,
                        onTap: _busy ? null : _pickDate,
                      ),
                    ],
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: AppSpace.m),
                    Shake(
                      trigger: _shake,
                      child: InlineMessage(
                        warn: true,
                        icon: Icons.error_outline_rounded,
                        message: _error!,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.gutter,
                AppSpace.s,
                AppSpace.gutter,
                AppSpace.m,
              ),
              child: SizedBox(
                width: double.infinity,
                child: ProgressButton(
                  label: _income ? 'Add income' : 'Add expense',
                  doneLabel: 'Added',
                  phase: _phase,
                  onPressed: _save,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

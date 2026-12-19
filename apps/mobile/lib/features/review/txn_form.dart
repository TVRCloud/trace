import 'package:flutter/cupertino.dart' show CupertinoDatePicker, CupertinoDatePickerMode;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/dates.dart' show shortDay, zonedNowOf;
import '../../core/api/models.dart';
import '../../core/category_style.dart';
import '../../core/money.dart';
import '../../shared/account_picker.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets/keypad.dart';
import '../../shared/widgets/pills.dart';
import '../../shared/widgets/rows.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Editable values shared by "Fix this" and "Add as transaction".
class TxnDraft extends ChangeNotifier {
  TxnDraft({
    required int? amount,
    required String type,
    required this._accountId,
    required this._date,
    required this._categoryId,
    required String description,
  }) : amountCtrl = TextEditingController(text: amount == null ? '' : paiseToInput(amount)),
       descriptionCtrl = TextEditingController(text: description),
       _type = type == 'income' ? 'income' : 'expense' {
    amountCtrl.addListener(notifyListeners);
    descriptionCtrl.addListener(notifyListeners);
  }

  final TextEditingController amountCtrl;
  final TextEditingController descriptionCtrl;
  String _type;
  String? _accountId;
  String? _categoryId;
  DateTime _date;

  String get type => _type;
  set type(String v) {
    _type = v;
    notifyListeners();
  }

  String? get accountId => _accountId;
  set accountId(String? v) {
    _accountId = v;
    notifyListeners();
  }

  /// The chosen category's id (Trace categories are rows, not words).
  String? get categoryId => _categoryId;
  set categoryId(String? v) {
    _categoryId = v;
    notifyListeners();
  }

  DateTime get date => _date;
  set date(DateTime v) {
    _date = v;
    notifyListeners();
  }

  int? get amount => parseRupeesToPaise(amountCtrl.text);

  @override
  void dispose() {
    amountCtrl.dispose();
    descriptionCtrl.dispose();
    super.dispose();
  }
}

/// Date sheet shared by the add, correct and edit forms. Returns the chosen
/// day with the time of day of [initial] kept, or null when cancelled.
Future<DateTime?> pickTxnDate(BuildContext context, DateTime initial) async {
  var picked = initial;
  final ok = await showAppSheet<bool>(
    context,
    detents: false,
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(
          title: 'Date',
          leading: SheetAction('Cancel', onPressed: () => Navigator.of(ctx).pop(false)),
          trailing: SheetAction('Done', strong: true, onPressed: () => Navigator.of(ctx).pop(true)),
        ),
        SizedBox(
          height: 216,
          child: CupertinoDatePicker(
            mode: CupertinoDatePickerMode.date,
            initialDateTime: initial,
            minimumDate: DateTime(2000),
            maximumDate: DateTime.now().add(const Duration(days: 1)),
            onDateTimeChanged: (d) {
              Haptics.select();
              picked = d;
            },
          ),
        ),
        SizedBox(height: MediaQuery.paddingOf(ctx).bottom + AppSpace.gutter),
      ],
    ),
  );
  if (ok != true) return null;
  return DateTime(picked.year, picked.month, picked.day, initial.hour, initial.minute, initial.second);
}

/// Correction / create form: a large centred amount that opens an
/// in-sheet keypad, the type, then one grouped section of equal-height
/// rows (merchant, category, date, account).
class TxnFields extends StatefulWidget {
  const TxnFields({
    super.key,
    required this.draft,
    required this.accounts,
    this.categories = const [],
    this.showDate = true,
    this.enabled = true,
    this.belowAmount,
    this.keypadOpen = false,
    this.transferRows,
  });
  final TxnDraft draft;
  final List<Account> accounts;

  /// The person's categories; the picker lists the live ones of the draft's type.
  final List<Category> categories;

  /// False when the date is not the person's to change (a message's own time is used).
  final bool showDate;
  final bool enabled;

  /// Shown right under the amount (balance line / live preview).
  final Widget? belowAmount;

  /// Start with the keypad showing (e.g. amount missing).
  final bool keypadOpen;

  /// A transfer (a card bill payment): only the amount, then these rows (the two accounts) in place of the type,
  /// merchant, category and account. Null: an expense or income.
  final List<Widget>? transferRows;

  @override
  State<TxnFields> createState() => _TxnFieldsState();
}

class _TxnFieldsState extends State<TxnFields> {
  late bool _keypad = widget.keypadOpen;
  int _rejected = 0;

  TxnDraft get draft => widget.draft;

  Future<void> _pickDate() async {
    final picked = await pickTxnDate(context, draft.date);
    if (picked != null) draft.date = picked;
  }

  Future<void> _pickAccount() async {
    final choice = await showAccountPicker(context, accounts: widget.accounts, selectedId: draft.accountId);
    if (choice?.id != null) draft.accountId = choice!.id;
  }

  Future<void> _pickCategory() async {
    final live = widget.categories.where((c) => c.kind == draft.type && !c.isArchived).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final id = await showAppSheet<String>(
      context,
      detents: false,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: 'Category',
            leading: SheetAction('Cancel', onPressed: () => Navigator.of(ctx).pop()),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.l),
              children: [
                GroupedSection(
                  children: [
                    for (final c in live)
                      ListRow(
                        leading: RowIcon(categoryStyle(c.name).icon, color: categoryStyle(c.name).color, meaningful: true),
                        title: c.name,
                        trailing: SizedBox(
                          width: 24,
                          child: c.id == draft.categoryId ? const Icon(LucideIcons.check, size: 22) : null,
                        ),
                        onTap: () {
                          Haptics.select();
                          Navigator.of(ctx).pop(c.id);
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (id != null) draft.categoryId = id;
  }

  void _key(String k) {
    final next = applyKeypadGrouped(draft.amountCtrl.text, k);
    if (next != draft.amountCtrl.text) {
      draft.amountCtrl.text = next;
    } else if (k != '<') {
      // Too many digits / decimals: say no with a shake, not silence.
      Haptics.warn();
      setState(() => _rejected++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final enabled = widget.enabled;
    return ListenableBuilder(
      listenable: draft,
      builder: (context, _) {
        final account = widget.accounts.where((a) => a.id == draft.accountId).firstOrNull;
        final raw = draft.amountCtrl.text;
        final invalid = raw.isNotEmpty && draft.amount == null;
        final amountLabel = draft.amount == null ? 'Amount, not set' : 'Amount, ${spokenPaise(draft.amount!)}';
        final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
        Widget field(String label, TextEditingController ctrl, String hint) {
          final labelText = Text(label, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w500));
          final input = TextField(
            controller: ctrl,
            enabled: enabled,
            style: t.bodyLarge,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              hintText: hint,
              filled: false,
              isDense: true,
              // An inline field in a grouped list: an underline in the field border (3:1, WCAG 1.4.11) so it reads as
              // something to type in, the ink at 2px while typing.
              border: UnderlineInputBorder(borderSide: BorderSide(color: c.fieldBorder)),
              enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: c.fieldBorder)),
              focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: c.ink, width: 2)),
              disabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: c.fieldBorder.withValues(alpha: 0.4))),
              contentPadding: EdgeInsets.symmetric(vertical: large ? AppSpace.xs : AppSpace.m),
            ),
          );
          return ConstrainedBox(
            constraints: const BoxConstraints(minHeight: ListRow.minHeight),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: large ? AppSpace.s : 0),
              // Label beside the field; above it at large text sizes.
              child: large
                  ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [labelText, input])
                  : Row(
                      children: [
                        SizedBox(width: 96, child: labelText),
                        Expanded(child: input),
                      ],
                    ),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              label: amountLabel,
              hint: _keypad ? 'Keypad open' : 'Double tap to edit',
              excludeSemantics: true,
              child: InkWell(
                key: const Key('amountDisplay'),
                borderRadius: BorderRadius.circular(AppRadii.row),
                onTap: enabled ? () => setState(() => _keypad = !_keypad) : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpace.s, horizontal: AppSpace.s),
                  child: Shake(
                    trigger: _rejected,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: AnimatedSwitcher(
                        duration: Motion.of(context, Motion.fast),
                        transitionBuilder: (child, a) => FadeTransition(opacity: a, child: child),
                        layoutBuilder: (current, previous) =>
                            Stack(alignment: Alignment.center, children: [...previous, ?current]),
                        child: Text(
                          '${currencySymbol(baseCurrencyCode)}${raw.isEmpty ? '0' : raw}',
                          key: ValueKey(raw),
                          style: moneyFor(
                            context,
                            MoneySize.hero,
                            color: raw.isEmpty ? c.ink3 : c.ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (invalid)
              Text(
                'Enter an amount like 250 or 250.50',
                textAlign: TextAlign.center,
                style: t.bodySmall?.copyWith(color: c.expense),
              ),
            ?widget.belowAmount,
            AnimatedSize(
              duration: Motion.of(context, Motion.base),
              curve: Motion.settle,
              alignment: Alignment.topCenter,
              child: _keypad
                  ? Padding(
                      padding: const EdgeInsets.only(top: AppSpace.s),
                      child: AmountKeypad(onKey: _key, enabled: enabled),
                    )
                  : const SizedBox(width: double.infinity),
            ),
            const SizedBox(height: AppSpace.gutter),
            if (widget.transferRows != null)
              GroupedSection(dividerIndent: AppSpace.gutter, children: widget.transferRows!)
            else ...[
              Semantics(
                label: 'Type',
                child: SegmentedPills<String>(
                  form: true,
                  values: const ['expense', 'income'],
                  labelOf: (v) => v == 'expense' ? 'Spent' : 'Received',
                  selected: draft.type,
                  onChanged: (v) {
                    if (!enabled) return;
                    draft.type = v;
                    // A category belongs to one kind: drop the pick when the kind flips.
                    if (!widget.categories.any((c) => c.id == draft.categoryId && c.kind == v)) draft.categoryId = null;
                  },
                ),
              ),
              const SizedBox(height: AppSpace.m),
              GroupedSection(
                dividerIndent: AppSpace.gutter,
                children: [
                  field(draft.type == 'income' ? 'From' : 'Paid to', draft.descriptionCtrl, draft.type == 'income' ? 'Who paid you' : 'Who was paid'),
                  ListRow(
                    title: 'Category',
                    value:
                        widget.categories.where((c) => c.id == draft.categoryId).map((c) => c.name).firstOrNull ??
                        'Choose',
                    chevron: true,
                    onTap: enabled && widget.categories.isNotEmpty ? _pickCategory : null,
                  ),
                  if (widget.showDate)
                    ListRow(
                      title: 'Date',
                      value: shortDay(draft.date, now: zonedNowOf(context)),
                      semanticsLabel: 'Date, ${DateFormat.yMMMMd().format(draft.date)}',
                      chevron: true,
                      onTap: enabled ? _pickDate : null,
                    ),
                  AccountFieldRow(
                    key: const Key('txnAccount'),
                    label: 'Account',
                    account: account,
                    onTap: enabled && widget.accounts.isNotEmpty ? _pickAccount : null,
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

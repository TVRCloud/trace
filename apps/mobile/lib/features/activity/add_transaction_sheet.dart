import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/accounts.dart';
import '../../core/api/api_error.dart';
import '../../core/api/models.dart';
import '../../core/api/transactions_api.dart';
import '../../core/api/uuid.dart';
import '../../core/categories.dart';
import '../../core/home.dart';
import '../../core/labels.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../shared/account_picker.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import '../review/txn_form.dart' show pickTxnDate;
import 'txn_sheet_parts.dart';

/// What was added, so the caller can say so in a toast. The id lets the toast offer Undo (a delete).
class AddedTransaction {
  const AddedTransaction({required this.id, required this.amount, required this.type, this.toName});
  final String id;
  final int amount;
  final String type;
  final String? toName;

  bool get isTransfer => type == 'transfer';
}

/// Opens the add form. [kind] opens it on `expense`, `income` or `transfer`;
/// [fromAccountId] preselects the account money leaves (or the account of a
/// debit or credit). Returns what was added, or null when cancelled.
Future<AddedTransaction?> showAddTransaction(BuildContext context, {String kind = 'expense', String? fromAccountId}) =>
    showAppSheet<AddedTransaction>(
      context,
      guardDiscard: true,
      builder: (_) => AddTransactionSheet(initialKind: kind, fromAccountId: fromAccountId),
    );

/// Opens the same sheet on an existing transaction to change any field. True when it was saved.
Future<bool?> showEditTransaction(BuildContext context, LedgerTransaction txn) =>
    showAppSheet<bool>(context, guardDiscard: true, builder: (_) => AddTransactionSheet(edit: txn));

/// The whole add flow for an entry point (Home, Activity, an account): the sheet, then a toast saying what was
/// added. The toast has Undo, which deletes the new row again.
Future<void> addTransactionFlow(BuildContext context, {String kind = 'expense', String? fromAccountId}) async {
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  Haptics.select();
  final added = await showAddTransaction(context, kind: kind, fromAccountId: fromAccountId);
  if (added == null) return;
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
}

/// Refreshes everything a transaction write changes, for code that has a container, not a widget ref (the Undo on
/// a toast outlives the sheet).
void refreshLedger(ProviderContainer c) {
  c.invalidate(accountsProvider);
  c.invalidate(managedAccountsProvider);
  unawaited(c.read(homeProvider.notifier).refresh());
  if (c.exists(activityFeedProvider)) {
    unawaited(c.read(activityFeedProvider.notifier).refresh(quiet: true));
  }
}

/// Refreshes everything a transaction write changes. Doing it here makes the acting screen right at once.
void refreshAfterLedgerWrite(WidgetRef ref) {
  ref.invalidate(accountsProvider);
  ref.invalidate(managedAccountsProvider);
  unawaited(ref.read(homeProvider.notifier).refresh());
  if (ref.exists(activityFeedProvider)) {
    unawaited(ref.read(activityFeedProvider.notifier).refresh(quiet: true));
  }
}

/// Add or edit a transaction by hand: the amount is the hero, typed on a keypad that sits under the thumb;
/// Spent, Received or Moved recolours the whole sheet. A spend or income asks for the account and date as chips,
/// a grid of categories and an optional payee; a transfer asks for From and To. With [edit] it changes that row
/// (any field). Needs a connection; on a failure the form stays as it is, with the reason above the button.
class AddTransactionSheet extends ConsumerStatefulWidget {
  const AddTransactionSheet({super.key, this.initialKind = 'expense', this.fromAccountId, this.edit});

  /// `expense`, `income` or `transfer`.
  final String initialKind;
  final String? fromAccountId;
  final LedgerTransaction? edit;

  @override
  ConsumerState<AddTransactionSheet> createState() => _AddTransactionSheetState();
}

class _AddTransactionSheetState extends ConsumerState<AddTransactionSheet> {
  late String _kind;
  late DateTime _date;
  String? _accountId;
  String? _toId;
  String? _categoryId;
  int _swaps = 0;

  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _payeeCtrl = TextEditingController();
  final _noteFocus = FocusNode();
  SubmitPhase _phase = SubmitPhase.idle;
  bool _keypad = true;
  int _rejected = 0;
  String? _error;

  // One id for the same values, so a retry after a dropped connection returns the same row instead of adding a
  // second. Changing anything makes a new id.
  String _id = newUuidV7();
  String? _idFor;

  bool get _busy => _phase != SubmitPhase.idle;
  bool get _editing => widget.edit != null;
  bool get _income => _kind == 'income';
  bool get _transfer => _kind == 'transfer';

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    _kind = e?.type ?? widget.initialKind;
    _accountId = e?.accountId ?? widget.fromAccountId;
    _toId = e?.toAccountId;
    _categoryId = e?.categoryId;
    _date = e?.date ?? DateTime.now();
    if (e != null) {
      _amountCtrl.text = paiseToInput(e.amount);
      _noteCtrl.text = e.note ?? '';
      _payeeCtrl.text = e.payee ?? '';
    }
    for (final c in [_amountCtrl, _noteCtrl, _payeeCtrl]) {
      c.addListener(_onChanged);
    }
    // The text keyboard and the keypad never share the screen.
    _noteFocus.addListener(() {
      if (_noteFocus.hasFocus && _keypad) setState(() => _keypad = false);
    });
  }

  @override
  void dispose() {
    _noteFocus.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    _payeeCtrl.dispose();
    super.dispose();
  }

  int? get _amount => parseRupeesToPaise(_amountCtrl.text);

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  /// What an edit would change, against the row as it was opened.
  Map<String, Object?> _changes() {
    final e = widget.edit!;
    final out = <String, Object?>{};
    final typeChanged = _kind != e.type;
    if (typeChanged) out['type'] = _kind;
    if (_amount != e.amount) out['amount'] = _amount;
    if (_accountId != e.accountId) out['accountId'] = _accountId;
    if (_transfer) {
      if (typeChanged || _toId != e.toAccountId) out['toAccountId'] = _toId;
      if (typeChanged) out['categoryId'] = null;
    } else {
      if (typeChanged || _categoryId != e.categoryId) out['categoryId'] = _categoryId;
      if (typeChanged) out['toAccountId'] = null;
    }
    if (!_sameDay(_date, e.date)) {
      out['occurredAt'] = _date.millisecondsSinceEpoch;
      out['localDate'] = localDateOf(_date);
    }
    final payee = _payeeCtrl.text.trim();
    if (payee != (e.payee ?? '')) out['payee'] = payee.isEmpty ? null : payee;
    final note = _noteCtrl.text.trim();
    if (note != (e.note ?? '')) out['note'] = note.isEmpty ? null : note;
    return out;
  }

  bool get _dirty => _editing
      ? _changes().isNotEmpty
      : _amountCtrl.text.isNotEmpty || _noteCtrl.text.trim().isNotEmpty || _payeeCtrl.text.trim().isNotEmpty || _categoryId != null;

  void _onChanged() {
    if (!mounted) return;
    SheetDiscardGuard.setDirty(context, _dirty);
    setState(() {});
  }

  bool get _canSave {
    final amount = _amount;
    if (_busy || amount == null || amount <= 0 || _accountId == null) return false;
    if (_transfer) {
      if (_toId == null || _toId == _accountId) return false;
    } else if (_categoryId == null) {
      return false;
    }
    return !_editing || _changes().isNotEmpty;
  }

  String _signature() =>
      '$_kind|$_amount|$_accountId|$_toId|$_categoryId|${_noteCtrl.text.trim()}|${_payeeCtrl.text.trim()}|${_date.toIso8601String()}';

  void _pressKey(String k) {
    final next = applyKeypad(_amountCtrl.text, k);
    if (next != _amountCtrl.text) {
      _amountCtrl.text = next;
    } else if (k != '<') {
      // Too many digits or decimals: say no with a shake, not silence.
      Haptics.warn();
      setState(() => _rejected++);
    }
  }

  Future<void> _save() async {
    if (!_canSave) return;
    final sig = _signature();
    if (_idFor != sig) {
      _idFor = sig;
      _id = newUuidV7();
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _phase = SubmitPhase.busy;
      _error = null;
    });
    final api = ref.read(transactionsApiProvider);
    try {
      final LedgerTransaction saved;
      if (_editing) {
        saved = await api.update(widget.edit!.id, _changes());
      } else {
        saved = await api.create(
          id: _id,
          type: _kind,
          amount: _amount!,
          accountId: _accountId!,
          toAccountId: _toId,
          categoryId: _categoryId,
          date: _date,
          payee: _payeeCtrl.text,
          note: _noteCtrl.text,
        );
      }
      Haptics.success();
      if (!mounted) return;
      refreshAfterLedgerWrite(ref);
      SheetDiscardGuard.setDirty(context, false);
      setState(() => _phase = SubmitPhase.done);
      final accounts = ref.read(accountsProvider).value ?? const <Account>[];
      final toName = accounts.where((a) => a.id == _toId).firstOrNull?.name;
      final Object result = _editing
          ? true
          : AddedTransaction(id: saved.id, amount: saved.amount, type: saved.type, toName: toName);
      await Future<void>.delayed(doneHold(context));
      if (mounted) Navigator.of(context).pop(result);
    } on ApiException catch (e) {
      Haptics.warn();
      if (mounted) {
        setState(() {
          _phase = SubmitPhase.idle;
          _error = e.plainMessage;
        });
      }
    }
  }

  void _setKind(String kind) {
    if (_kind == kind) return;
    // A category of one kind is not one for the other.
    if (kind == 'transfer' || _kind == 'transfer' || kind != _kind) _categoryId = null;
    setState(() {
      _kind = kind;
      _error = null;
    });
  }

  /// Picking the account already on the other end swaps the two, so the two ends are never the same.
  Future<void> _pickEnd(List<Account> accounts, {required bool from}) async {
    final choice = await showAccountPicker(
      context,
      accounts: accounts,
      selectedId: from ? _accountId : _toId,
      title: from ? 'Move money from' : 'Move money to',
    );
    final id = choice?.id;
    if (id == null) return;
    final other = from ? _toId : _accountId;
    final mine = from ? _accountId : _toId;
    final newOther = id == other ? mine : other;
    setState(() {
      _accountId = from ? id : newOther;
      _toId = from ? newOther : id;
    });
  }

  void _swapEnds() {
    setState(() {
      final a = _accountId;
      _accountId = _toId;
      _toId = a;
      _swaps++;
    });
  }

  Future<void> _pickDate() async {
    final picked = await pickTxnDate(context, _date);
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _pickAccount(List<Account> accounts) async {
    final choice = await showAccountPicker(context, accounts: accounts, selectedId: _accountId);
    if (choice?.id != null && mounted) setState(() => _accountId = choice!.id);
  }

  String _dateLabel() {
    final now = DateTime.now();
    if (_sameDay(_date, now)) return 'Today';
    if (_sameDay(_date, now.subtract(const Duration(days: 1)))) return 'Yesterday';
    return DateFormat('d MMM y').format(_date);
  }

  /// Chips on the entry panel: white on the light panel, the card tone on the dark one.
  Color get _panelChip => context.colors.card;

  /// Account and date side by side; stacked at large text sizes.
  Widget _chips(List<Account> accounts, Account? current) {
    final account = InfoChip(
      icon: current == null ? LucideIcons.wallet : accountIcon(current.type),
      label: current == null ? 'Choose account' : current.name,
      semanticLabel: current == null
          ? 'Choose account'
          : 'Account, ${current.name}, ${formatPaise(current.balance)}. Change account',
      onTap: _busy || accounts.isEmpty ? null : () => _pickAccount(accounts),
      fill: _panelChip,
    );
    final date = InfoChip(
      icon: LucideIcons.calendar,
      label: _dateLabel(),
      semanticLabel: 'Date, ${DateFormat.yMMMMd().format(_date)}',
      onTap: _busy ? null : _pickDate,
      fill: _panelChip,
    );
    if (MediaQuery.textScalerOf(context).scale(1) > 1.3) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [account, const SizedBox(height: AppSpace.s), date],
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [Flexible(child: account), const SizedBox(width: AppSpace.s), date],
    );
  }

  Widget _categories(AsyncValue<List<Category>> async) {
    return switch (async) {
      AsyncData(:final value) => () {
        final options = pickableCategories(value, _income ? 'income' : 'expense');
        // An archived category the row already has stays selectable in an edit.
        final current = categoryById(value, _categoryId);
        if (current != null && current.isArchived && current.kind == (_income ? 'income' : 'expense')) {
          options.add(current);
        }
        if (options.isEmpty) {
          return Text('No categories yet. Add one in Settings.', textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall);
        }
        return CategoryGrid(
          categories: options,
          selectedId: _categoryId,
          enabled: !_busy,
          onChanged: (cat) => setState(() => _categoryId = cat.id),
        );
      }(),
      AsyncError() => InlineMessage(
        icon: Icons.cloud_off_outlined,
        message: "Couldn't load categories.",
        action: TextButton(onPressed: () => ref.invalidate(categoriesProvider), child: const Text('Try again')),
      ),
      _ => const Skeleton(height: 120),
    };
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final c = context.colors;
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    if (_accountId == null && accounts.isNotEmpty) {
      // First account until the person picks another.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _accountId == null) setState(() => _accountId = accounts.first.id);
      });
    }
    if (_transfer && _toId == null && accounts.length > 1) {
      // The first other account until the person picks one.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _toId != null) return;
        final other = accounts.where((a) => a.id != _accountId).firstOrNull;
        if (other != null) setState(() => _toId = other.id);
      });
    }
    final current = accounts.where((a) => a.id == _accountId).firstOrNull;
    final toAccount = accounts.where((a) => a.id == _toId).firstOrNull;
    // A transfer is graphite, never red or green: the figure and the button are plain ink on the sheet.
    final tint = _transfer ? c.ink : txnTint(context, _income);
    final raw = _amountCtrl.text;
    final amount = _amount;
    final invalid = raw.isNotEmpty && amount == null;
    final amountLabel = amount == null ? 'Amount, not set' : 'Amount, ${spokenPaise(amount)}';

    final section = _transfer
        ? Column(
            key: const ValueKey('transfer'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TransferEnds(
                from: current,
                to: toAccount,
                swaps: _swaps,
                enabled: !_busy && accounts.length > 1,
                hidden: ref.watch(balanceHiddenProvider),
                onPickFrom: () => _pickEnd(accounts, from: true),
                onPickTo: () => _pickEnd(accounts, from: false),
                onSwap: _toId == null ? null : _swapEnds,
              ),
            ],
          )
        : Column(
            key: const ValueKey('ledger'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _categories(ref.watch(categoriesProvider)),
              const SizedBox(height: AppSpace.l),
              TextField(
                key: const Key('entryPayee'),
                controller: _payeeCtrl,
                enabled: !_busy,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  hintText: _income ? 'From whom? (optional)' : 'Paid to? (optional)',
                  prefixIcon: const Icon(LucideIcons.store, size: 18),
                ),
              ),
            ],
          );

    return Column(
      children: [
        SheetHeader(
          title: _editing ? 'Edit transaction' : 'New entry',
          leading: SheetAction('Cancel', onPressed: _busy ? null : () => Navigator.of(context).maybePop()),
        ),
        Expanded(
          child: PinnedActions(
            inSheet: true,
            actions: [
              AnimatedSize(
                duration: Motion.of(context, Motion.base),
                curve: Motion.settle,
                alignment: Alignment.topCenter,
                child: _keypad
                    ? AmountKeypad(onKey: _pressKey, enabled: !_busy)
                    : const SizedBox(width: double.infinity),
              ),
              if (_error != null) InlineMessage(message: _error!, icon: Icons.error_outline, warn: true),
              if (accounts.isEmpty)
                Text('Add an account first.', textAlign: TextAlign.center, style: tt.bodySmall)
              else if (_transfer && accounts.length < 2)
                Text('A transfer needs two accounts. Add another first.', textAlign: TextAlign.center, style: tt.bodySmall),
              SheetPrimaryButton(
                label: _editing ? 'Save changes' : (_transfer ? 'Move money' : (_income ? 'Add income' : 'Add expense')),
                busyLabel: _editing ? 'Saving…' : (_transfer ? 'Moving…' : 'Adding…'),
                phase: _phase,
                onPressed: _canSave ? _save : null,
              ),
            ],
            body: ListView(
              padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.xs, AppSpace.gutter, AppSpace.l),
              children: [
                _GrowIn(
                  child: EntryPanel(
                    tint: tint,
                    top: _transfer
                        ? Center(
                            child: InfoChip(
                              icon: LucideIcons.calendar,
                              label: _dateLabel(),
                              semanticLabel: 'Date, ${DateFormat.yMMMMd().format(_date)}',
                              onTap: _busy ? null : _pickDate,
                              fill: _panelChip,
                            ),
                          )
                        : _chips(accounts, current),
                    figure: AmountHero(
                      text: raw,
                      income: _income,
                      neutral: _transfer,
                      framed: true,
                      rejected: _rejected,
                      semanticLabel: amountLabel,
                      semanticHint: _keypad ? 'Keypad open' : 'Double tap to edit',
                      onTap: _busy
                          ? null
                          : () {
                              _noteFocus.unfocus();
                              setState(() => _keypad = !_keypad);
                            },
                      below: invalid
                          ? Text(
                              'Enter an amount like 250 or 250.50',
                              textAlign: TextAlign.center,
                              style: tt.bodySmall?.copyWith(color: c.expense),
                            )
                          : null,
                    ),
                    note: TextField(
                      key: const Key('entryNote'),
                      controller: _noteCtrl,
                      focusNode: _noteFocus,
                      enabled: !_busy,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        hintText: _transfer ? 'What was it for? (optional)' : 'What was it for? (optional)',
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: AppSpace.m),
                        prefixIcon: Icon(LucideIcons.notebookPen, size: 18, color: c.ink2),
                        prefixIconConstraints: const BoxConstraints(minWidth: 34, minHeight: 20),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.m),
                KindSwitch(kind: _kind, enabled: !_busy, onChanged: _setKind),
                const SizedBox(height: AppSpace.l),
                SlideSwap(index: KindSwitch.indexOf(_kind), child: section),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Grows and shrinks its child's height with the settle curve; under reduced motion it simply swaps (a zero-length
/// AnimatedSize re-dirties itself during layout).
class _GrowIn extends StatelessWidget {
  const _GrowIn({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Motion.reduced(context)
      ? child
      : AnimatedSize(
          duration: Motion.of(context, Motion.base),
          curve: Motion.settle,
          alignment: Alignment.topCenter,
          child: child,
        );
}

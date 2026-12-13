import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/accounts.dart';
import '../../core/account_identity.dart';
import '../../core/api/api_error.dart';
import '../../core/api/models.dart';
import '../../core/api/transactions_api.dart';
import '../../core/api/uuid.dart';
import '../../core/categories.dart';
import '../../core/dates.dart';
import '../../core/home.dart';
import '../../core/labels.dart';
import '../../core/money.dart';
import '../../core/money_display.dart';
import '../../core/offline/drafts.dart';
import '../../core/offline/pending_writes.dart';
import '../../core/offline/save_runner.dart';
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
/// (any field). A save retries a weak connection on its own (`SaveRunner`); when the connection is gone the form stays
/// and offers "Save when connection is back". What is typed is kept as an encrypted draft until the sheet closes, so an
/// app kill offers "Restore unsaved entry?" the next time.
class AddTransactionSheet extends ConsumerStatefulWidget {
  const AddTransactionSheet({
    super.key,
    this.initialKind = 'expense',
    this.fromAccountId,
    this.toAccountId,
    this.initialAmount,
    this.initialCategoryId,
    this.initialPayee,
    this.edit,
    this.draft,
  });

  /// `expense`, `income` or `transfer`.
  final String initialKind;
  final String? fromAccountId;

  /// A transfer's To account and an amount in paise to start from (Plan's "Record a transfer").
  final String? toAccountId;
  final int? initialAmount;

  /// A category and a payee to start from ("Add again" on a transaction's detail).
  final String? initialCategoryId;
  final String? initialPayee;
  final LedgerTransaction? edit;

  /// Values to start from (a save that waited on this phone and is being fixed).
  final Map<String, Object?>? draft;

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

  /// The row an edit is made from: the opened one, or the latest after "Changed on another device".
  LedgerTransaction? _base;

  /// The save has taken over 3 seconds: the button says "Weak connection, still saving…".
  bool _slow = false;

  /// Every try failed for want of a connection: the form offers "Save when connection is back".
  SaveOffline<LedgerTransaction>? _offline;

  /// A draft from before (an app kill): "Restore unsaved entry?".
  Map<String, Object?>? _restorable;
  String _draftSig = '';

  /// Kept from initState: `ref` must not be used in dispose.
  late final DraftStore _drafts;

  // One id for the same values, so a retry after a dropped connection returns the same row instead of adding a
  // second. Changing anything makes a new id.
  String _id = newUuidV7();
  String? _idFor;

  bool get _busy => _phase != SubmitPhase.idle;
  bool get _editing => _base != null;
  String get _draftName => widget.edit == null ? newTransactionDraft : 'txn.edit.${widget.edit!.id}';
  bool get _income => _kind == 'income';
  bool get _transfer => _kind == 'transfer';

  @override
  void initState() {
    super.initState();
    _drafts = ref.read(draftStoreProvider);
    _base = widget.edit;
    _kind = widget.initialKind;
    _accountId = widget.fromAccountId;
    _toId = widget.toAccountId;
    if (widget.initialAmount case final a? when a > 0) _amountCtrl.text = paiseToInput(a);
    _categoryId = widget.initialCategoryId;
    _payeeCtrl.text = widget.initialPayee ?? '';
    // A new entry is for today in the settings time zone. `_date` holds the calendar day (the zone's); the instant
    // that is sent comes from `_instant`.
    _date = ref.read(zonedNowProvider);
    if (_base != null) _loadRow(_base!);
    final draft = widget.draft;
    if (draft != null) {
      _applyDraft(draft);
    } else {
      // A draft left by an app kill: offered, never applied on its own.
      final store = _drafts;
      if (store.has(_draftName)) {
        store.read(_draftName).then((v) {
          if (mounted && v != null) setState(() => _restorable = v);
        });
      }
    }
    for (final c in [_amountCtrl, _noteCtrl, _payeeCtrl]) {
      c.addListener(_onChanged);
    }
    // The text keyboard and the keypad never share the screen.
    _noteFocus.addListener(() {
      if (_noteFocus.hasFocus && _keypad) setState(() => _keypad = false);
    });
  }

  void _loadRow(LedgerTransaction e) {
    _kind = e.type;
    _accountId = e.accountId;
    _toId = e.toAccountId;
    _categoryId = e.categoryId;
    // The day the row was filed under (the settings zone's), not the phone's reading of the instant.
    _date = _dayOf(e);
    _amountCtrl.text = paiseToInput(e.amount);
    _noteCtrl.text = e.note ?? '';
    _payeeCtrl.text = e.payee ?? '';
  }

  /// What the sheet holds, for a draft or a pending save.
  Map<String, Object?> _draftValues() => {
    'kind': _kind,
    'amount': _amountCtrl.text,
    'accountId': _accountId,
    'toId': _toId,
    'categoryId': _categoryId,
    'date': _date.millisecondsSinceEpoch,
    'note': _noteCtrl.text,
    'payee': _payeeCtrl.text,
    'id': _id,
  };

  void _applyDraft(Map<String, Object?> v) {
    final kind = v['kind'];
    if (kind is String && const ['expense', 'income', 'transfer'].contains(kind)) _kind = kind;
    _accountId = v['accountId'] as String? ?? _accountId;
    _toId = v['toId'] as String?;
    _categoryId = v['categoryId'] as String?;
    final date = v['date'];
    if (date is num) _date = DateTime.fromMillisecondsSinceEpoch(date.toInt());
    _amountCtrl.text = v['amount'] as String? ?? '';
    _noteCtrl.text = v['note'] as String? ?? '';
    _payeeCtrl.text = v['payee'] as String? ?? '';
    final id = v['id'];
    if (id is String && id.isNotEmpty && !_editing) {
      _id = id;
      _idFor = _signature();
    }
  }

  void _restoreDraft() {
    final v = _restorable;
    if (v == null) return;
    setState(() {
      _applyDraft(v);
      _restorable = null;
    });
    _onChanged();
  }

  void _dropDraft() {
    setState(() => _restorable = null);
    unawaited(_drafts.clear(_draftName));
  }

  @override
  void dispose() {
    // Closed on purpose (saved, cancelled, kept for later): nothing to restore. An app kill never gets here, so its
    // draft stays for "Restore unsaved entry?".
    unawaited(_drafts.clear(_draftName));
    _noteFocus.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    _payeeCtrl.dispose();
    super.dispose();
  }

  int? get _amount => parseRupeesToPaise(_amountCtrl.text);

  static DateTime _dayOf(LedgerTransaction e) => DateTime.tryParse(e.localDate) ?? e.date;

  /// The moment to store, as the web's `occurredAtFor`: the real current instant when the day is today in the settings
  /// zone (so it is never shifted by the zone difference), else the picked day at the phone's current time of day.
  DateTime _instant() {
    final now = DateTime.now();
    if (_sameDay(_date, ref.read(zonedNowProvider))) return now;
    return DateTime(_date.year, _date.month, _date.day, now.hour, now.minute, now.second);
  }

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  /// What an edit would change, against the row as it was opened.
  Map<String, Object?> _changes() {
    final e = _base!;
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
    if (!_sameDay(_date, _dayOf(e))) {
      out['occurredAt'] = _instant().millisecondsSinceEpoch;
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
      _offline = null;
      _slow = false;
    });
    final api = ref.read(transactionsApiProvider);
    final base = _base;
    final changes = base == null ? null : _changes();
    // Fixed before the first try, so a retry sends the same instant and day.
    final at = _instant();
    final day = localDateOf(_date);
    try {
      final result = await ref.read(saveRunnerProvider).run<LedgerTransaction>(
        () => base != null
            ? api.update(base.id, changes!, baseUpdatedAt: base.updatedAt)
            : api.create(
                id: _id,
                type: _kind,
                amount: _amount!,
                accountId: _accountId!,
                toAccountId: _toId,
                categoryId: _categoryId,
                date: at,
                localDate: day,
                payee: _payeeCtrl.text,
                note: _noteCtrl.text,
              ),
        onSlow: () {
          if (mounted) setState(() => _slow = true);
        },
      );
      if (!mounted) return;
      switch (result) {
        case Saved<LedgerTransaction>(:final value):
          await _saved(value);
        case SaveOffline<LedgerTransaction>():
          Haptics.warn();
          setState(() => _offline = result);
        case SaveConflict<LedgerTransaction>(:final current):
          Haptics.warn();
          setState(() {
            if (current != null) {
              _base = LedgerTransaction.fromJson(Map<String, dynamic>.from(current));
              _loadRow(_base!);
            }
            _error = 'Changed on another device. These are the latest values; make your change again.';
          });
        case SaveFailed<LedgerTransaction>():
          Haptics.warn();
          setState(() => _error = result.message);
      }
    } finally {
      // Whatever happened, the button never stays spinning.
      if (mounted && _phase == SubmitPhase.busy) {
        setState(() {
          _phase = SubmitPhase.idle;
          _slow = false;
        });
      }
    }
  }

  Future<void> _saved(LedgerTransaction? saved) async {
    Haptics.success();
    refreshAfterLedgerWrite(ref);
    SheetDiscardGuard.setDirty(context, false);
    setState(() => _phase = SubmitPhase.done);
    final accounts = ref.read(accountsProvider).value ?? const <Account>[];
    final toName = accounts.where((a) => a.id == _toId).firstOrNull?.name;
    final Object result = _editing
        ? true
        : AddedTransaction(
            id: saved?.id ?? _id,
            amount: saved?.amount ?? _amount ?? 0,
            type: saved?.type ?? _kind,
            toName: toName,
          );
    await Future<void>.delayed(doneHold(context));
    if (mounted) Navigator.of(context).pop(result);
  }

  /// "Save when connection is back": the exact writes go to the encrypted pending list on the phone and the sheet
  /// closes. They are sent when the connection returns, on app resume or by the background job.
  Future<void> _queue() async {
    final offline = _offline;
    if (offline == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final amount = _amount ?? 0;
    final what = _transfer ? 'Transfer' : (_income ? 'Income' : 'Expense');
    final payee = _payeeCtrl.text.trim();
    await ref.read(pendingWritesProvider.notifier).add(
      kind: 'transaction',
      label: '$what ${formatPaise(amount)}${payee.isEmpty ? '' : ' at $payee'}',
      writes: offline.writes,
      draft: _draftValues(),
    );
    if (!mounted) return;
    SheetDiscardGuard.setDirty(context, false);
    final Object result = _editing
        ? true
        : AddedTransaction(id: _id, amount: amount, type: _kind, queued: true);
    if (_editing) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text(queuedText)));
    }
    Navigator.of(context).pop(result);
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
    final now = ref.watch(zonedNowProvider);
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
      detail: current == null ? null : accountIdentityLine(current),
      semanticLabel: current == null
          ? 'Choose account'
          : 'Account, ${current.name}${accountIdentitySpoken(current) == null ? '' : ', ${accountIdentitySpoken(current)}'}, '
                '${ref.watch(balanceHiddenProvider) ? 'balance hidden' : balanceText(current.balance, credit: current.isCredit)}. Change account',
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

  /// Keeps the draft in step with what is on the sheet (debounced in the store), once something was typed.
  void _keepDraft() {
    if (_busy || _restorable != null) return;
    final sig = '${_signature()}|$_id';
    if (sig == _draftSig) return;
    _draftSig = sig;
    if (_dirty) _drafts.save(_draftName, _draftValues());
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final c = context.colors;
    _keepDraft();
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
              if (_restorable != null)
                InlineMessage(
                  key: const Key('restoreDraft'),
                  message: 'Restore unsaved entry?',
                  icon: Icons.restore,
                  action: Wrap(
                    children: [
                      TextButton(onPressed: _restoreDraft, child: const Text('Restore')),
                      TextButton(onPressed: _dropDraft, child: const Text('Discard')),
                    ],
                  ),
                ),
              if (_error != null) InlineMessage(message: _error!, icon: Icons.error_outline, warn: true),
              if (_offline != null)
                InlineMessage(
                  key: const Key('saveOffline'),
                  message: _offline!.unknown
                      ? "The connection dropped while saving. It may have gone through; keep it and it's checked when you're back online."
                      : "You're offline. Your entry is still here.",
                  icon: Icons.cloud_off_outlined,
                  action: TextButton(
                    key: const Key('saveWhenBack'),
                    onPressed: _queue,
                    child: const Text('Save when connection is back'),
                  ),
                ),
              if (accounts.isEmpty)
                Text('Add an account first.', textAlign: TextAlign.center, style: tt.bodySmall)
              else if (_transfer && accounts.length < 2)
                Text('A transfer needs two accounts. Add another first.', textAlign: TextAlign.center, style: tt.bodySmall),
              SheetPrimaryButton(
                label: _offline != null
                    ? 'Try again'
                    : (_editing ? 'Save changes' : (_transfer ? 'Move money' : (_income ? 'Add income' : 'Add expense'))),
                busyLabel: _slow
                    ? 'Weak connection, still saving…'
                    : (_editing ? 'Saving…' : (_transfer ? 'Moving…' : 'Adding…')),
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

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/currencies_api.dart';
import '../../core/api/idempotency.dart';
import '../../core/api/models.dart';
import '../../core/api/transactions_api.dart';
import '../../core/api/transfers_api.dart';
import '../../core/api/txn_extras_api.dart';
import '../../core/currencies.dart';
import '../../core/home.dart';
import '../../core/labels.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/txn_extras.dart';
import '../../shared/account_picker.dart';
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import '../loans/loan_sheets.dart';
import '../review/txn_form.dart';
import '../txn_extras/extras_bar.dart';
import '../txn_extras/receipt_widgets.dart';
import '../txn_extras/split_editor.dart';
import '../txn_extras/tag_widgets.dart';
import 'currency_sheets.dart';
import 'txn_sheet_parts.dart';

/// What was added, so the caller can say so in a toast. A transfer carries
/// its id and the destination's name, so the toast can offer Undo.
class AddedTransaction {
  const AddedTransaction({required this.amount, required this.type, this.transferId, this.toName, this.shown});
  final int amount;
  final String type;
  final String? transferId;
  final String? toName;

  /// What to call the amount in the toast when it is not plain base money,
  /// like "$12.50": the spend as it was paid.
  final String? shown;

  bool get isTransfer => type == 'transfer';

  /// Not a ledger write: the person chose Lent, so the flow opens the loan form instead.
  static const lend = AddedTransaction(amount: 0, type: 'loan');
  bool get isLoanHandoff => type == 'loan';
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

/// Opens the sheet on an existing transfer to change its amount, accounts,
/// date or note. True when it was saved.
Future<bool?> showEditTransfer(BuildContext context, LedgerTransaction txn) =>
    showAppSheet<bool>(context, guardDiscard: true, builder: (_) => AddTransactionSheet(editTransfer: txn));

/// The whole add flow for an entry point (Home, Activity, an account): the
/// sheet, then a toast saying what was added. A transfer's toast has Undo,
/// which deletes it again (the server has no restore, so Undo is the delete).
Future<void> addTransactionFlow(BuildContext context, {String kind = 'expense', String? fromAccountId}) async {
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  Haptics.select();
  final added = await showAddTransaction(context, kind: kind, fromAccountId: fromAccountId);
  if (added == null) return;
  if (added.isLoanHandoff) {
    // Money lent is a loan (who has it, when it comes back, repayments), so the loan form takes over.
    if (!context.mounted) return;
    final loan = await showLoanForm(context);
    if (loan == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Lent ${formatPaise(loan.principal)} to ${loan.counterparty}')));
    return;
  }
  final text = added.isTransfer
      ? 'Moved ${formatPaise(added.amount)}${added.toName == null ? '' : ' to ${added.toName}'}'
      : 'Added ${added.shown ?? formatPaise(added.amount)}';
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        action: added.transferId == null
            ? null
            : SnackBarAction(
                label: 'Undo',
                onPressed: () async {
                  try {
                    await container
                        .read(transfersApiProvider)
                        .delete(added.transferId!, idempotencyKey: newIdempotencyKey());
                    Haptics.success();
                    _refreshLedger(container);
                  } on ApiException catch (e) {
                    Haptics.warn();
                    messenger
                      ..hideCurrentSnackBar()
                      ..showSnackBar(SnackBar(content: Text(transferErrorMessage(e))));
                  }
                },
              ),
      ),
    );
}

/// The same refresh for code that has a container, not a widget ref (the
/// Undo on a toast outlives the sheet).
void _refreshLedger(ProviderContainer c) {
  c.invalidate(accountsProvider);
  c.invalidate(reviewInboxProvider);
  unawaited(c.read(homeProvider.notifier).refresh());
  if (c.exists(activityFeedProvider)) {
    unawaited(c.read(activityFeedProvider.notifier).refresh(quiet: true));
  }
}

/// Refreshes everything a transaction write changes. Realtime does the same
/// a moment later; doing it here makes the acting screen right at once.
void refreshAfterLedgerWrite(WidgetRef ref) {
  ref.invalidate(accountsProvider);
  ref.invalidate(reviewInboxProvider);
  unawaited(ref.read(homeProvider.notifier).refresh());
  if (ref.exists(activityFeedProvider)) {
    unawaited(ref.read(activityFeedProvider.notifier).refresh(quiet: true));
  }
}

/// Add a transaction by hand: the amount is the hero, typed on a keypad that
/// sits under the thumb; Debit, Credit or Transfer recolours the whole sheet.
/// A debit or credit then asks for the account and date as chips, the
/// merchant, and a grid of categories; a transfer asks for From and To and a
/// note. With [editTransfer] it is the edit form of that transfer (the type
/// is fixed). Needs a connection; on a failure the form stays as it is, with
/// the reason above the button.
class AddTransactionSheet extends ConsumerStatefulWidget {
  const AddTransactionSheet({super.key, this.initialKind = 'expense', this.fromAccountId, this.editTransfer});

  /// `expense`, `income` or `transfer`.
  final String initialKind;
  final String? fromAccountId;
  final LedgerTransaction? editTransfer;

  @override
  ConsumerState<AddTransactionSheet> createState() => _AddTransactionSheetState();
}

class _AddTransactionSheetState extends ConsumerState<AddTransactionSheet> {
  late final TxnDraft _draft;
  late String _kind;
  String? _toId;
  int _swaps = 0;

  final _merchantFocus = FocusNode();
  SubmitPhase _phase = SubmitPhase.idle;
  bool _keypad = true;
  int _rejected = 0;
  String? _error;

  // A spend in another currency: the code (null for the base currency) and a
  // rate typed by the person (null: the server's rate is used).
  String? _currency;
  double? _rate;

  // One key for the same values, so a retry after a dropped connection is
  // applied once. Changing anything makes a new key.
  String? _key;
  String? _keyFor;

  // Tags, a split across categories and receipt photos: all optional. The
  // photos are held in memory and uploaded once the transaction exists.
  List<String> _tags = [];
  List<SplitLine>? _split;
  final List<PendingReceipt> _receipts = [];

  // Set once the transaction is saved but a photo did not upload: the form
  // locks and the button retries the photos only.
  String? _createdId;
  String? _uploadLabel;
  AddedTransaction? _addedResult;

  bool get _busy => _phase != SubmitPhase.idle || _createdId != null;

  // A spend in another currency cannot be split (the server refuses it).
  bool get _splitValid =>
      _split != null && _foreign == null && _draft.amount != null && splitIsValid(_split!, _draft.amount!);

  @override
  void initState() {
    super.initState();
    final edit = widget.editTransfer;
    _kind = edit != null ? 'transfer' : widget.initialKind;
    _toId = edit?.transferTo;
    _draft = TxnDraft(
      amount: edit?.amount,
      type: _kind == 'income' ? 'income' : 'expense',
      accountId: edit?.account ?? widget.fromAccountId,
      date: edit?.date.toLocal() ?? DateTime.now(),
      category: '',
      description: edit?.description ?? '',
    )..addListener(_onDraft);
    // The text keyboard and the keypad never share the screen.
    _merchantFocus.addListener(() {
      if (_merchantFocus.hasFocus && _keypad) setState(() => _keypad = false);
    });
  }

  @override
  void dispose() {
    _merchantFocus.dispose();
    _draft.dispose();
    super.dispose();
  }

  bool get _income => _kind == 'income';
  bool get _transfer => _kind == 'transfer';

  /// Lent: not written here; the button hands over to the loan form.
  bool get _lend => _kind == 'lend';
  bool get _editing => widget.editTransfer != null;

  CurrencyTable? get _table => ref.read(currenciesProvider).value;

  /// The base currency cannot hold plain amounts (yen, dinar...): the form adds
  /// nothing rather than send a mis-scaled value.
  bool get _baseBlocked => !_baseSupported(_table);

  /// With no table yet (loading, offline) the remembered base's digits decide.
  static bool _baseSupported(CurrencyTable? t) => t?.baseSupported ?? currencyExponent(baseCurrencyCode) == 2;

  /// The foreign currency being typed in, or null for the base currency (and
  /// always for a transfer, which cannot be foreign).
  String? get _foreign {
    final code = _currency;
    final table = _table;
    if (code == null || _transfer || table == null || code == table.base) return null;
    return code;
  }

  /// Digits after the point for what is being typed.
  int get _exp {
    final f = _foreign;
    if (f == null) return 2;
    return _table?.option(f)?.exponent ?? currencyExponent(f);
  }

  /// The typed amount: base paise, or minor units of the foreign currency.
  int? get _minor => _foreign == null ? _draft.amount : parseToMinor(_draft.amountCtrl.text, _exp);

  /// The rate that will be used: the typed one, else the server's.
  double? get _effectiveRate {
    final f = _foreign;
    return f == null ? null : (_rate ?? _table?.rateOf(f));
  }

  /// What an edit would change, against the transfer as it was opened.
  bool get _changed {
    final e = widget.editTransfer;
    if (e == null) return true;
    return _draft.amount != e.amount ||
        _draft.accountId != e.account ||
        _toId != e.transferTo ||
        _draft.descriptionCtrl.text.trim() != e.description.trim() ||
        !_sameMoment(_draft.date, e.date.toLocal());
  }

  static bool _sameMoment(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  bool get _dirty => _editing
      ? _changed
      : _draft.amountCtrl.text.isNotEmpty ||
            _draft.categoryCtrl.text.trim().isNotEmpty ||
            _draft.descriptionCtrl.text.trim().isNotEmpty ||
            _tags.isNotEmpty ||
            _split != null ||
            _receipts.isNotEmpty;

  void _onDraft() {
    if (!mounted) return;
    SheetDiscardGuard.setDirty(context, _dirty);
    setState(() {});
  }

  bool get _canSave {
    if (_lend) return false;
    if (_busy || _baseBlocked || _minor == null || _minor! <= 0 || _draft.accountId == null) {
      return false;
    }
    // A foreign spend needs a rate from somewhere; the server refuses it otherwise.
    if (_foreign != null && _effectiveRate == null) return false;
    if (_transfer) {
      return _toId != null && _toId != _draft.accountId && _changed;
    }
    // A split brings its own categories; one that no longer adds up blocks
    // the save until it is fixed or removed.
    if (_split != null) return _splitValid;
    return _draft.categoryCtrl.text.trim().isNotEmpty;
  }

  String _signature() =>
      '$_kind|$_foreign|$_rate|$_minor|${_draft.accountId}|$_toId|${_draft.categoryCtrl.text.trim()}|'
      '${_draft.descriptionCtrl.text.trim()}|${_draft.date.toIso8601String()}|${_tags.join(',')}|'
      '${_split?.map((l) => '${l.category}:${l.amount}').join(',')}';

  void _pressKey(String k) {
    final next = applyKeypad(_draft.amountCtrl.text, k, decimals: _exp);
    if (next != _draft.amountCtrl.text) {
      _draft.amountCtrl.text = next;
    } else if (k != '<') {
      // Too many digits or decimals: say no with a shake, not silence.
      Haptics.warn();
      setState(() => _rejected++);
    }
  }

  Future<void> _save() async {
    if (!_canSave) return;
    final sig = _signature();
    if (_keyFor != sig) {
      _keyFor = sig;
      _key = newIdempotencyKey();
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _phase = SubmitPhase.busy;
      _error = null;
    });
    if (_transfer) {
      await _saveTransfer();
      return;
    }
    final foreign = _foreign;
    final minor = _minor!;
    try {
      final split = _splitValid ? _split : null;
      final id = await ref
          .read(transactionsApiProvider)
          .create(
            accountId: _draft.accountId!,
            type: _draft.type,
            amount: foreign == null ? minor : null,
            originalAmount: foreign == null ? null : minor,
            originalCurrency: foreign,
            rate: foreign == null ? null : _rate,
            category: split != null ? split.first.category : _draft.categoryCtrl.text,
            description: _draft.descriptionCtrl.text,
            date: _draft.date,
            tags: _tags,
            splits: split,
            idempotencyKey: _key,
          );
      // The server files integration writes as "unreviewed". These values
      // were just typed by the person, so mark them reviewed. If this call
      // fails the row simply waits in Review: nothing is lost. A split is
      // never queued for review, so there is nothing to confirm.
      if (split == null) {
        try {
          await ref.read(reviewApiProvider).confirm(id, idempotencyKey: newIdempotencyKey());
        } on ApiException {
          // Left for Review.
        }
      }
      if (!mounted) return;
      refreshAfterLedgerWrite(ref);
      _addedResult = AddedTransaction(
        amount: foreign == null
            ? minor
            : (convertToPaise(originalMinor: minor, exponent: _exp, rate: _effectiveRate) ?? 0),
        type: _draft.type,
        shown: foreign == null ? null : formatMinor(minor, foreign, exponent: _exp),
      );
      _createdId = id;
      await _uploadReceiptsAndFinish();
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

  /// Uploads the held photos one by one to the saved transaction, showing
  /// "Uploading photo 1 of 2" on the button. A failure keeps the form open
  /// (locked) with the photo marked, so a retry sends only what is left.
  Future<void> _uploadReceiptsAndFinish() async {
    final id = _createdId!;
    final api = ref.read(txnExtrasApiProvider);
    final todo = [for (final r in _receipts) r];
    var failed = 0;
    for (final (i, r) in todo.indexed) {
      if (!mounted) return;
      setState(() {
        _phase = SubmitPhase.busy;
        _error = null;
        _uploadLabel = todo.length == 1 ? 'Uploading photo…' : 'Uploading photo ${i + 1} of ${todo.length}…';
        r.state = UploadState.uploading;
        r.error = null;
      });
      try {
        await api.uploadReceipt(id, r.bytes, idempotencyKey: r.key);
        if (!mounted) return;
        setState(() => _receipts.remove(r));
      } catch (e) {
        // An ApiException, or anything unexpected: the photo is marked, the
        // transaction is already saved, and the person can retry.
        failed++;
        if (!mounted) return;
        setState(() {
          r.state = UploadState.failed;
          r.error = extrasErrorMessage(e, what: 'receipts');
        });
      }
    }
    if (!mounted) return;
    if (failed > 0) {
      Haptics.warn();
      setState(() {
        _phase = SubmitPhase.idle;
        _uploadLabel = null;
        _error = failed == 1
            ? "The transaction is saved, but a photo didn't upload. ${_receipts.firstWhere((r) => r.error != null).error ?? ''}"
            : "The transaction is saved, but $failed photos didn't upload.";
      });
      return;
    }
    Haptics.success();
    SheetDiscardGuard.setDirty(context, false);
    setState(() {
      _phase = SubmitPhase.done;
      _error = null;
    });
    await Future<void>.delayed(doneHold(context));
    if (mounted) Navigator.of(context).pop(_added());
  }

  AddedTransaction _added() => _addedResult!;

  void _skipUploads() {
    SheetDiscardGuard.setDirty(context, false);
    Navigator.of(context).pop(_added());
  }

  Future<void> _addReceipt() async {
    final bytes = await pickReceiptPhoto(context, ref, onError: (m) => setState(() => _error = m));
    if (bytes == null || !mounted) return;
    setState(() {
      _error = null;
      _receipts.add(PendingReceipt(bytes));
    });
    SheetDiscardGuard.setDirty(context, true);
  }

  Future<void> _removeReceipt(int i) async {
    final ok = await confirmDestructive(
      context,
      title: 'Remove this photo?',
      body: "It won't be added to the transaction.",
      action: 'Remove',
    );
    if (!ok || !mounted) return;
    setState(() => _receipts.removeAt(i));
  }

  Future<void> _editTags() async {
    final next = await showTagsSheet(context, _tags);
    if (next != null && mounted) {
      setState(() => _tags = next);
      SheetDiscardGuard.setDirty(context, _dirty);
    }
  }

  Future<void> _editSplit() async {
    final total = _draft.amount;
    if (total == null || total <= 0) {
      setState(() => _error = 'Enter the amount first, then split it.');
      return;
    }
    final next = await showSplitEditor(
      context,
      total: total,
      initial: _split ?? const [],
      firstCategory: _draft.categoryCtrl.text.trim().isEmpty ? null : _draft.categoryCtrl.text.trim(),
    );
    if (next != null && mounted) {
      setState(() {
        _split = next;
        _error = null;
      });
      SheetDiscardGuard.setDirty(context, true);
    }
  }

  Future<void> _saveTransfer() async {
    final api = ref.read(transfersApiProvider);
    final edit = widget.editTransfer;
    try {
      String? id;
      if (edit == null) {
        final made = await api.create(
          fromAccountId: _draft.accountId!,
          toAccountId: _toId!,
          amount: _draft.amount!,
          date: _draft.date,
          description: _draft.descriptionCtrl.text,
          idempotencyKey: _key,
        );
        id = made.id;
        // Typed by the person, so file it as reviewed; if this fails the row
        // waits in Review, nothing is lost.
        try {
          await ref.read(reviewApiProvider).confirm(id, idempotencyKey: newIdempotencyKey());
        } on ApiException {
          // Left for Review.
        }
      } else {
        await api.update(
          edit.id,
          fromAccountId: _draft.accountId != edit.account ? _draft.accountId : null,
          toAccountId: _toId != edit.transferTo ? _toId : null,
          amount: _draft.amount != edit.amount ? _draft.amount : null,
          date: !_sameMoment(_draft.date, edit.date.toLocal()) ? _draft.date : null,
          description: _draft.descriptionCtrl.text.trim() != edit.description.trim()
              ? _draft.descriptionCtrl.text
              : null,
          idempotencyKey: _key,
        );
      }
      Haptics.success();
      if (!mounted) return;
      refreshAfterLedgerWrite(ref);
      SheetDiscardGuard.setDirty(context, false);
      setState(() => _phase = SubmitPhase.done);
      final accounts = ref.read(accountsProvider).value ?? const <Account>[];
      final toName = accounts.where((a) => a.id == _toId).firstOrNull?.name;
      final result = edit == null
          ? AddedTransaction(amount: _draft.amount!, type: 'transfer', transferId: id, toName: toName)
          : true;
      await Future<void>.delayed(doneHold(context));
      if (mounted) Navigator.of(context).pop(result);
    } on ApiException catch (e) {
      Haptics.warn();
      if (mounted) {
        setState(() {
          _phase = SubmitPhase.idle;
          _error = transferErrorMessage(e);
        });
      }
    }
  }

  /// Choosing a currency re-reads what was typed: a yen amount has no
  /// decimals, so extra digits are dropped rather than silently kept.
  Future<void> _pickCurrency(CurrencyTable table) async {
    final choice = await showCurrencyPicker(context, table: table, selected: _currency ?? table.base);
    final code = choice?.code;
    if (code == null || !mounted) return;
    final next = code == table.base ? null : code;
    if (next == _currency) return;
    final exp = next == null ? 2 : (table.option(next)?.exponent ?? currencyExponent(next));
    final typed = _draft.amountCtrl.text;
    final dot = typed.indexOf('.');
    setState(() {
      _currency = next;
      _rate = null;
      _error = null;
      // A spend in another currency cannot be split.
      if (next != null) _split = null;
    });
    if (dot >= 0) {
      final kept = exp == 0 ? typed.substring(0, dot) : typed.substring(0, (dot + 1 + exp).clamp(0, typed.length));
      if (kept != typed) _draft.amountCtrl.text = kept;
    }
  }

  Future<void> _pickRate(CurrencyTable table) async {
    final f = _foreign;
    if (f == null) return;
    final choice = await showRateSheet(context, code: f, base: table.base, serverRate: table.rateOf(f), current: _rate);
    if (choice == null || !mounted) return;
    setState(() {
      _rate = choice.rate;
      _error = null;
    });
  }

  void _setKind(String kind) {
    if (_kind == kind) return;
    if (kind == 'lend') {
      // Nothing typed is lost: going back to Spent, Received or Moved finds the form as it was.
      FocusScope.of(context).unfocus();
      setState(() {
        _kind = kind;
        _error = null;
      });
      return;
    }
    final was = _kind == 'lend' ? _draft.type : _kind;
    // A transfer is always in the base currency.
    if (kind == 'transfer') _currency = null;
    // A category chosen for a debit is not one for a credit.
    if (kind != 'transfer' && was != 'transfer' && was != kind) _draft.categoryCtrl.clear();
    if (kind != 'transfer') _draft.type = kind;
    setState(() {
      _kind = kind;
      _error = null;
      // Only an expense can be split.
      if (kind != 'expense') _split = null;
    });
  }

  /// Picking the account already on the other end swaps the two, so the
  /// two ends are never the same.
  Future<void> _pickEnd(List<Account> accounts, {required bool from}) async {
    final choice = await showAccountPicker(
      context,
      accounts: accounts,
      selectedId: from ? _draft.accountId : _toId,
      title: from ? 'Move money from' : 'Move money to',
    );
    final id = choice?.id;
    if (id == null) return;
    final other = from ? _toId : _draft.accountId;
    final mine = from ? _draft.accountId : _toId;
    final newOther = id == other ? mine : other;
    _draft.accountId = from ? id : newOther;
    setState(() => _toId = from ? newOther : id);
  }

  void _swapEnds() {
    final a = _draft.accountId;
    _draft.accountId = _toId;
    setState(() {
      _toId = a;
      _swaps++;
    });
  }

  void _handOffToLoan() {
    Haptics.select();
    SheetDiscardGuard.setDirty(context, false);
    Navigator.of(context).pop(AddedTransaction.lend);
  }

  Future<void> _pickDate() async {
    final picked = await pickTxnDate(context, _draft.date);
    if (picked != null) _draft.date = picked;
  }

  Future<void> _pickAccount(List<Account> accounts) async {
    final choice = await showAccountPicker(context, accounts: accounts, selectedId: _draft.accountId);
    if (choice?.id != null) _draft.accountId = choice!.id;
  }

  String _dateLabel() {
    final d = _draft.date;
    final now = DateTime.now();
    bool same(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
    if (same(d, now)) return 'Today';
    if (same(d, now.subtract(const Duration(days: 1)))) return 'Yesterday';
    return DateFormat('d MMM y').format(d);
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
      semanticLabel: 'Date, ${DateFormat.yMMMMd().format(_draft.date)}',
      onTap: _busy ? null : _pickDate,
      fill: _panelChip,
    );
    if (MediaQuery.textScalerOf(context).scale(1) > 1.3) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          account,
          const SizedBox(height: AppSpace.s),
          date,
        ],
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(child: account),
        const SizedBox(width: AppSpace.s),
        date,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final c = context.colors;
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    if (_draft.accountId == null && accounts.isNotEmpty) {
      // First account until the person picks another.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _draft.accountId == null) {
          _draft.accountId = accounts.first.id;
        }
      });
    }
    if (_transfer && _toId == null && accounts.length > 1) {
      // The first other account until the person picks one.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _toId != null) return;
        final other = accounts.where((a) => a.id != _draft.accountId).firstOrNull;
        if (other != null) setState(() => _toId = other.id);
      });
    }
    final current = accounts.where((a) => a.id == _draft.accountId).firstOrNull;
    final toAccount = accounts.where((a) => a.id == _toId).firstOrNull;
    // A transfer is graphite, never red or green: the figure and the button
    // are plain ink on the sheet.
    final tint = _transfer ? c.ink : txnTint(context, _income);
    final raw = _draft.amountCtrl.text;
    final table = ref.watch(currenciesProvider).value;
    final foreign = _foreign;
    final minor = _minor;
    final invalid = raw.isNotEmpty && minor == null;
    final tooLarge = invalid && parseToMinor(raw, _exp, capped: false) != null;
    final blocked = !_baseSupported(table);
    final amountLabel = minor == null
        ? 'Amount, not set'
        : 'Amount, ${foreign == null ? spokenPaise(minor) : spokenMinor(minor, foreign, exponent: _exp)}';

    final hint = switch (_kind) {
      'income' => 'What was it for?',
      'transfer' => 'What was it for? (optional)',
      _ => 'What was it for?',
    };

    final section = _lend
        ? const LendHandOff(key: ValueKey('lend'))
        : _transfer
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
              CategoryGrid(
                options: _income ? incomeCategories : expenseCategories,
                controller: _draft.categoryCtrl,
                enabled: !_busy,
              ),
              const SizedBox(height: AppSpace.l),
              ExtrasBar(
                tags: _tags,
                split: _split,
                splitValid: _splitValid,
                canSplit: !_income && _foreign == null,
                receipts: _receipts,
                hidden: ref.watch(balanceHiddenProvider),
                enabled: !_busy,
                onTags: _editTags,
                onSplit: _editSplit,
                onAddReceipt: _addReceipt,
                onRemoveReceipt: _removeReceipt,
                onOpenReceipt: (i) => showReceiptViewer(
                  context,
                  photos: [for (final r in _receipts) ViewerPhoto.memory(r.bytes)],
                  initial: i,
                ),
              ),
            ],
          );

    return Column(
      children: [
        SheetHeader(
          title: _editing ? 'Edit transfer' : 'New entry',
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
                child: _keypad && !_lend
                    ? AmountKeypad(onKey: _pressKey, enabled: !_busy)
                    : const SizedBox(width: double.infinity),
              ),
              if (_error != null) InlineMessage(message: _error!, icon: Icons.error_outline, warn: true),
              if (blocked && !_lend)
                InlineMessage(
                  key: const Key('baseBlocked'),
                  message:
                      'Your currency (${table?.base ?? baseCurrencyCode}) cannot be used for amounts from the app yet. Add this in the web app.',
                  icon: Icons.error_outline,
                  warn: true,
                ),
              if (_lend)
                const SizedBox.shrink()
              else if (accounts.isEmpty)
                Text('Add an account in the web app first.', textAlign: TextAlign.center, style: tt.bodySmall)
              else if (_transfer && accounts.length < 2)
                Text(
                  'A transfer needs two accounts. Add another in the web app first.',
                  textAlign: TextAlign.center,
                  style: tt.bodySmall,
                ),
              if (_lend)
                SheetPrimaryButton(
                  key: const Key('continueToLoan'),
                  label: 'Continue to loan',
                  busyLabel: 'Opening…',
                  onPressed: _handOffToLoan,
                )
              else if (_createdId != null) ...[
                SheetPrimaryButton(
                  label: 'Try uploading again',
                  busyLabel: _uploadLabel ?? 'Uploading…',
                  phase: _phase,
                  onPressed: _phase == SubmitPhase.idle ? _uploadReceiptsAndFinish : null,
                ),
                if (_phase == SubmitPhase.idle)
                  TextButton(onPressed: _skipUploads, child: const Text('Done without the photos')),
              ] else
                SheetPrimaryButton(
                  label: _editing
                      ? 'Save changes'
                      : (_transfer ? 'Move money' : (_income ? 'Add income' : 'Add expense')),
                  busyLabel: _uploadLabel ?? (_editing ? 'Saving…' : (_transfer ? 'Moving…' : 'Adding…')),
                  phase: _phase,
                  onPressed: _canSave ? _save : null,
                ),
            ],
            body: ListView(
              padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.xs, AppSpace.gutter, AppSpace.l),
              children: [
                _GrowIn(
                  child: _lend
                      ? const SizedBox(width: double.infinity)
                      : EntryPanel(
                          tint: tint,
                          top: _transfer
                              ? Center(
                                  child: InfoChip(
                                    icon: LucideIcons.calendar,
                                    label: _dateLabel(),
                                    semanticLabel: 'Date, ${DateFormat.yMMMMd().format(_draft.date)}',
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
                            symbol: foreign == null ? null : currencySymbol(foreign),
                            rejected: _rejected,
                            semanticLabel: amountLabel,
                            semanticHint: _keypad ? 'Keypad open' : 'Double tap to edit',
                            onTap: _busy
                                ? null
                                : () {
                                    _merchantFocus.unfocus();
                                    setState(() => _keypad = !_keypad);
                                  },
                            below: invalid
                                ? Text(
                                    tooLarge
                                        ? 'That is more than can be saved in one amount'
                                        : _exp == 0
                                        ? 'Enter a whole amount like 1500'
                                        : (_exp == 3
                                              ? 'Enter an amount like 2.500'
                                              : 'Enter an amount like 250 or 250.50'),
                                    textAlign: TextAlign.center,
                                    style: tt.bodySmall?.copyWith(color: c.expense),
                                  )
                                : null,
                          ),
                          under: !_transfer && table != null && table.currencies.length > 1 && !blocked
                              ? _CurrencyStrip(
                                  table: table,
                                  foreign: foreign,
                                  minor: minor,
                                  exponent: _exp,
                                  rate: _effectiveRate,
                                  typedRate: _rate != null,
                                  busy: _busy,
                                  onPickCurrency: () => _pickCurrency(table),
                                  onPickRate: () => _pickRate(table),
                                )
                              : null,
                          note: TextField(
                            key: const Key('entryNote'),
                            controller: _draft.descriptionCtrl,
                            focusNode: _merchantFocus,
                            enabled: !_busy,
                            textCapitalization: TextCapitalization.sentences,
                            textInputAction: TextInputAction.done,
                            decoration: InputDecoration(
                              hintText: hint,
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
                if (!_editing) ...[
                  const SizedBox(height: AppSpace.m),
                  KindSwitch(kind: _kind, enabled: !_busy, onChanged: _setKind),
                ],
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

/// Under the amount: the currency chip, and for a foreign spend what it comes
/// to in the base currency right now ("≈ ₹1,041.67"), the rate used and where
/// it came from, with a Rate chip to type your own. No rate at all says so
/// instead of guessing, and the Add button waits.
class _CurrencyStrip extends StatelessWidget {
  const _CurrencyStrip({
    required this.table,
    required this.foreign,
    required this.minor,
    required this.exponent,
    required this.rate,
    required this.typedRate,
    required this.busy,
    required this.onPickCurrency,
    required this.onPickRate,
  });
  final CurrencyTable table;
  final String? foreign;
  final int? minor;
  final int exponent;
  final double? rate;
  final bool typedRate;
  final bool busy;
  final VoidCallback onPickCurrency;
  final VoidCallback onPickRate;

  String _rateNote() {
    final f = foreign!;
    final r = rate;
    if (r == null) return 'No rate for $f right now. Tap Rate and type the one you were charged.';
    final line = rateLabel(f, r, table.base);
    if (typedRate) return '$line · your rate';
    final d = table.rateDate;
    if (table.stale && d != null) return '$line · rate from ${DateFormat('d MMM').format(d.toLocal())}';
    return line;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final code = foreign ?? table.base;
    final preview = foreign == null || minor == null
        ? null
        : convertToPaise(originalMinor: minor!, exponent: exponent, rate: rate);
    return Column(
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          spacing: AppSpace.s,
          runSpacing: AppSpace.s,
          children: [
            InfoChip(
              key: const Key('currencyChip'),
              icon: LucideIcons.coins,
              label: '${currencySymbol(code).trim()} $code',
              semanticLabel: 'Currency, $code. Change currency',
              trailing: Icon(LucideIcons.chevronDown, size: 14, color: c.ink3),
              onTap: busy ? null : onPickCurrency,
            ),
            if (foreign != null)
              InfoChip(
                key: const Key('rateChip'),
                icon: LucideIcons.arrowRightLeft,
                label: typedRate ? 'Your rate' : 'Rate',
                semanticLabel: rate == null
                    ? 'Exchange rate, not set. Set rate'
                    : 'Exchange rate, ${rateLabel(foreign!, rate!, table.base)}. Change rate',
                onTap: busy ? null : onPickRate,
              ),
          ],
        ),
        if (foreign != null) ...[
          const SizedBox(height: AppSpace.s),
          if (preview != null)
            // Not a live region on purpose: it would read the preview out again after every digit typed.
            Semantics(
              label: 'About ${spokenPaise(preview)}',
              excludeSemantics: true,
              child: Text('≈ ${formatPaise(preview)}', textAlign: TextAlign.center, style: t.titleSmall),
            ),
          Text(
            _rateNote(),
            key: const Key('rateNote'),
            textAlign: TextAlign.center,
            style: t.bodySmall?.copyWith(color: rate == null ? c.expense : null),
          ),
        ],
      ],
    );
  }
}

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/account_identity.dart';
import '../../core/accounts.dart' show placeNewAccount;
import '../../core/api/models.dart';
import '../../core/api/transactions_api.dart';
import '../../core/api/uuid.dart';
import '../../core/categories.dart';
import '../../core/dates.dart';
import '../../core/labels.dart';
import '../../core/money.dart';
import '../../core/money_display.dart';
import '../../core/offline/drafts.dart';
import '../../core/offline/pending_writes.dart';
import '../../core/offline/save_runner.dart';
import '../../core/providers.dart';
import '../../core/offline/write_recorder.dart';
import '../../shared/account_picker.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets/keypad.dart';
import '../../shared/widgets/messages.dart';
import '../../shared/widgets/needs_account.dart';
import '../../theme/tokens.dart';
import '../accounts/account_sheet.dart' show showAccountSheet;
import '../review/txn_form.dart' show pickTxnDate;
import 'txn_category_grid.dart';
import 'txn_entry_panel.dart';
import 'txn_kind_switch.dart';
import 'txn_sheet_parts.dart';
import 'txn_submit_button.dart';
import 'add_transaction_flow.dart';

part 'add_transaction_draft.dart';
part 'add_transaction_actions.dart';
part 'add_transaction_chips.dart';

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

  /// The id of a create that timed out after it was sent: it may have landed, so it is kept for the next try.
  String? _unknownId;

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
      if (_noteFocus.hasFocus && _keypad) {
        setState(() => _keypad = false);
        // The scroll keypad above the note (large text) collapses: keep the focused field in view afterwards.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final ctx = _noteFocus.context;
          if (mounted && ctx != null && ctx.mounted) {
            Scrollable.ensureVisible(
              ctx,
              duration: Motion.of(context, Motion.base),
              curve: Motion.settle,
              alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
            );
          }
        });
      }
    });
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




  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final c = context.colors;
    _keepDraft();
    final accountsState = ref.watch(accountsProvider);
    final accounts = accountsState.value ?? const <Account>[];
    // Said only once the accounts have loaded: while they load or after a failure there is nothing to claim.
    final needsAccount = !accountsState.hasValue || accountsState.hasError
        ? null
        : accounts.isEmpty
        ? 'Add an account first.'
        : (_transfer && accounts.length < 2 ? 'A transfer needs two accounts. Add another first.' : null);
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
    final raw = _amountCtrl.text;
    final amount = _amount;
    final invalid = raw.isNotEmpty && amount == null;
    final amountLabel = amount == null ? 'Amount, not set' : 'Amount, ${spokenPaise(amount)}';

    // Above 1.3x text a pinned keypad would leave the scroll about 10 dp: it moves into the scroll under the amount
    // panel and only the primary button stays pinned. At 1x it is pinned as before (no layout shift).
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;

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
                child: _keypad && !large
                    ? AmountKeypad(onKey: _pressKey, enabled: !_busy)
                    : const SizedBox(width: double.infinity),
              ),
              if (_restorable != null)
                InlineMessage(
                  key: const Key('restoreDraft'),
                  message: 'Restore unsaved entry?',
                  icon: LucideIcons.rotateCcw,
                  action: Wrap(
                    children: [
                      TextButton(onPressed: _restoreDraft, child: const Text('Restore')),
                      TextButton(onPressed: _dropDraft, child: const Text('Discard')),
                    ],
                  ),
                ),
              if (_error != null) InlineMessage(message: _error!, icon: LucideIcons.circleAlert, warn: true),
              if (_offline != null)
                InlineMessage(
                  key: const Key('saveOffline'),
                  message: _offline!.unknown
                      ? "The connection dropped while saving. It may have gone through; keep it and it's checked when you're back online."
                      : "You're offline. Your entry is still here.",
                  icon: LucideIcons.cloudOff,
                  action: TextButton(
                    key: const Key('saveWhenBack'),
                    onPressed: _queue,
                    // The sheet's main action while offline, so it keeps the ember rather than the ink default.
                    style: TextButton.styleFrom(foregroundColor: c.link, textStyle: const TextStyle(fontWeight: FontWeight.w600)),
                    child: const Text('Save when connection is back'),
                  ),
                ),
              if (needsAccount != null) NeedsAccount(message: needsAccount, onAdd: _busy ? null : _addAccount),
              SheetPrimaryButton(
                label: _offline != null
                    ? 'Try again'
                    : (_editing ? 'Save changes' : (_transfer ? 'Move money' : (_income ? 'Add money in' : 'Add spending'))),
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
                // One fixed slot, so the children after it keep their place (and state) when the keypad comes and goes.
                _GrowIn(
                  child: large && _keypad
                      ? Column(
                          children: [
                            const SizedBox(height: AppSpace.m),
                            AmountKeypad(key: const Key('scrollKeypad'), onKey: _pressKey, enabled: !_busy),
                          ],
                        )
                      : const SizedBox(width: double.infinity),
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

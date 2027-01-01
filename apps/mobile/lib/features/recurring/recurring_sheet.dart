import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/accounts.dart' show placeNewAccount;
import '../../core/api/api_error.dart';
import '../../core/api/models.dart';
import '../../core/api/recurring_api.dart';
import '../../core/api/transactions_api.dart' show localDateOf;
import '../../core/api/uuid.dart';
import '../../core/categories.dart';
import '../../core/money.dart';
import '../../core/offline/drafts.dart';
import '../../core/offline/pending_writes.dart';
import '../../core/offline/sheet_draft.dart';
import '../../core/offline/save_runner.dart';
import '../../core/providers.dart' show accountsProvider;
import '../../core/recurring.dart';
import '../../shared/account_picker.dart';
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/restore_draft_notice.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/skeleton.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets/messages.dart';
import '../../shared/widgets/needs_account.dart';
import '../../shared/widgets/pills.dart';
import '../../shared/widgets/rows.dart';
import '../../theme/tokens.dart';
import '../accounts/account_sheet.dart' show showAccountSheet;
import '../activity/txn_category_grid.dart';
import '../activity/txn_kind_switch.dart';
import 'recurring_row.dart' show seriesName;
import '../../core/dates.dart';
import 'recurring_date_picker.dart';

part 'recurring_sheet_actions.dart';
part 'recurring_sheet_pickers.dart';
part 'recurring_sheet_draft.dart';

/// Opens the sheet to add a series (when [series] is null) or edit one. True when something changed.
///
/// [draft] and [pendingId] reopen a save that was kept for later and refused ("Couldn't save, tap to fix"): the values
/// come back, and the waiting entry leaves the list once this saves.
Future<bool?> showRecurringSheet(
  BuildContext context, {
  RecurringSeries? series,
  Map<String, Object?>? draft,
  String? pendingId,
}) => showAppSheet<bool>(
  context,
  detents: false,
  builder: (_) => RecurringSheet(series: series, draft: draft, pendingId: pendingId),
);

/// "Couldn't save, tap to fix" on a kept recurring save: the sheet opens again with what was typed (on the latest row
/// after "Changed on another device"). False when the series it edited can no longer be found.
Future<bool> reopenRecurringDraft(BuildContext context, PendingWrite item) async {
  final draft = item.draft;
  if (draft == null) return false;
  final container = ProviderScope.containerOf(context, listen: false);
  RecurringSeries? base;
  final editId = draft['editId'];
  if (editId is String) {
    final current = item.current;
    if (current != null) {
      base = RecurringSeries.fromJson(current);
    } else {
      final all = await container.read(recurringProvider.future);
      base = all.where((x) => x.id == editId).firstOrNull;
    }
    if (base == null) return false;
  }
  if (!context.mounted) return false;
  await showRecurringSheet(context, series: base, draft: draft, pendingId: item.id);
  return true;
}

/// Add or edit a bill (a series): Spent, Received or Moved, the amount, account, category (or To account), payee, "Repeats
/// every N units", a start date, an optional end date and whether it adds itself. Editing also offers Pause or
/// Resume and Delete (asks first; no undo). Checks like the web before sending; field problems the server finds
/// show under their field. Needs a connection.
class RecurringSheet extends ConsumerStatefulWidget {
  const RecurringSheet({super.key, this.series, this.draft, this.pendingId});
  final RecurringSeries? series;

  /// Values to start from (a refused pending save being fixed).
  final Map<String, Object?>? draft;

  /// The pending entry this sheet replaces: removed once saved or kept again.
  final String? pendingId;

  @override
  ConsumerState<RecurringSheet> createState() => _RecurringSheetState();
}

class _RecurringSheetState extends ConsumerState<RecurringSheet> {
  late String _kind = widget.series?.type ?? 'expense';
  String? _accountId;
  String? _toId;
  String? _categoryId;
  late String _unit = widget.series?.unit ?? 'month';
  late DateTime _start = _parse(widget.series?.startDate) ?? _today();
  late DateTime? _end = _parse(widget.series?.endDate);
  late bool _autoPost = widget.series?.autoPost ?? false;
  late final TextEditingController _amount = TextEditingController(
    text: widget.series == null ? '' : paiseToInput(widget.series!.amount),
  );
  late final TextEditingController _payee = TextEditingController(
    text: widget.series?.payee ?? '',
  );
  late final TextEditingController _every = TextEditingController(
    text: '${widget.series?.every ?? 1}',
  );
  SavePhase _phase = SavePhase.idle;
  String? _error;
  Map<String, String> _issues = const {};
  int _shake = 0;

  /// The new series' id, made once per sheet: a retry of the same save returns the same series.
  String _id = newUuidV7();

  /// Kept from initState: `ref` must not be used in dispose.
  late final DraftStore _drafts;
  late final SheetDraft _draft;

  /// A draft from before (an app kill): "Restore unsaved entry?".
  Map<String, Object?>? _restorable;

  /// Over 3 seconds into a save: "Weak connection, still saving…".
  bool _slow = false;

  /// A save that could not reach the server: "Save when connection is back".
  SaveOffline<Object?>? _offline;


  bool get _editing => widget.series != null;
  bool get _busy => _phase != SavePhase.idle;
  bool get _transfer => _kind == 'transfer';
  int? get _everyN => int.tryParse(_every.text);

  @override
  void initState() {
    super.initState();
    final s = widget.series;
    _accountId = s?.accountId;
    _toId = s?.toAccountId;
    _categoryId = s?.categoryId;
    _drafts = ref.read(draftStoreProvider);
    _draft = SheetDraft(_drafts, _draftName);
    for (final c in [_amount, _payee, _every]) {
      c.addListener(_keepDraft);
    }
    final draft = widget.draft;
    if (draft != null) {
      _applyDraft(draft);
    } else {
      // A draft left by an app kill: offered, never applied on its own.
      _draft.found().then((v) {
        if (mounted && v != null) setState(() => _restorable = v);
      });
    }
  }

  @override
  void dispose() {
    // Closed on purpose (saved, cancelled, kept for later): nothing to restore. An app kill never gets here.
    _draft.drop();
    _amount.dispose();
    _payee.dispose();
    _every.dispose();
    super.dispose();
  }


  @override
  Widget build(BuildContext context) {
    _keepDraft();
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final accountsState = ref.watch(accountsProvider);
    final accounts = accountsState.value ?? const <Account>[];
    // Said only once the accounts have loaded: while they load or after a failure there is nothing to claim.
    final needsAccount = !accountsState.hasValue || accountsState.hasError
        ? null
        : accounts.isEmpty
        ? 'Add an account first.'
        : (_transfer && accounts.length < 2 ? 'Moving money needs two accounts. Add another first.' : null);
    if (_accountId == null && accounts.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _accountId == null) {
          setState(() => _accountId = accounts.first.id);
        }
      });
    }
    final account = accounts.where((a) => a.id == _accountId).firstOrNull;
    final toAccount = accounts.where((a) => a.id == _toId).firstOrNull;
    final n = _everyN ?? 1;
    final s = widget.series;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    String unitLabel(String u) {
      final word = switch (u) {
        'day' => 'Day',
        'week' => 'Week',
        'month' => 'Month',
        _ => 'Year',
      };
      return n == 1 ? word : '${word}s';
    }

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: _editing ? 'Edit bill' : 'New bill',
            leading: SheetAction(
              'Cancel',
              onPressed: _busy ? null : () => Navigator.of(context).pop(false),
            ),
          ),
          Flexible(
            child: ScrollFade(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  AppSpace.gutter,
                  0,
                  AppSpace.gutter,
                  // The scroll fades into the pinned bar: leave room so the last control clears the fade.
                  large ? AppSpace.xl : AppSpace.m,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_restorable != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpace.m),
                        child: RestoreDraftNotice(onRestore: _restoreDraft, onDiscard: _dropDraft),
                      ),
                    KindSwitch(
                      kind: _kind,
                      enabled: !_busy,
                      neutral: true,
                      onChanged: _setKind,
                    ),
                    const SizedBox(height: AppSpace.m),
                    HeroAmountField(
                      fieldKey: const ValueKey('recurring-amount'),
                      controller: _amount,
                      semanticLabel: 'Amount',
                      enabled: !_busy,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                      ],
                      onChanged: (_) {
                        setState(() {});
                        _touch('amount');
                      },
                    ),
                    Center(child: _fieldError('amount')),
                    const SizedBox(height: AppSpace.m),
                    GroupedSection(
                      dividerIndent: AppSpace.gutter,
                      children: [
                        AccountFieldRow(
                          key: const Key('recurring-account'),
                          label: _transfer ? 'From account' : 'Account',
                          account: account,
                          onTap: _busy || accounts.isEmpty
                              ? null
                              : () => _pickAccount(accounts, to: false),
                        ),
                        if (_transfer)
                          AccountFieldRow(
                            key: const Key('recurring-to-account'),
                            label: 'To account',
                            account: toAccount,
                            onTap: _busy || accounts.length < 2
                                ? null
                                : () => _pickAccount(accounts, to: true),
                          ),
                      ],
                    ),
                    _fieldError('accountId'),
                    _fieldError('toAccountId'),
                    if (needsAccount != null)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpace.xs),
                        child: NeedsAccount(
                          message: needsAccount,
                          alignment: WrapAlignment.start,
                          onAdd: _busy ? null : _addAccount,
                        ),
                      ),
                    if (!_transfer) ...[
                      const SizedBox(height: AppSpace.l),
                      _categories(ref.watch(categoriesProvider)),
                      _fieldError('categoryId'),
                    ],
                    const SizedBox(height: AppSpace.l),
                    TextField(
                      key: const Key('recurringPayee'),
                      controller: _payee,
                      enabled: !_busy,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        hintText: _transfer
                            ? 'What is it for? (optional)'
                            : (_kind == 'income'
                                  ? 'From whom? (optional)'
                                  : 'Paid to? (optional)'),
                        prefixIcon: const Icon(LucideIcons.store, size: 18),
                      ),
                    ),
                    _fieldError('payee'),
                    const SizedBox(height: AppSpace.l),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Repeats every',
                            style: t.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpace.s),
                        SizedBox(
                          width: 76,
                          child: TextField(
                            key: const Key('recurringEvery'),
                            controller: _every,
                            enabled: !_busy,
                            textAlign: TextAlign.center,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(3),
                            ],
                            onChanged: (_) {
                              setState(() {});
                              _touch('every');
                            },
                          ),
                        ),
                      ],
                    ),
                    _fieldError('every'),
                    const SizedBox(height: AppSpace.m),
                    // Four pills stack into a clipped column above 1.3x text: one dropdown there.
                    if (large)
                      Semantics(
                        label: 'Repeat unit',
                        child: DropdownButtonFormField<String>(
                          key: const Key('recurringUnit'),
                          initialValue: _unit,
                          isExpanded: true,
                          icon: const Icon(LucideIcons.chevronDown, size: 18),
                          decoration: const InputDecoration(),
                          items: [for (final u in recurringUnits) DropdownMenuItem(value: u, child: Text(unitLabel(u)))],
                          onChanged: _busy
                              ? null
                              : (u) {
                                  if (u != null) setState(() => _unit = u);
                                },
                        ),
                      )
                    else
                      SegmentedPills<String>(
                        form: true,
                        values: recurringUnits,
                        labelOf: unitLabel,
                        selected: _unit,
                        onChanged: (u) {
                          if (!_busy) setState(() => _unit = u);
                        },
                      ),
                    const SizedBox(height: AppSpace.m),
                    GroupedSection(
                      dividerIndent: AppSpace.gutter,
                      children: [
                        ListRow(
                          title: 'Starts',
                          leading: const RowIcon(
                            LucideIcons.calendar,
                            color: RowColors.indigo,
                          ),
                          value: shortDay(_start, now: zonedNowOf(context)),
                          chevron: true,
                          onTap: _busy ? null : _pickStart,
                        ),
                        ListRow(
                          title: 'Ends',
                          leading: const RowIcon(
                            LucideIcons.calendarX,
                            color: RowColors.graphite,
                          ),
                          value: _end == null ? 'Never' : shortDay(_end!, now: zonedNowOf(context)),
                          chevron: true,
                          onTap: _busy ? null : _pickEnd,
                        ),
                      ],
                    ),
                    _fieldError('startDate'),
                    _fieldError('endDate'),
                    const SizedBox(height: AppSpace.m),
                    GroupedSection(
                      dividerIndent: AppSpace.gutter,
                      children: [
                        ListRow(
                          title: 'Add it by itself when due',
                          subtitle: _autoPost
                              ? 'Trace adds it on the due date without asking.'
                              : 'Off: it shows as due and waits for you to tap Add.',
                          trailing: Switch(
                            key: const Key('recurringAutoPost'),
                            value: _autoPost,
                            onChanged: _busy
                                ? null
                                : (v) => setState(() => _autoPost = v),
                          ),
                        ),
                      ],
                    ),
                    AnimatedSize(
                      duration: Motion.of(context, Motion.base),
                      curve: Motion.settle,
                      alignment: Alignment.topCenter,
                      child: _error == null
                          ? const SizedBox(width: double.infinity)
                          : Padding(
                              padding: const EdgeInsets.only(top: AppSpace.m),
                              child: Shake(
                                trigger: _shake,
                                child: InlineMessage(
                                  message: _error!,
                                  icon: LucideIcons.circleAlert,
                                  warn: true,
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpace.gutter,
              AppSpace.s,
              AppSpace.gutter,
              AppSpace.s,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_slow && _busy)
                  const Padding(
                    padding: EdgeInsets.only(bottom: AppSpace.s),
                    child: InlineMessage(message: 'Weak connection, still saving…', icon: LucideIcons.cloud),
                  ),
                if (_offline != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpace.s),
                    child: InlineMessage(
                      key: const Key('saveOffline'),
                      icon: LucideIcons.cloudOff,
                      message: "You're offline. What you typed is still here.",
                      action: TextButton(onPressed: _queue, child: const Text('Save when connection is back')),
                    ),
                  ),
                // One line says what is missing; the slot is always two lines tall ([HelperLineSlot]), so the button never jumps.
                HelperLineSlot(
                  key: const Key('recurringMissingSlot'),
                  textKey: const Key('recurringMissing'),
                  text: _busy || _offline != null ? null : _missing,
                ),
                ProgressButton(
                  label: _offline != null ? 'Try again' : (_editing ? 'Save' : 'Add'),
                  phase: _phase,
                  onPressed: _offline == null && _missing != null ? null : _save,
                ),
                if (_editing && s != null) ...[
                  const SizedBox(height: AppSpace.xs),
                  Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      if (s.nextDue != null)
                        TextButton(
                          key: const Key('recurringPause'),
                          onPressed: _busy ? null : _togglePause,
                          child: Text(s.paused ? 'Resume' : 'Pause'),
                        ),
                      TextButton(
                        key: const Key('recurringDelete'),
                        onPressed: _busy ? null : _delete,
                        style: TextButton.styleFrom(foregroundColor: c.expense),
                        child: const Text('Delete'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

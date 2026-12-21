import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/account_colour.dart';
import '../../core/account_identity.dart';
import '../../core/accounts.dart';
import '../../core/api/accounts_api.dart';
import '../../core/api/api_error.dart';
import '../../core/api/uuid.dart';
import '../../core/api/models.dart';
import '../../core/institutions.dart';
import '../../core/labels.dart';
import '../../core/money.dart';
import '../../core/money_display.dart';
import '../../core/offline/drafts.dart';
import '../../core/offline/pending_writes.dart';
import '../../core/offline/sheet_draft.dart';
import '../../core/offline/save_runner.dart';
import '../../core/providers.dart';
import '../../core/realtime/realtime_dispatcher.dart';
import '../../core/offline/write_recorder.dart';
import '../../shared/account_picker.dart' show AccountPickRow;
import '../../shared/dialogs.dart';
import '../../shared/error_text.dart' show errorText;
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/restore_draft_notice.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets/messages.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/section_widgets.dart' show FieldHeading;
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../activity/txn_submit_button.dart';
import '../home/account_card.dart';
import 'account_pick_widgets.dart';
import 'account_style.dart';
import 'institution_picker.dart';

part 'account_sheet_values.dart';
part 'account_sheet_draft.dart';
part 'account_sheet_save.dart';
part 'account_sheet_fields.dart';
part 'account_sheet_sharing.dart';

/// Add an account, or edit one. Returns true when something changed. [type]
/// picks the type a new account starts on ("credit_card" from "Add a card or
/// loan"); it is ignored when editing. [draft] and [pendingId] reopen a save that was kept for later and refused
/// ("Couldn't save, tap to fix"): the values come back, and the waiting entry leaves the list once this saves.
Future<bool?> showAccountSheet(
  BuildContext context, {
  Account? account,
  String? type,
  Map<String, Object?>? draft,
  String? pendingId,
}) => showAppSheet<bool>(
  context,
  guardDiscard: true,
  discardMessage: 'Your edits to this account will be lost.',
  builder: (_) => AccountForm(account: account, initialType: type, draft: draft, pendingId: pendingId),
);

/// "Couldn't save, tap to fix" on a kept account save: the sheet opens again with what was typed (on the latest row
/// after "Changed on another device"). False when the account it edited can no longer be found.
Future<bool> reopenAccountDraft(BuildContext context, PendingWrite item) async {
  final draft = item.draft;
  if (draft == null) return false;
  final container = ProviderScope.containerOf(context, listen: false);
  Account? base;
  final editId = draft['editId'];
  if (editId is String) {
    final current = item.current;
    if (current != null) {
      base = Account.fromJson(Map<String, dynamic>.from(current));
    } else {
      final all = await container.read(managedAccountsProvider.future);
      base = all.where((x) => x.id == editId).firstOrNull;
    }
    if (base == null) return false;
  }
  if (!context.mounted) return false;
  await showAccountSheet(context, account: base, draft: draft, pendingId: item.id);
  return true;
}

class AccountForm extends ConsumerStatefulWidget {
  const AccountForm({super.key, this.account, this.initialType, this.draft, this.pendingId});
  final Account? account;

  /// Values to start from (a refused pending save being fixed).
  final Map<String, Object?>? draft;

  /// The pending entry this sheet replaces: removed once saved or kept again.
  final String? pendingId;

  /// The type a new account starts on; null is a bank account.
  final String? initialType;

  @override
  ConsumerState<AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends ConsumerState<AccountForm> {
  late final Account? a = widget.account;
  /// Kept from initState: `ref` must not be used in dispose.
  late final DraftStore _drafts;
  late final SheetDraft _draft;

  /// A draft from before (an app kill): "Restore unsaved entry?".
  Map<String, Object?>? _restorable;

  late final _name = TextEditingController(text: a?.name ?? '');
  // A card's field is what is owed, typed positive and stored below zero (ADR 0024): the old "Opening balance, use
  // a minus for what you owe" made people type their available credit as a positive balance. Other accounts keep the
  // signed opening balance.
  late final _opening = TextEditingController(
    text: a == null || a!.openingBalance == 0
        ? ''
        : _signedInput(a!.isCredit ? -a!.openingBalance : a!.openingBalance),
  );

  /// "Available to spend now", used instead of the owed figure when [_byAvailable] is on.
  final _available = TextEditingController();

  /// "I know my available credit instead": what is owed is worked out as limit minus available.
  bool _byAvailable = false;
  late final _last4 = TextEditingController(text: a?.card?.lastFour ?? '');
  late final _digits = TextEditingController(text: a?.matchDigits.join(', ') ?? '');
  late final _holder = TextEditingController(text: a?.card?.nameOnCard ?? '');
  late final _limit = TextEditingController(
    text: a?.card?.creditLimit == null ? '' : paiseToInput(a!.card!.creditLimit!),
  );
  late final _billing = TextEditingController(text: a?.card?.billDay?.toString() ?? '');
  late final _due = TextEditingController(text: a?.card?.dueDay?.toString() ?? '');
  late String _type = a?.type ?? widget.initialType ?? 'bank';
  late String? _network = a?.card?.network;

  // The colour is chosen for the person (`autoColourFor`: the first swatch their active accounts use least, read live
  // so a list that loads late still counts); `_colorChoice` is their own pick, which then stays. An edit keeps the
  // saved colour. The swatches stay folded behind "Change".
  String? _colorChoice;
  bool _colourOpen = false;
  String? get _color => _colorChoice ?? (_editing ? a!.color : autoColourFor(_allAccounts));

  // Sharing a limit (ADR 0028). The saved state is read off the person's accounts each time until they pick, so a
  // list that loads after the sheet opens still shows a shared limit as shared (and never splits the card off).
  bool _shareChosen = false;
  String? _shareChoice;

  // The bank (`lib/core/institutions.dart`). On a new account, until the person picks one, it follows the name as it
  // is typed ("HDFC Regalia" is HDFC). An edit keeps the saved bank (none stays none) until the person picks.
  bool _bankChosen = false;
  String? _bankChoice;

  // ADR 0036: money moved in counts as saved. A new account starts on only for an investment account (a salary
  // account is often typed Savings), until the person flips it.
  bool? _savingsChoice;

  bool get _countsAsSavings =>
      _savingsChoice ?? (_editing ? a!.countsAsSavings : _type == 'investment');

  /// The switch shows for savings and investment accounts, and for any account already counted.
  bool get _savingsSwitchShown =>
      !_credit && (_type == 'savings' || _type == 'investment' || (_editing && a!.countsAsSavings));

  /// The 400 for a limit shared across banks, shown under the shared limit.
  String? _shareError;

  /// The 400 for a bank id the server does not know, shown under the Bank field.
  String? _bankError;

  /// The bank this account is from, as the form stands; null for a type with no bank or when not known.
  String? get _institution {
    if (!institutionTypes.contains(_type)) return null;
    if (_bankChosen) return _bankChoice;
    if (_editing) return a!.institution;
    return guessInstitution(_name.text.trim());
  }

  /// Whether [_institution] is a guess from the name (a new account only), not a pick or the saved bank.
  bool get _bankGuessed => !_editing && !_bankChosen && _institution != null;
  bool _togetherChosen = false;
  bool _togetherChoice = false;
  /// The limit typed for a limit of its own, brought back when the card leaves a shared limit. Seeded with the saved
  /// limit (on a shared card that is the line's limit), so leaving never leaves the field blank.
  String _ownLimit = '';

  /// The other live card on this card's limit, as saved; null when it has a limit of its own.
  String? get _initialShare {
    final line = a?.card?.creditLineId;
    if (a == null || line == null) return null;
    for (final o in ref.read(managedAccountsProvider).value ?? const <Account>[]) {
      if (o.id != a!.id && o.isCredit && !o.isArchived && o.card?.creditLineId == line) return o.id;
    }
    return null;
  }

  /// The person's other live credit cards.
  List<Account> _otherCards(List<Account> all) => shareableCards(all, a?.id);

  /// The cards this one may share a limit with (ADR 0028: one bank per limit, the API's rule and the TS
  /// `shareableCards`): the other cards of this card's bank and those with no known bank; with no bank set, any card
  /// (the API allows a null bank on either side). The card it already shares with is always offered, even from
  /// another bank (old data), so an unrelated edit never splits the pair.
  List<Account> _shareOptions(List<Account> all) {
    final options = shareableCards(all, a?.id, byBank: true, institution: _institution);
    final initial = _initialShare;
    if (initial == null || options.any((o) => o.id == initial)) return options;
    return [..._otherCards(all).where((o) => o.id == initial), ...options];
  }

  List<Account> get _allAccounts => ref.read(managedAccountsProvider).value ?? const <Account>[];

  /// Another credit card whose limit this card shares; null: a limit of its own. A pick that no longer fits the bank
  /// (the bank changed) counts as none.
  String? get _shareWith {
    final id = _shareChosen ? _shareChoice : _initialShare;
    if (id == null) return null;
    return _shareOptions(_allAccounts).any((o) => o.id == id) ? id : null;
  }
  bool get _together => _togetherChosen ? _togetherChoice : (_initialShare != null && (a?.card?.billTogether ?? false));
  SubmitPhase _phase = SubmitPhase.idle;
  String? _error;
  String? _lastFingerprint;

  /// Over 3 seconds into a save: "Weak connection, still saving…".
  bool _slow = false;

  /// A create or edit that could not reach the server: "Save when connection is back".
  SaveOffline<Object?>? _offline;

  // The id a new account is created with: one per distinct set of values, so a retry after a dropped connection
  // returns the same account instead of adding a second.
  String _createId = newUuidV7();

  /// The id (and type) of a create that timed out after it was sent: it may have landed, so the id is kept (audit D9).
  String? _unknownId;
  String? _unknownType;

  bool get _busy => _phase != SubmitPhase.idle;
  bool get _editing => a != null;
  bool get _archived => a?.isArchived ?? false;
  bool get _credit => _type == 'credit_card';

  @override
  void initState() {
    super.initState();
    _ownLimit = _limit.text;
    _drafts = ref.read(draftStoreProvider);
    _draft = SheetDraft(_drafts, _draftName);
    final draft = widget.draft;
    if (draft != null) {
      _applyDraft(draft);
    } else {
      // A draft left by an app kill: offered, never applied on its own.
      _draft.found().then((v) {
        if (mounted && v != null) setState(() => _restorable = v);
      });
    }
    for (final c in [_name, _opening, _available, _last4, _digits, _holder, _limit, _billing, _due]) {
      c.addListener(_touched);
    }
  }

  @override
  void dispose() {
    // Closed on purpose (saved, cancelled, kept for later): nothing to restore. An app kill never gets here.
    _draft.drop();
    for (final c in [_name, _opening, _available, _last4, _digits, _holder, _limit, _billing, _due]) {
      c.dispose();
    }
    super.dispose();
  }

  void _touched() {
    if (!mounted) return;
    SheetDiscardGuard.setDirty(context, _changes().isNotEmpty || (!_editing && _name.text.trim().isNotEmpty));
    setState(() {
      _error = null;
      _shareError = null;
      _bankError = null;
    });
  }


  @override
  Widget build(BuildContext context) {
    _keepDraft();
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final title = _editing
        ? (_archived ? 'Archived account' : 'Edit account')
        : 'New account';
    final canSave =
        !_busy &&
        !_archived &&
        (_editing ? _changes().isNotEmpty : _name.text.trim().isNotEmpty);
    return Column(
      children: [
        SheetHeader(
          title: title,
          leading: SheetAction(
            'Cancel',
            onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
          ),
        ),
        Expanded(
          child: PinnedActions(
            inSheet: true,
            actions: [
              if (_restorable != null) RestoreDraftNotice(onRestore: _restoreDraft, onDiscard: _dropDraft),
              if (_error != null) InlineMessage(warn: true, message: _error!),
              if (_offline != null)
                InlineMessage(
                  key: const Key('saveOffline'),
                  icon: LucideIcons.cloudOff,
                  message: "You're offline. What you typed is still here.",
                  action: TextButton(
                    key: const Key('saveWhenBack'),
                    onPressed: _queue,
                    child: const Text('Save when connection is back'),
                  ),
                ),
              if (_archived)
                SheetPrimaryButton(
                  label: 'Restore account',
                  busyLabel: 'Restoring…',
                  phase: _phase,
                  onPressed: _restore,
                )
              else
                SheetPrimaryButton(
                  label: _offline != null ? 'Try again' : (_editing ? 'Save changes' : 'Create account'),
                  busyLabel: _slow ? 'Weak connection, still saving…' : 'Saving…',
                  phase: _phase,
                  onPressed: canSave ? _save : null,
                ),
            ],
            body: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.gutter,
                0,
                AppSpace.gutter,
                AppSpace.l,
              ),
              children: [
                _preview(),
                const SizedBox(height: AppSpace.l),
                if (_archived)
                  const InlineMessage(
                    message: 'This account is archived. It keeps its history. Restore it to use it again.',
                  ),
                if (!_archived) ...[
                  TextField(
                    controller: _name,
                    enabled: !_busy,
                    textCapitalization: TextCapitalization.words,
                    maxLength: 100,
                    decoration: const InputDecoration(
                      labelText: 'Name',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: AppSpace.m),
                  _openingField(),
                  _heading('Type'),
                  _typeTiles(),
                  if (_editing)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpace.s),
                      child: Text(
                        'The type is fixed once an account is created.',
                        style: t.bodySmall?.copyWith(color: c.ink3),
                      ),
                    ),
                  if (institutionTypes.contains(_type)) _bankField(),
                  if (_savingsSwitchShown) ...[
                    const SizedBox(height: AppSpace.l),
                    GroupedSection(
                      children: [
                        MergeSemantics(
                          child: ListRow(
                            key: const Key('countsAsSavings'),
                            title: 'Counts as savings',
                            trailing: Switch(
                              value: _countsAsSavings,
                              onChanged: _busy
                                  ? null
                                  : (v) {
                                      setState(() => _savingsChoice = v);
                                      _touched();
                                    },
                            ),
                            onTap: _busy
                                ? null
                                : () {
                                    setState(() => _savingsChoice = !_countsAsSavings);
                                    _touched();
                                  },
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpace.s),
                      child: Text(
                        "Money moved in counts as saved in your plan. Leave it off if your salary lands here: moving "
                        "money in isn't saving.",
                        style: t.bodySmall?.copyWith(color: c.ink2),
                      ),
                    ),
                  ],
                  _colourRow(),
                  if (_credit) ...[
                    _heading('Card'),
                    _networkPills(),
                    const SizedBox(height: AppSpace.m),
                    TextField(
                      controller: _holder,
                      enabled: !_busy,
                      textCapitalization: TextCapitalization.words,
                      maxLength: 60,
                      decoration: const InputDecoration(
                        labelText: 'Name on card',
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: AppSpace.m),
                    TextField(
                      controller: _last4,
                      enabled: !_busy,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(4),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Last 4 digits',
                        helperText: 'Matches bank messages to this card',
                      ),
                    ),
                    const SizedBox(height: AppSpace.m),
                    _sharing(),
                    TextField(
                      controller: _limit,
                      enabled: !_busy,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: _shareWith != null ? 'Shared credit limit' : 'Credit limit',
                        helperText: _shareWith != null ? 'One limit for both cards. Changing it here changes it for both' : null,
                        prefixText: '${currencySymbol(baseCurrencyCode).trim()} ',
                      ),
                    ),
                    const SizedBox(height: AppSpace.m),
                    _billPills(),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _billing,
                            enabled: !_busy,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(2),
                            ],
                            decoration: InputDecoration(
                              labelText: _shareWith != null && _together ? 'Shared bill day' : 'Bill day',
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpace.m),
                        Expanded(
                          child: TextField(
                            controller: _due,
                            enabled: !_busy,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(2),
                            ],
                            decoration: InputDecoration(
                              labelText: _shareWith != null && _together ? 'Shared due day' : 'Due day',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  _heading('Bank messages'),
                  TextField(
                    controller: _digits,
                    enabled: !_busy,
                    keyboardType: TextInputType.text,
                    decoration: const InputDecoration(
                      labelText: 'Last 4 digits in bank messages',
                      helperText: 'Optional. Up to 10, like 1234, 5678. Matches captured messages to this account',
                      helperMaxLines: 3,
                    ),
                  ),
                ],
                if (_editing) ...[
                  if (!_archived) ...[
                    const SizedBox(height: AppSpace.l),
                    GroupedSection(
                      children: [
                        ListRow(
                          title: 'Archive account',
                          onTap: _busy ? null : _archive,
                        ),
                      ],
                    ),
                  ],
                  if (a!.hasTransactions == false)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpace.m),
                      child: GroupedSection(
                        children: [ListRow(title: 'Delete account', destructive: true, onTap: _busy ? null : _delete)],
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpace.s),
                      child: Text(
                        'This account has transactions, so it can only be archived.',
                        style: t.bodySmall?.copyWith(color: c.ink3),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

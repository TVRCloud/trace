import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/account_identity.dart';
import '../../core/accounts.dart';
import '../../core/api/accounts_api.dart';
import '../../core/api/api_error.dart';
import '../../core/api/uuid.dart';
import '../../core/api/models.dart';
import '../../core/home.dart';
import '../../core/institutions.dart';
import '../../core/labels.dart';
import '../../core/money.dart';
import '../../core/offline/pending_writes.dart';
import '../../core/offline/save_runner.dart';
import '../../core/providers.dart';
import '../../shared/account_picker.dart' show AccountPickRow;
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../activity/txn_sheet_parts.dart'
    show SheetPrimaryButton, SubmitPhase, doneHold;
import '../home/account_card.dart';
import 'account_style.dart';
import 'institution_picker.dart';

/// Add an account, or edit one. Returns true when something changed. [type]
/// picks the type a new account starts on ("credit_card" from "Add a card or
/// loan"); it is ignored when editing.
Future<bool?> showAccountSheet(
  BuildContext context, {
  Account? account,
  String? type,
}) => showAppSheet<bool>(
  context,
  guardDiscard: true,
  discardMessage: 'Your edits to this account will be lost.',
  builder: (_) => AccountForm(account: account, initialType: type),
);

class AccountForm extends ConsumerStatefulWidget {
  const AccountForm({super.key, this.account, this.initialType});
  final Account? account;

  /// The type a new account starts on; null is a bank account.
  final String? initialType;

  @override
  ConsumerState<AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends ConsumerState<AccountForm> {
  late final Account? a = widget.account;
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
  late String? _color = a?.color;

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

  bool get _busy => _phase != SubmitPhase.idle;
  bool get _editing => a != null;
  bool get _archived => a?.isArchived ?? false;
  bool get _credit => _type == 'credit_card';

  /// A card that already has transactions: its field is the opening owed only ("Amount you owed when you added it"),
  /// so the available switch, which is about today, is not offered (one meaning per field, as on the web).
  bool get _hasMoved => _editing && a!.balance != a!.openingBalance;

  /// [_byAvailable] as it applies: never on a shared limit, where the bank's available figure covers every card, and
  /// never on a card with transactions.
  bool get _useAvailable => _credit && _byAvailable && _shareWith == null && !_hasMoved;

  /// What the opening balance comes to as the form stands; null when what was typed is not an amount (or, from the
  /// available figure, when there is no limit or it is more than the limit). A card stores what is owed below zero.
  int? _openingNow() {
    if (!_credit) return _parseSigned(_opening.text);
    if (!_useAvailable) {
      final owed = _parseSigned(_opening.text);
      return owed == null ? null : -owed;
    }
    final owed = _owedFromAvailable();
    return owed == null ? null : -owed;
  }

  /// The credit limit as typed (a whole limit, never a shared line's), or null.
  int? get _typedLimit => _limit.text.trim().isEmpty ? null : parseRupeesToPaise(_limit.text);

  /// The available figure as typed: 0 is allowed (a card used to the limit); null when it is not an amount.
  int? get _typedAvailable {
    final t = _available.text.trim();
    if (t.isEmpty) return null;
    if (RegExp(r'^0+(\.0{1,2})?$').hasMatch(t.replaceAll(',', ''))) return 0;
    return parseRupeesToPaise(t);
  }

  /// Limit minus available; null without a limit, without an amount, or when available is more than the limit.
  int? _owedFromAvailable() {
    final limit = _typedLimit;
    final available = _typedAvailable;
    if (limit == null || available == null || available > limit) return null;
    return limit - available;
  }

  /// What the card will owe today once saved (below zero is owed), for the live line under the field; null when the
  /// figure is not an amount yet.
  int? _cardBalanceAfter() {
    final opening = _openingNow();
    if (opening == null) return null;
    return _editing ? a!.balance - a!.openingBalance + opening : opening;
  }

  static String _signedInput(int paise) => paise < 0 ? '-${paiseToInput(-paise)}' : paiseToInput(paise);

  /// "1500", "-1500.50" as paise; empty is 0; null when it is not an amount.
  static int? _parseSigned(String text) {
    // A pasted display amount carries the U+2212 minus the app shows ("−1500"), as the web's parseAmount accepts.
    final t = text.trim().replaceAll(minusSign, '-');
    if (t.isEmpty) return 0;
    final neg = t.startsWith('-');
    final v = parseRupeesToPaise(neg ? t.substring(1) : t);
    return v == null ? null : (neg ? -v : v);
  }

  @override
  void initState() {
    super.initState();
    _ownLimit = _limit.text;
    for (final c in [_name, _opening, _available, _last4, _digits, _holder, _limit, _billing, _due]) {
      c.addListener(_touched);
    }
  }

  @override
  void dispose() {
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

  int? _day(String s) {
    final v = int.tryParse(s.trim());
    return v != null && v >= 1 && v <= 31 ? v : null;
  }

  static final _fourDigits = RegExp(r'^\d{4}$');

  /// Card details as typed.
  CardDetails _cardNow() => CardDetails(
    creditLimit: _limitNow(),
    billDay: _day(_billing.text),
    dueDay: _day(_due.text),
    network: _network,
    lastFour: _fourDigits.hasMatch(_last4.text.trim()) ? _last4.text.trim() : null,
    nameOnCard: _holder.text.trim().isEmpty ? null : _holder.text.trim(),
    creditLineId: a?.card?.creditLineId,
    shareLimitWith: _shareWith,
    billTogether: _shareWith != null && _together,
  );

  /// The limit as typed. Staying on the same shared limit with the field emptied keeps the line's saved limit: a
  /// null there would wipe the limit of every card on the line.
  int? _limitNow() {
    final typed = _limit.text.trim().isEmpty ? null : parseRupeesToPaise(_limit.text);
    final share = _shareWith;
    if (typed == null && share != null && share == _initialShare) return a?.card?.creditLimit;
    return typed;
  }

  /// The limit to show when the card goes back to a limit of its own: the one typed before, else the line's limit
  /// that was showing (never blank when there was one).
  void _restoreOwnLimit() {
    if (_ownLimit.trim().isNotEmpty) _limit.text = _ownLimit;
  }

  /// The saved card as the form would show it untouched, to tell whether anything changed.
  CardDetails _baselineCard() => (a!.card ?? const CardDetails()).copyWith(
    shareLimitWith: _initialShare,
    billTogether: _initialShare != null && (a!.card?.billTogether ?? false),
  );

  /// Digit groups typed for matching bank messages ("1234, 5678").
  List<String> _digitsNow() => [
    for (final d in _digits.text.split(RegExp(r'[\s,]+')))
      if (d.trim().isNotEmpty) d.trim(),
  ];

  /// What differs from the saved account (edit), as the PATCH body.
  Map<String, Object?> _changes() {
    if (!_editing) return const {};
    final out = <String, Object?>{};
    if (_name.text.trim() != a!.name) out['name'] = _name.text.trim();
    if (_color != a!.color && _color != null) out['color'] = _color;
    if (_institution != a!.institution && institutionTypes.contains(_type)) out['institution'] = _institution;
    final opening = _openingNow();
    if (opening != null && opening != a!.openingBalance) out['openingBalance'] = opening;
    if (_credit && _cardNow() != _baselineCard()) out['card'] = cardToJson(_cardNow());
    final digits = _digitsNow();
    if (digits.join(',') != a!.matchDigits.join(',')) out['matchDigits'] = digits;
    if (_countsAsSavings != a!.countsAsSavings) out['countsAsSavings'] = _countsAsSavings;
    return out;
  }

  String? _validate() {
    if (_name.text.trim().isEmpty) return 'Give the account a name.';
    final opening = _openingProblem();
    if (opening != null) return opening;
    final last = _last4.text.trim();
    if (_credit && last.isNotEmpty && !_fourDigits.hasMatch(last)) {
      return 'Use exactly 4 digits for the last digits, like 1234.';
    }
    final digits = _digitsNow();
    if (digits.any((d) => !_fourDigits.hasMatch(d))) return 'Use exactly 4 digits for each of the message digits, like 1234.';
    if (digits.length > 10) return 'Add at most 10.';
    if (_credit) {
      if (_limit.text.trim().isNotEmpty && parseRupeesToPaise(_limit.text) == null) {
        return 'Enter the credit limit as an amount, like 150000.';
      }
      for (final (label, c) in [('billing', _billing), ('due', _due)]) {
        if (c.text.trim().isNotEmpty && _day(c.text) == null) {
          return 'The $label day is a day of the month, 1 to 31.';
        }
      }
    }
    return null;
  }

  /// What is wrong with the opening figure, in the words of the field it came from; null when it is fine.
  String? _openingProblem() {
    if (!_credit) {
      return _parseSigned(_opening.text) == null ? 'Enter the opening balance as an amount, like 5000.' : null;
    }
    if (!_useAvailable) {
      return _parseSigned(_opening.text) == null ? 'Enter what you owe as an amount, like 5000.' : null;
    }
    return _availableProblem() ?? (_available.text.trim().isEmpty ? 'Enter what is available to spend, like 25000.' : null);
  }

  /// The available figure's own problem, shown under that field as it is typed; null while it is fine or empty.
  String? _availableProblem() {
    if (!_useAvailable) return null;
    final limit = _typedLimit;
    if (limit == null) return 'Add the credit limit below to work out what you owe.';
    if (_available.text.trim().isEmpty) return null;
    final available = _typedAvailable;
    if (available == null) return 'Enter what is available to spend as an amount, like 25000.';
    if (available > limit) return "Available to spend can't be more than the credit limit.";
    return null;
  }

  /// Runs one write through the shared save helper (retries, weak-connection words, every error caught, busy always
  /// reset). [queueable] lets a create or edit that cannot reach the server be kept for later; an archive or delete is
  /// never queued (states.md section 4). [deleting] makes "not found" a success.
  Future<void> _run(Future<void> Function() action, {bool queueable = false, bool deleting = false}) async {
    setState(() {
      _phase = SubmitPhase.busy;
      _error = null;
      _offline = null;
      _slow = false;
    });
    try {
      final result = await ref.read(saveRunnerProvider).run<Object?>(
        () async {
          await action();
          return null;
        },
        deleting: deleting,
        onSlow: () {
          if (mounted) setState(() => _slow = true);
        },
      );
      if (!mounted) return;
      switch (result) {
        case Saved<Object?>():
          Haptics.success();
          _refresh();
          SheetDiscardGuard.setDirty(context, false);
          setState(() => _phase = SubmitPhase.done);
          await Future<void>.delayed(doneHold(context));
          if (mounted) Navigator.of(context).pop(true);
        case SaveOffline<Object?>():
          Haptics.warn();
          setState(() {
            if (queueable) {
              _offline = result;
            } else {
              _error = "Couldn't reach the server. Check your connection and try again.";
            }
          });
        case SaveConflict<Object?>():
          Haptics.warn();
          _refresh();
          setState(() => _error = 'Changed on another device. Close this and open the account again to see the latest values.');
        case SaveFailed<Object?>(:final error):
          Haptics.warn();
          final shareIssue = _issueAt(error, 'card.shareLimitWith');
          if (shareIssue != null) {
            setState(() {
              _shareError = shareIssue;
              _error = 'Check the shared limit.';
            });
            break;
          }
          // A bank id this server does not know (an older server's list): its own sentence.
          final bankIssue = _issueAt(error, 'institution');
          if (bankIssue != null) {
            setState(() {
              _bankError = bankIssue;
              _error = 'Check the bank.';
            });
            break;
          }
          setState(() {
            final e = error is ApiException ? error : null;
            _error = e != null && (e.status == 404 || e.code == 'NOT_FOUND')
                ? 'That account no longer exists. Pull to refresh and try again.'
                : result.message;
            // The API's own sentence for a rule it enforces (the 100 account limit, "has transactions").
            if (e != null && e.status == 409 && e.message.isNotEmpty) _error = e.message;
          });
      }
    } finally {
      if (mounted && _phase == SubmitPhase.busy) {
        setState(() {
          _phase = SubmitPhase.idle;
          _slow = false;
        });
      }
    }
  }

  /// The message of a 400 issue at [path] ("card.shareLimitWith"); the path may come as text or as a list of keys.
  static String? _issueAt(Object error, String path) {
    if (error is! ApiException || error.status != 400) return null;
    final issues = error.details?['issues'];
    if (issues is! List) return null;
    for (final i in issues) {
      if (i is! Map || i['message'] is! String) continue;
      final p = i['path'];
      final joined = p is List ? p.join('.') : p;
      if (joined == path) return i['message'] as String;
    }
    return null;
  }

  void _refresh() {
    if (ref.exists(accountsLoaderProvider)) ref.read(accountsLoaderProvider).clear();
    ref.invalidate(managedAccountsProvider);
    ref.invalidate(accountsProvider);
    ref.read(homeProvider.notifier).refresh().ignore();
  }

  /// "Save when connection is back" for a create or edit: kept encrypted on the phone and sent later, in order (a
  /// transaction that names this new account waits for it).
  Future<void> _queue() async {
    final offline = _offline;
    if (offline == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final name = _name.text.trim();
    await ref.read(pendingWritesProvider.notifier).add(
      kind: 'account',
      label: _editing ? 'Changes to $name' : 'New account $name',
      writes: offline.writes,
    );
    if (!mounted) return;
    SheetDiscardGuard.setDirty(context, false);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text("Saved on this phone. It's sent when the connection is back.")));
    Navigator.of(context).pop(false);
  }

  Future<void> _save() async {
    final problem = _validate();
    if (problem != null) {
      Haptics.warn();
      setState(() => _error = problem);
      return;
    }
    final api = ref.read(accountsApiProvider);
    if (!_editing) {
      final card = _credit ? _cardNow() : null;
      final digits = _digitsNow();
      final f =
          '${_name.text.trim()}|$_type|$_color|$_institution|${_openingNow()}|${card == null ? null : cardToJson(card)}|$digits|$_countsAsSavings';
      if (f != _lastFingerprint) {
        _lastFingerprint = f;
        _createId = newUuidV7();
      }
      await _run(
        () => api.create(
          id: _createId,
          name: _name.text.trim(),
          type: _type,
          openingBalance: _openingNow() ?? 0,
          color: _color,
          card: card,
          matchDigits: digits,
          institution: _institution,
          countsAsSavings: _savingsSwitchShown ? _countsAsSavings : null,
        ),
        queueable: true,
      );
      return;
    }
    final changes = _changes();
    if (changes.isEmpty) {
      Navigator.of(context).pop(false);
      return;
    }
    await _run(() => api.update(a!.id, changes, baseUpdatedAt: a!.updatedAt), queueable: true);
  }

  Future<void> _archive() async {
    final ok = await confirmDestructive(
      context,
      title: 'Archive ${a!.name}?',
      body: 'It leaves Home and the account lists. Its history stays, and you can bring it back from the Archived section.',
      action: 'Archive',
    );
    if (!ok || !mounted) return;
    await _run(() => ref.read(accountsApiProvider).archive(a!.id));
  }

  Future<void> _restore() => _run(() => ref.read(accountsApiProvider).restore(a!.id));

  Future<void> _delete() async {
    final ok = await confirmDestructive(
      context,
      title: 'Delete ${a!.name}?',
      body: 'No transaction uses this account, so it is removed for good.',
      action: 'Delete',
    );
    if (!ok || !mounted) return;
    await _run(() => ref.read(accountsApiProvider).delete(a!.id), deleting: true);
  }

  /// The colour being picked, or the type's own when none is chosen.
  Color get _glow =>
      accountColorOf(_color) ?? AppGradients.account(_type).first;

  Widget _preview() {
    final shown = Account(
      id: a?.id ?? 'preview',
      name: _name.text.trim().isEmpty ? (_editing ? a!.name : 'New account') : _name.text.trim(),
      type: _type,
      balance: a?.balance ?? 0,
      card: _credit
          ? CardDetails(
              network: _network,
              lastFour: _fourDigits.hasMatch(_last4.text.trim()) ? _last4.text.trim() : null,
              nameOnCard: _holder.text.trim().isEmpty ? null : _holder.text.trim(),
            )
          : null,
      matchDigits: !_credit ? _digitsNow().where(_fourDigits.hasMatch).toList() : const [],
    );
    const lift = 1.2;
    return ExcludeSemantics(
      child: SizedBox(
        height: AccountCard.heightOf(context) * lift + AppSpace.xl,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // The chosen colour spills out behind the card as a glow.
            TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: _glow),
              duration: Motion.of(context, Motion.slow),
              builder: (_, col, _) => Container(
                width: AccountCard.width * lift * 0.9,
                height: AccountCard.heightOf(context) * lift * 0.8,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadii.xl),
                  boxShadow: [
                    BoxShadow(
                      color: (col ?? _glow).withValues(alpha: 0.5),
                      blurRadius: 56,
                      spreadRadius: 4,
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSwitcher(
              duration: Motion.of(context, Motion.base),
              switchInCurve: Motion.settle,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: ScaleTransition(
                  scale: Tween(begin: 0.9, end: 1.0).animate(anim),
                  child: child,
                ),
              ),
              child: Transform.scale(
                key: ValueKey('$_type|$_network'),
                scale: lift,
                child: AccountCard(
                  account: shown,
                  hidden: false,
                  tint: _color == null ? null : accountColorOf(_color),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _heading(String text) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.xs,
        AppSpace.l,
        AppSpace.xs,
        AppSpace.s,
      ),
      child: Semantics(header: true, child: Text(text, style: t.titleSmall)),
    );
  }

  /// The six account types as tiles; a selected tile lifts and takes the
  /// type's colour. An existing account's type is fixed, so only it shows.
  Widget _typeTiles() {
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final cols = large ? 2 : 3;
    const gap = AppSpace.s;
    final types = _editing ? [_type] : accountTypes;
    return LayoutBuilder(
      builder: (_, box) {
        final w = (box.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final type in types)
              SizedBox(
                width: w,
                child: _PickTile(
                  icon: accountIcon(type),
                  label: accountTypeLabel(type),
                  color: accountTypeColor(type),
                  selected: type == _type,
                  onTap: _editing || _busy
                      ? null
                      : () {
                          Haptics.select();
                          setState(() => _type = type);
                          _touched();
                        },
                ),
              ),
          ],
        );
      },
    );
  }

  void _chooseShare(String? id, List<Account> options) {
    Haptics.select();
    // Joining a limit shows that limit; going back to a limit of its own brings back the one typed before.
    if (_shareWith == null) _ownLimit = _limit.text;
    setState(() {
      _shareChosen = true;
      _shareChoice = id;
      _shareError = null;
      if (id == null) {
        _togetherChosen = true;
        _togetherChoice = false;
      }
    });
    final limit = id == null ? null : options.firstWhere((o) => o.id == id).card?.creditLimit;
    if (id == null) {
      _restoreOwnLimit();
    } else if (limit != null) {
      _limit.text = paiseToInput(limit);
    }
    _touched();
  }

  Future<void> _pickBank() async {
    final choice = await showInstitutionPicker(context, selectedId: _institution);
    if (choice == null || !mounted) return;
    final before = _shareWith;
    setState(() {
      _bankChosen = true;
      _bankChoice = choice.id;
    });
    // A limit shared with a card of the old bank no longer fits: back to the card's own limit.
    if (before != null && _shareWith == null) _restoreOwnLimit();
    _touched();
  }

  /// The Bank row: opens the bank list; while it is a guess from the name it says so.
  Widget _bankField() {
    final bank = institutionById(_institution);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading('Bank'),
        _FieldTrigger(
          key: const Key('bankField'),
          label: 'Bank',
          value: bank?.name ?? 'Not listed',
          muted: bank == null,
          helper: _bankGuessed ? 'Picked from the name. Tap to change' : null,
          error: _bankError,
          onTap: _busy ? null : _pickBank,
        ),
      ],
    );
  }

  /// The opening figure. Not a card: "Opening balance", signed. A card: "Amount you owe now", typed positive, or
  /// with "I know my available credit instead" the available figure (owed is the limit minus it), and a live line
  /// with what the card will show: "₹0 owed · ₹30,000 available". A card with transactions keeps the opening owed only.
  Widget _openingField() {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final prefix = '${currencySymbol(baseCurrencyCode).trim()} ';
    if (!_credit) {
      return TextField(
        key: const Key('openingBalance'),
        controller: _opening,
        enabled: !_busy,
        keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
        decoration: InputDecoration(
          labelText: 'Opening balance',
          helperText: 'What the account holds today',
          prefixText: prefix,
        ),
      );
    }
    // A card with transactions: the field is still the opening figure, so it says when that was.
    final moved = _hasMoved;
    final shared = _shareWith != null;
    final field = _useAvailable
        ? TextField(
            key: const Key('availableNow'),
            controller: _available,
            enabled: !_busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Available to spend now',
              helperText: 'What your bank app shows you can still spend',
              helperMaxLines: 3,
              errorText: _availableProblem(),
              errorMaxLines: 3,
              prefixText: prefix,
            ),
          )
        : TextField(
            key: const Key('openingBalance'),
            controller: _opening,
            enabled: !_busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: moved ? 'Amount you owed when you added it' : 'Amount you owe now',
              helperText: "What's on your card today, not your limit or available credit.",
              helperMaxLines: 3,
              prefixText: prefix,
            ),
          );
    final after = _cardBalanceAfter();
    final limit = _typedLimit;
    String? line;
    if (after != null) {
      final owed = -after;
      final figure = owed >= 0 ? '${formatLimit(owed)} owed' : '${formatLimit(-owed)} in credit';
      line = limit == null || shared ? figure : '$figure · ${formatLimit((limit - owed).clamp(0, limit))} available';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        field,
        if (line != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.xs, AppSpace.s, AppSpace.xs, 0),
            child: Semantics(
              liveRegion: true,
              child: Text(line, key: const Key('owedPreview'), style: moneyStyle(context, size: 14, color: c.ink2)),
            ),
          ),
        const SizedBox(height: AppSpace.s),
        if (!moved)
          GroupedSection(
            children: [
              // Not a ListRow: its title and subtitle cut to one line at 1x, and both lines here must read in full.
              MergeSemantics(
                child: InkWell(
                  key: const Key('availableSwitch'),
                  onTap: _busy || shared ? null : () => _chooseAvailable(!_useAvailable),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: ListRow.minHeight),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.s),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'I know my available credit instead',
                                  style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w500, color: shared ? c.ink2 : c.ink),
                                ),
                                if (shared)
                                  Text(
                                    'Not for a shared limit: the available figure covers every card on it.',
                                    style: t.bodySmall?.copyWith(color: c.ink2),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpace.s),
                          Switch(value: _useAvailable, onChanged: _busy || shared ? null : _chooseAvailable),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        if (!shared && _useAvailable)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.xs, AppSpace.s, AppSpace.xs, 0),
            child: Text('We work out what you owe: the credit limit minus what is available.', style: t.bodySmall?.copyWith(color: c.ink2)),
          ),
      ],
    );
  }

  void _chooseAvailable(bool on) {
    Haptics.select();
    setState(() {
      // Switching over carries the figure across, so the line under the field stays the same.
      final limit = _typedLimit;
      if (on && limit != null && _available.text.trim().isEmpty) {
        final owed = _parseSigned(_opening.text);
        if (owed != null && owed >= 0 && owed <= limit) _available.text = paiseToInput(limit - owed);
      }
      if (!on) {
        final opening = _openingNow();
        if (opening != null) _opening.text = opening == 0 ? '' : _signedInput(-opening);
      }
      _byAvailable = on;
    });
    _touched();
  }

  /// Sharing a limit (ADR 0028): a yes or no, offered when a card it may share with exists; after yes, those cards
  /// (of the same bank, or any card while no bank is set, with a hint to pick the bank).
  Widget _sharing() {
    final all = ref.watch(managedAccountsProvider).value ?? const <Account>[];
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final options = _shareOptions(all);
    final on = _shareWith != null;
    const why = 'Some banks give one limit across your cards, like a Visa and its RuPay twin.';
    Widget error() => _shareError == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: AppSpace.s),
            child: Semantics(
              liveRegion: true,
              child: Text(_shareError!, key: const Key('shareError'), style: t.bodySmall?.copyWith(color: c.expense)),
            ),
          );

    if (options.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GroupedSection(
            dividerIndent: AppSpace.gutter,
            children: [
              MergeSemantics(
                child: ListRow(
                  key: const Key('shareSwitch'),
                  title: 'Shares its limit with another card',
                  trailing: Switch(
                    value: on,
                    onChanged: _busy ? null : (v) => _chooseShare(v ? options.first.id : null, options),
                  ),
                  onTap: _busy ? null : () => _chooseShare(on ? null : options.first.id, options),
                ),
              ),
              if (on)
                for (final o in options)
                  AccountPickRow(
                    key: ValueKey('share-${o.id}'),
                    account: o,
                    hidden: ref.watch(balanceHiddenProvider),
                    selected: _shareWith == o.id,
                    onTap: () {
                      if (!_busy && _shareWith != o.id) _chooseShare(o.id, options);
                    },
                  ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.xs, AppSpace.s, AppSpace.xs, 0),
            child: Text(why, style: t.bodySmall?.copyWith(color: c.ink2)),
          ),
          if (on && _institution == null)
            Padding(
              key: const Key('shareBankHint'),
              padding: const EdgeInsets.fromLTRB(AppSpace.xs, AppSpace.xs, AppSpace.xs, 0),
              child: Text('Pick the bank to see only its cards.', style: t.bodySmall?.copyWith(color: c.ink2)),
            ),
          error(),
        ],
      ),
    );
  }

  /// On a shared limit: one bill with the other cards, or a bill of its own.
  Widget _billPills() {
    if (_shareWith == null) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    void pick(bool together) {
      Haptics.select();
      setState(() {
        _togetherChosen = true;
        _togetherChoice = together;
      });
      // One bill with the other card: start from the bill and due day that card has.
      final partner = (ref.read(managedAccountsProvider).value ?? const <Account>[]).where((o) => o.id == _shareWith).firstOrNull;
      if (together && partner?.card != null) {
        if (_billing.text.trim().isEmpty && partner!.card!.billDay != null) _billing.text = partner.card!.billDay.toString();
        if (_due.text.trim().isEmpty && partner!.card!.dueDay != null) _due.text = partner.card!.dueDay.toString();
      }
      _touched();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Bill', style: t.labelLarge),
          const SizedBox(height: AppSpace.s),
          Wrap(
            spacing: AppSpace.s,
            runSpacing: AppSpace.s,
            children: [
              _PickPill(label: 'Its own bill', selected: !_together, onTap: _busy ? null : () => pick(false)),
              _PickPill(label: 'One bill with the other card', selected: _together, onTap: _busy ? null : () => pick(true)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _networkPills() {
    return Wrap(
      spacing: AppSpace.s,
      runSpacing: AppSpace.s,
      children: [
        for (final n in cardNetworks)
          _PickPill(
            label: cardNetworkLabel(n),
            selected: _network == n,
            onTap: _busy
                ? null
                : () {
                    Haptics.select();
                    setState(() => _network = n);
                    _touched();
                  },
          ),
      ],
    );
  }

  Widget _swatches() {
    final c = context.colors;
    Widget dot({
      required String? key,
      required Color fill,
      required String label,
    }) {
      final on = _color == key;
      return Semantics(
        button: true,
        selected: on,
        label: label,
        excludeSemantics: true,
        child: Pressable(
          scale: 0.88,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _busy
                ? null
                : () {
                    Haptics.select();
                    setState(() => _color = key);
                    _touched();
                  },
            child: SizedBox(
              width: AppSizes.tapTarget,
              height: AppSizes.tapTarget,
              child: Center(
                child: AnimatedContainer(
                  duration: Motion.of(context, Motion.base),
                  curve: Motion.settle,
                  width: on ? 38 : 30,
                  height: on ? 38 : 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: fill,
                    border: Border.all(
                      color: on ? c.ink : Colors.transparent,
                      width: 2.5,
                    ),
                    boxShadow: on
                        ? [
                            BoxShadow(
                              color: fill.withValues(alpha: 0.5),
                              blurRadius: 12,
                            ),
                          ]
                        : const [],
                  ),
                  child: AnimatedOpacity(
                    duration: Motion.of(context, Motion.fast),
                    opacity: on ? 1 : 0,
                    child: const Icon(
                      LucideIcons.check,
                      size: 18,
                      color: AppFixed.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Wrap(
      children: [
        for (final w in accountSwatches)
          dot(key: w.key, fill: w.color, label: w.name),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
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
              if (_error != null) InlineMessage(warn: true, message: _error!),
              if (_offline != null)
                InlineMessage(
                  key: const Key('saveOffline'),
                  icon: Icons.cloud_off_outlined,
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
                AppSpace.s,
                AppSpace.gutter,
                AppSpace.l,
              ),
              children: [
                _preview(),
                const SizedBox(height: AppSpace.s),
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
                  _heading('Colour'),
                  _swatches(),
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
                          destructive: true,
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

/// A selectable tile (icon over a label): a ring and a lift when chosen.
class _PickTile extends StatelessWidget {
  const _PickTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final Color color;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final light = context.brightness == Brightness.light;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Pressable(
        scale: 0.95,
        enabled: onTap != null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.base),
            curve: Motion.settle,
            padding: const EdgeInsets.symmetric(
              vertical: AppSpace.m,
              horizontal: AppSpace.s,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.md),
              color: selected
                  ? color.withValues(alpha: light ? 0.14 : 0.22)
                  : c.card2,
              border: Border.all(
                color: selected ? color : Colors.transparent,
                width: 2,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 24, color: selected ? color : c.ink2),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: t.labelMedium?.copyWith(
                      color: selected ? c.ink : c.ink2,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A selectable text pill (card networks).
class _PickPill extends StatelessWidget {
  const _PickPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Pressable(
        scale: 0.95,
        enabled: onTap != null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.tapTarget),
            child: AnimatedContainer(
              duration: Motion.of(context, Motion.base),
              curve: Motion.settle,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.pill),
                color: selected ? c.link.withValues(alpha: 0.16) : c.card2,
                border: Border.all(
                  color: selected ? c.link : Colors.transparent,
                  width: 2,
                ),
              ),
              child: Text(
                label,
                style: t.labelLarge?.copyWith(
                  color: selected ? c.link : c.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A field that opens a list instead of taking typing (the Bank row): drawn by the theme's own field decoration, so
/// its outline, label and helper match the text fields around it, with a chevron for the list.
class _FieldTrigger extends StatelessWidget {
  const _FieldTrigger({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.muted = false,
    this.helper,
    this.error,
  });
  final String label;
  final String value;
  final VoidCallback? onTap;
  final bool muted;
  final String? helper;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: '$label, $value${error == null ? '' : '. $error'}${helper == null ? '' : '. $helper'}',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.row),
        onTap: onTap == null
            ? null
            : () {
                Haptics.select();
                onTap!();
              },
        child: InputDecorator(
          isEmpty: false,
          decoration: InputDecoration(
            labelText: label,
            helperText: helper,
            helperMaxLines: 3,
            errorText: error,
            errorMaxLines: 3,
            enabled: onTap != null,
            suffixIcon: Icon(LucideIcons.chevronsUpDown, size: 18, color: c.ink2),
          ),
          child: Text(value, style: t.bodyLarge?.copyWith(color: muted ? c.ink2 : c.ink)),
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/dates.dart' show zonedNowOf;
import '../../core/offline/save_runner.dart';
import '../../core/api/api_error.dart';
import '../../core/api/idempotency.dart';
import '../../core/api/models.dart';
import '../../core/api/review_models.dart';
import '../../core/api/uuid.dart';
import '../../core/kept_messages.dart';
import '../../core/labels.dart';
import '../../core/providers.dart';
import '../../core/categories.dart';
import '../../shared/account_picker.dart';
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets/messages.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/section_widgets.dart';
import '../../theme/tokens.dart';
import 'message_preview.dart';
import 'review_widgets.dart';
import 'txn_form.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// [moved]: the server says this message is already linked to a different transfer (409 with `current`); nothing was
/// added, the list reloads.
enum ResolveSheetResult { created, discarded, moved }

/// Sheet for a message Trace could not place ("Needs an account"): make the transaction with an account and a
/// category, record it as a card bill paid from a bank account ("Paid my card bill", a transfer with no category), or
/// discard it (not a payment).
class CaptureResolveSheet extends ConsumerStatefulWidget {
  const CaptureResolveSheet({super.key, required this.capture});
  final InboxCapture capture;

  @override
  ConsumerState<CaptureResolveSheet> createState() => _CaptureResolveSheetState();
}

class _CaptureResolveSheetState extends ConsumerState<CaptureResolveSheet> {
  late final TxnDraft _draft;
  bool _remember = true;
  bool _busy = false;
  String? _error;

  /// "Paid my card bill": a transfer from [_fromId] (a bank account) to [_toId] (the card). On at first for a message
  /// the server marked as a card bill payment.
  late bool _bill = cap.reason == 'card_payment';
  String? _fromId;
  String? _toId;

  /// The server's 400 issues by field (`accountId`, `toAccountId`, `amount`, `categoryId`), shown at that field.
  Map<String, String> _issues = const {};

  /// One id per sheet: the client-made id is what makes a retry after a dropped reply safe (the key is ignored by the API).
  final String _transactionId = newUuidV7();
  final String _key = newIdempotencyKey();
  final String _billTransactionId = newUuidV7();
  final String _billKey = newIdempotencyKey();

  InboxCapture get cap => widget.capture;

  /// An amount in another currency cannot be typed into rupees: it is left for the person to enter.
  bool get _foreign => cap.currency != null && cap.currency != 'INR';

  @override
  void initState() {
    super.initState();
    _draft = TxnDraft(
      amount: _foreign ? null : cap.amount,
      type: cap.type ?? 'expense',
      accountId: cap.accountId,
      date: cap.receivedAt.toLocal(),
      categoryId: null,
      description: cap.merchant ?? '',
    )..addListener(() => setState(() {}));
    // The bill: the card only when the server suggested one (else the person picks it; never a silent default, since
    // "Match next time" would save the digits on it), and the matched account as the bank when it is not a card.
    // Both are checked against the live accounts when shown.
    _toId = cap.suggestedToAccountId;
    _fromId = cap.accountId;
  }

  /// The accounts a bill can be paid from: every live account that is not a credit card.
  static List<Account> _banks(List<Account> all) => [for (final a in all) if (!a.isArchived && !a.isCredit) a];
  static List<Account> _cards(List<Account> all) => [for (final a in all) if (!a.isArchived && a.isCredit) a];

  Account? _pick(List<Account> options, String? id) => options.where((a) => a.id == id).firstOrNull;

  Future<void> _pickFrom(List<Account> banks) async {
    final choice = await showAccountPicker(context, accounts: banks, selectedId: _fromId, title: 'Paid from');
    if (choice?.id != null && mounted) setState(() => _fromId = choice!.id);
  }

  Future<void> _pickTo(List<Account> cards) async {
    final choice = await showAccountPicker(context, accounts: cards, selectedId: _toId, title: 'Card paid');
    if (choice?.id != null && mounted) setState(() => _toId = choice!.id);
  }

  /// The 400 issues by their path ("toAccountId"); empty for any other error.
  static Map<String, String> _issuesOf(Object error) {
    if (error is! ApiException || error.status != 400) return const {};
    final list = error.details?['issues'];
    if (list is! List) return const {};
    final out = <String, String>{};
    for (final i in list) {
      if (i is! Map || i['message'] is! String) continue;
      final p = i['path'];
      final key = p is List ? p.join('.') : p?.toString();
      if (key != null && key.isNotEmpty) out.putIfAbsent(key, () => i['message'] as String);
    }
    return out;
  }

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    setState(() {
      _busy = true;
      _error = null;
      _issues = const {};
    });
    try {
      // Retried on a weak connection with the same transaction id and key (ticket 56). A bill is its own request, so
      // it carries its own transaction id and key: switching after a failed try never replays the other body.
      final api = ref.read(reviewApiProvider);
      await ref.read(saveRunnerProvider).orThrow(() => _bill
          ? api.resolveCapture(
              cap.id,
              transactionId: _billTransactionId,
              accountId: _fromId!,
              toAccountId: _toId!,
              type: 'transfer',
              amount: _draft.amount!,
              payee: _draft.descriptionCtrl.text,
              rememberDigits: cap.last4 != null && _remember,
              idempotencyKey: _billKey,
            )
          : api.resolveCapture(
              cap.id,
              transactionId: _transactionId,
              accountId: _draft.accountId!,
              categoryId: _draft.categoryId!,
              type: _draft.type,
              amount: _draft.amount!,
              payee: _draft.descriptionCtrl.text,
              rememberDigits: cap.last4 != null && _remember,
              idempotencyKey: _key,
            ));
      unawaited(forgetMessage(ref.read(captureNativeProvider), cap.id));
      Haptics.success();
      if (mounted) Navigator.of(context).pop(ResolveSheetResult.created);
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.isConflict && e.current != null) {
        Navigator.of(context).pop(ResolveSheetResult.moved);
        return;
      }
      final issues = _issuesOf(e);
      setState(() {
        _issues = issues;
        _error = issues.isNotEmpty
            ? 'Check the highlighted fields.'
            : (e is ApiException ? e.userMessage : 'Something went wrong. Try again.');
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _discard() async {
    final ok = await confirmDestructive(
      context,
      title: 'Discard this message?',
      body: "It won't become a transaction.",
      action: 'Discard',
    );
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Gone already counts as discarded.
      await ref.read(saveRunnerProvider).orThrow(() => ref.read(reviewApiProvider).discardCapture(cap.id), deleting: true);
      unawaited(forgetMessage(ref.read(captureNativeProvider), cap.id));
      Haptics.success();
      if (mounted) Navigator.of(context).pop(ResolveSheetResult.discarded);
    } catch (e) {
      if (mounted) setState(() => _error = e is ApiException ? e.userMessage : 'Something went wrong. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final categories = ref.watch(categoriesProvider).value ?? const <Category>[];
    final banks = _banks(accounts);
    final cards = _cards(accounts);
    // Offered when there is a card to pay and an account to pay it from.
    final billOffered = cards.isNotEmpty && banks.isNotEmpty;
    final bill = _bill && billOffered;
    final from = _pick(banks, _fromId);
    final to = _pick(cards, _toId);
    final c = context.colors;
    Widget issue(String path) => _issues[path] == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.s),
            child: Semantics(
              liveRegion: true,
              child: Text(_issues[path]!, key: Key('issue-$path'), style: tt.bodySmall?.copyWith(color: c.expense)),
            ),
          );
    final canCreate = bill
        ? !_busy && _draft.amount != null && from != null && to != null
        : !_busy && _draft.amount != null && _draft.accountId != null && _draft.categoryId != null;
    final hint = bill
        ? (from == null
              ? 'Choose the account you paid from.'
              : to == null
              ? 'Choose the card you paid.'
              : _draft.amount == null
              ? 'Enter the amount to add it.'
              : null)
        : _draft.accountId == null
        ? 'Choose an account to add it.'
        : _draft.amount == null
        ? 'Enter the amount to add it.'
        : _draft.categoryId == null
        ? 'Pick a category to add it.'
        : null;

    final body = ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.l),
      children: [
        InlineMessage(message: captureReasonCopy(cap.reason), icon: LucideIcons.circleQuestionMark),
        if (_foreign) ...[
          const SizedBox(height: AppSpace.s),
          InlineMessage(
            message: 'The message was in ${cap.currency}. Enter the amount in your own currency.',
            icon: LucideIcons.arrowLeftRight,
          ),
        ],
        GroupedSection(
          header: 'From your phone',
          children: [
            ListRow(title: [channelShort(cap.channel), ?cap.sender].join(' · '), value: formatWhen(cap.receivedAt, now: zonedNowOf(context))),
          ],
        ),
        MessagePreview(captureId: cap.id),
        // 16 above the switch group; 24 above the heading when the heading follows the message directly.
        SizedBox(height: billOffered ? AppSpace.gutter : AppSpace.l),
        if (billOffered) ...[
          GroupedSection(
            footer: bill ? 'Recorded as a transfer from your bank to the card, so it is not counted as spending.' : null,
            children: [
              MergeSemantics(
                child: ListRow(
                  key: const Key('paidCardBill'),
                  title: 'Paid my card bill',
                  trailing: Switch(
                    value: bill,
                    onChanged: _busy
                        ? null
                        : (v) {
                            Haptics.select();
                            setState(() {
                              _bill = v;
                              _issues = const {};
                              _error = null;
                            });
                          },
                  ),
                  onTap: _busy
                      ? null
                      : () {
                          Haptics.select();
                          setState(() {
                            _bill = !bill;
                            _issues = const {};
                            _error = null;
                          });
                        },
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.l),
        ],
        FieldHeading(bill ? 'Card bill payment' : 'Add as transaction', inGroup: true),
        TxnFields(
          draft: _draft,
          accounts: accounts,
          categories: categories,
          showDate: false,
          enabled: !_busy,
          keypadOpen: _draft.amount == null,
          transferRows: bill
              ? [
                  AccountFieldRow(
                    key: const Key('billFrom'),
                    label: 'Paid from',
                    account: from,
                    onTap: _busy ? null : () => _pickFrom(banks),
                  ),
                  issue('accountId'),
                  AccountFieldRow(
                    key: const Key('billTo'),
                    label: 'Card paid',
                    account: to,
                    onTap: _busy ? null : () => _pickTo(cards),
                  ),
                  issue('toAccountId'),
                ]
              : null,
        ),
        issue('amount'),
        if (!bill) ...[issue('accountId'), issue('categoryId')],
        if (cap.last4 != null)
          GroupedSection(
            footer: bill
                ? 'Messages mentioning …${cap.last4} go to this card.'
                : 'Messages mentioning …${cap.last4} go to this account.',
            children: [
              ListRow(
                title: 'Match this account next time',
                trailing: Switch(
                  value: _remember,
                  onChanged: _busy
                      ? null
                      : (v) {
                          Haptics.select();
                          setState(() => _remember = v);
                        },
                ),
              ),
            ],
          ),
        GroupedSection(
          header: 'Remove',
          children: [ListRow(title: 'Not a payment', destructive: true, onTap: _busy ? null : _discard)],
        ),
      ],
    );

    return Column(
      children: [
        SheetHeader(
          title: 'Needs an account',
          leading: SheetAction('Cancel', onPressed: _busy ? null : () => Navigator.of(context).maybePop()),
        ),
        Expanded(
          child: PinnedActions(
            inSheet: true,
            body: body,
            actions: [
              if (_error != null) InlineMessage(message: _error!, icon: LucideIcons.circleAlert, warn: true),
              if (hint != null && !_busy) Text(hint, textAlign: TextAlign.center, style: tt.bodySmall),
              FilledButton(
                onPressed: canCreate ? _create : null,
                child: Text(bill ? 'Add card payment' : 'Add as transaction'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_error.dart';
import '../../core/api/idempotency.dart';
import '../../core/api/models.dart';
import '../../core/api/rules_api.dart';
import '../../core/balance_preview.dart';
import '../../core/category_style.dart';
import '../../core/labels.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/refunds.dart';
import '../../core/rules.dart';
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'refund_widgets.dart';
import 'review_widgets.dart';
import 'txn_form.dart';

/// What the sheet did, for the list to report inline.
enum ReviewSheetResult { confirmed, corrected, voided }

/// Detail sheet for an unreviewed auto-captured transaction.
class TxnReviewSheet extends ConsumerStatefulWidget {
  const TxnReviewSheet({super.key, required this.txn});
  final ReviewTransaction txn;

  @override
  ConsumerState<TxnReviewSheet> createState() => _TxnReviewSheetState();
}

class _TxnReviewSheetState extends ConsumerState<TxnReviewSheet> {
  late final TxnDraft _draft;
  String? _reason;
  bool _always = false;
  bool _busy = false;
  String? _error;

  // Same action + same body reuses its key, so a retry after a dropped
  // connection is applied once. A different body gets a fresh key.
  final Map<String, String> _keys = {};
  String _keyFor(String action, Object body) => _keys.putIfAbsent('$action:${jsonEncode(body)}', newIdempotencyKey);

  // For the refund match card; holds the container, so it outlives the sheet.
  late final RefundActions _refunds = RefundActions(ProviderScope.containerOf(context, listen: false));

  ReviewTransaction get t => widget.txn;
  bool get _editable => t.type == 'income' || t.type == 'expense';

  @override
  void initState() {
    super.initState();
    _draft = TxnDraft(
      amount: t.amount,
      type: t.type,
      accountId: t.accountId,
      date: t.date.toLocal(),
      category: t.category,
      description: t.description,
    )..addListener(_onDraft);
  }

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  /// Suggest a reason from the first thing the user changed.
  void _onDraft() {
    final ch = _changes();
    if (_reason == null && ch.isNotEmpty) {
      final first = ch.keys.first;
      _reason = switch (first) {
        'amount' => 'wrong_amount',
        'type' => 'wrong_type',
        'accountId' => 'wrong_account',
        'date' => 'wrong_date',
        'category' => 'wrong_category',
        'description' => 'wrong_merchant',
        _ => 'other',
      };
    }
    // Swiping the sheet away with edits asks first.
    SheetDiscardGuard.setDirty(context, ch.isNotEmpty);
    setState(() {});
  }

  bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  Map<String, Object> _changes() {
    final out = <String, Object>{};
    final amount = _draft.amount;
    if (amount != null && amount != t.amount) out['amount'] = amount;
    if (_draft.type != t.type) out['type'] = _draft.type;
    if (_draft.accountId != null && _draft.accountId != t.accountId) out['accountId'] = _draft.accountId!;
    if (!_sameDay(_draft.date, t.date.toLocal())) out['date'] = _draft.date.toUtc().toIso8601String();
    final cat = _draft.categoryCtrl.text.trim();
    if (cat.isNotEmpty && cat != t.category) out['category'] = cat;
    final desc = _draft.descriptionCtrl.text.trim();
    if (desc != t.description) out['description'] = desc;
    return out;
  }

  Future<void> _run(Future<void> Function() action, ReviewSheetResult result) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      Haptics.success();
      if (!mounted) return;
      SheetDiscardGuard.setDirty(context, false);
      Navigator.of(context).pop(result);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.userMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() =>
      _run(() => ref.read(reviewApiProvider).confirm(t.id, idempotencyKey: _keyFor('confirm', const {})), ReviewSheetResult.confirmed);

  /// The merchant text the bank gave, which a rule would match on.
  String get _merchant => t.description.trim();

  /// "Always do this" is offered once the person fixed the category or the
  /// name, and only when there is a merchant text to match on.
  bool _offerRule(Map<String, Object> changes) =>
      _editable && _merchant.length >= 2 && (changes.containsKey('category') || changes.containsKey('description'));

  /// What the rule would set, from what the person just fixed.
  ({String? category, String? name}) _ruleSets(Map<String, Object> changes) {
    final category = changes['category'];
    final name = changes['description'];
    return (
      category: category is String ? category.toLowerCase() : null,
      name: name is String && name.isNotEmpty ? name : null,
    );
  }

  String _ruleSummary(Map<String, Object> changes) {
    final s = _ruleSets(changes);
    return [if (s.category != null) categoryLabel(s.category!), if (s.name != null) 'named ${s.name}'].join(', ');
  }

  Future<void> _save() {
    final changes = _changes();
    final reason = _reason ?? 'other';
    final body = {'changes': changes, 'reason': reason};
    final always = _always && _offerRule(changes);
    final messenger = ScaffoldMessenger.of(context);
    final rules = ref.read(rulesApiProvider);
    return _run(() async {
      await ref.read(reviewApiProvider).correct(t.id, changes: changes, reason: reason, idempotencyKey: _keyFor('correct', body));
      // The correction is saved. A rule that cannot be added must not undo it.
      if (always) await _addRule(rules, messenger, changes);
    }, ReviewSheetResult.corrected);
  }

  Future<void> _addRule(RulesApi api, ScaffoldMessengerState messenger, Map<String, Object> changes) async {
    final sets = _ruleSets(changes);
    final summary = _ruleSummary(changes);
    try {
      final rule = await api.create(
        field: RuleField.merchant,
        value: _merchant,
        category: sets.category,
        merchantName: sets.name,
        idempotencyKey: _keyFor('rule', {'value': _merchant, 'category': sets.category, 'name': sets.name}),
      );
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Rule added: $_merchant to $summary'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () async {
                try {
                  await api.delete(rule.id, idempotencyKey: newIdempotencyKey());
                  Haptics.success();
                } catch (_) {
                  messenger.showSnackBar(
                    const SnackBar(content: Text("Couldn't remove the rule. Remove it in Settings > Categorise rules.")),
                  );
                }
              },
            ),
          ),
        );
    } catch (e) {
      final why = e is ApiException ? (e.code == 'CONFLICT' ? 'You already have a rule for $_merchant.' : e.userMessage) : 'Try again from Settings.';
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text("Correction saved. Couldn't add the rule. $why")));
    }
  }

  Future<void> _void(String reason) async {
    final isDup = reason == 'duplicate';
    final ok = await confirmDestructive(
      context,
      title: isDup ? 'Mark as duplicate?' : 'Not a transaction?',
      body:
          'This removes ${formatPaise(t.amount)} from ${t.accountName ?? 'the account'} and reverses its balance effect. '
          'The original message stays on record.',
      action: isDup ? 'Mark duplicate' : 'Remove',
    );
    if (!ok || !mounted) return;
    await _run(() async {
      await ref
          .read(reviewApiProvider)
          .correct(t.id, changes: const {}, reason: reason, idempotencyKey: _keyFor('void', {'reason': reason}));
    }, ReviewSheetResult.voided);
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final c = context.colors;
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final changes = _changes();
    final amountValid = _draft.amount != null;
    final canSave = _editable && changes.isNotEmpty && amountValid && _reason != null && !_busy;
    final preview = amountValid
        ? previewBalance(
            oldAccountId: t.accountId,
            oldType: t.type,
            oldAmount: t.amount,
            newAccountId: _draft.accountId ?? t.accountId,
            newType: _draft.type,
            newAmount: _draft.amount!,
          )
        : const <BalanceChange>[];
    String nameOf(String id) =>
        accounts.where((a) => a.id == id).map((a) => a.name).firstOrNull ?? (id == t.accountId ? t.accountName ?? 'Account' : 'Account');
    final current = accounts.where((a) => a.id == (_draft.accountId ?? t.accountId)).firstOrNull;

    // Under the amount: the account balance, or the live preview once
    // something changed (the reference "Balance: …" line).
    final balanceLine = Semantics(
      liveRegion: true,
      container: true,
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpace.xs),
        child: Column(
          children: [
            if (changes.isEmpty) ...[
              if (current != null) Text('Balance: ${formatPaise(current.balance)}', textAlign: TextAlign.center, style: tt.bodyMedium),
            ] else if (preview.isEmpty)
              Text('No balance change', textAlign: TextAlign.center, style: tt.bodyMedium)
            else
              for (final p in preview)
                Text(
                  '${nameOf(p.accountId)}: ${p.delta > 0 ? 'goes up by' : 'goes down by'} '
                  '${formatSignedPaise(p.delta.abs(), isCredit: p.delta > 0)}',
                  textAlign: TextAlign.center,
                  style: tt.bodyMedium?.copyWith(color: c.ink),
                ),
          ],
        ),
      ),
    );

    final edited = _editable && changes.isNotEmpty;
    final primary = edited
        ? FilledButton(onPressed: canSave ? _save : null, child: const Text('Save correction'))
        : FilledButton.icon(onPressed: _busy ? null : _confirm, icon: const Icon(Icons.check_rounded), label: const Text('Looks right'));

    return Column(
      children: [
        SheetHeader(
          title: 'Review payment',
          leading: SheetAction('Cancel', onPressed: _busy ? null : () => Navigator.of(context).maybePop()),
        ),
        Expanded(
          child: PinnedActions(
            inSheet: true,
            actions: [
              if (_error != null) InlineMessage(message: _error!, icon: Icons.error_outline, warn: true),
              if (edited && _reason == null)
                Text("Pick what's wrong to save the correction.", textAlign: TextAlign.center, style: tt.bodySmall),
              primary,
            ],
            body: ListView(
              padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.l),
              children: [
                SourceBanner(source: t.source),
                const SizedBox(height: AppSpace.m),
                if (t.type == 'income' && t.refundSuggestion != null) ...[
                  RefundMatchCard(
                    creditId: t.id,
                    creditAmount: t.amount,
                    creditTitle: t.description.isNotEmpty ? t.description : 'Money back',
                    original: t.refundSuggestion!,
                    actions: _refunds,
                  ),
                  const SizedBox(height: AppSpace.m),
                ],
                if (!_editable) ...[
                  Center(
                    child: AmountText(paise: t.amount, isCredit: t.type == 'income', size: 44, showSign: false, neutral: true),
                  ),
                  const SizedBox(height: AppSpace.m),
                  const InlineMessage(message: "Transfers can't be corrected from the phone. Use the web app."),
                ] else ...[
                  TxnFields(draft: _draft, accounts: accounts, enabled: !_busy, belowAmount: balanceLine),
                  if (edited) ...[
                    const SizedBox(height: AppSpace.l),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
                      child: Text("What's wrong?", style: tt.titleSmall),
                    ),
                    const SizedBox(height: AppSpace.s),
                    Wrap(
                      spacing: AppSpace.s,
                      runSpacing: AppSpace.s,
                      children: [
                        for (final e in correctionReasons.entries)
                          ChoiceChip(
                            label: Text(e.value),
                            selected: _reason == e.key,
                            onSelected: _busy
                                ? null
                                : (s) {
                                    Haptics.select();
                                    setState(() => _reason = s ? e.key : null);
                                  },
                          ),
                      ],
                    ),
                  ],
                ],
                if (_offerRule(changes)) ...[
                  const SizedBox(height: AppSpace.l),
                  GroupedSection(
                    footer: 'Next time $_merchant shows up, it is filed as ${_ruleSummary(changes)}. Undo it right after, or manage rules in Settings.',
                    children: [
                      ListRow(
                        title: 'Always do this for $_merchant',
                        trailing: Switch(
                          value: _always,
                          onChanged: _busy
                              ? null
                              : (v) {
                                  Haptics.select();
                                  setState(() => _always = v);
                                },
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: AppSpace.l),
                RawTextBlock(
                  mask: true,
                  text: t.sourceCapture?.text,
                  label: t.sourceCapture == null
                      ? null
                      : 'In use · ${t.sourceCapture!.source.label} · ${formatWhen(t.sourceCapture!.receivedAt)}',
                ),
                const SizedBox(height: AppSpace.m),
                AlsoSeenIn(captures: t.alsoSeenIn, txn: t),
                if (_editable)
                  GroupedSection(
                    header: 'Remove',
                    footer: 'Removing reverses its balance effect. The original message stays on record.',
                    children: [
                      ListRow(title: 'Not a transaction', destructive: true, onTap: _busy ? null : () => _void('not_a_transaction')),
                      ListRow(title: 'Duplicate', destructive: true, onTap: _busy ? null : () => _void('duplicate')),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

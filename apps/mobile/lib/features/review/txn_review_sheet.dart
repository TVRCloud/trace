import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/dates.dart' show zonedNowOf;
import '../../core/offline/save_runner.dart';
import '../../core/api/api_error.dart';
import '../../core/api/idempotency.dart';
import '../../core/api/models.dart';
import '../../core/api/review_models.dart';
import '../../core/balance_preview.dart';
import '../../core/kept_messages.dart';
import '../../core/labels.dart';
import '../../core/money.dart';
import '../../core/money_display.dart';
import '../../core/providers.dart';
import '../../core/categories.dart';
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets/messages.dart';
import '../../shared/widgets/rows.dart';
import '../../theme/tokens.dart';
import 'message_preview.dart';
import 'review_widgets.dart';
import 'txn_form.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// What the sheet did, for the list to report inline.
enum ReviewSheetResult { confirmed, corrected, voided }

/// Detail sheet for a captured payment waiting in Review: confirm it, fix what was read wrong (an ordinary edit of
/// the transaction, then confirm), or remove it (not mine, or a duplicate: a delete the list can Undo).
class TxnReviewSheet extends ConsumerStatefulWidget {
  const TxnReviewSheet({super.key, required this.item});
  final InboxItem item;

  @override
  ConsumerState<TxnReviewSheet> createState() => _TxnReviewSheetState();
}

class _TxnReviewSheetState extends ConsumerState<TxnReviewSheet> {
  late final TxnDraft _draft;
  bool _always = false;
  bool _busy = false;
  String? _error;

  // Same action + same body reuses its key, so a retry after a dropped connection is applied once.
  final Map<String, String> _keys = {};
  String _keyFor(String action, Object body) => _keys.putIfAbsent('$action:${jsonEncode(body)}', newIdempotencyKey);

  InboxItem get t => widget.item;

  @override
  void initState() {
    super.initState();
    _draft = TxnDraft(
      amount: t.amount,
      type: t.type,
      accountId: t.accountId,
      date: t.occurredAt.toLocal(),
      categoryId: t.categoryId,
      description: t.title,
    )..addListener(_onDraft);
  }

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  void _onDraft() {
    // Swiping the sheet away with edits asks first.
    SheetDiscardGuard.setDirty(context, _changes().isNotEmpty);
    setState(() {});
  }

  bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  /// The PATCH body: only what differs from what Trace read.
  Map<String, Object?> _changes() {
    final out = <String, Object?>{};
    final amount = _draft.amount;
    if (amount != null && amount != t.amount) out['amount'] = amount;
    if (_draft.type != t.type) out['type'] = _draft.type;
    if (_draft.accountId != null && _draft.accountId != t.accountId) out['accountId'] = _draft.accountId;
    if (_draft.categoryId != null && _draft.categoryId != t.categoryId) out['categoryId'] = _draft.categoryId;
    if (!_sameDay(_draft.date, t.occurredAt.toLocal())) {
      out['localDate'] = DateFormat('yyyy-MM-dd').format(_draft.date);
      out['occurredAt'] = _draft.date.millisecondsSinceEpoch;
    }
    final name = _draft.descriptionCtrl.text.trim();
    if (name != t.title) out['payee'] = name.isEmpty ? null : name;
    return out;
  }

  Future<void> _run(Future<void> Function() action, ReviewSheetResult result) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Retried on a weak connection with the same keys; every error is caught below (ticket 56).
      await ref.read(saveRunnerProvider).orThrow(action);
      unawaited(forgetMessage(ref.read(captureNativeProvider), t.capture?.id));
      Haptics.success();
      if (!mounted) return;
      SheetDiscardGuard.setDirty(context, false);
      Navigator.of(context).pop(result);
    } catch (e) {
      if (mounted) setState(() => _error = e is ApiException ? e.userMessage : 'Something went wrong. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() => _run(
    () => ref.read(reviewApiProvider).confirm(t.id, idempotencyKey: _keyFor('confirm', const {})),
    ReviewSheetResult.confirmed,
  );

  /// The merchant text a later payment would be matched on.
  String get _merchant => _draft.descriptionCtrl.text.trim();

  /// "Always do this" is offered once the person fixed the category or the name, and only with a merchant text.
  bool _offerRule(Map<String, Object?> changes) =>
      _merchant.length >= 2 &&
      _draft.categoryId != null &&
      (changes.containsKey('categoryId') || changes.containsKey('payee'));

  Future<void> _save() {
    final changes = _changes();
    final always = _always && _offerRule(changes);
    final api = ref.read(reviewApiProvider);
    return _run(() async {
      await api.correct(t.id, changes, idempotencyKey: _keyFor('correct', changes));
      // The edit is saved; confirming (optionally with a rule for this merchant) closes the item.
      await api.confirm(t.id, remember: always, idempotencyKey: _keyFor('confirm', {'remember': always}));
    }, ReviewSheetResult.corrected);
  }

  Future<void> _void(bool duplicate, String accountName) async {
    final ok = await confirmDestructive(
      context,
      title: duplicate ? 'Mark as duplicate?' : 'Not your payment?',
      body:
          'This removes ${formatPaise(t.amount)} from $accountName and reverses its balance effect. You can undo it right after.',
      action: duplicate ? 'Mark duplicate' : 'Remove',
    );
    if (!ok || !mounted) return;
    await _run(
      () => ref.read(reviewApiProvider).removeCaptured(t.id, idempotencyKey: _keyFor('remove', const {})),
      ReviewSheetResult.voided,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final c = context.colors;
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final categories = ref.watch(categoriesProvider).value ?? const <Category>[];
    final changes = _changes();
    final amountValid = _draft.amount != null;
    final edited = changes.isNotEmpty;
    final canSave = edited && amountValid && _draft.categoryId != null && !_busy;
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
    String nameOf(String id) => accounts.where((a) => a.id == id).map((a) => a.name).firstOrNull ?? 'Account';
    final current = accounts.where((a) => a.id == (_draft.accountId ?? t.accountId)).firstOrNull;

    // Under the amount: the account balance, or the live preview once something changed.
    final balanceLine = Semantics(
      liveRegion: true,
      container: true,
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpace.xs),
        child: Column(
          children: [
            if (!edited) ...[
              if (current != null)
                Text('Balance: ${balanceText(current.balance, credit: current.isCredit)}', textAlign: TextAlign.center, style: tt.bodyMedium),
            ] else if (preview.isEmpty)
              Text('No balance change', textAlign: TextAlign.center, style: tt.bodyMedium)
            else
              for (final p in preview)
                Text(
                  // The words carry the direction, so the amount has no sign ("goes down by ₹500.00", never "by −₹500.00").
                  '${nameOf(p.accountId)}: ${p.delta > 0 ? 'goes up by' : 'goes down by'} ${formatPaise(p.delta.abs())}',
                  textAlign: TextAlign.center,
                  style: tt.bodyMedium?.copyWith(color: c.ink),
                ),
          ],
        ),
      ),
    );

    final primary = edited
        ? FilledButton(onPressed: canSave ? _save : null, child: const Text('Save and confirm'))
        : FilledButton.icon(
            onPressed: _busy ? null : _confirm,
            icon: const Icon(LucideIcons.check),
            label: const Text('Looks right'),
          );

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
              if (_error != null) InlineMessage(message: _error!, icon: LucideIcons.circleAlert, warn: true),
              if (edited && _draft.categoryId == null)
                Text('Pick a category to save the change.', textAlign: TextAlign.center, style: tt.bodySmall),
              primary,
            ],
            body: ListView(
              padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.l),
              children: [
                SourceBanner(source: t.source),
                const SizedBox(height: AppSpace.m),
                TxnFields(
                  draft: _draft,
                  accounts: accounts,
                  categories: categories,
                  enabled: !_busy,
                  belowAmount: balanceLine,
                ),
                if (_offerRule(changes)) ...[
                  const SizedBox(height: AppSpace.l),
                  GroupedSection(
                    footer: 'Every later payment to $_merchant is filed under the category you chose.',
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
                if (t.capture case final cap?) ...[
                  const SizedBox(height: AppSpace.l),
                  GroupedSection(
                    header: 'From your phone',
                    children: [
                      ListRow(
                        title: [channelShort(cap.channel), ?cap.sender].join(' · '),
                        value: formatWhen(cap.receivedAt, now: zonedNowOf(context)),
                      ),
                    ],
                  ),
                  MessagePreview(captureId: cap.id),
                ],
                GroupedSection(
                  header: 'Remove',
                  footer: 'Removing reverses its balance effect. You can undo it right after.',
                  children: [
                    ListRow(
                      title: 'Not mine',
                      destructive: true,
                      onTap: _busy ? null : () => _void(false, nameOf(t.accountId)),
                    ),
                    ListRow(
                      title: 'Duplicate',
                      destructive: true,
                      onTap: _busy ? null : () => _void(true, nameOf(t.accountId)),
                    ),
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

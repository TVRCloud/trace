import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_error.dart';
import '../../core/api/idempotency.dart';
import '../../core/api/models.dart';
import '../../core/api/review_api.dart';
import '../../core/labels.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'review_widgets.dart';
import 'txn_form.dart';

enum ResolveSheetResult { created, linked, keptMine, usedSms, discarded }

/// Sheet for a queued ("Couldn't match") capture.
class CaptureResolveSheet extends ConsumerStatefulWidget {
  const CaptureResolveSheet({super.key, required this.capture});
  final Capture capture;

  @override
  ConsumerState<CaptureResolveSheet> createState() => _CaptureResolveSheetState();
}

class _CaptureResolveSheetState extends ConsumerState<CaptureResolveSheet> {
  late final TxnDraft _draft;
  bool _remember = true;
  bool _showCreate = false;
  bool _busy = false;
  String? _error;
  final Map<String, String> _keys = {};
  String _keyFor(String action, Object body) => _keys.putIfAbsent('$action:${jsonEncode(body)}', newIdempotencyKey);

  Capture get cap => widget.capture;
  ReviewTransaction? get related => cap.relatedTransaction;
  bool get _isDuplicateQuestion => cap.reason == 'possible_duplicate' && related != null;
  bool get _isConflict => cap.reason == 'source_conflict' && related != null;

  @override
  void initState() {
    super.initState();
    final p = cap.parsed;
    DateTime date = cap.receivedAt.toLocal();
    if (p.date != null) date = DateTime.tryParse(p.date!)?.toLocal() ?? date;
    _draft = TxnDraft(
      amount: p.amount,
      type: p.type ?? 'expense',
      accountId: related?.accountId ?? cap.suggestedAccountId,
      date: date,
      category: 'other',
      description: p.merchant ?? '',
    )..addListener(() => setState(() {}));
    _showCreate = !_isDuplicateQuestion && !_isConflict;
  }

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Future<void> _resolve(Map<String, Object> body, ResolveSheetResult result) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(reviewApiProvider).resolveCapture(cap.id, body, idempotencyKey: _keyFor('resolve', body));
      Haptics.success();
      if (mounted) Navigator.of(context).pop(result);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.userMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create() {
    final body = ResolveAction.create(
      accountId: _draft.accountId!,
      type: _draft.type,
      amount: _draft.amount!,
      category: _draft.categoryCtrl.text,
      description: _draft.descriptionCtrl.text,
      date: _draft.date,
      rememberDigits: cap.parsed.last4 != null && _remember,
    );
    return _resolve(body, ResolveSheetResult.created);
  }

  Future<void> _discard() async {
    final ok = await confirmDestructive(
      context,
      title: 'Discard this message?',
      body: "It won't become a transaction. It stays on record as discarded.",
      action: 'Discard',
    );
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(reviewApiProvider).discardCapture(cap.id, idempotencyKey: _keyFor('discard', const {}));
      Haptics.success();
      if (mounted) Navigator.of(context).pop(ResolveSheetResult.discarded);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.userMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final canCreate = !_busy && _draft.amount != null && _draft.accountId != null;
    final stacked = MediaQuery.textScalerOf(context).scale(16) > 24 || MediaQuery.sizeOf(context).width < 360;

    final body = ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.l),
      children: [
        InlineMessage(message: queueReasonCopy(cap.reason), icon: Icons.help_outline_rounded),
        const SizedBox(height: AppSpace.m),
        RawTextBlock(mask: true, text: cap.text, label: [channelShort(cap.channel), ?cap.sender, formatWhen(cap.receivedAt)].join(' · ')),
        const SizedBox(height: AppSpace.gutter),
        if (_isDuplicateQuestion && !_showCreate) ...[
          _RelatedCard(txn: related!),
          const SizedBox(height: AppSpace.m),
          _Pair(
            stacked: stacked,
            first: OutlinedButton(onPressed: _busy ? null : () => setState(() => _showCreate = true), child: const Text("It's separate")),
            second: FilledButton(
              onPressed: _busy ? null : () => _resolve(ResolveAction.link, ResolveSheetResult.linked),
              child: const Text('Same payment'),
            ),
          ),
        ],
        if (_isConflict) ...[
          _Pair(
            stacked: stacked,
            stretch: true,
            first: _ValuesCard(
              title: 'Yours',
              icon: Icons.person_outline,
              amount: related!.amount,
              type: related!.type,
              who: related!.description,
              date: related!.date,
            ),
            second: _ValuesCard(
              title: 'SMS says',
              icon: Icons.sms_outlined,
              amount: cap.parsed.amount,
              type: cap.parsed.type,
              who: cap.parsed.merchant,
              date: cap.parsed.date == null ? null : DateTime.tryParse(cap.parsed.date!),
            ),
          ),
          const SizedBox(height: AppSpace.m),
          _Pair(
            stacked: stacked,
            first: OutlinedButton(
              onPressed: _busy ? null : () => _resolve(ResolveAction.keepMine(), ResolveSheetResult.keptMine),
              child: const Text('Keep mine'),
            ),
            second: FilledButton(
              onPressed: _busy ? null : () => _resolve(ResolveAction.useSms, ResolveSheetResult.usedSms),
              child: const Text('Use SMS values'),
            ),
          ),
        ],
        if (_showCreate) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
            child: Text('Add as transaction', style: tt.titleSmall),
          ),
          const SizedBox(height: AppSpace.s),
          TxnFields(draft: _draft, accounts: accounts, enabled: !_busy, keypadOpen: _draft.amount == null),
          if (cap.parsed.last4 != null)
            GroupedSection(
              footer: 'Messages mentioning …${cap.parsed.last4} go to this account.',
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
        ],
        if (_error != null && !_showCreate) ...[
          const SizedBox(height: AppSpace.m),
          InlineMessage(message: _error!, icon: Icons.error_outline, warn: true),
        ],
        GroupedSection(
          header: 'Remove',
          children: [ListRow(title: 'Discard', destructive: true, onTap: _busy ? null : _discard)],
        ),
      ],
    );

    return Column(
      children: [
        SheetHeader(
          title: "Couldn't match",
          leading: SheetAction('Cancel', onPressed: _busy ? null : () => Navigator.of(context).maybePop()),
        ),
        Expanded(
          child: !_showCreate
              ? body
              : PinnedActions(
                  inSheet: true,
                  body: body,
                  actions: [
                    if (_error != null) InlineMessage(message: _error!, icon: Icons.error_outline, warn: true),
                    if (!canCreate && !_busy)
                      Text(
                        _draft.accountId == null ? 'Choose an account to add it.' : 'Enter the amount to add it.',
                        textAlign: TextAlign.center,
                        style: tt.bodySmall,
                      ),
                    FilledButton(onPressed: canCreate ? _create : null, child: const Text('Add as transaction')),
                  ],
                ),
        ),
      ],
    );
  }
}

class _Pair extends StatelessWidget {
  const _Pair({required this.stacked, required this.first, required this.second, this.stretch = false});
  final bool stacked;
  final Widget first;
  final Widget second;

  /// Match the two children's heights (side-by-side value cards).
  final bool stretch;
  @override
  Widget build(BuildContext context) {
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          first,
          const SizedBox(height: AppSpace.m),
          second,
        ],
      );
    }
    final row = Row(
      crossAxisAlignment: stretch ? CrossAxisAlignment.stretch : CrossAxisAlignment.start,
      children: [
        Expanded(child: first),
        const SizedBox(width: AppSpace.m),
        Expanded(child: second),
      ],
    );
    return stretch ? IntrinsicHeight(child: row) : row;
  }
}

class _RelatedCard extends StatelessWidget {
  const _RelatedCard({required this.txn});
  final ReviewTransaction txn;
  @override
  Widget build(BuildContext context) {
    final who = txn.description.isNotEmpty ? txn.description : txn.category;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Looks like the same payment as ${formatPaise(txn.amount)} at $who, ${formatWhen(txn.date)} (from ${channelShort(txn.source)})',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ],
      ),
    );
  }
}

class _ValuesCard extends StatelessWidget {
  const _ValuesCard({required this.title, required this.icon, this.amount, this.type, this.who, this.date});
  final String title;
  final IconData icon;
  final int? amount;
  final String? type;
  final String? who;
  final DateTime? date;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(AppSpace.gutter),
      decoration: BoxDecoration(
        color: Color.alphaBlend(context.colors.card2, context.colors.bg),
        borderRadius: BorderRadius.circular(AppRadii.row),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18),
              const SizedBox(width: AppSpace.s),
              Flexible(child: Text(title, style: tt.labelLarge)),
            ],
          ),
          const SizedBox(height: AppSpace.s),
          if (amount != null) AmountText(paise: amount!, isCredit: type == 'income', counterparty: who, size: 16),
          if (who != null && who!.isNotEmpty) Text(who!, style: tt.bodyMedium),
          if (date != null) Text(formatWhen(date!), style: tt.bodySmall),
        ],
      ),
    );
  }
}

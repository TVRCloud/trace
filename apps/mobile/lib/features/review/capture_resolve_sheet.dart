import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'message_preview.dart';
import 'review_widgets.dart';
import 'txn_form.dart';

enum ResolveSheetResult { created, discarded }

/// Sheet for a message Trace could not match ("Couldn't match"): make the transaction with an account and a
/// category, or discard it (not a payment).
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

  /// One id and one key per sheet: a retry after a dropped reply is applied once.
  final String _transactionId = newUuidV7();
  final String _key = newIdempotencyKey();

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
    });
    try {
      // Retried on a weak connection with the same transaction id and key (ticket 56).
      await ref.read(saveRunnerProvider).orThrow(() => ref
          .read(reviewApiProvider)
          .resolveCapture(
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
      if (mounted) setState(() => _error = e is ApiException ? e.userMessage : 'Something went wrong. Try again.');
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
    final canCreate = !_busy && _draft.amount != null && _draft.accountId != null && _draft.categoryId != null;
    final hint = _draft.accountId == null
        ? 'Choose an account to add it.'
        : _draft.amount == null
        ? 'Enter the amount to add it.'
        : _draft.categoryId == null
        ? 'Pick a category to add it.'
        : null;

    final body = ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.l),
      children: [
        InlineMessage(message: captureReasonCopy(cap.reason), icon: Icons.help_outline_rounded),
        if (_foreign) ...[
          const SizedBox(height: AppSpace.s),
          InlineMessage(
            message: 'The message was in ${cap.currency}. Enter the amount in your own currency.',
            icon: Icons.currency_exchange_rounded,
          ),
        ],
        const SizedBox(height: AppSpace.m),
        GroupedSection(
          header: 'From your phone',
          children: [
            ListRow(title: [channelShort(cap.channel), ?cap.sender].join(' · '), value: formatWhen(cap.receivedAt)),
          ],
        ),
        MessagePreview(captureId: cap.id),
        const SizedBox(height: AppSpace.gutter),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
          child: Text('Add as transaction', style: tt.titleSmall),
        ),
        const SizedBox(height: AppSpace.s),
        TxnFields(
          draft: _draft,
          accounts: accounts,
          categories: categories,
          showDate: false,
          enabled: !_busy,
          keypadOpen: _draft.amount == null,
        ),
        if (cap.last4 != null)
          GroupedSection(
            footer: 'Messages mentioning …${cap.last4} go to this account.',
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
          title: "Couldn't match",
          leading: SheetAction('Cancel', onPressed: _busy ? null : () => Navigator.of(context).maybePop()),
        ),
        Expanded(
          child: PinnedActions(
            inSheet: true,
            body: body,
            actions: [
              if (_error != null) InlineMessage(message: _error!, icon: Icons.error_outline, warn: true),
              if (hint != null && !_busy) Text(hint, textAlign: TextAlign.center, style: tt.bodySmall),
              FilledButton(onPressed: canCreate ? _create : null, child: const Text('Add as transaction')),
            ],
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/bills_api.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/idempotency.dart';
import '../../core/api/models.dart';
import '../../core/bills.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../shared/account_picker.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'bills_look.dart';

/// One bill: what it is, when it is due, and the way to pay it. Returns true
/// when it was marked paid, null if closed.
Future<bool?> showBillSheet(BuildContext context, Bill bill) =>
    showAppSheet<bool>(
      context,
      detents: false,
      builder: (_) => BillSheet(bill: bill),
    );

/// What the server's refusal means for the person.
String billErrorText(Object e) {
  if (e is! ApiException) return "Couldn't mark it paid. Try again.";
  if (isOldServer(e)) {
    return "This server can't mark bills paid from the app yet. Update the server.";
  }
  return switch (e.reason) {
    'ALREADY_PAID' => 'This bill was already paid. Refreshing the list.',
    'NOT_PAYABLE' => "A card statement can't be marked paid here.",
    'INVALID_BILL' => 'This bill is no longer on your list. Refreshing.',
    _ => e.userMessage,
  };
}

class BillSheet extends ConsumerStatefulWidget {
  const BillSheet({super.key, required this.bill});
  final Bill bill;

  @override
  ConsumerState<BillSheet> createState() => _BillSheetState();
}

class _BillSheetState extends ConsumerState<BillSheet> {
  Account? _account;
  SavePhase _phase = SavePhase.idle;
  String? _error;
  // One key for this bill and account, so a retry of the same tap is applied once.
  final Map<String, String> _keys = {};

  Bill get _bill => widget.bill;
  bool get _busy => _phase != SavePhase.idle;

  Future<void> _pickAccount() async {
    List<Account> accounts;
    try {
      accounts = await ref.read(accountsProvider.future);
    } catch (_) {
      accounts = const [];
    }
    if (!mounted) return;
    final choice = await showAccountPicker(
      context,
      accounts: accounts,
      selectedId: _account?.id,
      allowAll: true,
      allLabel: 'None, just track it',
      title: 'Paid from',
    );
    if (choice == null || !mounted) return;
    setState(
      () => _account = accounts.where((a) => a.id == choice.id).firstOrNull,
    );
  }

  Future<void> _pay() async {
    if (_busy) return;
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    try {
      final key = _keys.putIfAbsent(
        '${_bill.id}:${_account?.id}',
        newIdempotencyKey,
      );
      await ref
          .read(billsApiProvider)
          .pay(_bill.id, accountId: _account?.id, idempotencyKey: key);
      Haptics.success();
      refreshAfterBillWrite(ref);
      if (!mounted) return;
      setState(() => _phase = SavePhase.done);
      await Future<void>.delayed(
        Motion.of(context, const Duration(milliseconds: 420)),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      Haptics.warn();
      // Already paid or gone: the list is stale, so reload it behind the sheet.
      if (e.reason == 'ALREADY_PAID' || e.reason == 'INVALID_BILL') {
        ref.invalidate(billsProvider);
      }
      setState(() {
        _phase = SavePhase.idle;
        _error = billErrorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = _bill;
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final hidden = ref.watch(balanceHiddenProvider);
    final now = DateTime.now();
    final bucket = billBucket(b);
    final tone = bucketColor(context, bucket);
    final tint = kindColor(b.kind);
    final money = hidden ? '••••' : formatRupees(b.amount);
    final explain = switch (b.kind) {
      BillKind.recurring => 'Marks this payment as paid and takes it from the account it is set on.',
      BillKind.loan =>
        'Records a repayment of the full amount. To pay part of it, use Loans.',
      BillKind.card =>
        'A card statement is paid by recording the payment on the card.',
    };
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: kindLabel(b.kind),
            leading: SheetAction(
              'Close',
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
            ),
          ),
          Flexible(
            child: ScrollFade(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.gutter,
                  AppSpace.s,
                  AppSpace.gutter,
                  AppSpace.s,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: tint.withValues(alpha: 0.16),
                        ),
                        child: Icon(kindIcon(b.kind), size: 28, color: tint),
                      ),
                    ),
                    const SizedBox(height: AppSpace.m),
                    Semantics(
                      label: 'Amount',
                      value: hidden ? 'hidden' : spokenPaise(b.amount),
                      excludeSemantics: true,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          money,
                          key: const ValueKey('amount'),
                          style: displayMoney(context, size: 48),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      b.title,
                      style: t.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${dueText(b.daysUntil)}, ${fullDate(b.dueDate, now)}',
                      style: t.bodyMedium?.copyWith(
                        color: bucket == BillBucket.overdue ? tone : c.ink2,
                        fontWeight: bucket == BillBucket.overdue
                            ? FontWeight.w600
                            : null,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpace.l),
                    if (b.kind == BillKind.loan && b.canMarkPaid) ...[
                      GroupedSection(
                        children: [
                          ListRow(
                            key: const ValueKey('paid-from'),
                            leading: const RowIcon(
                              LucideIcons.landmark,
                              color: RowColors.graphite,
                            ),
                            title: 'Paid from',
                            value: _account?.name ?? 'None',
                            chevron: true,
                            onTap: _busy ? null : _pickAccount,
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpace.m),
                    ],
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.xs,
                      ),
                      child: Text(
                        explain,
                        style: t.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: AppSpace.m),
                      InlineMessage(
                        warn: true,
                        icon: Icons.error_outline_rounded,
                        message: _error!,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.gutter,
              AppSpace.s,
              AppSpace.gutter,
              AppSpace.m,
            ),
            child: b.canMarkPaid
                ? ProgressButton(
                    label: 'Mark as paid',
                    doneLabel: 'Paid',
                    phase: _phase,
                    onPressed: _pay,
                  )
                : SizedBox(
                    width: double.infinity,
                    height: AppSizes.button,
                    child: FilledButton(
                      onPressed: () {
                        final router = GoRouter.of(context);
                        Navigator.of(context).pop();
                        router.push('/plan/credit-cards');
                      },
                      child: const Text('Open credit cards'),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

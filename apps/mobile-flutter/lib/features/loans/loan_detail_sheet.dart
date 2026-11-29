import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/loans_api.dart';
import '../../core/loans.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'loan_sheets.dart';
import 'loan_style.dart';

/// One loan in full: how much is repaid, what is left, the payments so far,
/// and what can be done with it. Watches the list, so a payment made from
/// here (or on another phone) shows up without closing the sheet.
Future<void> showLoanDetail(BuildContext context, String loanId) =>
    showAppSheet<void>(
      context,
      detents: false,
      builder: (_) => LoanDetailSheet(loanId: loanId),
    );

class LoanDetailSheet extends ConsumerStatefulWidget {
  const LoanDetailSheet({super.key, required this.loanId});
  final String loanId;

  @override
  ConsumerState<LoanDetailSheet> createState() => _LoanDetailSheetState();
}

class _LoanDetailSheetState extends ConsumerState<LoanDetailSheet> {
  bool _working = false;

  void _said(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _repay(Loan loan) async {
    Haptics.select();
    final result = await showRepaymentSheet(context, loan);
    if (result != null && result.isSettled) {
      _said('${loan.counterparty} is settled');
    }
  }

  Future<void> _settle(Loan loan, bool settled) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      await ref.read(loansProvider.notifier).edit(loan.id, isSettled: settled);
      Haptics.success();
    } on ApiException catch (e) {
      Haptics.warn();
      _said(e.userMessage);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _delete(Loan loan) async {
    final ok = await confirmDestructive(
      context,
      title: 'Delete the loan with ${loan.counterparty}?',
      body: 'The loan and its repayments are removed, and any account balance they changed is put back.',
      action: 'Delete',
    );
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    setState(() => _working = true);
    try {
      await ref.read(loansProvider.notifier).delete(loan.id);
      nav.pop();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Loan deleted')));
    } on ApiException catch (e) {
      if (mounted) setState(() => _working = false);
      _said(e.userMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final loans = ref.watch(loansProvider).value ?? const <Loan>[];
    final loan = loans.where((l) => l.id == widget.loanId).firstOrNull;
    if (loan == null) {
      // Deleted on another phone: nothing left to show.
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.xl),
          child: Center(
            child: Text(
              'This loan is gone.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ),
      );
    }
    final hidden = ref.watch(balanceHiddenProvider);
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final tint = loan.isSettled ? RowColors.yellow : loanColor(loan.direction);
    String money(int p) => hidden ? '••••' : formatPaise(p);
    final due = dueLine(loan, DateTime.now());
    final overdue = loan.isOverdue(DateTime.now());
    final percent = (loan.progress * 100).floor();
    final who = loan.counterparty;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: who,
            leading: SheetAction(
              'Close',
              onPressed: () => Navigator.of(context).pop(),
            ),
            trailing: SheetAction(
              'Edit',
              onPressed: _working
                  ? null
                  : () async {
                      final saved = await showLoanForm(context, loan: loan);
                      if (saved != null) _said('Loan updated');
                    },
            ),
          ),
          Flexible(
            child: ScrollFade(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.gutter,
                  AppSpace.s,
                  AppSpace.gutter,
                  AppSpace.m,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      container: true,
                      label:
                          '${directionSentence(loan)}. ${loan.isSettled ? 'Settled' : '${hidden ? 'Amount hidden' : '${spokenPaise(loan.owed)} left'}, $percent percent repaid'}'
                          '${due == null ? '' : '. $due'}',
                      child: ExcludeSemantics(
                        child: Column(
                          children: [
                            ProgressRing(
                              value: loan.isSettled ? 1 : loan.progress,
                              color: tint,
                              size: 112,
                              stroke: 9,
                              child: loan.isSettled
                                  ? Icon(
                                      LucideIcons.badgeCheck,
                                      size: 40,
                                      color: c.ink,
                                    )
                                  : MediaQuery.withClampedTextScaling(
                                      maxScaleFactor: 1.2,
                                      child: Text(
                                        '$percent%',
                                        style: t.titleLarge?.copyWith(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                            ),
                            const SizedBox(height: AppSpace.m),
                            HeroFigure(
                              text: money(loan.owed),
                              paise: hidden ? null : loan.owed,
                              format: formatPaise,
                              style: displayMoney(context, size: 40),
                            ),
                            const SizedBox(height: AppSpace.xs),
                            Text(
                              loan.isSettled
                                  ? '${money(loan.principal)} ${loan.isLent ? 'paid back to you' : 'paid back'}'
                                  : (loan.isLent
                                        ? 'left to get back, of ${money(loan.principal)}'
                                        : 'left to pay, of ${money(loan.principal)}'),
                              style: t.bodyMedium,
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.m),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: AppSpace.s,
                      runSpacing: AppSpace.s,
                      children: [
                        StatusPill(
                          icon: loan.isLent
                              ? LucideIcons.arrowUpRight
                              : LucideIcons.arrowDownLeft,
                          label: directionSentence(loan),
                        ),
                        if (loan.isSettled)
                          const StatusPill(
                            icon: LucideIcons.check,
                            label: 'Settled',
                            tone: PillTone.good,
                          )
                        else if (due != null)
                          StatusPill(
                            icon: overdue
                                ? LucideIcons.triangleAlert
                                : LucideIcons.calendar,
                            label: due,
                            tone: overdue ? PillTone.bad : PillTone.neutral,
                          ),
                        if (loan.interestRate > 0)
                          StatusPill(
                            icon: LucideIcons.percent,
                            label: '${_rate(loan.interestRate)} a year',
                          ),
                      ],
                    ),
                    if (loan.description != null) ...[
                      const SizedBox(height: AppSpace.m),
                      Text(
                        loan.description!,
                        style: t.bodyMedium,
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: AppSpace.l),
                    _History(loanId: loan.id, loan: loan, hidden: hidden),
                    const SizedBox(height: AppSpace.m),
                    GroupedSection(
                      dividerIndent: AppSpace.gutter,
                      children: [
                        ListRow(
                          title: loan.isSettled
                              ? 'Reopen this loan'
                              : 'Mark as settled',
                          subtitle: loan.isSettled
                              ? null
                              : 'Closes it without recording a payment.',
                          onTap: _working
                              ? null
                              : () => _settle(loan, !loan.isSettled),
                        ),
                        ListRow(
                          title: 'Delete loan',
                          destructive: true,
                          onTap: _working ? null : () => _delete(loan),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (!loan.isSettled)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.gutter,
                AppSpace.s,
                AppSpace.gutter,
                AppSpace.s,
              ),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _working ? null : () => _repay(loan),
                  child: Text(
                    loan.isLent
                        ? 'Add repayment received'
                        : 'Add repayment paid',
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  static String _rate(double r) => '${r == r.roundToDouble() ? r.toInt() : r}%';
}

/// The payments so far, newest first.
class _History extends ConsumerWidget {
  const _History({
    required this.loanId,
    required this.loan,
    required this.hidden,
  });
  final String loanId;
  final Loan loan;
  final bool hidden;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final list = ref.watch(loanRepaymentsProvider(loanId));
    Widget body = switch (list) {
      AsyncData(:final value) when value.isEmpty => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.m),
        child: Text(
          loan.isLent ? 'Nothing received yet.' : 'Nothing paid yet.',
          style: t.bodyMedium,
          textAlign: TextAlign.center,
        ),
      ),
      AsyncData(:final value) => GroupedSection(
        dividerIndent: AppSpace.gutter,
        children: [
          for (final r in value)
            Semantics(
              container: true,
              label:
                  '${hidden ? 'Amount hidden' : spokenPaise(r.amount)} on ${loanDate.format(r.date)}${r.note == null ? '' : ', ${r.note}'}',
              child: ExcludeSemantics(
                child: ListRow(
                  title: hidden ? '••••' : formatPaise(r.amount),
                  subtitle: r.note,
                  value: loanDate.format(r.date),
                ),
              ),
            ),
        ],
      ),
      AsyncError() => InlineMessage(
        warn: true,
        message: "Couldn't load the payments.",
        action: TextButton(
          onPressed: () => ref.invalidate(loanRepaymentsProvider(loanId)),
          child: const Text('Try again'),
        ),
      ),
      _ => const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Skeleton(height: 52, radius: AppRadii.md),
          SizedBox(height: AppSpace.s),
          Skeleton(height: 52, radius: AppRadii.md),
        ],
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.xs, 0, 0, AppSpace.s),
          child: Semantics(
            header: true,
            child: Text(
              'Repayments',
              style: t.titleSmall?.copyWith(color: c.ink2),
            ),
          ),
        ),
        AnimatedSize(
          duration: Motion.of(context, Motion.base),
          curve: Motion.settle,
          alignment: Alignment.topCenter,
          child: body,
        ),
      ],
    );
  }
}

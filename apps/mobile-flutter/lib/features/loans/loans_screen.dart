import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/loans_api.dart';
import '../../core/loans.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'loan_detail_sheet.dart';
import 'loan_sheets.dart';
import 'loan_style.dart';

enum _Show { all, lent, borrowed }

/// Money lent and borrowed. Leads with the net of both, then one card per
/// loan with how much is repaid; a tap opens the loan with its payments.
/// Reached from the Plan tab.
class LoansScreen extends ConsumerStatefulWidget {
  const LoansScreen({super.key});

  @override
  ConsumerState<LoansScreen> createState() => _LoansScreenState();
}

class _LoansScreenState extends ConsumerState<LoansScreen> {
  _Show _show = _Show.all;

  void _said(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _add() async {
    Haptics.select();
    final loan = await showLoanForm(context);
    if (loan != null) _said('Loan added');
  }

  @override
  Widget build(BuildContext context) {
    final loans = ref.watch(loansProvider);
    final hidden = ref.watch(balanceHiddenProvider);
    return DetailScaffold(
      title: 'Loans',
      actions: [
        RoundIconButton(
          tooltip: 'Add a loan',
          icon: LucideIcons.plus,
          onPressed: _add,
        ),
      ],
      onRefresh: () => ref.read(loansProvider.notifier).refresh(),
      children: [
        ...switch (loans) {
          AsyncData(:final value) when value.isEmpty => [
            LoansEmpty(onAdd: _add),
          ],
          AsyncData(:final value) => _list(value, hidden),
          AsyncError(:final error) => [_errorView(error)],
          _ => const [LoansSkeleton()],
        },
        const SizedBox(height: AppSpace.l),
      ],
    );
  }

  List<Widget> _list(List<Loan> all, bool hidden) {
    final t = Theme.of(context).textTheme;
    final now = DateTime.now();
    final both = all.any((l) => l.isLent) && all.any((l) => !l.isLent);
    final shown = [
      for (final l in all)
        if (!both || _show == _Show.all || (_show == _Show.lent) == l.isLent) l,
    ];
    // Overdue first, then the soonest due; loans with no due date after those.
    final open =
        [
          for (final l in shown)
            if (!l.isSettled) l,
        ]..sort((a, b) {
          final ao = a.isOverdue(now), bo = b.isOverdue(now);
          if (ao != bo) return ao ? -1 : 1;
          final ad = a.dueDate, bd = b.dueDate;
          if (ad != null && bd != null) return ad.compareTo(bd);
          if (ad != null || bd != null) return ad != null ? -1 : 1;
          return b.startDate.compareTo(a.startDate);
        });
    final settled = [
      for (final l in shown)
        if (l.isSettled) l,
    ];
    Widget card(int i, Loan l) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.m),
      child: Entrance(
        index: i + 2,
        child: LoanCard(
          loan: l,
          hidden: hidden,
          onTap: () {
            showLoanDetail(context, l.id);
          },
        ),
      ),
    );
    return [
      Entrance(
        child: LoansHero(totals: LoanTotals.of(all), hidden: hidden),
      ),
      const SizedBox(height: AppSpace.l),
      if (both) ...[
        Entrance(
          index: 1,
          child: SegmentedPills<_Show>(
            values: _Show.values,
            labelOf: (s) => switch (s) {
              _Show.all => 'All',
              _Show.lent => 'Lent',
              _Show.borrowed => 'Borrowed',
            },
            selected: _show,
            onChanged: (s) => setState(() => _show = s),
          ),
        ),
        const SizedBox(height: AppSpace.m),
      ],
      for (final (i, l) in open.indexed) card(i, l),
      if (open.isNotEmpty && settled.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.xs,
            AppSpace.s,
            0,
            AppSpace.s,
          ),
          child: Semantics(
            header: true,
            child: Text('Settled', style: t.titleSmall),
          ),
        ),
      for (final (i, l) in settled.indexed) card(open.length + i, l),
    ];
  }

  Widget _errorView(Object error) {
    if (isOldServer(error)) {
      return InlineMessage(
        warn: true,
        icon: Icons.system_update_alt_rounded,
        message: "This server can't manage loans from the app yet. Update the server, then pull down to try again.",
        action: TextButton(
          onPressed: () => ref.invalidate(loansProvider),
          child: const Text('Try again'),
        ),
      );
    }
    return ErrorState(
      message: error is ApiException
          ? error.userMessage
          : "Couldn't load your loans.",
      onRetry: () => ref.invalidate(loansProvider),
    );
  }
}

/// The one bold moment: what the net of everything lent and borrowed comes
/// to, as a figure that counts to its value, over a bar that shows how the
/// two sides compare.
class LoansHero extends StatelessWidget {
  const LoansHero({super.key, required this.totals, required this.hidden});
  final LoanTotals totals;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final net = totals.net;
    String money(int p) => hidden ? '••••' : formatPaise(p);
    final caption = totals.open == 0
        ? 'Everything is settled'
        : net > 0
        ? "You're owed"
        : net < 0
        ? 'You owe'
        : 'All square';
    final tint = net < 0 ? RowColors.amber : RowColors.green;
    return Semantics(
      container: true,
      label:
          '$caption${totals.open == 0 ? '' : ' ${hidden ? 'amount hidden' : spokenPaise(net.abs())}'}. '
          '${hidden ? '' : 'Owed to you ${spokenPaise(totals.owedToYou)}, you owe ${spokenPaise(totals.youOwe)}.'}',
      child: ExcludeSemantics(
        child: Slab(
          tint: totals.open == 0 ? null : tint,
          radius: AppRadii.xl,
          padding: const EdgeInsets.all(AppSpace.l),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(caption, style: t.bodyMedium?.copyWith(color: c.ink)),
              const SizedBox(height: AppSpace.xs),
              HeroFigure(
                text: money(net.abs()),
                paise: hidden ? null : net.abs(),
                format: formatPaise,
                style: displayMoney(context, size: 44),
              ),
              const SizedBox(height: AppSpace.m),
              _SplitBar(lent: totals.owedToYou, borrowed: totals.youOwe),
              const SizedBox(height: AppSpace.s),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: AppSpace.m,
                runSpacing: 2,
                children: [
                  _Legend(
                    color: RowColors.green,
                    label: 'Owed to you',
                    value: money(totals.owedToYou),
                  ),
                  _Legend(
                    color: RowColors.amber,
                    label: 'You owe',
                    value: money(totals.youOwe),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({
    required this.color,
    required this.label,
    required this.value,
  });
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(child: Text('$label $value', style: t.bodySmall)),
      ],
    );
  }
}

/// Two segments sharing one track: owed to you and what you owe, sized by
/// how much each side is. The split animates when the figures change.
class _SplitBar extends StatelessWidget {
  const _SplitBar({required this.lent, required this.borrowed});
  final int lent;
  final int borrowed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final total = lent + borrowed;
    return SizedBox(
      height: 8,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: total == 0 ? 0.0 : lent / total),
        duration: Motion.of(context, const Duration(milliseconds: 800)),
        curve: Motion.settle,
        builder: (_, share, _) => LayoutBuilder(
          builder: (_, box) {
            const gap = 3.0;
            final w = box.maxWidth;
            final lw = total == 0 ? 0.0 : (w * share).clamp(0.0, w);
            final bw = total == 0 ? 0.0 : (w - lw);
            Widget seg(double width, Color color) => SizedBox(
              width: (width - (lent > 0 && borrowed > 0 ? gap / 2 : 0)).clamp(0.0, w),
              child: DecoratedBox(
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
              ),
            );
            return Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: c.ink.withValues(alpha: 0.09), borderRadius: BorderRadius.circular(8)),
                  ),
                ),
                if (total > 0)
                  Positioned.fill(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (lent > 0) seg(lw, RowColors.green),
                        if (lent > 0 && borrowed > 0) const SizedBox(width: gap),
                        if (borrowed > 0) seg(bw, RowColors.amber),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// One loan: who, which way, how much is left and a bar of what is repaid.
class LoanCard extends StatelessWidget {
  const LoanCard({
    super.key,
    required this.loan,
    required this.onTap,
    this.hidden = false,
  });
  final Loan loan;
  final VoidCallback onTap;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final now = DateTime.now();
    final l = loan;
    final overdue = l.isOverdue(now);
    final due = dueLine(l, now);
    final short = dueShort(l, now);
    final percent = (l.progress * 100).floor();
    String money(int p) => hidden ? '••••' : formatPaise(p);
    final color = loanColor(l.direction);
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final sub = Text(
      short == null ? directionLabel(l.direction) : '${directionLabel(l.direction)}, $short',
      style: t.bodySmall,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
    final name = Text(
      l.counterparty,
      style: t.titleMedium,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
    final amount = Column(
      crossAxisAlignment: big ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: big ? Alignment.centerLeft : Alignment.centerRight,
          child: Text(money(l.owed), style: moneyStyle(context, size: 20)),
        ),
        Text(l.isSettled ? 'settled' : 'left', style: t.bodySmall),
      ],
    );
    final head = big
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  InitialsAvatar(name: l.counterparty, size: 44),
                  const SizedBox(width: AppSpace.m),
                  Expanded(child: name),
                ],
              ),
              const SizedBox(height: AppSpace.xs),
              sub,
              const SizedBox(height: AppSpace.s),
              Align(alignment: Alignment.centerLeft, child: amount),
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InitialsAvatar(name: l.counterparty, size: 44),
              const SizedBox(width: AppSpace.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [name, const SizedBox(height: 2), sub],
                ),
              ),
              const SizedBox(width: AppSpace.s),
              Flexible(
                flex: 0,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 128),
                  child: amount,
                ),
              ),
            ],
          );
    return Semantics(
      container: true,
      button: true,
      onTap: onTap,
      label:
          '${directionSentence(l)}, ${l.isSettled ? 'settled' : '${hidden ? 'amount hidden' : '${spokenPaise(l.owed)} left of ${spokenPaise(l.principal)}'}, $percent percent repaid'}'
          '${due == null ? '' : ', $due'}',
      child: ExcludeSemantics(
        child: Opacity(
          opacity: l.isSettled ? 0.78 : 1,
          child: Slab(
            onTap: onTap,
            tint: overdue ? c.expense : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                head,
                const SizedBox(height: AppSpace.m),
                GlowBar(
                  value: l.isSettled ? 1 : l.progress,
                  color: l.isSettled ? RowColors.yellow : color,
                  height: 6,
                ),
                const SizedBox(height: AppSpace.s),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpace.m,
                  runSpacing: AppSpace.xs,
                  children: [
                    Text(
                      '${money(l.repaid)} of ${money(l.principal)} repaid',
                      style: t.bodySmall,
                    ),
                    if (l.isSettled)
                      const StatusPill(
                        icon: LucideIcons.check,
                        label: 'Settled',
                        tone: PillTone.good,
                      )
                    else if (overdue)
                      const StatusPill(
                        icon: LucideIcons.triangleAlert,
                        label: 'Overdue',
                        tone: PillTone.bad,
                      )
                    else
                      Text(
                        '$percent%',
                        style: t.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: c.ink2,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The empty screen: an unfilled ring with a handshake in it, and the one action.
class LoansEmpty extends StatelessWidget {
  const LoansEmpty({super.key, required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: AppSpace.xl,
        horizontal: AppSpace.l,
      ),
      child: Column(
        children: [
          ExcludeSemantics(
            child: ProgressRing(
              value: 0,
              color: RowColors.amber,
              size: 112,
              stroke: 8,
              child: Icon(LucideIcons.handshake, size: 36, color: c.ink2),
            ),
          ),
          const SizedBox(height: AppSpace.l),
          Text(
            'No loans yet',
            style: t.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpace.xs),
          Text(
            'Track money you lent or borrowed, and log each repayment as it comes in.',
            style: t.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpace.l),
          FilledButton(onPressed: onAdd, child: const Text('Add a loan')),
        ],
      ),
    );
  }
}

/// Loading: the hero and two loans as shapes, so the real content lands where they were.
class LoansSkeleton extends StatelessWidget {
  const LoansSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Skeleton(height: 172, radius: AppRadii.xl),
        SizedBox(height: AppSpace.l),
        Skeleton(height: 116, radius: AppRadii.lg),
        SizedBox(height: AppSpace.m),
        Skeleton(height: 116, radius: AppRadii.lg),
      ],
    );
  }
}

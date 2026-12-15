import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/plan_api.dart';
import '../../core/categories.dart';
import '../../core/plan.dart';
import '../../core/plan_text.dart';
import '../../core/providers.dart';
import '../../shared/async_view.dart';
import '../../shared/sheets.dart';
import '../../shared/skeleton.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'plan_look.dart';
import 'plan_setup_sheet.dart';
import '../../core/dates.dart';

/// "How this is worked out" (ADR 0036): the month's Left to spend, line by line, like a receipt. Opened from the
/// Overview card and the Plan hero; reads the same `GET /api/plan` the Plan screen does (one fetch per month).
Future<void> showPlanBreakdown(BuildContext context, {DateTime? month}) {
  final now = zonedNowOf(context);
  final m = month ?? DateTime(now.year, now.month);
  return showAppSheet<void>(context, builder: (_) => PlanBreakdownSheet(month: m));
}

class PlanBreakdownSheet extends ConsumerWidget {
  const PlanBreakdownSheet({super.key, required this.month});
  final DateTime month;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final planValue = ref.watch(planProvider(month));
    // The lines name categories: wait for them too (settled, failed or not), so the receipt lands once, whole, and
    // a name arriving later never re-wraps a line.
    final cats = ref.watch(categoriesProvider);
    final plan = planValue.hasValue && !cats.hasValue && cats.isLoading ? AsyncLoading<MoneyPlan?>() : planValue;
    return Column(
      children: [
        SheetHeader(
          title: 'How this is worked out',
          leading: SheetAction('Done', onPressed: () => Navigator.of(context).maybePop()),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, AppSpace.xl),
            children: [
              AsyncView<MoneyPlan?>(
                value: plan,
                subject: 'your plan',
                onRetry: () => ref.invalidate(planProvider(month)),
                loading: const _ReceiptSkeleton(),
                data: (p) => p == null || !p.hasFigure
                    ? const _Nothing()
                    : _Receipt(plan: p, hidden: ref.watch(balanceHiddenProvider)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The receipt as bars: the card with five lines (name and figure, a detail under some), the rule, the total, and the
/// two buttons' row, in the same padding and gaps, so the receipt replaces it without growing.
class _ReceiptSkeleton extends StatelessWidget {
  const _ReceiptSkeleton();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    Widget line(int i) => Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SkeletonText(style: t.bodyLarge, widths: [i.isEven ? 0.6 : 0.45]),
          if (i.isEven) ...[const SizedBox(height: 2), SkeletonText(style: t.bodySmall, widths: const [0.4])],
        ],
      ),
    );
    return SkeletonRegion(
      label: 'Loading your plan',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(AppRadii.lg),
              border: Border.all(color: c.line),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, AppSpace.gutter),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < 5; i++) line(i),
                  const SizedBox(height: AppSpace.s),
                  const Divider(height: 1, thickness: 1),
                  const SizedBox(height: AppSpace.m),
                  SkeletonText(style: moneyStyle(context, size: 28), widths: const [0.5]),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpace.l),
          const SizedBox(height: AppSizes.fieldTarget),
        ],
      ),
    );
  }
}

class _Nothing extends StatelessWidget {
  const _Nothing();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpace.l),
    child: Text(
      "Add your take-home pay to see what's left to spend.",
      style: Theme.of(context).textTheme.bodyMedium,
      textAlign: TextAlign.center,
    ),
  );
}

class _Receipt extends ConsumerWidget {
  const _Receipt({required this.plan, required this.hidden});
  final MoneyPlan plan;
  final bool hidden;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final cats = ref.watch(categoriesProvider).value ?? const [];
    String name(String? id) => categoryById(cats, id)?.name ?? 'Other';
    final lines = breakdownLines(plan, name, hidden: hidden);
    final cards = cardDueLines(plan.cards, hidden: hidden);
    final last = lines.last;
    final body = lines.sublist(0, lines.length - 1);
    final why = confidenceLine(plan.confidence, partialFrom: plan.partialFrom, hidden: hidden);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(AppRadii.lg),
            border: Border.all(color: c.line),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, AppSpace.gutter),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final l in body) _Line(line: l, hidden: hidden),
                const SizedBox(height: AppSpace.s),
                Divider(height: 1, thickness: 1, color: c.ink.withValues(alpha: 0.5)),
                const SizedBox(height: AppSpace.m),
                Semantics(
                  label: '${last.label}, ${planSpoken(last.amount, hidden)}',
                  excludeSemantics: true,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.end,
                    spacing: AppSpace.m,
                    children: [
                      Text(last.label, style: t.titleMedium),
                      Text(planMoney(last.amount, hidden), style: moneyStyle(context, size: 28)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (why != null) ...[
          const SizedBox(height: AppSpace.m),
          Text(why.text, style: t.bodySmall?.copyWith(color: c.ink2)),
        ],
        if (cards.isNotEmpty) ...[
          const SizedBox(height: AppSpace.m),
          Text(
            'Card bills due: ${cards.join(', ')}. Already counted when you spent it.',
            style: t.bodySmall?.copyWith(color: c.ink2),
          ),
        ],
        const SizedBox(height: AppSpace.l),
        Wrap(
          spacing: AppSpace.s,
          runSpacing: AppSpace.s,
          children: [
            OutlinedButton(
              onPressed: () => showPlanSetup(context),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, AppSizes.fieldTarget)),
              child: const Text('Change take-home pay'),
            ),
            if (plan.basis != PlanBasis.budgets)
              OutlinedButton(
                onPressed: () => showPlanSetup(context),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, AppSizes.fieldTarget)),
                child: const Text('Change split'),
              ),
          ],
        ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.line, required this.hidden});
  final BreakdownLine line;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final sign = line.minus ? '− ' : '';
    return Semantics(
      label: '${line.minus ? 'minus ' : ''}${line.label}, ${planSpoken(line.amount, hidden)}'
          '${line.detail == null ? '' : ', ${line.detail}'}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: AppSpace.m,
              children: [
                Text('$sign${line.label}', style: t.bodyLarge?.copyWith(color: line.minus ? c.ink2 : c.ink)),
                Text(planMoney(line.amount, hidden), style: moneyStyle(context, size: 16, weight: FontWeight.w600)),
              ],
            ),
            if (line.detail != null)
              Padding(
                padding: EdgeInsets.only(left: line.minus ? AppSpace.m : 0, top: 2),
                child: Text(line.detail!, style: t.bodySmall?.copyWith(color: c.ink3)),
              ),
          ],
        ),
      ),
    );
  }
}

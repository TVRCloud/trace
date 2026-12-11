import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/budgets_api.dart';
import '../../core/api/models.dart';
import '../../core/api/plan_api.dart';
import '../../core/categories.dart';
import '../../core/category_style.dart';
import '../../core/plan_text.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'plan_figures.dart';
import 'plan_look.dart';

/// The month's budgets grouped by their category's bucket (ADR 0036): Needs, Wants, Savings, Not sorted, each with
/// a subtotal line (with the split on: what is spent in the whole bucket, and how much of its target no budget
/// covers). The month's ring sits in the header. Tapping a budget opens Budgets.
class BucketBudgets extends StatelessWidget {
  const BucketBudgets({super.key, required this.plan, required this.categories, required this.hidden});
  final MoneyPlan plan;
  final List<Category> categories;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final totals = BudgetTotals.of(plan.budgets);
    final groups = [
      for (final b in <Bucket?>[...Bucket.values, null])
        (bucket: b, budgets: plan.budgets.where((x) => bucketOf(categoryById(categories, x.categoryId)) == b).toList()),
    ].where((g) => g.budgets.isNotEmpty).toList();

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.xs, AppSpace.l, AppSpace.xs, AppSpace.s),
      child: Row(
        children: [
          Expanded(child: Semantics(header: true, child: Text('Budgets', style: t.titleMedium?.copyWith(color: c.ink2)))),
          if (totals != null) ...[
            ProgressRing(
              value: totals.used,
              color: totals.over ? c.expense : c.income,
              size: 22,
              stroke: 3,
              semanticLabel: '${totals.percentSpoken} of budgets used',
            ),
            const SizedBox(width: AppSpace.s),
            ExcludeSemantics(child: Text('${totals.percentLabel} used', style: t.labelLarge?.copyWith(color: c.ink2))),
          ],
        ],
      ),
    );

    if (groups.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          GroupedSection(
            children: [
              ListRow(
                leading: const RowIcon(LucideIcons.wallet, color: RowColors.green),
                title: 'Set a monthly budget',
                subtitle: 'A limit for a category, inside its bucket',
                chevron: true,
                onTap: () => context.push('/plan/budgets'),
              ),
            ],
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        for (final (i, g) in groups.indexed) ...[
          if (i > 0) const SizedBox(height: AppSpace.m),
          _Group(bucket: g.bucket, budgets: g.budgets, plan: plan, categories: categories, hidden: hidden),
        ],
      ],
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({
    required this.bucket,
    required this.budgets,
    required this.plan,
    required this.categories,
    required this.hidden,
  });
  final Bucket? bucket;
  final List<Budget> budgets;
  final MoneyPlan plan;
  final List<Category> categories;
  final bool hidden;

  String? _subtotal() {
    final split = plan.split;
    final inBudgets = budgets.where((b) => b.active).fold<int>(0, (s, b) => s + b.limit);
    switch (bucket) {
      case Bucket.need:
        return '${planMoney(plan.spentNeeds, hidden)} spent, budgets ${planMoney(split?.needs.inBudgets ?? inBudgets, hidden)}';
      case Bucket.want:
        final f = split?.wants;
        if (f == null) return '${planMoney(plan.spentWants, hidden)} spent, budgets ${planMoney(inBudgets, hidden)}';
        final rest = f.notInBudget;
        return rest >= 0
            ? '${planMoney(plan.spentWants, hidden)} spent, ${planMoney(rest, hidden)} not in a budget'
            : '${planMoney(plan.spentWants, hidden)} spent, budgets ${planMoney(f.inBudgets, hidden)}';
      case Bucket.savings:
        return '${planMoney(plan.saved, hidden)} saved';
      case null:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final sub = _subtotal();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.xs, 0, AppSpace.xs, AppSpace.s),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(color: bucketColor(bucket), shape: BoxShape.circle),
                ),
              ),
              const SizedBox(width: AppSpace.s),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(header: true, child: Text(bucket?.plural ?? 'Not sorted', style: t.titleSmall)),
                    if (sub != null) Text(sub, style: t.bodySmall?.copyWith(color: c.ink2)),
                  ],
                ),
              ),
            ],
          ),
        ),
        GroupedSection(
          children: [
            for (final b in budgets)
              _BudgetRow(budget: b, category: categoryById(categories, b.categoryId), bucket: bucket, hidden: hidden),
          ],
        ),
      ],
    );
  }
}

class _BudgetRow extends StatelessWidget {
  const _BudgetRow({required this.budget, required this.category, required this.bucket, required this.hidden});
  final Budget budget;
  final Category? category;
  final Bucket? bucket;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final style = categoryStyleOf(category);
    final name = category?.name ?? 'Category';
    final figure = '${planMoney(budget.spent, hidden)} of ${planMoney(budget.limit, hidden)}';
    return Semantics(
      button: true,
      label: '$name, ${planSpoken(budget.spent, hidden)} of ${planSpoken(budget.limit, hidden)}'
          '${budget.active ? '' : ', paused'}. Opens budgets',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => context.push('/plan/budgets'),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.fieldTarget + 8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.m),
            child: Row(
              children: [
                RowIcon(style.icon, color: style.color),
                const SizedBox(width: AppSpace.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: AppSpace.s,
                        children: [
                          Text(budget.active ? name : '$name (paused)', style: t.bodyLarge),
                          Text(
                            figure,
                            style: t.bodyMedium?.copyWith(color: c.ink2, fontFeatures: const [FontFeature.tabularFigures()]),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpace.xs),
                      GlowBar(
                        value: barFill(budget.spent, budget.limit),
                        color: budget.spent > budget.limit ? c.expense : bucketColor(bucket),
                        height: 5,
                      ),
                    ],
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

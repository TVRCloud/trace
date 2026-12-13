import 'package:flutter/material.dart';

import '../../core/api/plan_api.dart';
import '../../core/api/trends_api.dart';
import '../../core/api/models.dart' show Category;
import '../../core/categories.dart' show categoryById;
import '../../shared/sheets.dart';
import '../../theme/tokens.dart';
import '../plan/plan_look.dart';
import 'trends_text.dart';

/// Spending by category for the selected period against the usual (the mean of the full periods before it): the
/// figure, the usual, and the difference in words. No red: more than usual is a fact, not a fault (ADR 0036). A tap
/// opens the category's months. [categories] is null until the names load (a row then says "Category").
class CategoryTable extends StatelessWidget {
  const CategoryTable({
    super.key,
    required this.trends,
    required this.categories,
    required this.hidden,
  });

  final Trends trends;
  final List<Category>? categories;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final rows = [...trends.categories]..sort((a, b) => b.spent.compareTo(a.spent));
    final withUsual = trends.fullPeriods > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.xs, 0, AppSpace.xs, AppSpace.s),
          child: Semantics(
            header: true,
            child: Text('By category', style: t.titleMedium?.copyWith(color: c.ink2)),
          ),
        ),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
            child: Text('Nothing spent in this period.', style: t.bodyMedium),
          )
        else
          DecoratedBox(
            decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(AppRadii.row)),
            child: Column(
              children: [
                if (withUsual)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.m, AppSpace.gutter, 0),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Text(usualLabel(trends.fullPeriods), style: t.bodySmall),
                    ),
                  ),
                for (final (i, row) in rows.indexed) ...[
                  if (i > 0) const Divider(indent: AppSpace.gutter, endIndent: AppSpace.gutter, height: 1),
                  _Row(
                    row: row,
                    name: categoryById(categories ?? const [], row.categoryId)?.name ?? 'Category',
                    withUsual: withUsual,
                    hidden: hidden,
                    onTap: () => _openHistory(context, row),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  void _openHistory(BuildContext context, TrendsCategory row) {
    final name = categoryById(categories ?? const [], row.categoryId)?.name ?? 'Category';
    showAppSheet<void>(
      context,
      detents: false,
      builder: (_) => _HistorySheet(name: name, row: row, periods: trends.periods,
        selectedKey: trends.selected,
        hidden: hidden,
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.row, required this.name, required this.withUsual, required this.hidden, required this.onTap});
  final TrendsCategory row;
  final String name;
  final bool withUsual;
  final bool hidden;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final change = withUsual ? changeWords(row.change, hidden: hidden) : null;
    final figure = categoryFigure(row.spent, hidden: hidden);
    final usual = withUsual && row.average != null ? 'usual ${planMoney(row.average!, hidden)}' : null;
    final spoken = [
      name,
      row.spent < 0 ? 'refunds ${planSpoken(-row.spent, hidden)}' : planSpoken(row.spent, hidden),
      if (usual != null) 'usual ${planSpoken(row.average!, hidden)}',
      ?changeWords(withUsual ? row.change : null, hidden: hidden),
    ].join(', ');
    return Semantics(
      button: true,
      label: '$spoken. Shows each month',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.row),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.m),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.tapTarget),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6, right: AppSpace.m),
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(color: bucketColor(Bucket.parse(row.bucket)), shape: BoxShape.circle),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: t.titleSmall),
                      if (change != null) Text(change, style: t.bodySmall),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.m),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(figure, style: t.titleSmall, textAlign: TextAlign.end),
                      if (usual != null) Text(usual, style: t.bodySmall, textAlign: TextAlign.end),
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

/// One category's figure in each period: a row per month with a bar scaled to the biggest.
class _HistorySheet extends StatelessWidget {
  const _HistorySheet({
    required this.name,
    required this.row,
    required this.periods,
    required this.selectedKey,
    required this.hidden,
  });
  final String name;
  final TrendsCategory row;
  final List<TrendsPeriod> periods;
  final String? selectedKey;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final color = bucketColor(Bucket.parse(row.bucket));
    final n = periods.length < row.history.length ? periods.length : row.history.length;
    final top = row.history.take(n).fold<int>(1, (m, v) => v > m ? v : m);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.l),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Center(child: SheetGrabber()),
            SheetHeader(title: name),
            const SizedBox(height: AppSpace.s),
            if (n == 0) Text('No months to show yet.', style: t.bodyMedium),
            for (var i = 0; i < n; i++)
              Semantics(
                label: '${longMonth(periods[i])}, ${row.history[i] < 0 ? 'refunds ' : ''}${planSpoken(row.history[i].abs(), hidden)}',
                excludeSemantics: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 44,
                        child: MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.3,
                          child: Text(shortMonth(periods[i]), style: t.bodySmall),
                        ),
                      ),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (_, box) => Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              height: 10,
                              width: box.maxWidth * (row.history[i] <= 0 ? 0 : row.history[i] / top),
                              decoration: BoxDecoration(
                                color: periods[i].key == selectedKey ? color : c.heroBar,
                                borderRadius: BorderRadius.circular(5),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpace.s),
                      Flexible(
                        flex: 0,
                        child: Text(categoryFigure(row.history[i], hidden: hidden), style: t.labelMedium),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

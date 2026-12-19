import 'package:flutter/material.dart';

import '../../core/api/trends_api.dart';
import '../../core/api/models.dart' show Category;
import '../../core/categories.dart' show categoryById;
import '../../core/category_style.dart' show categoryStyleOf;
import '../../shared/sheets.dart';
import '../../shared/widgets/rows.dart' show RowIcon;
import '../../shared/widgets/section_widgets.dart';
import '../../shared/widgets/tiles.dart';
import '../../theme/app_theme.dart' show rowTitleStyle;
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
        const SectionHeader('By category'),
        if (rows.isEmpty)
          Text('Nothing spent in this period.', style: t.bodyMedium)
        else
          DecoratedBox(
            decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(AppRadii.row)),
            child: Column(
              children: [
                for (final (i, row) in rows.indexed) ...[
                  if (i > 0) const Divider(indent: AppSpace.gutter, endIndent: AppSpace.gutter, height: 1),
                  _Row(
                    row: row,
                    category: categoryById(categories ?? const [], row.categoryId),
                    name: categoryById(categories ?? const [], row.categoryId)?.name ?? 'Category',
                    withUsual: withUsual,
                    usualBasis: usualLabel(trends.fullPeriods),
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
      builder: (_) => _HistorySheet(name: name, row: row, category: categoryById(categories ?? const [], row.categoryId), periods: trends.periods,
        selectedKey: trends.selected,
        hidden: hidden,
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.row, required this.category, required this.name, required this.withUsual, required this.usualBasis, required this.hidden, required this.onTap});
  final TrendsCategory row;

  /// The category itself (null until the names load): its own tile, the same one as in every other list (audit H12).
  final Category? category;
  final String name;
  final bool withUsual;

  /// "usual (5 months)": what the usual is the average of, said once per row for TalkBack (the screen shows just "usual").
  final String usualBasis;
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
      if (usual != null) '$usualBasis ${planSpoken(row.average!, hidden)}',
      ?changeWords(withUsual ? row.change : null, hidden: hidden),
    ].join(', ');
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final figures = Column(
      crossAxisAlignment: stacked ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      children: [
        Text(figure, style: rowTitleStyle(context), textAlign: stacked ? TextAlign.start : TextAlign.end),
        if (usual != null) Text(usual, style: t.bodySmall, textAlign: stacked ? TextAlign.start : TextAlign.end),
      ],
    );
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
            child: LayoutBuilder(
              builder: (context, box) => Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: AppSpace.m),
                  child: CategoryTile.of(category, size: RowIcon.size),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: rowTitleStyle(context)),
                      if (change != null) Text(change, style: t.bodySmall),
                      // The one trailing rule (as TxnRow): past 1.3x text the figures drop under the name, so a long
                      // category name is never squeezed into a split word.
                      if (stacked) ...[const SizedBox(height: 2), figures],
                    ],
                  ),
                ),
                if (!stacked) ...[
                  const SizedBox(width: AppSpace.m),
                  // At most 40% of the row, so the name keeps the rest.
                  ConstrainedBox(constraints: BoxConstraints(maxWidth: box.maxWidth * 0.4), child: figures),
                ],
              ],
              ),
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
    required this.category,
    required this.periods,
    required this.selectedKey,
    required this.hidden,
  });
  final String name;
  final TrendsCategory row;
  final Category? category;
  final List<TrendsPeriod> periods;
  final String? selectedKey;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    // The category's own colour (as its tile), not its bucket's: one category looks the same everywhere (audit H12).
    final color = categoryStyleOf(category).color;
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

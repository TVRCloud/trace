import 'package:flutter/material.dart';

import '../../shared/skeleton.dart';
import '../../theme/app_theme.dart' show rowTitleStyle;
import '../../theme/tokens.dart';
import 'trends_chart.dart';

/// How many lines [text] wraps to in [width] at the person's text size.
int _lineCount(BuildContext context, String text, TextStyle? style, double width) {
  final p = TextPainter(
    text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
  )..layout(maxWidth: width < 1 ? 1 : width);
  final n = p.computeLineMetrics().length;
  p.dispose();
  return n < 1 ? 1 : n;
}

double _textWidth(BuildContext context, String text, TextStyle? style) {
  final p = TextPainter(
    text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final w = p.width;
  p.dispose();
  return w;
}

/// Bars for a text a real screen would show, with as many lines as that text wraps to in [width] (a sample of the
/// kind of text stands in for the data that is not here yet).
Widget _sampleBars(BuildContext context, String sample, TextStyle? style, double width, double fraction) =>
    SkeletonText(style: style, widths: List.filled(_lineCount(context, sample, style, width), fraction));

/// The first load: the chart card (title, summary, bars, month labels, legend, note) and the two tables, built from
/// the same pieces and paddings as the loaded layout, with lines counted from a sample of each real text at the
/// width the real one has, so the loaded page lands where this was at every text size.
class TrendsSkeleton extends StatelessWidget {
  const TrendsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SkeletonRegion(
      label: 'Loading trends',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(AppRadii.row)),
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.gutter),
              child: LayoutBuilder(
                builder: (context, box) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sampleBars(context, '1 \u2013 30 Nov (so far, 11 days left)', t.titleSmall, box.maxWidth, 0.45),
                    const SizedBox(height: AppSpace.xs),
                    _sampleBars(
                      context,
                      'Received \u20B995,000 \u00B7 Spent \u20B961,000 \u00B7 Saved \u20B919,000 (20%)',
                      t.bodyMedium,
                      box.maxWidth,
                      0.9,
                    ),
                    const SizedBox(height: AppSpace.m),
                    const SkeletonBox(height: trendsChartHeight, radius: AppRadii.row),
                    const SizedBox(height: AppSpace.xs),
                    MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.2,
                      child: SkeletonText(style: t.labelSmall, widths: const [1]),
                    ),
                    const SizedBox(height: AppSpace.m),
                    const TrendsLegend(split: true),
                    const SizedBox(height: AppSpace.s),
                    _sampleBars(
                      context,
                      'This month is not over yet, so its bar is still growing.',
                      t.bodySmall,
                      box.maxWidth,
                      0.8,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const _TablesBody(),
        ],
      ),
    );
  }
}

/// A month pick with nothing earlier to keep: the two tables' shape.
class TrendsTablesSkeleton extends StatelessWidget {
  const TrendsTablesSkeleton({super.key});

  @override
  Widget build(BuildContext context) =>
      const SkeletonRegion(label: 'Loading this month', child: _TablesBody());
}

/// "By category" and "Top places you paid": a title line and a card of rows each, like `CategoryTable` and `PayeesList`.
class _TablesBody extends StatelessWidget {
  const _TablesBody();

  Widget _title(BuildContext context) => const SkeletonSectionHeader();

  Widget _card(BuildContext context, {required List<Widget> rows, Widget? head}) => DecoratedBox(
    decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(AppRadii.row)),
    child: Column(
      children: [
        ?head,
        for (final (i, r) in rows.indexed) ...[
          if (i > 0) const Divider(indent: AppSpace.gutter, endIndent: AppSpace.gutter, height: 1),
          r,
        ],
      ],
    ),
  );

  /// One row: padding 16 / 12, a [minHeight] box, a left column and a right one that sizes to its text (at most 40% of the row), or under the left one past 1.3x text.
  Widget _row(
    BuildContext context, {
    required double minHeight,
    required double lead,
    required String leftTop,
    required String leftBottom,
    required String rightTop,
    String? rightBottom,
  }) {
    final t = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, box) {
        final inner = box.maxWidth - AppSpace.gutter * 2;
        final room = inner - lead - AppSpace.m;
        final natural = [
          _textWidth(context, rightTop, rowTitleStyle(context)),
          if (rightBottom != null) _textWidth(context, rightBottom, t.bodySmall),
        ].reduce((a, b) => a > b ? a : b);
        // The real row (the one trailing rule): up to 1.3x text the right column sizes to its text, at most 40% of the row,
        // and the left column takes the rest; past that the figures sit under the name, left-aligned.
        final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
        final right = natural < inner * 0.4 ? natural : inner * 0.4;
        final left = stacked ? room : room - right;
        Widget rightBars(double width, double fraction) => Column(
          crossAxisAlignment: stacked ? CrossAxisAlignment.start : CrossAxisAlignment.end,
          children: [
            _sampleBars(context, rightTop, rowTitleStyle(context), width, fraction),
            if (rightBottom != null) _sampleBars(context, rightBottom, t.bodySmall, width, fraction),
          ],
        );
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.m),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: lead),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sampleBars(context, leftTop, rowTitleStyle(context), left, 0.6),
                      _sampleBars(context, leftBottom, t.bodySmall, left, 0.5),
                      if (stacked) ...[const SizedBox(height: 2), rightBars(natural < left ? natural : left, 1)],
                    ],
                  ),
                ),
                if (!stacked) ...[
                  const SizedBox(width: AppSpace.m),
                  SizedBox(width: right, child: rightBars(right, 1)),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title(context),
        _card(
          context,
          rows: [
            for (var i = 0; i < 5; i++)
              _row(
                context,
                minHeight: AppSizes.tapTarget,
                lead: 10 + AppSpace.m,
                leftTop: 'Groceries',
                leftBottom: '\u20B91,800 more than usual',
                rightTop: '\u20B98,200',
                rightBottom: 'usual \u20B96,400',
              ),
          ],
        ),
        _title(context),
        _card(
          context,
          rows: [
            for (var i = 0; i < 5; i++)
              _row(
                context,
                minHeight: AppSizes.tapTarget - AppSpace.m,
                lead: 0,
                leftTop: 'Swiggy',
                leftBottom: '14 payments',
                rightTop: '\u20B94,100',
              ),
          ],
        ),
      ],
    );
  }
}

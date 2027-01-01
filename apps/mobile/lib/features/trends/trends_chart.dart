import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../core/api/plan_api.dart';
import '../../core/api/trends_api.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../theme/tokens.dart';
import '../plan/plan_look.dart';
import 'trends_geometry.dart';
import 'trends_text.dart';

/// Height of the bars' area.
const trendsChartHeight = 168.0;

/// One bar per period with a tick at what came in. The selected bar is stacked (needs, not sorted, wants, saved from the
/// bottom) in the bucket colours with an outline; the others are one total bar in `heroBar` (3:1 against the card, no
/// stack), so no colour needs a tap to read (audit H18). A tap or a
/// drag along the chart selects. Every bar is its own TalkBack node with a spoken summary, and the legend and the
/// summary under the chart carry the same facts in words, so colour is never the only signal.
class TrendsChart extends StatelessWidget {
  const TrendsChart({
    super.key,
    required this.periods,
    required this.recorded,
    required this.split,
    required this.selected,
    required this.hidden,
    required this.onSelect,
  });

  final List<TrendsPeriod> periods;

  /// The periods from the first payment on, which the chart's one sentence compares.
  final List<TrendsPeriod> recorded;
  final bool split;

  /// Index into [periods].
  final int selected;
  final bool hidden;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final labels = [for (final p in periods) barSpoken(p, split: split, hidden: hidden)];
    return Semantics(
      container: true,
      label: chartSpoken(recorded, hidden: hidden),
      child: Column(
        children: [
          SizedBox(
            height: trendsChartHeight,
            child: TweenAnimationBuilder<double>(
              key: ValueKey(periods.length),
              tween: Tween(begin: 0, end: 1),
              duration: Motion.of(context, Motion.slow),
              curve: Motion.settle,
              builder: (context, progress, _) => LayoutBuilder(
                builder: (context, box) {
                  final size = Size(box.maxWidth, trendsChartHeight);
                  final layout = layoutTrendBars(size: size, periods: periods, split: split, progress: progress);
                  void pick(double dx) {
                    final i = layout.hit(dx);
                    if (i != null && i != selected) {
                      Haptics.select();
                      onSelect(i);
                    }
                  }

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) => pick(d.localPosition.dx),
                    onHorizontalDragStart: (d) => pick(d.localPosition.dx),
                    onHorizontalDragUpdate: (d) => pick(d.localPosition.dx),
                    child: CustomPaint(
                      size: size,
                      painter: TrendsPainter(
                        layout: layout,
                        periods: periods,
                        split: split,
                        selected: selected,
                        colors: c,
                        labels: labels,
                        onSelect: onSelect,
                        direction: Directionality.of(context),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: AppSpace.xs),
          _XLabels(periods: periods, selected: selected),
        ],
      ),
    );
  }
}

/// The bars, income ticks and baseline.
class TrendsPainter extends CustomPainter {
  TrendsPainter({
    required this.layout,
    required this.periods,
    required this.split,
    required this.selected,
    required this.colors,
    required this.labels,
    required this.onSelect,
    required this.direction,
  });

  final TrendLayout layout;
  final List<TrendsPeriod> periods;
  final bool split;
  final int selected;
  final AppColors colors;
  final List<String> labels;
  final ValueChanged<int> onSelect;
  final TextDirection direction;

  /// The semantic node per bar: a button with its spoken summary that selects it.
  @override
  SemanticsBuilderCallback get semanticsBuilder =>
      (size) => [
        for (final b in layout.bars)
          CustomPainterSemantics(
            rect: b.slot,
            properties: SemanticsProperties(
              label: labels[b.index],
              textDirection: direction,
              button: true,
              selected: b.index == selected,
              onTap: () => onSelect(b.index),
            ),
          ),
      ];

  @override
  void paint(Canvas canvas, Size size) {
    final c = colors;
    canvas.drawLine(
      Offset(0, layout.baseline),
      Offset(size.width, layout.baseline),
      Paint()
        ..color = c.line
        ..strokeWidth = 1,
    );
    for (final b in layout.bars) {
      final lit = b.index == selected;
      final parts = <(Rect, Color)>[
        (b.needs, bucketColor(c, Bucket.need)),
        (b.unsorted, bucketColor(c, null)),
        (b.wants, bucketColor(c, Bucket.want)),
        (b.saved, bucketColor(c, Bucket.savings)),
      ];
      // Only the topmost part with money gets the rounded data end; the baseline end stays flat.
      final topmost = parts.lastIndexWhere((p) => p.$1.height > 0);
      final r0 = Radius.circular((b.bar.width / 2).clamp(0, 4).toDouble());
      if (!lit && b.bar.height > 0) {
        canvas.drawRRect(
          RRect.fromRectAndCorners(b.bar, topLeft: r0, topRight: r0),
          Paint()..color = c.heroBar,
        );
      }
      for (final (i, p) in parts.indexed) {
        if (!lit) break;
        final (rect, color) = p;
        if (rect.height <= 0) continue;
        final r = i == topmost ? Radius.circular((rect.width / 2).clamp(0, 4).toDouble()) : Radius.zero;
        canvas.drawRRect(
          RRect.fromRectAndCorners(rect, topLeft: r, topRight: r),
          Paint()..color = color,
        );
        // A 2 dp gap of card between parts, so two neighbours never merge.
        if (i > 0 && parts.take(i).any((q) => q.$1.height > 0)) {
          canvas.drawLine(
            rect.bottomLeft,
            rect.bottomRight,
            Paint()
              ..color = c.card
              ..strokeWidth = 2,
          );
        }
      }
      if (periods[b.index].income > 0) {
        final cx = b.slot.center.dx;
        canvas.drawLine(
          Offset(cx - layout.tickHalfWidth, b.incomeY),
          Offset(cx + layout.tickHalfWidth, b.incomeY),
          Paint()
            ..color = lit ? c.ink : c.ink2
            ..strokeWidth = 2
            ..strokeCap = StrokeCap.round,
        );
      }
      if (lit) {
        final box = b.bar.height > 0
            ? b.bar
            : Rect.fromLTWH(b.bar.left, layout.baseline - 2, b.bar.width, 2);
        canvas.drawRRect(
          RRect.fromRectAndRadius(box.inflate(2.5), const Radius.circular(6)),
          Paint()
            ..color = c.ink
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }
    }
  }

  @override
  bool shouldRepaint(TrendsPainter oldDelegate) =>
      oldDelegate.layout != layout ||
      oldDelegate.selected != selected ||
      oldDelegate.colors != colors ||
      oldDelegate.split != split;

  @override
  bool shouldRebuildSemantics(TrendsPainter oldDelegate) =>
      !listEquals(oldDelegate.labels, labels) || oldDelegate.selected != selected;
}

/// The month names under the bars, one per column. They follow the person's text size up to 120% and then shrink to
/// fit the column, so twelve of them stay on one line at 200% text.
class _XLabels extends StatelessWidget {
  const _XLabels({required this.periods, required this.selected});
  final List<TrendsPeriod> periods;
  final int selected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return ExcludeSemantics(
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: Row(
          children: [
            for (final (i, p) in periods.indexed)
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    shortMonth(p),
                    style: t.labelSmall?.copyWith(
                      color: i == selected ? c.ink : c.ink3,
                      fontWeight: i == selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// What the colours and the tick mean, written out.
class TrendsLegend extends StatelessWidget {
  const TrendsLegend({super.key, required this.split});
  final bool split;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final items = <(String, Color?)>[
      if (split) ...[
        ('Needs', bucketColor(c, Bucket.need)),
        ('Not sorted', bucketColor(c, null)),
        ('Wants', bucketColor(c, Bucket.want)),
      ] else
        ('Spent', bucketColor(c, null)),
      ('Saved', bucketColor(c, Bucket.savings)),
      ('Received', null),
    ];
    // Six entries read as two balanced rows (3 + 3), never one word alone on a second row (R26); each row still wraps.
    final rows = items.length > 4
        ? [items.sublist(0, (items.length + 1) ~/ 2), items.sublist((items.length + 1) ~/ 2)]
        : [items];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, row) in rows.indexed) ...[
          if (i > 0) const SizedBox(height: AppSpace.xs),
          Wrap(
            spacing: AppSpace.m,
            runSpacing: AppSpace.xs,
            children: [for (final (label, color) in row) _LegendItem(label: label, color: color)],
          ),
        ],
      ],
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.label, required this.color});
  final String label;

  /// Null draws the income tick instead of a swatch.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        color == null
            ? Container(
                width: 12,
                height: 2,
                decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(1)),
              )
            : Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
              ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

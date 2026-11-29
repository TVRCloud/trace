import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/analytics.dart';
import '../../core/money.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// 4200 rupees -> "₹4.2k" (on another base currency "$4.2k", "$2.5M"), 150000 -> "₹1.5L", 25000000 -> "₹2.5Cr". For chart
/// axes, where a full figure does not fit. [paise] in paise.
String compactRupees(int paise) {
  final r = paise.abs() / 100;
  final sign = paise < 0 ? '-' : '';
  final sym = currencySymbol(baseCurrencyCode);
  // Biggest unit first: lakhs and crores for rupees, millions and billions elsewhere.
  final tiers = baseCurrencyCode == 'INR'
      ? const [(10000000.0, 'Cr'), (100000.0, 'L'), (1000.0, 'k')]
      : const [(1000000000.0, 'B'), (1000000.0, 'M'), (1000.0, 'k')];
  String shown(double v) => v >= 10 ? v.round().toString() : v.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
  // What a value reads as once rounded to what is shown: 999.96 -> 1000, so it belongs in the next unit up.
  double rounded(double v) => v >= 10 ? v.roundToDouble() : double.parse(v.toStringAsFixed(1));

  var i = tiers.indexWhere((t) => r >= t.$1);
  if (i < 0) {
    final whole = r.round();
    if (whole < 1000) return '$sign$sym$whole';
    i = tiers.length - 1; // 999.6 shows as 1k
  }
  while (true) {
    final v = r / tiers[i].$1;
    if (i > 0 && rounded(v) * tiers[i].$1 >= tiers[i - 1].$1) {
      i--;
      continue;
    }
    return '$sign$sym${shown(v)}${tiers[i].$2}';
  }
}

/// How many bars sit in a row before the bars get thin: spacing between bars
/// follows the count.
double barGap(int count) => count > 20 ? 2 : (count > 8 ? 6 : 14);

/// How wide one bar is: it fills its slot less a gap, but a handful of bars
/// stay slim instead of turning into slabs.
double barWidth(int count, double width) {
  if (count <= 0) return 0;
  return (width / count - barGap(count)).clamp(3.0, 48.0);
}

/// Which bar a horizontal position falls on. Null when there are no bars.
int? barIndexAt(double dx, double width, int count) {
  if (count <= 0 || width <= 0) return null;
  return (dx / width * count).floor().clamp(0, count - 1);
}

/// Every how-many-th label fits under the bars without touching its
/// neighbour. [labelWidth] is one label at the current text size.
int labelStep(int count, double width, double labelWidth) {
  if (count <= 1) return 1;
  final slot = width / count;
  return math.max(1, (labelWidth / slot).ceil());
}

/// Spending as bars, one per day or month, with the biggest one lit. Press
/// and drag along it to read a bar (a tick on each change); tap the lit bar
/// again to let go. The figure above names the bar. Drawn, not charted by a
/// package: heights grow in once from the baseline.
///
/// For TalkBack the chart is a single adjustable element: it reads the
/// [summary], and swiping up or down steps through the bars.
class SpendChart extends StatefulWidget {
  const SpendChart({
    super.key,
    required this.points,
    required this.peak,
    required this.hidden,
    required this.summary,
    this.unit = 'day',
  });
  final List<AnalyticsPoint> points;
  final int? peak;
  final bool hidden;

  /// What the whole chart says in a sentence, for screen readers.
  final String summary;

  /// "day" or "month": names what one bar is.
  final String unit;

  @override
  State<SpendChart> createState() => _SpendChartState();
}

class _SpendChartState extends State<SpendChart> {
  int? _selected;

  /// Whether the bar a press landed on was already the lit one, so a tap on
  /// it lets go.
  bool _downOnSelected = false;

  @override
  void didUpdateWidget(SpendChart old) {
    super.didUpdateWidget(old);
    if (old.points != widget.points) _selected = null;
  }

  void _select(int? i) {
    if (i == _selected) return;
    if (i != null && widget.points[i].future) return;
    if (i != null) Haptics.select();
    setState(() => _selected = i);
  }

  String _money(int paise) => widget.hidden ? '••••' : formatRupees(paise);

  void _step(int by) {
    final live = [
      for (final (i, p) in widget.points.indexed)
        if (!p.future) i,
    ];
    if (live.isEmpty) return;
    final at = _selected == null ? (by > 0 ? -1 : live.length) : live.indexOf(_selected!);
    final next = (at + by).clamp(0, live.length - 1);
    _select(live[next]);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final points = widget.points;
    final sel = _selected;
    final peak = widget.peak;
    // The readout names the bar under the finger, else the biggest one.
    final shown = sel ?? peak;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    final maxValue = points.fold<int>(0, (m, p) => math.max(m, p.value));
    final step = labelStep(points.length, 296, (widget.unit == 'day' ? 22 : 24) * scale);

    final String head;
    if (shown == null) {
      head = 'Nothing spent yet';
    } else if (sel == null) {
      head = 'Highest: ${points[shown].longLabel}';
    } else {
      head = points[shown].longLabel;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Text(head, style: t.bodyMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
            const SizedBox(width: AppSpace.s),
            if (shown != null)
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerEnd,
                  child: Pop(
                    value: shown,
                    child: Text(_money(points[shown].value), style: moneyStyle(context, size: 22)),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpace.m),
        Semantics(
          container: true,
          label: widget.summary,
          value: sel == null
              ? 'No ${widget.unit} selected'
              : '${points[sel].longLabel}, ${widget.hidden ? 'hidden' : spokenPaise(points[sel].value)}',
          increasedValue: 'next ${widget.unit}',
          decreasedValue: 'previous ${widget.unit}',
          onIncrease: () => _step(1),
          onDecrease: () => _step(-1),
          child: ExcludeSemantics(
            child: LayoutBuilder(
              builder: (context, box) {
                final w = box.maxWidth;
                return Column(
                  children: [
                    SizedBox(
                      height: 168,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (d) {
                          final i = barIndexAt(d.localPosition.dx, w, points.length);
                          _downOnSelected = i != null && i == _selected;
                          _select(i);
                        },
                        onTapUp: (_) {
                          if (_downOnSelected) _select(null);
                        },
                        onHorizontalDragStart: (d) => _select(barIndexAt(d.localPosition.dx, w, points.length)),
                        onHorizontalDragUpdate: (d) => _select(barIndexAt(d.localPosition.dx, w, points.length)),
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: TweenAnimationBuilder<double>(
                                tween: Tween(begin: 0, end: 1),
                                duration: Motion.of(context, const Duration(milliseconds: 900)),
                                curve: Curves.linear,
                                builder: (_, grow, _) => CustomPaint(
                                  painter: _BarsPainter(
                                    values: [for (final p in points) p.value],
                                    future: [for (final p in points) p.future],
                                    selected: sel,
                                    peak: peak,
                                    grow: grow,
                                    base: c.ink2,
                                    gold: c.amber,
                                    line: c.ink.withValues(alpha: 0.08),
                                  ),
                                ),
                              ),
                            ),
                            if (!widget.hidden && maxValue > 0)
                              Positioned(
                                left: 0,
                                top: 0,
                                child: MediaQuery.withClampedTextScaling(
                                  maxScaleFactor: 1.3,
                                  child: Text(compactRupees(maxValue), style: t.labelSmall?.copyWith(color: c.ink3)),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    SizedBox(
                      height: 18 * math.min(scale, 1.6),
                      child: MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 1.6,
                        child: _Labels(points: points, width: w, step: step, selected: sel),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _Labels extends StatelessWidget {
  const _Labels({required this.points, required this.width, required this.step, required this.selected});
  final List<AnalyticsPoint> points;
  final double width;
  final int step;
  final int? selected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final n = points.length;
    final slot = n == 0 ? 0.0 : width / n;
    // A label is centred on its bar and as wide as it can be without
    // touching the next one that is shown.
    final lw = math.min(slot * step, 64.0);
    return Stack(
      children: [
        for (var i = 0; i < n; i++)
          if (i % step == 0 || i == selected)
            Positioned(
              left: ((i + 0.5) * slot - lw / 2).clamp(0.0, math.max(0.0, width - lw)),
              width: lw,
              top: 0,
              child: Text(
                points[i].label,
                textAlign: TextAlign.center,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.clip,
                style: t.labelSmall?.copyWith(
                  color: i == selected ? c.ink : c.ink3,
                  fontWeight: i == selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
      ],
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({
    required this.values,
    required this.future,
    required this.selected,
    required this.peak,
    required this.grow,
    required this.base,
    required this.gold,
    required this.line,
  });
  final List<int> values;
  final List<bool> future;
  final int? selected;
  final int? peak;
  final double grow;
  final Color base;
  final Color gold;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    final n = values.length;
    if (n == 0) return;
    final maxValue = math.max(1, values.fold<int>(0, math.max));
    final slot = size.width / n;
    final barW = barWidth(n, size.width);
    // Bars start at the top line's level so the biggest bar touches it.
    final top = 14.0;
    final chartH = size.height - top;
    final baseline = size.height;

    canvas.drawLine(
      Offset(0, top),
      Offset(size.width, top),
      Paint()
        ..color = line
        ..strokeWidth = 1,
    );
    canvas.drawLine(
      Offset(0, baseline - 0.5),
      Offset(size.width, baseline - 0.5),
      Paint()
        ..color = line
        ..strokeWidth = 1,
    );

    for (var i = 0; i < n; i++) {
      final x = (i + 0.5) * slot - barW / 2;
      // Each bar starts a little after the one before it, left to right.
      final local = ((grow * (1 + 0.5) - i / n * 0.5)).clamp(0.0, 1.0);
      final eased = Curves.easeOutCubic.transform(local);
      final lit = selected == i || (selected == null && peak == i);
      final alpha = selected == null ? 0.85 : (selected == i ? 1.0 : 0.35);
      if (future[i]) {
        canvas.drawRect(Rect.fromLTWH(x, baseline - 2, barW, 2), Paint()..color = base.withValues(alpha: 0.12));
        continue;
      }
      final v = values[i];
      final color = lit ? gold : base.withValues(alpha: alpha);
      if (v <= 0) {
        canvas.drawRect(Rect.fromLTWH(x, baseline - 2, barW, 2), Paint()..color = base.withValues(alpha: 0.2));
        continue;
      }
      final h = math.max(3.0, v / maxValue * chartH) * eased;
      final r = math.min(4.0, barW / 2);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(x, baseline - h, barW, h),
          topLeft: Radius.circular(r),
          topRight: Radius.circular(r),
        ),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.grow != grow || old.selected != selected || old.peak != peak || old.base != base || old.values != values;
}

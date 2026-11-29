import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/api/net_worth_api.dart';
import '../../core/money.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../analytics/spend_chart.dart' show compactRupees;

/// The lowest and highest value the y axis should span, with room above and
/// below so the line never touches the edge. One flat value gets a band
/// around it instead of a divide by zero.
({int min, int max}) chartBounds(List<int> values) {
  if (values.isEmpty) return (min: 0, max: 1);
  var lo = values.first;
  var hi = values.first;
  for (final v in values) {
    lo = math.min(lo, v);
    hi = math.max(hi, v);
  }
  if (lo == hi) {
    final pad = math.max(hi.abs() ~/ 10, 10000);
    return (min: lo - pad, max: hi + pad);
  }
  final pad = ((hi - lo) * 0.08).round();
  return (min: lo - pad, max: hi + pad);
}

/// Where each day sits across the chart, 0 to 1, in proportion to the real
/// distance in days (a person who did not open the app for a week leaves a
/// gap, not a kink). One point sits in the middle.
List<double> chartXs(List<DateTime> dates) {
  final n = dates.length;
  if (n == 0) return const [];
  if (n == 1) return const [0.5];
  final first = DateTime.utc(
    dates.first.year,
    dates.first.month,
    dates.first.day,
  );
  final last = DateTime.utc(dates.last.year, dates.last.month, dates.last.day);
  final span = last.difference(first).inDays;
  if (span <= 0) return [for (var i = 0; i < n; i++) i / (n - 1)];
  return [
    for (final d in dates)
      (DateTime.utc(d.year, d.month, d.day).difference(first).inDays / span)
          .clamp(0.0, 1.0),
  ];
}

/// The point closest to a horizontal position. Null when there are none.
int? nearestPoint(double dx, double width, List<double> xs) {
  if (xs.isEmpty || width <= 0) return null;
  final target = (dx / width).clamp(0.0, 1.0);
  var best = 0;
  var bestGap = double.infinity;
  for (var i = 0; i < xs.length; i++) {
    final gap = (xs[i] - target).abs();
    if (gap < bestGap) {
      bestGap = gap;
      best = i;
    }
  }
  return best;
}

/// A tick is felt when the finger moves into a new stretch of the line, not
/// on every one of a year's 365 points: about 30 ticks across the whole chart.
int tickBucket(int index, int count) => index ~/ math.max(1, count ~/ 30);

/// At most [max] points spread evenly over [points], first and last always
/// included. For the "Show values" list.
List<NetWorthPoint> sampled(List<NetWorthPoint> points, {int max = 8}) {
  if (points.length <= max) return points;
  return [
    for (var i = 0; i < max; i++)
      points[(i * (points.length - 1) / (max - 1)).round()],
  ];
}

/// Net worth over time as a line over a soft area, with the range's own
/// colour. Press and slide to read a day (a tick every stretch, the day and
/// figure written above); lift to let go. The line draws itself in once from
/// the left.
///
/// For TalkBack the chart is one adjustable element: it reads [summary] and
/// swiping up or down steps through the days.
class NetWorthChart extends StatefulWidget {
  const NetWorthChart({
    super.key,
    required this.points,
    required this.range,
    required this.tone,
    required this.hidden,
    required this.summary,
  });
  final List<NetWorthPoint> points;
  final NetWorthRange range;

  /// The colour of the line and area: green up, red down, gold flat.
  final Color tone;
  final bool hidden;

  /// What the whole chart says in a sentence, for screen readers.
  final String summary;

  @override
  State<NetWorthChart> createState() => _NetWorthChartState();
}

class _NetWorthChartState extends State<NetWorthChart> {
  int? _selected;
  int? _bucket;

  List<double> get _xs => chartXs([for (final p in widget.points) p.date]);

  @override
  void didUpdateWidget(NetWorthChart old) {
    super.didUpdateWidget(old);
    if (old.points != widget.points) {
      _selected = null;
      _bucket = null;
    }
  }

  void _select(int? i, {bool tick = true}) {
    if (i == _selected) return;
    if (i != null && tick) {
      final b = tickBucket(i, widget.points.length);
      if (b != _bucket) Haptics.select();
      _bucket = b;
    }
    if (i == null) _bucket = null;
    setState(() => _selected = i);
  }

  void _step(int by) {
    final n = widget.points.length;
    if (n == 0) return;
    final at = _selected ?? (by > 0 ? -1 : n);
    _select((at + by).clamp(0, n - 1), tick: false);
  }

  String _money(int paise) => widget.hidden ? '••••' : formatRupees(paise);

  DateFormat get _longDate =>
      widget.range == NetWorthRange.d30 || widget.range == NetWorthRange.d90
      ? DateFormat('EEE d MMM')
      : DateFormat('d MMM yyyy');

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final points = widget.points;
    final sel = _selected;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    final values = [for (final p in points) p.netWorth];
    final bounds = chartBounds(values);
    final xs = _xs;
    final shortDate = DateFormat(
      widget.range == NetWorthRange.y1 || widget.range == NetWorthRange.all
          ? 'MMM yy'
          : 'd MMM',
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Reserved height, so nothing below jumps when a day is read.
        SizedBox(
          height: 26 * math.min(scale, 1.6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  sel == null
                      ? 'Slide to read a day'
                      : _longDate.format(points[sel].date),
                  style: t.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (sel != null)
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerEnd,
                    child: Pop(
                      value: sel,
                      child: Text(
                        _money(points[sel].netWorth),
                        style: moneyStyle(context, size: 18),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.s),
        Semantics(
          container: true,
          label: widget.summary,
          value: sel == null
              ? 'No day selected'
              : '${_longDate.format(points[sel].date)}, ${widget.hidden ? 'hidden' : spokenPaise(points[sel].netWorth)}',
          increasedValue: 'next day',
          decreasedValue: 'previous day',
          onIncrease: () => _step(1),
          onDecrease: () => _step(-1),
          child: ExcludeSemantics(
            child: LayoutBuilder(
              builder: (context, box) {
                // The plot stops short of the right edge so the two axis
                // labels have a column of their own and never sit on the line.
                final inset = widget.hidden || points.isEmpty ? 0.0 : 52.0;
                final w = box.maxWidth - inset;
                return Column(
                  children: [
                    SizedBox(
                      height: 168,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (d) =>
                            _select(nearestPoint(d.localPosition.dx, w, xs)),
                        onTapUp: (_) => _select(null),
                        onTapCancel: () => _select(null),
                        onHorizontalDragStart: (d) =>
                            _select(nearestPoint(d.localPosition.dx, w, xs)),
                        onHorizontalDragUpdate: (d) =>
                            _select(nearestPoint(d.localPosition.dx, w, xs)),
                        onHorizontalDragEnd: (_) => _select(null),
                        onHorizontalDragCancel: () => _select(null),
                        child: Stack(
                          children: [
                            Positioned(
                              left: 0,
                              top: 0,
                              bottom: 0,
                              width: w,
                              child: TweenAnimationBuilder<double>(
                                key: ValueKey(
                                  '${widget.range.query}-${points.length}-${points.isEmpty ? 0 : points.last.netWorth}',
                                ),
                                tween: Tween(begin: 0, end: 1),
                                duration: Motion.of(
                                  context,
                                  const Duration(milliseconds: 900),
                                ),
                                curve: Curves.easeOutCubic,
                                builder: (_, reveal, _) => CustomPaint(
                                  painter: _LinePainter(
                                    values: values,
                                    xs: xs,
                                    min: bounds.min,
                                    max: bounds.max,
                                    selected: sel,
                                    reveal: reveal,
                                    tone: widget.tone,
                                    grid: c.ink.withValues(alpha: 0.1),
                                    surface: c.card,
                                    ink: c.ink,
                                  ),
                                ),
                              ),
                            ),
                            if (!widget.hidden && points.isNotEmpty) ...[
                              Positioned(
                                right: 0,
                                top: 0,
                                child: MediaQuery.withClampedTextScaling(
                                  maxScaleFactor: 1.3,
                                  child: Text(
                                    compactRupees(values.reduce(math.max)),
                                    style: t.labelSmall?.copyWith(
                                      color: c.ink3,
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                right: 0,
                                bottom: 0,
                                child: MediaQuery.withClampedTextScaling(
                                  maxScaleFactor: 1.3,
                                  child: Text(
                                    compactRupees(values.reduce(math.min)),
                                    style: t.labelSmall?.copyWith(
                                      color: c.ink3,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 1.6,
                        child: SizedBox(
                        width: w,
                        child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            points.isEmpty
                                ? ''
                                : shortDate.format(points.first.date),
                            style: t.labelSmall?.copyWith(color: c.ink3),
                          ),
                          Text(
                            points.length < 2 ? '' : 'Today',
                            style: t.labelSmall?.copyWith(color: c.ink3),
                          ),
                        ],
                      ),
                      ),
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

class _LinePainter extends CustomPainter {
  _LinePainter({
    required this.values,
    required this.xs,
    required this.min,
    required this.max,
    required this.selected,
    required this.reveal,
    required this.tone,
    required this.grid,
    required this.surface,
    required this.ink,
  });
  final List<int> values;
  final List<double> xs;
  final int min;
  final int max;
  final int? selected;
  final double reveal;
  final Color tone;
  final Color grid;
  final Color surface;
  final Color ink;

  static const _pad = 10.0;

  double _y(int v, double h) {
    final span = math.max(1, max - min);
    return _pad + (h - _pad * 2) * (1 - (v - min) / span);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final n = values.length;
    if (n == 0) return;
    final w = size.width;
    final h = size.height;

    // The zero line, only when the line crosses it: a dashed hairline.
    if (min < 0 && max > 0) {
      final y = _y(0, h);
      final dash = Paint()
        ..color = grid
        ..strokeWidth = 1;
      for (var x = 0.0; x < w; x += 8) {
        canvas.drawLine(Offset(x, y), Offset(math.min(x + 4, w), y), dash);
      }
    }
    canvas.drawLine(
      Offset(0, h - 0.5),
      Offset(w, h - 0.5),
      Paint()..color = grid,
    );

    final pts = [
      for (var i = 0; i < n; i++) Offset(xs[i] * w, _y(values[i], h)),
    ];

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, w * reveal + 2, h));
    if (n == 1) {
      canvas.drawLine(
        Offset(0, pts[0].dy),
        Offset(w, pts[0].dy),
        Paint()
          ..color = tone
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round,
      );
    } else {
      final line = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var i = 1; i < n; i++) {
        line.lineTo(pts[i].dx, pts[i].dy);
      }
      final area = Path.from(line)
        ..lineTo(pts.last.dx, h)
        ..lineTo(pts.first.dx, h)
        ..close();
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [tone.withValues(alpha: 0.32), tone.withValues(alpha: 0)],
          ).createShader(Rect.fromLTWH(0, 0, w, h)),
      );
      canvas.drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..color = tone,
      );
    }
    canvas.restore();

    void dot(Offset at, double r) {
      canvas.drawCircle(at, r + 2, Paint()..color = surface);
      canvas.drawCircle(at, r, Paint()..color = tone);
    }

    final sel = selected;
    if (sel != null && sel < n) {
      canvas.drawLine(
        Offset(pts[sel].dx, 0),
        Offset(pts[sel].dx, h),
        Paint()
          ..color = ink.withValues(alpha: 0.28)
          ..strokeWidth = 1,
      );
      dot(pts[sel], 5);
    } else if (reveal >= 1) {
      dot(pts.last, 4);
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.reveal != reveal ||
      old.selected != selected ||
      old.tone != tone ||
      old.values != values ||
      old.min != min ||
      old.max != max;
}

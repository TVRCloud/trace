import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/api/forecast_api.dart';
import '../../core/forecast.dart';
import '../../core/money.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../analytics/spend_chart.dart' show compactRupees;

/// Height of the plot, without the axis labels under it.
const _plotHeight = 176.0;

/// Room above the line for the axis figure and under it for the lowest dot.
const _plotTop = 14.0;
const _plotBottom = 8.0;

/// The balance day by day as one line. The line sweeps in from the left once;
/// a dashed line marks zero when the balance goes under it (that stretch is
/// drawn in the expense colour, with an icon-and-words headline on the hero
/// saying the same thing, so colour is never the only signal); the lowest day
/// carries a gold dot and known payments are small dots on the line.
///
/// Press and drag along it to read a day (a tick on each change); tap the lit
/// day again to let go. The figure above names the day under the finger, else
/// the lowest day.
///
/// For TalkBack the chart is a single adjustable element: it reads [summary],
/// and swiping up or down steps through the days.
class ForecastChart extends StatefulWidget {
  const ForecastChart({
    super.key,
    required this.data,
    required this.hidden,
    required this.summary,
  });
  final ForecastData data;
  final bool hidden;

  /// What the whole chart says in a sentence, for screen readers.
  final String summary;

  @override
  State<ForecastChart> createState() => _ForecastChartState();
}

class _ForecastChartState extends State<ForecastChart> {
  int? _selected;
  bool _downOnSelected = false;

  @override
  void didUpdateWidget(ForecastChart old) {
    super.didUpdateWidget(old);
    if (old.data != widget.data) _selected = null;
  }

  List<ForecastPoint> get _points => widget.data.points;

  void _select(int? i) {
    if (i == _selected) return;
    if (i != null) Haptics.select();
    setState(() => _selected = i);
  }

  String _money(int paise) => widget.hidden ? '••••' : formatRupees(paise);

  void _step(int by) {
    final n = _points.length;
    if (n == 0) return;
    final at = _selected ?? (by > 0 ? -1 : n);
    _select((at + by).clamp(0, n - 1));
  }

  int get _lowIndex {
    var best = 0;
    for (var i = 1; i < _points.length; i++) {
      if (_points[i].balance < _points[best].balance) best = i;
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final data = widget.data;
    final points = _points;
    if (points.isEmpty) return const SizedBox.shrink();
    final sel = _selected;
    final low = _lowIndex;
    final shown = sel ?? low;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    final big = scale > 1.3;
    final chartScale = ChartScale.of([for (final p in points) p.balance]);
    final eventDays = <int>{
      for (var i = 0; i < points.length; i++)
        if (eventsOn(data.events, points[i].date).isNotEmpty) i,
    };

    final head = sel == null
        ? 'Lowest point, ${shortDay(points[low].date)}'
        : longDay(points[sel].date);
    final balance = points[shown].balance;
    final dayEvents = eventsOn(data.events, points[shown].date);
    final String note;
    if (sel == null) {
      note = data.events.isEmpty
          ? 'No known payments in this window'
          : '${data.events.length} known ${data.events.length == 1 ? 'payment' : 'payments'} in this window';
    } else if (dayEvents.isEmpty) {
      note = 'Everyday spending only';
    } else {
      final first = dayEvents.first;
      final more = dayEvents.length > 1
          ? ' and ${dayEvents.length - 1} more'
          : '';
      note = '${first.label} ${_signed(first.amount, widget.hidden)}$more';
    }

    final labels = axisLabelIndexes(points.length, big ? 2 : 3);
    final readout = Pop(
      value: shown,
      child: Text(
        _money(balance),
        style: moneyStyle(
          context,
          size: 22,
          color: balance < 0 ? c.expense : c.ink,
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (big) ...[
          // Large text: the day, then its figure underneath, so neither is cut.
          Text(head, style: t.bodyMedium),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: readout,
          ),
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  head,
                  style: t.bodyMedium,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpace.s),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerEnd,
                  child: readout,
                ),
              ),
            ],
          ),
        const SizedBox(height: 2),
        Text(
          note,
          style: t.bodySmall,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: AppSpace.m),
        Semantics(
          container: true,
          label: widget.summary,
          value: sel == null
              ? 'No day selected'
              : '${longDay(points[sel].date)}, ${widget.hidden ? 'hidden' : spokenPaise(points[sel].balance)}',
          increasedValue: 'next day',
          decreasedValue: 'previous day',
          onIncrease: () => _step(1),
          onDecrease: () => _step(-1),
          child: ExcludeSemantics(
            child: LayoutBuilder(
              builder: (context, box) {
                final w = box.maxWidth;
                return Column(
                  children: [
                    SizedBox(
                      height: _plotHeight,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (d) {
                          final i = dayIndexAt(
                            d.localPosition.dx,
                            w,
                            points.length,
                          );
                          _downOnSelected = i != null && i == _selected;
                          _select(i);
                        },
                        onTapUp: (_) {
                          if (_downOnSelected) _select(null);
                        },
                        onHorizontalDragStart: (d) => _select(
                          dayIndexAt(d.localPosition.dx, w, points.length),
                        ),
                        onHorizontalDragUpdate: (d) => _select(
                          dayIndexAt(d.localPosition.dx, w, points.length),
                        ),
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: TweenAnimationBuilder<double>(
                                // A new window or new numbers sweep in again.
                                key: ValueKey((
                                  points.length,
                                  points.last.balance,
                                  points.first.balance,
                                )),
                                tween: Tween(begin: 0, end: 1),
                                duration: Motion.of(
                                  context,
                                  const Duration(milliseconds: 900),
                                ),
                                curve: Curves.easeOutCubic,
                                builder: (_, grow, _) => CustomPaint(
                                  painter: _LinePainter(
                                    balances: [
                                      for (final p in points) p.balance,
                                    ],
                                    scale: chartScale,
                                    grow: grow,
                                    selected: sel,
                                    lowIndex: low,
                                    eventDays: eventDays,
                                    ink: c.ink,
                                    expense: c.expense,
                                    gold: c.amber,
                                    surface: c.card,
                                    grid: c.ink.withValues(alpha: 0.08),
                                    zero: c.ink3,
                                  ),
                                ),
                              ),
                            ),
                            if (!widget.hidden && _zeroLabelFits(chartScale))
                              Positioned(
                                right: 0,
                                top: _zeroY(chartScale) - 16,
                                child: _AxisFigure('${currencySymbol(baseCurrencyCode)}0'),
                              ),
                            if (!widget.hidden) ...[
                              Positioned(
                                left: 0,
                                top: 0,
                                child: _AxisFigure(
                                  compactRupees(
                                    points
                                        .map((p) => p.balance)
                                        .reduce(math.max),
                                  ),
                                ),
                              ),
                              Positioned(
                                left: 0,
                                bottom: 2,
                                child: _AxisFigure(
                                  compactRupees(
                                    points
                                        .map((p) => p.balance)
                                        .reduce(math.min),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    SizedBox(
                      height: 18 * math.min(scale, 1.6),
                      child: MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 1.6,
                        child: _XAxis(
                          data: data,
                          width: w,
                          indexes: labels,
                          selected: sel,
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

/// Where the zero line sits inside the plot, from its top edge.
double _zeroY(ChartScale s) => _plotTop + s.fractionFromTop(0) * (_plotHeight - _plotTop - _plotBottom);

/// The "₹0" label sits just above the zero line at the right edge. When zero
/// is almost at the top or bottom of the plot it would land on the axis
/// figures or the lowest dot, so it is left out (the dashed line stays).
bool _zeroLabelFits(ChartScale s) {
  if (!s.showsZero) return false;
  final y = _zeroY(s);
  return y > _plotTop + 26 && y < _plotHeight - _plotBottom - 18;
}

/// "+₹1,000" or "−₹1,000"; hidden when balances are hidden.
String _signed(int paise, bool hidden) {
  if (hidden) return '••••';
  return paise < 0 ? '−${formatRupees(-paise)}' : '+${formatRupees(paise)}';
}

class _AxisFigure extends StatelessWidget {
  const _AxisFigure(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: c.ink3),
      ),
    );
  }
}

class _XAxis extends StatelessWidget {
  const _XAxis({
    required this.data,
    required this.width,
    required this.indexes,
    required this.selected,
  });
  final ForecastData data;
  final double width;
  final List<int> indexes;
  final int? selected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final n = data.points.length;
    final shown = {...indexes, ?selected};
    return Stack(
      children: [
        for (final i in shown)
          Builder(
            builder: (context) {
              // The first label hugs the left edge, the last the right edge,
              // the ones between are centred under their day.
              final x = n <= 1 ? 0.0 : i / (n - 1) * width;
              const lw = 64.0;
              final left = i == 0
                  ? 0.0
                  : (i == n - 1
                        ? width - lw
                        : (x - lw / 2).clamp(0.0, width - lw));
              final align = i == 0
                  ? TextAlign.left
                  : (i == n - 1 ? TextAlign.right : TextAlign.center);
              final lit = i == selected;
              return Positioned(
                left: left,
                width: lw,
                top: 0,
                child: Text(
                  axisDay(data, i),
                  textAlign: align,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.clip,
                  style: t.labelSmall?.copyWith(
                    color: lit ? c.ink : c.ink3,
                    fontWeight: lit ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter({
    required this.balances,
    required this.scale,
    required this.grow,
    required this.selected,
    required this.lowIndex,
    required this.eventDays,
    required this.ink,
    required this.expense,
    required this.gold,
    required this.surface,
    required this.grid,
    required this.zero,
  });
  final List<int> balances;
  final ChartScale scale;
  final double grow;
  final int? selected;
  final int lowIndex;
  final Set<int> eventDays;
  final Color ink;
  final Color expense;
  final Color gold;
  final Color surface;
  final Color grid;
  final Color zero;

  static const _top = _plotTop;
  static const _bottom = _plotBottom;

  Offset _at(int i, Size size) {
    final n = balances.length;
    final x = n <= 1 ? size.width / 2 : i / (n - 1) * size.width;
    final h = size.height - _top - _bottom;
    return Offset(x, _top + scale.fractionFromTop(balances[i]) * h);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final n = balances.length;
    if (n == 0) return;
    final plotBottom = size.height - _bottom;

    // Hairlines at the top and the bottom of the plot.
    final hair = Paint()
      ..color = grid
      ..strokeWidth = 1;
    canvas.drawLine(const Offset(0, _top), Offset(size.width, _top), hair);
    canvas.drawLine(
      Offset(0, plotBottom),
      Offset(size.width, plotBottom),
      hair,
    );

    // The zero line, dashed, when the balance goes under it.
    final h = size.height - _top - _bottom;
    final zeroY = _top + scale.fractionFromTop(0) * h;
    if (scale.showsZero) {
      final dash = Paint()
        ..color = zero
        ..strokeWidth = 1.2;
      for (var x = 0.0; x < size.width; x += 8) {
        canvas.drawLine(
          Offset(x, zeroY),
          Offset(math.min(x + 4, size.width), zeroY),
          dash,
        );
      }
    }

    final line = Path()..moveTo(_at(0, size).dx, _at(0, size).dy);
    for (var i = 1; i < n; i++) {
      final p = _at(i, size);
      line.lineTo(p.dx, p.dy);
    }
    final area = Path.from(line)
      ..lineTo(_at(n - 1, size).dx, plotBottom)
      ..lineTo(_at(0, size).dx, plotBottom)
      ..close();

    canvas.save();
    // The line sweeps in from the left.
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * grow, size.height));

    // Soft fill under the line, fading to nothing.
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [ink.withValues(alpha: 0.14), ink.withValues(alpha: 0)],
        ).createShader(Rect.fromLTWH(0, _top, size.width, plotBottom - _top)),
    );

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = ink;
    canvas.drawPath(line, stroke);

    // The stretch under zero, in the expense colour, with its own fill up to
    // the zero line.
    if (scale.showsZero) {
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, zeroY, size.width, size.height - zeroY));
      final below = Path.from(line)
        ..lineTo(_at(n - 1, size).dx, zeroY)
        ..lineTo(_at(0, size).dx, zeroY)
        ..close();
      canvas.drawPath(below, Paint()..color = expense.withValues(alpha: 0.18));
      canvas.drawPath(line, stroke..color = expense);
      canvas.restore();
    }

    // Known payments, small dots on the line with a ring in the card colour.
    for (final i in eventDays) {
      final p = _at(i, size);
      canvas.drawCircle(p, 4.5, Paint()..color = surface);
      canvas.drawCircle(p, 2.5, Paint()..color = ink.withValues(alpha: 0.7));
    }

    // The lowest day.
    final low = _at(lowIndex, size);
    canvas.drawCircle(low, 7, Paint()..color = surface);
    canvas.drawCircle(low, 5, Paint()..color = gold);

    // The day under the finger.
    final sel = selected;
    if (sel != null) {
      final p = _at(sel, size);
      canvas.drawLine(
        Offset(p.dx, _top),
        Offset(p.dx, plotBottom),
        Paint()
          ..color = ink.withValues(alpha: 0.25)
          ..strokeWidth = 1.5,
      );
      canvas.drawCircle(p, 8, Paint()..color = surface);
      canvas.drawCircle(
        p,
        5.5,
        Paint()..color = balances[sel] < 0 ? expense : ink,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.grow != grow ||
      old.selected != selected ||
      old.balances != balances ||
      old.scale != scale ||
      old.ink != ink ||
      old.surface != surface;
}

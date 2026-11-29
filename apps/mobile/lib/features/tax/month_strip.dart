import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/api/tax_api.dart';
import '../../core/money.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../analytics/spend_chart.dart' show barIndexAt, barWidth, compactRupees;

/// The colour of the deductible part of a month. One accent on a graphite bar, never a status colour.
const taxDeductibleColor = RowColors.teal;

/// "April 2025" for a month of the strip.
String monthName(TaxMonth m) => DateFormat('MMMM yyyy').format(DateTime(m.year, m.number));

/// The one letter under a bar: A M J J A S O N D J F M.
String monthInitial(TaxMonth m) => DateFormat('MMMMM').format(DateTime(m.year, m.number));

/// A month that has not started yet has nothing to show: a thin tick instead of a bar. [wallNow] is the date and time
/// in the person's time zone (`TaxSummary.wallNow`), not the phone's, since the server picks the year in that zone.
bool monthIsFuture(TaxMonth m, DateTime wallNow) =>
    DateTime(m.year, m.number).isAfter(DateTime(wallNow.year, wallNow.month));

/// The same twelve months (same names): a reload with new figures is the same strip, so the lit month stays lit.
bool sameMonths(List<TaxMonth> a, List<TaxMonth> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].month != b[i].month) return false;
  }
  return true;
}

/// What the strip says in a sentence, for screen readers.
String taxStripSummary(TaxSummary s, {required bool hidden}) {
  String say(int p) => hidden ? 'hidden' : spokenPaise(p);
  final months = s.byMonth;
  if (months.isEmpty) return 'No months to show';
  final top = months.reduce((a, b) => b.expense > a.expense ? b : a);
  final parts = <String>['Spending by month in ${s.label}'];
  if (top.expense > 0) parts.add('Highest ${monthName(top)}, ${say(top.expense)}');
  parts.add('Swipe up or down to step through the months.');
  return parts.join('. ');
}

/// Spending month by month for the financial year, April to March, as bars you can read with a finger. The part of
/// each bar that is deductible is drawn from the baseline in the accent colour (it is a part of the spending, so it
/// never sticks out). Press and drag to read a month (a tick on each change); tap the lit month again to let go.
///
/// For TalkBack the strip is one adjustable element: it reads the [summary], and swiping up or down steps through the
/// months.
class TaxMonthStrip extends StatefulWidget {
  const TaxMonthStrip({super.key, required this.months, required this.hidden, required this.summary, this.now});
  final List<TaxMonth> months;
  final bool hidden;
  final String summary;

  /// Now as the wall clock in the person's time zone (`TaxSummary.wallNow`); the phone's clock when null.
  final DateTime? now;

  @override
  State<TaxMonthStrip> createState() => _TaxMonthStripState();
}

class _TaxMonthStripState extends State<TaxMonthStrip> {
  int? _selected;
  bool _downOnSelected = false;

  DateTime get _now => widget.now ?? DateTime.now();

  @override
  void didUpdateWidget(TaxMonthStrip old) {
    super.didUpdateWidget(old);
    // New figures for the same months (a refresh) keep the lit month; another year clears it.
    if (!sameMonths(old.months, widget.months)) _selected = null;
  }

  void _select(int? i) {
    if (i == _selected) return;
    if (i != null && monthIsFuture(widget.months[i], _now)) return;
    if (i != null) Haptics.select();
    setState(() => _selected = i);
  }

  void _step(int by) {
    final live = [
      for (final (i, m) in widget.months.indexed)
        if (!monthIsFuture(m, _now)) i,
    ];
    if (live.isEmpty) return;
    final at = _selected == null ? (by > 0 ? -1 : live.length) : live.indexOf(_selected!);
    _select(live[(at + by).clamp(0, live.length - 1)]);
  }

  String _money(int paise) => widget.hidden ? '••••' : formatRupees(paise);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final months = widget.months;
    final sel = _selected;
    final peakValue = months.fold<int>(0, (m, e) => math.max(m, e.expense));
    final int? peak = peakValue > 0 ? months.indexWhere((m) => m.expense == peakValue) : null;
    final shown = sel ?? peak;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);

    final String head;
    if (shown == null) {
      head = 'Nothing spent yet';
    } else if (sel == null) {
      head = 'Highest: ${monthName(months[shown])}';
    } else {
      head = monthName(months[shown]);
    }

    final large = scale > 1.3;
    final headText = Text(head, style: t.bodyMedium, maxLines: large ? 4 : 2, overflow: TextOverflow.ellipsis);
    final figure = shown == null
        ? null
        : FittedBox(
            fit: BoxFit.scaleDown,
            alignment: large ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
            child: Pop(
              value: shown,
              child: Text(_money(months[shown].expense), style: moneyStyle(context, size: 22)),
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // At large text the figure drops under the month name, so neither is cut off.
        if (large) ...[
          headText,
          ?figure,
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: headText),
              const SizedBox(width: AppSpace.s),
              if (figure != null) Flexible(child: figure),
            ],
          ),
        if (shown != null && months[shown].deductible > 0) ...[
          const SizedBox(height: 2),
          Text(
            '${_money(months[shown].deductible)} of it is deductible',
            style: t.bodySmall,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
        const SizedBox(height: AppSpace.m),
        Semantics(
          container: true,
          label: widget.summary,
          value: sel == null
              ? 'No month selected'
              : '${monthName(months[sel])}, ${widget.hidden ? 'hidden' : spokenPaise(months[sel].expense)} spent'
                    '${months[sel].deductible > 0 && !widget.hidden ? ', ${spokenPaise(months[sel].deductible)} deductible' : ''}',
          increasedValue: 'next month',
          decreasedValue: 'previous month',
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
                          final i = barIndexAt(d.localPosition.dx, w, months.length);
                          _downOnSelected = i != null && i == _selected;
                          _select(i);
                        },
                        onTapUp: (_) {
                          if (_downOnSelected) _select(null);
                        },
                        onHorizontalDragStart: (d) => _select(barIndexAt(d.localPosition.dx, w, months.length)),
                        onHorizontalDragUpdate: (d) => _select(barIndexAt(d.localPosition.dx, w, months.length)),
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: TweenAnimationBuilder<double>(
                                tween: Tween(begin: 0, end: 1),
                                duration: Motion.of(context, const Duration(milliseconds: 900)),
                                curve: Curves.linear,
                                builder: (_, grow, _) => CustomPaint(
                                  painter: _StripPainter(
                                    spent: [for (final m in months) math.max(0, m.expense)],
                                    deductible: [for (final m in months) m.deductible.clamp(0, math.max(0, m.expense))],
                                    future: [for (final m in months) monthIsFuture(m, _now)],
                                    selected: sel,
                                    grow: grow,
                                    base: c.ink2,
                                    accent: taxDeductibleColor,
                                    line: c.ink.withValues(alpha: 0.08),
                                  ),
                                ),
                              ),
                            ),
                            if (!widget.hidden && peakValue > 0)
                              Positioned(
                                left: 0,
                                top: 0,
                                child: MediaQuery.withClampedTextScaling(
                                  maxScaleFactor: 1.3,
                                  child: Text(compactRupees(peakValue), style: t.labelSmall?.copyWith(color: c.ink3)),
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
                        child: _Initials(months: months, width: w, selected: sel),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        const SizedBox(height: AppSpace.m),
        const _Legend(),
      ],
    );
  }
}

/// What the two colours mean, in words next to a swatch: identity is never colour alone.
class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    Widget item(Color color, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: AppSpace.xs + 2),
        Flexible(child: Text(label, style: t.bodySmall)),
      ],
    );
    return Wrap(
      spacing: AppSpace.l,
      runSpacing: AppSpace.xs,
      children: [item(c.ink2.withValues(alpha: 0.85), 'Spent'), item(taxDeductibleColor, 'Deductible')],
    );
  }
}

class _Initials extends StatelessWidget {
  const _Initials({required this.months, required this.width, required this.selected});
  final List<TaxMonth> months;
  final double width;
  final int? selected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final n = months.length;
    final slot = n == 0 ? 0.0 : width / n;
    return Stack(
      children: [
        for (var i = 0; i < n; i++)
          Positioned(
            left: i * slot,
            width: slot,
            top: 0,
            child: Text(
              monthInitial(months[i]),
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

class _StripPainter extends CustomPainter {
  _StripPainter({
    required this.spent,
    required this.deductible,
    required this.future,
    required this.selected,
    required this.grow,
    required this.base,
    required this.accent,
    required this.line,
  });
  final List<int> spent;
  final List<int> deductible;
  final List<bool> future;
  final int? selected;
  final double grow;
  final Color base;
  final Color accent;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    final n = spent.length;
    if (n == 0) return;
    final maxValue = math.max(1, spent.fold<int>(0, math.max));
    final slot = size.width / n;
    final barW = barWidth(n, size.width);
    const top = 14.0;
    final chartH = size.height - top;
    final baseline = size.height;
    final stroke = Paint()
      ..color = line
      ..strokeWidth = 1;
    canvas.drawLine(const Offset(0, top), Offset(size.width, top), stroke);
    canvas.drawLine(Offset(0, baseline - 0.5), Offset(size.width, baseline - 0.5), stroke);

    for (var i = 0; i < n; i++) {
      final x = (i + 0.5) * slot - barW / 2;
      final local = (grow * 1.5 - i / n * 0.5).clamp(0.0, 1.0);
      final eased = Curves.easeOutCubic.transform(local);
      final dim = selected == null || selected == i;
      final alpha = selected == null ? 0.85 : (selected == i ? 1.0 : 0.35);
      if (future[i]) {
        canvas.drawRect(Rect.fromLTWH(x, baseline - 2, barW, 2), Paint()..color = base.withValues(alpha: 0.12));
        continue;
      }
      final v = spent[i];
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
        Paint()..color = base.withValues(alpha: alpha),
      );
      final d = deductible[i];
      if (d > 0) {
        final dh = math.max(3.0, d / maxValue * chartH) * eased;
        final dr = math.min(r, dh / 2);
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTWH(x, baseline - math.min(dh, h), barW, math.min(dh, h)),
            topLeft: Radius.circular(dr),
            topRight: Radius.circular(dr),
          ),
          Paint()..color = accent.withValues(alpha: dim ? 1.0 : 0.35),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_StripPainter old) =>
      old.grow != grow ||
      old.selected != selected ||
      old.base != base ||
      !listEquals(old.spent, spent) ||
      !listEquals(old.deductible, deductible);
}

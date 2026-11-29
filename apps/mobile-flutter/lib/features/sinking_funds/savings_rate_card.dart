import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/sinking_funds_api.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/sinking_funds.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import '../analytics/spend_chart.dart' show barIndexAt, barWidth, labelStep;

const _short = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
const _long = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String shortMonth(SavingsMonth m) => _short[(m.month - 1).clamp(0, 11)];
String longMonth(SavingsMonth m) =>
    '${_long[(m.month - 1).clamp(0, 11)]} ${m.year}';

/// "27%" for a share of income kept; the rate is a fraction (0.27).
String percentText(double rate) => '${(rate * 100).round()}%';

/// What the bars span: from the lowest rate (never above zero) to the
/// highest (never below 10%), so zero is always on the chart and a month
/// that overspent hangs below it. Rates are held between -100% and 100%
/// so one wild month cannot flatten the others.
({double lo, double hi}) rateRange(List<double?> rates) {
  var lo = 0.0;
  var hi = 0.1;
  for (final r in rates) {
    if (r == null) continue;
    final v = r.clamp(-1.0, 1.0);
    lo = math.min(lo, v);
    hi = math.max(hi, v);
  }
  return (lo: lo, hi: hi);
}

/// Where [rate] sits in a chart of [height], measured from the top, given
/// the [range]. Zero is where [zeroY] returns.
double rateY(double rate, ({double lo, double hi}) range, double height) {
  final span = range.hi - range.lo;
  if (span <= 0) return height;
  final v = rate.clamp(-1.0, 1.0).clamp(range.lo, range.hi);
  return (range.hi - v) / span * height;
}

double zeroY(({double lo, double hi}) range, double height) =>
    rateY(0, range, height);

/// The sentence a screen reader gets for the whole chart.
String savingsSummary(SavingsRate r) {
  final parts = [
    for (final m in r.months)
      '${longMonth(m)} ${m.rate == null ? 'no income' : percentText(m.rate!)}',
  ];
  return 'Savings rate by month: ${parts.join(', ')}';
}

/// The savings rate: this month's share of income kept, which way it has
/// been heading, and six months as bars. Press and drag along the bars to
/// read a month (a tick on each change); tap the lit one again to let go.
/// It loads on its own, so a failure here never takes the funds list down.
class SavingsRateSection extends ConsumerWidget {
  const SavingsRateSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rate = ref.watch(savingsRateProvider);
    final hidden = ref.watch(balanceHiddenProvider);
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.xs,
            AppSpace.s,
            0,
            AppSpace.s,
          ),
          child: Semantics(
            header: true,
            child: Text('Savings rate', style: t.titleSmall),
          ),
        ),
        switch (rate) {
          AsyncData(:final value) => SavingsRateCard(
            rate: value,
            hidden: hidden,
          ),
          AsyncError(:final error) when isOldServer(error) =>
            const SizedBox.shrink(),
          AsyncError(:final error) => Slab(
            child: InlineMessage(
              warn: true,
              message: error is ApiException
                  ? error.plainMessage
                  : "Couldn't load your savings rate.",
              action: TextButton(
                onPressed: () => ref.invalidate(savingsRateProvider),
                child: const Text('Try again'),
              ),
            ),
          ),
          _ => const Skeleton(height: 236, radius: AppRadii.lg),
        },
      ],
    );
  }
}

class SavingsRateCard extends StatefulWidget {
  const SavingsRateCard({super.key, required this.rate, required this.hidden});
  final SavingsRate rate;
  final bool hidden;

  @override
  State<SavingsRateCard> createState() => _SavingsRateCardState();
}

class _SavingsRateCardState extends State<SavingsRateCard> {
  int? _selected;
  bool _downOnSelected = false;

  @override
  void didUpdateWidget(SavingsRateCard old) {
    super.didUpdateWidget(old);
    if (old.rate != widget.rate) _selected = null;
  }

  void _select(int? i) {
    if (i == _selected) return;
    if (i != null) Haptics.select();
    setState(() => _selected = i);
  }

  void _step(int by) {
    final n = widget.rate.months.length;
    if (n == 0) return;
    final at = _selected ?? (by > 0 ? -1 : n);
    _select((at + by).clamp(0, n - 1));
  }

  String _money(int paise) => widget.hidden ? '••••' : formatRupees(paise);

  @override
  Widget build(BuildContext context) {
    final r = widget.rate;
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    if (!r.hasRate) {
      return const Slab(child: _Empty());
    }
    final months = r.months;
    final last = months.isEmpty ? null : months.length - 1;
    final lit = _selected ?? last;
    final shown = lit == null ? null : months[lit];
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    final big = scale > 1.3;
    final range = rateRange([for (final m in months) m.rate]);
    final step = labelStep(months.length, 296, 30 * scale);
    final avg = r.average.rate;

    final figure = _RateFigure(rate: shown?.rate);
    final trend = _TrendPill(trend: r.trend);
    final caption = shown == null
        ? ''
        : (shown.rate == null
              ? 'No income recorded in ${longMonth(shown)}'
              : shown.rate! < 0
              ? 'More spent than earned in ${longMonth(shown)}'
              : _selected == null
              ? 'of ${longMonth(shown)} income kept'
              : 'kept in ${longMonth(shown)}');

    return Slab(
      padding: const EdgeInsets.all(AppSpace.gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (big) ...[
            figure,
            const SizedBox(height: AppSpace.xs),
            Text(caption, style: t.bodyMedium),
            const SizedBox(height: AppSpace.s),
            Align(alignment: Alignment.centerLeft, child: trend),
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      figure,
                      const SizedBox(height: 2),
                      Text(caption, style: t.bodyMedium),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.s),
                trend,
              ],
            ),
          const SizedBox(height: AppSpace.m),
          Semantics(
            container: true,
            label: savingsSummary(r),
            value: _selected == null
                ? 'No month selected'
                : _spoken(months[_selected!]),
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
                        height: 132,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapDown: (d) {
                            final i = barIndexAt(
                              d.localPosition.dx,
                              w,
                              months.length,
                            );
                            _downOnSelected = i != null && i == _selected;
                            _select(i);
                          },
                          onTapUp: (_) {
                            if (_downOnSelected) _select(null);
                          },
                          onHorizontalDragStart: (d) => _select(
                            barIndexAt(d.localPosition.dx, w, months.length),
                          ),
                          onHorizontalDragUpdate: (d) => _select(
                            barIndexAt(d.localPosition.dx, w, months.length),
                          ),
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: 1),
                            duration: Motion.of(
                              context,
                              const Duration(milliseconds: 800),
                            ),
                            curve: Curves.linear,
                            builder: (_, grow, _) => CustomPaint(
                              size: Size(w, 132),
                              painter: RateBarsPainter(
                                rates: [for (final m in months) m.rate],
                                lit: lit,
                                range: range,
                                grow: grow,
                                up: c.income,
                                down: c.expense,
                                muted: c.ink3,
                                line: c.ink.withValues(alpha: 0.1),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpace.xs),
                      SizedBox(
                        height: 18 * math.min(scale, 1.6),
                        child: MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.6,
                          child: _MonthLabels(
                            months: months,
                            width: w,
                            step: step,
                            lit: lit,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: AppSpace.s),
          AnimatedSwitcher(
            duration: Motion.of(context, Motion.fast),
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.centerLeft,
              children: [...previous, ?current],
            ),
            child: Text(
              _readout(shown, avg, _selected != null),
              key: ValueKey('${_selected}_${shown?.month}'),
              style: t.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  String _readout(SavingsMonth? m, double? avg, bool picked) {
    if (m == null) return '';
    if (picked) {
      if (m.rate == null) return '${longMonth(m)}: no income, so no rate.';
      return '${longMonth(m)}: ${_money(m.saved)} kept of ${_money(m.income)} income.';
    }
    final n = widget.rate.months.length;
    return avg == null
        ? 'Slide along the bars to read a month.'
        : 'Average ${percentText(avg)} over $n months.';
  }

  String _spoken(SavingsMonth m) => m.rate == null
      ? '${longMonth(m)}, no income'
      : '${longMonth(m)}, ${percentText(m.rate!)}, ${widget.hidden ? 'amounts hidden' : '${spokenPaise(m.saved)} kept of ${spokenPaise(m.income)} income'}';
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Row(
      children: [
        Icon(LucideIcons.chartNoAxesColumn, color: c.ink3),
        const SizedBox(width: AppSpace.m),
        Expanded(
          child: Text(
            'No income recorded in the last months, so there is no savings rate yet.',
            style: t.bodyMedium,
          ),
        ),
      ],
    );
  }
}

/// The big percentage; counts to its value.
class _RateFigure extends StatelessWidget {
  const _RateFigure({required this.rate});
  final double? rate;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = displayMoney(
      context,
      size: 44,
      color: (rate ?? 0) < 0 ? c.expense : c.ink,
    );
    final r = rate;
    if (r == null) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text('–', style: style),
      );
    }
    return Semantics(
      label: 'Savings rate ${percentText(r)}',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: r * 100),
          duration: Motion.of(context, const Duration(milliseconds: 900)),
          curve: Curves.easeOutExpo,
          builder: (_, v, _) => Text('${v.round()}%', style: style),
        ),
      ),
    );
  }
}

class _TrendPill extends StatelessWidget {
  const _TrendPill({required this.trend});
  final SavingsTrend? trend;

  @override
  Widget build(BuildContext context) {
    final t = trend;
    if (t == null) return const SizedBox.shrink();
    final (icon, label, tone) = switch (t) {
      SavingsTrend.up => (LucideIcons.trendingUp, 'Rising', PillTone.good),
      SavingsTrend.down => (LucideIcons.trendingDown, 'Falling', PillTone.warn),
      SavingsTrend.flat => (LucideIcons.minus, 'Steady', PillTone.neutral),
    };
    return StatusPill(icon: icon, label: label, tone: tone);
  }
}

class _MonthLabels extends StatelessWidget {
  const _MonthLabels({
    required this.months,
    required this.width,
    required this.step,
    required this.lit,
  });
  final List<SavingsMonth> months;
  final double width;
  final int step;
  final int? lit;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final n = months.length;
    final slot = n == 0 ? 0.0 : width / n;
    final lw = math.min(slot * step, 64.0);
    return Stack(
      children: [
        for (var i = 0; i < n; i++)
          if (i % step == 0 || i == lit)
            Positioned(
              left: ((i + 0.5) * slot - lw / 2).clamp(
                0.0,
                math.max(0.0, width - lw),
              ),
              width: lw,
              top: 0,
              child: Text(
                shortMonth(months[i]),
                textAlign: TextAlign.center,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.clip,
                style: t.labelSmall?.copyWith(
                  color: i == lit ? c.ink : c.ink3,
                  fontWeight: i == lit ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
      ],
    );
  }
}

/// Bars for each month's savings rate, up from a zero line for a rate above
/// zero and down for a month that spent more than it earned. The lit month
/// is full strength, the rest recede. A month with no income draws a dot on
/// the zero line instead of a bar.
class RateBarsPainter extends CustomPainter {
  RateBarsPainter({
    required this.rates,
    required this.lit,
    required this.range,
    required this.grow,
    required this.up,
    required this.down,
    required this.muted,
    required this.line,
  });
  final List<double?> rates;
  final int? lit;
  final ({double lo, double hi}) range;
  final double grow;
  final Color up;
  final Color down;
  final Color muted;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    final n = rates.length;
    if (n == 0) return;
    final slot = size.width / n;
    final w = barWidth(n, size.width).clamp(10.0, 28.0);
    final zero = zeroY(range, size.height);
    canvas.drawLine(
      Offset(0, zero),
      Offset(size.width, zero),
      Paint()
        ..color = line
        ..strokeWidth = 1,
    );
    for (var i = 0; i < n; i++) {
      final x = (i + 0.5) * slot - w / 2;
      final local = (grow * 1.5 - i / n * 0.5).clamp(0.0, 1.0);
      final eased = Curves.easeOutCubic.transform(local);
      final r = rates[i];
      final isLit = lit == i;
      if (r == null) {
        canvas.drawCircle(
          Offset(x + w / 2, zero),
          2.5,
          Paint()..color = muted.withValues(alpha: isLit ? 0.9 : 0.5),
        );
        continue;
      }
      final y = zero + (rateY(r, range, size.height) - zero) * eased;
      final top = math.min(y, zero);
      final h = math.max(2.0, (y - zero).abs());
      final negative = r < 0;
      final color = (negative ? down : up).withValues(alpha: isLit ? 1.0 : 0.7);
      final radius = Radius.circular(math.min(4.0, w / 2));
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(x, negative ? zero : top, w, h),
          topLeft: negative ? Radius.zero : radius,
          topRight: negative ? Radius.zero : radius,
          bottomLeft: negative ? radius : Radius.zero,
          bottomRight: negative ? radius : Radius.zero,
        ),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(RateBarsPainter old) =>
      old.grow != grow ||
      old.lit != lit ||
      old.rates != rates ||
      old.up != up ||
      old.down != down;
}

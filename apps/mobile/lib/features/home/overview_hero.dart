import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/api/models.dart';
import '../../core/money.dart';
import '../../core/spend_trend.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// The Overview hero, on the hero card: what was spent this week (or this month), how that compares with the same
/// days before, the days as bars you can scrub with a finger, then what came in, a usual day and the balance. One
/// figure is big; everything else is quiet. Hiding balances blanks every figure and keeps the shape of the bars.
class OverviewHero extends StatelessWidget {
  const OverviewHero({
    super.key,
    required this.summary,
    required this.trend,
    required this.month,
    required this.hidden,
    required this.onMonthChanged,
    required this.onToggleHidden,
    this.onTap,
  });
  final Summary summary;

  /// Null while the day-by-day figures load (or when they could not): the month figures come from [summary] then.
  final SpendTrend? trend;
  final bool month;
  final bool hidden;
  final ValueChanged<bool> onMonthChanged;
  final VoidCallback onToggleHidden;

  /// Opens this month's breakdown.
  final VoidCallback? onTap;

  static const barsHeight = 92.0;

  @override
  Widget build(BuildContext context) {
    final tr = trend;
    final spent = month ? (tr?.monthSpent ?? summary.stats.expense) : tr?.weekSpent;
    final income = month ? (tr?.monthIncome ?? summary.stats.income) : tr?.weekIncome;
    final before = tr == null ? null : (month ? tr.lastMonthSpent : tr.lastWeekSpent);
    final days = tr == null ? null : (month ? tr.month : tr.week);
    return HeroCard(
      onTap: onTap,
      semanticLabel: 'Opens this month\'s breakdown',
      child: _Body(
        spent: spent,
        before: before,
        income: income,
        usualDay: tr?.usualDay,
        balance: summary.totalBalance,
        days: days,
        today: tr?.today,
        month: month,
        hidden: hidden,
        onMonthChanged: onMonthChanged,
        onToggleHidden: onToggleHidden,
      ),
    );
  }
}

class _Body extends StatefulWidget {
  const _Body({
    required this.spent,
    required this.before,
    required this.income,
    required this.usualDay,
    required this.balance,
    required this.days,
    required this.today,
    required this.month,
    required this.hidden,
    required this.onMonthChanged,
    required this.onToggleHidden,
  });
  final int? spent;
  final int? before;
  final int? income;
  final int? usualDay;
  final int balance;
  final List<TrendDay>? days;
  final DateTime? today;
  final bool month;
  final bool hidden;
  final ValueChanged<bool> onMonthChanged;
  final VoidCallback onToggleHidden;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  /// The bar under the finger while scrubbing; null at rest.
  int? _picked;

  @override
  void didUpdateWidget(_Body old) {
    super.didUpdateWidget(old);
    if (old.month != widget.month) _picked = null;
  }

  String _mask(int paise) => widget.hidden ? hiddenMoney() : formatRupees(paise);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final big = displayMoney(context, size: 52, color: c.ink);
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final label = widget.month ? 'Spent this month' : 'Spent this week';

    final switcher = HeroCard.control(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: large ? double.infinity : 180),
        child: SegmentedPills<bool>(
          values: const [false, true],
          labelOf: (m) => m ? 'Month' : 'Week',
          selected: widget.month,
          onChanged: widget.onMonthChanged,
        ),
      ),
    );

    final figure = widget.spent;
    final Widget amount = Semantics(
      container: true,
      label: widget.hidden ? '$label hidden' : (figure == null ? '$label loading' : '$label, ${spokenPaise(figure)}'),
      excludeSemantics: true,
      child: SizedBox(
        height: big.fontSize! * 1.12 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: BlurSwitcher(
            child: widget.hidden
                ? Text(_mask(0), key: const ValueKey('hidden'), style: big)
                : figure == null
                ? Text(
                    '—',
                    key: const ValueKey('none'),
                    style: big.copyWith(color: c.ink3),
                  )
                : AnimatedMoney(
                    key: ValueKey('spent-${widget.month}'),
                    paise: figure,
                    style: big,
                    format: formatRupees,
                  ),
          ),
        ),
      ),
    );

    final hide = HeroCard.control(
      child: IconButton(
        tooltip: widget.hidden ? 'Show amounts' : 'Hide amounts',
        onPressed: widget.onToggleHidden,
        style: IconButton.styleFrom(backgroundColor: c.ink.withValues(alpha: 0.1), minimumSize: const Size(44, 44)),
        icon: AnimatedSwitcher(
          duration: Motion.of(context, Motion.fast),
          transitionBuilder: (w, a) => FadeTransition(opacity: a, child: w),
          child: Icon(
            widget.hidden ? Icons.visibility_rounded : Icons.visibility_off_rounded,
            key: ValueKey(widget.hidden),
            size: 20,
            color: c.ink,
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (large) ...[
          Text(label, style: t.titleSmall?.copyWith(color: c.ink2)),
          const SizedBox(height: AppSpace.s),
          switcher,
        ] else
          Row(
            children: [
              Expanded(
                child: Text(label, style: t.titleSmall?.copyWith(color: c.ink2)),
              ),
              switcher,
            ],
          ),
        const SizedBox(height: AppSpace.m),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: amount),
            const SizedBox(width: AppSpace.s),
            hide,
          ],
        ),
        const SizedBox(height: AppSpace.xs),
        AnimatedSwitcher(
          duration: Motion.of(context, Motion.fast),
          // The line sits at the start edge under the figure, not centred in the switcher.
          layoutBuilder: (current, previous) =>
              Stack(alignment: AlignmentDirectional.centerStart, children: [...previous, ?current]),
          child: KeyedSubtree(
            key: ValueKey('${_picked ?? 'line'}-${widget.month}-${widget.hidden}'),
            child: _caption(context),
          ),
        ),
        const SizedBox(height: AppSpace.l),
        if (widget.days case final days?)
          HeroCard.control(
            child: _Bars(
              days: days,
              today: widget.today!,
              month: widget.month,
              picked: _picked,
              onPick: (i) {
                if (i != _picked) {
                  if (i != null) Haptics.select();
                  setState(() => _picked = i);
                }
              },
            ),
          )
        else
          SizedBox(
            height: OverviewHero.barsHeight + 22,
            child: Align(
              alignment: AlignmentDirectional.bottomStart,
              child: Container(height: 1, color: c.ink.withValues(alpha: 0.14)),
            ),
          ),
        const SizedBox(height: AppSpace.gutter),
        Divider(color: c.ink.withValues(alpha: 0.12), height: 1),
        const SizedBox(height: AppSpace.gutter),
        _Stats(
          large: large,
          items: [
            (label: 'Came in', value: widget.income == null ? '—' : _mask(widget.income!), tone: c.income),
            (
              label: 'A usual day',
              value: widget.usualDay == null ? 'Not yet' : _mask(widget.usualDay!),
              tone: widget.usualDay == null ? c.ink3 : c.ink,
            ),
            (label: 'Balance', value: _mask(widget.balance), tone: c.ink),
          ],
        ),
      ],
    );
  }

  /// One line under the figure: the picked day while scrubbing, otherwise the comparison with the same days before.
  Widget _caption(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final style = t.bodyMedium?.copyWith(color: c.ink2);
    final days = widget.days;
    if (_picked case final i? when days != null && i < days.length) {
      final d = days[i];
      final when = DateFormat('EEE d MMM').format(d.day);
      return Text(
        d.future ? '$when, still to come' : '$when: ${_mask(d.spent)} spent',
        style: style?.copyWith(color: c.ink, fontWeight: FontWeight.w600),
      );
    }
    final spent = widget.spent;
    final before = widget.before;
    if (spent == null || before == null) {
      return Text(widget.month ? 'So far this month' : 'Monday to today', style: style);
    }
    final span = widget.month ? 'last month' : 'last week';
    if (before == 0 && spent == 0) return Text('Nothing spent yet', style: style);
    if (before == 0) return Text('Nothing was spent by now $span', style: style);
    final diff = spent - before;
    if (diff == 0) return Text('Same as by now $span', style: style);
    final less = diff < 0;
    return Row(
      children: [
        Icon(less ? Icons.south_east_rounded : Icons.north_east_rounded, size: 16, color: less ? c.income : c.expense),
        const SizedBox(width: AppSpace.xs),
        Flexible(
          child: Text(
            widget.hidden
                ? '${less ? 'Less' : 'More'} than by now $span'
                : '${formatRupees(diff.abs())} ${less ? 'less' : 'more'} than by now $span',
            style: style,
          ),
        ),
      ],
    );
  }
}

/// Day bars: today (or the picked day) in the ember accent, the days before in the hero card's neutral bar step,
/// days still to come as a short stub. Press and
/// drag to read one day; the figure is written above, so colour is never the only signal.
class _Bars extends StatelessWidget {
  const _Bars({
    required this.days,
    required this.today,
    required this.month,
    required this.picked,
    required this.onPick,
  });
  final List<TrendDay> days;
  final DateTime today;
  final bool month;
  final int? picked;
  final ValueChanged<int?> onPick;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final max = days.fold<int>(0, (m, d) => math.max(m, d.spent));
    final spoken = [
      for (final d in days)
        if (!d.future) '${DateFormat('EEEE d').format(d.day)} ${d.spent == 0 ? 'nothing' : spokenPaise(d.spent)}',
    ].join(', ');
    return Semantics(
      label: '${month ? 'This month' : 'This week'} day by day: $spoken',
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, box) {
          int at(double x) => (x / box.maxWidth * days.length).floor().clamp(0, days.length - 1);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => onPick(at(d.localPosition.dx)),
            onTapUp: (_) => onPick(null),
            onTapCancel: () => onPick(null),
            onHorizontalDragStart: (d) => onPick(at(d.localPosition.dx)),
            onHorizontalDragUpdate: (d) => onPick(at(d.localPosition.dx)),
            onHorizontalDragEnd: (_) => onPick(null),
            onHorizontalDragCancel: () => onPick(null),
            child: Column(
              children: [
                SizedBox(
                  height: OverviewHero.barsHeight,
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey(month),
                    tween: Tween(begin: 0, end: 1),
                    duration: Motion.of(context, const Duration(milliseconds: 700)),
                    curve: Motion.settle,
                    builder: (_, grow, _) => CustomPaint(
                      size: Size.infinite,
                      painter: _BarsPainter(
                        values: [for (final d in days) d.spent],
                        future: [for (final d in days) d.future],
                        todayIndex: days.indexWhere((d) => DateUtils.isSameDay(d.day, today)),
                        picked: picked,
                        max: max,
                        grow: grow,
                        bar: c.heroBar,
                        stub: c.ink.withValues(alpha: 0.14),
                        lit: c.hero,
                        base: c.ink.withValues(alpha: 0.14),
                        gap: month ? 3 : 14,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.s),
                MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.4,
                  child: Row(
                    children: [
                      for (final (i, d) in days.indexed)
                        Expanded(
                          child: Text(
                            _dayLabel(i, d),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.visible,
                            softWrap: false,
                            style: t.labelSmall?.copyWith(
                              color: DateUtils.isSameDay(d.day, today) || i == picked ? c.ink : c.ink3,
                              fontWeight: DateUtils.isSameDay(d.day, today) ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Week: the weekday's initial. Month: the 1st, 8th, 15th, 22nd and 29th only, so the row is never crowded.
  String _dayLabel(int i, TrendDay d) {
    if (!month) return DateFormat('EEEEE').format(d.day);
    return (d.day.day - 1) % 7 == 0 ? '${d.day.day}' : '';
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({
    required this.values,
    required this.future,
    required this.todayIndex,
    required this.picked,
    required this.max,
    required this.grow,
    required this.bar,
    required this.stub,
    required this.lit,
    required this.base,
    required this.gap,
  });
  final List<int> values;
  final List<bool> future;
  final int todayIndex;
  final int? picked;
  final int max;
  final double grow;
  final Color bar;
  final Color stub;
  final Color lit;
  final Color base;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final n = values.length;
    if (n == 0) return;
    final slot = size.width / n;
    final w = (slot - gap).clamp(3.0, 40.0);
    canvas.drawLine(Offset(0, size.height - 0.5), Offset(size.width, size.height - 0.5), Paint()..color = base);
    for (var i = 0; i < n; i++) {
      final x = slot * i + (slot - w) / 2;
      final isLit = picked == null ? i == todayIndex : i == picked;
      Color color;
      double h;
      if (future[i]) {
        color = stub;
        h = 3;
      } else if (values[i] == 0) {
        color = isLit ? lit : stub;
        h = 3;
      } else {
        // The smallest spend still shows; the biggest fills the height. Each bar rises a beat after the last.
        final share = max <= 0 ? 0.0 : values[i] / max;
        final delay = (i / n) * 0.35;
        final g = ((grow - delay) / (1 - delay)).clamp(0.0, 1.0);
        h = math.max(4.0, share * (size.height - 4)) * g;
        color = isLit ? lit : (picked != null ? bar.withValues(alpha: 0.28) : bar);
      }
      final r = RRect.fromRectAndCorners(
        Rect.fromLTWH(x, size.height - h, w, h),
        topLeft: Radius.circular(math.min(4, w / 2)),
        topRight: Radius.circular(math.min(4, w / 2)),
      );
      canvas.drawRRect(r, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.grow != grow ||
      old.picked != picked ||
      old.values != values ||
      old.todayIndex != todayIndex ||
      old.lit != lit;
}

/// The three quiet figures along the bottom of the page, split by hairlines; a column at large text.
class _Stats extends StatelessWidget {
  const _Stats({required this.items, required this.large});
  final List<({String label, String value, Color tone})> items;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    Widget cell(({String label, String value, Color tone}) e) => Semantics(
      container: true,
      label: '${e.label}, ${e.value}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            e.label,
            style: t.bodySmall?.copyWith(color: c.ink2),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: BlurSwitcher(
              child: Text(
                e.value,
                key: ValueKey(e.value),
                style: moneyStyle(context, size: 17, color: e.tone, weight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
    if (large) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, e) in items.indexed) ...[if (i > 0) const SizedBox(height: AppSpace.m), cell(e)],
        ],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, e) in items.indexed) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.m),
                child: VerticalDivider(width: 1, thickness: 1, color: c.ink.withValues(alpha: 0.12)),
              ),
            Expanded(child: cell(e)),
          ],
        ],
      ),
    );
  }
}

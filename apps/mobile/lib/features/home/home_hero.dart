import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/overview_api.dart' show Overview;
import '../../core/api/plan_api.dart';
import '../../core/money.dart';
import '../../core/month_pace.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/scale.dart' show scaledIconSize;
import '../../shared/skeleton.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../plan/plan_look.dart';
import 'home_hero_parts.dart';

/// What Home's one hero says, as plain data. Pure, so the wording and the pace maths are tested without drawing
/// anything. With a plan (ADR 0036, "Month pace") it is Left to spend today ("Past today's amount" once today's figure
/// is used), then the month as a track with the pace tick, the month's figure and days to go, and the week as a footer
/// line. Without a plan it is what was spent this week against the same days last week, with the week's bars.
class HomeHeroText {
  const HomeHeroText({
    required this.label,
    required this.figure,
    required this.summary,
    this.ofAmount,
    this.over = false,
    this.line,
    this.note,
    this.todayLine,
    this.hasMonth = false,
    this.monthAmount,
    this.monthSuffix,
    this.daysLine,
    this.pace,
    this.weekFigure = 0,
    this.weekLine,
    this.weekNote,
  });

  /// Above the figure: "Left to spend today".
  final String label;

  /// The big figure in paise (never negative).
  final int figure;

  /// The one sentence TalkBack reads for the whole hero, pace included.
  final String summary;

  /// With a plan: the day's amount, drawn as "of ₹1,000" beside the figure. Null when the figure is over it.
  final int? ofAmount;

  /// The figure line says "over" beside the figure: today's amount is used up and the figure is what is past it.
  final bool over;

  /// Without a plan: the comparison with the same days last week, drawn with a direction icon from [note].
  final String? line;

  /// Without a plan: `less` true when spending is down.
  final ({bool less})? note;

  /// Only without a plan, with a daily amount set: "Today: ₹610 left of ₹1,000" (or "₹200 over ₹1,000").
  final String? todayLine;

  /// With a plan: the month's track, its figure ([monthAmount] with [monthSuffix]: "left this month" or "over this
  /// month") and [daysLine] ("14 days to go"). [monthAmount] is null when the figure above already is the month's.
  final bool hasMonth;
  final int? monthAmount;
  final String? monthSuffix;
  final String? daysLine;

  /// Where the month is against an even pace; null when the month has no total to take it from.
  final MonthPace? pace;

  /// With a plan, the footer: spent this week and how it compares with last week ([weekNote] gives the direction).
  final int weekFigure;
  final String? weekLine;
  final ({bool less})? weekNote;

  /// "627 rupees under pace", "300 rupees over pace", "on pace"; the amount is left out when [hidden]. Null for a
  /// month with nothing to pace.
  static String? paceSpoken(MonthPace pace, {required bool hidden}) {
    switch (pace.state) {
      case PaceState.none:
        return null;
      case PaceState.on:
        return 'on pace';
      case PaceState.under || PaceState.over:
        final dir = pace.state == PaceState.under ? 'under pace' : 'over pace';
        final r = pace.rupees;
        return hidden || r == null ? dir : '${spokenPaise(r * 100)} $dir';
    }
  }

  /// The comparison with last week: "₹260 less than last week" (the [by] text says how: "last week" or "this time last
  /// week"), with the edge cases (nothing spent, the same) worded plainly.
  static (String, ({bool less})?) weekCompare(Overview o, {required bool hidden, required String by}) {
    final before = o.week.previousSpent;
    final spent = o.week.spent;
    final diff = spent - before;
    if (spent == 0 && before == 0) return ('Nothing spent yet this week', null);
    if (before == 0) return ('Nothing was spent this time last week', null);
    if (diff == 0) return ('Same as $by', null);
    final less = diff < 0;
    final amount = hidden ? (less ? 'Less' : 'More') : '${formatRupees(diff.abs())} ${less ? 'less' : 'more'}';
    return ('$amount than $by', (less: less));
  }

  static HomeHeroText of(Overview o, {required bool hidden}) {
    final plan = o.plan;
    if (plan == null) {
      final (line, note) = weekCompare(o, hidden: hidden, by: 'this time last week');
      final daily = o.limits.daily;
      final todayLine = daily == null
          ? null
          : daily.left < 0
          ? 'Today: ${planMoney(-daily.left, hidden)} over ${planMoney(daily.limit, hidden)}'
          : 'Today: ${planMoney(daily.left, hidden)} left of ${planMoney(daily.limit, hidden)}';
      final spent = o.week.spent;
      return HomeHeroText(
        label: 'Spent this week',
        figure: spent,
        line: line,
        note: note,
        todayLine: todayLine,
        summary:
            'Spent this week, ${planSpoken(spent, hidden)}. $line.${todayLine == null ? '' : ' $todayLine.'}'
            ' Opens this month\'s breakdown.',
      );
    }
    // A daily amount of the person's own wins over the plan's per-day figure, for left today.
    final own = plan.usesDailyLimit ? o.limits.daily : null;
    final today = own != null ? own.left : plan.leftToday;
    final perDay = own != null ? own.limit : plan.perDay;
    final pace = monthPace(period: periodOf(o.today), monthSpent: o.month.spent, leftToSpend: plan.leftToSpend);
    final days = plan.daysLeft;
    final daysLine = days <= 0
        ? null
        : days == 1
        ? 'Last day'
        : '$days days to go';
    final (weekLine, weekNote) = weekCompare(o, hidden: hidden, by: 'last week');
    final week = o.week.spent;
    final weekSay = 'This week ${planSpoken(week, hidden)}, $weekLine.';
    final paseSay = paceSpoken(pace, hidden: hidden);
    final paceTail = paseSay == null ? '' : ', $paseSay';
    final daysTail = daysLine == null ? '' : ', $daysLine';

    if (today == null) {
      // No per-day figure: the month's own figure leads, so the track has no second month line.
      if (plan.over) {
        final next = nextMonthLine(plan);
        return HomeHeroText(
          label: 'More than planned this month',
          figure: plan.overBy ?? 0,
          hasMonth: true,
          daysLine: next,
          pace: pace,
          weekFigure: week,
          weekLine: weekLine,
          weekNote: weekNote,
          summary:
              'More than planned this month, ${planSpoken(plan.overBy ?? 0, hidden)}. $next$paceTail. $weekSay',
        );
      }
      return HomeHeroText(
        label: 'Left to spend this month',
        figure: plan.leftToSpend,
        hasMonth: true,
        daysLine: daysLine,
        pace: pace,
        weekFigure: week,
        weekLine: weekLine,
        weekNote: weekNote,
        summary:
            'Left to spend this month, ${planSpoken(plan.leftToSpend, hidden)}$daysTail$paceTail. $weekSay',
      );
    }
    final monthOver = plan.over || plan.leftToSpend < 0;
    final monthAmount = monthOver ? (plan.overBy ?? -plan.leftToSpend) : plan.leftToSpend;
    final monthSuffix = monthOver ? 'over this month' : 'left this month';
    final monthSay = '${planSpoken(monthAmount, hidden)} $monthSuffix';
    final isOver = today < 0;
    return HomeHeroText(
      label: isOver ? "Past today's amount" : 'Left to spend today',
      figure: isOver ? -today : today,
      over: isOver,
      ofAmount: isOver ? null : perDay,
      hasMonth: true,
      monthAmount: monthAmount,
      monthSuffix: monthSuffix,
      daysLine: daysLine,
      pace: pace,
      weekFigure: week,
      weekLine: weekLine,
      weekNote: weekNote,
      summary: isOver
          ? "Past today's amount, ${planSpoken(-today, hidden)} over. $monthSay$daysTail$paceTail. $weekSay"
          : 'Left to spend today, ${planSpoken(today, hidden)}${perDay == null ? '' : ' of ${planSpoken(perDay, hidden)}'}. '
                '$monthSay$daysTail$paceTail. $weekSay',
    );
  }

  static String nextMonthLine(PlanSummary plan) =>
      plan.daysLeft <= 0 ? 'Next month starts soon.' : 'Next month starts in ${plan.daysLeft} ${plan.daysLeft == 1 ? 'day' : 'days'}.';
}

/// Home's one hero, on the hero card ("Month pace"): the label, the figure (Left to spend today, or this week's
/// spending with no plan), the month as a track with an ember tick where today should end, and the week as a footer
/// line. With no plan the week's bars and a "Plan your month" row (with its reason) take the track's place. The corner
/// eye hides every figure (the track stays, drawn without figures). Tap opens the plan's breakdown, or the month's
/// figures without a plan; the chevron beside the figure says so.
class HomeHero extends StatelessWidget {
  const HomeHero({
    super.key,
    required this.overview,
    required this.hidden,
    required this.onToggleHidden,
    this.onTap,
    this.onPlan,
  });
  final Overview overview;
  final bool hidden;
  final VoidCallback onToggleHidden;
  final VoidCallback? onTap;

  /// "Plan your month" (no plan). Defaults to going to the Plan tab.
  final VoidCallback? onPlan;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = HomeHeroText.of(overview, hidden: hidden);
    final hasPlan = overview.plan != null;

    final (:labelStyle, :big, :quiet, :small, :strong) = _heroStyles(context);

    Widget figure() => Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        BlurSwitcher(
          child: hidden
              ? Text(hiddenMoney(), key: const ValueKey('hidden'), style: big)
              : AnimatedMoney(key: ValueKey(text.label), paise: text.figure, style: big, format: formatRupees),
        ),
        if (text.over) ...[
          const SizedBox(width: AppSpace.s),
          Text(
            'over',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(height: 1, color: c.heroInk2),
          ),
        ] else if (text.ofAmount case final of?) ...[
          const SizedBox(width: AppSpace.s),
          Text('of ${planMoney(of, hidden)}', style: quiet),
        ],
      ],
    );

    final compare = text.line;
    // The arrow sits beside the first line of a wrapped comparison (spacing re-audit R24): top-aligned, nudged so its
    // centre is on that line's centre; it grows with the text up to 1.6x like the glyphs around it.
    Widget cmpIcon(({bool less})? n, TextStyle? lineStyle) {
      if (n == null) return const SizedBox.shrink();
      final size = scaledIconSize(context, 14);
      final line = MediaQuery.textScalerOf(context).scale(lineStyle?.fontSize ?? 14) * (lineStyle?.height ?? 1.3);
      return Padding(
        padding: EdgeInsets.only(right: AppSpace.xs, top: ((line - size) / 2).clamp(0.0, 24.0)),
        child: Icon(n.less ? LucideIcons.arrowDownRight : LucideIcons.arrowUpRight, size: size, color: n.less ? c.income : c.expense),
      );
    }

    // Everything but the eye and the "Plan your month" row is one TalkBack sentence.
    final summaryBlock = Semantics(
      container: true,
      label: text.summary,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The label's first line sits level with the eye's glyph (top of its 48 target), 24 under the card's top.
          // The label is 12 above the figure (audit: the label belongs to its figure). The eye's 48 target reaches
          // down past that into the figure row's empty top-right corner only; the chevron and the figure's digits
          // sit below it and a tap there still opens the card.
          Align(
            alignment: AlignmentDirectional.topStart,
            child: Padding(
              padding: const EdgeInsets.only(right: AppSpace.xl),
              child: Text(text.label, style: labelStyle, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
          ),
          const SizedBox(height: AppSpace.m),
          Row(
            children: [
              Expanded(
                child: FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: figure()),
              ),
              const SizedBox(width: AppSpace.s),
              Icon(LucideIcons.chevronRight, size: scaledIconSize(context, 18), color: c.heroInk2),
            ],
          ),
          if (hasPlan) ...[
            if (text.hasMonth) ...[
              const SizedBox(height: AppSpace.l),
              MonthTrack(pace: text.pace),
              const SizedBox(height: AppSpace.l),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpace.m,
                runSpacing: AppSpace.xs,
                children: [
                  if (text.monthAmount case final amount?)
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: planMoney(amount, hidden), style: strong),
                          TextSpan(text: ' ${text.monthSuffix}'),
                        ],
                      ),
                      style: small,
                    ),
                  if (text.daysLine case final d?) Text(d, style: small),
                ],
              ),
            ],
            const SizedBox(height: AppSpace.gutter),
            DecoratedBox(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: c.heroLine))),
              child: Padding(
                padding: const EdgeInsets.only(top: AppSpace.gutter),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpace.m,
                  runSpacing: AppSpace.xs,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: 'This week '),
                          TextSpan(text: planMoney(text.weekFigure, hidden), style: strong),
                        ],
                      ),
                      style: small,
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        cmpIcon(text.weekNote, small),
                        Flexible(child: Text(text.weekLine ?? '', style: small)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ] else ...[
            if (compare != null) ...[
              const SizedBox(height: AppSpace.s),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  cmpIcon(text.note, quiet?.copyWith(height: 1.3)),
                  Flexible(child: Text(compare, style: quiet?.copyWith(height: 1.3))),
                ],
              ),
            ],
            if (text.todayLine case final today?) ...[
              const SizedBox(height: AppSpace.xs),
              Text(today, style: quiet?.copyWith(height: 1.3)),
            ],
            const SizedBox(height: AppSpace.gutter),
            WeekBars(days: overview.week.days, today: overview.today),
          ],
        ],
      ),
    );

    return HeroCard(
      tint: HeroTint.home,
      onTap: onTap,
      semanticLabel: hasPlan ? 'Shows how this is worked out' : "Opens this month's breakdown",
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              summaryBlock,
              PositionedDirectional(
                top: 0,
                end: 0,
                child: HeroCard.control(
                  child: HeroEye(hidden: hidden, onPressed: onToggleHidden),
                ),
              ),
            ],
          ),
          if (!hasPlan)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.gutter),
              child: HeroCard.control(
                child: PlanRow(onTap: onPlan ?? () => goToPlan(context)),
              ),
            ),
        ],
      ),
    );
  }
}

/// The hero's text styles, in one place so [HomeHero] and [HomeHeroSkeleton] measure the same lines.
({TextStyle? labelStyle, TextStyle big, TextStyle? quiet, TextStyle? small, TextStyle? strong}) _heroStyles(BuildContext context) {
  final c = context.colors;
  final t = Theme.of(context).textTheme;
  final labelStyle = t.labelMedium?.copyWith(color: c.heroInk2, height: 1.3);
  final big = moneyFor(context, MoneySize.home, color: c.heroInk);
  final quiet = t.bodyMedium?.copyWith(color: c.heroInk2, height: 1);
  final small = t.bodySmall?.copyWith(color: c.heroInk2);
  final strong = t.titleSmall?.copyWith(color: c.heroInk, fontFeatures: const [FontFeature.tabularFigures()]);
  return (labelStyle: labelStyle, big: big, quiet: quiet, small: small, strong: strong);
}

/// The hero while Home loads: the same lines as the loaded card without a plan (label, figure, the week against last
/// week, the week's bars, and the "Plan your month" row), each drawn from the real text style through `SkeletonText`
/// so it grows with the text size like the text it stands in for. The figure sits in the same `FittedBox` as the real
/// one, so at large text it shrinks the same way.
class HomeHeroSkeleton extends StatelessWidget {
  const HomeHeroSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final (:labelStyle, :big, :quiet, small: _, strong: _) = _heroStyles(context);
    final line = skeletonLineHeight(context, big);
    return HeroCard(
      tint: HeroTint.home,
      child: SkeletonRegion(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: AlignmentDirectional.topStart,
                  child: Padding(
                    padding: const EdgeInsets.only(right: AppSpace.xl),
                    child: _SampleLines('Spent this week', style: labelStyle, maxLines: 2),
                  ),
                ),
                const SizedBox(height: AppSpace.m),
                Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Stack(
                          children: [
                            // A typical figure, invisible: it sets the width and height the real one has.
                            Visibility(
                              visible: false,
                              maintainSize: true,
                              maintainAnimation: true,
                              maintainState: true,
                              child: Text('₹400', style: big),
                            ),
                            Positioned.fill(
                              child: Padding(
                                padding: EdgeInsets.symmetric(vertical: line * 0.2),
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: skeletonFill(context),
                                    borderRadius: BorderRadius.circular(AppRadii.md),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpace.s),
                    SizedBox.square(dimension: scaledIconSize(context, 18)),
                  ],
                ),
                const SizedBox(height: AppSpace.s),
                _SampleLines('₹260 less than this time last week', style: quiet?.copyWith(height: 1.3), indent: scaledIconSize(context, 14) + AppSpace.xs),
                const SizedBox(height: AppSpace.gutter),
                _WeekBarsSkeleton(),
              ],
            ),
            // The "Plan your month" row's slot (a plan replaces it with the month track, so this is the no-plan shape).
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.gutter),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: context.brightness == Brightness.dark
                      ? c.heroInk.withValues(alpha: 0.05)
                      : Colors.white.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.m, AppSpace.m, AppSpace.m),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _SampleLines(
                              'Plan your month',
                              style: t.titleSmall?.copyWith(color: c.link),
                            ),
                            _SampleLines(
                              'See what you can spend each day',
                              style: t.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpace.s + AppSpace.gutter),
                    ],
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

/// Bars for a text line or two: lays out [sample] (a typical line of the real text) in the width it has and the
/// person's text size, and draws one bar per line it takes, each as tall as that line. So the placeholder is as tall as
/// the real text wraps, at every text size, not a fixed guess. [indent] is room the real line gives to an icon.
class _SampleLines extends StatelessWidget {
  const _SampleLines(this.sample, {required this.style, this.indent = 0, this.maxLines});
  final String sample;
  final TextStyle? style;
  final double indent;

  /// The real text's own cap (the label stops at two lines).
  final int? maxLines;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final merged = DefaultTextStyle.of(context).style.merge(style);
      final painter = TextPainter(
        text: TextSpan(text: sample, style: merged),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: (box.maxWidth - indent).clamp(0.0, double.infinity));
      final lines = painter.computeLineMetrics().length.clamp(1, maxLines ?? 99);
      painter.dispose();
      return Padding(
        padding: EdgeInsets.only(left: indent),
        child: SkeletonText(style: style, widths: [for (var i = 0; i < lines; i++) i == lines - 1 && lines > 1 ? 0.55 : 1.0]),
      );
    },
  );
}

/// [WeekBars]' box: the same height (bar room, gap, one `labelSmall` line scaled with text), seven low placeholder bars.
class _WeekBarsSkeleton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context);
    return ExcludeSemantics(
      child: SizedBox(
        height: WeekBars.maxBar + AppSpace.xs + scale.scale(Theme.of(context).textTheme.labelSmall?.fontSize ?? 12) + 3,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < 7; i++) ...[
              if (i > 0) const SizedBox(width: AppSpace.xs),
              const Expanded(child: SkeletonBox(height: 12, radius: 4)),
            ],
          ],
        ),
      ),
    );
  }
}

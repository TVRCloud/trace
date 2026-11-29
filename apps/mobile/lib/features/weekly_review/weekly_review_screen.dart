import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/weekly_review_api.dart';
import '../../core/category_style.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/weekly_review.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../analytics/category_bars.dart';
import '../analytics/spend_chart.dart';
import 'weekly_settings_sheet.dart';

String _money(int paise, bool hidden) => hidden ? '••••' : formatRupees(paise);

/// Plan > Weekly review: one week looked back on, as a short story. Leads with
/// what was spent and how that compares with the week before, then the days,
/// where the money went, how budgets and the daily limit held, and what is
/// waiting in Review. Switch weeks with the arrows; the weekly nudge is set
/// from the bell.
class WeeklyReviewScreen extends ConsumerStatefulWidget {
  const WeeklyReviewScreen({super.key});

  @override
  ConsumerState<WeeklyReviewScreen> createState() => _WeeklyReviewScreenState();
}

class _WeeklyReviewScreenState extends ConsumerState<WeeklyReviewScreen> {
  /// Any day inside the week being shown; null is the last completed week.
  String? _week;

  /// Which way the last switch went, so the page slides along it.
  int _dir = 1;

  /// The week last shown, kept so the switcher stays put while the next loads.
  WeekInfo? _info;

  void _go(WeekInfo from, int by) {
    Haptics.select();
    setState(() {
      _dir = by;
      _week = shiftWeek(from.startDate, by);
    });
  }

  Future<void> _settings(WeeklySettings current) async {
    final saved = await showWeeklySettingsSheet(context, current);
    if (saved == null || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            saved.enabled
                ? 'Weekly nudge on, ${reviewDayName(saved.day)}s'
                : 'Weekly nudge off',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(weeklyReviewTodayProvider);
    final hidden = ref.watch(balanceHiddenProvider);
    final async = ref.watch(weeklyReviewProvider(_week));
    final data = async.hasValue ? async.requireValue : null;
    if (data != null) _info = data.week;
    final info = data?.week ?? _info;

    final Widget body = switch (async) {
      AsyncData(:final value) => _Story(
        key: ValueKey('week-${value.week.startDate}'),
        review: value,
        today: today,
        hidden: hidden,
        onSettings: () => _settings(value.settings),
      ),
      AsyncError(:final error) when isOldServer(error) => InlineMessage(
        key: const ValueKey('old'),
        warn: true,
        icon: Icons.system_update_alt_rounded,
        message: "This server can't send the weekly review to the app yet. Update the server, then pull down to try again.",
        action: TextButton(
          onPressed: () => ref.invalidate(weeklyReviewProvider),
          child: const Text('Try again'),
        ),
      ),
      AsyncError(:final error) => ErrorState(
        key: const ValueKey('error'),
        message: error is ApiException
            ? error.plainMessage
            : "Couldn't load the weekly review.",
        onRetry: () => ref.invalidate(weeklyReviewProvider),
      ),
      _ => const WeeklySkeleton(key: ValueKey('loading')),
    };

    return DetailScaffold(
      title: 'Weekly review',
      actions: [
        RoundIconButton(
          tooltip: 'Weekly nudge settings',
          icon: data?.settings.enabled == true
              ? LucideIcons.bellRing
              : LucideIcons.bell,
          onPressed: data == null ? null : () => _settings(data.settings),
        ),
      ],
      onRefresh: () async {
        ref.invalidate(weeklyReviewProvider);
        await ref
            .read(weeklyReviewProvider(_week).future)
            .then<void>((_) {})
            .catchError((_) {});
      },
      children: [
        if (info != null)
          staggered(
            0,
            WeekSwitcher(
              week: info,
              today: today,
              onPrevious: () => _go(info, -1),
              onNext: canGoNext(info, today) ? () => _go(info, 1) : null,
            ),
          ),
        const SizedBox(height: AppSpace.m),
        AnimatedSwitcher(
          duration: Motion.of(context, Motion.base),
          switchInCurve: Motion.settle,
          switchOutCurve: Curves.easeIn,
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.topCenter,
            children: [...previous, ?current],
          ),
          transitionBuilder: (child, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(
              position: Tween(
                begin: Offset(0.06 * _dir, 0),
                end: Offset.zero,
              ).animate(a),
              child: child,
            ),
          ),
          child: body,
        ),
        const SizedBox(height: AppSpace.l),
      ],
    );
  }
}

/// Previous and next week around the week's name. The next arrow rests once
/// the next week has not started.
class WeekSwitcher extends StatelessWidget {
  const WeekSwitcher({
    super.key,
    required this.week,
    required this.today,
    required this.onPrevious,
    required this.onNext,
  });
  final WeekInfo week;
  final DateTime today;
  final VoidCallback onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final title = weekTitle(week, today);
    final caption = week.isComplete
        ? (onNext == null ? 'Last week' : null)
        : 'In progress, finished days only';
    return Row(
      children: [
        RoundIconButton(
          tooltip: 'Previous week',
          icon: LucideIcons.chevronLeft,
          onPressed: onPrevious,
        ),
        Expanded(
          child: Semantics(
            header: true,
            liveRegion: true,
            label: '$title${caption == null ? '' : ', $caption'}',
            excludeSemantics: true,
            child: Column(
              children: [
                Text(title, textAlign: TextAlign.center, style: t.titleMedium),
                if (caption != null)
                  Text(
                    caption,
                    textAlign: TextAlign.center,
                    style: t.bodySmall?.copyWith(color: c.ink2),
                  ),
              ],
            ),
          ),
        ),
        RoundIconButton(
          tooltip: 'Next week',
          icon: LucideIcons.chevronRight,
          onPressed: onNext,
        ),
      ],
    );
  }
}

/// Everything the review says about one week.
class _Story extends StatelessWidget {
  const _Story({
    super.key,
    required this.review,
    required this.today,
    required this.hidden,
    required this.onSettings,
  });
  final WeeklyReview review;
  final DateTime today;
  final bool hidden;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final r = review;
    var at = 1;
    Widget next(Widget w) => staggered(at++, w);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        next(WeekHero(review: r, hidden: hidden)),
        if (r.quiet)
          next(
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.m),
              child: EmptyState(
                icon: LucideIcons.coffee,
                title: 'A quiet week',
                message:
                    'No spending or income was recorded for ${weekTitle(r.week, today)}. Pull down to check again, or look at another week.',
              ),
            ),
          )
        else ...[
          if (r.highlights.isNotEmpty)
            next(
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.m),
                child: Highlights(lines: r.highlights),
              ),
            ),
          next(
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.m),
              child: DayStrip(review: r, today: today, hidden: hidden),
            ),
          ),
          if (r.topCategories.isNotEmpty)
            next(
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.m),
                child: WhereItWent(review: r, hidden: hidden),
              ),
            ),
          if (r.topMerchants.isNotEmpty)
            next(
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.m),
                child: TopMerchants(merchants: r.topMerchants, hidden: hidden),
              ),
            ),
          if (r.biggestExpense != null)
            next(
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.m),
                child: BiggestCard(expense: r.biggestExpense!, hidden: hidden),
              ),
            ),
          if (r.budgets != null && r.budgets!.items.isNotEmpty)
            next(
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.m),
                child: BudgetsCard(budgets: r.budgets!, hidden: hidden),
              ),
            ),
          if (r.spendLimit != null && r.spendLimit!.daysTracked > 0)
            next(
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.m),
                child: LimitCard(limit: r.spendLimit!, hidden: hidden),
              ),
            ),
        ],
        next(
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.m),
            child: ReviewQueueRow(count: r.unreviewed),
          ),
        ),
        next(
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.m),
            child: NudgeStrip(settings: r.settings, onTap: onSettings),
          ),
        ),
      ],
    );
  }
}

/// The one loud thing: what was spent, and which way it moved.
class WeekHero extends StatelessWidget {
  const WeekHero({super.key, required this.review, required this.hidden});
  final WeeklyReview review;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final tot = review.totals;
    final change = WeekChange.of(tot);
    final complete = review.week.isComplete;
    final tone = switch (change.trend) {
      Trend.down => c.income,
      Trend.up => c.amber,
      _ => RowColors.graphite,
    };
    final icon = switch (change.trend) {
      Trend.down => LucideIcons.trendingDown,
      Trend.up => LucideIcons.trendingUp,
      _ => LucideIcons.minus,
    };
    final compare = switch (change.trend) {
      Trend.none => 'Nothing was spent the week before to compare with',
      Trend.same => 'Same as the week before',
      Trend.down =>
        '${_money(change.amount, hidden)} less than the week before, down ${change.percent}%',
      Trend.up =>
        '${_money(change.amount, hidden)} more than the week before, up ${change.percent}%',
    };
    // A week with nothing in it says so below; no comparison to draw here.
    final quiet = review.quiet;
    final label = complete ? 'You spent' : 'Spent so far this week';
    final income = tot.income > 0
        ? 'Income ${_money(tot.income, hidden)}'
        : null;
    return Slab(
      tint: tone,
      radius: AppRadii.xl,
      padding: const EdgeInsets.all(AppSpace.l - 4),
      semanticLabel:
          '$label, ${hidden ? 'hidden' : spokenPaise(tot.spent)}. ${hidden || quiet ? '' : compare}${income == null ? '' : ', ${hidden ? 'income hidden' : 'income ${spokenPaise(tot.income)}'}'}',
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: t.bodyMedium),
            const SizedBox(height: AppSpace.xs),
            HeroFigure(
              text: _money(tot.spent, hidden),
              paise: hidden ? null : tot.spent,
              format: formatRupees,
              style: displayMoney(context, size: 40),
            ),
            if (!quiet) ...[
              const SizedBox(height: AppSpace.s),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      icon,
                      size: 18,
                      color:
                          change.trend == Trend.none ||
                              change.trend == Trend.same
                          ? c.ink3
                          : tone,
                    ),
                  ),
                  const SizedBox(width: AppSpace.s),
                  Expanded(child: Text(compare, style: t.bodyMedium)),
                ],
              ),
            ],
            if (income != null) ...[
              const SizedBox(height: AppSpace.xs),
              Text(income, style: t.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

/// One or two plain lines the server picked out of the week.
class Highlights extends StatelessWidget {
  const Highlights({super.key, required this.lines});
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Slab(
      padding: const EdgeInsets.all(AppSpace.m + 2),
      semanticLabel: lines.join('. '),
      child: SizedBox(
        width: double.infinity,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                LucideIcons.sparkles,
                size: 20,
                color: RowColors.yellow,
              ),
            ),
            const SizedBox(width: AppSpace.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (i, l) in lines.take(3).indexed) ...[
                    if (i > 0) const SizedBox(height: AppSpace.s),
                    Text(l, style: t.bodyMedium?.copyWith(color: c.ink)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: t.titleMedium?.copyWith(color: context.colors.ink2),
        ),
      ),
    );
  }
}

/// Seven bars, Monday first: press and slide to read a day. The biggest day is
/// lit; days with nothing spent are counted underneath.
class DayStrip extends StatelessWidget {
  const DayStrip({
    super.key,
    required this.review,
    required this.today,
    required this.hidden,
  });
  final WeeklyReview review;
  final DateTime today;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final points = dayPoints(review, today);
    final peak = peakDay(points);
    final n = review.noSpendDays;
    final calm = review.week.isComplete
        ? (n == 0
              ? 'Something was spent every day.'
              : '$n no-spend ${n == 1 ? 'day' : 'days'}.')
        : (n == 0 ? null : '$n no-spend ${n == 1 ? 'day' : 'days'} so far.');
    final summary = peak == null
        ? 'Nothing spent on any day this week'
        : 'Spending by day, ${points[peak].longLabel} was the highest at ${hidden ? 'a hidden amount' : spokenPaise(points[peak].value)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Day by day'),
        Slab(
          padding: const EdgeInsets.all(AppSpace.m + 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SpendChart(
                points: points,
                peak: peak,
                hidden: hidden,
                summary: summary,
              ),
              if (calm != null) ...[
                const SizedBox(height: AppSpace.m),
                Row(
                  children: [
                    Icon(
                      LucideIcons.moon,
                      size: 16,
                      color: context.colors.ink3,
                    ),
                    const SizedBox(width: AppSpace.s),
                    Expanded(child: Text(calm, style: t.bodySmall)),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Top categories as ranked bars, with whatever is left folded into "Other".
class WhereItWent extends StatelessWidget {
  const WhereItWent({super.key, required this.review, required this.hidden});
  final WeeklyReview review;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final spent = review.totals.spent;
    final top = review.topCategories.where((c) => c.total > 0).toList();
    final rows = [
      for (final c in top)
        CategoryRow(category: c.category, total: c.total, share: c.share),
    ];
    final rest = spent - top.fold<int>(0, (s, c) => s + c.total);
    if (rest > 0 && spent > 0) {
      rows.add(
        CategoryRow(
          category: null,
          total: rest,
          share: (rest * 100 / spent).round(),
        ),
      );
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Where it went'),
        Slab(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.m + 2,
            vertical: AppSpace.s,
          ),
          child: CategoryBars(rows: rows, hidden: hidden),
        ),
      ],
    );
  }
}

/// The places most money went to, with how many payments each took.
class TopMerchants extends StatelessWidget {
  const TopMerchants({
    super.key,
    required this.merchants,
    required this.hidden,
  });
  final List<WeekMerchant> merchants;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Top places'),
        Slab(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.m + 2,
            vertical: AppSpace.s,
          ),
          child: Column(
            children: [
              for (final (i, m) in merchants.take(5).indexed)
                Semantics(
                  container: true,
                  label:
                      '${m.merchant}, ${m.count} ${m.count == 1 ? 'payment' : 'payments'}, ${hidden ? 'hidden' : spokenPaise(m.total)}',
                  excludeSemantics: true,
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: AppSpace.s + 2)
                        .copyWith(top: i == 0 ? AppSpace.s : null),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                m.merchant,
                                style: t.titleSmall,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                '${m.count} ${m.count == 1 ? 'payment' : 'payments'}',
                                style: t.bodySmall?.copyWith(color: c.ink2),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpace.s),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 130),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text(
                              _money(m.total, hidden),
                              style: moneyStyle(context, size: 16),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

final _bigDay = DateFormat('EEE d MMM');

/// The single largest expense of the week.
class BiggestCard extends StatelessWidget {
  const BiggestCard({super.key, required this.expense, required this.hidden});
  final BiggestExpense expense;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final name = (expense.description ?? '').trim().isEmpty
        ? categoryLabel(expense.category)
        : expense.description!.trim();
    final day = _bigDay.format(expense.date);
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name,
          style: t.titleSmall,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        Text(
          '${categoryLabel(expense.category)}, $day',
          style: t.bodySmall?.copyWith(color: c.ink2),
        ),
      ],
    );
    final amount = Text(
      _money(expense.amount, hidden),
      style: moneyStyle(context, size: 18),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Biggest expense'),
        Slab(
          padding: const EdgeInsets.all(AppSpace.m + 2),
          semanticLabel:
              'Biggest expense, $name, ${categoryLabel(expense.category)}, $day, ${hidden ? 'hidden' : spokenPaise(expense.amount)}',
          child: big
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CategoryTile(
                          category: expense.category,
                          size: AppSizes.tile,
                        ),
                        const SizedBox(width: AppSpace.m),
                        Expanded(child: info),
                      ],
                    ),
                    const SizedBox(height: AppSpace.s),
                    Align(alignment: Alignment.centerRight, child: amount),
                  ],
                )
              : Row(
                  children: [
                    CategoryTile(
                      category: expense.category,
                      size: AppSizes.tile,
                    ),
                    const SizedBox(width: AppSpace.m),
                    Expanded(child: info),
                    const SizedBox(width: AppSpace.s),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 130),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: amount,
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// How the month's budgets stand, in a sentence and the three closest to
/// their limit. Month to date, so it can include spending after this week.
class BudgetsCard extends StatelessWidget {
  const BudgetsCard({super.key, required this.budgets, required this.hidden});
  final WeekBudgets budgets;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final b = budgets;
    final headline = b.over > 0
        ? '${b.over} ${b.over == 1 ? 'budget is' : 'budgets are'} over'
        : (b.near > 0
              ? '${b.near} ${b.near == 1 ? 'budget is' : 'budgets are'} close to the limit'
              : 'All ${b.total} on track');
    final tone = b.over > 0 ? c.expense : (b.near > 0 ? c.amber : c.income);
    final items = [...b.items]..sort((x, y) => y.percent.compareTo(x.percent));
    final asOf = DateFormat('d MMM').format(b.asOf);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Budgets'),
        Slab(
          tint: tone,
          padding: const EdgeInsets.all(AppSpace.m + 2),
          child: SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(headline, style: t.titleSmall),
                Text(
                  'This month so far, as of $asOf',
                  style: t.bodySmall?.copyWith(color: c.ink2),
                ),
                const SizedBox(height: AppSpace.m),
                for (final (i, it) in items.take(3).indexed) ...[
                  if (i > 0) const SizedBox(height: AppSpace.m),
                  Semantics(
                    container: true,
                    label:
                        '${categoryLabel(it.category)}, ${it.percent} percent used, ${hidden ? 'hidden' : '${spokenPaise(it.spent)} of ${spokenPaise(it.limit)}'}',
                    excludeSemantics: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                categoryLabel(it.category),
                                style: t.bodyMedium,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(
                              '${it.percent}%',
                              style: t.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpace.xs + 2),
                        GlowBar(
                          value: it.limit <= 0 ? 0 : it.spent / it.limit,
                          color: it.percent >= 100
                              ? c.expense
                              : (it.percent >= 80 ? c.amber : c.income),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// How many finished days stayed inside the daily spend limit.
class LimitCard extends StatelessWidget {
  const LimitCard({super.key, required this.limit, required this.hidden});
  final WeekSpendLimit limit;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final l = limit;
    final all = l.daysOver == 0;
    final tone = all
        ? c.income
        : (l.daysOver * 2 > l.daysTracked ? c.expense : c.amber);
    final amount = l.dailyAmount == null
        ? null
        : _money(l.dailyAmount!, hidden);
    final headline = all
        ? 'Inside your daily limit every day'
        : 'Inside your daily limit on ${l.daysWithin} of ${l.daysTracked} days';
    final sub = [
      if (amount != null) 'Limit $amount a day',
      if (!all) '${l.daysOver} ${l.daysOver == 1 ? 'day' : 'days'} over',
    ].join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Daily limit'),
        Slab(
          tint: tone,
          padding: const EdgeInsets.all(AppSpace.m + 2),
          semanticLabel: '$headline${sub.isEmpty ? '' : '. $sub'}',
          child: SizedBox(
            width: double.infinity,
            child: Row(
              children: [
                ProgressRing(
                  value: l.daysTracked == 0 ? 0 : l.daysWithin / l.daysTracked,
                  color: tone,
                  size: 56,
                  stroke: 6,
                  child: Text(
                    '${l.daysWithin}/${l.daysTracked}',
                    style: t.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: c.ink,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(headline, style: t.titleSmall),
                      if (sub.isNotEmpty)
                        Text(sub, style: t.bodySmall?.copyWith(color: c.ink2)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// What waits in Review: a button when there is something, a calm line when not.
class ReviewQueueRow extends StatelessWidget {
  const ReviewQueueRow({super.key, required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    if (count <= 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
        child: Row(
          children: [
            Icon(LucideIcons.circleCheck, size: 18, color: c.income),
            const SizedBox(width: AppSpace.s),
            Expanded(
              child: Text('Nothing is waiting in Review.', style: t.bodyMedium),
            ),
          ],
        ),
      );
    }
    final title = '$count to review';
    const sub = 'Confirm or fix captured payments';
    return Slab(
      tint: c.amber,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.m + 2,
        vertical: AppSpace.m,
      ),
      onTap: () => context.push('/review'),
      semanticLabel: '$title. $sub. Opens Review',
      child: Row(
        children: [
          Icon(LucideIcons.inbox, size: 22, color: c.amber),
          const SizedBox(width: AppSpace.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.titleSmall),
                Text(sub, style: t.bodySmall),
              ],
            ),
          ),
          Icon(LucideIcons.chevronRight, size: 18, color: c.ink3),
        ],
      ),
    );
  }
}

/// A quiet row that says whether the weekly nudge is on and opens its settings.
class NudgeStrip extends StatelessWidget {
  const NudgeStrip({super.key, required this.settings, required this.onTap});
  final WeeklySettings settings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final on = settings.enabled;
    final title = on ? 'Weekly nudge on' : 'Weekly nudge off';
    final sub = on
        ? 'Sent on ${reviewDayName(settings.day)}s'
        : 'Turn on to get this review each week';
    return Slab(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.m + 2,
        vertical: AppSpace.m,
      ),
      onTap: onTap,
      semanticLabel: '$title. $sub. Opens settings',
      child: Row(
        children: [
          Icon(
            on ? LucideIcons.bellRing : LucideIcons.bellOff,
            size: 22,
            color: on ? c.amber : c.ink3,
          ),
          const SizedBox(width: AppSpace.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.titleSmall),
                Text(sub, style: t.bodySmall),
              ],
            ),
          ),
          Icon(LucideIcons.chevronRight, size: 18, color: c.ink3),
        ],
      ),
    );
  }
}

/// Loading placeholder shaped like the hero, the strip and a couple of cards.
class WeeklySkeleton extends StatelessWidget {
  const WeeklySkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Slab(
          radius: AppRadii.xl,
          padding: EdgeInsets.all(AppSpace.l - 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 110, child: Skeleton(height: 14, radius: 7)),
              SizedBox(height: AppSpace.m),
              SizedBox(width: 200, child: Skeleton(height: 36, radius: 10)),
              SizedBox(height: AppSpace.m),
              SizedBox(width: 240, child: Skeleton(height: 12, radius: 6)),
            ],
          ),
        ),
        SizedBox(height: AppSpace.m),
        Skeleton(height: 220, radius: AppRadii.lg),
        SizedBox(height: AppSpace.m),
        Skeleton(height: 150, radius: AppRadii.lg),
        SizedBox(height: AppSpace.m),
        Skeleton(height: 90, radius: AppRadii.lg),
      ],
    );
  }
}

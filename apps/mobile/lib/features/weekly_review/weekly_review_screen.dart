import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/models.dart' show Category;
import '../../core/api/weekly_review_api.dart';
import '../../core/categories.dart';
import '../../core/category_style.dart';
import '../../core/money.dart';
import '../../core/money_display.dart';
import '../../core/plan_text.dart' show weeklySplitText;
import '../../core/providers.dart';
import '../../core/weekly_review.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/reserved_slot.dart';
import '../../shared/scale.dart';
import '../../shared/async_view.dart';
import '../../shared/skeleton.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/section_widgets.dart';
import '../../shared/widgets/states.dart';
import '../../shared/widgets/tiles.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../core/dates.dart';
import '../../core/currencies.dart' show settingsProvider;
import '../settings/preference_rows.dart' show spendLimitRow;

/// "3 Nov \u2013 9 Nov" for a week's first and last day.
String weekRangeLabel(String from, String to, {DateTime? now}) {
  final f = DateTime.tryParse(from);
  final t = DateTime.tryParse(to);
  if (f == null || t == null) return '$from to $to';
  return dayRangeText(f, t, now: now);
}

/// The first day of the week before or after the week starting [from] ([weeks] is -1 or 1), as YYYY-MM-DD.
String shiftWeek(String from, int weeks) {
  final f = DateTime.parse(from);
  final n = DateTime.utc(f.year, f.month, f.day + 7 * weeks);
  return '${n.year.toString().padLeft(4, '0')}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
}

/// How this week's spending compares with the week before, in words. While the week is running the comparison is
/// "so far".
String weekChangeText(WeeklyReview r, {required String Function(int) money}) {
  final diff = r.spent - r.previousSpent;
  final soFar = r.running ? ' so far' : '';
  if (diff == 0) return 'Same as the week before$soFar';
  return diff < 0
      ? '${money(-diff)} less than the week before$soFar'
      : '${money(diff)} more than the week before$soFar';
}

/// A week at a glance (`GET /api/insights/weekly`): what was spent against the week before, what came in, the
/// categories that took the most, the biggest payments, days over the daily limit and budgets close to the limit.
/// Pushed from Overview; the arrows move one week back or forward (never past the current week).
class WeeklyReviewScreen extends ConsumerStatefulWidget {
  const WeeklyReviewScreen({super.key, this.initialWeek});

  /// A day in the week to open at (a recap notification's week); null opens the current week.
  final String? initialWeek;

  @override
  ConsumerState<WeeklyReviewScreen> createState() => _WeeklyReviewScreenState();
}

class _WeeklyReviewScreenState extends ConsumerState<WeeklyReviewScreen> {
  /// A day in the shown week; null is the current week.
  late String? _week = widget.initialWeek;

  void _go(String? from) => setState(() => _week = from);

  Future<void> _refresh() async {
    ref.invalidate(weeklyReviewProvider(_week));
    try {
      await ref.read(weeklyReviewProvider(_week).future);
    } catch (_) {
      // The error state shows it.
    }
  }

  /// The shown week moved by [weeks] (-1 or 1) from [from], a day in it. Forward never passes the current week:
  /// a day on or after today means "this week" (null).
  void _step(String from, int weeks) {
    final next = shiftWeek(from, weeks);
    _go(weeks > 0 && next.compareTo(_today()) >= 0 ? null : next);
  }

  /// Today in the settings time zone.
  String _today() => ref.read(todayProvider);

  @override
  Widget build(BuildContext context) {
    final review = ref.watch(weeklyReviewProvider(_week));
    final hidden = ref.watch(balanceHiddenProvider);
    final categories =
        ref.watch(categoriesProvider).value ?? const <Category>[];
    final r = review.value;
    // While a week loads or fails the arrows still work, from the day asked for (today for this week).
    final at = r?.from ?? _week ?? _today();
    final running = r?.running ?? _week == null;
    return DetailScaffold(
      title: 'Weekly recap',
      onRefresh: _refresh,
      children: [
        _WeekBar(
          key: const Key('weekBar'),
          label: r != null
              ? weekRangeLabel(r.from, r.to, now: zonedNowOf(context))
              : (_week == null ? 'This week' : 'Week of ${shortDay(DateTime.parse(_week!), now: zonedNowOf(context))}'),
          onPrevious: () => _step(at, -1),
          onNext: running ? null : () => _step(at, 1),
        ),
        const SizedBox(height: AppSpace.m),
        AsyncView<WeeklyReview>(
          value: review,
          subject: 'this week',
          loading: const _Loading(),
          keepPrevious: true, // the week arrows: the old week dimmed, no skeleton
          onRetry: () => ref.invalidate(weeklyReviewProvider(_week)),
          data: (value) => _Body(
            review: value,
            hidden: hidden,
            categories: categories,
            onEarlier: () => _step(value.from, -1),
          ),
        ),
        // A section gap (32); the row names itself, so no label repeats it (R27).
        const SizedBox(height: AppSpace.xl),
        // The settings arrive on their own: the section holds its height from the first frame.
        ReservedSlot(
          key: const Key('weeklyLimitSlot'),
          placeholder: const GroupedSection(
            children: [SkeletonListRow(card: false, subtitle: false)],
          ),
          child: switch (ref.watch(settingsProvider).value) {
            final settings? => GroupedSection(
              children: [
                spendLimitRow(
                  context,
                  ref,
                  rowKey: const Key('weeklyLimit'),
                  icon: LucideIcons.calendarRange,
                  title: 'Weekly limit',
                  hint: 'What you aim to spend in a week',
                  key: 'weeklyLimit',
                  current: settings.weeklyLimit,
                  done: 'Weekly limit',
                ),
              ],
            ),
            null => null,
          },
        ),
      ],
    );
  }
}

class _WeekBar extends StatelessWidget {
  const _WeekBar({
    super.key,
    required this.label,
    required this.onPrevious,
    required this.onNext,
  });
  final String? label;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Row(
      children: [
        RoundIconButton(
          icon: LucideIcons.chevronLeft,
          tooltip: 'Previous week',
          onPressed: onPrevious,
        ),
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Text(
              label ?? 'This week',
              style: t.titleSmall,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        RoundIconButton(
          icon: LucideIcons.chevronRight,
          tooltip: 'Next week',
          onPressed: onNext,
        ),
      ],
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const SkeletonRegion(
    label: 'Loading this week',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SkeletonHero(height: 168),
        SizedBox(height: AppSpace.l),
        SkeletonListRow(count: 3, trailing: false),
        SizedBox(height: AppSpace.l),
        SkeletonListRow(count: 3),
      ],
    ),
  );
}

class _Body extends StatelessWidget {
  const _Body({
    required this.review,
    required this.hidden,
    required this.categories,
    required this.onEarlier,
  });
  final WeeklyReview review;
  final bool hidden;
  final List<Category> categories;

  /// Goes one week back (the empty state's way out).
  final VoidCallback onEarlier;

  String _money(int p) => hidden ? hiddenMoney() : formatWhole(p);

  String _name(String? id) {
    final c = categoryById(categories, id);
    return c == null ? (id == null ? 'No category' : 'Other') : c.name;
  }

  CategoryStyle _style(String? id) =>
      categoryStyleOf(categoryById(categories, id));

  @override
  Widget build(BuildContext context) {
    final r = review;
    if (r.isEmpty) {
      return Card(
        child: EmptyState(
          icon: LucideIcons.calendarDays,
          title: r.running ? 'Nothing this week yet' : 'Nothing this week',
          message: r.running
              ? 'Payments you add or capture show up here.'
              : 'No spending or money received in this week.',
          // A past week with nothing in it: the way out is the week before it (states.md, "Nothing in this period").
          action: r.running
              ? null
              : OutlinedButton(onPressed: onEarlier, child: const Text('Go to the week before')),
        ),
      );
    }
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final total = r.topCategories.fold<int>(0, (a, b) => a + b.spent);
    final days = r.daysOverLimit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Entrance(
          child: _Hero(review: r, hidden: hidden, money: _money),
        ),
        // ADR 0036: one line from the money plan while the split is on.
        if (r.split case final s?) ...[
          const SizedBox(height: AppSpace.m),
          Semantics(
            key: const Key('weeklySplit'),
            label: hidden ? 'Needs and wants this week, amounts hidden' : null,
            excludeSemantics: hidden,
            child: Text(
              weeklySplitText(
                needs: s.needs,
                wants: s.wants,
                wantsShare: s.wantsShare,
                wantsPlan: s.wantsPlan,
                hidden: hidden,
              ),
              style: t.bodyMedium?.copyWith(color: c.ink2),
            ),
          ),
        ],
        if (r.topCategories.isNotEmpty) ...[
          const SectionHeader('Top categories'),
          Entrance(
            index: 1,
            child: Slab(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < r.topCategories.length; i++) ...[
                    if (i > 0) const SizedBox(height: AppSpace.m),
                    _CategoryRow(
                      name: _name(r.topCategories[i].categoryId),
                      style: _style(r.topCategories[i].categoryId),
                      spent: r.topCategories[i].spent,
                      share: total <= 0 ? 0 : r.topCategories[i].spent / total,
                      hidden: hidden,
                      money: _money,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
        if (r.biggest.isNotEmpty) ...[
          const SectionHeader('Biggest payments'),
          Entrance(
            index: 2,
            child: GroupedSection(
              children: [
                for (final p in r.biggest)
                  ListRow(
                    leading: CategoryTile(
                      category: _name(p.categoryId),
                      icon: _style(p.categoryId).icon,
                      color: _style(p.categoryId).color,
                      size: RowIcon.size,
                    ),
                    title: p.payee.isEmpty ? _name(p.categoryId) : p.payee,
                    subtitle: _paymentSubtitle(p, zonedNowOf(context)),
                    value: _money(p.amount),
                  ),
              ],
            ),
          ),
        ],
        if (days != null) ...[
          const SectionHeader('Daily limit'),
          Entrance(
            index: 3,
            child: Slab(
              child: Row(
                children: [
                  if (days > 0) ...[
                    Text('$days', style: moneyFor(context, MoneySize.medium)),
                    const SizedBox(width: AppSpace.s),
                  ],
                  Expanded(
                    child: Text(
                      days == 0
                          ? 'No day went over it.'
                          : (days == 1 ? 'day over it' : 'days over it'),
                      style: t.bodyLarge,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        if (r.budgetsNearLimit.isNotEmpty) ...[
          const SectionHeader('Budgets close to the limit'),
          Entrance(
            index: 4,
            child: Slab(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < r.budgetsNearLimit.length; i++) ...[
                    if (i > 0) const SizedBox(height: AppSpace.m),
                    _BudgetRow(
                      name: _name(r.budgetsNearLimit[i].categoryId),
                      budget: r.budgetsNearLimit[i],
                      hidden: hidden,
                      money: _money,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  String? _paymentSubtitle(WeeklyPayment p, DateTime now) {
    final d = DateTime.tryParse(p.localDate);
    final day = d == null ? null : shortDay(d, now: now, weekday: true);
    final cat = p.payee.isEmpty ? null : _name(p.categoryId);
    final parts = [?day, ?cat];
    return parts.isEmpty ? null : parts.join(' · ');
  }
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.review,
    required this.hidden,
    required this.money,
  });
  final WeeklyReview review;
  final bool hidden;
  final String Function(int) money;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final r = review;
    final label = r.running ? 'Spent so far this week' : 'Spent in the week';
    final diff = r.spent - r.previousSpent;
    return Slab(
      radius: AppRadii.xl,
      padding: const EdgeInsets.fromLTRB(AppSpace.l, AppSpace.l, AppSpace.l, AppSpace.gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: t.bodyMedium),
          const SizedBox(height: AppSpace.xs),
          Semantics(
            label: hidden ? '$label hidden' : '$label, ${spokenWhole(r.spent)}',
            excludeSemantics: true,
            child: HeroFigure(
              text: money(r.spent),
              paise: hidden ? null : r.spent,
              format: formatWhole,
              style: moneyFor(context, MoneySize.display, color: c.ink),
            ),
          ),
          const SizedBox(height: AppSpace.s),
          // Ink with a small arrow, like Home: green is money in and red is a limit passed, so "less" or "more" than last
          // week is only a comparison (audit H2).
          // The arrow sits beside the first line when the sentence wraps (top-aligned, centred on that line, as Home's).
          Builder(
            builder: (context) {
              final line = t.bodyMedium?.copyWith(color: c.ink);
              final size = scaledIconSize(context, 16);
              final lineHeight = MediaQuery.textScalerOf(context).scale(line?.fontSize ?? 14) * (line?.height ?? 1.3);
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.only(top: ((lineHeight - size) / 2).clamp(0.0, 24.0)),
                    child: Icon(
                      diff > 0 ? LucideIcons.trendingUp : (diff < 0 ? LucideIcons.trendingDown : LucideIcons.minus),
                      size: size,
                      color: c.ink2,
                    ),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  Expanded(child: Text(weekChangeText(r, money: money), style: line)),
                ],
              );
            },
          ),
          const SizedBox(height: AppSpace.m),
          Wrap(
            spacing: AppSpace.s,
            runSpacing: 2,
            children: [
              Text('Received', style: t.bodyMedium?.copyWith(color: c.ink2)),
              Text(money(r.income), style: t.titleSmall),
            ],
          ),
        ],
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.name,
    required this.style,
    required this.spent,
    required this.share,
    required this.hidden,
    required this.money,
  });
  final String name;
  final CategoryStyle style;
  final int spent;
  final double share;
  final bool hidden;
  final String Function(int) money;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final percent = (share * 100).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Builder(
          builder: (context) {
            final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
            final nameText = Text(name, style: t.bodyLarge, maxLines: large ? null : 2, overflow: large ? null : TextOverflow.ellipsis);
            // The share sits with the amount on the label line, so it ends where the other figures end.
            final figure = Text.rich(
              TextSpan(
                text: money(spent),
                children: [TextSpan(text: '  $percent%', style: t.bodySmall?.copyWith(color: c.ink2))],
              ),
              style: rowTitleStyle(context),
              textAlign: TextAlign.end,
            );
            return Row(
              crossAxisAlignment: large ? CrossAxisAlignment.start : CrossAxisAlignment.center,
              children: [
                CategoryTile(category: name, icon: style.icon, color: style.color, size: RowIcon.size),
                const SizedBox(width: AppSpace.m),
                // At large text the figure drops under the name, so a name never breaks mid-word.
                if (large)
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [nameText, figure]),
                  )
                else ...[
                  Expanded(child: nameText),
                  const SizedBox(width: AppSpace.s),
                  figure,
                ],
              ],
            );
          },
        ),
        const SizedBox(height: AppSpace.xs),
        GlowBar(
          value: share,
          color: style.color,
          height: 5,
          semanticLabel:
              '$name, ${hidden ? 'amount hidden' : spokenWhole(spent)}, $percent percent of the top categories',
        ),
      ],
    );
  }
}

class _BudgetRow extends StatelessWidget {
  const _BudgetRow({
    required this.name,
    required this.budget,
    required this.hidden,
    required this.money,
  });
  final String name;
  final WeeklyBudgetNear budget;
  final bool hidden;
  final String Function(int) money;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final b = budget;
    final left = shownLeft(b.limit, b.spent);
    final used = b.limit <= 0 ? 1.0 : b.spent / b.limit;
    final tone = b.over ? c.expense : c.amberText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: AppSpace.s,
          children: [
            Text(name, style: t.bodyMedium),
            Text(
              // Left and over come from the limit and spent as shown (`shownLeft`), so the row adds up.
              b.over
                  ? '${hidden ? hiddenMoney() : formatLimit(-left)} over'
                  : '${hidden ? hiddenMoney() : formatLimit(left)} left',
              style: t.titleSmall?.copyWith(color: tone),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.xs),
        GlowBar(
          value: used,
          color: tone,
          height: 6,
          semanticLabel: hidden
              ? '$name budget, amounts hidden'
              : '$name budget, ${spokenWhole(b.spent)} of ${spokenWhole(b.limit)}${b.over ? ', over' : ''}',
        ),
        const SizedBox(height: 2),
        Text(
          '${money(b.spent)} of ${money(b.limit)}',
          style: t.bodySmall?.copyWith(color: c.ink2),
        ),
      ],
    );
  }
}

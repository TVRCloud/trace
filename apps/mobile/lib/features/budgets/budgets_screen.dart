import 'dart:async';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/budgets_api.dart';
import '../../core/api/models.dart';
import '../../core/api/plan_api.dart';
import '../../core/categories.dart';
import '../../core/plan.dart';
import '../../core/plan_text.dart' show bucketOf;
import '../../core/budgets.dart';
import '../../core/category_style.dart';
import '../../core/money.dart';
import '../../core/money_display.dart';
import '../../core/providers.dart';
import '../../shared/haptics.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/motion.dart';
import '../../shared/scale.dart';
import '../../shared/premium.dart';
import '../../shared/top_bar.dart';
import '../../shared/async_view.dart';
import '../../shared/skeleton.dart';
import '../../shared/widgets/states.dart';
import '../../shared/widgets/tiles.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../shared/sized_skeleton.dart';
import 'bucket_header.dart';
import 'budget_look.dart';
import 'budget_ring.dart';
import 'budget_sheet.dart';
import 'month_swipe.dart';
import '../../core/dates.dart';
import '../../core/realtime/realtime_dispatcher.dart';

const _monthNames = [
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

/// Keys of the hero and the gap under it, the same on the skeleton and the loaded list
/// (`test/no_shift_money_test.dart`).
const budgetsHeroKey = Key('budgetsHero');
const budgetsHeroGapKey = Key('budgetsHeroGap');

String monthTitle(DateTime m) => '${_monthNames[m.month - 1]} ${m.year}';

/// Monthly budgets by category. The month is the hero: a ring of how much of
/// the plan is used with the money left counting up in the middle, then one
/// slab per budget, worst first. Swipe sideways to change month.
class BudgetsScreen extends ConsumerStatefulWidget {
  const BudgetsScreen({super.key});

  @override
  ConsumerState<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends ConsumerState<BudgetsScreen> {
  final _swipe = GlobalKey<MonthSwipeState>();

  /// The month the budgets on screen belong to: while the next month loads the old list stays (dimmed) and must keep
  /// drawing its own month (days left in the month, the title), or its hero changes height under the person's eyes.
  DateTime? _valueMonth;

  Future<void> _edit(
    DateTime month,
    List<Budget> budgets, [
    Budget? budget,
  ]) async {
    Haptics.select();
    // The sheet refreshes everything a budget change shows (`afterWrite`) before it closes.
    await showBudgetSheet(
      context,
      month: month,
      budget: budget,
      taken: {for (final b in budgets) b.category.toLowerCase()},
    );
  }

  @override
  Widget build(BuildContext context) {
    final month = ref.watch(budgetsMonthProvider);
    final async = ref.watch(budgetsProvider(month));
    final budgets = async.value ?? const <Budget>[];
    if (async.hasValue) _valueMonth = month;
    final dataMonth = async.hasValue ? month : (_valueMonth ?? month);
    final hidden = ref.watch(balanceHiddenProvider);
    // With the split on (ADR 0036) the list groups by bucket; with it off, one worst-first list.
    final planAsync = ref.watch(planProvider(month));
    final plan = planAsync.value;
    final splitPlan = plan?.split != null ? plan : null;
    // Null until categories load (or when they fail): the list stays flat, never a false "Not sorted".
    final catsAsync = ref.watch(categoriesProvider);
    final cats = catsAsync.value;
    // The grouping (headers between the budgets) depends on the plan and the categories, so the list waits until both
    // have settled (a value or a failure), and shows once, grouped or flat, instead of regrouping when they land.
    final settled = (planAsync.hasValue || !planAsync.isLoading) && (catsAsync.hasValue || !catsAsync.isLoading);
    final shown = async.hasValue && !settled ? AsyncLoading<List<Budget>>() : async;

    return DetailScaffold(
      title: 'Budgets',
      actions: [
        TopBarAction(
          tooltip: 'Add budget',
          label: 'Add',
          icon: LucideIcons.plus,
          onPressed: async.hasValue ? () => _edit(month, budgets) : null,
        ),
      ],
      onRefresh: () async {
        await ref.read(realtimeDispatcherProvider).afterWrite(const [Resource.budgets]);
      },
      children: [
        _MonthBar(month: month, onGo: (d) => _swipe.currentState?.go(d)),
        // The 48 dp buttons fill the bar row: 12 (siblings) before the hero or the first section, in every branch (R3).
        const SizedBox(height: AppSpace.m),
        MonthSwipe(
          key: _swipe,
          onShift: ref.read(budgetsMonthProvider.notifier).shift,
          child: AsyncView<List<Budget>>(
            value: shown,
            // A month swipe is a new key: the old month stays, dimmed, until the new one is in.
            keepPrevious: true,
            subject: 'your budgets',
            loading: _Loading(month: month),
            onRetry: () => ref.invalidate(budgetsProvider),
            error: (error) => isOldServer(error)
                ? const EmptyState(
                    icon: LucideIcons.download,
                    title: 'Update the server',
                    message: 'This server is too old to show budgets here.',
                  )
                : ErrorState(
                    error: error,
                    subject: 'your budgets',
                    onRetry: () => ref.invalidate(budgetsProvider),
                  ),
            data: (value) => value.isEmpty
                ? _Empty(month: dataMonth, onAdd: () => _edit(month, value))
                : _Budgets(
                    key: ValueKey(dataMonth),
                    month: dataMonth,
                    budgets: value,
                    hidden: hidden,
                    plan: splitPlan,
                    categories: cats,
                    onTap: (b) => _edit(month, value, b),
                  ),
          ),
        ),
      ],
    );
  }
}

/// A slab's content is not stretched by the slab (it sits in a loose stack),
/// so rows that should span the card are given the full width here.
Widget _fill(Widget child) => SizedBox(width: double.infinity, child: child);

class _MonthBar extends ConsumerWidget {
  const _MonthBar({required this.month, required this.onGo});
  final DateTime month;
  final ValueChanged<int> onGo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    // As Plan's `PlanMonthBar`: round buttons, as Weekly recap (audit L2); Budgets also steps into future months.
    return Row(
      children: [
        RoundIconButton(icon: LucideIcons.chevronLeft, tooltip: 'Previous month', onPressed: () => onGo(-1)),
        Expanded(
          child: Semantics(
            header: true,
            liveRegion: true,
            child: AnimatedSwitcher(
              duration: Motion.of(context, Motion.base),
              switchInCurve: Motion.out,
              child: Text(monthTitle(month), key: ValueKey(month), textAlign: TextAlign.center, style: t.titleMedium),
            ),
          ),
        ),
        RoundIconButton(icon: LucideIcons.chevronRight, tooltip: 'Next month', onPressed: () => onGo(1)),
      ],
    );
  }
}

/// Loading shaped like the list: the hero slab (the 188 ring, the spent line and the pace line, centred) and two
/// budget slabs (token and name, bar, status line), in the real padding and gaps and at the text size.
class _Loading extends StatelessWidget {
  const _Loading({required this.month});
  final DateTime month;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    // The real hero and tile laid out invisibly from a typical month set the heights, so lines wrap as they will.
    final sample = Budget.fromJson({
      'id': 'sample',
      'categoryId': 'sample',
      'month': '${month.year}-${month.month.toString().padLeft(2, '0')}',
      'amount': 600000,
      'alertPercent': 80,
      'rollover': false,
      'active': true,
      'carried': 0,
      'limit': 600000,
      'spent': 390000,
    }, names: const {'sample': 'Groceries'});
    Widget centred(Widget w) => Center(child: w);
    Widget tile() => SizedSkeleton(
      sample: _BudgetTile(budget: sample, hidden: false, warn: false, onTap: () {}),
      skeleton: Slab(
      child: _fill(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const SkeletonBox(height: AppSizes.tile, circle: true),
                const SizedBox(width: AppSpace.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonText(style: t.titleSmall, widths: const [0.5]),
                      SkeletonText(style: t.bodySmall, widths: const [0.4]),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.m),
            const SkeletonBox(height: 8, radius: 4),
            const SizedBox(height: AppSpace.s + 2),
            SkeletonText(style: t.bodyMedium, widths: const [0.7]),
          ],
        ),
      ),
      ),
    );
    return SkeletonRegion(
      label: 'Loading budgets',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            key: budgetsHeroKey,
            child: SizedSkeleton(
              sample: _Hero(month: month, planned: 2100000, spent: 490000, hidden: false),
              skeleton: Slab(
                radius: AppRadii.xl,
                padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.l, AppSpace.gutter, AppSpace.l),
                child: _fill(
                  Column(
                    children: [
                      const SkeletonBox(height: _Hero._ring, circle: true),
                      const SizedBox(height: AppSpace.l),
                      centred(SizedBox(width: 200, child: SkeletonText(style: t.bodyMedium, widths: const [1]))),
                      const SizedBox(height: AppSpace.xs),
                      centred(SizedBox(width: 160, child: SkeletonText(style: t.bodySmall, widths: const [1]))),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(key: budgetsHeroGapKey, height: AppSpace.m),
          tile(),
          const SizedBox(height: AppSpace.m),
          tile(),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.month, required this.onAdd});
  final DateTime month;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Slab(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.l,
        AppSpace.xl,
        AppSpace.l,
        AppSpace.l,
      ),
      child: _fill(
        Column(
          children: [
            ProgressRing(
              value: 0,
              color: c.primary,
              size: 112,
              stroke: 10,
              child: Icon(LucideIcons.chartPie, size: 36, color: c.ink3),
            ),
            const SizedBox(height: AppSpace.l),
            Text(
              'No budgets for ${monthTitle(month)}',
              style: t.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpace.xs),
            Text(
              'Set a limit for a category and see how much is left as you spend.',
              style: t.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpace.l),
            FilledButton(onPressed: onAdd, child: const Text('Add a budget')),
          ],
        ),
      ),
    );
  }
}

class _Budgets extends StatelessWidget {
  const _Budgets({
    super.key,
    required this.month,
    required this.budgets,
    required this.hidden,
    required this.plan,
    required this.categories,
    required this.onTap,
  });
  final DateTime month;
  final List<Budget> budgets;
  final bool hidden;

  /// The month's plan when the split is on: the list groups by bucket. Null: one list.
  final MoneyPlan? plan;
  final List<Category>? categories;
  final ValueChanged<Budget> onTap;

  @override
  Widget build(BuildContext context) {
    final active = budgets.where((b) => b.active).toList();
    final planned = active.fold<int>(0, (s, b) => s + b.limit);
    final spent = active.fold<int>(0, (s, b) => s + b.spent);
    final sorted = [...budgets]
      ..sort((a, b) {
        if (a.active != b.active) return a.active ? -1 : 1;
        return b.percent.compareTo(a.percent);
      });
    // Groups in display order: one unnamed group without the split, else Needs, Wants, Savings, Not sorted.
    final cats = categories;
    final grouped = plan != null && cats != null;
    final groups = !grouped
        ? [(bucket: null as Bucket?, budgets: sorted)]
        : [
            for (final b in <Bucket?>[...Bucket.values, null])
              (
                bucket: b,
                budgets: sorted.where((x) => bucketOf(categoryById(cats, x.categoryId)) == b).toList(),
              ),
          ].where((g) => g.budgets.isNotEmpty).toList();
    final firstOver = groups.expand((g) => g.budgets).toList().indexWhere((b) => b.level == BudgetLevel.over);
    var i = 0;
    var n = 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (active.isNotEmpty) ...[
          staggered(
            i++,
            KeyedSubtree(key: budgetsHeroKey, child: _Hero(month: month, planned: planned, spent: spent, hidden: hidden)),
          ),
          const SizedBox(key: budgetsHeroGapKey, height: AppSpace.m),
        ],
        for (final g in groups) ...[
          if (grouped) ...[
            BucketHeader(
              // 32 like any section: under the hero the 12 gap above already counts; with no hero the bar's 12 is the gap.
              top: n > 0 ? AppSpace.xl : (active.isNotEmpty ? AppSpace.xl - AppSpace.m : 0),
              bucket: g.bucket,
              limitsInBucket: g.budgets.where((b) => b.active).fold<int>(0, (s, b) => s + b.limit),
              count: g.budgets.length,
              plan: plan!,
              hidden: hidden,
            ),
          ],
          for (final (k, b) in g.budgets.indexed) ...[
            if (!grouped ? n > 0 : k > 0) const SizedBox(height: AppSpace.m),
            staggered(
              i++,
              _BudgetTile(
                budget: b,
                hidden: hidden,
                warn: n++ == firstOver,
                onTap: () => onTap(b),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.month,
    required this.planned,
    required this.spent,
    required this.hidden,
  });
  final DateTime month;
  final int planned;
  final int spent;
  final bool hidden;

  static const _ring = 188.0;
  static const _stroke = 14.0;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final rawLeft = planned - spent;
    // What the lines show: left = the planned figure shown minus the spent figure shown (`shownLeft`).
    final left = shownLeft(planned, spent);
    final level = monthLevel(planned, spent);
    final color = budgetColor(context, level);
    String money(int p) => hidden ? '••••' : formatWhole(p);
    final days = daysLeftIn(month, zonedNowOf(context));
    final pace = rawLeft > 0 && days != null
        ? 'About ${money(rawLeft ~/ days)} a day for ${days == 1 ? 'the last day' : '$days more days'}'
        : null;
    final label = left >= 0 ? 'Left this month' : 'Over this month';
    final figure = moneyFor(context, MoneySize.display,
      color: left >= 0 ? c.ink : c.expense,
    );
    return Slab(
      radius: AppRadii.xl,
      padding: const EdgeInsets.fromLTRB(
        AppSpace.gutter,
        AppSpace.l,
        AppSpace.gutter,
        AppSpace.l,
      ),
      child: _fill(
        MergeSemantics(
          child: Column(
            children: [
              BudgetRing(
                value: planned <= 0 ? 0 : spent / planned,
                color: color,
                size: _ring,
                stroke: _stroke,
                child: SizedBox(
                  // Inside the ring with 12 dp to spare on each side (and an inscribed height), so text at 200% scales down
                  // instead of touching the stroke (R25).
                  width: _ring - 2 * _stroke - 2 * AppSpace.m,
                  height: 76,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        BlurSwitcher(
                          child: hidden
                              ? Text(
                                  '••••',
                                  key: const ValueKey('hidden'),
                                  style: figure,
                                )
                              : AnimatedMoney(
                                  key: const ValueKey('count'),
                                  paise: left.abs(),
                                  style: figure,
                                  format: countingWhole(left.abs()),
                                ),
                        ),
                        const SizedBox(height: 2),
                        Text(label, style: t.bodyMedium),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.l),
              Text(
                '${money(spent)} spent of ${money(planned)}',
                style: t.bodyMedium?.copyWith(color: c.ink),
                textAlign: TextAlign.center,
              ),
              if (pace != null) ...[
                const SizedBox(height: AppSpace.xs),
                Text(pace, style: t.bodySmall, textAlign: TextAlign.center),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _BudgetTile extends StatelessWidget {
  const _BudgetTile({
    required this.budget,
    required this.hidden,
    required this.warn,
    required this.onTap,
  });
  final Budget budget;
  final bool hidden;

  /// The first over-limit budget on the screen buzzes once as it pulses.
  final bool warn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    String money(int p) => hidden ? '••••' : formatWhole(p);
    // The left or over figure is built from the shown limit and spent, so the line adds up on screen.
    String shown(int p) => hidden ? '••••' : formatLimit(p);
    final b = budget;
    final left = shownLeft(b.limit, b.spent);
    final over = b.level == BudgetLevel.over;
    final name = categoryLabel(b.category);
    final color = budgetColor(context, b.level);
    final (statusIcon, status) = switch (b.level) {
      BudgetLevel.ok => (
        LucideIcons.circleCheck,
        '${b.percentLabel} used',
      ),
      BudgetLevel.near => (LucideIcons.triangleAlert, '${b.percentLabel} used'),
      BudgetLevel.over => (LucideIcons.circleAlert, '${b.percentLabel} used'),
      BudgetLevel.paused => (LucideIcons.circlePause, 'Paused'),
    };
    final summary =
        '$name, ${money(b.spent)} spent of ${money(b.limit)}, '
        '${over ? 'over by ${shown(-left)}' : '${shown(left)} left'}'
        '${b.active ? '' : ', paused'}';
    return _OverPulse(
      active: over,
      warn: warn,
      child: Opacity(
        opacity: b.active ? 1 : 0.7,
        child: Slab(
          onTap: onTap,
          semanticLabel: summary,
          child: _fill(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CategoryTile(category: b.category),
                    const SizedBox(width: AppSpace.m),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: t.titleSmall,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            '${money(b.spent)} of ${money(b.limit)}',
                            style: t.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.m),
                GlowBar(
                  value: b.limit <= 0 ? 0 : b.spent / b.limit,
                  color: color,
                  marks: b.active && b.alertPercent < 100
                      ? [b.alertPercent / 100]
                      : const [],
                ),
                const SizedBox(height: AppSpace.s + 2),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpace.m,
                  runSpacing: 2,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          statusIcon,
                          size: scaledIconSize(context, 14),
                          // Amber text-grade for the warning glyph (3:1 on the slab), ink for "fine", never green.
                          color: switch (b.level) {
                            BudgetLevel.paused => c.ink2,
                            BudgetLevel.near => c.amberText,
                            _ => color,
                          },
                        ),
                        const SizedBox(width: 5),
                        Text(status, style: t.bodySmall),
                      ],
                    ),
                    Text(
                      over
                          ? 'Over by ${shown(-left)}'
                          : '${shown(left)} left',
                      style: t.bodyMedium?.copyWith(
                        color: over ? c.expense : c.ink,
                        fontWeight: FontWeight.w500,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One breath when an over-limit tile lands: it swells a hair, a beat after it
/// arrives (no glow, no wash: the bar and "Over by" carry the state). [warn] adds
/// the buzz, on the same frame the swell peaks. Skipped under "remove animations".
class _OverPulse extends StatefulWidget {
  const _OverPulse({
    required this.active,
    required this.warn,
    required this.child,
  });
  final bool active;
  final bool warn;
  final Widget child;

  @override
  State<_OverPulse> createState() => _OverPulseState();
}

class _OverPulseState extends State<_OverPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  bool _buzzed = false;
  bool _started = false;

  // Starts when the tile first shows over its limit, including a live update
  // that pushes it over while the screen is open.
  void _start() {
    if (_started || !widget.active) return;
    _started = true;
    _buzzed = false;
    if (!Motion.reduced(context)) _c.forward(from: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _start();
  }

  @override
  void didUpdateWidget(_OverPulse old) {
    super.didUpdateWidget(old);
    if (!widget.active) _started = false;
    _start();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) {
        // The breath lives between 40% and 85% of the run.
        final p = ((_c.value - 0.4) / 0.45).clamp(0.0, 1.0);
        final k = math.sin(p * math.pi);
        if (widget.warn && !_buzzed && p >= 0.5) {
          _buzzed = true;

          Haptics.warn();
        }
        return Transform.scale(
          scale: 1 + 0.016 * k,
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

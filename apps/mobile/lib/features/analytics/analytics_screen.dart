import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/analytics.dart';
import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/category_style.dart' show categoryLabel;
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'category_bars.dart';
import 'spend_chart.dart';

/// A slab's content is not stretched by the slab (it sits in a loose stack),
/// so rows that should span the card are given the full width here.
Widget _fill(Widget child) => SizedBox(width: double.infinity, child: child);

/// The text on a range's pill: the months by name ("Oct", "Sep") so a pill says
/// exactly what it shows, and "3 months" and "Year" for the longer windows.
/// Short enough that four pills fit a 360dp phone at normal text size.
String rangeLabel(AnalyticsRange r, DateTime now) {
  final plan = planFor(r, now);
  return switch (r) {
    AnalyticsRange.thisMonth ||
    AnalyticsRange.lastMonth => DateFormat('MMM').format(DateTime(plan.anchor.year, plan.anchor.month)),
    _ => r.label,
  };
}

/// Plan > Analytics: where the money went. A range switch, then one loud
/// number (what was spent and how that compares), the spend over time as bars
/// you can read with a finger, the categories ranked, the merchants, and a few
/// plain sentences.
class AnalyticsScreen extends ConsumerWidget {
  const AnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final range = ref.watch(analyticsRangeProvider);
    final async = ref.watch(analyticsProvider(range));
    final hidden = ref.watch(balanceHiddenProvider);

    return DetailScaffold(
      title: 'Analytics',
      onRefresh: () async {
        ref.invalidate(analyticsProvider);
        ref.invalidate(merchantsProvider);
        await ref.read(analyticsProvider(range).future).then<void>((_) {}).catchError((_) {});
      },
      children: [
        SegmentedPills<AnalyticsRange>(
          values: AnalyticsRange.values,
          labelOf: (r) => rangeLabel(r, ref.watch(analyticsNowProvider)),
          selected: range,
          onChanged: ref.read(analyticsRangeProvider.notifier).pick,
        ),
        const SizedBox(height: AppSpace.m),
        AnimatedSize(
          duration: Motion.of(context, Motion.base),
          curve: Motion.settle,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: Motion.of(context, Motion.base),
            switchInCurve: Motion.out,
            switchOutCurve: Curves.easeIn,
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topCenter,
              children: [
                ...previous.map((w) => Positioned(left: 0, right: 0, top: 0, child: w)),
                ?current,
              ],
            ),
            child: KeyedSubtree(
              key: ValueKey((range, async.hasValue, async.hasError)),
              child: switch (async) {
                AsyncData(:final value) when value.isEmpty => _Empty(period: value.period),
                AsyncData(:final value) => _Body(data: value, hidden: hidden),
                AsyncError(:final error) when isOldServer(error) => const EmptyState(
                  icon: Icons.system_update_alt_rounded,
                  title: 'Update the server',
                  message: 'This server is too old to show analytics here.',
                ),
                AsyncError(:final error) => ErrorState(
                  message: error is ApiException ? error.userMessage : 'Something went wrong.',
                  onRetry: () => ref.invalidate(analyticsProvider),
                ),
                _ => const _Loading(),
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.period});
  final String period;

  @override
  Widget build(BuildContext context) => EmptyState(
    icon: LucideIcons.chartLine,
    title: 'Nothing in $period',
    message: 'Spending you add or that is captured from bank messages shows up here.',
  );
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Skeleton(height: 168, radius: AppRadii.xl),
      SizedBox(height: AppSpace.l),
      Skeleton(height: 250, radius: AppRadii.lg),
      SizedBox(height: AppSpace.l),
      Skeleton(height: 240, radius: AppRadii.lg),
    ],
  );
}

class _Body extends StatelessWidget {
  const _Body({required this.data, required this.hidden});
  final AnalyticsData data;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    Widget header(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.xs, AppSpace.l, AppSpace.xs, AppSpace.s),
      child: Semantics(
        header: true,
        child: Text(title, style: t.titleMedium?.copyWith(color: c.ink2)),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        staggered(0, _Hero(data: data, hidden: hidden)),
        header(data.range.isMonthly ? 'Day by day' : 'Month by month'),
        staggered(1, _ChartCard(data: data, hidden: hidden)),
        header('By category'),
        staggered(2, _CategoryCard(data: data, hidden: hidden)),
        header('Top merchants'),
        staggered(3, _Merchants(range: data.range, hidden: hidden)),
        header('In short'),
        staggered(4, _Summary(data: data, hidden: hidden)),
        const SizedBox(height: AppSpace.l),
      ],
    );
  }
}

String _money(int paise, bool hidden) => hidden ? '••••' : formatRupees(paise);

/// What was spent, the one loud thing, and how it compares.
class _Hero extends StatelessWidget {
  const _Hero({required this.data, required this.hidden});
  final AnalyticsData data;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final delta = data.deltaPercent;
    final tone = delta == null || delta == 0 ? null : (delta > 0 ? c.expense : c.income);
    final String? compare = delta == null
        ? null
        : delta == 0
        ? 'Same as ${data.comparedWith}'
        : delta > 0
        ? '$delta% more than ${data.comparedWith}'
        : '${-delta}% less than ${data.comparedWith}';
    final kept = data.net >= 0;
    return Slab(
      tint: tone,
      radius: AppRadii.xl,
      padding: const EdgeInsets.all(AppSpace.l - 4),
      semanticLabel: null,
      child: _fill(
        MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Spent in ${data.period}', style: t.bodyMedium),
              const SizedBox(height: AppSpace.xs),
              HeroFigure(
                text: _money(data.spent, hidden),
                paise: hidden ? null : data.spent,
                format: formatRupees,
                style: displayMoney(context, size: 40),
              ),
              if (compare != null) ...[
                const SizedBox(height: AppSpace.s),
                _Chip(
                  icon: delta == 0
                      ? LucideIcons.minus
                      : (delta! > 0 ? LucideIcons.trendingUp : LucideIcons.trendingDown),
                  tone: tone ?? c.ink3,
                  text: compare,
                ),
              ],
              const SizedBox(height: AppSpace.m),
              Wrap(
                spacing: AppSpace.l,
                runSpacing: AppSpace.s,
                children: [
                  _Stat(label: 'Money in', value: _money(data.income, hidden)),
                  _Stat(label: kept ? 'Left over' : 'Overspent', value: _money(data.net.abs(), hidden)),
                  _Stat(
                    label: data.range == AnalyticsRange.thisMonth ? 'A day so far' : 'A day',
                    value: _money(data.averagePerDay, hidden),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.tone, required this.text});
  final IconData icon;
  final Color tone;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final light = context.brightness == Brightness.light;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.m, vertical: 6),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: light ? 0.12 : 0.2),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: tone),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: t.labelLarge?.copyWith(color: c.ink, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: t.bodySmall),
        Text(value, style: moneyStyle(context, size: 17, weight: FontWeight.w600)),
      ],
    );
  }
}

class _ChartCard extends StatefulWidget {
  const _ChartCard({required this.data, required this.hidden});
  final AnalyticsData data;
  final bool hidden;

  @override
  State<_ChartCard> createState() => _ChartCardState();
}

class _ChartCardState extends State<_ChartCard> {
  bool _values = false;

  String _summary(AnalyticsData d) {
    final unit = d.range.isMonthly ? 'day' : 'month';
    if (widget.hidden) {
      return 'Spending per $unit in ${d.period}. Amounts are hidden.';
    }
    final peak = d.peakIndex;
    final parts = ['Spending per $unit in ${d.period}', 'Total ${spokenPaise(d.spent)}'];
    if (peak != null) {
      parts.add('Highest ${spokenPaise(d.points[peak].value)} on ${d.points[peak].longLabel}');
    }
    parts.add('Average ${spokenPaise(d.averagePerDay)} a day');
    return '${parts.join('. ')}. Swipe up or down to step through each $unit.';
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final d = widget.data;
    final unit = d.range.isMonthly ? 'day' : 'month';
    return Slab(
      child: _fill(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SpendChart(
              key: ValueKey(d.range),
              points: d.points,
              peak: d.peakIndex,
              hidden: widget.hidden,
              summary: _summary(d),
              unit: unit,
            ),
            const SizedBox(height: AppSpace.s),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(44, 36),
                ),
                onPressed: () {
                  Haptics.select();
                  setState(() => _values = !_values);
                },
                child: Text(_values ? 'Hide values' : 'Show values'),
              ),
            ),
            AnimatedSize(
              duration: Motion.of(context, Motion.base),
              curve: Motion.settle,
              alignment: Alignment.topCenter,
              child: _values
                  ? Column(
                      children: [
                        for (final p in d.points)
                          if (!p.future)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(p.longLabel, style: t.bodyMedium?.copyWith(color: c.ink2)),
                                  ),
                                  Text(
                                    _money(p.value, widget.hidden),
                                    style: moneyStyle(context, size: 15, weight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                      ],
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.data, required this.hidden});
  final AnalyticsData data;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final rows = categoryRows(data.categories, data.spent);
    return Slab(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.s),
      child: _fill(
        rows.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.m),
                child: Text('No spending to split up.', style: Theme.of(context).textTheme.bodyMedium),
              )
            : CategoryBars(rows: rows, hidden: hidden),
      ),
    );
  }
}

class _Merchants extends ConsumerWidget {
  const _Merchants({required this.range, required this.hidden});
  final AnalyticsRange range;
  final bool hidden;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final async = ref.watch(merchantsProvider(range));
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final Widget body = switch (async) {
      AsyncData(:final value) when value.items.isEmpty => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.m),
        child: Text('No named merchants in this period.', style: t.bodyMedium),
      ),
      AsyncData(:final value) => Column(
        children: [
          for (final m in value.items)
            Semantics(
              label:
                  '${m.name}, ${m.count} ${m.count == 1 ? 'payment' : 'payments'}, ${hidden ? 'hidden' : spokenPaise(m.total)}',
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.s),
                child: Row(
                  children: [
                    InitialsAvatar(name: m.name, size: 36),
                    const SizedBox(width: AppSpace.m),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(m.name, style: t.titleSmall, maxLines: big ? 2 : 1, overflow: TextOverflow.ellipsis),
                          Text('${m.count} ${m.count == 1 ? 'payment' : 'payments'}', style: t.bodySmall),
                          // At large text the figure goes under the name instead of squeezing it.
                          if (big)
                            Text(
                              _money(m.total, hidden),
                              style: moneyStyle(context, size: 15, weight: FontWeight.w600),
                            ),
                        ],
                      ),
                    ),
                    if (!big) ...[
                      const SizedBox(width: AppSpace.m),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerEnd,
                          child: Text(
                            _money(m.total, hidden),
                            style: moneyStyle(context, size: 15, weight: FontWeight.w600),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          if (value.capped)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.xs, bottom: AppSpace.xs),
              child: Text('From the newest ${merchantPages * 100} expenses in this period.', style: t.bodySmall),
            ),
        ],
      ),
      AsyncError() => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s),
        child: Row(
          children: [
            Icon(LucideIcons.cloudOff, size: 18, color: c.ink3),
            const SizedBox(width: AppSpace.s),
            Expanded(child: Text("Couldn't load merchants.", style: t.bodyMedium)),
            TextButton(onPressed: () => ref.invalidate(merchantsProvider), child: const Text('Try again')),
          ],
        ),
      ),
      _ => const Column(
        children: [
          SizedBox(height: AppSpace.s),
          Skeleton(height: 36, radius: AppRadii.sm),
          SizedBox(height: AppSpace.m),
          Skeleton(height: 36, radius: AppRadii.sm),
          SizedBox(height: AppSpace.m),
          Skeleton(height: 36, radius: AppRadii.sm),
          SizedBox(height: AppSpace.s),
        ],
      ),
    };
    return Slab(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.s),
      child: _fill(body),
    );
  }
}

/// Four plain sentences about the window.
class _Summary extends StatelessWidget {
  const _Summary({required this.data, required this.hidden});
  final AnalyticsData data;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final d = data;
    final saved = d.savedPercent;
    final peak = d.peakIndex;
    final unit = d.range.isMonthly ? 'day' : 'month';
    final lines = <(IconData, String)>[
      if (saved != null)
        saved >= 0
            ? (LucideIcons.piggyBank, 'You kept $saved% of what came in.')
            : (LucideIcons.triangleAlert, 'You spent ${_money(-d.net, hidden)} more than came in.'),
      (
        LucideIcons.calendarDays,
        '${_money(d.averagePerDay, hidden)} a day on average${d.range == AnalyticsRange.thisMonth ? ' so far' : ''}.',
      ),
      if (peak != null)
        (LucideIcons.flame, 'Highest $unit: ${d.points[peak].longLabel}, ${_money(d.points[peak].value, hidden)}.'),
      if (d.categories.isNotEmpty)
        (LucideIcons.tag, '${categoryLabel(d.categories.first.category)} took ${d.topCategoryShare}% of spending.'),
    ];
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Slab(
      child: _fill(
        Column(
          children: [
            for (final (i, l) in lines.indexed) ...[
              if (i > 0) const SizedBox(height: AppSpace.m),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(child: Icon(l.$1, size: 20, color: c.ink2)),
                  const SizedBox(width: AppSpace.m),
                  Expanded(child: Text(l.$2, style: t.bodyLarge)),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

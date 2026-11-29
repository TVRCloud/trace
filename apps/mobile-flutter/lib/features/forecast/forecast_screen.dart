import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/forecast_api.dart';
import '../../core/forecast.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'forecast_chart.dart';

/// Animates a change of height, and under "remove animations" does not wrap
/// its child at all (an [AnimatedSize] with no duration trips a framework
/// assertion while it lays out).
class _Grow extends StatelessWidget {
  const _Grow({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Motion.reduced(context)
      ? child
      : AnimatedSize(
          duration: Motion.base,
          curve: Motion.settle,
          alignment: Alignment.topCenter,
          child: child,
        );
}

/// A slab's content is not stretched by the slab (it sits in a loose stack),
/// so rows that should span the card are given the full width here.
Widget _fill(Widget child) => SizedBox(width: double.infinity, child: child);

String _money(int paise, bool hidden) => hidden ? '••••' : formatRupees(paise);

/// "+₹1,000" for money in, "−₹1,000" for money out.
String _signed(int paise, bool hidden) {
  if (hidden) return '••••';
  return paise < 0 ? '−${formatRupees(-paise)}' : '+${formatRupees(paise)}';
}

/// Plan > Forecast: where the balance is heading. One loud line (the balance
/// at the end of the window, or the day it may run out), the balance day by
/// day as a line you can read with a finger, the known payments behind it, and
/// the assumptions it rests on, in plain words.
class ForecastScreen extends ConsumerWidget {
  const ForecastScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final days = ref.watch(forecastWindowProvider);
    final async = ref.watch(forecastProvider(days));
    final hidden = ref.watch(balanceHiddenProvider);

    return DetailScaffold(
      title: 'Forecast',
      onRefresh: () async {
        ref.invalidate(forecastProvider);
        await ref
            .read(forecastProvider(days).future)
            .then<void>((_) {})
            .catchError((_) {});
      },
      children: [
        SegmentedPills<int>(
          values: forecastWindows,
          labelOf: (d) => '$d days',
          selected: days,
          onChanged: (d) {
            if (d != days) Haptics.select();
            ref.read(forecastWindowProvider.notifier).pick(d);
          },
        ),
        const SizedBox(height: AppSpace.m),
        _Grow(
          child: AnimatedSwitcher(
            duration: Motion.of(context, Motion.base),
            switchInCurve: Motion.out,
            switchOutCurve: Curves.easeIn,
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topCenter,
              children: [
                ...previous.map(
                  (w) => Positioned(left: 0, right: 0, top: 0, child: w),
                ),
                ?current,
              ],
            ),
            child: KeyedSubtree(
              key: ValueKey((days, async.hasValue, async.hasError)),
              child: switch (async) {
                AsyncData(:final value)
                    when !value.hasAccounts || value.points.isEmpty =>
                  const _Empty(),
                AsyncData(:final value) => _Body(data: value, hidden: hidden),
                AsyncError(:final error) when isOldServer(error) =>
                  const EmptyState(
                    icon: Icons.system_update_alt_rounded,
                    title: 'Update the server',
                    message: 'This server is too old to show a forecast here.',
                  ),
                AsyncError(:final error) => ErrorState(
                  message: error is ApiException
                      ? error.plainMessage
                      : 'Something went wrong.',
                  onRetry: () => ref.invalidate(forecastProvider),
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
  const _Empty();

  @override
  Widget build(BuildContext context) => EmptyState(
    icon: LucideIcons.chartSpline,
    title: 'Nothing to forecast from yet',
    message:
        'Add an account with its balance and the forecast starts from there.',
    action: FilledButton(
      onPressed: () {
        Haptics.select();
        context.go('/accounts');
      },
      child: const Text('Add an account'),
    ),
  );
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Skeleton(height: 150, radius: AppRadii.xl),
      SizedBox(height: AppSpace.l),
      Skeleton(height: 290, radius: AppRadii.lg),
      SizedBox(height: AppSpace.l),
      Skeleton(height: 200, radius: AppRadii.lg),
    ],
  );
}

class _Body extends StatelessWidget {
  const _Body({required this.data, required this.hidden});
  final ForecastData data;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    Widget header(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.xs,
        AppSpace.l,
        AppSpace.xs,
        AppSpace.s,
      ),
      child: Semantics(
        header: true,
        child: Text(title, style: t.titleMedium?.copyWith(color: c.ink2)),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        staggered(0, _Hero(data: data, hidden: hidden)),
        header('Day by day'),
        staggered(1, _ChartCard(data: data, hidden: hidden)),
        if (data.events.isNotEmpty) ...[
          header('Coming up'),
          staggered(2, _Events(data: data, hidden: hidden)),
        ],
        header('In and out'),
        staggered(3, _Totals(data: data, hidden: hidden)),
        const SizedBox(height: AppSpace.m),
        staggered(4, _Assumptions(data: data, hidden: hidden)),
        const SizedBox(height: AppSpace.l),
      ],
    );
  }
}

/// How tight the window gets, as a colour for the hero's glow: red when the
/// balance goes under zero, amber when the lowest day is under a quarter of
/// what the person has now, green otherwise.
Color _tone(BuildContext context, ForecastData d) {
  final c = context.colors;
  if (d.goesNegative) return c.expense;
  final tight =
      d.startingBalance > 0 && d.lowest.balance < d.startingBalance ~/ 4;
  return tight ? c.amber : c.income;
}

/// The one loud thing: the balance at the end of the window, or the day the
/// money may run out.
class _Hero extends StatelessWidget {
  const _Hero({required this.data, required this.hidden});
  final ForecastData data;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final head = headlineOf(data, (p) => _money(p, hidden));
    final tone = _tone(context, data);
    final label = Row(
      children: [
        if (head.short) ...[
          Icon(LucideIcons.triangleAlert, size: 16, color: c.expense),
          const SizedBox(width: AppSpace.xs + 2),
        ],
        Expanded(child: Text(head.label, style: t.bodyMedium)),
      ],
    );
    return Slab(
      tint: tone,
      radius: AppRadii.xl,
      padding: const EdgeInsets.all(AppSpace.l - 4),
      child: _fill(
        MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              label,
              const SizedBox(height: AppSpace.xs),
              HeroFigure(
                text: _money(head.paise, hidden),
                paise: hidden ? null : head.paise,
                format: formatRupees,
                style: displayMoney(
                  context,
                  size: 40,
                  color: head.paise < 0 ? c.expense : c.ink,
                ),
              ),
              const SizedBox(height: AppSpace.s),
              Text(head.detail, style: t.bodySmall),
              const SizedBox(height: AppSpace.xs),
              Text(
                'You have ${_money(data.startingBalance, hidden)} now',
                style: t.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.data, required this.hidden});
  final ForecastData data;
  final bool hidden;

  String _summary() {
    final h = headlineOf(data, (p) => hidden ? 'hidden' : spokenPaise(p));
    return '${data.days} day forecast. ${h.label}, ${hidden ? 'hidden' : spokenPaise(h.paise)}. ${h.detail}. '
        '${data.events.length} known ${data.events.length == 1 ? 'payment' : 'payments'}. '
        'Swipe up or down to step through the days.';
  }

  @override
  Widget build(BuildContext context) => Slab(
    padding: const EdgeInsets.all(AppSpace.gutter),
    child: _fill(
      ForecastChart(data: data, hidden: hidden, summary: _summary()),
    ),
  );
}

IconData _kindIcon(ForecastKind k) => switch (k) {
  ForecastKind.card => LucideIcons.creditCard,
  ForecastKind.loan => LucideIcons.handshake,
  ForecastKind.subscription => LucideIcons.repeat,
  ForecastKind.recurring => LucideIcons.calendarClock,
};

String _kindName(ForecastKind k) => switch (k) {
  ForecastKind.card => 'Card statement',
  ForecastKind.loan => 'Loan',
  ForecastKind.subscription => 'Subscription',
  ForecastKind.recurring => 'Repeating payment',
};

/// The known payments and income in the window, soonest first. Shows the
/// first few and offers the rest.
class _Events extends StatefulWidget {
  const _Events({required this.data, required this.hidden});
  final ForecastData data;
  final bool hidden;

  @override
  State<_Events> createState() => _EventsState();
}

class _EventsState extends State<_Events> {
  static const _first = 5;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final events = [...widget.data.events]
      ..sort((a, b) => a.date.compareTo(b.date));
    final shown = _all ? events : events.take(_first).toList();
    final more = events.length - shown.length;
    return Slab(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: _fill(
        _Grow(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, e) in shown.indexed) ...[
                if (i > 0) const _Divider(),
                _EventRow(event: e, hidden: widget.hidden),
              ],
              if (events.length > _first) ...[
                const _Divider(),
                TextButton(
                  onPressed: () {
                    Haptics.select();
                    setState(() => _all = !_all);
                  },
                  child: Text(_all ? 'Show fewer' : 'Show $more more'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
    child: Divider(height: 1, thickness: 0.5, color: context.colors.line),
  );
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event, required this.hidden});
  final ForecastEvent event;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final amount = Text(
      _signed(event.amount, hidden),
      style: moneyStyle(
        context,
        size: 15,
        color: event.amount > 0 ? c.income : c.ink,
      ),
    );
    final name = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          event.label,
          style: t.titleSmall,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        Text(longDay(event.date), style: t.bodySmall, maxLines: 2),
      ],
    );
    return Semantics(
      label:
          '${event.label}, ${_kindName(event.kind)}, ${longDay(event.date)}, '
          '${hidden ? 'amount hidden' : '${event.amount > 0 ? 'money in' : 'money out'} ${spokenPaise(event.amount.abs())}'}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.gutter,
          vertical: AppSpace.m,
        ),
        child: large
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      TileIcon(_kindIcon(event.kind), size: 36),
                      const SizedBox(width: AppSpace.m),
                      Expanded(child: amount),
                    ],
                  ),
                  const SizedBox(height: AppSpace.s),
                  name,
                ],
              )
            : Row(
                children: [
                  TileIcon(_kindIcon(event.kind), size: 36),
                  const SizedBox(width: AppSpace.m),
                  Expanded(child: name),
                  const SizedBox(width: AppSpace.s),
                  amount,
                ],
              ),
      ),
    );
  }
}

/// Known money in, known money out, and the everyday spending the forecast
/// assumes on top.
class _Totals extends StatelessWidget {
  const _Totals({required this.data, required this.hidden});
  final ForecastData data;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    Widget stat(String label, int paise, {String? suffix}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: t.bodySmall),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            '${_money(paise, hidden)}${suffix ?? ''}',
            style: moneyStyle(context, size: 18),
          ),
        ),
      ],
    );
    final stats = [
      stat('Money in', data.inflows),
      stat('Money out', data.outflows),
      stat('Daily spending', data.dailySpendTotal),
    ];
    return Slab(
      padding: const EdgeInsets.all(AppSpace.gutter),
      child: _fill(
        MergeSemantics(
          child: large
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, s) in stats.indexed) ...[
                      if (i > 0) const SizedBox(height: AppSpace.m),
                      s,
                    ],
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, s) in stats.indexed) ...[
                      if (i > 0) const SizedBox(width: AppSpace.m),
                      Expanded(child: s),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

/// "How this is worked out": the plain-language assumptions the server sends,
/// or a line built from the inputs when it sends none.
class _Assumptions extends StatefulWidget {
  const _Assumptions({required this.data, required this.hidden});
  final ForecastData data;
  final bool hidden;

  @override
  State<_Assumptions> createState() => _AssumptionsState();
}

class _AssumptionsState extends State<_Assumptions> {
  bool _open = false;

  List<String> get _lines {
    final d = widget.data;
    if (d.assumptions.isNotEmpty) return d.assumptions;
    return [
      'Starts from ${d.accounts} ${d.accounts == 1 ? 'account' : 'accounts'}: ${_money(d.startingBalance, widget.hidden)} now.',
      'Everyday spending is about ${_money(d.dailyAverageSpend, widget.hidden)} a day, from the last 30 days.',
      '${d.recurringCount} repeating, ${d.billCount} bills and ${d.subscriptionCount} subscriptions are counted on their due dates.',
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Slab(
      padding: EdgeInsets.zero,
      child: _fill(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              expanded: _open,
              label: 'How this is worked out',
              excludeSemantics: true,
              onTap: () => setState(() => _open = !_open),
              child: Pressable(
                scale: 0.985,
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadii.lg),
                  onTap: () {
                    Haptics.select();
                    setState(() => _open = !_open);
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.gutter),
                    child: Row(
                      children: [
                        Icon(LucideIcons.info, size: 18, color: c.ink2),
                        const SizedBox(width: AppSpace.m),
                        Expanded(
                          child: Text(
                            'How this is worked out',
                            style: t.titleSmall,
                          ),
                        ),
                        AnimatedRotation(
                          turns: _open ? 0.5 : 0,
                          duration: Motion.of(context, Motion.base),
                          curve: Motion.settle,
                          child: Icon(
                            LucideIcons.chevronDown,
                            size: 18,
                            color: c.ink2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            _Grow(
              child: _open
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpace.gutter,
                        0,
                        AppSpace.gutter,
                        AppSpace.gutter,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final line in _lines)
                            Padding(
                              padding: const EdgeInsets.only(
                                bottom: AppSpace.s,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      top: 7,
                                      right: AppSpace.s + 2,
                                    ),
                                    child: Container(
                                      width: 4,
                                      height: 4,
                                      decoration: BoxDecoration(
                                        color: c.ink3,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(line, style: t.bodyMedium),
                                  ),
                                ],
                              ),
                            ),
                          Text(
                            'It is an estimate. Real spending moves it, and it refreshes when you add or capture a transaction.',
                            style: t.bodySmall,
                          ),
                        ],
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/recurring_api.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/recurring.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'recurring_look.dart';
import 'recurring_sheet.dart';

String _money(int paise, bool hidden) => hidden ? '••••' : formatRupees(paise);

/// What a series feels like on the rail: red when overdue, amber this week,
/// quiet after that.
Color bucketColor(BuildContext context, DueBucket b) {
  final c = context.colors;
  return switch (b) {
    DueBucket.overdue => c.expense,
    DueBucket.thisWeek => c.amber,
    DueBucket.later => c.ink3,
    DueBucket.ended => c.ink3,
  };
}

/// Plan > Recurring: salary, rent, EMIs and subscriptions. Leads with what
/// leaves the account by the end of the month, then a rail of what is due,
/// soonest first, grouped as overdue, this week and later.
class RecurringScreen extends ConsumerWidget {
  const RecurringScreen({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    Haptics.select();
    final made = await showRecurringSheet(context);
    if (made == true && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Recurring payment added')),
        );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(recurringListProvider);
    final hidden = ref.watch(balanceHiddenProvider);
    return DetailScaffold(
      title: 'Recurring',
      actions: [
        RoundIconButton(
          tooltip: 'Add a recurring payment',
          icon: LucideIcons.plus,
          onPressed: list.hasValue || list.hasError
              ? () => _add(context, ref)
              : null,
        ),
      ],
      onRefresh: () async {
        ref.invalidate(recurringListProvider);
        await ref
            .read(recurringListProvider.future)
            .then<void>((_) {})
            .catchError((_) {});
      },
      children: [
        ...switch (list) {
          AsyncData(:final value) when value.isEmpty => [
            RecurringEmpty(onAdd: () => _add(context, ref)),
          ],
          AsyncData(:final value) => _body(context, value, hidden),
          AsyncError(:final error) when isOldServer(error) => [
            InlineMessage(
              warn: true,
              icon: Icons.system_update_alt_rounded,
              message: "This server can't list recurring payments for the app yet. Update the server, then pull down to try again.",
              action: TextButton(
                onPressed: () => ref.invalidate(recurringListProvider),
                child: const Text('Try again'),
              ),
            ),
          ],
          AsyncError(:final error) => [
            ErrorState(
              message: error is ApiException
                  ? error.userMessage
                  : "Couldn't load your recurring payments.",
              onRetry: () => ref.invalidate(recurringListProvider),
            ),
          ],
          _ => const [RecurringSkeleton()],
        },
        const SizedBox(height: AppSpace.l),
      ],
    );
  }

  List<Widget> _body(
    BuildContext context,
    List<RecurringSeries> all,
    bool hidden,
  ) {
    final now = DateTime.now();
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final by = {for (final b in DueBucket.values) b: <RecurringSeries>[]};
    for (final s in all) {
      by[bucketOf(s, now)]!.add(s);
    }
    for (final l in by.values) {
      l.sort(
        (a, b) => (a.nextDue ?? DateTime(9999)).compareTo(
          b.nextDue ?? DateTime(9999),
        ),
      );
    }
    var at = 1;
    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.xs,
        AppSpace.l,
        AppSpace.xs,
        AppSpace.s,
      ),
      child: Semantics(
        header: true,
        child: Text(text, style: t.titleMedium?.copyWith(color: c.ink2)),
      ),
    );
    Widget section(String title, DueBucket b) {
      final items = by[b]!;
      if (items.isEmpty) return const SizedBox.shrink();
      final start = at;
      at += items.length + 1;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          staggered(start, header(title)),
          for (final (i, s) in items.indexed)
            staggered(
              start + 1 + i,
              _RailRow(
                bucket: b,
                first: i == 0,
                last: i == items.length - 1,
                child: SeriesCard(
                  series: s,
                  bucket: b,
                  now: now,
                  hidden: hidden,
                ),
              ),
            ),
        ],
      );
    }

    return [
      staggered(
        0,
        RecurringHero(totals: RecurringTotals.of(all, now), hidden: hidden),
      ),
      section('Overdue', DueBucket.overdue),
      section('This week', DueBucket.thisWeek),
      section('Later', DueBucket.later),
      if (by[DueBucket.ended]!.isNotEmpty) ...[
        staggered(at, header('Ended')),
        for (final (i, s) in by[DueBucket.ended]!.indexed)
          Padding(
            // Same left edge as the cards on the rail above.
            padding: const EdgeInsets.only(left: 22, bottom: AppSpace.m),
            child: staggered(
              at + 1 + i,
              Opacity(
                opacity: 0.72,
                child: SeriesCard(
                  series: s,
                  bucket: DueBucket.ended,
                  now: now,
                  hidden: hidden,
                ),
              ),
            ),
          ),
      ],
    ];
  }
}

/// The one loud thing on the list: money leaving by the end of this month.
class RecurringHero extends StatelessWidget {
  const RecurringHero({super.key, required this.totals, required this.hidden});
  final RecurringTotals totals;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final late = totals.overdue;
    final tone = late > 0 ? c.expense : RowColors.teal;
    final label = late > 0
        ? 'Due by month end, $late overdue'
        : 'Going out by month end';
    final n = totals.payments;
    final parts = <String>[
      if (n == 0)
        'Nothing due this month'
      else
        '$n ${n == 1 ? 'payment' : 'payments'}',
      if (totals.incoming > 0) '${_money(totals.incoming, hidden)} coming in',
    ];
    final detail = parts.join(', ');
    return Slab(
      tint: tone,
      radius: AppRadii.xl,
      padding: const EdgeInsets.all(AppSpace.l - 4),
      semanticLabel:
          '$label, ${hidden ? 'hidden' : spokenPaise(totals.out)}, $detail',
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: t.bodyMedium),
            const SizedBox(height: AppSpace.xs),
            HeroFigure(
              text: _money(totals.out, hidden),
              paise: hidden ? null : totals.out,
              format: formatRupees,
              style: displayMoney(context, size: 40),
            ),
            const SizedBox(height: AppSpace.s),
            Text(detail, style: t.bodySmall),
          ],
        ),
      ),
    );
  }
}

/// One series: its category glyph, name, how often and when, and the amount.
class SeriesCard extends StatelessWidget {
  const SeriesCard({
    super.key,
    required this.series,
    required this.bucket,
    required this.now,
    required this.hidden,
  });
  final RecurringSeries series;
  final DueBucket bucket;
  final DateTime now;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final s = series;
    final cadence = cadenceText(s.frequency, s.interval);
    final due = s.nextDue;
    final when = bucket == DueBucket.ended || due == null
        ? 'Ended'
        : dueText(due, now);
    final amount = '${s.isIncome ? '+' : ''}${_money(s.amount, hidden)}';
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final amountText = Text(
      amount,
      style: moneyStyle(
        context,
        size: 17,
        color: s.isIncome ? c.income : c.ink,
      ),
    );
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          s.name,
          style: t.titleSmall,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Text(
          when,
          style: t.bodySmall?.copyWith(
            color: bucket == DueBucket.overdue ? c.expense : null,
            fontWeight: bucket == DueBucket.overdue ? FontWeight.w600 : null,
          ),
        ),
      ],
    );
    return Slab(
      padding: const EdgeInsets.all(AppSpace.m + 2),
      onTap: () => context.push('/plan/recurring/${s.id}'),
      semanticLabel:
          '${s.name}, $cadence, $when, ${hidden ? 'hidden' : spokenPaise(s.amount)} ${s.isIncome ? 'coming in' : 'going out'}. Opens details',
      child: big
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CategoryTile(category: s.category, size: 40),
                    const SizedBox(width: AppSpace.m),
                    Expanded(child: info),
                  ],
                ),
                const SizedBox(height: AppSpace.s),
                // At big text the amount drops under the name so neither is squeezed.
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpace.s,
                    children: [
                      amountText,
                      Text(cadence, style: t.bodySmall),
                    ],
                  ),
                ),
              ],
            )
          : Row(
              children: [
                CategoryTile(category: s.category, size: 40),
                const SizedBox(width: AppSpace.m),
                Expanded(child: info),
                const SizedBox(width: AppSpace.s),
                // The amount and how often sit together on the right, so the
                // left side keeps a single short line for when.
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: amountText,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        cadence,
                        style: t.bodySmall,
                        maxLines: 2,
                        textAlign: TextAlign.end,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

/// Lays a child beside the timeline rail: a hairline joining the rows of a
/// section and a dot that carries the urgency colour. An overdue dot sends
/// out one ring when it first shows.
class _RailRow extends StatelessWidget {
  const _RailRow({
    required this.bucket,
    required this.first,
    required this.last,
    required this.child,
  });
  final DueBucket bucket;
  final bool first;
  final bool last;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dot = bucketColor(context, bucket);
    final pulse = bucket == DueBucket.overdue && !Motion.reduced(context);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(
            child: SizedBox(
              width: 22,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: pulse ? 0 : 1, end: 1),
                duration: Motion.of(
                  context,
                  const Duration(milliseconds: 1100),
                ),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => CustomPaint(
                  painter: _RailPainter(
                    line: c.ink.withValues(alpha: 0.12),
                    dot: dot,
                    bg: c.bg,
                    first: first,
                    last: last,
                    pulse: v,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.m),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

class _RailPainter extends CustomPainter {
  _RailPainter({
    required this.line,
    required this.dot,
    required this.bg,
    required this.first,
    required this.last,
    required this.pulse,
  });
  final Color line;
  final Color dot;
  final Color bg;
  final bool first;
  final bool last;

  /// 0 to 1: how far the one-off ring has grown (1 is finished).
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final x = 6.0;
    const y = 30.0;
    final stroke = Paint()
      ..color = line
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    // Joins to the row above and the row below; the ends stop at the dot.
    canvas.drawLine(
      Offset(x, first ? y : 0),
      Offset(x, last ? y : size.height),
      stroke,
    );
    canvas.drawCircle(Offset(x, y), 7, Paint()..color = bg);
    canvas.drawCircle(Offset(x, y), 4.5, Paint()..color = dot);
    if (pulse < 1) {
      canvas.drawCircle(
        Offset(x, y),
        4.5 + 12 * pulse,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = dot.withValues(alpha: 0.6 * (1 - pulse)),
      );
    }
  }

  @override
  bool shouldRepaint(_RailPainter old) =>
      old.pulse != pulse ||
      old.dot != dot ||
      old.line != line ||
      old.first != first ||
      old.last != last ||
      old.bg != bg;
}

/// Nothing set up yet: say what this is for and offer the first one.
class RecurringEmpty extends StatelessWidget {
  const RecurringEmpty({super.key, required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: LucideIcons.repeat,
      title: 'No recurring payments',
      message:
          'Add salary, rent or an EMI once and see what is due each month.',
      action: FilledButton(
        onPressed: onAdd,
        child: const Text('Add a recurring payment'),
      ),
    );
  }
}

/// Loading placeholder shaped like the hero and a few rows on the rail.
class RecurringSkeleton extends StatelessWidget {
  const RecurringSkeleton({super.key});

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
              SizedBox(width: 150, child: Skeleton(height: 14, radius: 7)),
              SizedBox(height: AppSpace.m),
              SizedBox(width: 200, child: Skeleton(height: 36, radius: 10)),
              SizedBox(height: AppSpace.m),
              SizedBox(width: 120, child: Skeleton(height: 12, radius: 6)),
            ],
          ),
        ),
        SizedBox(height: AppSpace.l),
        Skeleton(height: 72, radius: AppRadii.lg),
        SizedBox(height: AppSpace.m),
        Skeleton(height: 72, radius: AppRadii.lg),
        SizedBox(height: AppSpace.m),
        Skeleton(height: 72, radius: AppRadii.lg),
      ],
    );
  }
}

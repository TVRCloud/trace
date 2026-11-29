import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/holdings_api.dart';
import '../../core/api/idempotency.dart';
import '../../core/holdings.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../net_worth/breakdown_card.dart' show shade;
import 'holding_card.dart';
import 'holding_sheets.dart';
import 'holdings_look.dart';

/// Plan > Investments: what the holdings are worth now against what went in, the split by kind, the SIPs coming
/// up, and one card per holding. The server works every figure out; the app shows them as given.
class InvestmentsScreen extends ConsumerStatefulWidget {
  const InvestmentsScreen({super.key});

  @override
  ConsumerState<InvestmentsScreen> createState() => _InvestmentsScreenState();
}

class _InvestmentsScreenState extends ConsumerState<InvestmentsScreen> {
  /// The key of each card's archive in progress, and which of them lost an answer.
  final _archiveKeys = <String, String>{};
  final _archiveLost = <String>{};

  void _said(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _add() async {
    Haptics.select();
    final h = await showHoldingForm(context);
    if (h != null) _said('Added ${h.name}');
  }

  Future<void> _open(Holding h) async {
    Haptics.select();
    final shown = await showHoldingDetail(context, h);
    if (shown == null || !mounted) return;
    // The list may have moved on while the sheet was open (a refresh, another device): the next step starts from
    // the latest copy, so an edit is compared with what the server holds now.
    final latest = ref.read(holdingsProvider).value?.holdings.where((x) => x.id == h.id).firstOrNull;
    if (latest == null) return;
    final next = shown;
    h = latest;
    switch (next) {
      case HoldingAction.value:
        await _updateValue(h);
      case HoldingAction.edit:
        await _edit(h);
      case HoldingAction.archive:
        await _archive(h);
    }
  }

  Future<void> _updateValue(Holding h) async {
    final saved = await showHoldingValueSheet(context, h);
    if (saved != null) {
      Haptics.success();
      _said('Updated ${saved.name}');
    }
  }

  Future<void> _edit(Holding h) async {
    final saved = await showHoldingForm(context, holding: h);
    if (saved != null) _said('Saved ${saved.name}');
  }

  Future<void> _archive(Holding h) async {
    final ok = await confirmDestructive(
      context,
      title: 'Archive "${h.name}"?',
      body: 'It leaves your investments and your net worth. An archived investment cannot be brought back in the app.',
      action: 'Archive',
    );
    if (!ok || !mounted) return;
    // One key per card's archive: a retry after a lost answer carries it, so the server answers from the first call.
    final key = _archiveKeys.putIfAbsent(h.id, newIdempotencyKey);
    try {
      await ref.read(holdingsProvider.notifier).archive(h.id, key: key);
      _archiveKeys.remove(h.id);
      _archiveLost.remove(h.id);
      _said('Archived ${h.name}');
    } catch (e) {
      final notFound = e is ApiException && e.errorCode == 'HOLDING_NOT_FOUND';
      // The first try may have gone through and only its answer been lost: not found on the retry means it did.
      final done = notFound && _archiveLost.contains(h.id);
      if (keyIsSpent(e)) _archiveKeys.remove(h.id);
      if (!keyIsSpent(e)) {
        _archiveLost.add(h.id);
      } else {
        _archiveLost.remove(h.id);
      }
      // Archived on another device already, or by the lost first try: the list is out of date, so bring it up to date.
      if (notFound) await ref.read(holdingsProvider.notifier).refresh();
      _said(done ? 'Archived ${h.name}' : holdingErrorText(e, fallback: 'Something went wrong. Try again.'));
    }
  }

  Future<void> _refresh() => ref.read(holdingsProvider.notifier).refresh().catchError((_) {});

  @override
  Widget build(BuildContext context) {
    final holdings = ref.watch(holdingsProvider);
    final hidden = ref.watch(balanceHiddenProvider);
    final tooOld = holdings.hasError && isOldServer(holdings.error!);
    return DetailScaffold(
      title: 'Investments',
      actions: [
        RoundIconButton(
          tooltip: 'Add an investment',
          icon: LucideIcons.plus,
          onPressed: holdings.hasValue ? _add : null,
        ),
      ],
      onRefresh: _refresh,
      children: [
        ...switch (holdings) {
          AsyncData(:final value) when value.isEmpty => [InvestmentsEmpty(onAdd: _add)],
          AsyncData(:final value) => _list(value, hidden),
          AsyncError() when tooOld => [_oldServer()],
          AsyncError(:final error) => [_errorView(error)],
          _ => const [InvestmentsSkeleton()],
        },
        const SizedBox(height: AppSpace.l),
      ],
    );
  }

  List<Widget> _list(HoldingsResult r, bool hidden) {
    final t = Theme.of(context).textTheme;
    var i = 0;
    return [
      Entrance(
        index: i++,
        child: InvestmentsHero(totals: r.totals, hidden: hidden),
      ),
      if (r.byKind.length > 1) ...[
        const SizedBox(height: AppSpace.m),
        Entrance(
          index: i++,
          child: KindBreakdown(rows: r.byKind, hidden: hidden),
        ),
      ],
      if (r.upcomingSips.isNotEmpty) ...[
        const SizedBox(height: AppSpace.m),
        Entrance(
          index: i++,
          child: UpcomingSips(sips: r.upcomingSips, hidden: hidden),
        ),
      ],
      const SizedBox(height: AppSpace.l),
      Padding(
        padding: const EdgeInsets.fromLTRB(AppSpace.xs, 0, 0, AppSpace.s),
        child: Semantics(header: true, child: Text('Your investments', style: t.titleSmall)),
      ),
      for (final h in r.holdings)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.m),
          child: Entrance(
            index: i++,
            child: HoldingCard(
              holding: h,
              hidden: hidden,
              onOpen: () => _open(h),
              onUpdateValue: () => _updateValue(h),
              onEdit: () => _edit(h),
              onArchive: () => _archive(h),
            ),
          ),
        ),
      const SizedBox(height: AppSpace.xs),
      const DoubleCountNote(),
    ];
  }

  Widget _oldServer() => InlineMessage(
    warn: true,
    icon: Icons.system_update_alt_rounded,
    message: "This server can't track investments from the app yet. Update the server, then pull down to try again.",
    action: TextButton(onPressed: () => ref.invalidate(holdingsProvider), child: const Text('Try again')),
  );

  Widget _errorView(Object error) => ErrorState(
    message: error is ApiException
        ? holdingErrorText(error, fallback: "Couldn't load your investments.")
        : "Couldn't load your investments.",
    onRetry: () => ref.invalidate(holdingsProvider),
  );
}

/// The one bold moment: what everything is worth now, with what went in and the gain beside it.
class InvestmentsHero extends StatelessWidget {
  const InvestmentsHero({super.key, required this.totals, required this.hidden});
  final HoldingTotals totals;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final d = gainDirection(totals.gain);
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final tint = switch (d) {
      GainDirection.up => c.income,
      GainDirection.down => c.expense,
      GainDirection.flat => c.hero,
    };
    final invested = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Invested', style: t.bodySmall),
        const SizedBox(height: 2),
        Text(shownMoney(totals.invested, hidden), style: moneyStyle(context, size: 18)),
      ],
    );
    final gain = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(switch (d) {
          GainDirection.up => 'Gain',
          GainDirection.down => 'Loss',
          GainDirection.flat => 'Gain',
        }, style: t.bodySmall),
        const SizedBox(height: 2),
        GainText(gain: totals.gain, percent: totals.gainPercent, hidden: hidden, size: 16),
      ],
    );
    return Semantics(
      container: true,
      label:
          'Worth now ${hidden ? 'amount hidden' : spokenPaise(totals.value)}. Invested ${hidden ? 'amount hidden' : spokenPaise(totals.invested)}. Gain ${gainSpoken(totals.gain, totals.gainPercent, hidden: hidden)}. ${totals.count} ${totals.count == 1 ? 'investment' : 'investments'}',
      child: ExcludeSemantics(
        child: Slab(
          tint: tint,
          padding: const EdgeInsets.all(AppSpace.l),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Worth now', style: t.bodyMedium),
              const SizedBox(height: AppSpace.xs),
              HeroFigure(
                text: hidden ? '••••' : holdingMoney(totals.value),
                paise: hidden ? null : totals.value,
                format: holdingMoney,
                style: displayMoney(context, size: 40),
              ),
              const SizedBox(height: AppSpace.m),
              big
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        invested,
                        const SizedBox(height: AppSpace.s),
                        gain,
                      ],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: invested),
                        const SizedBox(width: AppSpace.m),
                        Expanded(child: gain),
                      ],
                    ),
              const SizedBox(height: AppSpace.s),
              Text('${totals.count} ${totals.count == 1 ? 'investment' : 'investments'}', style: t.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

/// Where the money sits: one stacked bar in one hue (six kinds cannot be told apart by colour, so the rows beside
/// the bar carry the names, shares and gains), biggest first.
class KindBreakdown extends StatelessWidget {
  const KindBreakdown({super.key, required this.rows, required this.hidden});
  final List<KindTotal> rows;
  final bool hidden;

  /// The kinds with something in them and their share of the value, biggest first.
  static List<({KindTotal row, double fraction})> parts(List<KindTotal> rows) {
    final live = rows.where((r) => r.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
    final total = live.fold<int>(0, (s, r) => s + r.value);
    if (total <= 0) return const [];
    return [for (final r in live) (row: r, fraction: r.value / total)];
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final p = parts(rows);
    if (p.isEmpty) return const SizedBox.shrink();
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    String pct(double f) => (f * 100).round() == 0 ? '<1%' : '${(f * 100).round()}%';
    final spoken =
        'By kind. ${[for (final x in p) '${x.row.kind.label} ${pct(x.fraction)}${hidden ? '' : ', ${spokenPaise(x.row.value)}'}, gain ${gainSpoken(x.row.gain, null, hidden: hidden)}'].join('. ')}';
    return Semantics(
      container: true,
      label: spoken,
      child: ExcludeSemantics(
        child: Slab(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('By kind', style: t.titleSmall),
              const SizedBox(height: AppSpace.m),
              _Bar(fractions: [for (final x in p) x.fraction], color: c.primary),
              const SizedBox(height: AppSpace.s),
              for (final (i, x) in p.indexed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpace.s),
                  child: _row(context, x.row, x.fraction, shade(c.primary, i, p.length), stacked, pct(x.fraction)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, KindTotal r, double f, Color swatch, bool stacked, String pct) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final d = gainDirection(r.gain);
    final name = Row(
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: swatch, borderRadius: BorderRadius.circular(4)),
        ),
        const SizedBox(width: AppSpace.m),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: r.kind.label,
                  style: t.bodyMedium?.copyWith(color: c.ink),
                ),
                TextSpan(text: '  $pct', style: t.bodySmall),
                TextSpan(text: '\n${r.count} ${r.count == 1 ? 'holding' : 'holdings'}', style: t.bodySmall),
              ],
            ),
          ),
        ),
      ],
    );
    final money = Column(
      crossAxisAlignment: stacked ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      children: [
        Text(shownMoney(r.value, hidden), style: moneyStyle(context, size: 15)),
        Text(
          gainLine(r.gain, null, hidden: hidden),
          style: t.bodySmall?.copyWith(color: gainColor(context, d)),
        ),
      ],
    );
    return stacked
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              name,
              Padding(
                padding: const EdgeInsets.only(left: AppSpace.l),
                child: money,
              ),
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: name),
              const SizedBox(width: AppSpace.s),
              money,
            ],
          );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.fractions, required this.color});
  final List<double> fractions;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 12,
        child: ColoredBox(
          color: c.ink.withValues(alpha: 0.08),
          child: LayoutBuilder(
            builder: (context, box) => TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: Motion.of(context, const Duration(milliseconds: 800)),
              curve: Motion.settle,
              builder: (_, grow, _) => ClipRect(
                child: Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: grow,
                  child: SizedBox(
                    width: box.maxWidth,
                    height: 12,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, f) in fractions.indexed) ...[
                          if (i > 0) const SizedBox(width: 2),
                          Expanded(
                            flex: (f * 1000).round().clamp(1, 1000),
                            child: ColoredBox(color: shade(color, i, fractions.length)),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The SIPs coming up, nearest first. A reminder only: nothing is paid and nothing is added to the holding.
class UpcomingSips extends StatelessWidget {
  const UpcomingSips({super.key, required this.sips, required this.hidden, this.now});
  final List<UpcomingSip> sips;
  final bool hidden;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return Semantics(
      container: true,
      label:
          'Coming up. ${[for (final s in sips) '${s.name}, ${holdingDate(s.date, now: now)}, ${hidden ? 'amount hidden' : spokenPaise(s.amount)}'].join('. ')}. A reminder only.',
      child: ExcludeSemantics(
        child: Slab(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(LucideIcons.calendarClock, size: 18, color: c.ink2),
                  const SizedBox(width: AppSpace.s),
                  Expanded(child: Text('SIPs coming up', style: t.titleSmall)),
                ],
              ),
              for (final s in sips)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.m),
                  child: stacked
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.name, style: t.bodyMedium?.copyWith(color: c.ink)),
                            Text(
                              '${holdingDate(s.date, now: now)} · ${shownMoney(s.amount, hidden)}',
                              style: t.bodySmall,
                            ),
                          ],
                        )
                      : Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(s.name, style: t.bodyMedium?.copyWith(color: c.ink)),
                                  Text(holdingDate(s.date, now: now), style: t.bodySmall),
                                ],
                              ),
                            ),
                            Text(shownMoney(s.amount, hidden), style: moneyStyle(context, size: 15)),
                          ],
                        ),
                ),
              const SizedBox(height: AppSpace.m),
              Text('A reminder only. Nothing is paid or added for you.', style: t.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

/// The warning that the same money must not be tracked twice: as an Investment account and as a holding.
class DoubleCountNote extends StatelessWidget {
  const DoubleCountNote({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(LucideIcons.info, size: 16, color: c.ink2),
          ),
          const SizedBox(width: AppSpace.s),
          Expanded(child: Text(doubleCountCopy, style: t.bodySmall)),
        ],
      ),
    );
  }
}

/// The empty screen: what it is for, the warning, and the one action.
class InvestmentsEmpty extends StatelessWidget {
  const InvestmentsEmpty({super.key, required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xl, horizontal: AppSpace.l),
      child: Column(
        children: [
          ExcludeSemantics(child: TileIcon(LucideIcons.chartNoAxesCombined, size: 72, tint: c.hero)),
          const SizedBox(height: AppSpace.l),
          Text('No investments yet', style: t.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: AppSpace.xs),
          Text(
            'Add stocks, mutual funds, gold, fixed deposits and PPF to see what they are worth and what they have earned. You set the value yourself; there is no price feed.',
            style: t.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpace.l),
          FilledButton(onPressed: onAdd, child: const Text('Add an investment')),
          const SizedBox(height: AppSpace.l),
          const DoubleCountNote(),
        ],
      ),
    );
  }
}

/// Loading: the hero and two cards as shapes, so the real content lands where they were.
class InvestmentsSkeleton extends StatelessWidget {
  const InvestmentsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Skeleton(height: 168, radius: AppRadii.lg),
        SizedBox(height: AppSpace.m),
        Skeleton(height: 96, radius: AppRadii.lg),
        SizedBox(height: AppSpace.m),
        Skeleton(height: 96, radius: AppRadii.lg),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/rewards_api.dart';
import '../../core/category_style.dart';
import '../../core/money.dart';
import '../../core/rewards.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'reward_labels.dart';
import 'rewards_sheet.dart';

String _money(int paise, bool hidden) => hidden ? '••••' : formatPaise(paise);

/// What a card earns, on the card detail: this cycle's estimate counting up,
/// the cap, where it came from, the last cycles, and the rule behind it.
/// The estimate comes from the server (rounding and caps are its job).
class RewardsSection extends ConsumerWidget {
  const RewardsSection({
    super.key,
    required this.accountId,
    required this.cardName,
    required this.hidden,
  });
  final String accountId;
  final String cardName;
  final bool hidden;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final async = ref.watch(cardRewardsProvider(accountId));

    Future<void> edit(RewardRule? rule) async {
      final changed = await showRewardsSheet(
        context,
        accountId: accountId,
        cardName: cardName,
        rule: rule,
      );
      if (changed == true) {
        ref.invalidate(cardRewardsProvider(accountId));
        // The cards list reads the overview for its rule badge and total.
        ref.invalidate(rewardsOverviewProvider);
      }
    }

    final body = switch (async) {
      AsyncData(:final value) when value.rule == null => _SetUp(
        onSetUp: () => edit(null),
      ),
      AsyncData(:final value) => _RewardsCard(
        data: value,
        hidden: hidden,
        onEdit: () => edit(value.rule),
      ),
      AsyncError(:final error) when isOldServer(error) => const InlineMessage(
        icon: LucideIcons.refreshCw,
        message: 'Update the server to see what this card earns.',
      ),
      AsyncError(:final error) => InlineMessage(
        warn: true,
        icon: LucideIcons.cloudOff,
        message: error is ApiException
            ? error.plainMessage
            : "Couldn't load rewards.",
        action: TextButton(
          onPressed: () => ref.invalidate(cardRewardsProvider(accountId)),
          child: const Text('Try again'),
        ),
      ),
      _ => const Skeleton(height: 168, radius: AppRadii.xl),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.xs, 0, 0, AppSpace.s),
          child: Semantics(
            header: true,
            child: Text('Rewards', style: t.titleMedium),
          ),
        ),
        AnimatedSwitcher(
          duration: Motion.of(context, Motion.base),
          switchInCurve: Motion.out,
          child: KeyedSubtree(
            key: ValueKey(
              async.hasValue ? 'data-${async.requireValue.rule != null}' : 'x',
            ),
            child: body,
          ),
        ),
      ],
    );
  }
}

/// No rule yet: an invitation, not an error.
class _SetUp extends StatelessWidget {
  const _SetUp({required this.onSetUp});
  final VoidCallback onSetUp;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Slab(
      tint: RowColors.yellow,
      radius: AppRadii.xl,
      padding: const EdgeInsets.all(AppSpace.l - 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const TileIcon(LucideIcons.gift, size: 44),
          const SizedBox(height: AppSpace.m),
          Text('See what this card earns', style: t.titleMedium),
          const SizedBox(height: AppSpace.xs),
          Text(
            'Add its cashback or points rate and the app works out what each billing cycle earned from your spending.',
            style: t.bodyMedium,
          ),
          const SizedBox(height: AppSpace.m),
          FilledButton(onPressed: onSetUp, child: const Text('Set up rewards')),
        ],
      ),
    );
  }
}

class _RewardsCard extends StatelessWidget {
  const _RewardsCard({
    required this.data,
    required this.hidden,
    required this.onEdit,
  });
  final CardRewards data;
  final bool hidden;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final rule = data.rule!;
    final cycle = data.current;
    final noBilling = data.reason == RewardReason.billingCycleNotSet;

    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (cycle != null && data.hasEstimate) ...[
          Text(
            cycle.isCurrent ? 'Earned this cycle' : cycle.label,
            style: t.bodySmall,
          ),
          HeroFigure(
            text: _money(cycle.value, hidden),
            paise: hidden ? null : cycle.value,
            format: formatPaise,
            style: displayMoney(context, size: 34),
          ),
          if (cycle.isPoints)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                hidden ? '•••• points' : pointsLabel(cycle.earned),
                style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
        ] else if (noBilling)
          const Padding(
            padding: EdgeInsets.only(top: AppSpace.s),
            child: InlineMessage(
              warn: true,
              icon: LucideIcons.calendarX,
              message: 'Set a billing day for this card on the web to see an estimate.',
            ),
          ),
      ],
    );

    final capUsed = cycle?.capUsed(rule.cap);
    final children = <Widget>[
      head,
      if (cycle != null && data.hasEstimate && capUsed != null) ...[
        const SizedBox(height: AppSpace.m),
        _CapBar(cycle: cycle, rule: rule, used: capUsed),
      ],
      if (cycle != null &&
          data.hasEstimate &&
          cycle.byCategory.any((e) => e.earned > 0)) ...[
        const SizedBox(height: AppSpace.m),
        Divider(height: 1, color: c.line2),
        const SizedBox(height: AppSpace.s),
        _Breakdown(cycle: cycle, hidden: hidden),
      ],
      if (data.cycles.length > 1) ...[
        const SizedBox(height: AppSpace.m),
        Divider(height: 1, color: c.line2),
        const SizedBox(height: AppSpace.m),
        CycleBars(cycles: data.cycles, hidden: hidden),
      ],
      const SizedBox(height: AppSpace.m),
      Text(ruleSummary(rule), style: t.bodySmall),
      const SizedBox(height: AppSpace.xs),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: onEdit,
          icon: const Icon(LucideIcons.slidersHorizontal, size: 18),
          label: const Text('Edit rewards'),
        ),
      ),
    ];
    return Slab(
      tint: RowColors.yellow,
      radius: AppRadii.xl,
      padding: const EdgeInsets.all(AppSpace.l - 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

/// How much of the cycle's cap is used: a glow bar that fills, and a pill
/// when nothing more can be earned.
class _CapBar extends StatelessWidget {
  const _CapBar({required this.cycle, required this.rule, required this.used});
  final RewardCycle cycle;
  final RewardRule rule;
  final double used;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final reached = cycle.capReached || used >= 1;
    final percent = (used * 100).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpace.s,
          runSpacing: AppSpace.xs,
          children: [
            Text('Cap ${capWords(rule)}', style: t.bodySmall),
            if (reached)
              const StatusPill(
                icon: LucideIcons.badgeCheck,
                label: 'Cap reached',
                tone: PillTone.warn,
              )
            else
              Text('$percent% used', style: t.bodySmall),
          ],
        ),
        const SizedBox(height: AppSpace.s),
        GlowBar(
          value: used,
          color: RowColors.amber,
          semanticLabel: reached
              ? 'Cap reached for this cycle'
              : '$percent percent of the cap used',
        ),
      ],
    );
  }
}

/// Where the rewards came from, biggest first.
class _Breakdown extends StatelessWidget {
  const _Breakdown({required this.cycle, required this.hidden});
  final RewardCycle cycle;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    // Past this scale the amount drops under the name instead of squeezing it.
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final kind = cycle.isPoints ? RewardKind.points : RewardKind.cashback;
    final rows = [...cycle.byCategory.where((e) => e.earned > 0)]
      ..sort((a, b) => b.earned.compareTo(a.earned));
    String amount(CategoryEarning e) => hidden
        ? '••••'
        : (cycle.isPoints
              ? pointsLabel(e.earned)
              : formatPaise(e.earned.round()));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final e in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: MergeSemantics(
              child: Row(
                crossAxisAlignment: big
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.center,
                children: [
                  CategoryTile(category: e.category, size: 36),
                  const SizedBox(width: AppSpace.m),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(categoryLabel(e.category), style: t.titleSmall),
                        Text(
                          '${rateWords(kind, e.rate)} on ${_money(e.spend, hidden)}',
                          style: t.bodySmall,
                        ),
                        if (big)
                          Text(amount(e), style: moneyStyle(context, size: 15)),
                      ],
                    ),
                  ),
                  if (!big) ...[
                    const SizedBox(width: AppSpace.s),
                    Text(amount(e), style: moneyStyle(context, size: 15)),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// The last cycles side by side, oldest first. Press and slide along them to
/// read each one (a tick marks every change); TalkBack reads them as a list.
class CycleBars extends StatefulWidget {
  const CycleBars({super.key, required this.cycles, required this.hidden});

  /// Newest first, as the server sends them.
  final List<RewardCycle> cycles;
  final bool hidden;

  @override
  State<CycleBars> createState() => _CycleBarsState();
}

class _CycleBarsState extends State<CycleBars> {
  late int _selected = _ordered.length - 1;

  List<RewardCycle> get _ordered => widget.cycles.reversed.toList();

  String _label(RewardCycle c) =>
      c.label.isNotEmpty ? c.label : DateFormat('MMM').format(c.periodEnd);

  void _select(double dx, double width) {
    final n = _ordered.length;
    final i = (dx / width * n).floor().clamp(0, n - 1);
    if (i != _selected) {
      Haptics.select();
      setState(() => _selected = i);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final ordered = _ordered;
    final values = [for (final e in ordered) e.value];
    final fractions = barFractions(values);
    final chosen = ordered[_selected.clamp(0, ordered.length - 1)];
    final spoken = [
      for (final e in ordered)
        '${_label(e)}, ${widget.hidden ? 'amount hidden' : spokenPaise(e.value)}',
    ].join('. ');
    return Semantics(
      label: 'Rewards by billing cycle. $spoken',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpace.s,
            runSpacing: AppSpace.xs,
            children: [
              Text('Last ${ordered.length} cycles', style: t.bodySmall),
              Text(
                '${_label(chosen)}  ${_money(chosen.value, widget.hidden)}',
                style: moneyStyle(context, size: 15),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s),
          LayoutBuilder(
            builder: (context, box) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _select(d.localPosition.dx, box.maxWidth),
              onHorizontalDragUpdate: (d) =>
                  _select(d.localPosition.dx, box.maxWidth),
              child: SizedBox(
                height: 96,
                width: double.infinity,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: 1),
                  duration: Motion.of(
                    context,
                    const Duration(milliseconds: 700),
                  ),
                  curve: Motion.settle,
                  builder: (_, grow, _) => CustomPaint(
                    painter: _BarsPainter(
                      fractions: fractions,
                      selected: _selected,
                      grow: grow,
                      bar: RowColors.amber,
                      dim: c.ink.withValues(alpha: 0.14),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpace.xs),
          Row(
            children: [
              for (final (i, e) in ordered.indexed)
                Expanded(
                  child: Text(
                    _label(e),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.bodySmall?.copyWith(
                      fontWeight: i == _selected
                          ? FontWeight.w700
                          : FontWeight.w400,
                      color: i == _selected ? c.ink : c.ink2,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({
    required this.fractions,
    required this.selected,
    required this.grow,
    required this.bar,
    required this.dim,
  });
  final List<double> fractions;
  final int selected;
  final double grow;
  final Color bar;
  final Color dim;

  @override
  void paint(Canvas canvas, Size size) {
    final n = fractions.length;
    if (n == 0) return;
    final slot = size.width / n;
    final w = (slot * 0.5).clamp(18.0, 56.0);
    for (var i = 0; i < n; i++) {
      final h = size.height * fractions[i] * grow;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(slot * i + (slot - w) / 2, size.height - h, w, h),
        const Radius.circular(8),
      );
      final on = i == selected;
      canvas.drawRRect(rect, Paint()..color = on ? bar : dim);
      if (on && h > 0) {
        canvas.drawRRect(
          rect,
          Paint()
            ..color = bar.withValues(alpha: 0.5)
            ..maskFilter = const MaskFilter.blur(BlurStyle.outer, 8),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.selected != selected ||
      old.grow != grow ||
      old.fractions != fractions ||
      old.bar != bar ||
      old.dim != dim;
}

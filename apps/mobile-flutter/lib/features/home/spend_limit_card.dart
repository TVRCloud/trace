import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/money.dart';
import '../../core/spend_limit.dart';
import '../../core/streak.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'streak_widgets.dart';

/// Where today's spend sits against its limit. Drives the ring colour, the
/// glow of the slab and the one-off pulse when the level goes up.
enum LimitLevel {
  ok,
  near,
  over;

  Color color(BuildContext context) => switch (this) {
    LimitLevel.ok => context.colors.income,
    LimitLevel.near => RowColors.amber,
    LimitLevel.over => context.colors.expense,
  };

  static LimitLevel of(LimitBar bar, int alertAt) {
    if (bar.over) return LimitLevel.over;
    return (bar.percent ?? 0) >= alertAt ? LimitLevel.near : LimitLevel.ok;
  }
}

/// Home card for the daily and weekly spend limit: a gauge for how much of
/// the limit is gone, how much is left (counting up), and what is safe to
/// spend a day. Tap opens the Spend limit screen in Plan, where the limit is
/// changed (Home never edits it). With a [streak] it ends in a line
/// for the run of kept days; tapping that line calls [onStreakTap].
///
/// [limit] null means the server supports limits but none is set: the card
/// is a single prompt row. (An older server sends nothing and Home does not
/// build this card at all.)
class SpendLimitCard extends StatelessWidget {
  const SpendLimitCard({
    super.key,
    required this.limit,
    required this.hidden,
    required this.onTap,
    this.streak,
    this.onStreakTap,
  });
  final SpendLimit? limit;
  final bool hidden;
  final VoidCallback onTap;
  final Streak? streak;
  final VoidCallback? onStreakTap;

  String _money(int paise) => hidden ? '••••' : formatRupees(paise);

  @override
  Widget build(BuildContext context) {
    final l = limit;
    if (l == null || !l.hasAnyLimit) {
      return _PromptRow(
        icon: LucideIcons.gauge,
        color: context.colors.income,
        title: 'Set a daily limit',
        subtitle: 'See how much is left to spend today',
        onTap: onTap,
      );
    }
    if (l.paused || l.lead == null) {
      final until = l.pausedUntil?.toLocal();
      final held = streak != null && streak!.current > 0
          ? ' · streak held at ${streak!.current}'
          : '';
      return _PromptRow(
        icon: LucideIcons.pause,
        color: context.colors.ink3,
        title: 'Spend limit paused',
        subtitle: until == null
            ? 'Open spend limit'
            : 'Back on ${DateFormat('EEE d MMM').format(until)}$held',
        onTap: onTap,
      );
    }
    return _ActiveCard(
      limit: l,
      hidden: hidden,
      money: _money,
      onTap: onTap,
      streak: streak,
      onStreakTap: onStreakTap,
    );
  }
}

/// The two quiet states (nothing set, paused): one slab row with an icon
/// disc in the state colour.
class _PromptRow extends StatelessWidget {
  const _PromptRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Slab(
      onTap: onTap,
      tint: color,
      semanticLabel: '$title. $subtitle',
      child: Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.16),
            ),
            child: SizedBox(
              width: AppSizes.tile,
              height: AppSizes.tile,
              child: Icon(icon, size: 20, color: color),
            ),
          ),
          const SizedBox(width: AppSpace.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.titleSmall),
                const SizedBox(height: 2),
                Text(subtitle, style: t.bodySmall?.copyWith(color: c.ink2)),
              ],
            ),
          ),
          Icon(LucideIcons.chevronRight, size: 18, color: c.ink3),
        ],
      ),
    );
  }
}

class _ActiveCard extends StatefulWidget {
  const _ActiveCard({
    required this.limit,
    required this.hidden,
    required this.money,
    required this.onTap,
    this.streak,
    this.onStreakTap,
  });
  final SpendLimit limit;
  final bool hidden;
  final String Function(int) money;
  final VoidCallback onTap;
  final Streak? streak;
  final VoidCallback? onStreakTap;

  @override
  State<_ActiveCard> createState() => _ActiveCardState();
}

class _ActiveCardState extends State<_ActiveCard>
    with SingleTickerProviderStateMixin {
  // One breath of the ring when spending crosses the alert level or the
  // limit. Only on a change seen while the card is on screen, never on the
  // first paint, so opening Home never buzzes.
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 620),
  );

  LimitLevel _levelOf(SpendLimit l) => LimitLevel.of(l.lead!.bar, l.alertAt);

  @override
  void didUpdateWidget(_ActiveCard old) {
    super.didUpdateWidget(old);
    final before = old.limit.lead == null ? null : _levelOf(old.limit);
    final now = _levelOf(widget.limit);
    if (before != null && now.index > before.index) {
      Haptics.warn();
      if (!Motion.reduced(context)) _pulse.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final limit = widget.limit;
    final money = widget.money;
    final hidden = widget.hidden;
    final lead = limit.lead!;
    final bar = lead.bar;
    final level = _levelOf(limit);
    final over = level == LimitLevel.over;
    final tone = level.color(context);
    final percent = bar.percent ?? 0;
    final fraction = (bar.limit ?? 0) == 0 ? 0.0 : bar.spent / bar.limit!;
    final left = bar.left ?? 0;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;

    final headline = over ? '${money(-left)} over' : '${money(left)} left';
    final window = lead.window == 'today' ? 'Today' : 'This week';
    final weekLine = lead.window == 'today' && limit.week.hasLimit
        ? (limit.week.over
              ? '${money(-(limit.week.left ?? 0))} over this week'
              : '${money(limit.week.left ?? 0)} left this week')
        : null;
    final spoken = hidden
        ? 'Spend limit, amounts hidden'
        : '$headline ${lead.window}. Spent ${spokenPaise(bar.spent)} of ${spokenPaise(bar.limit ?? 0)}.'
              '${weekLine == null ? '' : ' $weekLine.'}'
              '${limit.safeToSpend == null ? '' : ' Safe to spend ${spokenPaise(limit.safeToSpend!)} a day.'}'
              '${widget.streak == null ? '' : ' ${streakSpoken(widget.streak!)}'}';

    final figureStyle = moneyStyle(
      context,
      size: 30,
      color: over ? c.expense : c.ink,
    );
    final Widget figure = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: BlurSwitcher(
        child: hidden
            ? Text(headline, key: const ValueKey('hidden'), style: figureStyle)
            : AnimatedMoney(
                key: const ValueKey('count'),
                paise: over ? -left : left,
                style: figureStyle,
                format: (p) => over
                    ? '${formatRupees(p)} over'
                    : '${formatRupees(p)} left',
              ),
      ),
    );

    // The ring holds what is gone (a percent, or an alert mark once over);
    // the words beside it carry the same state, so colour is never alone.
    final ring = AnimatedBuilder(
      animation: _pulse,
      builder: (_, child) => Transform.scale(
        scale: 1 + 0.07 * math.sin(math.pi * _pulse.value),
        child: child,
      ),
      child: ProgressRing(
        value: hidden ? 0 : fraction,
        color: tone,
        size: 76,
        stroke: 7,
        child: hidden
            ? Icon(LucideIcons.eyeOff, size: 18, color: c.ink3)
            : over
            ? Icon(LucideIcons.triangleAlert, size: 22, color: tone)
            : SizedBox(
                width: 50,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$percent%',
                    style: moneyStyle(
                      context,
                      size: 15,
                      weight: FontWeight.w700,
                    ).copyWith(height: 1),
                  ),
                ),
              ),
      ),
    );

    final detail = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(window, style: t.bodySmall?.copyWith(color: c.ink2)),
        const SizedBox(height: 2),
        figure,
        const SizedBox(height: 2),
        Text(
          'Spent ${money(bar.spent)} of ${money(bar.limit ?? 0)}',
          style: t.bodyMedium?.copyWith(color: c.ink2),
        ),
      ],
    );

    final footer = [
      ?weekLine,
      if (limit.safeToSpend case final safe?)
        'Safe to spend ${money(safe)} a day this month',
    ];

    return Slab(
      onTap: widget.onTap,
      tint: tone,
      semanticLabel: spoken,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (large) ...[
            ring,
            const SizedBox(height: AppSpace.m),
            detail,
          ] else
            Row(
              children: [
                ring,
                const SizedBox(width: AppSpace.gutter),
                Expanded(child: detail),
              ],
            ),
          if (footer.isNotEmpty) ...[
            const SizedBox(height: AppSpace.m),
            for (final (i, line) in footer.indexed) ...[
              if (i > 0) const SizedBox(height: 2),
              Text(line, style: t.bodySmall?.copyWith(color: c.ink2)),
            ],
          ],
          if (widget.streak case final st? when widget.onStreakTap != null) ...[
            const SizedBox(height: AppSpace.m),
            StreakStrip(streak: st, onTap: widget.onStreakTap!),
          ],
        ],
      ),
    );
  }
}

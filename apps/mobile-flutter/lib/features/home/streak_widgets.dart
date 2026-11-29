import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/streak.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/sheets.dart';
import '../../theme/tokens.dart';

/// The streak colour: the flame. Used for graphics only; words stay in ink.
Color streakColor(BuildContext context) => context.colors.amber;

String _daysLine(Streak s) => s.current == 1 ? '1 day' : '${s.current} days';

/// What a screen reader hears for the streak.
String streakSpoken(Streak s) {
  final what = s.mode == StreakMode.underLimit ? 'under your daily limit' : 'with no spending';
  final base = s.current == 0 ? 'No streak yet.' : 'Streak: ${_daysLine(s)} $what.';
  return '$base Best ${s.best}.${s.frozen ? ' Held while the limit is paused.' : ''}';
}

/// One line at the foot of the limit card: the flame, the run in days, the
/// best, and the last week as seven capsules that grow in one after another.
/// Tap opens the full streak. A new milestone (7, 14, 30, 60, 90 days) gets
/// one confetti burst and a haptic, once per milestone.
class StreakStrip extends ConsumerStatefulWidget {
  const StreakStrip({super.key, required this.streak, required this.onTap});
  final Streak streak;
  final VoidCallback onTap;

  @override
  ConsumerState<StreakStrip> createState() => _StreakStripState();
}

class _StreakStripState extends ConsumerState<StreakStrip> with SingleTickerProviderStateMixin {
  late final AnimationController _grow = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  int _burst = 0;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) {
      return;
    }
    _started = true;
    if (Motion.reduced(context)) {
      _grow.value = 1;
    } else {
      _grow.forward();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _celebrate());
  }

  @override
  void didUpdateWidget(StreakStrip old) {
    super.didUpdateWidget(old);
    if (old.streak.current != widget.streak.current) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _celebrate());
    }
  }

  void _celebrate() {
    if (!mounted) {
      return;
    }
    final s = widget.streak;
    final done = ref.read(streakCelebratedProvider);
    final reached = s.reachedMilestone;
    if (s.frozen || reached == 0 || reached <= done) {
      return;
    }
    ref.read(streakCelebratedProvider.notifier).set(reached);
    Haptics.success();
    setState(() => _burst++);
  }

  @override
  void dispose() {
    _grow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final s = widget.streak;
    final tone = streakColor(context);
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final headline = s.current == 0 ? 'No streak yet' : '${_daysLine(s)} in a row';
    final sub = s.frozen
        ? 'Held while paused · best ${s.best}'
        : s.current == 0
        ? (s.mode == StreakMode.underLimit ? 'Stay within your limit today' : 'Spend nothing today')
        : 'Best ${s.best}';
    final label = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          s.frozen ? LucideIcons.pause : LucideIcons.flame,
          size: 20,
          color: s.current == 0 && !s.frozen ? c.ink3 : tone,
        ),
        const SizedBox(width: AppSpace.s),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(headline, style: t.titleSmall),
              Text(sub, style: t.bodySmall?.copyWith(color: c.ink2)),
            ],
          ),
        ),
      ],
    );
    final capsules = _Capsules(days: s.days.sublist(s.days.length - 7), grow: _grow, tone: tone);

    return ConfettiBurst(
      trigger: _burst,
      child: Semantics(
        button: true,
        label: streakSpoken(s),
        excludeSemantics: true,
        onTap: widget.onTap,
        child: Pressable(
          scale: 0.97,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              Haptics.select();
              widget.onTap();
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: AppSizes.tapTarget),
              child: large
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        label,
                        const SizedBox(height: AppSpace.s),
                        capsules,
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(child: label),
                        const SizedBox(width: AppSpace.m),
                        capsules,
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The last seven days as capsules: kept days are filled, over days faint,
/// today has an outline. They grow from the bottom, one after another.
class _Capsules extends StatelessWidget {
  const _Capsules({required this.days, required this.grow, required this.tone});
  final List<StreakDay> days;
  final Animation<double> grow;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: grow,
        builder: (_, _) => Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (i, d) in days.indexed) ...[
              if (i > 0) const SizedBox(width: 5),
              _Capsule(
                value: Curves.easeOutCubic.transform(Interval(i * 0.09, 0.4 + i * 0.1).transform(grow.value)),
                fill: !d.counted
                    ? c.ink.withValues(alpha: 0.06)
                    : d.kept
                    ? tone
                    : c.ink.withValues(alpha: 0.16),
                height: d.counted ? 24 : 12,
                outline: d.today ? c.ink : null,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Capsule extends StatelessWidget {
  const _Capsule({required this.value, required this.fill, required this.height, this.outline});
  final double value;
  final Color fill;
  final double height;
  final Color? outline;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 6 + (height - 6) * value,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(4),
        border: outline == null ? null : Border.all(color: outline!, width: 1.5),
      ),
    );
  }
}

/// Opens the full streak: a ring toward the next milestone with the run in
/// the middle, the best, and the last five weeks as a calendar.
Future<void> showStreakSheet(BuildContext context, Streak streak) {
  return showAppSheet<void>(context, builder: (_) => StreakSheet(streak: streak));
}

class StreakSheet extends StatefulWidget {
  const StreakSheet({super.key, required this.streak});
  final Streak streak;

  @override
  State<StreakSheet> createState() => _StreakSheetState();
}

class _StreakSheetState extends State<StreakSheet> {
  int _burst = 0;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final s = widget.streak;
    final tone = streakColor(context);
    final next = s.nextMilestone;
    final toGo = next == null ? null : next - s.current;
    final rule = s.mode == StreakMode.underLimit
        ? 'A day counts when you spend no more than your daily limit. A day with no spending counts too.'
        : 'A day counts when you spend nothing. Set a daily limit to count days under it instead.';

    return Column(
      children: [
        SheetHeader(
          title: 'Streak',
          leading: SheetAction('Done', onPressed: () => Navigator.of(context).maybePop()),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, AppSpace.xl),
            children: [
              Entrance(
                child: Center(
                  child: ConfettiBurst(
                    trigger: _burst,
                    child: Semantics(
                      button: true,
                      label: streakSpoken(s),
                      excludeSemantics: true,
                      onTap: () {},
                      child: Pressable(
                        scale: 0.97,
                        child: GestureDetector(
                          onTap: () {
                            Haptics.success();
                            setState(() => _burst++);
                          },
                          child: ProgressRing(
                            value: s.current == 0 ? 0 : s.progressToNext,
                            color: tone,
                            size: 168,
                            stroke: 10,
                            child: SizedBox(
                              width: 118,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      s.frozen ? LucideIcons.pause : LucideIcons.flame,
                                      size: 24,
                                      color: s.current == 0 && !s.frozen ? c.ink3 : tone,
                                    ),
                                    _CountUp(value: s.current, style: displayMoney(context, size: 52)),
                                    Text(s.unit, style: t.bodyMedium?.copyWith(color: c.ink2)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.m),
              Entrance(
                index: 1,
                child: Column(
                  children: [
                    Text(
                      s.current == 0
                          ? (s.mode == StreakMode.underLimit
                                ? 'Stay within your limit today to start one'
                                : 'Spend nothing today to start one')
                          : s.caption,
                      textAlign: TextAlign.center,
                      style: t.titleSmall,
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      [
                        if (s.frozen) 'Held while your limit is paused',
                        'Best ${s.best} ${s.best == 1 ? 'day' : 'days'}',
                        if (toGo != null && !s.frozen) '$toGo more to reach $next',
                      ].join(' · '),
                      textAlign: TextAlign.center,
                      style: t.bodyMedium?.copyWith(color: c.ink2),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.l),
              Entrance(
                index: 2,
                child: _Calendar(streak: s, tone: tone),
              ),
              const SizedBox(height: AppSpace.m),
              Entrance(
                index: 3,
                child: Text(rule, style: t.bodySmall?.copyWith(color: c.ink2)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// An integer that counts up to its value.
class _CountUp extends StatelessWidget {
  const _CountUp({required this.value, required this.style});
  final int value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.toDouble()),
      duration: Motion.of(context, const Duration(milliseconds: 900)),
      curve: Curves.easeOutExpo,
      builder: (_, v, _) => Text('${v.round()}', style: style),
    );
  }
}

/// The last five weeks, one disc per day, in week rows (Monday first).
/// Kept days are filled with a check, over days outlined with a cross, days
/// before there is any history a faint dot, today ringed.
class _Calendar extends StatelessWidget {
  const _Calendar({required this.streak, required this.tone});
  final Streak streak;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final days = streak.days;
    final lead = days.first.day.weekday - 1;
    final cells = <StreakDay?>[...List<StreakDay?>.filled(lead, null), ...days];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    const weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final range = '${DateFormat('d MMM').format(days.first.day)} to ${DateFormat('d MMM').format(days.last.day)}';
    return Semantics(
      label: 'Last five weeks, $range: ${streak.keptInCalendar} days kept, ${streak.brokenInCalendar} over.',
      excludeSemantics: true,
      child: Column(
        children: [
          Row(
            children: [
              for (final w in weekdays)
                Expanded(
                  child: Center(
                    child: Text(w, style: t.bodySmall?.copyWith(color: c.ink3)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpace.s),
          for (var r = 0; r < cells.length ~/ 7; r++)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.s),
              child: Row(
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: Center(
                        child: cells[r * 7 + i] == null
                            ? const SizedBox(height: 32)
                            : _DayDisc(day: cells[r * 7 + i]!, tone: tone, index: r * 7 + i),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _DayDisc extends StatelessWidget {
  const _DayDisc({required this.day, required this.tone, required this.index});
  final StreakDay day;
  final Color tone;
  final int index;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final Widget disc;
    if (!day.counted) {
      disc = Center(
        child: DecoratedBox(
          decoration: BoxDecoration(shape: BoxShape.circle, color: c.ink.withValues(alpha: 0.1)),
          child: const SizedBox(width: 6, height: 6),
        ),
      );
    } else if (day.kept) {
      // Quiet for the days behind, solid for today, so the eye lands on now.
      disc = DecoratedBox(
        decoration: BoxDecoration(shape: BoxShape.circle, color: day.today ? tone : tone.withValues(alpha: 0.2)),
        child: Icon(LucideIcons.check, size: 16, color: day.today ? AppFixed.nearBlack : c.ink),
      );
    } else {
      disc = DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: c.ink3, width: 1.5),
        ),
        child: Icon(LucideIcons.x, size: 14, color: c.ink3),
      );
    }
    // Pop in along the calendar, a diagonal sweep that finishes in half a second.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: Motion.reduced(context) ? 1 : 0, end: 1),
      duration: Motion.of(context, Duration(milliseconds: 260 + 8 * index)),
      curve: Motion.settle,
      builder: (_, v, child) => Opacity(
        opacity: v,
        child: Transform.scale(scale: 0.6 + 0.4 * v, child: child),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: day.today ? Border.all(color: c.ink, width: 2) : null,
        ),
        child: Padding(
          padding: EdgeInsets.all(day.today ? 2 : 0),
          child: SizedBox(width: day.today ? 28 : 32, height: day.today ? 28 : 32, child: disc),
        ),
      ),
    );
  }
}

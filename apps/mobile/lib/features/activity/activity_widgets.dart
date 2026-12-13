import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/skeleton.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// "3 payments to review": a quiet card at the top of the list that opens Review over the tabs. The count is a
/// warm accent token so it reads at a glance without shouting.
class ActivityReviewNudge extends StatelessWidget {
  const ActivityReviewNudge({super.key, required this.count, required this.onTap});
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final label = count == 1 ? '1 payment to review' : '$count payments to review';
    return Semantics(
      button: true,
      label: label,
      hint: 'Opens Review',
      excludeSemantics: true,
      child: Pressable(
        scale: 0.98,
        child: Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              Haptics.select();
              onTap();
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AppSpace.m, AppSpace.m, AppSpace.m, AppSpace.m),
              child: Row(
                children: [
                  Container(
                    constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.s),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.hero.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                    ),
                    child: Pop(
                      value: count,
                      child: Text(
                        '$count',
                        style: moneyStyle(context, size: 15, weight: FontWeight.w800, color: c.link),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpace.m),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: t.titleSmall),
                        Text('Check them before they count', style: t.bodySmall),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpace.s),
                  Icon(LucideIcons.chevronRight, size: 18, color: c.ink3),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The round date button beside the filter pills; an accent ring and dot while a date range is on.
class ActivityRoundFilterButton extends StatelessWidget {
  const ActivityRoundFilterButton({super.key, required this.icon, required this.tooltip, required this.on, required this.onTap});
  final IconData icon;
  final String tooltip;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: on,
      label: tooltip,
      excludeSemantics: true,
      child: Tooltip(
        message: tooltip,
        child: Pressable(
          scale: 0.9,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              Haptics.select();
              onTap();
            },
            child: SizedBox.square(
              dimension: AppSizes.tapTarget,
              child: Center(
                child: AnimatedContainer(
                  duration: Motion.of(context, Motion.base),
                  curve: Motion.settle,
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: on ? c.hero.withValues(alpha: 0.18) : Color.alphaBlend(c.card2, c.bg),
                    border: Border.all(color: on ? c.hero : Colors.transparent, width: 1.5),
                  ),
                  child: Icon(icon, size: 17, color: on ? c.link : c.ink2),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Switches the list to this phone's capture log and back. On, it reads as a pressed key with a close mark.
class ActivityCapturesPill extends StatelessWidget {
  const ActivityCapturesPill({super.key, required this.on, required this.onTap});
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: on,
      label: 'Captures',
      hint: on ? 'Back to transactions' : "Show this phone's capture log",
      excludeSemantics: true,
      child: Pressable(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            Haptics.select();
            onTap();
          },
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.base),
            curve: Motion.settle,
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.fromLTRB(AppSpace.m, 6, AppSpace.m, 6),
            decoration: BoxDecoration(
              color: on ? c.ink : Color.alphaBlend(c.card2, c.bg),
              borderRadius: BorderRadius.circular(AppRadii.pill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    'Captures',
                    overflow: TextOverflow.ellipsis,
                    style: t.labelLarge?.copyWith(color: on ? c.bg : c.ink, fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                ),
                if (on) ...[const SizedBox(width: AppSpace.xs), Icon(LucideIcons.x, size: 16, color: c.bg)],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Loading placeholder shaped like a day header plus a grouped card.
class ActivityRowsSkeleton extends StatelessWidget {
  const ActivityRowsSkeleton({super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpace.l),
    child: SkeletonRegion(
      label: 'Loading transactions',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The day header, then its rows.
          SkeletonText(style: Theme.of(context).textTheme.titleSmall, widths: const [0.25]),
          const SizedBox(height: AppSpace.s),
          const SkeletonListRow(count: 4),
        ],
      ),
    ),
  );
}

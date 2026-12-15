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

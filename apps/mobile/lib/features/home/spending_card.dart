import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/category_style.dart';
import '../../core/money.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/sheet_surface.dart';
import '../../shared/widgets/tiles.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// Bar thickness, gap between its pieces, widest the amount column may grow.
const _barHeight = 10.0;
const _barGap = 3.0;
const _amountMaxWidth = 150.0;

/// "Spent this month": the figure on the left under its caption, a stacked
/// proportion bar coloured by category (segments grow in one after another),
/// then the top categories, each with its share under the amount. Amounts
/// mask when the balance is hidden.
class SpendingCard extends StatelessWidget {
  const SpendingCard({super.key, required this.byCategory, required this.hidden, this.maxRows = 4});
  final List<({String category, int total})> byCategory;
  final bool hidden;
  final int maxRows;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final total = byCategory.fold<int>(0, (s, e) => s + e.total);
    if (total <= 0) return const SizedBox.shrink();
    final top = byCategory.take(maxRows).toList();
    final rest = total - top.fold<int>(0, (s, e) => s + e.total);
    final lead = categoryStyle(top.first.category).color;

    final content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Spent this month', style: t.bodyMedium),
          const SizedBox(height: AppSpace.xs),
          HeroFigure(
            text: hidden ? '••••' : formatRupees(total),
            paise: hidden ? null : total,
            format: formatRupees,
            style: moneyFor(context, MoneySize.large),
          ),
          const SizedBox(height: AppSpace.m),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.pill),
            child: SizedBox(
              height: _barHeight,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: Motion.of(context, Motion.slow),
                curve: Motion.settle,
                builder: (_, v, _) => Row(
                  children: [
                    for (final (i, e) in top.indexed) ...[
                      if (i > 0) const SizedBox(width: _barGap),
                      Expanded(
                        flex: (e.total * 1000 ~/ total).clamp(1, 1000),
                        child: _Seg(color: categoryStyle(e.category).color, grow: v),
                      ),
                    ],
                    if (rest > 0) ...[
                      const SizedBox(width: _barGap),
                      Expanded(
                        flex: (rest * 1000 ~/ total).clamp(1, 1000),
                        child: _Seg(color: c.ink3.withValues(alpha: 0.45), grow: v),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpace.s),
          for (final e in top)
            _Row(
              tile: CategoryTile(category: e.category, size: AppSizes.tileSm),
              label: categoryLabel(e.category),
              total: e.total,
              share: e.total * 100 / total,
              hidden: hidden,
            ),
          if (rest > 0)
            _Row(
              tile: DecoratedBox(
                decoration: BoxDecoration(shape: BoxShape.circle, color: c.ink3.withValues(alpha: 0.16)),
                child: SizedBox(
                  width: AppSizes.tileSm,
                  height: AppSizes.tileSm,
                  child: Icon(LucideIcons.ellipsis, size: 18, color: c.ink2),
                ),
              ),
              label: 'Everything else',
              total: rest,
              share: rest * 100 / total,
              hidden: hidden,
            ),
        ],
    );
    // On a sheet it is a `card2` group like the Accounts group below it (re-audit R14: white on white was a faint edge
    // in light); on a page it stays the Slab.
    if (SheetSurfaceScope.of(context)) {
      return Card2GroupScope(
        child: Material(
          color: SheetSurfaceScope.groupColor(context),
          shape:
              SheetSurfaceScope.groupShape(context) ?? RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.lg)),
          clipBehavior: Clip.antiAlias,
          child: Padding(padding: const EdgeInsets.all(AppSpace.gutter), child: content),
        ),
      );
    }
    return Slab(tint: lead, child: content);
  }
}

/// One category line: tile, name, then the amount with its share beneath,
/// both right-aligned so the column reads straight down.
class _Row extends StatelessWidget {
  const _Row({required this.tile, required this.label, required this.total, required this.share, required this.hidden});
  final Widget tile;
  final String label;
  final int total;
  final double share;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final pct = share > 0 && share < 1 ? '<1%' : '${share.round()}%';
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s),
        child: Row(
          children: [
            tile,
            const SizedBox(width: AppSpace.m),
            Expanded(child: Text(label, style: rowTitleStyle(context), maxLines: 1, overflow: TextOverflow.ellipsis)),
            const SizedBox(width: AppSpace.m),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _amountMaxWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // Shrinks instead of overflowing at large text sizes.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerEnd,
                    child: Text(
                      hidden ? '••••' : formatRupees(total),
                      textAlign: TextAlign.end,
                      style: moneyFor(context, MoneySize.row),
                    ),
                  ),
                  Text(pct, style: t.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Seg extends StatelessWidget {
  const _Seg({required this.color, required this.grow});
  final Color color;
  final double grow;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: FractionallySizedBox(
      widthFactor: grow,
      child: DecoratedBox(
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(AppRadii.pill)),
        child: const SizedBox.expand(),
      ),
    ),
  );
}

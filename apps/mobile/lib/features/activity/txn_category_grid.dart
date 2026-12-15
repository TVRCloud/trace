import 'package:flutter/material.dart';
import '../../core/api/models.dart';
import '../../core/category_style.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/skeleton.dart';
import '../../theme/tokens.dart';
import 'txn_entry_panel.dart';

/// Category picker as a grid of tiles: the glyph on its own colour, a ring
/// and a small lift on the chosen one, a haptic tick. A last "Custom" tile
/// opens a text field for anything not in [options]. [controller] holds the
/// category (the same value the server stores).
class CategoryGrid extends StatelessWidget {
  const CategoryGrid({
    super.key,
    required this.categories,
    required this.selectedId,
    required this.onChanged,
    this.enabled = true,
  });
  final List<Category> categories;
  final String? selectedId;
  final ValueChanged<Category> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final cols = large ? 3 : 4;
    const gap = AppSpace.s;
    return Semantics(
      container: true,
      label: 'Category',
      child: LayoutBuilder(
        builder: (_, box) {
          final w = (box.maxWidth - gap * (cols - 1)) / cols;
          return Wrap(
            spacing: gap,
            runSpacing: AppSpace.m,
            children: [
              for (final cat in categories)
                SizedBox(
                  width: w,
                  child: _CategoryTileButton(
                    label: cat.name,
                    style: categoryStyleOf(cat),
                    selected: cat.id == selectedId,
                    onTap: enabled
                        ? () {
                            Haptics.select();
                            onChanged(cat);
                          }
                        : null,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// The grid while the categories load: the same columns, gaps and tile height (52 token, 6, one label line), in rows
/// of [tiles] placeholders, so the sheet below it does not move when the real tiles arrive.
class CategoryGridSkeleton extends StatelessWidget {
  const CategoryGridSkeleton({super.key, this.tiles = 12});
  final int tiles;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final cols = large ? 3 : 4;
    const gap = AppSpace.s;
    final label = Theme.of(context).textTheme.labelSmall;
    return SkeletonRegion(
      label: 'Loading categories',
      child: LayoutBuilder(
        builder: (_, box) {
          final w = (box.maxWidth - gap * (cols - 1)) / cols;
          return Wrap(
            spacing: gap,
            runSpacing: AppSpace.m,
            children: [
              for (var i = 0; i < tiles; i++)
                SizedBox(
                  width: w,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SkeletonBox(width: 52, height: 52, radius: 26),
                      const SizedBox(height: 6),
                      SizedBox(height: skeletonLineHeight(context, label), child: Center(child: SkeletonBox(width: w * 0.6, height: 8, radius: 4))),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _CategoryTileButton extends StatelessWidget {
  const _CategoryTileButton({required this.label, required this.style, required this.selected, required this.onTap});
  final String label;
  final CategoryStyle style;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final light = context.brightness == Brightness.light;
    final tone = style.color;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Pressable(
        scale: 0.94,
        enabled: onTap != null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedScale(
                scale: selected ? 1.06 : 1,
                duration: Motion.of(context, Motion.base),
                curve: Motion.settle,
                child: AnimatedContainer(
                  duration: Motion.of(context, Motion.base),
                  curve: Motion.settle,
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: tone.withValues(alpha: selected ? (light ? 0.24 : 0.34) : (light ? 0.12 : 0.18)),
                    border: Border.all(color: selected ? tone : Colors.transparent, width: 2),
                  ),
                  child: Icon(style.icon, size: 24, color: tone),
                ),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: AnimatedDefaultTextStyle(
                  duration: Motion.of(context, Motion.fast),
                  style: t.labelSmall!.copyWith(
                    color: selected ? c.ink : c.ink2,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                  child: Text(label, maxLines: 1),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A rounded chip that shows one value and opens its picker (account, date).
class InfoChip extends StatelessWidget {
  const InfoChip({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.semanticLabel,
    this.trailing,
    this.fill,
    this.detail,
  });
  final IconData icon;
  final String label;

  /// A quieter second part after the label (an account's "HDFC · •• 4321").
  final String? detail;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final Widget? trailing;

  /// The chip's own colour; card2 when null. Inside an [EntryPanel] it is the card colour so it lifts off the panel.
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: onTap != null,
      label: semanticLabel ?? label,
      excludeSemantics: true,
      onTap: onTap,
      child: Pressable(
        scale: 0.96,
        enabled: onTap != null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap == null
              ? null
              : () {
                  Haptics.select();
                  onTap!();
                },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.fieldTarget),
            child: DecoratedBox(
              // A picker trigger: its outline holds 3:1 on every surface (WCAG 1.4.11).
              decoration: BoxDecoration(
                color: fill ?? c.card2,
                borderRadius: BorderRadius.circular(AppRadii.pill),
                border: Border.all(color: c.fieldBorder),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.m, vertical: AppSpace.s),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 16, color: c.ink2),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text.rich(
                        TextSpan(
                          text: label,
                          children: [
                            if (detail != null)
                              TextSpan(
                                text: '  $detail',
                                style: t.bodySmall?.copyWith(color: c.ink2),
                              ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.labelLarge,
                      ),
                    ),
                    if (trailing != null) ...[const SizedBox(width: 6), trailing!],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

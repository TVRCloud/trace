import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import '../liquid_glass.dart';
import '../motion.dart';
import 'dock_tab.dart';
import 'dock_tab_button.dart';
import 'new_entry_button.dart';

/// The tabs on wide windows: a glass column floating at the left edge, vertically centred, with the same four tabs
/// (icon and name), the Review badge and a tinted pill that slides to the active one. Tap only (there is no
/// scrubbing: a column has no room for it). It scrolls on its own when the window is shorter than the column (a phone
/// on its side). The New entry button sits under it.
class SideRail extends StatelessWidget {
  const SideRail({super.key, required this.index, required this.reviewCount, required this.onSelect});
  final int index;
  final int reviewCount;
  final ValueChanged<int> onSelect;

  static const _pad = 6.0;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final column = SizedBox(
      width: AppLayout.railWidth,
      height: AppLayout.railTab * dockTabs.length + _pad * 2,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadii.xl),
          // The soft tier: the bar's large shadow drops 14dp, which on a tall column reads as a slab under it.
          boxShadow: AppShadows.sm(context.brightness),
        ),
        child: LiquidGlass(
          blur: 24,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.xl)),
          child: Padding(
            padding: const EdgeInsets.all(_pad),
            child: Stack(
              children: [
                AnimatedPositioned(
                  duration: Motion.of(context, Motion.base),
                  curve: Motion.settle,
                  left: 0,
                  right: 0,
                  top: index * AppLayout.railTab,
                  height: AppLayout.railTab,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadii.lg),
                      color: c.ink.withValues(alpha: context.brightness == Brightness.light ? 0.08 : 0.14),
                    ),
                  ),
                ),
                for (final (i, t) in dockTabs.indexed)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: i * AppLayout.railTab,
                    height: AppLayout.railTab,
                    child: DockTabButton(
                      label: t.label,
                      icon: i == index ? t.selected : t.icon,
                      selected: i == index,
                      showLabel: true,
                      badge: tabBadgeText(t.label, reviewCount),
                      semantics: tabSemantics(t.label, reviewCount),
                      onTap: () => onSelect(i),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    return SafeArea(
      right: false,
      child: SizedBox(
        width: AppLayout.railWidth + AppLayout.railInset * 2,
        child: Semantics(
          container: true,
          explicitChildNodes: true,
          label: 'Tab bar',
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppLayout.railInset),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [column, const SizedBox(height: AppSpace.m), const NewEntryButton()],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

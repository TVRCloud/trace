import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import '../haptics.dart';
import '../motion.dart';
import 'collapsed_pill.dart';
import 'dock_tab.dart';
import 'dock_tabs.dart';
import 'glass_capsule.dart';
import 'new_entry_button.dart';

/// The phone's navigation dock: a floating glass capsule holding the four tab icons with the round New entry
/// button beside it. While [collapsed] the capsule morphs (250 ms, ease-out) into a small pill on the left showing
/// the selected tab's icon and name, and the button shrinks. One glass, one blur: the same capsule changes size, the
/// icons and the pill cross-fade inside it. The tabs stay in the tree while collapsed so the lens keeps its place.
class Dock extends StatelessWidget {
  const Dock({
    super.key,
    required this.index,
    required this.reviewCount,
    required this.collapsed,
    required this.onSelect,
    required this.onExpand,
  });
  final int index;
  final int reviewCount;
  final bool collapsed;
  final ValueChanged<int> onSelect;
  final VoidCallback onExpand;

  static const morph = Duration(milliseconds: 250);

  @override
  Widget build(BuildContext context) {
    final tab = dockTabs[index];
    return LayoutBuilder(
      builder: (context, box) {
        final avail = box.maxWidth;
        const full = AppLayout.dockHeight;
        const small = AppLayout.dockCollapsed;
        final expandedW = avail - AppLayout.dockGap - full;
        final pillW = CollapsedPill.widthFor(context, tab, reviewCount, avail - AppLayout.dockGap - small);
        return SizedBox(
          height: full,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: collapsed ? 1 : 0),
            duration: Motion.of(context, morph),
            curve: Curves.easeOutCubic,
            child: DockTabs(key: const Key('tabBar'), index: index, reviewCount: reviewCount, onSelect: onSelect),
            builder: (context, t, tabs) {
              double lerp(double a, double b) => a + (b - a) * t;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  GlassCapsule(
                    width: lerp(expandedW, pillW),
                    height: lerp(full, small),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Offstage(
                          offstage: t >= 1,
                          child: IgnorePointer(
                            ignoring: collapsed,
                            // Only the side that is showing is read out, never both during the morph.
                            child: ExcludeSemantics(
                              excluding: collapsed,
                              child: Opacity(
                                opacity: 1 - t,
                                child: OverflowBox(
                                  minWidth: expandedW,
                                  maxWidth: expandedW,
                                  minHeight: full,
                                  maxHeight: full,
                                  child: tabs,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Offstage(
                          offstage: t <= 0,
                          child: IgnorePointer(
                            ignoring: !collapsed,
                            child: ExcludeSemantics(
                              excluding: !collapsed,
                              child: Opacity(
                                opacity: t,
                                child: OverflowBox(
                                  minWidth: pillW,
                                  maxWidth: pillW,
                                  alignment: Alignment.centerLeft,
                                  child: CollapsedPill(
                                    tab: tab,
                                    reviewCount: reviewCount,
                                    onTap: () {
                                      Haptics.select();
                                      onExpand();
                                    },
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  NewEntryButton(size: lerp(full, small)),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

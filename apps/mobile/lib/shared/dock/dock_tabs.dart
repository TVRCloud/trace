import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import '../glide_pill.dart';
import 'dock_tab.dart';
import 'dock_tab_button.dart';

/// The four tab icons inside the glass, the selected one on a soft lens that glides to the next on a spring and
/// stretches while it travels. Press and drag scrubs the lens; the tab changes on release. The glide itself is the
/// shared [GlideSegments] (`lib/shared/glide_pill.dart`); this file only draws the lens and the icons.
class DockTabs extends StatelessWidget {
  const DockTabs({super.key, required this.index, required this.reviewCount, required this.onSelect});
  final int index;
  final int reviewCount;
  final ValueChanged<int> onSelect;

  /// The lens is as tall as the room inside the capsule's padding.
  static const lensHeight = 52.0;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final light = context.brightness == Brightness.light;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Tab bar',
      child: Padding(
        padding: const EdgeInsets.all(AppLayout.dockPad),
        child: SizedBox(
          height: lensHeight,
          child: GlideSegments(
            count: dockTabs.length,
            index: index,
            onSelect: onSelect,
            pill: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.pill),
                color: light ? c.ink.withValues(alpha: 0.08) : Colors.white.withValues(alpha: 0.14),
              ),
              // The faint inset highlight: light pooling at the lens's top edge.
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.center,
                    colors: [Colors.white.withValues(alpha: light ? 0.45 : 0.1), Colors.white.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
            builder: (context, shown) => Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, t) in dockTabs.indexed)
                  Expanded(
                    child: DockTabButton(
                      label: t.label,
                      icon: i == shown ? t.selected : t.icon,
                      selected: i == shown,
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
  }
}

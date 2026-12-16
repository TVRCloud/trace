import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import '../motion.dart';

/// One tab. In the dock it is the icon alone (the name lives in the tooltip, TalkBack, and the collapsed pill); in the
/// side rail [showLabel] adds the name under the icon. The Review count rides on the icon as a badge.
class DockTabButton extends StatelessWidget {
  const DockTabButton({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.semantics,
    required this.onTap,
    this.badge,
    this.showLabel = false,
  });
  final String label;
  final IconData icon;
  final bool selected;
  final String semantics;
  final String? badge;
  final bool showLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = selected ? c.ink : c.ink2;
    // The count badge stops growing at 130% text so it never swallows the icon beside it.
    final glyph = MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Badge(
      isLabelVisible: badge != null,
      label: badge == null ? null : Pop(value: badge!, child: Text(badge!)),
      backgroundColor: c.ink,
      textColor: c.onPrimary,
      offset: const Offset(6, -3),
      child: AnimatedSwitcher(
        duration: Motion.of(context, Motion.fast),
        child: Icon(icon, key: ValueKey('$icon-$selected'), size: showLabel ? 24 : 26, color: fg),
      ),
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: semantics,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: Pressable(
          scale: 0.92,
          child: Material(
            type: MaterialType.transparency,
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              // No ripple, press or hover tint: the gliding pill is the feedback. Keyboard focus keeps a faint ring.
              splashFactory: NoSplash.splashFactory,
              splashColor: Colors.transparent,
              highlightColor: Colors.transparent,
              hoverColor: Colors.transparent,
              focusColor: c.ink.withValues(alpha: 0.12),
              onTap: onTap,
              child: Center(
                child: showLabel
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          glyph,
                          const SizedBox(height: 3),
                          // "Transactions" is wider than the rail's 76dp column: it shrinks to fit, never cut. The
                          // text stops growing at 130%; the tooltip and the semantics label carry the full word.
                          MediaQuery.withClampedTextScaling(
                            maxScaleFactor: 1.3,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                label,
                                maxLines: 1,
                                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                  color: fg,
                                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ],
                      )
                    : glyph,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

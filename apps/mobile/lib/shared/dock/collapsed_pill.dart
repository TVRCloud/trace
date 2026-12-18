import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import 'dock_tab.dart';

/// What the dock shrinks to while the page is being read: the selected tab's heavier-stroke icon and its name, then the Review
/// count when that tab is Transactions, or a small dot on the icon when another tab is selected and payments wait.
/// Tapping it brings the full bar back. The name grows with the person's text up to 1.3x, then is cut with an
/// ellipsis; it never makes the dock wider than the room it has.
class CollapsedPill extends StatelessWidget {
  const CollapsedPill({super.key, required this.tab, required this.reviewCount, required this.onTap});
  final DockTab tab;
  final int reviewCount;
  final VoidCallback onTap;

  static const _pad = 16.0;
  static const _icon = 22.0;
  static const _gap = 8.0;

  static TextScaler _scaler(BuildContext context) => MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);

  static TextStyle _style(BuildContext context) {
    final t = Theme.of(context).textTheme.titleSmall;
    return (t ?? const TextStyle()).copyWith(color: context.colors.ink, fontWeight: FontWeight.w600);
  }

  /// Width the pill wants (at most [maxWidth]).
  static double widthFor(BuildContext context, DockTab tab, int reviewCount, double maxWidth) {
    final painter = TextPainter(
      text: TextSpan(text: tab.label, style: _style(context)),
      textDirection: TextDirection.ltr,
      textScaler: _scaler(context),
      maxLines: 1,
    )..layout();
    var badge = 0.0;
    final count = tabBadgeText(tab.label, reviewCount);
    if (count != null) {
      // The Material badge: 12 sp label, 4 dp either side, at least 16 wide; scaled like the name.
      final b = TextPainter(
        text: TextSpan(text: count, style: Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w600)),
        textDirection: TextDirection.ltr,
        textScaler: _scaler(context),
        maxLines: 1,
      )..layout();
      badge = _gap + math.max(16.0, b.width.ceilToDouble() + 8);
      b.dispose();
    }
    final w = _pad * 2 + _icon + _gap + painter.width.ceilToDouble() + badge;
    painter.dispose();
    return w.clamp(0, maxWidth);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final count = tabBadgeText(tab.label, reviewCount);
    final waiting = reviewCount > 0;
    final label = tabSemantics(tab.label, reviewCount);
    return Semantics(
      button: true,
      label: '$label, show tabs',
      excludeSemantics: true,
      child: Tooltip(
        message: 'Show tabs',
        child: InkWell(
          customBorder: const StadiumBorder(),
          // No ink fill while the dock morphs: only the morph moves. Keyboard focus keeps a faint ring.
          splashFactory: NoSplash.splashFactory,
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          hoverColor: Colors.transparent,
          focusColor: c.ink.withValues(alpha: 0.12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: _pad),
            child: Row(
              children: [
                // Another tab is selected and payments wait in Review: a dot on the icon tells.
                Badge(
                  isLabelVisible: count == null && waiting,
                  smallSize: 8,
                  backgroundColor: c.ink,
                  child: Icon(tab.selected, size: _icon, color: c.ink),
                ),
                const SizedBox(width: _gap),
                Flexible(
                  child: Text(
                    tab.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    softWrap: false,
                    textScaler: _scaler(context),
                    style: _style(context),
                  ),
                ),
                if (count != null) ...[
                  const SizedBox(width: _gap),
                  MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.3,
                    child: Badge(label: Text(count), backgroundColor: c.ink, textColor: c.onPrimary),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

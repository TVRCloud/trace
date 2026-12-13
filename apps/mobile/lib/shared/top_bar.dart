import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'liquid_glass.dart';
import 'motion.dart';
import 'widgets/rows.dart';

/// Tells the controls inside a [LargeTitleScaffold] bar how far the bar has collapsed (0 at rest, 1 once it is the
/// blurred material). Controls draw their own glass at rest and drop it as the bar turns to material, so one
/// translucent surface never sits on another (design-system rule 8). Outside a bar the progress is 0.
class TopBarScope extends InheritedWidget {
  const TopBarScope({super.key, required this.progress, required super.child});
  final double progress;

  static double progressOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TopBarScope>()?.progress ?? 0;

  /// True once the bar is mostly material: controls turn bare (labels fold into their icon).
  static bool collapsedOf(BuildContext context) => progressOf(context) > 0.5;

  @override
  bool updateShouldNotify(TopBarScope old) => progress != old.progress;
}

/// The glass behind a bar control, faded out as the bar collapses. [child] sizes it.
class TopBarGlass extends StatelessWidget {
  const TopBarGlass({super.key, this.shape = const StadiumBorder(), required this.child});
  final OutlinedBorder shape;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = TopBarScope.progressOf(context);
    if (p >= 0.99) return child;
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: Opacity(
              opacity: 1 - p,
              child: DecoratedBox(
                decoration: ShapeDecoration(shape: shape, shadows: AppShadows.sm(context.brightness)),
                child: LiquidGlass(shape: shape, child: const SizedBox.expand()),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// One glass capsule holding the trailing controls of a tab root (HIG: one group). Today it holds the avatar; the
/// bell joins it as a second child.
// TODO(notifications): add the bell as the first child once the inbox exists (docs/research/notifications.md, D3).
// No bell until then: a control with nothing behind it is a dead control.
class TopBarCapsule extends StatelessWidget {
  const TopBarCapsule({super.key, required this.children});
  final List<Widget> children;

  static const height = 48.0;

  @override
  Widget build(BuildContext context) {
    return TopBarGlass(
      child: SizedBox(
        height: height,
        child: Row(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );
  }
}

/// A screen's one action in a pushed page's bar: a labelled glass pill ("+ Add") at rest, a bare icon once the bar
/// collapses. Never looks like Back, which is a round icon button.
class TopBarAction extends StatelessWidget {
  const TopBarAction({
    super.key,
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onPressed,
  });
  final IconData icon;
  final String label;

  /// Also the TalkBack label.
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    if (TopBarScope.collapsedOf(context)) {
      return RoundIconButton(icon: icon, tooltip: tooltip, onPressed: onPressed);
    }
    final c = context.colors;
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: tooltip,
      excludeSemantics: true,
      child: Tooltip(
        message: tooltip,
        child: Pressable(
          enabled: enabled,
          scale: 0.94,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
              child: Center(
                child: TopBarGlass(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 36),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 0),
                      child: MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 1.3,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(icon, size: 18, color: enabled ? c.ink : c.ink3),
                            const SizedBox(width: 6),
                            Text(
                              label,
                              maxLines: 1,
                              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                color: enabled ? c.ink : c.ink3,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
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
    );
  }
}

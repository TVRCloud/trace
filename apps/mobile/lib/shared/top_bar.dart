import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/tokens.dart';
import 'liquid_glass.dart';
import 'motion.dart';
import 'widgets/rows.dart';

/// Tells the controls inside a [LargeTitleScaffold] bar how far the bar has collapsed (0 at rest, 1 once it is the
/// blurred material). Controls draw their own glass at rest and drop it as the bar turns to material, so one
/// translucent surface never sits on another (design-system rule 8). Outside a bar the progress is 0.
class TopBarScope extends InheritedWidget {
  const TopBarScope({super.key, required this.progress, this.onTitleRow = false, required super.child});
  final double progress;

  /// True in a tab root's bar: its one action is a round icon button (the title row has little room), not the labelled
  /// pill a pushed page shows.
  final bool onTitleRow;

  static bool onTitleRowOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TopBarScope>()?.onTitleRow ?? false;

  static double progressOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TopBarScope>()?.progress ?? 0;

  /// True once the bar is mostly material: controls turn bare (labels fold into their icon).
  static bool collapsedOf(BuildContext context) => progressOf(context) > 0.5;

  @override
  bool updateShouldNotify(TopBarScope old) => progress != old.progress || onTitleRow != old.onTitleRow;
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

/// One glass capsule holding the trailing controls of a tab root (HIG: one group): the notification bell, then the
/// avatar (ADR 0038, D3).
class TopBarCapsule extends StatelessWidget {
  const TopBarCapsule({super.key, required this.children});
  final List<Widget> children;

  static const height = 48.0;

  /// The bell and the avatar are 48 wide each (`NotificationBell.hit`, `ProfileButton.hit`): the title row keeps this
  /// much free beside the title.
  static const width = 96.0;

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
/// collapses. Never looks like Back, which is a round icon button. On a tab root's title row (no room beside the title)
/// it is a round icon button from the start ([TopBarScope.onTitleRow]); [tooltip] is its TalkBack name.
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

  static const _padX = 14.0;
  static const _iconSize = 18.0;
  static const _iconGap = 6.0;
  static const _minPillHeight = 36.0;

  /// The label's text scale: the user's, capped at 1.3x (the pill never grows past that).
  static TextScaler _scalerOf(BuildContext context) => MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);

  static TextStyle? _labelStyle(BuildContext context) =>
      Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w500);

  /// The pill's width at rest (padding + icon + gap + label + padding), measured with the same style and capped scale
  /// the pill is built with, so a title beside it can reserve exactly that much. A tab root draws a round 48 button
  /// instead (see [TopBarScope.onTitleRow]); the collapsed bar is 48 too, but the title has scrolled away by then.
  double restWidthOf(BuildContext context) {
    final p = TextPainter(
      text: TextSpan(text: label, style: _labelStyle(context)),
      textDirection: Directionality.of(context),
      textScaler: _scalerOf(context),
      maxLines: 1,
    )..layout();
    final w = p.width;
    p.dispose();
    return math.max(kMinInteractiveDimension, _padX + _iconSize + _iconGap + w + _padX);
  }

  @override
  Widget build(BuildContext context) {
    if (TopBarScope.collapsedOf(context) || TopBarScope.onTitleRowOf(context)) {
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
                    constraints: const BoxConstraints(minHeight: _minPillHeight),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: _padX),
                      child: MediaQuery(
                        data: MediaQuery.of(context).copyWith(textScaler: _scalerOf(context)),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(icon, size: _iconSize, color: enabled ? c.ink : c.ink3),
                            const SizedBox(width: _iconGap),
                            Text(
                              label,
                              maxLines: 1,
                              style: _labelStyle(context)?.copyWith(color: enabled ? c.ink : c.ink3),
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

/// The close button of a modal page that has an AppBar (Bank apps, Other senders to read, the permission rationale): a
/// round X on the 16 gutter like every other page's top-left control (it used to start at x 10). Use with
/// `leadingWidth: ModalCloseButton.leadingWidth`, and start the body [ModalCloseButton.contentTopOf] under the bar so
/// the first content is 16 below the glass.
class ModalCloseButton extends StatelessWidget {
  const ModalCloseButton({super.key, required this.onPressed, this.tooltip = 'Close'});
  final VoidCallback onPressed;
  final String tooltip;

  /// Gutter + the 48 target + a gap before the title.
  static const leadingWidth = AppSpace.gutter + kMinInteractiveDimension + AppSpace.s;

  /// Top padding of the body under the bar so the first content is [AppSpace.gutter] below the X glass: the X (48 high)
  /// is centred in the bar, so the bar already leaves `(toolbarHeight - 48) / 2` under it.
  static double contentTopOf(BuildContext context) {
    final bar = Theme.of(context).appBarTheme.toolbarHeight ?? kToolbarHeight;
    return AppSpace.gutter - math.max(0.0, bar - kMinInteractiveDimension) / 2;
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: Padding(
      padding: const EdgeInsetsDirectional.only(start: AppSpace.gutter),
      child: RoundIconButton(tooltip: tooltip, icon: LucideIcons.x, onPressed: onPressed),
    ),
  );
}

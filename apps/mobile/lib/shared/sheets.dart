import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'dialogs.dart';
import 'motion.dart';
import 'sheet_surface.dart';

/// iOS-style sheet: rounded top, grabber, swipe down to dismiss.
///
/// With [detents] the sheet opens near full height and can be dragged down
/// to a medium detent before dismissing (a [guardDiscard] form has no medium
/// detent); below its lowest detent the sheet slides down whole, pinned
/// actions included, instead of shrinking; the builder's scroll view picks up
/// the sheet's controller through [PrimaryScrollController], so it must not
/// set its own controller. Without [detents] the sheet sizes to its content
/// (pickers, short read-only details).
///
/// With [guardDiscard] the content can mark itself dirty through
/// [SheetDiscardGuard]; while dirty, swiping down, tapping the scrim or
/// pressing back asks "Discard changes?" instead of closing.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool detents = true,
  bool guardDiscard = false,
  String discardMessage = defaultDiscardMessage,
}) {
  final dirty = ValueNotifier(false);
  // Lives as long as the sheet: the builder runs again when the keyboard opens.
  final extent = DraggableScrollableController();
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    // A wide window gets a centred form sheet, not a full-width slab (a phone is narrower than this: no effect).
    constraints: const BoxConstraints(maxWidth: AppLayout.sheetMaxWidth),
    useSafeArea: true,
    // Above the floating tab bar, which lives in the shell's Scaffold.
    useRootNavigator: true,
    // The sheet's own drag would close it without asking. A guarded detent sheet drags through its
    // DraggableScrollableSheet and closes at its minimum only when clean; a guarded content-high sheet drags through
    // [_GuardedDrag], which closes when clean and asks "Discard changes?" when dirty.
    enableDrag: !guardDiscard,
    // Slides up on the Material 3 emphasized decelerate, leaves quicker on the accelerate.
    sheetAnimationStyle: AnimationStyle(
      duration: Motion.of(context, Motion.open),
      reverseDuration: Motion.of(context, Motion.close),
      curve: Motion.enter,
      reverseCurve: Motion.exit,
    ),
    builder: (ctx) {
      final keyboard = MediaQuery.viewInsetsOf(ctx).bottom;
      Widget content(BuildContext c) => SheetSurfaceScope(
        child: SheetDiscardGuard._(
          notifier: dirty,
          child: Builder(builder: builder),
        ),
      );

      Widget body;
      if (!detents) {
        final column = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SheetGrabber(),
            Flexible(child: content(ctx)),
          ],
        );
        body = guardDiscard
            ? _GuardedDrag(sheetContext: ctx, dirty: dirty, message: discardMessage, child: column)
            : column;
      } else {
        // Near full height on a phone, a little shorter on a wide window (a tall narrow slab looks wrong there), and the
        // whole height on a phone on its side, where every pixel is needed.
        final size = MediaQuery.sizeOf(ctx);
        final top = size.height < AppBreakpoints.shortHeight
            ? 1.0
            : size.width >= AppBreakpoints.medium
            ? 0.88
            : 0.94;
        // A form (guardDiscard) has one detent: half a form with its button cut off is no use. Other sheets also rest
        // at a medium detent.
        final medium = !guardDiscard;
        final floor = medium ? _mediumDetent : top;
        body = LayoutBuilder(
          builder: (_, outer) => ValueListenableBuilder<bool>(
            valueListenable: dirty,
            builder: (_, isDirty, _) => NotificationListener<DraggableScrollableNotification>(
              onNotification: (n) {
                if (isDirty && n.extent <= n.minExtent + 0.001) {
                  // Kept: spring back up, or the sheet would sit at its minimum with the pinned button off screen.
                  _askDiscard(ctx, dirty, discardMessage, onKept: () => _restore(ctx, extent, top));
                }
                return false;
              },
              child: DraggableScrollableSheet(
                controller: extent,
                expand: false,
                initialChildSize: top,
                minChildSize: 0.4,
                maxChildSize: top,
                snap: true,
                snapSizes: medium ? const [_mediumDetent] : null,
                shouldCloseOnMinExtent: !isDirty,
                // Below the lowest detent the sheet slides down whole instead of shrinking: the content keeps the
                // detent's height and the part under the screen edge is clipped, so a pinned keypad or button moves
                // with the sheet rather than staying put while the top comes down.
                builder: (_, controller) => LayoutBuilder(
                  builder: (_, inner) {
                    final height = math.max(inner.maxHeight, floor * outer.maxHeight);
                    return ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.topCenter,
                        minHeight: height,
                        maxHeight: height,
                        child: Column(
                          children: [
                            const SheetGrabber(),
                            Expanded(
                              child: PrimaryScrollController(controller: controller, child: content(ctx)),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
      }

      return ValueListenableBuilder<bool>(
        valueListenable: dirty,
        builder: (_, isDirty, child) => PopScope(
          canPop: !isDirty,
          onPopInvokedWithResult: (didPop, _) {
            // Only for unsaved edits: a sheet that blocks its own back press (a save in flight) must not offer to discard.
            if (!didPop && dirty.value) _askDiscard(ctx, dirty, discardMessage);
          },
          child: child!,
        ),
        child: Padding(
          padding: EdgeInsets.only(bottom: keyboard),
          child: body,
        ),
      );
    },
  ).whenComplete(() {
    dirty.dispose();
    extent.dispose();
  });
}

/// Swipe down on a guarded content-high sheet (no detents): the sheet follows the finger; past a quarter of its height
/// or a quick flick it closes when clean, and asks "Discard changes?" when dirty (it springs back while asking, and
/// stays if kept). Content that scrolls keeps its own vertical drag; the grabber, header and any still area drag the sheet.
class _GuardedDrag extends StatefulWidget {
  const _GuardedDrag({required this.sheetContext, required this.dirty, required this.message, required this.child});
  final BuildContext sheetContext;
  final ValueNotifier<bool> dirty;
  final String message;
  final Widget child;

  @override
  State<_GuardedDrag> createState() => _GuardedDragState();
}

class _GuardedDragState extends State<_GuardedDrag> {
  double _dy = 0;
  bool _dragging = false;

  void _end(DragEndDetails d) {
    final height = context.size?.height ?? 0;
    final far = _dy > height * 0.25 || (d.primaryVelocity ?? 0) > 700;
    if (!far) {
      setState(() {
        _dragging = false;
        _dy = 0;
      });
      return;
    }
    if (!widget.dirty.value) {
      Navigator.of(widget.sheetContext).pop();
      return;
    }
    setState(() {
      _dragging = false;
      _dy = 0;
    });
    _askDiscard(widget.sheetContext, widget.dirty, widget.message);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onVerticalDragStart: (_) => setState(() => _dragging = true),
    onVerticalDragUpdate: (d) => setState(() => _dy = math.max(0, _dy + d.delta.dy)),
    onVerticalDragEnd: _end,
    onVerticalDragCancel: () => setState(() {
      _dragging = false;
      _dy = 0;
    }),
    child: AnimatedContainer(
      duration: _dragging ? Duration.zero : Motion.of(context, Motion.base),
      curve: Motion.settle,
      transform: Matrix4.translationValues(0, _dy, 0),
      child: widget.child,
    ),
  );
}

void _restore(BuildContext context, DraggableScrollableController extent, double size) {
  if (!extent.isAttached) return;
  final duration = Motion.of(context, Motion.base);
  if (duration == Duration.zero) {
    extent.jumpTo(size);
  } else {
    extent.animateTo(size, duration: duration, curve: Motion.settle);
  }
}

/// Where a sheet that is not a form can rest, as a share of the screen.
const _mediumDetent = 0.55;

bool _asking = false;

/// What the "Discard changes?" dialog says unless the sheet passes its own.
const defaultDiscardMessage = 'Your edits to this transaction will be lost.';

Future<void> _askDiscard(
  BuildContext context,
  ValueNotifier<bool> dirty,
  String message, {
  VoidCallback? onKept,
}) async {
  if (_asking) return;
  _asking = true;
  final ok = await confirmDestructive(context, title: 'Discard changes?', body: message, action: 'Discard');
  _asking = false;
  if (!context.mounted) return;
  if (!ok) {
    onKept?.call();
    return;
  }
  dirty.value = false;
  Navigator.of(context).pop();
}

/// Lets sheet content opened with `guardDiscard` report unsaved edits.
class SheetDiscardGuard extends InheritedWidget {
  const SheetDiscardGuard._({required this.notifier, required super.child});
  final ValueNotifier<bool> notifier;

  /// Marks the enclosing sheet dirty (no-op outside a guarded sheet).
  static void setDirty(BuildContext context, bool dirty) {
    final g = context.getInheritedWidgetOfExactType<SheetDiscardGuard>();
    if (g != null && g.notifier.value != dirty) g.notifier.value = dirty;
  }

  @override
  bool updateShouldNotify(SheetDiscardGuard old) => false;
}

class SheetGrabber extends StatelessWidget {
  const SheetGrabber({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Drag handle',
    child: Padding(
      padding: const EdgeInsets.only(top: AppSpace.s, bottom: AppSpace.xs),
      child: Container(
        width: 36,
        height: 5,
        decoration: BoxDecoration(color: context.colors.line, borderRadius: BorderRadius.circular(3)),
      ),
    ),
  );
}

/// Sheet nav bar: optional text action on each side, title centred, 48 high, then [gap] (16) before the content, so no
/// sheet pads its own first row. Dismiss (Cancel, Close) goes left, the confirming action (Done, Save, Apply) right; a
/// sheet whose only exit is Done keeps it right with nothing left. Use [SheetAction] for both slots so the title
/// centres (any other widget reserves 96 dp a side).
class SheetHeader extends StatelessWidget {
  const SheetHeader({super.key, required this.title, this.leading, this.trailing});
  final String title;
  final Widget? leading;
  final Widget? trailing;

  /// Space between the header and the first content, the same on every sheet.
  static const gap = AppSpace.gutter;

  // Room an action takes beside the title: a [SheetAction] by its label (TextButton padding 16 + 16, 64 at least),
  // anything else a safe 96.
  static double _slot(BuildContext context, Widget? w, TextScaler scaler) {
    if (w == null) return 0;
    if (w is! SheetAction) return 96;
    final label = Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600);
    final p = TextPainter(
      text: TextSpan(text: w.label, style: label),
      textDirection: Directionality.of(context),
      textScaler: scaler,
    )..layout();
    final width = p.width;
    p.dispose();
    return math.max(64, width + 32);
  }

  static double _width(BuildContext context, String text, TextStyle? style, TextScaler scaler) {
    final p = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final width = p.width;
    p.dispose();
    return width;
  }

  static int _lines(BuildContext context, String text, TextStyle? style, TextScaler scaler, double room) {
    final p = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: scaler,
    )..layout(maxWidth: room);
    final n = p.computeLineMetrics().length;
    p.dispose();
    return n;
  }

  static double _longest(BuildContext context, String text, TextStyle? style, TextScaler scaler) =>
      text.split(RegExp(r'\s+')).fold<double>(0, (m, w) => math.max(m, _width(context, w, style, scaler)));

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.headlineSmall;
    final scaler = MediaQuery.textScalerOf(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _bar(context, style, scaler),
        const SizedBox(height: gap),
      ],
    );
  }

  Widget _bar(BuildContext context, TextStyle? style, TextScaler scaler) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
      child: LayoutBuilder(
        builder: (context, box) {
          // Both slots are as wide as the wider action, so the title is centred. If the title does not fit on one
          // line between them (large text), the actions get their own row and the title its own full-width row
          // below, left-aligned, wrapping at word breaks. A word wider than the row is scaled down, never split.
          // The layout depends only on title, width and text size, so it never changes while open.
          final side = math.max(_slot(context, leading, scaler), _slot(context, trailing, scaler));
          const pad = NavigationToolbar.kMiddleSpacing;
          final room = box.maxWidth - 2 * side - 2 * pad;
          if (_width(context, title, style, scaler) <= room) {
            return SizedBox(
              height: 48,
              child: Row(
                children: [
                  SizedBox(
                    width: side,
                    child: Align(alignment: AlignmentDirectional.centerStart, child: leading),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: pad),
                      child: Semantics(
                        header: true,
                        child: Text(title, style: style, maxLines: 1, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: side,
                    child: Align(alignment: AlignmentDirectional.centerEnd, child: trailing),
                  ),
                ],
              ),
            );
          }
          // Up to 1.3x text a title that wraps to two lines stays between the actions, centred, instead of dropping
          // under them (the row grows past 48 for the second line).
          if (scaler.scale(1) <= 1.3 && _lines(context, title, style, scaler, room) <= 2 && _longest(context, title, style, scaler) <= room) {
            return ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(
                    width: side,
                    child: Align(alignment: AlignmentDirectional.centerStart, child: leading),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: pad, vertical: AppSpace.xs),
                      child: Semantics(header: true, child: Text(title, style: style, textAlign: TextAlign.center)),
                    ),
                  ),
                  SizedBox(
                    width: side,
                    child: Align(alignment: AlignmentDirectional.centerEnd, child: trailing),
                  ),
                ],
              ),
            );
          }
          final full = box.maxWidth - 2 * AppSpace.m;
          final longestWord = title
              .split(RegExp(r'\s+'))
              .fold<double>(0, (m, w) => math.max(m, _width(context, w, style, scaler)));
          final text = Text(title, style: style, textAlign: TextAlign.start);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (leading != null || trailing != null)
                SizedBox(
                  height: 48,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    // Each action may shrink a little rather than overflow when two long labels meet.
                    children: [
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: leading ?? const SizedBox.shrink(),
                        ),
                      ),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerEnd,
                          child: trailing ?? const SizedBox.shrink(),
                        ),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.m, 0, AppSpace.m, 0),
                child: Semantics(
                  header: true,
                  child: longestWord > full
                      ? FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(title, style: style, maxLines: 1, softWrap: false),
                        )
                      : text,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Text button for [SheetHeader] slots. [strong] for the confirming action.
class SheetAction extends StatelessWidget {
  const SheetAction(this.label, {super.key, required this.onPressed, this.strong = false});
  final String label;
  final VoidCallback? onPressed;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: context.colors.ink,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.m),
      ),
      child: Text(label, style: t.labelLarge?.copyWith(fontWeight: strong ? FontWeight.w600 : FontWeight.w500)),
    );
  }
}

/// Sheet or page body with the primary action pinned at the bottom, in
/// thumb reach and above the keyboard. Content scrolls above it; a soft
/// fade marks where content meets the bar instead of a hard divider.
class PinnedActions extends StatelessWidget {
  const PinnedActions({super.key, required this.body, required this.actions, this.inSheet = false});
  final Widget body;
  final List<Widget> actions;

  /// Fade into the sheet colour instead of the page background.
  final bool inSheet;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(child: body),
      PinnedActionBar(actions: actions, inSheet: inSheet),
    ],
  );
}

/// The bottom part of [PinnedActions] on its own, for a page that scrolls above it (a `DetailScaffold`'s `bottomBar`).
class PinnedActionBar extends StatelessWidget {
  const PinnedActionBar({super.key, required this.actions, this.inSheet = false});
  final List<Widget> actions;
  final bool inSheet;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final theme = Theme.of(context);
    final fill = inSheet ? (theme.bottomSheetTheme.backgroundColor ?? c.bg) : theme.scaffoldBackgroundColor;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [fill.withValues(alpha: 0), fill],
          stops: const [0, 0.25],
        ),
      ),
      // 16 under the buttons, or the gesture bar's inset when that is more (not both added).
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: AppSpace.gutter),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.gutter, AppSpace.gutter, 0),
          child: Column(
            // As a page's bottom bar it gets the whole page height to grow into: take only the buttons'.
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, a) in actions.indexed) ...[if (i > 0) const SizedBox(height: AppSpace.s), a],
            ],
          ),
        ),
      ),
    );
  }
}

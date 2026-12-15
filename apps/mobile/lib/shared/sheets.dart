import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'dialogs.dart';
import 'motion.dart';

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
    // The sheet's own drag would close it without asking; the detent sheet
    // below still drags, and closes at its minimum only when clean.
    enableDrag: !guardDiscard,
    sheetAnimationStyle: AnimationStyle(
      duration: Motion.of(context, const Duration(milliseconds: 380)),
      reverseDuration: Motion.of(context, Motion.base),
      curve: Motion.settle,
      reverseCurve: Curves.easeInCubic,
    ),
    builder: (ctx) {
      final keyboard = MediaQuery.viewInsetsOf(ctx).bottom;
      Widget content(BuildContext c) => SheetDiscardGuard._(
        notifier: dirty,
        child: Builder(builder: builder),
      );

      Widget body;
      if (!detents) {
        body = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SheetGrabber(),
            Flexible(child: content(ctx)),
          ],
        );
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

/// Sheet nav bar: optional text action on each side, title centred.
/// Cancel/dismiss goes left, the confirming action (Done, Save) right.
class SheetHeader extends StatelessWidget {
  const SheetHeader({super.key, required this.title, this.leading, this.trailing});
  final String title;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final style = t.headlineSmall;
    // Title is headlineSmall (24) and may wrap to 2 lines. A long title or large text reserves 2 lines
    // up front, so the header never changes height while it is open.
    final scale = MediaQuery.textScalerOf(context);
    final lineHeight = scale.scale(style?.fontSize ?? 24) * (style?.height ?? 1.2);
    final twoLines = title.length > 22 || scale.scale(1) > 1.3;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
      child: SizedBox(
        height: twoLines ? (lineHeight * 2).ceilToDouble() + 8 : 48,
        child: NavigationToolbar(
          leading: leading,
          trailing: trailing,
          middle: Semantics(
            header: true,
            child: Text(title, style: style, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis),
          ),
        ),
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
  Widget build(BuildContext context) {
    final c = context.colors;
    final theme = Theme.of(context);
    final fill = inSheet ? (theme.bottomSheetTheme.backgroundColor ?? c.bg) : theme.scaffoldBackgroundColor;
    return Column(
      children: [
        Expanded(child: body),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [fill.withValues(alpha: 0), fill],
              stops: const [0, 0.25],
            ),
          ),
          child: SafeArea(
            top: false,
            minimum: const EdgeInsets.only(bottom: AppSpace.m),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.m, AppSpace.gutter, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, a) in actions.indexed) ...[if (i > 0) const SizedBox(height: AppSpace.s), a],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/tokens.dart';
import 'haptics.dart';
import 'motion.dart';

/// One line of an [AppMenu]: either a tappable [AppMenuItem] or a quiet [AppMenuNote].
sealed class AppMenuEntry {
  const AppMenuEntry({this.key});
  final Key? key;
}

/// A menu action: Lucide [icon] (18), [label] (wraps at large text), 48 high at least.
///
/// [destructive] draws it in the expense colour and sets it apart under a hairline. [enabled] false greys it and
/// takes it out of the focus order; say why in [reason], a line under the label that TalkBack reads as the hint.
class AppMenuItem extends AppMenuEntry {
  const AppMenuItem({super.key, required this.icon, required this.label, this.onTap, this.destructive = false, this.enabled = true, this.reason});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool destructive;
  final bool enabled;
  final String? reason;
}

/// A line of context that does nothing ("Changed 2 days ago").
class AppMenuNote extends AppMenuEntry {
  const AppMenuNote(this.text, {super.key});
  final String text;
}

/// The ••• button: a 48 target that opens [items] as an [showAppMenu]. [enabled] false greys the button.
class AppMenuButton extends StatelessWidget {
  const AppMenuButton({super.key, required this.items, this.enabled = true, this.tooltip = 'More', this.icon = LucideIcons.ellipsis, this.semanticLabel});
  final List<AppMenuEntry> items;
  final bool enabled;
  final String tooltip;
  final IconData icon;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (ctx) => IconButton(
        tooltip: tooltip,
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        onPressed: enabled ? () => showAppMenu(ctx, items: items, semanticLabel: semanticLabel) : null,
        icon: Icon(icon, size: 20, color: enabled ? ctx.colors.ink2 : ctx.colors.ink3),
      ),
    );
  }
}

/// Opens the app's one overflow menu next to [anchor] (a widget's context or a [Rect] in the window): a raised surface
/// with a hairline, rows from [items], haptic tick on open, closes on a tap outside, Back or Escape. A destructive
/// item sits under a hairline. The chosen item's `onTap` runs once the menu has closed.
Future<void> showAppMenu(BuildContext context, {required List<AppMenuEntry> items, Rect? anchor, String? semanticLabel}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  Rect rect;
  if (anchor != null) {
    rect = anchor;
  } else {
    final box = context.findRenderObject()! as RenderBox;
    rect = box.localToGlobal(Offset.zero) & box.size;
  }
  Haptics.select();
  return navigator
      .push<AppMenuItem>(
        _AppMenuRoute(
          reduced: Motion.reduced(context),
      items: items,
      anchor: rect,
      label: semanticLabel ?? 'Menu',
          themes: InheritedTheme.capture(from: context, to: navigator.context),
        ),
      )
      // The chosen item runs once the menu route has popped, so a pop inside its `onTap` cannot hit the menu route.
      .then((chosen) => chosen?.onTap?.call());
}

class _AppMenuRoute extends PopupRoute<AppMenuItem> {
  _AppMenuRoute({required this.items, required this.anchor, required this.label, required this.themes, required this.reduced});
  final bool reduced;
  final List<AppMenuEntry> items;
  final Rect anchor;
  final String label;
  final CapturedThemes themes;

  @override
  Color? get barrierColor => null;
  @override
  bool get barrierDismissible => true;
  @override
  String? get barrierLabel => 'Close menu';
  @override
  Duration get transitionDuration => reduced ? Duration.zero : Motion.base;
  @override
  Duration get reverseTransitionDuration => reduced ? Duration.zero : Motion.fast;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    final padding = MediaQuery.paddingOf(context);
    return CustomSingleChildLayout(
      delegate: _MenuLayout(anchor: anchor, padding: padding, size: MediaQuery.sizeOf(context)),
      child: themes.wrap(AppMenu(items: items, label: label, onClose: () => Navigator.of(context).pop(), onChosen: (item) => Navigator.of(context).pop(item))),
    );
  }

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    if (Motion.reduced(context)) return child;
    final curved = CurvedAnimation(parent: animation, curve: Motion.enter, reverseCurve: Motion.exit);
    final size = MediaQuery.sizeOf(context);
    // Grows out of the corner that sits on the button.
    final origin = Alignment(anchor.center.dx > size.width / 2 ? 1 : -1, anchor.center.dy > size.height / 2 ? 1 : -1);
    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(scale: Tween<double>(begin: 0.92, end: 1).animate(curved), alignment: origin, child: child),
    );
  }
}

/// Puts the menu under the button, its trailing edge on the button's, kept [_edge] clear of the window; above the
/// button when there is more room there. A menu taller than the room scrolls.
class _MenuLayout extends SingleChildLayoutDelegate {
  _MenuLayout({required this.anchor, required this.padding, required this.size});
  final Rect anchor;
  final EdgeInsets padding;
  final Size size;

  static const _edge = AppSpace.gutter;
  static const _gap = AppSpace.xs;

  double get _below => size.height - padding.bottom - _edge - anchor.bottom - _gap;
  double get _above => anchor.top - padding.top - _edge - _gap;
  bool get _flip => _below < 200 && _above > _below;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final maxWidth = math.min(AppMenu.maxWidth, size.width - padding.horizontal - _edge * 2);
    return BoxConstraints(maxWidth: maxWidth, maxHeight: math.max(120, _flip ? _above : _below));
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final minX = padding.left + _edge;
    final maxX = math.max(minX, size.width - padding.right - _edge - childSize.width);
    final x = (anchor.right - childSize.width).clamp(minX, maxX).toDouble();
    final y = _flip ? anchor.top - _gap - childSize.height : anchor.bottom + _gap;
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_MenuLayout old) => old.anchor != anchor || old.padding != padding || old.size != size;
}

/// The menu surface and its rows. Public so a test or a style guide can draw it without a route.
class AppMenu extends StatelessWidget {
  const AppMenu({super.key, required this.items, this.label = 'Menu', this.onClose, this.onChosen});
  final List<AppMenuEntry> items;
  final String label;
  final VoidCallback? onClose;

  /// Pops the menu with the chosen item; its `onTap` is run by [showAppMenu] after the pop. Without it, [onClose] then `onTap`.
  final ValueChanged<AppMenuItem>? onChosen;

  static const double minWidth = 220;
  static const double maxWidth = 300;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final light = context.brightness == Brightness.light;
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.md), side: BorderSide(color: c.line));
    final firstEnabled = items.indexWhere((e) => e is AppMenuItem && e.enabled);
    final firstDestructive = items.indexWhere((e) => e is AppMenuItem && e.destructive);
    final rows = <Widget>[
      for (var i = 0; i < items.length; i++) ...[
        if (i == firstDestructive && i > 0) const _Hairline(),
        switch (items[i]) {
          final AppMenuItem item => _MenuRow(
            key: item.key,
            item: item,
            autofocus: i == firstEnabled,
            onSelected: () {
              if (onChosen != null) {
                onChosen!(item);
              } else {
                onClose?.call();
                item.onTap?.call();
              }
            },
          ),
          final AppMenuNote note => _NoteRow(key: note.key, text: note.text),
        },
      ],
    ];
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.arrowDown): NextFocusIntent(),
        SingleActivator(LogicalKeyboardKey.arrowUp): PreviousFocusIntent(),
        SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
      },
      child: Actions(
        actions: {DismissIntent: CallbackAction<DismissIntent>(onInvoke: (_) => onClose?.call())},
        child: Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: label,
          child: FocusTraversalGroup(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(color: c.line),
                // Light: the white card lifted by a soft shadow. Dark: a step above card, separated by the hairline.
                color: light ? c.card : c.card2,
                boxShadow: AppShadows.lg(context.brightness),
              ),
              child: ClipPath(
                clipper: ShapeBorderClipper(shape: shape),
                child: Material(
                  type: MaterialType.transparency,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: minWidth),
                    child: IntrinsicWidth(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(AppSpace.xs + 2),
                        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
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

class _Hairline extends StatelessWidget {
  const _Hairline();
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.symmetric(horizontal: AppSpace.s, vertical: AppSpace.xs), child: ColoredBox(color: context.colors.line, child: const SizedBox(height: 1)));
}

class _NoteRow extends StatelessWidget {
  const _NoteRow({super.key, required this.text});
  final String text;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.m, vertical: AppSpace.s),
      child: Text(text, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: context.colors.ink2)),
    );
  }
}

class _MenuRow extends StatefulWidget {
  const _MenuRow({super.key, required this.item, required this.onSelected, required this.autofocus});
  final AppMenuItem item;
  final VoidCallback onSelected;
  final bool autofocus;
  @override
  State<_MenuRow> createState() => _MenuRowState();
}

class _MenuRowState extends State<_MenuRow> {
  bool _down = false;
  bool _focus = false;
  bool _hover = false;

  void _activate() {
    if (!widget.item.enabled || widget.item.onTap == null) return;
    widget.onSelected();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final item = widget.item;
    final live = item.enabled && item.onTap != null;
    final ink = !live ? c.ink3 : (item.destructive ? c.expense : c.ink);
    final glyph = !live ? c.ink3 : (item.destructive ? c.expense : c.ink2);
    final lit = live && (_down || _focus || _hover);
    return Semantics(
      container: true,
      button: true,
      enabled: live,
      label: item.label,
      hint: item.reason,
      onTap: live ? _activate : null,
      excludeSemantics: true,
      child: FocusableActionDetector(
        enabled: live,
        autofocus: widget.autofocus && live,
        mouseCursor: live ? SystemMouseCursors.click : MouseCursor.defer,
        onShowFocusHighlight: (v) => setState(() => _focus = v),
        onShowHoverHighlight: (v) => setState(() => _hover = v),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => _activate())},
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: live ? (_) => setState(() => _down = true) : null,
          onTapCancel: () => setState(() => _down = false),
          onTapUp: (_) => setState(() => _down = false),
          onTap: live ? _activate : null,
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.fast),
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.m, vertical: AppSpace.s),
            decoration: ShapeDecoration(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.sm)),
              color: lit ? c.ink.withValues(alpha: _down ? 0.10 : 0.06) : null,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(item.icon, size: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5).scale(18), color: glyph),
                const SizedBox(width: AppSpace.m),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.label, style: t.bodyLarge?.copyWith(color: ink)),
                      if (item.reason != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(item.reason!, style: t.bodySmall?.copyWith(color: c.ink2))),
                    ],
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

import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'haptics.dart';
import 'motion.dart';

/// Pops the dialog behind [ctx] only while it is still the top route and not already closing, so a second tap during
/// the exit animation cannot pop the page underneath (Sentry TRACE-ANDROID-1).
void popDialog<T>(BuildContext ctx, [T? value]) {
  if (ModalRoute.of(ctx)?.isCurrent == true) Navigator.of(ctx).pop(value);
}

/// Destructive confirmation with an explicit Cancel. Used only where data
/// changes in a way people may not expect (voiding, discarding,
/// disconnecting). The warning haptic fires on the confirming tap, so it is
/// caused by the action, not by the dialog appearing.
Future<bool> confirmDestructive(BuildContext context, {required String title, required String body, required String action}) async {
  final result = await showAppDialog<bool>(
    context: context,
    builder: (ctx) => AppAlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          style: dialogActionStyle(ctx, DialogAction.quiet),
          onPressed: () => popDialog(ctx, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          style: dialogActionStyle(ctx, DialogAction.destructive),
          onPressed: () {
            Haptics.warn();
            popDialog(ctx, true);
          },
          child: Text(action),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// What a dialog button does, which decides how it is drawn. The ember is for today and the one primary action of a
/// screen, so a dialog's buttons are ink (and red for a loss): Cancel and the primary differ by weight, not hue.
enum DialogAction {
  /// Cancel, Not now, Discard-the-dialog: ink, regular weight.
  quiet,

  /// The action the dialog is asking for (Continue, Send, Try again): ink, semi-bold.
  primary,

  /// An action that loses something: the expense red, semi-bold.
  destructive,
}

/// The style for a dialog's [TextButton] of the given [kind] (see [DialogAction]).
ButtonStyle dialogActionStyle(BuildContext context, DialogAction kind) {
  final c = context.colors;
  final label = Theme.of(context).textTheme.labelLarge;
  return TextButton.styleFrom(
    foregroundColor: kind == DialogAction.destructive ? c.expense : c.ink,
    textStyle: kind == DialogAction.quiet ? label : label?.copyWith(fontWeight: FontWeight.w600),
    // Fixed 12 each side (Material scales it with the text): the theme's actions padding takes it off the 24 edge, so
    // the last label ends on the body text's right edge (spacing re-audit R9).
    padding: const EdgeInsets.symmetric(horizontal: AppSpace.dialogActionPad),
  );
}

/// `AlertDialog` whose 24 dp padding does not shrink with the text size. Flutter multiplies a dialog's left, right and
/// title-top padding by 1 down to 1/3 as the text goes from 100% to 200%, so at 200% the words ran to the dialog's
/// edge (about 8 dp). The padding is divided by that same factor here, so the result is always 24. Use it for every
/// dialog; the theme's `dialogTheme` carries the rest (colour, shape, 24 dp action padding).
class AppAlertDialog extends StatelessWidget {
  const AppAlertDialog({super.key, this.title, this.content, this.actions});
  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;

  /// The factor `AlertDialog` applies to its padding at the current text size (1 at 100%, 1/3 at 200% and up).
  static double flutterPaddingFactor(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return lerpDouble(1, 1 / 3, scale.clamp(1.0, 2.0) - 1)!;
  }

  @override
  Widget build(BuildContext context) {
    final side = AppSpace.l / flutterPaddingFactor(context);
    return AlertDialog.adaptive(
      titlePadding: EdgeInsets.fromLTRB(side, side, side, content == null ? AppSpace.l - 4 : 0),
      contentPadding: EdgeInsets.fromLTRB(side, title == null ? side : AppSpace.gutter, side, AppSpace.l),
      title: title,
      content: content,
      actions: actions,
    );
  }
}

/// The one way to open a dialog: fades in while growing from 90% on the emphasized decelerate ([Motion.base]), and
/// leaves with a quick fade ([Motion.fast]); instant under the system "remove animations" setting. Never call
/// `showDialog` or `showAdaptiveDialog` directly (their built-in fade alone reads as a hard cut).
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  return navigator.push(
    _AppDialogRoute<T>(
      context: context,
      builder: builder,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      barrierDismissible: barrierDismissible,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black54,
      animationStyle: AnimationStyle(
        duration: Motion.of(context, Motion.base),
        reverseDuration: Motion.of(context, Motion.fast),
        curve: Motion.enter,
        reverseCurve: Motion.exit,
      ),
    ),
  );
}

class _AppDialogRoute<T> extends DialogRoute<T> {
  _AppDialogRoute({
    required super.context,
    required super.builder,
    required super.themes,
    required super.barrierDismissible,
    required super.barrierLabel,
    required super.barrierColor,
    required AnimationStyle animationStyle,
  }) : _reverse = animationStyle.reverseDuration ?? Motion.fast,
       super(animationStyle: animationStyle);

  final Duration _reverse;

  @override
  Duration get reverseTransitionDuration => _reverse;

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    final faded = super.buildTransitions(context, animation, secondaryAnimation, child);
    if (Motion.reduced(context)) return faded;
    return ScaleTransition(
      scale: animation.drive(Tween<double>(begin: 0.9, end: 1).chain(CurveTween(curve: Motion.enter))),
      child: faded,
    );
  }
}

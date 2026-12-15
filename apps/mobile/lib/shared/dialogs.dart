import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'haptics.dart';
import 'motion.dart';

/// Destructive confirmation with an explicit Cancel. Used only where data
/// changes in a way people may not expect (voiding, discarding,
/// disconnecting). The warning haptic fires on the confirming tap, so it is
/// caused by the action, not by the dialog appearing.
Future<bool> confirmDestructive(BuildContext context, {required String title, required String body, required String action}) async {
  final result = await showAppDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog.adaptive(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: ctx.colors.expense),
          onPressed: () {
            Haptics.warn();
            Navigator.of(ctx).pop(true);
          },
          child: Text(action, style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
      ],
    ),
  );
  return result ?? false;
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

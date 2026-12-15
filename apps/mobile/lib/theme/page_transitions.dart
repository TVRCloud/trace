import 'package:flutter/material.dart';

import '../shared/motion.dart';

/// The one page transition on Android: Material 3 "fade forwards" (the new page fades up and slides a little from
/// the trailing side while the old one fades back, the look of Android 14+) on push and pop, from Flutter's own
/// builder. The system predictive-back peek needs `android:enableOnBackInvokedCallback="true"` in the manifest, which
/// is not set yet (every PopScope/canPop site would need a check first). Lasts [Motion.open] (350 ms), shorter than
/// Flutter's 450.
///
/// Under the system "remove animations" setting the page only fades in over a few frames, so the change is
/// never a hard cut but nothing travels.
class AppPageTransitionsBuilder extends PageTransitionsBuilder {
  const AppPageTransitionsBuilder({required this.backgroundColor});

  /// Shows between the two pages while they cross-fade (the page colour, so no black flash in dark).
  final Color backgroundColor;

  @override
  Duration get transitionDuration => Motion.open;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (Motion.reduced(context)) {
      return FadeTransition(
        opacity: animation.drive(CurveTween(curve: const Interval(0, 0.2, curve: Curves.linear))),
        child: child,
      );
    }
    return PredictiveBackPageTransitionsBuilder(
      fallbackColor: backgroundColor,
    ).buildTransitions(route, context, animation, secondaryAnimation, child);
  }
}

import 'package:flutter/material.dart';

/// A loading skeleton as tall as the real widget: [sample] (the real widget built from typical data) is laid out but
/// not drawn, so it sets the size at the person's text size, wrapped lines included, and [skeleton] (bars) is drawn
/// over it. Used where a section's height depends on how its text wraps, so the skeleton cannot be worked out line by
/// line. The sample is not touchable, not spoken, cannot take focus and does not animate.
class SizedSkeleton extends StatelessWidget {
  const SizedSkeleton({super.key, required this.sample, required this.skeleton});
  final Widget sample;
  final Widget skeleton;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      ExcludeSemantics(
        child: ExcludeFocus(
          child: IgnorePointer(
            child: TickerMode(
          enabled: false,
          child: Visibility(
            visible: false,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            // Under "remove animations" a counting figure shows its final value, so it is the width (and the fitted
            // height) it will be.
            child: MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: sample),
          ),
            ),
          ),
        ),
      ),
      Positioned.fill(child: skeleton),
    ],
  );
}

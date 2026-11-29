import 'package:flutter/material.dart';

import '../../shared/sheet_kit.dart';
import '../../theme/tokens.dart';

/// One step of a sheet: the content scrolls under a soft fade, and the action stays pinned below it in thumb
/// reach, above the keyboard. Without an [action] the content just scrolls.
class StepBody extends StatelessWidget {
  const StepBody({super.key, required this.children, this.action});
  final List<Widget> children;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: ScrollFade(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.gutter,
                AppSpace.s,
                AppSpace.gutter,
                AppSpace.m,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        ),
        if (action != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.gutter,
              AppSpace.s,
              AppSpace.gutter,
              AppSpace.s,
            ),
            child: SizedBox(width: double.infinity, child: action),
          ),
      ],
    );
  }
}

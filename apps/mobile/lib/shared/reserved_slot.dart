import 'package:flutter/material.dart';

/// A section that keeps its height from the first frame (`docs/guidelines/states.md`, Layout never shifts).
///
/// [placeholder] (usually a skeleton of the section, or a copy of it with fake text) is laid out invisibly in a
/// `Stack` with [child], so the slot is never shorter than the placeholder, whether [child] is still null (the data
/// is not ready) or has arrived. It does not animate its size: the child simply fills the space that was reserved.
///
/// ```dart
/// ReservedSlot(
///   placeholder: const SkeletonLedgerRow(count: 5),
///   child: rows == null ? null : LatestList(rows: rows),
/// )
/// ```
///
/// Use it for a section fed by a second provider (the sparkline under a hero, the month-end card, a banner area that
/// must not push content on start). Never use `SizedBox.shrink()` or `if (data != null)` for such a section. The
/// placeholder must be as tall as the loaded child will be; a shorter child leaves the spare height as empty space,
/// and a taller one grows the slot (a real change of content, not a loading shift). When you want the skeleton
/// visible meanwhile, pass it as [child] too (`child: data == null ? skeleton : real`).
class ReservedSlot extends StatelessWidget {
  const ReservedSlot({super.key, required this.placeholder, this.child});

  /// Sets the slot's minimum height. Drawn invisible, ignored by touch, TalkBack and animation.
  final Widget placeholder;

  /// What the slot shows once ready; null leaves the slot blank at the placeholder's height.
  final Widget? child;

  @override
  Widget build(BuildContext context) => Stack(
    // Pass the incoming width to both children so they lay out like a plain child of the same parent.
    fit: StackFit.passthrough,
    alignment: AlignmentDirectional.topStart,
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
            child: placeholder,
          ),
            ),
          ),
        ),
      ),
      ?child,
    ],
  );
}

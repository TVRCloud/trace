import 'package:flutter/widgets.dart';

/// The tab pages, all kept alive (scroll positions and drafts survive a switch), the current one shown and the rest
/// hidden. A switch is instant: no fade, no slide, no Opacity or Transform around a page, ever. Only the dock's
/// pill moves on a tab change (it glides on its spring), like the old app and iOS.
///
/// Hidden tabs are offstage, take no focus, ignore pointers and have their tickers off (`AppShell._onScroll` reads
/// `TickerMode` to ignore a hidden tab's scrolls). Nothing changes size, so no layout shifts.
class TabStack extends StatelessWidget {
  const TabStack({super.key, required this.index, required this.children});
  final int index;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < children.length; i++)
          Offstage(
            offstage: i != index,
            child: ExcludeFocus(
              excluding: i != index,
              child: TickerMode(
                enabled: i == index,
                child: IgnorePointer(ignoring: i != index, child: children[i]),
              ),
            ),
          ),
      ],
    );
  }
}

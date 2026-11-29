import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';

/// How much width a window has. Layout asks this instead of the device: see [AppBreakpoints].
enum WindowClass {
  /// A phone upright: one column, the floating tab bar.
  compact,

  /// A phone on its side, a small tablet, an iPad in split view: the side rail, a wider column.
  medium,

  /// A tablet or a large window: the side rail and room for two panes.
  expanded;

  /// The class a window [width] (logical pixels) belongs to.
  static WindowClass forWidth(double width) {
    if (width >= AppBreakpoints.expanded) return WindowClass.expanded;
    if (width >= AppBreakpoints.medium) return WindowClass.medium;
    return WindowClass.compact;
  }

  bool get hasRail => this != WindowClass.compact;

  /// The widest a page column grows in this class.
  double get contentMaxWidth => switch (this) {
    WindowClass.compact => double.infinity,
    WindowClass.medium => AppLayout.contentMedium,
    WindowClass.expanded => AppLayout.contentExpanded,
  };
}

/// The class of the window this [context] is in. Rebuilds only when the size changes.
WindowClass windowClassOf(BuildContext context) => WindowClass.forWidth(MediaQuery.sizeOf(context).width);

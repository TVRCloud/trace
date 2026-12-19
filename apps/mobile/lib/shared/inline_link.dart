import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Which end of an inline link sits on a text column.
enum InlineLinkEdge {
  /// The link's first letter is on the column its neighbours start at (a link under card text).
  start,

  /// The link's last letter is on the column its neighbours end at (Confirm all over day totals, Forgot password under
  /// a field, Skip).
  end,
}

/// The style of a [TextButton] used as an inline link. A `TextButton` pads its label 12 dp each side, so the visible
/// word sat 8 to 12 dp off the column it belongs to (spacing re-audit R9). This one has no padding on the [edge] that
/// aligns, a few dp on the other, and keeps the 48 dp height as a touch target (`tapTargetSize: padded`, so the box
/// the finger gets is 48 even where the glass is shorter). The width of the target is the word plus the other side's
/// padding; a short word still gets [AppSizes.tapTarget] wide.
ButtonStyle inlineLinkStyle(BuildContext context, {InlineLinkEdge edge = InlineLinkEdge.start, TextStyle? textStyle, Color? color}) {
  final c = context.colors;
  return TextButton.styleFrom(
    foregroundColor: color ?? c.ink,
    padding: EdgeInsetsDirectional.only(
      start: edge == InlineLinkEdge.start ? 0 : AppSpace.s,
      end: edge == InlineLinkEdge.end ? 0 : AppSpace.s,
    ),
    minimumSize: const Size(AppSizes.tapTarget, AppSizes.tapTarget),
    tapTargetSize: MaterialTapTargetSize.padded,
    alignment: edge == InlineLinkEdge.start ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
    textStyle: textStyle ?? Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w500),
  );
}

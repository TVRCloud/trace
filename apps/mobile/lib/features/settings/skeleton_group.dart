import 'package:flutter/material.dart';

import '../../shared/scale.dart';
import '../../shared/skeleton.dart';
import '../../shared/widgets/rows.dart';
import '../../theme/tokens.dart';

/// One row of a loading settings-style list: the static text of the real [ListRow] (its title and subtitle) and a
/// sample of its value, so the skeleton row wraps the same lines at large text and lands where the real row will.
class SkeletonRowSpec {
  const SkeletonRowSpec(
    this.title, {
    this.subtitle,
    this.value,
    this.trailingWidth = 0,
    this.chevron = false,
    this.iconSize,
    this.hasIcon = true,
  });
  final String title;
  final String? subtitle;

  /// A sample of the value on the right (null: the row has none).
  final String? value;

  /// The width of a trailing control (a Switch is [SkeletonRowSpec.switchWidth]).
  final double trailingWidth;
  final bool chevron;

  /// The leading token's diameter at 100% text (null: a `RowIcon`). Both grow with the text, like the real tile.
  final double? iconSize;

  /// [iconSize] as drawn at the current text size: a `CategoryTile` scales with `scaledIconSize`.
  double iconSizeOf(BuildContext context) =>
      iconSize == null ? RowIcon.sizeOf(context) : scaledIconSize(context, iconSize!);
  final bool hasIcon;

  static const switchWidth = 60.0;

  /// The height a shrink-wrapped Material 3 Switch gives its row (`kMinInteractiveDimension - 8`); `ListRow` shrink-wraps its
  /// Switch, so the row is then [ListRow.minHeight].
  static const switchHeight = 40.0;
}

int _lineCount(BuildContext context, String text, TextStyle? style, double width) {
  final p = TextPainter(
    text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
  )..layout(maxWidth: width < 1 ? 1 : width);
  final n = p.computeLineMetrics().length;
  p.dispose();
  return n < 1 ? 1 : n;
}

double _textWidth(BuildContext context, String text, TextStyle? style) {
  final p = TextPainter(
    text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final w = p.width;
  p.dispose();
  return w;
}

/// A `ListRow` while it loads, laid out like the real one: padding 16 / 8 (16 / 4 on a switch row), the token, [ListRow.minHeightFor], a single
/// line of title and subtitle (wrapping only at large text, like the row), the value on the right (under the title at
/// large text) and the trailing control or chevron.
class SkeletonSettingsRow extends StatelessWidget {
  const SkeletonSettingsRow(this.spec, {super.key});
  final SkeletonRowSpec spec;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final title = t.bodyLarge?.copyWith(fontWeight: FontWeight.w500);
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: ListRow.minHeightFor(subtitle: spec.subtitle != null)),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: AppSpace.gutter,
          vertical: spec.trailingWidth == SkeletonRowSpec.switchWidth && spec.subtitle == null ? AppSpace.xs : AppSpace.s,
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            final valueWidth = spec.value == null
                ? 0.0
                : (() {
                    final w = _textWidth(context, spec.value!, t.bodyLarge);
                    return w < 180 ? w : 180.0;
                  })();
            final trailing =
                (spec.trailingWidth > 0 ? AppSpace.s + spec.trailingWidth : 0) + (spec.chevron ? AppSpace.xs + scaledIconSize(context, 22) : 0);
            final icon = spec.iconSizeOf(context);
            final side = (spec.hasIcon ? icon + AppSpace.m : 0) + trailing + (!large && spec.value != null ? AppSpace.m + valueWidth : 0);
            final width = box.maxWidth - side;
            // Two lines at every size below the large-text threshold, like ListRow, and unlimited above it.
            int lines(String s, TextStyle? st) {
              final n = _lineCount(context, s, st, width);
              return large ? n : (n > 2 ? 2 : n);
            }
            return Row(
              children: [
                if (spec.hasIcon) ...[SkeletonBox(height: icon, circle: true), const SizedBox(width: AppSpace.m)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SkeletonText(style: title, widths: List.filled(lines(spec.title, title), 0.6)),
                      if (spec.subtitle != null) ...[
                        const SizedBox(height: 2),
                        SkeletonText(style: t.bodySmall, widths: List.filled(lines(spec.subtitle!, t.bodySmall), 0.8)),
                      ],
                      if (large && spec.value != null) ...[
                        const SizedBox(height: 2),
                        SkeletonText(
                          style: t.bodyLarge,
                          widths: List.filled(_lineCount(context, spec.value!, t.bodyLarge, width), 0.4),
                        ),
                      ],
                    ],
                  ),
                ),
                if (!large && spec.value != null) ...[
                  const SizedBox(width: AppSpace.m),
                  SizedBox(width: valueWidth, child: SkeletonText(style: t.bodyLarge, widths: const [1])),
                ],
                if (spec.trailingWidth > 0) ...[
                  const SizedBox(width: AppSpace.s),
                  SizedBox(width: spec.trailingWidth, height: spec.trailingWidth == SkeletonRowSpec.switchWidth ? SkeletonRowSpec.switchHeight : 0),
                ],
                if (spec.chevron) SizedBox(width: AppSpace.xs + scaledIconSize(context, 22)),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A `GroupedSection` while it loads: the header line (padding like the real one), a card of [SkeletonSettingsRow]s
/// with the grouped card's own dividers, and the [footer] as bars (its text wrapped to its lines). Put it inside a
/// `SkeletonRegion`. Settings and its sub-screens build their loading shape from it, so the loaded sections land
/// where these were.
class SkeletonGroupedSection extends StatelessWidget {
  const SkeletonGroupedSection({super.key, required this.rows, this.header = true, this.headerText, this.footer, this.headerTop = AppSpace.l});
  final List<SkeletonRowSpec> rows;
  final bool header;

  /// Same as [GroupedSection.headerTop].
  final double headerTop;

  /// The real header's words, so a header that wraps at large text takes the same lines (null: one line).
  final String? headerText;

  /// A sample of the footer's text (null: no footer).
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (header)
          Padding(
            padding: EdgeInsets.fromLTRB(AppSpace.gutter, headerTop, AppSpace.gutter, AppSpace.s),
            child: LayoutBuilder(
              builder: (context, box) => SkeletonText(
                style: GroupedSection.headerStyle(context),
                widths: List.filled(
                  headerText == null ? 1 : _lineCount(context, headerText!, GroupedSection.headerStyle(context), box.maxWidth),
                  0.3,
                ),
              ),
            ),
          ),
        Card(
          child: Column(
            children: [
              for (final (i, r) in rows.indexed) ...[
                if (i > 0) Divider(indent: r.hasIcon ? AppSpace.gutter + r.iconSizeOf(context) + AppSpace.m : AppSpace.gutter),
                SkeletonSettingsRow(r),
              ],
            ],
          ),
        ),
        if (footer != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, 0),
            child: LayoutBuilder(
              builder: (context, box) => SkeletonText(
                style: t.bodySmall,
                widths: List.filled(
                  _lineCount(context, footer!, t.bodySmall, box.maxWidth),
                  0.9,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

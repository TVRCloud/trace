import 'package:flutter/material.dart';

import '../theme/app_theme.dart' show MoneySize, moneyFor, rowTitleStyle;
import '../theme/tokens.dart';
import 'motion.dart';
import 'widgets/rows.dart' show GroupedSection, ListRow, RowIcon;
import 'widgets/section_widgets.dart' show capSectionTitle, stackSectionAction;

/// Loading placeholders shaped like the content they stand in for (`docs/guidelines/states.md`, Loading).
///
/// Build one [SkeletonRegion] per loading area and put the primitives inside it ([SkeletonBox], [SkeletonText],
/// [SkeletonListRow], [SkeletonHero]). The region is one screen-reader node ("Loading", or the label given) with
/// the bars hidden, and it pulses slowly in opacity (no shimmer); under "remove animations" it holds still.

/// The bar colour: one quiet step above the page.
Color skeletonFill(BuildContext context) => Color.alphaBlend(context.colors.card2, context.colors.bg);

/// A slow opacity pulse, about 1.5 s a cycle. Holds still at full opacity when animations are off.
class SkeletonPulse extends StatefulWidget {
  const SkeletonPulse({super.key, required this.child});
  final Widget child;

  static const period = Duration(milliseconds: 1500);

  @override
  State<SkeletonPulse> createState() => _SkeletonPulseState();
}

class _SkeletonPulseState extends State<SkeletonPulse> with SingleTickerProviderStateMixin {
  // Half a period each way: up and back down makes one 1.5 s cycle.
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: SkeletonPulse.period ~/ 2,
    lowerBound: 0.55,
    upperBound: 1,
    value: 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _c
        ..stop()
        ..value = 1;
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: CurvedAnimation(parent: _c, curve: Curves.easeInOut),
    child: widget.child,
  );
}

/// One loading area: a single screen-reader node named [label], its bars hidden, pulsing together.
class SkeletonRegion extends StatelessWidget {
  const SkeletonRegion({super.key, this.label = 'Loading', required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: label,
    excludeSemantics: true,
    child: SkeletonPulse(child: child),
  );
}

/// A plain block. [width] null fills the row.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.width, required this.height, this.radius = AppRadii.sm, this.circle = false});
  final double? width;
  final double height;
  final double radius;
  final bool circle;

  @override
  Widget build(BuildContext context) => Container(
    width: circle ? height : width,
    height: height,
    decoration: BoxDecoration(
      color: skeletonFill(context),
      shape: circle ? BoxShape.circle : BoxShape.rectangle,
      borderRadius: circle ? null : BorderRadius.circular(radius),
    ),
  );
}

/// The height of one line of [style] at the person's text size, measured the way `Text` measures it (the font's own
/// line height unless the style sets one), so a skeleton line is exactly as tall as the real line at every text scale.
double skeletonLineHeight(BuildContext context, TextStyle? style) {
  final base = DefaultTextStyle.of(context).style;
  final merged = base.merge(style ?? Theme.of(context).textTheme.bodyMedium);
  final painter = TextPainter(
    text: TextSpan(text: 'Ag', style: merged),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final h = painter.height;
  painter.dispose();
  return h;
}

/// Bars the height of a line of [style] (scaled with the person's text size, so the placeholder grows at 200% text
/// like the text it stands in for). [widths] are fractions of the row, one per line.
class SkeletonText extends StatelessWidget {
  const SkeletonText({super.key, this.style, this.widths = const [0.6]});
  final TextStyle? style;
  final List<double> widths;

  @override
  Widget build(BuildContext context) {
    final line = skeletonLineHeight(context, style);
    final bar = line * 0.58;
    return LayoutBuilder(
      builder: (context, box) {
        final full = box.maxWidth.isFinite ? box.maxWidth : 200.0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final w in widths)
              SizedBox(
                height: line,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SkeletonBox(width: full * w.clamp(0.05, 1.0), height: bar, radius: bar / 2),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Rows of [count], bare or in one grouped card with dividers.
Widget _skeletonRows({
  required BuildContext context,
  required int count,
  required bool card,
  required double dividerIndent,
  required Widget Function(int i) row,
}) {
  final rows = Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < count; i++) ...[
        if (i > 0) Divider(indent: dividerIndent, height: 1),
        row(i),
      ],
    ],
  );
  if (!card) return rows;
  return DecoratedBox(
    decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(AppRadii.lg)),
    child: rows,
  );
}

/// The skeleton of a `ListRow` (settings, pickers, accounts, bills): a `RowIcon`-sized round token, a title line, an
/// optional subtitle line and an optional value, with `ListRow`'s padding, gaps and 52 minimum height, so the real
/// rows land exactly where these were at every text scale. [count] rows in one grouped card with dividers (or bare
/// with [card] false, inside a card the caller already has). A row with no subtitle is [subtitle] false.
///
/// For transaction rows use [SkeletonLedgerRow].
class SkeletonListRow extends StatelessWidget {
  const SkeletonListRow({
    super.key,
    this.count = 1,
    this.trailing = true,
    this.card = true,
    this.subtitle = true,
    this.icon = true,
  });
  final int count;

  /// A value bar on the right (a `ListRow` with a value).
  final bool trailing;

  /// False draws the rows bare (inside a card the caller already has).
  final bool card;

  /// The grey line under the title.
  final bool subtitle;

  /// The leading round token (a `ListRow` with a `RowIcon`).
  final bool icon;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final title = t.bodyLarge?.copyWith(fontWeight: FontWeight.w500);
    // Like ListRow: at large text the value drops under the title instead of sitting on the right.
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    Widget row(int i) => ConstrainedBox(
      constraints: const BoxConstraints(minHeight: ListRow.minHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.s),
        child: Row(
          children: [
            if (icon) ...[SkeletonBox(height: RowIcon.sizeOf(context), circle: true), const SizedBox(width: 14)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Slightly different lengths, so a list reads as rows of text and not as stripes.
                  SkeletonText(style: title, widths: [i.isEven ? 0.62 : 0.48]),
                  if (subtitle) ...[
                    const SizedBox(height: 2),
                    SkeletonText(style: t.bodySmall, widths: [i.isEven ? 0.38 : 0.44]),
                  ],
                  if (large && trailing) ...[
                    const SizedBox(height: 2),
                    SkeletonText(style: t.bodyLarge, widths: const [0.3]),
                  ],
                ],
              ),
            ),
            if (trailing && !large) ...[
              const SizedBox(width: AppSpace.m),
              SizedBox(width: 64, child: SkeletonText(style: t.bodyLarge, widths: const [1])),
            ],
          ],
        ),
      ),
    );
    return _skeletonRows(
      context: context,
      count: count,
      card: card,
      dividerIndent: icon ? ListRow.textInsetOf(context) : AppSpace.gutter,
      row: row,
    );
  }
}

/// The skeleton of a `LedgerRow` (a transaction: 44 token, name, status line, amount), with `TxnRow`'s gaps and
/// padding, and the amount dropping under the status line at large text like the real row. [count] rows in one
/// grouped card, or one tile per row with [standalone] (Review).
class SkeletonLedgerRow extends StatelessWidget {
  const SkeletonLedgerRow({super.key, this.count = 1, this.standalone = false, this.card = true});
  final int count;
  final bool standalone;

  /// False draws the rows bare (inside a card the caller already has). Ignored when [standalone].
  final bool card;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final amount = SizedBox(
      width: 56,
      child: SkeletonText(style: moneyFor(context, MoneySize.row), widths: const [1]),
    );
    Widget row(int i) => Padding(
      padding: EdgeInsets.symmetric(
        horizontal: standalone ? AppSpace.m + 2 : AppSpace.gutter,
        vertical: standalone ? 14 : AppSpace.m,
      ),
      child: Row(
        crossAxisAlignment: stacked ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          const SkeletonBox(height: AppSizes.tile, circle: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                SkeletonText(style: rowTitleStyle(context), widths: [i.isEven ? 0.62 : 0.48]),
                const SizedBox(height: 2),
                SkeletonText(style: t.bodySmall, widths: [i.isEven ? 0.38 : 0.44]),
                if (stacked) ...[const SizedBox(height: 4), amount],
              ],
            ),
          ),
          if (!stacked) ...[const SizedBox(width: 10), amount],
        ],
      ),
    );
    if (standalone) {
      Widget tile(Widget child) => DecoratedBox(
        decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(AppRadii.row)),
        child: child,
      );
      return Column(
        children: [
          for (var i = 0; i < count; i++) ...[if (i > 0) const SizedBox(height: AppSpace.rowGap), tile(row(i))],
        ],
      );
    }
    return _skeletonRows(
      context: context,
      count: count,
      card: card,
      dividerIndent: AppSpace.gutter + AppSizes.tile + 12,
      row: row,
    );
  }
}

/// The skeleton of a `SectionHeader` (padding 4 / 24 / 0 / 8, titleLarge line). [action] reserves the 48 dp "See all"
/// button's height when the real header has one.
class SkeletonSectionHeader extends StatelessWidget {
  const SkeletonSectionHeader({super.key, this.action = false});
  final bool action;

  @override
  Widget build(BuildContext context) {
    final line = capSectionTitle(SkeletonText(style: Theme.of(context).textTheme.titleLarge, widths: const [0.4]));
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, AppSpace.l, 0, AppSpace.s),
      // Same rule as the real header: past the stacking scale the action sits under the title.
      child: action && stackSectionAction(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                line,
                const SizedBox(height: kMinInteractiveDimension),
              ],
            )
          : ConstrainedBox(
              constraints: BoxConstraints(minHeight: action ? kMinInteractiveDimension : 0),
              child: Row(children: [Expanded(child: line)]),
            ),
    );
  }
}

/// The skeleton of a `DayHeader` (padding 16 / [topPad] / 16 / 8, group label line). Pass the same [topPad] as the real
/// header: the first day under an info line uses `AppSpace.s`.
class SkeletonDayHeader extends StatelessWidget {
  const SkeletonDayHeader({super.key, this.topPad = AppSpace.l});
  final double topPad;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(AppSpace.gutter, topPad, AppSpace.gutter, AppSpace.s),
    child: SkeletonText(
      style: GroupedSection.headerStyle(context),
      widths: const [0.3],
    ),
  );
}

/// The hero card while it loads: the label, the big figure and a detail line, on the card's own radius, at least
/// [height] tall (it grows with the text size).
class SkeletonHero extends StatelessWidget {
  const SkeletonHero({super.key, this.height = 200, this.ring = false});
  final double height;

  /// Draws the ring on the right (Plan, Credit cards).
  final bool ring;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SkeletonText(style: t.bodyMedium, widths: const [0.45]),
        const SizedBox(height: AppSpace.s),
        SkeletonText(style: t.displaySmall, widths: const [0.7]),
        const SizedBox(height: AppSpace.s),
        SkeletonText(style: t.bodySmall, widths: const [0.55]),
      ],
    );
    return Container(
      constraints: BoxConstraints(minHeight: height),
      padding: const EdgeInsets.all(AppSpace.l),
      decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(AppRadii.xl)),
      child: ring
          ? Row(
              children: [
                Expanded(child: text),
                const SizedBox(width: AppSpace.m),
                const SkeletonBox(height: 76, circle: true),
              ],
            )
          : text,
    );
  }
}

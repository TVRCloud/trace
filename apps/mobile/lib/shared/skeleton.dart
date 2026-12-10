import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'motion.dart';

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

/// Bars the height of a line of [style] (scaled with the person's text size, so the placeholder grows at 200% text
/// like the text it stands in for). [widths] are fractions of the row, one per line.
class SkeletonText extends StatelessWidget {
  const SkeletonText({super.key, this.style, this.widths = const [0.6]});
  final TextStyle? style;
  final List<double> widths;

  @override
  Widget build(BuildContext context) {
    final s = style ?? Theme.of(context).textTheme.bodyMedium!;
    final size = MediaQuery.textScalerOf(context).scale(s.fontSize ?? 14);
    final line = size * (s.height ?? 1.3);
    final bar = size * 0.72;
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

/// A list row: the round tile, a title and a subtitle line, and an amount on the right. Rows of [count] in one
/// grouped card with dividers, the same insets as `ListRow` and `LedgerRow`, so the real rows land where these were.
class SkeletonListRow extends StatelessWidget {
  const SkeletonListRow({super.key, this.count = 1, this.trailing = true, this.card = true});
  final int count;
  final bool trailing;

  /// False draws the rows bare (inside a card the caller already has).
  final bool card;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget row(int i) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.m),
      child: Row(
        children: [
          const SkeletonBox(height: AppSizes.tile, circle: true),
          const SizedBox(width: AppSpace.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Slightly different lengths, so a list reads as rows of text and not as stripes.
                SkeletonText(style: t.titleSmall, widths: [i.isEven ? 0.62 : 0.48]),
                SkeletonText(style: t.bodySmall, widths: [i.isEven ? 0.38 : 0.44]),
              ],
            ),
          ),
          if (trailing) ...[
            const SizedBox(width: AppSpace.m),
            SizedBox(
              width: 64,
              child: SkeletonText(style: t.titleSmall, widths: const [1]),
            ),
          ],
        ],
      ),
    );
    final rows = Column(
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) const Divider(indent: AppSpace.gutter + AppSizes.tile + AppSpace.m, height: 1),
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

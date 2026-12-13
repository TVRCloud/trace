import 'package:flutter/material.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../theme/tokens.dart';
import 'txn_sheet_parts.dart';

/// Spent, Received, Moved or Lent as a pill with a thumb that slides to the choice and takes its colour (red, green,
/// graphite, ember). Touch-down responds; the thumb never overshoots. [kind] is `expense`, `income`, `transfer` or
/// `lend`. Lent is not a ledger write: the sheet hands it to the loan form. Set [showLend] false to offer three.
class KindSwitch extends StatelessWidget {
  const KindSwitch({super.key, required this.kind, required this.onChanged, this.enabled = true, this.showLend = false});
  final String kind;
  final ValueChanged<String> onChanged;
  final bool enabled;
  final bool showLend;

  static const kinds = ['expense', 'income', 'transfer', 'lend'];

  /// Position of [kind] left to right; the content under the switch slides in from that side.
  static int indexOf(String kind) => kinds.indexOf(kind).clamp(0, kinds.length - 1);

  static Color tintOf(BuildContext context, String kind) => switch (kind) {
    'transfer' => RowColors.graphite,
    'lend' => context.colors.hero,
    _ => txnTint(context, kind == 'income'),
  };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final tint = tintOf(context, kind);
    final light = context.brightness == Brightness.light;
    final shown = showLend ? kinds : kinds.sublist(0, 3);
    final index = shown.indexOf(kind).clamp(0, shown.length - 1);
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    // Text on the thumb: graphite and ember are too faint as text on white, so those use ink and link.
    Color label(String k, bool on) => !on
        ? c.ink2
        : switch (k) {
            'transfer' => c.ink,
            'lend' => c.link,
            _ => tintOf(context, k),
          };

    Widget seg(String k, String text) {
      final on = kind == k;
      return Semantics(
        button: true,
        selected: on,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (!enabled || on) return;
            Haptics.select();
            onChanged(k);
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.tapTarget),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xs),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: AnimatedDefaultTextStyle(
                    duration: Motion.of(context, Motion.fast),
                    style: t.labelLarge!.copyWith(color: label(k, on), fontWeight: FontWeight.w700),
                    child: Text(text),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget segFor(String k) => switch (k) {
      'income' => seg(k, 'Received'),
      'transfer' => seg(k, 'Moved'),
      'lend' => seg(k, 'Lent'),
      _ => seg(k, 'Spent'),
    };

    final thumbFill = Color.alphaBlend(tint.withValues(alpha: light ? 0.14 : 0.2), light ? c.card : c.card2);
    // At large text four labels do not fit one row: two rows of two, the chosen one filled, no sliding thumb.
    if (large) {
      return Semantics(
        container: true,
        label: 'Type',
        child: Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: light ? c.card2 : c.bg, borderRadius: BorderRadius.circular(AppRadii.lg)),
          child: Column(
            children: [
              for (var r = 0; r < shown.length; r += 2)
                Row(
                  children: [
                    for (final k in shown.skip(r).take(2))
                      Expanded(
                        child: AnimatedContainer(
                          duration: Motion.of(context, Motion.base),
                          curve: Motion.settle,
                          decoration: BoxDecoration(
                            color: kind == k ? thumbFill : Colors.transparent,
                            borderRadius: BorderRadius.circular(AppRadii.md),
                          ),
                          child: segFor(k),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      );
    }

    return Semantics(
      container: true,
      label: 'Type',
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: light ? c.card2 : c.bg, borderRadius: BorderRadius.circular(AppRadii.pill)),
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedAlign(
                alignment: Alignment(shown.length == 1 ? 0 : -1 + 2 * index / (shown.length - 1), 0),
                duration: Motion.of(context, Motion.base),
                curve: Motion.settle,
                child: FractionallySizedBox(
                  widthFactor: 1 / shown.length,
                  heightFactor: 1,
                  child: TweenAnimationBuilder<Color?>(
                    tween: ColorTween(end: tint),
                    duration: Motion.of(context, Motion.base),
                    builder: (_, col, _) => DecoratedBox(
                      decoration: BoxDecoration(
                        color: Color.alphaBlend(
                          (col ?? tint).withValues(alpha: light ? 0.14 : 0.2),
                          light ? c.card : c.card2,
                        ),
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                        boxShadow: AppShadows.sm(context.brightness),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Row(children: [for (final k in shown) Expanded(child: segFor(k))]),
          ],
        ),
      ),
    );
  }
}

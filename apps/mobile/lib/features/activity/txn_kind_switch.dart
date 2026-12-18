import 'package:flutter/material.dart';
import '../../shared/glide_pill.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../theme/tokens.dart';
import 'txn_sheet_parts.dart';

/// Spent, Received, Moved or Lent as a pill with a thumb that glides to the choice ([GlideSegments], draggable) and takes its colour (red, green,
/// graphite, ember). Touch-down responds; the thumb never overshoots. [kind] is `expense`, `income`, `transfer` or
/// `lend`. Lent is not a ledger write: the sheet hands it to the loan form. Set [showLend] false to offer three.
class KindSwitch extends StatelessWidget {
  const KindSwitch({super.key, required this.kind, required this.onChanged, this.enabled = true, this.showLend = false, this.neutral = false});
  final String kind;
  final ValueChanged<String> onChanged;
  final bool enabled;
  final bool showLend;

  /// The selected segment stays graphite (ink label) instead of the kind's colour: for sheets where the kind is a plain
  /// choice, not a money direction.
  final bool neutral;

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
    final light = context.brightness == Brightness.light;
    final shown = showLend ? kinds : kinds.sublist(0, 3);
    final index = shown.indexOf(kind).clamp(0, shown.length - 1);
    // Text on the thumb: graphite and ember are too faint as text on white, so those use ink and link.
    Color label(String k, bool on) => !on
        ? c.ink2
        : neutral
        ? c.ink
        : switch (k) {
            'transfer' => c.ink,
            'lend' => c.link,
            _ => tintOf(context, k),
          };

    Widget seg(String k, String text, String shownKind) {
      // The label lights up under the thumb (the previewed segment while scrubbing); the semantics follow the real choice.
      final lit = shownKind == k;
      return Semantics(
        button: true,
        selected: kind == k,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (!enabled || kind == k) return;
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
                    style: t.labelLarge!.copyWith(color: label(k, lit)),
                    child: Text(text),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget segFor(String k, String shownKind) => switch (k) {
      'income' => seg(k, 'Received', shownKind),
      'transfer' => seg(k, 'Moved', shownKind),
      'lend' => seg(k, 'Lent', shownKind),
      _ => seg(k, 'Spent', shownKind),
    };

    // Labels are short and the switch is a fixed-height control: cap them at 1.3x so it stays one row of equal
    // segments at any system text size.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Semantics(
      container: true,
      label: 'Type',
      child: Container(
        // 4 round 48 dp segments: the switch is as tall as a field (AppSizes.button, 56).
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: light ? c.card2 : c.bg, borderRadius: BorderRadius.circular(AppRadii.pill)),
        child: GlideSegments(
          count: shown.length,
          index: index,
          scrub: enabled,
          onSelect: (i) => onChanged(shown[i]),
          // Tinted from the segment under the pill, like the lit label, so the two always match (also while scrubbing).
          pillBuilder: (context, at) {
            final tint = neutral ? c.ink : tintOf(context, shown[at]);
            return TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: tint),
              duration: Motion.of(context, Motion.base),
              builder: (_, col, _) => DecoratedBox(
                decoration: BoxDecoration(
                  color: Color.alphaBlend((col ?? tint).withValues(alpha: light ? 0.14 : 0.2), light ? c.card : c.card2),
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                  boxShadow: AppShadows.sm(context.brightness),
                ),
              ),
            );
          },
          builder: (context, at) => Row(children: [for (final k in shown) Expanded(child: segFor(k, shown[at]))]),
        ),
      ),
      ),
    );
  }
}

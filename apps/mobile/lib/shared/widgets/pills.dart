import 'package:flutter/material.dart';
import '../../theme/tokens.dart';
import '../glide_pill.dart';
import '../haptics.dart';
import '../motion.dart';
import '../scale.dart';

/// Icon + text pill. Never colour alone.
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.icon, required this.label, this.tone = PillTone.neutral});
  final IconData icon;
  final String label;
  final PillTone tone;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (bg, fg) = switch (tone) {
      PillTone.good => (c.income.withValues(alpha: 0.12), c.ink),
      PillTone.bad => (c.expense.withValues(alpha: 0.12), c.ink),
      PillTone.warn => (c.warningSurface, c.onWarningSurface),
      PillTone.neutral => (Color.alphaBlend(c.card2, c.bg), c.ink2),
    };
    final iconColor = switch (tone) {
      PillTone.good => c.income,
      PillTone.bad => c.expense,
      PillTone.warn => c.onWarningSurface,
      PillTone.neutral => c.ink2,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: scaledIconSize(context, 14), color: iconColor),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(color: fg, fontWeight: FontWeight.w600),
              softWrap: true,
            ),
          ),
        ],
      ),
    );
  }
}

enum PillTone { good, bad, warn, neutral }

/// Tinted filter chip with a chevron, used to pick an account. Quiet by
/// design: it filters the list, it is not the page's primary action. [detail]
/// is a quieter second part after the label (an account's "HDFC · •• 4321").
/// The pill draws 36 tall but takes taps over [AppSizes.fieldTarget].
class AccountPill extends StatelessWidget {
  const AccountPill({
    super.key,
    required this.label,
    required this.onTap,
    this.icon = Icons.account_balance_wallet_outlined,
    this.semanticsHint,
    this.detail,
    this.semanticsLabel,
  });
  final String label;
  final VoidCallback? onTap;
  final IconData icon;
  final String? semanticsHint;
  final String? detail;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final fg = c.ink;
    final labelStyle = t.labelMedium?.copyWith(color: fg, fontWeight: FontWeight.w600);
    return Semantics(
      button: true,
      label: semanticsLabel ?? label,
      hint: semanticsHint,
      excludeSemantics: true,
      child: GestureDetector(
        // The space around the pill up to 48 tall is part of its target.
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.fieldTarget),
          child: Align(
            widthFactor: 1,
            heightFactor: 1,
            child: Pressable(
              child: Material(
                color: Color.alphaBlend(c.card2, c.bg),
                // A picker trigger: the outline holds 3:1 on the page (WCAG 1.4.11).
                shape: StadiumBorder(side: BorderSide(color: c.fieldBorder)),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: onTap,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 36),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(AppSpace.m, 6, AppSpace.s, 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: 16, color: c.ink2),
                          const SizedBox(width: AppSpace.s),
                          Flexible(
                            child: Text.rich(
                              TextSpan(
                                text: label,
                                children: [
                                  if (detail != null)
                                    TextSpan(
                                      text: '  $detail',
                                      style: t.bodySmall?.copyWith(color: c.ink2),
                                    ),
                                ],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: labelStyle,
                            ),
                          ),
                          const SizedBox(width: AppSpace.xs),
                          Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: c.ink2),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Marks what sits on the hero card ([HeroCard] puts it there), so a control can pick the colours that read on that
/// surface instead of the page's.
class HeroSurfaceScope extends InheritedWidget {
  const HeroSurfaceScope({super.key, required super.child});

  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<HeroSurfaceScope>() != null;

  @override
  bool updateShouldNotify(HeroSurfaceScope old) => false;
}

/// iOS segmented control: capsule track, raised thumb on the selection. The thumb is the shared gliding pill
/// ([GlideSegments]): it glides to the new choice, can be dragged along the row, and the choice changes on release.
/// At large text the segments wrap onto several rows and each draws its own thumb (a pill cannot glide across rows).
class SegmentedPills<T> extends StatelessWidget {
  const SegmentedPills({
    super.key,
    required this.values,
    required this.labelOf,
    required this.selected,
    required this.onChanged,
    this.countOf,
  });
  final List<T> values;
  final String Function(T) labelOf;
  final int? Function(T)? countOf;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final index = values.indexOf(selected);
    final light = context.brightness == Brightness.light;
    // Light: grey track, white thumb. Dark: the thumb must be the lighter
    // of the two, so the track drops to the card tone.
    final thumb = BoxDecoration(
      color: light ? c.card : AppFixed.segmentThumbDark,
      borderRadius: BorderRadius.circular(AppRadii.pill),
      boxShadow: AppShadows.sm(context.brightness),
    );

    Widget seg(T v, {bool drawThumb = false, int? lit}) {
      // [lit]: the segment under the thumb while scrubbing, so its label lights up before the release.
      final on = lit == null ? v == selected : values.indexOf(v) == lit;
      final n = countOf?.call(v);
      return Semantics(
        button: true,
        selected: v == selected,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (v == selected) return;
            Haptics.select();
            onChanged(v);
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            alignment: Alignment.center,
            decoration: drawThumb && v == selected ? thumb : null,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: AnimatedDefaultTextStyle(
                    duration: Motion.of(context, Motion.fast),
                    style: t.labelMedium!.copyWith(color: on ? c.ink : c.ink2, fontWeight: on ? FontWeight.w600 : FontWeight.w500),
                    child: Text(labelOf(v), textAlign: TextAlign.center),
                  ),
                ),
                if (n != null && n > 0) ...[
                  const SizedBox(width: 6),
                  Pop(
                    value: n,
                    child: Text(
                      '$n',
                      style: t.labelMedium?.copyWith(color: c.ink3),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    // Dark on the hero card: the card tone almost matches the lifted hero surface, so the track sinks to the page tone
    // (a recessed well) with the hero's hairline round it; the thumb then stands clear of it (test/contrast_test.dart).
    final onHero = !light && HeroSurfaceScope.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      // Wrapped onto several lines at large text, a pill radius would make an oval: a card radius there.
      decoration: BoxDecoration(
        color: light ? c.card2 : (onHero ? c.bg : c.card),
        border: onHero ? Border.all(color: c.heroLine) : null,
        borderRadius: BorderRadius.circular(large ? AppRadii.lg : AppRadii.pill),
      ),
      child: large
          ? Wrap(alignment: WrapAlignment.center, children: [for (final v in values) seg(v, drawThumb: true)])
          : index < 0
          // Nothing selected (a value not in the list): no pill, every label quiet.
          ? Row(children: [for (final v in values) Expanded(child: seg(v))])
          : GlideSegments(
              count: values.length,
              index: index,
              onSelect: (i) => onChanged(values[i]),
              pill: DecoratedBox(decoration: thumb),
              builder: (context, shown) => Row(children: [for (final v in values) Expanded(child: seg(v, lit: shown))]),
            ),
    );
  }
}

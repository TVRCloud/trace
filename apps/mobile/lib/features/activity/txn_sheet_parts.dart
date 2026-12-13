import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/money.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'txn_entry_panel.dart';

/// Colour of a debit (red) or a credit (green). Drives the figure, the glow,
/// the type switch and the primary button, so the form says what it is
/// before anything is read.
Color txnTint(BuildContext context, bool income) => income ? context.colors.income : context.colors.expense;

/// Text and icon colour on a [txnTint] fill: white on the deeper light
/// tints, near black on the brighter dark ones (both pass 4.5:1).
Color onTxnTint(BuildContext context) => context.brightness == Brightness.light ? AppFixed.white : AppFixed.nearBlack;

/// Debit or Credit as a pill with a thumb that slides to the choice and
/// takes its colour. Touch-down responds; the thumb never overshoots.
class TypeSwitch extends StatelessWidget {
  const TypeSwitch({super.key, required this.income, required this.onChanged, this.enabled = true});
  final bool income;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final tint = txnTint(context, income);
    final light = context.brightness == Brightness.light;

    Widget seg(bool isIncome, String label, IconData icon) {
      final on = income == isIncome;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (!enabled || on) return;
              Haptics.select();
              onChanged(isIncome);
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: AppSizes.tapTarget),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.s),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ExcludeSemantics(child: Icon(icon, size: 16, color: on ? tint : c.ink2)),
                        const SizedBox(width: 6),
                        AnimatedDefaultTextStyle(
                          duration: Motion.of(context, Motion.fast),
                          style: t.labelLarge!.copyWith(color: on ? tint : c.ink2, fontWeight: FontWeight.w700),
                          child: Text(label),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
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
                alignment: income ? Alignment.centerRight : Alignment.centerLeft,
                duration: Motion.of(context, Motion.base),
                curve: Motion.settle,
                child: FractionallySizedBox(
                  widthFactor: 0.5,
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
            Row(
              children: [seg(false, 'Debit', LucideIcons.arrowUpRight), seg(true, 'Credit', LucideIcons.arrowDownLeft)],
            ),
          ],
        ),
      ),
    );
  }
}

/// The amount as the hero of a sheet: a very large figure in the type's
/// colour with a soft glow of the same colour behind it. A digit ticks in
/// with a small pop; a rejected key shakes it. Pass [onTap] to make it open
/// the keypad.
class AmountHero extends StatelessWidget {
  const AmountHero({
    super.key,
    required this.text,
    required this.income,
    this.onTap,
    this.rejected = 0,
    this.semanticLabel,
    this.semanticHint,
    this.below,
    this.locked = false,
    this.neutral = false,
    this.symbol,
    this.framed = false,
  });

  /// Inside an [EntryPanel]: the panel carries the colour wash, so no glow of its own and less air around it.
  final bool framed;

  /// Sign in front of the figure: the base currency's when null, "$" for a
  /// spend in dollars.
  final String? symbol;

  /// The amount as typed, without the rupee sign. Empty shows a quiet zero.
  final String text;
  final bool income;

  /// A transfer: no sign and no red or green, the figure is plain ink on a
  /// graphite glow (money moved, not earned or spent).
  final bool neutral;
  final VoidCallback? onTap;
  final int rejected;
  final String? semanticLabel;
  final String? semanticHint;

  /// Shown under the figure (balance line, hint, or the fixed note).
  final Widget? below;

  /// A value that cannot be changed: the figure is drawn without a press.
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tint = neutral ? RowColors.graphite : txnTint(context, income);
    final empty = text.isEmpty;
    final light = context.brightness == Brightness.light;
    final style = moneyStyle(
      context,
      size: 56,
      weight: FontWeight.w800,
      color: empty ? c.ink3 : (neutral ? c.ink : tint),
    );
    final figure = Shake(
      trigger: rejected,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!empty && !neutral) ...[
              Text(income ? '+' : '−', style: style.copyWith(fontWeight: FontWeight.w600)),
              // At this size and tracking the sign touched the currency sign; a hair of room keeps them apart.
              SizedBox(width: (style.fontSize ?? 40) * 0.08),
            ],
            Pop(
              value: text,
              child: Text('${symbol ?? currencySymbol(baseCurrencyCode)}${empty ? '0' : text}', style: style),
            ),
          ],
        ),
      ),
    );
    Widget hero = Stack(
      alignment: Alignment.center,
      children: [
        if (!framed)
          Positioned.fill(
            child: IgnorePointer(
              child: TweenAnimationBuilder<Color?>(
                tween: ColorTween(end: tint),
                duration: Motion.of(context, Motion.slow),
                builder: (_, col, _) => DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      radius: 0.75,
                      colors: [
                        (col ?? tint).withValues(alpha: empty ? 0.07 : (light ? 0.13 : 0.24)),
                        (col ?? tint).withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        Padding(
          padding: EdgeInsets.symmetric(vertical: framed ? AppSpace.s : AppSpace.l, horizontal: AppSpace.s),
          child: figure,
        ),
      ],
    );
    if (onTap != null) {
      hero = Pressable(
        scale: 0.98,
        child: GestureDetector(
          key: const Key('amountDisplay'),
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: hero,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: onTap != null,
          label: semanticLabel,
          hint: semanticHint,
          excludeSemantics: semanticLabel != null,
          child: hero,
        ),
        ?below,
      ],
    );
  }
}

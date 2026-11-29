import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/models.dart';
import '../../core/category_style.dart';
import '../../core/labels.dart';
import '../../core/money.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// The quick categories offered for a debit and for a credit.
const expenseCategories = [
  'food',
  'groceries',
  'transport',
  'shopping',
  'bills',
  'entertainment',
  'health',
  'rent',
  'other',
];
const incomeCategories = ['salary', 'income', 'other'];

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

/// Category picker as a grid of tiles: the glyph on its own colour, a ring
/// and a small lift on the chosen one, a haptic tick. A last "Custom" tile
/// opens a text field for anything not in [options]. [controller] holds the
/// category (the same value the server stores).
class CategoryGrid extends StatefulWidget {
  const CategoryGrid({super.key, required this.options, required this.controller, this.enabled = true});
  final List<String> options;
  final TextEditingController controller;
  final bool enabled;

  @override
  State<CategoryGrid> createState() => _CategoryGridState();
}

class _CategoryGridState extends State<CategoryGrid> {
  late bool _custom = _isCustom();
  final _focus = FocusNode();

  bool _isCustom() {
    final v = widget.controller.text.trim().toLowerCase();
    return v.isNotEmpty && !widget.options.contains(v);
  }

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
  }

  @override
  void didUpdateWidget(CategoryGrid old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _focus.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _pick(String cat) {
    Haptics.select();
    setState(() => _custom = false);
    widget.controller.text = cat;
  }

  void _openCustom() {
    Haptics.select();
    setState(() => _custom = true);
    if (widget.options.contains(widget.controller.text.trim().toLowerCase())) {
      widget.controller.clear();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final typed = widget.controller.text.trim().toLowerCase();
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final cols = large ? 3 : 4;
    const gap = AppSpace.s;
    final customOn = _custom || (typed.isNotEmpty && !widget.options.contains(typed));
    return Semantics(
      container: true,
      label: 'Category',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (_, box) {
              final w = (box.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: AppSpace.m,
                children: [
                  for (final cat in widget.options)
                    SizedBox(
                      width: w,
                      child: _CategoryTileButton(
                        label: categoryLabel(cat),
                        style: categoryStyle(cat),
                        selected: !customOn && typed == cat,
                        onTap: widget.enabled ? () => _pick(cat) : null,
                      ),
                    ),
                  SizedBox(
                    width: w,
                    child: _CategoryTileButton(
                      label: 'Custom',
                      style: CategoryStyle(LucideIcons.pencil, context.colors.ink2),
                      selected: customOn,
                      onTap: widget.enabled ? _openCustom : null,
                    ),
                  ),
                ],
              );
            },
          ),
          AnimatedSize(
            duration: Motion.of(context, Motion.base),
            curve: Motion.settle,
            alignment: Alignment.topCenter,
            child: customOn
                ? Padding(
                    padding: const EdgeInsets.only(top: AppSpace.m),
                    child: TextField(
                      controller: widget.controller,
                      focusNode: _focus,
                      enabled: widget.enabled,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.done,
                      decoration: const InputDecoration(
                        hintText: 'Type a category',
                        prefixIcon: Icon(LucideIcons.tag, size: 18),
                      ),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

class _CategoryTileButton extends StatelessWidget {
  const _CategoryTileButton({required this.label, required this.style, required this.selected, required this.onTap});
  final String label;
  final CategoryStyle style;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final light = context.brightness == Brightness.light;
    final tone = style.color;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Pressable(
        scale: 0.94,
        enabled: onTap != null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedScale(
                scale: selected ? 1.06 : 1,
                duration: Motion.of(context, Motion.base),
                curve: Motion.settle,
                child: AnimatedContainer(
                  duration: Motion.of(context, Motion.base),
                  curve: Motion.settle,
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: tone.withValues(alpha: selected ? (light ? 0.24 : 0.34) : (light ? 0.12 : 0.18)),
                    border: Border.all(color: selected ? tone : Colors.transparent, width: 2),
                  ),
                  child: Icon(style.icon, size: 24, color: tone),
                ),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: AnimatedDefaultTextStyle(
                  duration: Motion.of(context, Motion.fast),
                  style: t.labelSmall!.copyWith(
                    color: selected ? c.ink : c.ink2,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                  child: Text(label, maxLines: 1),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A rounded chip that shows one value and opens its picker (account, date).
class InfoChip extends StatelessWidget {
  const InfoChip({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.semanticLabel,
    this.trailing,
    this.fill,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final Widget? trailing;

  /// The chip's own colour; card2 when null. Inside an [EntryPanel] it is the card colour so it lifts off the panel.
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: onTap != null,
      label: semanticLabel ?? label,
      excludeSemantics: true,
      onTap: onTap,
      child: Pressable(
        scale: 0.96,
        enabled: onTap != null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap == null
              ? null
              : () {
                  Haptics.select();
                  onTap!();
                },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.tapTarget),
            child: DecoratedBox(
              decoration: BoxDecoration(color: fill ?? c.card2, borderRadius: BorderRadius.circular(AppRadii.pill)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.m, vertical: AppSpace.s),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 16, color: c.ink2),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.labelLarge),
                    ),
                    if (trailing != null) ...[const SizedBox(width: 6), trailing!],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum SubmitPhase { idle, busy, done }

/// The primary action of a sheet. Idle shows the label; busy a spinner and
/// the busy label; done a check that scales in, so a save reads as
/// finished before the sheet closes. [tint] recolours it (a debit, a
/// credit); null keeps the theme's colour.
class SheetPrimaryButton extends StatelessWidget {
  const SheetPrimaryButton({
    super.key,
    required this.label,
    required this.busyLabel,
    required this.onPressed,
    this.phase = SubmitPhase.idle,
    this.tint,
  });
  final String label;
  final String busyLabel;
  final VoidCallback? onPressed;
  final SubmitPhase phase;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final working = phase != SubmitPhase.idle;
    final fill = tint ?? c.primary;
    final on = tint == null ? c.onPrimary : onTxnTint(context);
    return Semantics(
      liveRegion: true,
      child: SizedBox(
        height: AppSizes.button,
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.base),
          curve: Motion.settle,
          child: FilledButton(
            onPressed: phase == SubmitPhase.idle ? onPressed : null,
            style: FilledButton.styleFrom(
              backgroundColor: fill,
              foregroundColor: on,
              disabledBackgroundColor: working ? fill : c.ink.withValues(alpha: 0.08),
              disabledForegroundColor: working ? on : c.ink3,
              minimumSize: const Size.fromHeight(AppSizes.button),
            ),
            child: AnimatedSwitcher(
              duration: Motion.of(context, Motion.fast),
              switchInCurve: Motion.settle,
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: ScaleTransition(scale: Tween(begin: 0.8, end: 1.0).animate(a), child: child),
              ),
              child: switch (phase) {
                SubmitPhase.idle => Text(label, key: const ValueKey('idle')),
                SubmitPhase.busy => Row(
                  key: const ValueKey('busy'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: on)),
                    const SizedBox(width: 10),
                    Text(busyLabel),
                  ],
                ),
                SubmitPhase.done => Icon(
                  LucideIcons.check,
                  key: const ValueKey('done'),
                  size: 26,
                  semanticLabel: 'Done',
                  color: on,
                ),
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// How long the check shows before a sheet closes (none with animations off).
Duration doneHold(BuildContext context) => Motion.of(context, const Duration(milliseconds: 520));

/// Spent, Received, Moved or Lent as a pill with a thumb that slides to the choice and takes its colour (red, green,
/// graphite, ember). Touch-down responds; the thumb never overshoots. [kind] is `expense`, `income`, `transfer` or
/// `lend`. Lent is not a ledger write: the sheet hands it to the loan form. Set [showLend] false to offer three.
class KindSwitch extends StatelessWidget {
  const KindSwitch({super.key, required this.kind, required this.onChanged, this.enabled = true, this.showLend = true});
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

/// The amount panel at the top of the New entry sheet. A quiet surface with the faintest wash of the kind's colour
/// from the top, the account and date on top, the big figure, the currency strip, and under a hairline the note ("What
/// was it for?"). Changing the kind recolours it in one smooth step.
class EntryPanel extends StatelessWidget {
  const EntryPanel({
    super.key,
    required this.tint,
    required this.top,
    required this.figure,
    required this.note,
    this.under,
  });
  final Color tint;

  /// Above the figure: where the money sits and when (account and date chips; the date alone for a transfer).
  final Widget top;
  final Widget figure;
  final Widget? under;
  final Widget note;

  /// Where the content starts.
  static const inset = AppSpace.gutter + 2;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final light = context.brightness == Brightness.light;
    final base = light ? c.bg : c.card2;
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: tint),
      duration: Motion.of(context, Motion.slow),
      curve: Motion.settle,
      builder: (_, col, child) {
        final tone = col ?? tint;
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.lg),
            border: Border.all(color: c.line),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color.alphaBlend(tone.withValues(alpha: light ? 0.04 : 0.07), base),
                base,
              ],
            ),
          ),
          child: child,
        );
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(inset, AppSpace.m, AppSpace.gutter, AppSpace.xs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            top,
            figure,
            if (under != null) ...[under!, const SizedBox(height: AppSpace.s)],
            Divider(height: 1, thickness: 1, color: c.line),
            note,
          ],
        ),
      ),
    );
  }
}

/// Swaps [child] when the kind changes, sliding the new part in from the side of the chosen segment (right when
/// moving right along the switch, left when moving left) while the old part fades. Reduced motion: a plain fade.
class SlideSwap extends StatefulWidget {
  const SlideSwap({super.key, required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  State<SlideSwap> createState() => _SlideSwapState();
}

class _SlideSwapState extends State<SlideSwap> {
  int _dir = 1;

  @override
  void didUpdateWidget(SlideSwap old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) _dir = widget.index > old.index ? 1 : -1;
  }

  @override
  Widget build(BuildContext context) {
    final reduced = Motion.reduced(context);
    // No AnimatedSize under reduced motion: at zero duration a nested one re-dirties itself during layout.
    if (reduced) return widget.child;
    return AnimatedSize(
      duration: Motion.of(context, Motion.base),
      curve: Motion.settle,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: Motion.of(context, Motion.base),
        switchInCurve: Motion.settle,
        switchOutCurve: Curves.easeOut,
        layoutBuilder: (cur, prev) => Stack(
          alignment: Alignment.topCenter,
          children: [
            for (final p in prev) Positioned(left: 0, right: 0, top: 0, child: p),
            ?cur,
          ],
        ),
        transitionBuilder: (child, anim) {
          final incoming = child.key == widget.child.key;
          final fade = FadeTransition(opacity: anim, child: child);
          final from = Offset(0.12 * (incoming ? _dir : -_dir), 0);
          return SlideTransition(
            position: Tween(begin: from, end: Offset.zero).animate(anim),
            child: fade,
          );
        },
        child: widget.child,
      ),
    );
  }
}

/// What Lent shows instead of the form: money lent comes back, so it lives as a loan with a person, a due date and
/// repayments. The sheet's button hands over to the loan form.
class LendHandOff extends StatelessWidget {
  const LendHandOff({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    Widget line(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: AppSpace.m),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: c.ink2),
          const SizedBox(width: AppSpace.m),
          Expanded(child: Text(text, style: t.bodyMedium)),
        ],
      ),
    );
    return Card(
      margin: EdgeInsets.zero,
      color: Color.alphaBlend(c.hero.withValues(alpha: 0.08), context.brightness == Brightness.light ? c.bg : c.card2),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.gutter),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: c.hero.withValues(alpha: 0.2)),
                  child: Icon(LucideIcons.handCoins, size: 20, color: c.link),
                ),
                const SizedBox(width: AppSpace.m),
                Expanded(child: Text('Lent money comes back', style: t.titleMedium)),
              ],
            ),
            line(LucideIcons.user, 'It is kept as a loan, with who has it.'),
            line(LucideIcons.calendarClock, 'Add when it is due, so you are reminded.'),
            line(LucideIcons.listChecks, 'Note each repayment as it arrives.'),
          ],
        ),
      ),
    );
  }
}

/// From and To as two stacked cards with a round swap button between them.
/// Tapping a card picks that account; the swap turns half a circle while the
/// two names trade places. A picked account's balance sits under its name.
class TransferEnds extends StatelessWidget {
  const TransferEnds({
    super.key,
    required this.from,
    required this.to,
    required this.onPickFrom,
    required this.onPickTo,
    required this.onSwap,
    this.swaps = 0,
    this.enabled = true,
    this.hidden = false,
  });
  final Account? from;
  final Account? to;
  final VoidCallback? onPickFrom;
  final VoidCallback? onPickTo;
  final VoidCallback? onSwap;

  /// How many times the pair was swapped; each swap adds a half turn.
  final int swaps;
  final bool enabled;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final light = context.brightness == Brightness.light;

    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    Widget end(String label, Account? a, VoidCallback? onTap) {
      final t = Theme.of(context).textTheme;
      final name = a?.name ?? 'Choose account';
      final balance = a == null ? null : (hidden ? '••••' : formatPaise(a.balance));
      return Semantics(
        button: onTap != null,
        label: a == null
            ? '$label account, not set. Choose'
            : '$label account, ${a.name}, ${hidden ? 'balance hidden' : spokenPaise(a.balance)}. Change',
        excludeSemantics: true,
        onTap: onTap,
        child: Pressable(
          scale: 0.98,
          enabled: onTap != null,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap == null
                ? null
                : () {
                    Haptics.select();
                    onTap();
                  },
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: light ? c.card : c.card2,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(color: c.line2),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.s + 2),
                child: Row(
                  children: [
                    AnimatedSwitcher(
                      duration: Motion.of(context, Motion.base),
                      switchInCurve: Motion.settle,
                      child: Icon(
                        a == null ? LucideIcons.wallet : accountIcon(a.type),
                        key: ValueKey(a?.id),
                        size: 20,
                        color: c.ink2,
                      ),
                    ),
                    const SizedBox(width: AppSpace.m),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(label, style: t.bodySmall),
                          Row(
                            children: [
                              Expanded(
                                child: AnimatedSwitcher(
                                  duration: Motion.of(context, Motion.base),
                                  switchInCurve: Motion.settle,
                                  transitionBuilder: (child, anim) => FadeTransition(
                                    opacity: anim,
                                    child: SlideTransition(
                                      position: Tween(begin: const Offset(0, 0.25), end: Offset.zero).animate(anim),
                                      child: child,
                                    ),
                                  ),
                                  layoutBuilder: (cur, prev) =>
                                      Stack(alignment: Alignment.centerLeft, children: [...prev, ?cur]),
                                  child: Text(
                                    name,
                                    key: ValueKey(name),
                                    style: t.titleSmall,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                              if (balance != null && !stacked) ...[
                                const SizedBox(width: AppSpace.s),
                                Flexible(
                                  child: Text(
                                    balance,
                                    style: t.bodySmall,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          // At large text the balance gets its own line so the name keeps its room.
                          if (balance != null && stacked)
                            Text(balance, style: t.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                    if (onTap != null) ...[
                      const SizedBox(width: AppSpace.s),
                      Icon(LucideIcons.chevronsUpDown, size: 16, color: c.ink3),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Stack(
      alignment: Alignment.center,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            end('From', from, enabled ? onPickFrom : null),
            const SizedBox(height: AppSpace.s),
            end('To', to, enabled ? onPickTo : null),
          ],
        ),
        Semantics(
          button: true,
          label: 'Swap from and to',
          excludeSemantics: true,
          onTap: enabled ? onSwap : null,
          child: Pressable(
            scale: 0.88,
            enabled: enabled,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: !enabled || onSwap == null
                  ? null
                  : () {
                      Haptics.select();
                      onSwap!();
                    },
              child: SizedBox(
                width: AppSizes.tapTarget,
                height: AppSizes.tapTarget,
                child: Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.bg,
                      border: Border.all(color: c.line2),
                    ),
                    child: SizedBox(
                      width: 36,
                      height: 36,
                      child: AnimatedRotation(
                        turns: swaps * 0.5,
                        duration: Motion.of(context, Motion.base),
                        curve: Motion.settle,
                        child: Icon(LucideIcons.arrowUpDown, size: 18, color: c.ink),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

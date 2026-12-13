import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/account_identity.dart';
import '../../core/api/models.dart';
import '../../core/labels.dart';
import '../../core/money_display.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/widgets/rows.dart';
import '../../theme/tokens.dart';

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
            // The panel holds the amount and the note field, so it is drawn as a field (3:1 outline).
            border: Border.all(color: c.fieldBorder),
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
      final balance = a == null ? null : (hidden ? '••••' : balanceText(a.balance, credit: a.isCredit));
      return Semantics(
        button: onTap != null,
        label: a == null
            ? '$label account, not set. Choose'
            : '$label account, ${a.name}${accountIdentitySpoken(a) == null ? '' : ', ${accountIdentitySpoken(a)}'}, '
                  '${hidden ? 'balance hidden' : spokenBalance(a.balance, credit: a.isCredit)}. Change',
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
                border: Border.all(color: c.fieldBorder),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.s + 2),
                child: Row(
                  children: [
                    AnimatedSwitcher(
                      duration: Motion.of(context, Motion.base),
                      switchInCurve: Motion.settle,
                      child: RowIcon(
                        a == null ? LucideIcons.wallet : accountIcon(a.type),
                        key: ValueKey(a?.id),
                        color: a == null ? RowColors.graphite : accountRowColor(a),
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
                          // Which account it is: the bank and the last digits, as the picker shows them.
                          if (a != null && accountIdentityLine(a) != null)
                            Text(
                              accountIdentityLine(a)!,
                              style: t.bodySmall?.copyWith(color: c.ink2),
                              maxLines: stacked ? null : 1,
                              overflow: stacked ? null : TextOverflow.ellipsis,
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
                      border: Border.all(color: c.fieldBorder),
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

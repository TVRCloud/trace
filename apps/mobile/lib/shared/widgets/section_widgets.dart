import 'package:flutter/material.dart';
import '../../core/money.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// Signed amount (tabular figures) with a spoken label for TalkBack:
/// "Debit, 250 rupees, Swiggy". Direction is carried by the sign and the
/// semantic label, colour is only a supplement.
class AmountText extends StatelessWidget {
  const AmountText({
    super.key,
    required this.paise,
    required this.isCredit,
    this.counterparty,
    this.size = 15,
    this.showSign = true,
    this.neutral = false,
  });

  final int paise;
  final bool isCredit;
  final String? counterparty;
  final double size;
  final bool showSign;

  /// Ink colour instead of green/red (e.g. balances).
  final bool neutral;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = showSign ? formatSignedPaise(paise, isCredit: isCredit) : formatPaise(paise);
    return Semantics(
      label: showSign
          ? amountSemantics(paise: paise, isCredit: isCredit, counterparty: counterparty)
          : spokenPaise(paise),
      excludeSemantics: true,
      child: Text(
        text,
        style: moneyStyle(context, size: size, color: neutral ? c.ink : (isCredit ? c.income : c.expense)),
      ),
    );
  }
}

/// Solid content card.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.child, this.padding = const EdgeInsets.all(18)});
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(padding: padding, child: child),
  );
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing, this.actionLabel, this.onAction});
  final String title;
  final Widget? trailing;

  /// Right-aligned text link, e.g. "See all".
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, AppSpace.l, 0, AppSpace.s),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: t.titleLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
          ?trailing,
          if (actionLabel != null)
            // Capped so a long label never squeezes the title to nothing.
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 150),
              child: TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  foregroundColor: context.colors.link,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Text(
                  actionLabel!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.labelMedium?.copyWith(color: context.colors.link, fontSize: 15),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

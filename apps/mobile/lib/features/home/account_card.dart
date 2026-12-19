import 'package:flutter/material.dart';

import '../../core/api/models.dart';
import '../../core/labels.dart';
import '../../core/money.dart';
import '../../core/money_display.dart';
import '../../shared/motion.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'account_card_art.dart';

/// An account drawn as the real thing: a credit or debit card with chip,
/// contactless and network mark, a banknote, a wallet pass or a portfolio
/// card. Same size for every type. Sits in a horizontal strip on Home.
class AccountCard extends StatelessWidget {
  const AccountCard({super.key, required this.account, required this.hidden, this.onTap, this.tint, this.balance, this.showBalance = true});
  final Account account;

  /// The figure to draw instead of the account's own balance: a card on a shared credit line shows the line's
  /// (ADR 0028, `balanceAtLine`).
  final int? balance;
  int get _balance => balance ?? account.balance;
  final bool hidden;
  final VoidCallback? onTap;

  /// False leaves the balance figure off the art (card detail already shows it as its hero); the network mark stays.
  final bool showBalance;

  /// Draws the card in this colour instead of the type's own gradient. Only
  /// the account sheet's preview uses it, to show the colour being picked.
  final Color? tint;

  static const width = AppSizes.accountCardWidth;
  static const height = AppSizes.accountCardHeight;

  /// How much the card grows with the user's text size (up to 2x, the largest Android setting; the title may then take two lines).
  static double scaleOf(BuildContext context) => MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);

  /// Grows with the user's text size so the name and balance never clip.
  static double heightOf(BuildContext context) => height * scaleOf(context);

  /// Screen reader text: what the card is, never the full number.
  String get semanticsLabel {
    final face = cardFaceOf(account.type);
    final kind = switch (face) {
      CardFace.credit => 'Credit card',
      CardFace.debit => 'Bank account',
      CardFace.savings => 'Savings account',
      CardFace.cash => 'Cash',
      CardFace.wallet => 'Wallet',
      CardFace.investment => 'Investment',
      CardFace.plain => 'Account',
    };
    final last = face.isPlastic ? account.lastFour : null;
    if (!showBalance) return '$kind ${account.name}${last == null ? '' : ' ending $last'}';
    final balance = hidden
        ? 'balance hidden'
        : (balanceText(_balance, credit: account.isCredit));
    return '$kind ${account.name}${last == null ? '' : ' ending $last'}, $balance';
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final face = cardFaceOf(account.type);
    final base = tint;
    final colors = base != null
        ? [Color.lerp(base, AppFixed.white, 0.12)!, Color.lerp(base, AppFixed.nearBlack, 0.5)!]
        : (face == CardFace.credit ? AppGradients.network(account.network) : null) ?? AppGradients.account(account.type);
    const ink = AppFixed.white;
    final radius = BorderRadius.circular(AppRadii.lg);
    final last = face.isPlastic ? account.lastFour : null;
    final title = face == CardFace.credit && (account.cardholder?.isNotEmpty ?? false)
        ? account.cardholder!
        : account.name;
    final showMark = face == CardFace.credit && account.network != null;
    // A credit card shows what it owes as a plain amount with "owed" (or "in credit"), never a minus sign.
    final figure = account.isCredit ? cardBalance(_balance) : null;
    return Semantics(
      label: semanticsLabel,
      button: onTap != null,
      excludeSemantics: true,
      child: Pressable(
        enabled: onTap != null,
        scale: 0.97,
        child: Container(
          width: width,
          height: heightOf(context),
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
            // Flat on purpose: the gradient carries the depth.
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: CustomPaint(
              painter: CardBackdrop(face, radius: AppRadii.lg),
              child: Material(
                type: MaterialType.transparency,
                borderRadius: radius,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.gutter),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (face.isPlastic) ...[
                              const CardChip(),
                              const SizedBox(width: AppSpace.s),
                              ContactlessMark(color: ink.withValues(alpha: 0.85)),
                            ] else
                              Icon(accountIcon(account.type), size: 22, color: ink.withValues(alpha: 0.92)),
                            const Spacer(),
                            if (face.isPlastic && last != null)
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    hidden ? '•••• ••••' : '•••• $last',
                                    style: t.labelSmall?.copyWith(
                                      color: ink.withValues(alpha: 0.85),
                                      fontFeatures: const [FontFeature.tabularFigures()],
                                    ),
                                  ),
                                ),
                              )
                            else if (face == CardFace.cash)
                              Text(
                                currencySymbol(baseCurrencyCode),
                                style: moneyFor(context, MoneySize.row, color: ink.withValues(alpha: 0.7)),
                              ),
                          ],
                        ),
                        const Spacer(),
                        Text(
                          title,
                          maxLines: scaleOf(context) > 1.3 ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.bodySmall?.copyWith(color: ink.withValues(alpha: 0.78)),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: !showBalance
                                  ? const SizedBox.shrink()
                                  : FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: Text.rich(
                                  TextSpan(
                                    text: hidden ? '••••' : (figure?.amount ?? balanceAmount(_balance)),
                                    children: [
                                      if (!hidden && figure?.note != null)
                                        TextSpan(
                                          text: ' ${figure!.note}',
                                          style: t.bodySmall?.copyWith(color: ink.withValues(alpha: 0.85)),
                                        ),
                                    ],
                                  ),
                                  style: moneyFor(context, MoneySize.medium, color: ink),
                                ),
                              ),
                            ),
                            if (showMark) NetworkMark(network: account.network),
                          ],
                        ),
                      ],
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

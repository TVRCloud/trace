import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/account_identity.dart';
import '../../core/api/models.dart';
import '../../core/money.dart';
import '../../core/receipt_text.dart';
import '../../shared/haptics.dart';
import '../../shared/scale.dart';
import '../../shared/sheet_surface.dart';
import '../../shared/widgets/tiles.dart';
import '../../theme/app_theme.dart' show MoneySize, moneyFor;
import '../../theme/tokens.dart';

/// The pieces of the transaction detail (direction B, the grouped list): a small centred hero, then one inset group
/// of rows (category, account(s), note, where it came from). Nothing is said twice: the direction is the figure's
/// sign (and TalkBack says it), the category lives in its row, the reference and last change live in the menu.

bool _large(BuildContext context) => MediaQuery.textScalerOf(context).scale(1) > 1.3;

/// The top of the detail: the category tile, what it was for, the signed figure, and when it happened (with
/// "Waiting for review" beside it while a capture waits). [hidden] masks the figure.
class ReceiptHero extends StatelessWidget {
  const ReceiptHero({
    super.key,
    required this.txn,
    required this.title,
    required this.category,
    required this.when,
    required this.hidden,
    required this.waiting,
  });
  final LedgerTransaction txn;
  final String title;
  final Category? category;
  final String when;
  final bool hidden;
  final bool waiting;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final transfer = txn.type == 'transfer';
    final income = txn.type == 'income';
    final figure = hidden ? hiddenMoney() : signedFigure(txn.type, txn.amount);
    final sub = t.bodyMedium?.copyWith(color: c.ink2);
    return Semantics(
      container: true,
      label: [
        title,
        hidden ? '${directionWord(txn.type)}, amount hidden' : spokenFigure(txn.type, txn.amount),
        when,
        if (waiting) waitingText,
      ].join('. '),
      excludeSemantics: true,
      child: Column(
        children: [
          transfer
              ? CategoryTile.of(null, size: 48, icon: LucideIcons.arrowLeftRight)
              : CategoryTile.of(
                  category,
                  size: 48,
                  icon: income ? LucideIcons.arrowDownLeft : null,
                  color: income ? c.income : null,
                ),
          const SizedBox(height: AppSpace.s),
          Text(title, style: t.titleMedium, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: AppSpace.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(figure, style: moneyFor(context, MoneySize.display, color: income ? c.income : c.ink)),
          ),
          const SizedBox(height: AppSpace.xs),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpace.s,
            children: [
              Text(when, style: sub),
              if (waiting)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.circleDashed, size: 14, color: c.amber),
                    const SizedBox(width: AppSpace.xs),
                    Flexible(child: Text(waitingText, style: sub?.copyWith(color: c.amberText))),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The one grouped inset list: a card of [ReceiptRow]s with hairlines between.
class ReceiptGroup extends StatelessWidget {
  const ReceiptGroup({super.key, required this.rows});
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Card(
    // On a sheet the card would vanish into the sheet (SheetSurfaceScope).
    color: SheetSurfaceScope.groupColor(context),
    shape: SheetSurfaceScope.groupShape(context),
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: Card2GroupScope.wrap(
      context,
      Column(
        children: [
          for (final (i, r) in rows.indexed) ...[if (i > 0) const Divider(indent: AppSpace.gutter), r],
        ],
      ),
    ),
  );
}

/// One row: [label] and its value ([text] or [child]); a row with [onTap] shows a chevron. The label sits beside the
/// value, and stacks over it at large text so nothing overflows. [spoken] replaces the text for TalkBack.
class ReceiptRow extends StatelessWidget {
  const ReceiptRow({super.key, required this.label, this.text, this.child, this.onTap, this.spoken, this.hint})
    : assert(text != null || child != null);
  final String label;
  final String? text;
  final Widget? child;
  final VoidCallback? onTap;
  final String? spoken;

  /// TalkBack's action hint for a tappable row ("Open account", "Edit").
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final value = child ?? Text(text!, style: t.bodyLarge);
    final labelText = Text(label, style: t.bodyMedium?.copyWith(color: c.ink2));
    final chevron = onTap == null ? null : Icon(LucideIcons.chevronRight, size: scaledIconSize(context, 16), color: c.ink3);
    final body = Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.m),
      child: _large(context)
          ? Row(
              children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [labelText, value]),
                ),
                ?chevron,
              ],
            )
          : Row(
              children: [
                SizedBox(width: 84, child: labelText),
                const SizedBox(width: AppSpace.m),
                Expanded(child: value),
                if (chevron != null) ...[const SizedBox(width: AppSpace.s), chevron],
              ],
            ),
    );
    return Semantics(
      container: true,
      button: onTap != null,
      label: '$label, ${spoken ?? text}${hint == null || onTap == null ? '' : '. $hint'}',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: onTap == null
            ? body
            : InkWell(
                onTap: () {
                  Haptics.select();
                  onTap!();
                },
                child: body,
              ),
      ),
    );
  }
}

/// The account as a row value: a small card face tinted like the account, its name, and "•• 4321" when it has digits.
/// [account] null is an account deleted since (its transfers stay) or one still loading.
class ReceiptAccountValue extends StatelessWidget {
  const ReceiptAccountValue({super.key, required this.account, required this.loading});
  final Account? account;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final a = account;
    if (a == null) {
      return Text(loading ? 'Loading account' : deletedAccountText, style: t.bodyLarge?.copyWith(color: c.ink2));
    }
    final tone = accountRowColor(a);
    return Row(
      children: [
        Container(
          width: 24,
          height: 16,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [tone, Color.lerp(tone, Colors.black, 0.45)!],
            ),
          ),
        ),
        const SizedBox(width: AppSpace.s),
        Expanded(
          child: Text(accountLine(a.name, bank: accountInstitution(a)?.short, digits: a.lastFour), style: t.bodyLarge),
        ),
      ],
    );
  }
}

/// TalkBack text for an account row value.
String spokenAccount(Account? a, {required bool loading}) {
  if (a == null) return loading ? 'Loading account' : deletedAccountText;
  return [a.name, ?accountIdentitySpoken(a)].join(', ');
}

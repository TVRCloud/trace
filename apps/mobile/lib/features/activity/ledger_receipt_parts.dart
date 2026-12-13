import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/account_identity.dart';
import '../../core/api/models.dart';
import '../../core/labels.dart' show accountIcon;
import '../../core/money.dart';
import '../../core/money_display.dart';
import '../../core/receipt_text.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart' show displayMoney;
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';

/// The pieces of the transaction detail, read like a receipt (the web's `transaction-receipt.tsx`): the amount hero,
/// the account(s) the money touched, the lines under them and the reference with its copy button.

bool _large(BuildContext context) => MediaQuery.textScalerOf(context).scale(1) > 1.3;

/// The top of the receipt, the one bold thing in the detail: what it was for with its category token, the direction in
/// words, the signed amount set large, and when it happened in the person's time zone. [hidden] masks the figure.
class ReceiptHero extends StatelessWidget {
  const ReceiptHero({
    super.key,
    required this.txn,
    required this.title,
    required this.categoryName,
    required this.category,
    required this.when,
    required this.hidden,
  });
  final LedgerTransaction txn;
  final String title;
  final String? categoryName;
  final Category? category;
  final String when;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final transfer = txn.type == 'transfer';
    final income = txn.type == 'income';
    // The line under the title: the category when the title is what it was for; a transfer says where the money stayed.
    final subtitle = transfer ? transferSubtitle : (txn.payee != null && txn.payee!.isNotEmpty ? (categoryName ?? 'Other') : null);
    final figure = hidden ? hiddenMoney() : signedFigure(txn.type, txn.amount);
    return Semantics(
      container: true,
      label: [
        title,
        ?subtitle,
        hidden ? '${directionWord(txn.type)}, amount hidden' : spokenFigure(txn.type, txn.amount),
        when,
      ].join('. '),
      excludeSemantics: true,
      child: HeroCard(
        padding: const EdgeInsets.all(AppSpace.l),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                transfer
                    ? CategoryTile.of(null, size: 44, icon: Icons.swap_horiz_rounded)
                    : CategoryTile.of(
                        category,
                        size: 44,
                        icon: income ? Icons.arrow_downward_rounded : null,
                        color: income ? c.income : null,
                      ),
                const SizedBox(width: AppSpace.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: t.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                      if (subtitle != null)
                        Text(
                          subtitle,
                          style: t.bodySmall?.copyWith(color: c.heroInk2),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.l),
            Text(directionWord(txn.type), style: t.bodyMedium?.copyWith(color: c.heroInk2)),
            const SizedBox(height: AppSpace.xs),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(figure, style: displayMoney(context, size: 44, color: income ? c.income : c.heroInk)),
            ),
            const SizedBox(height: AppSpace.s),
            Text(when, style: t.bodySmall?.copyWith(color: c.heroInk2)),
          ],
        ),
      ),
    );
  }
}

/// The account(s) the money touched, each as the shared account identity (name, "HDFC · •• 4321" and the balance, a
/// card's as "₹22,601 owed"), tapping through to the account. A transfer shows From and To, one under the other.
/// [accounts] null while they load; an account missing from it was deleted.
class ReceiptAccounts extends StatelessWidget {
  const ReceiptAccounts({
    super.key,
    required this.txn,
    required this.accounts,
    required this.hidden,
    required this.onOpen,
  });
  final LedgerTransaction txn;
  final List<Account>? accounts;
  final bool hidden;
  final void Function(Account) onOpen;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final transfer = txn.type == 'transfer';
    final sides = transfer
        ? [(lead: 'From', id: txn.accountId), (lead: 'To', id: txn.toAccountId ?? '')]
        : [(lead: null as String?, id: txn.accountId)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.xs, AppSpace.l, AppSpace.xs, AppSpace.s),
          child: Semantics(
            header: true,
            child: Text(accountsCaption(txn.type), style: t.titleSmall?.copyWith(color: c.ink2)),
          ),
        ),
        Card(
          child: Column(
            children: [
              for (final (i, side) in sides.indexed) ...[
                if (i > 0) const Divider(indent: AppSpace.gutter),
                _AccountRow(
                  lead: side.lead,
                  account: accounts?.where((a) => a.id == side.id).firstOrNull,
                  loading: accounts == null,
                  hidden: hidden,
                  onOpen: onOpen,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.lead,
    required this.account,
    required this.loading,
    required this.hidden,
    required this.onOpen,
  });
  final String? lead;
  final Account? account;
  final bool loading;
  final bool hidden;
  final void Function(Account) onOpen;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final a = account;
    final leadText = lead == null ? null : Text(lead!, style: t.bodySmall?.copyWith(color: c.ink2));
    if (a == null) {
      // Deleted since (its transfers stay) or not loaded yet: say so, no tap to a page that is not there.
      final text = loading ? 'Loading account' : deletedAccountText;
      return Semantics(
        container: true,
        label: '${lead == null ? '' : '$lead, '}$text',
        excludeSemantics: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.m),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [?leadText, Text(text, style: t.bodyMedium?.copyWith(color: c.ink2))],
            ),
          ),
        ),
      );
    }
    final identity = accountIdentityLine(a);
    final balance = hidden ? '••••' : balanceText(a.balance, credit: a.isCredit);
    final stacked = _large(context);
    final spoken = [
      ?lead,
      a.name,
      ?accountIdentitySpoken(a),
      hidden ? 'balance hidden' : spokenBalance(a.balance, credit: a.isCredit),
    ].join(', ');
    final balanceText_ = Text(
      balance,
      style: t.bodyMedium?.copyWith(color: c.ink2, fontFeatures: const [FontFeature.tabularFigures()]),
    );
    return Semantics(
      button: true,
      label: '$spoken. Open account',
      excludeSemantics: true,
      child: InkWell(
        onTap: () {
          Haptics.select();
          onOpen(a);
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.m),
            child: Row(
              children: [
                RowIcon(accountIcon(a.type), color: accountRowColor(a)),
                const SizedBox(width: AppSpace.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ?leadText,
                      Text(a.name, style: t.bodyLarge, maxLines: 2, overflow: TextOverflow.ellipsis),
                      if (identity != null) Text(identity, style: t.bodySmall?.copyWith(color: c.ink2)),
                      if (stacked) balanceText_,
                    ],
                  ),
                ),
                if (!stacked) ...[const SizedBox(width: AppSpace.s), balanceText_],
                const SizedBox(width: AppSpace.xs),
                Icon(LucideIcons.chevronRight, size: 18, color: c.ink3),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The receipt's lines under the accounts: label and value, quiet hairlines between. Lines with nothing to say are
/// left out (the caller passes only what it has).
class ReceiptLines extends StatelessWidget {
  const ReceiptLines({super.key, required this.lines});
  final List<ReceiptLine> lines;

  @override
  Widget build(BuildContext context) => Card(
    child: Column(
      children: [
        for (final (i, l) in lines.indexed) ...[if (i > 0) const Divider(indent: AppSpace.gutter), l],
      ],
    ),
  );
}

/// One line: [label] and its value ([text], or a custom [child]). Stacked (label over value) at large text.
class ReceiptLine extends StatelessWidget {
  const ReceiptLine({super.key, required this.label, this.text, this.child, this.detail, this.spoken})
    : assert(text != null || child != null);
  final String label;
  final String? text;
  final Widget? child;

  /// A quieter second line under the value ("₹4,211 on Food this month").
  final String? detail;
  final String? spoken;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final value = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        child ?? Text(text!, style: t.bodyLarge),
        if (detail != null) Text(detail!, style: t.bodySmall?.copyWith(color: c.ink2)),
      ],
    );
    final labelText = Text(label, style: t.bodyMedium?.copyWith(color: c.ink2));
    return Semantics(
      container: true,
      label: child == null ? '$label, ${spoken ?? text}${detail == null ? '' : ', $detail'}' : label,
      excludeSemantics: child == null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.m),
          child: _large(context)
              ? SizedBox(
                  width: double.infinity,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [labelText, value]),
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 108, child: labelText),
                    const SizedBox(width: AppSpace.m),
                    Expanded(child: value),
                  ],
                ),
        ),
      ),
    );
  }
}

/// The short reference with a copy button; the whole id is copied, so support can find the row.
class ReferenceCopy extends StatefulWidget {
  const ReferenceCopy({super.key, required this.id});
  final String id;

  @override
  State<ReferenceCopy> createState() => _ReferenceCopyState();
}

class _ReferenceCopyState extends State<ReferenceCopy> {
  bool _copied = false;

  Future<void> _copy() async {
    Haptics.select();
    await Clipboard.setData(ClipboardData(text: widget.id));
    if (!mounted) return;
    setState(() => _copied = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Row(
      children: [
        Flexible(
          child: Text(
            shortReference(widget.id),
            style: t.bodyLarge?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ),
        IconButton(
          tooltip: _copied ? 'Reference copied' : 'Copy reference',
          onPressed: _copy,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: Icon(_copied ? LucideIcons.check : LucideIcons.copy, size: 18, color: c.ink2),
        ),
      ],
    );
  }
}

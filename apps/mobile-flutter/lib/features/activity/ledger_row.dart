import 'package:flutter/material.dart';

import '../../core/api/models.dart';
import '../../core/category_style.dart';
import '../../core/labels.dart';
import '../../core/money.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'foreign_amount.dart';

String ledgerTitle(LedgerTransaction t) {
  if (t.description.trim().isNotEmpty) return t.description.trim();
  return t.type == 'transfer' ? 'Transfer' : _titleCase(t.category);
}

/// "HDFC to Wallet": the two ends of a transfer, in words so a screen reader
/// reads the direction too. Either name may be unknown (an archived account).
String transferPath(String? from, String? to) => '${from ?? 'Account'} to ${to ?? 'account'}';

String _titleCase(String s) => s.isEmpty ? 'Transaction' : s[0].toUpperCase() + s.substring(1).replaceAll('_', ' ');

/// One ledger transaction as a row inside a [GroupedSection] (pass
/// [LedgerRow.dividerIndent]): avatar, name, status ("Paid · SMS"),
/// signed amount. Income avatars carry a soft green tint so a list scans
/// by direction, never by colour alone (the sign and label carry it too).
class LedgerRow extends StatelessWidget {
  const LedgerRow({super.key, required this.txn, this.accountName, this.transferToName, this.onTap, this.highlight});
  final LedgerTransaction txn;
  final String? accountName;

  /// For a transfer: the account the money went to. The subtitle then reads
  /// "Transfer · HDFC to Wallet".
  final String? transferToName;
  final VoidCallback? onTap;

  /// Search text to set bold in the title.
  final String? highlight;

  /// Row text starts at 16 + 44 + 12.
  static const dividerIndent = AppSpace.gutter + 44 + 12;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final title = ledgerTitle(txn);
    final transfer = txn.type == 'transfer';
    final credit = txn.type == 'income';
    final status = ledgerStatus(txn.type);
    final amount = transfer
        ? Semantics(
            label: 'Transfer ${transferPath(accountName, transferToName)}, ${spokenPaise(txn.amount)}',
            excludeSemantics: true,
            child: AmountText(paise: txn.amount, isCredit: false, showSign: false, neutral: true, size: 15),
          )
        : (txn.isForeign
              ? ForeignAmountText(txn: txn, isCredit: credit, counterparty: title)
              : AmountText(paise: txn.amount, isCredit: credit, counterparty: title, size: 15));

    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.m),
      child: TxnRow(
        leading: transfer
            ? const LedgerToken(category: 'transfer')
            : LedgerToken(
                category: txn.category,
                icon: credit ? Icons.arrow_downward_rounded : null,
                color: credit ? c.income : null,
              ),
        title: title,
        highlight: highlight,
        subtitle: transfer
            // The title already says "Transfer" when there is no note.
            ? (title == 'Transfer'
                  ? transferPath(accountName, transferToName)
                  : '$status · ${transferPath(accountName, transferToName)}')
            : (accountName == null ? status : '$status · $accountName'),
        subtitleIcon: txn.source == 'manual' ? null : channelIcon(txn.source),
        subtitleIconLabel: txn.source == 'manual' ? null : channelShort(txn.source),
        trailing: amount,
      ),
    );
    return MergeSemantics(
      child: onTap == null ? row : InkWell(onTap: onTap, child: row),
    );
  }
}

/// The round token that leads a ledger row: the category's glyph on a soft tint of its colour, like the app's
/// [RowIcon] but at row size. Decorative: the row's text names the category.
class LedgerToken extends StatelessWidget {
  const LedgerToken({super.key, required this.category, this.icon, this.color});
  final String category;
  final IconData? icon;
  final Color? color;

  static const size = 44.0;

  @override
  Widget build(BuildContext context) {
    final st = categoryStyle(category);
    final tone = color ?? st.color;
    final light = context.brightness == Brightness.light;
    final glyph = light ? Color.lerp(tone, context.colors.ink, 0.22)! : tone;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: tone.withValues(alpha: light ? 0.15 : 0.2),
        ),
        child: Icon(icon ?? st.icon, size: 21, color: glyph),
      ),
    );
  }
}

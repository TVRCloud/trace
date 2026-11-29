import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/api/models.dart';
import '../../core/money.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'currency_sheets.dart';

/// A spend paid in another currency, as the ledger shows it: what was paid
/// first (the figure the person knows), the converted base amount under it.
/// A plain row never uses this.

/// "$12.50" for a foreign row, without a sign.
String foreignText(LedgerTransaction t) =>
    formatMinor(t.originalAmount!, t.originalCurrency!, exponent: t.originalExponent);

/// "1 USD = ₹83.33" for a foreign row, or null when the server sent no rate.
String? foreignRateText(LedgerTransaction t) {
  final r = t.rate?.toDouble();
  return r == null ? null : rateLabel(t.originalCurrency!, r, t.currency);
}

/// "Rate from the server, 12 Oct" or "Your rate": where the rate came from.
String? foreignRateSource(LedgerTransaction t) {
  if (t.rate == null) return null;
  if (t.rateSource == 'client') return 'Your rate';
  final d = t.rateDate;
  return d == null ? 'Server rate' : 'Server rate, ${DateFormat('d MMM').format(d.toLocal())}';
}

/// Words for a screen reader: "Debit, 12.50 USD, about 1,041 rupees 67 paise, Swiggy".
String foreignSemantics(LedgerTransaction t, {required bool isCredit, String? counterparty}) {
  final parts = [
    isCredit ? 'Credit' : 'Debit',
    spokenMinor(t.originalAmount!, t.originalCurrency!, exponent: t.originalExponent),
    'about ${spokenPaise(t.amount)}',
    if (counterparty != null && counterparty.trim().isNotEmpty) counterparty.trim(),
  ];
  return parts.join(', ');
}

/// The trailing figure of a ledger row for a foreign spend: the signed original
/// amount, with the base amount beneath it in the quiet text colour.
class ForeignAmountText extends StatelessWidget {
  const ForeignAmountText({super.key, required this.txn, required this.isCredit, this.counterparty, this.size = 15});
  final LedgerTransaction txn;
  final bool isCredit;
  final String? counterparty;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      label: foreignSemantics(txn, isCredit: isCredit, counterparty: counterparty),
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            formatSignedMinor(
              txn.originalAmount!,
              txn.originalCurrency!,
              isCredit: isCredit,
              exponent: txn.originalExponent,
            ),
            style: moneyStyle(context, size: size, color: isCredit ? c.income : c.expense),
          ),
          Text('≈ ${formatPaise(txn.amount)}', style: t.bodySmall),
        ],
      ),
    );
  }
}

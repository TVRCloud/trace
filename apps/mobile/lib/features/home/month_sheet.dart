import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';

import '../../core/api/models.dart';
import '../../core/credit_lines.dart';
import '../../core/money.dart';
import '../../core/money_display.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/section_widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'spending_card.dart';
import '../../core/dates.dart';

Future<void> showMonthSheet(
  BuildContext context, {
  required Summary summary,
  required List<({String category, int total})> byCategory,
  required bool hidden,
}) => showAppSheet<void>(
  context,
  detents: false,
  builder: (_) => MonthSheet(summary: summary, byCategory: byCategory, hidden: hidden),
);

/// Where this month's money went: income, spent and net, every category,
/// and each account's balance (a credit card on a shared limit shows what its line owes). Opened from the Home balance card.
class MonthSheet extends StatelessWidget {
  const MonthSheet({super.key, required this.summary, required this.byCategory, required this.hidden});
  final Summary summary;
  final List<({String category, int total})> byCategory;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final s = summary.stats;
    String money(int paise) => hidden ? '••••' : formatRupees(paise);
    final lines = CreditLines.of(summary.accounts);
    // A credit card shows what is owed on its line, in the Accounts rows' words; a bank account its balance.
    String figure(Account a) {
      if (hidden) return '••••';
      final b = balanceAtLine(a, lines);
      return a.isCredit ? cardBalance(b).text : formatRupees(b);
    }

    Widget stat(String label, int paise, Color? color) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: t.bodySmall),
        const SizedBox(height: 2),
        Text(money(paise), style: moneyFor(context, MoneySize.medium, color: color)),
      ],
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(
          title: DateFormat('MMMM y').format(zonedNowOf(context)),
          trailing: SheetAction('Done', strong: true, onPressed: () => Navigator.of(context).pop()),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.fromLTRB(
              AppSpace.gutter,
              0,
              AppSpace.gutter,
              AppSpace.l + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              // No card round the figures: on the sheet's own white it was invisible in light and its padding read as a
              // 51 dp gap under the header (re-audit R14). The header gives the 16.
              // Wraps to a second line at large text sizes.
              Wrap(
                spacing: AppSpace.l,
                runSpacing: AppSpace.m,
                children: [
                  stat('Received', s.income, c.income),
                  stat('Spent', s.expense, c.expense),
                  stat('Net', s.net, null),
                ],
              ),
              if (byCategory.isNotEmpty) ...[
                const SectionHeader('Where it went'),
                SpendingCard(byCategory: byCategory, hidden: hidden, maxRows: 12),
              ],
              if (summary.accounts.isNotEmpty) ...[
                const SectionHeader('Accounts'),
                GroupedSection(
                  children: [
                    for (final a in summary.accounts)
                      ListRow(
                        leading: const RowIcon(LucideIcons.wallet, color: RowColors.blue),
                        title: a.name,
                        value: figure(a),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

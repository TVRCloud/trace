import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/accounts_trend.dart';
import 'package:trace_money/core/api/budgets_api.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/credit_cards.dart';
import 'package:trace_money/core/percent.dart';
import 'package:trace_money/features/accounts/accounts_hero.dart' show changeText;
import 'package:trace_money/features/plan/plan_figures.dart';

void main() {
  group('usedPercentLabel', () {
    test('nothing used is 0%', () => expect(usedPercentLabel(0, 10000000), '0%'));
    test('something under one percent is <1%, never 0%', () {
      expect(usedPercentLabel(1, 10000000), '<1%');
      expect(usedPercentSpoken(1, 10000000), 'less than 1 percent');
    });
    test('under the limit rounds down, so 99.6% is not 100%', () => expect(usedPercentLabel(996, 1000), '99%'));
    test('exactly the limit is 100%', () => expect(usedPercentLabel(1000, 1000), '100%'));
    test('over the limit rounds up, so 100.2% is 101%', () => expect(usedPercentLabel(1002, 1000), '101%'));
    test('over the limit is never clamped', () => expect(usedPercentLabel(1120, 1000), '112%'));
    test('no limit is 0%', () => expect(usedPercentLabel(500, 0), '0%'));
    test('the fill clamps, the label does not', () => expect(usedFill(1120, 1000), 1.0));
  });

  group('credit cards', () {
    CardSummary card(int balance, int limit) => CardSummary(
      account: Account(id: 'c', name: 'Card', type: 'credit_card', balance: balance, card: CardDetails(creditLimit: limit)),
      today: DateTime(2026, 12, 11),
    );

    test('a little owed on a big limit reads <1%', () => expect(card(-50000, 10000000).usedLabel, '<1%'));
    test('over the limit reads 112% with a full bar', () {
      final c = card(-112000, 100000);
      expect(c.usedLabel, '112%');
      expect(c.barFill, 1.0);
    });
    test('the total over every limit is not clamped either', () {
      final s = CreditSummary([card(-112000, 100000)]);
      expect(s.usedLabel, '112%');
      expect(s.used, 1.0);
    });
  });

  group('budgets', () {
    Budget budget(int spent, int limit) => Budget(
      id: 'b',
      categoryId: 'c',
      category: 'Food',
      month: '2026-12',
      amount: limit,
      alertPercent: 80,
      rollover: false,
      active: true,
      carried: 0,
      limit: limit,
      spent: spent,
    );

    test('under the limit rounds down', () => expect(budget(9999, 10000).percentLabel, '99%'));
    test('over the limit rounds up', () => expect(budget(10001, 10000).percentLabel, '101%'));
    test('a first small spend reads <1%', () => expect(budget(10, 10000).percentLabel, '<1%'));
    test('totals follow the same rule', () {
      expect(const BudgetTotals(planned: 10000, spent: 10001).percentLabel, '101%');
      expect(const BudgetTotals(planned: 10000, spent: 11200).used, 1.0);
    });
  });

  group('net worth change', () {
    NetWorthTrend trend(int from, int to) =>
        NetWorthTrend(dates: [DateTime(2026, 9, 11), DateTime(2026, 12, 11)], values: [from, to]);

    test('under a rupee reads No change, never "Up ₹0 (0.0%)"', () {
      expect(changeText(trend(1000000, 1000040), TrendRange.m3, hidden: false), startsWith('No change'));
      expect(changeText(trend(1000000, 999960), TrendRange.m3, hidden: false), startsWith('No change'));
    });
    test('a real change says how much', () {
      expect(changeText(trend(1000000, 1100000), TrendRange.m3, hidden: false), startsWith('Up ₹1,000 (10.0%)'));
    });
    test('a change too small for a tenth of a percent says <0.1%', () {
      expect(changeText(trend(100000000, 100000100), TrendRange.m3, hidden: false), startsWith('Up ₹1 (<0.1%)'));
    });
  });
}

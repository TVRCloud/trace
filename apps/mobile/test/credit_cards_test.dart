import 'package:trace_money/core/accounts.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/credit_cards.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/credit_cards/card_detail_screen.dart';
import 'package:trace_money/shared/premium.dart';
import 'package:trace_money/features/credit_cards/credit_cards_screen.dart';
import 'package:trace_money/features/credit_cards/due_labels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

Account card({
  String id = 'c1',
  String name = 'Axis Magnus',
  int balance = -5400000,
  int? limit = 15000000,
  int? bill = 5,
  int? due = 25,
  bool archived = false,
}) => Account(
  id: id,
  name: name,
  type: 'credit_card',
  balance: balance,
  archivedAt: archived ? 1700000000000 : null,
  card: CardDetails(
    network: 'visa',
    lastFour: '4242',
    creditLimit: limit,
    billDay: bill,
    dueDay: due,
  ),
);

final today = DateTime(2026, 11, 20);
CardSummary summaryOf(Account a) => CardSummary(account: a, today: today);

Widget cards(
  List<Account> accounts, {
  Brightness brightness = Brightness.light,
  double scale = 1,
  Widget screen = const CreditCardsScreen(),
}) => harness(
  screen: screen,
  brightness: brightness,
  textScale: scale,
  native: FakeNative(),
  extra: [managedAccountsProvider.overrideWith((ref) async => accounts)],
);

void main() {
  sharedLimitTests();
  sharedLimitNettingTests();
  sharedLineScreenTests();
  group('card figures from the account', () {
    test(
      'what is owed is the balance below zero; a card in credit owes nothing',
      () {
        expect(summaryOf(card()).owed, 5400000);
        expect(summaryOf(card(balance: 20000)).owed, 0);
        expect(summaryOf(card(balance: 20000)).hasOwed, isFalse);
      },
    );

    test('utilisation and what is available come from the limit', () {
      final c = summaryOf(card());
      expect(c.utilization, closeTo(36, 0.001));
      expect(c.available, 9600000);
      expect(summaryOf(card(limit: null)).utilization, 0);
      expect(
        summaryOf(card(balance: -20000000)).available,
        0,
        reason: 'over the limit',
      );
    });

    test('the next due date is the due day this month, or next month once it has passed', () {
      expect(summaryOf(card(due: 25)).nextDueDate, DateTime(2026, 11, 25));
      expect(summaryOf(card(due: 25)).daysUntilDue, 5);
      expect(
        summaryOf(card(due: 20)).nextDueDate,
        DateTime(2026, 11, 20),
        reason: 'today counts',
      );
      expect(summaryOf(card(due: 5)).nextDueDate, DateTime(2026, 12, 5));
      expect(
        summaryOf(card(due: 31)).nextDueDate,
        DateTime(2026, 11, 30),
        reason: 'a short month ends on its last day',
      );
      expect(summaryOf(card(due: null)).nextDueDate, isNull);
      expect(summaryOf(card(due: null)).configured, isFalse);
    });

    test('the utilisation bands are said in words, not only coloured', () {
      expect(utilWords(10), 'fine');
      expect(utilWords(36), 'worth a look');
      expect(utilWords(70), 'high');
      expect(utilHigh(69.9), isFalse);
      expect(utilHigh(70), isTrue);
    });

    test('the words about when it is due', () {
      expect(dueLine(summaryOf(card(due: 25))), 'Due in 5 days, the 25th');
      expect(dueLine(summaryOf(card(due: 21))), 'Due tomorrow, the 21st');
      expect(dueLine(summaryOf(card(due: 20))), 'Due today, the 20th');
      expect(dueLine(summaryOf(card(balance: 0, due: 22))), 'Due on the 22nd');
      expect(dueLine(summaryOf(card(due: null))), 'Due day not set');
      expect(ordinalDay(11), '11th');
      expect(ordinalDay(23), '23rd');
    });

    test(
      'totals count every card; the next due is the soonest card that owes',
      () {
        final s = CreditSummary([
          summaryOf(card(id: 'a', due: 28)),
          summaryOf(card(id: 'b', balance: -1000000, limit: 5000000, due: 22)),
          summaryOf(card(id: 'c', balance: 0, due: 21)),
        ]);
        expect(s.totalOwed, 6400000);
        expect(s.totalLimit, 35000000);
        expect(s.nextDue!.accountId, 'b', reason: 'c owes nothing');
      },
    );
  });

  group('the summary provider', () {
    test('lists the live credit cards only', () async {
      final c = ProviderContainer(
        overrides: [
          managedAccountsProvider.overrideWith(
            (ref) async => [
              card(),
              card(id: 'old', archived: true),
              const Account(id: 'b', name: 'Bank', type: 'bank'),
            ],
          ),
        ],
      );
      addTearDown(c.dispose);
      final s = await c.read(creditSummaryProvider.future);
      expect(s.cards.map((x) => x.accountId), ['c1']);
    });
  });

  group('Credit cards screen', () {
    testWidgets('shows what is owed, the limit used and the due day per card', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1400));
      await tester.pumpWidget(cards([card()]));
      await tester.pumpAndSettle();
      expect(find.text('Owed on your cards'), findsOneWidget);
      expect(find.text('Axis Magnus'), findsOneWidget);
      expect(find.text('•••• 4242'), findsOneWidget);
      expect(find.textContaining('36% of ₹1,50,000 used · worth a look'), findsOneWidget);
      expect(find.textContaining('the 25th'), findsWidgets);
    });

    testWidgets('Hide balance masks the amounts', (tester) async {
      usePhone(tester, logical: const Size(360, 1400));
      await tester.pumpWidget(cards([card()]));
      await tester.pumpAndSettle();
      ProviderScope.containerOf(tester.element(find.byType(CreditCardsScreen)))
          .read(balanceHiddenProvider.notifier)
          .toggle();
      await tester.pumpAndSettle();
      expect(find.textContaining('••••'), findsWidgets);
      expect(find.textContaining('54,000'), findsNothing);
    });

    testWidgets('no cards: says so and offers Add a card', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      await tester.pumpWidget(cards([]));
      await tester.pumpAndSettle();
      expect(find.text('No credit cards yet'), findsOneWidget);
      expect(find.text('Add a card'), findsOneWidget);
    });

    for (final (b, scale) in variants) {
      testWidgets('fits at ${scale}x text in ${b.name}', (tester) async {
        usePhone(tester);
        await tester.pumpWidget(
          cards(
            [
              card(),
              card(
                id: 'c2',
                name: 'A card with a rather long name',
                due: null,
                limit: null,
              ),
            ],
            brightness: b,
            scale: scale,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.drag(
          find.byType(Scrollable).first,
          const Offset(0, -2000),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('Card detail', () {
    testWidgets(
      'shows owed now, the limit, the bill and due days and Edit card',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1400));
        await tester.pumpWidget(
          cards([card()], screen: const CardDetailScreen(accountId: 'c1')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Owed now'), findsOneWidget);
        expect(find.text('₹54,000'), findsWidgets);
        expect(find.text('The 5th'), findsOneWidget);
        expect(find.text('The 25th'), findsOneWidget);
        expect(find.text('Edit card'), findsOneWidget);
      },
    );

    testWidgets('a card without a due day says how to add it', (tester) async {
      usePhone(tester, logical: const Size(360, 1400));
      await tester.pumpWidget(
        cards([
          card(due: null, bill: null),
        ], screen: const CardDetailScreen(accountId: 'c1')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('no due day yet'), findsOneWidget);
      expect(find.byKey(cardDetailAddDueKey), findsOneWidget, reason: 'missing data is a tappable Add, not a sentence');
    });

    testWidgets('a high reading says so with a warning glyph', (tester) async {
      usePhone(tester, logical: const Size(360, 1400));
      await tester.pumpWidget(cards([card(balance: -12000000)]));
      await tester.pumpAndSettle();
      expect(find.textContaining('80% of ₹1,50,000 used · high'), findsOneWidget);
      expect(find.byIcon(LucideIcons.triangleAlert), findsOneWidget);
    });

    testWidgets('a card with no limit offers Add a limit on its detail', (tester) async {
      usePhone(tester, logical: const Size(360, 1400));
      await tester.pumpWidget(
        cards([card(limit: null)], screen: const CardDetailScreen(accountId: 'c1')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(cardDetailAddLimitKey), findsOneWidget);
      expect(find.text('Add a limit'), findsOneWidget);
    });

    testWidgets('a card that is gone says so', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      await tester.pumpWidget(
        cards([], screen: const CardDetailScreen(accountId: 'zzz')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Card not found'), findsOneWidget);
    });

    for (final (b, scale) in variants) {
      testWidgets('detail fits at ${scale}x text in ${b.name}', (tester) async {
        usePhone(tester);
        await tester.pumpWidget(
          cards(
            [card()],
            brightness: b,
            scale: scale,
            screen: const CardDetailScreen(accountId: 'c1'),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}

// Cards that share one limit (ADR 0028): a Mastercard and its RuPay variant on one 30,000 limit.
Account sharedCard(String id, String name, int balance, {String line = 'L', bool archived = false, bool together = false}) => Account(
  id: id,
  name: name,
  type: 'credit_card',
  balance: balance,
  archivedAt: archived ? 1700000000000 : null,
  card: CardDetails(creditLimit: 3000000, creditLineId: line, billTogether: together, billDay: 5, dueDay: 25),
);

void sharedLimitTests() {
  Future<CreditSummary> summary(List<Account> accounts) async {
    final c = ProviderContainer(overrides: [managedAccountsProvider.overrideWith((ref) async => accounts)]);
    addTearDown(c.dispose);
    return c.read(creditSummaryProvider.future);
  }

  group('cards that share a limit', () {
    test('use and what is left are worked out for the whole limit, once', () async {
      final s = await summary([sharedCard('mc', 'Mastercard', -1200000), sharedCard('ru', 'RuPay', -800000)]);
      expect(s.totalLimit, 3000000);
      expect(s.totalOwed, 2000000);
      expect(s.totalAvailable, 1000000);
      expect(s.used, closeTo(2 / 3, 0.001));
      final mc = s.cards.first;
      expect(mc.ownBalance, -1200000);
      expect(mc.owed, 2000000, reason: 'owed follows the line');
      expect(mc.lineOwed, 2000000);
      expect(mc.utilization, closeTo(66.67, 0.01));
      expect(mc.available, 1000000);
      expect(mc.shared, isTrue);
      expect(mc.sharedWith, ['RuPay']);
    });

    test('leave a closed card on the limit out', () async {
      final s = await summary([sharedCard('mc', 'Mastercard', -500000), sharedCard('old', 'Old', -250000, archived: true)]);
      expect(s.cards, hasLength(1));
      expect(s.cards.single.lineOwed, 500000, reason: 'the cards screen counts live cards only, as the web');
      expect(s.cards.single.shared, isFalse);
    });

    test('cards on separate limits stay apart', () async {
      final s = await summary([sharedCard('a', 'A', -100000, line: 'A'), sharedCard('b', 'B', -200000, line: 'B')]);
      expect(s.totalLimit, 6000000);
      expect(s.totalAvailable, 5700000);
      expect(s.cards.map((c) => c.shared), [false, false]);
    });

    test('one bill is reported on the card', () async {
      final s = await summary([sharedCard('a', 'A', 0, together: true), sharedCard('b', 'B', 0)]);
      expect(s.cards.map((c) => c.billTogether), [true, false]);
    });
  });
}

void sharedLineScreenTests() {
  final pair = [sharedCard('a', 'Alpha', 500000), sharedCard('b', 'Beta', -1219000)];

  testWidgets('both cards of a shared limit show what the line owes, with the shared note', (tester) async {
    usePhone(tester, logical: const Size(360, 1800));
    await tester.pumpWidget(cards(pair));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(CardTile), matching: find.text('₹7,190')), findsNWidgets(2), reason: 'one per card');
    expect(find.descendant(of: find.byType(CardsHero), matching: find.text('₹7,190')), findsOneWidget, reason: 'the line once');
    expect(find.textContaining('Shares its limit and what is owed with Beta'), findsOneWidget);
    expect(find.textContaining('Shares its limit and what is owed with Alpha'), findsOneWidget);
  });

  testWidgets('the detail shows the line as the main figure and this card on a secondary line', (tester) async {
    usePhone(tester, logical: const Size(360, 1400));
    await tester.pumpWidget(cards(pair, screen: const CardDetailScreen(accountId: 'a')));
    await tester.pumpAndSettle();
    expect(find.text('Owed now'), findsOneWidget);
    expect(find.descendant(of: find.byType(HeroFigure), matching: find.text('₹7,190')), findsOneWidget);
    expect(find.text('This card: ₹5,000 in credit'), findsOneWidget);
  });

  testWidgets('Hide balance masks the "This card" line on the detail', (tester) async {
    usePhone(tester, logical: const Size(360, 1400));
    await tester.pumpWidget(cards(pair, screen: const CardDetailScreen(accountId: 'a')));
    await tester.pumpAndSettle();
    ProviderScope.containerOf(tester.element(find.byType(CardDetailScreen))).read(balanceHiddenProvider.notifier).toggle();
    await tester.pumpAndSettle();
    expect(find.text('This card: amount hidden'), findsOneWidget);
    expect(find.textContaining('5,000'), findsNothing);
  });

  testWidgets('a card with no details is its own line and says where to add the limit', (tester) async {
    usePhone(tester, logical: const Size(360, 1400));
    final bare = Account(id: 'n', name: 'Bare card', type: 'credit_card', balance: -250000);
    await tester.pumpWidget(cards([bare]));
    await tester.pumpAndSettle();
    expect(find.text('Bare card'), findsOneWidget);
    expect(find.text('No limit yet. Open the card to add one.'), findsOneWidget);
    expect(find.descendant(of: find.byType(CardTile), matching: find.text('₹2,500')), findsOneWidget);
  });
}

void sharedLimitNettingTests() {
  test('a card in credit on a shared limit reduces what the limit owes, as on the web', () async {
    final c = ProviderContainer(
      overrides: [
        managedAccountsProvider.overrideWith((ref) async => [sharedCard('mc', 'Mastercard', -1000000), sharedCard('ru', 'RuPay', 300000)]),
      ],
    );
    addTearDown(c.dispose);
    final s = await c.read(creditSummaryProvider.future);
    expect(s.cards.first.lineOwed, 700000);
    expect(s.cards.first.available, 2300000);
    expect(s.totalAvailable, 2300000);
  });
}

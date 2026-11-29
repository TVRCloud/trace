import 'dart:async';

import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/goals_api.dart';
import 'package:trace_money/core/goals.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/shared/premium.dart';
import 'package:trace_money/shared/widgets.dart' show Skeleton;
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/features/goals/goals_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

/// A small in-memory server for `/api/integrations/goals`, shaped like the
/// real one (raw goal documents with `_id`).
class FakeGoalsServer {
  FakeGoalsServer([List<Map<String, Object?>>? seed]) : goals = seed ?? [];
  final List<Map<String, Object?>> goals;
  final calls = <({String method, String path, Object? body, String? key})>[];
  Object? failWith;
  int listCalls = 0;
  var _n = 100;

  Future<Object?> call(
    String method,
    String path, {
    Object? body,
    String? idempotencyKey,
  }) async {
    calls.add((method: method, path: path, body: body, key: idempotencyKey));
    if (method != 'GET') {
      expect(
        idempotencyKey,
        isNotNull,
        reason: 'every write carries an idempotency key',
      );
    }
    final f = failWith;
    if (f != null) throw f;
    final id = path.split('/').length > 4 ? path.split('/').last : null;
    switch (method) {
      case 'GET':
        listCalls++;
        return [
          for (final g in goals) {...g},
        ];
      case 'POST':
        final g = <String, Object?>{
          '_id': 'g${_n++}',
          'savedAmount': 0,
          'isCompleted': false,
          ...(body! as Map).cast<String, Object?>(),
        };
        goals.insert(0, g);
        return {...g};
      case 'PATCH':
        final g = goals.firstWhere((g) => g['_id'] == id);
        g.addAll((body! as Map).cast<String, Object?>());
        // The real server flags completion in a second write, after answering.
        return {...g};
      default:
        goals.removeWhere((g) => g['_id'] == id);
        return {'id': id, 'deleted': true};
    }
  }
}

Map<String, Object?> goalDoc({
  String id = 'g1',
  String name = 'Trip to Goa',
  int target = 5000000,
  int saved = 1250000,
  bool done = false,
  String? date,
  String? icon = '✈️',
}) => {
  '_id': id,
  'name': name,
  'targetAmount': target,
  'savedAmount': saved,
  'isCompleted': done,
  'targetDate': ?date,
  'icon': ?icon,
};

Future<void> typeOnKeypad(WidgetTester tester, String digits) async {
  for (final d in digits.split('')) {
    await tester.ensureVisible(find.byKey(ValueKey('keypad-$d')));
    await tester.tap(find.byKey(ValueKey('keypad-$d')));
    await tester.pump();
  }
}

/// The sheet shows its check for a beat before it closes.
Future<void> afterSheetCloses(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

Widget app(
  FakeGoalsServer server, {
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool noAnimations = false,
}) => harness(
  screen: const GoalsScreen(),
  brightness: brightness,
  textScale: scale,
  disableAnimations: noAnimations,
  native: FakeNative(),
  extra: [goalsApiProvider.overrideWithValue(GoalsApi(server.call))],
);

void main() {
  group('list', () {
    testWidgets('shows each goal with its progress', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      final server = FakeGoalsServer([
        goalDoc(
          date: DateTime.now()
              .add(const Duration(days: 40))
              .toUtc()
              .toIso8601String(),
        ),
        goalDoc(
          id: 'g2',
          name: 'Laptop',
          target: 100000,
          saved: 100000,
          icon: '💻',
        ),
      ]);
      await tester.pumpWidget(app(server));
      await tester.pumpAndSettle();
      expect(find.text('Trip to Goa'), findsOneWidget);
      expect(find.text('₹12,500.00 of ₹50,000.00'), findsOneWidget);
      expect(find.text('₹37,500.00 to go · 25%'), findsOneWidget);
      expect(find.textContaining('days left'), findsOneWidget);
      expect(find.text('Laptop'), findsOneWidget);
      expect(
        find.text('Goal reached'),
        findsOneWidget,
        reason: 'saved >= target counts even with isCompleted false',
      );
    });

    testWidgets('an empty list invites the first goal', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(app(FakeGoalsServer()));
      await tester.pumpAndSettle();
      expect(find.text('No goals yet'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Add a goal'), findsOneWidget);
    });

    testWidgets('a server without goals says to update it', (tester) async {
      usePhone(tester);
      final server = FakeGoalsServer()
        ..failWith = const ApiException(
          code: 'NOT_FOUND',
          message: '',
          status: 404,
        );
      await tester.pumpWidget(app(server));
      await tester.pumpAndSettle();
      expect(find.textContaining('Update the server'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      server.failWith = null;
      server.goals.add(goalDoc());
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Trip to Goa'), findsOneWidget);
    });

    testWidgets('another failure offers Try again and never crashes', (
      tester,
    ) async {
      usePhone(tester);
      final server = FakeGoalsServer()
        ..failWith = const ApiException(code: 'NETWORK', message: '');
      await tester.pumpWidget(app(server));
      await tester.pumpAndSettle();
      expect(
        find.text("Couldn't reach the server. Check your connection."),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('writes', () {
    testWidgets('create a goal', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      final server = FakeGoalsServer([goalDoc()]);
      await tester.pumpWidget(app(server));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add a goal'));
      await tester.pumpAndSettle();
      expect(find.text('New goal'), findsOneWidget);
      // Save waits for a name and a target.
      final save = find.widgetWithText(FilledButton, 'Add goal');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.enterText(
        find.byKey(const ValueKey('goal-name')),
        'New phone',
      );
      await tester.enterText(
        find.byKey(const ValueKey('goal-target')),
        '45,000.50',
      );
      await tester.pump();
      expect(
        (tester
            .widget<TextField>(find.byKey(const ValueKey('goal-target')))
            .controller!
            .text),
        '45000.50',
        reason: 'commas are not typed',
      );
      await tester.tap(find.bySemanticsLabel('Use 📱'));
      await tester.pump();
      expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
      await tester.tap(save);
      await tester.pump();
      await afterSheetCloses(tester);

      final post = server.calls.singleWhere((c) => c.method == 'POST');
      expect(post.path, '/api/integrations/goals');
      expect(post.body, {
        'name': 'New phone',
        'targetAmount': 4500050,
        'savedAmount': 0,
        'icon': '📱',
      });
      expect(find.text('New phone'), findsOneWidget);
      expect(find.text('Goal added'), findsOneWidget);
    });

    testWidgets('a rejected save keeps the form open with the reason', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1000));
      final server = FakeGoalsServer();
      await tester.pumpWidget(app(server));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add a goal'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('goal-name')), 'Bike');
      await tester.enterText(find.byKey(const ValueKey('goal-target')), '900');
      await tester.pump();
      server.failWith = const ApiException(code: 'NETWORK', message: '');
      await tester.tap(find.widgetWithText(FilledButton, 'Add goal'));
      await tester.pumpAndSettle();
      expect(find.text('New goal'), findsOneWidget, reason: 'still open');
      expect(
        find.text("Couldn't reach the server. Check your connection."),
        findsOneWidget,
      );
      // Retry sends the same idempotency key, so the server applies it once.
      server.failWith = null;
      await tester.tap(find.widgetWithText(FilledButton, 'Add goal'));
      await tester.pumpAndSettle();
      final posts = server.calls.where((c) => c.method == 'POST').toList();
      expect(posts.length, 2);
      expect(posts[0].key, posts[1].key);
      expect(find.text('Bike'), findsOneWidget);
    });

    testWidgets(
      'the amount is typed on the keypad, grouped, and the button says what it adds',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1000));
        final server = FakeGoalsServer([goalDoc()]);
        await tester.pumpWidget(app(server));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Trip to Goa'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<FilledButton>(find.widgetWithText(FilledButton, 'Add'))
              .onPressed,
          isNull,
          reason: 'nothing typed yet',
        );
        await typeOnKeypad(tester, '15000');
        expect(find.text('15,000'), findsOneWidget);
        expect(
          find.widgetWithText(FilledButton, 'Add ₹15,000.00'),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('keypad-<')));
        await tester.pump();
        expect(find.text('1,500'), findsOneWidget);
        await typeOnKeypad(tester, '.5');
        expect(find.text('1,500.5'), findsOneWidget);
      },
    );

    testWidgets('the button shows a check once the money is added', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1000));
      final server = FakeGoalsServer([goalDoc(target: 100000, saved: 60000)]);
      await tester.pumpWidget(app(server));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trip to Goa'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('+ ₹100'));
      await tester.pump();
      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Added'), findsOneWidget);
      expect(
        find.text('Add to Trip to Goa'),
        findsOneWidget,
        reason: 'the sheet waits a beat on the check',
      );
      await afterSheetCloses(tester);
      await tester.pumpAndSettle();
      expect(find.text('Add to Trip to Goa'), findsNothing);
    });

    testWidgets('add money, then reaching the target says so', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      final server = FakeGoalsServer([goalDoc(target: 100000, saved: 60000)]);
      await tester.pumpWidget(app(server));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trip to Goa'));
      await tester.pumpAndSettle();
      expect(find.text('Add to Trip to Goa'), findsOneWidget);
      await tester.tap(find.text('+ ₹100'));
      await tester.pump();
      expect(
        find.text('You will have ₹700.00, ₹300.00 to go.'),
        findsOneWidget,
      );
      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      await afterSheetCloses(tester);
      expect(server.calls.last.body, {'savedAmount': 70000});
      expect(find.text('Added to Trip to Goa'), findsOneWidget);
      expect(find.text('₹700.00 of ₹1,000.00'), findsOneWidget);

      await tester.pump(const Duration(seconds: 6));
      await tester.tap(find.text('Trip to Goa'));
      await tester.pumpAndSettle();
      await typeOnKeypad(tester, '300');
      await tester.pump();
      expect(find.text('This reaches your goal.'), findsOneWidget);
      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      await afterSheetCloses(tester);
      expect(find.text('Goal reached: Trip to Goa'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(
        find.text('Goal reached'),
        findsOneWidget,
        reason: 'the card says so, even before the server flags it',
      );
    });

    testWidgets(
      'reaching a goal with animations off still says so, without moving',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1000));
        final server = FakeGoalsServer([goalDoc(target: 100000, saved: 99000)]);
        await tester.pumpWidget(app(server, noAnimations: true));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Trip to Goa'));
        await tester.pumpAndSettle();
        await typeOnKeypad(tester, '10');
        await tester.pump();
        await tester.tap(find.byType(FilledButton));
        await tester.pump();
        await afterSheetCloses(tester);
        expect(find.text('Goal reached: Trip to Goa'), findsOneWidget);
        expect(find.text('Goal reached'), findsOneWidget);
      },
    );

    testWidgets('edit a goal from its menu', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      final server = FakeGoalsServer([goalDoc()]);
      await tester.pumpWidget(app(server));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Options for Trip to Goa'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Edit goal'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('goal-name')),
        'Goa trip',
      );
      await tester.pump();
      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      await afterSheetCloses(tester);
      final patch = server.calls.singleWhere((c) => c.method == 'PATCH');
      expect(patch.path, '/api/integrations/goals/g1');
      expect((patch.body! as Map)['name'], 'Goa trip');
      expect(find.text('Goa trip'), findsOneWidget);
      expect(find.text('Goal updated'), findsOneWidget);
    });

    testWidgets('delete asks first, and Cancel keeps the goal', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      final server = FakeGoalsServer([goalDoc()]);
      await tester.pumpWidget(app(server));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Options for Trip to Goa'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(findDialog, findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(server.calls.where((c) => c.method == 'DELETE'), isEmpty);
      expect(find.text('Trip to Goa'), findsOneWidget);

      await tester.tap(find.byTooltip('Options for Trip to Goa'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: findDialog, matching: find.text('Delete')),
      );
      await tester.pumpAndSettle();
      expect(server.calls.last.method, 'DELETE');
      expect(find.text('Trip to Goa'), findsNothing);
      expect(find.text('No goals yet'), findsOneWidget);
    });
  });

  test('a goals change from another device refreshes an open list', () async {
    final server = FakeGoalsServer([goalDoc()]);
    final c = ProviderContainer(
      overrides: [goalsApiProvider.overrideWithValue(GoalsApi(server.call))],
    );
    addTearDown(c.dispose);
    await c.read(goalsProvider.future);
    expect(server.listCalls, 1);
    server.goals.add(goalDoc(id: 'g2', name: 'Laptop'));
    c.read(realtimeDispatcherProvider).request(['goals'], delay: Duration.zero);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect((await c.read(goalsProvider.future)).map((g) => g.name), [
      'Trip to Goa',
      'Laptop',
    ]);
    expect(server.listCalls, 2);
  });

  test('a failed refresh keeps the list that was on screen', () async {
    final server = FakeGoalsServer([goalDoc()]);
    final c = ProviderContainer(
      overrides: [goalsApiProvider.overrideWithValue(GoalsApi(server.call))],
    );
    addTearDown(c.dispose);
    await c.read(goalsProvider.future);
    server.failWith = const ApiException(code: 'NETWORK', message: '');
    await c.read(goalsProvider.notifier).refresh();
    expect(c.read(goalsProvider).value!.single.name, 'Trip to Goa');
  });

  group('look', () {
    testWidgets(
      'the hero adds up what is saved, and reached goals sit under their own heading',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1100));
        final server = FakeGoalsServer([
          goalDoc(
            id: 'g2',
            name: 'Laptop',
            target: 100000,
            saved: 100000,
            icon: '💻',
          ),
          goalDoc(),
        ]);
        await tester.pumpWidget(app(server));
        await tester.pumpAndSettle();
        expect(find.text('Saved so far'), findsOneWidget);
        expect(
          find.text('₹13,500.00'),
          findsOneWidget,
          reason: '₹12,500 + ₹1,000',
        );
        expect(find.text('₹37,500.00 to go across 1 goal'), findsOneWidget);
        expect(find.text('Reached'), findsOneWidget);
        final trip = tester.getTopLeft(find.text('Trip to Goa')).dy;
        final laptop = tester.getTopLeft(find.text('Laptop')).dy;
        expect(
          trip,
          lessThan(laptop),
          reason: 'open goals first, reached ones after',
        );
      },
    );

    testWidgets('hiding balances hides every amount here too', (tester) async {
      usePhone(tester, logical: const Size(360, 1100));
      final server = FakeGoalsServer([goalDoc()]);
      await tester.pumpWidget(
        harness(
          screen: const GoalsScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [
            goalsApiProvider.overrideWithValue(GoalsApi(server.call)),
            balanceHiddenProvider.overrideWith(_Hidden.new),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('₹12,500.00'), findsNothing);
      expect(find.text('•••• of ••••'), findsOneWidget);
      expect(find.text('•••• to go · 25%'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('amount hidden')), findsOneWidget);
    });

    testWidgets(
      'a goal is shown gold and the screen has a confetti layer per card',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1100));
        final server = FakeGoalsServer([
          goalDoc(id: 'g2', name: 'Laptop', target: 100000, saved: 100000),
        ]);
        await tester.pumpWidget(app(server));
        await tester.pumpAndSettle();
        expect(find.byType(ConfettiBurst), findsOneWidget);
        expect(find.byType(ProgressRing), findsOneWidget);
      },
    );

    testWidgets('loading shows the shape of the screen, not a spinner', (
      tester,
    ) async {
      usePhone(tester);
      final c = Completer<void>();
      await tester.pumpWidget(
        harness(
          screen: const GoalsScreen(),
          brightness: Brightness.dark,
          native: FakeNative(),
          extra: [
            goalsApiProvider.overrideWithValue(
              GoalsApi((m, p, {body, idempotencyKey}) async {
                await c.future;
                return <Object?>[];
              }),
            ),
          ],
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(Skeleton), findsNWidgets(3));
      expect(find.byType(CircularProgressIndicator), findsNothing);
      c.complete();
      await tester.pump(const Duration(seconds: 1));
    });
  });

  group('fits', () {
    for (final (brightness, scale) in variants) {
      testWidgets('list and forms · ${brightness.name} · text x$scale', (
        tester,
      ) async {
        usePhone(tester);
        final server = FakeGoalsServer([
          goalDoc(
            date: DateTime.now()
                .add(const Duration(days: 9))
                .toUtc()
                .toIso8601String(),
          ),
          goalDoc(
            id: 'g2',
            name: 'A goal with a rather long name that must wrap',
            target: 12345678900,
            saved: 12345678900,
          ),
        ]);
        await tester.pumpWidget(
          app(server, brightness: brightness, scale: scale),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.byTooltip('Add a goal'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Trip to Goa'));
        await tester.pumpAndSettle();
        await typeOnKeypad(tester, '1');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

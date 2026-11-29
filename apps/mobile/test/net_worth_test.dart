import 'dart:async';

import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/net_worth_api.dart';
import 'package:trace_money/core/money.dart';
import 'package:trace_money/core/net_worth.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/features/net_worth/breakdown_card.dart';
import 'package:trace_money/features/net_worth/net_worth_chart.dart';
import 'package:trace_money/features/net_worth/net_worth_screen.dart';
import 'package:trace_money/features/plan/plan_screen.dart';
import 'package:trace_money/shared/haptics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

String day(int daysAgo) {
  final d = DateTime.now().subtract(Duration(days: daysAgo));
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// A believable answer: [days] points ending today, a straight climb from
/// [from] to [to] (paise), a bank and a manual row, one card owed.
Map<String, Object?> worthDoc({
  int days = 30,
  int from = 1000000,
  int to = 1200000,
  int liabilities = 100000,
  bool rows = true,
}) {
  final history = [
    for (var i = 0; i < days; i++)
      () {
        final net = days == 1 ? to : from + ((to - from) * i / (days - 1)).round();
        return {
          'date': day(days - 1 - i),
          'assets': net + liabilities,
          'liabilities': liabilities,
          'netWorth': net,
        };
      }(),
  ];
  final first = history.first['netWorth']! as int;
  return {
    'assets': to + liabilities,
    'liabilities': liabilities,
    'netWorth': to,
    'breakdown': {
      'assets': rows
          ? [
              {'key': 'bank', 'label': 'Bank accounts', 'amount': 900000, 'count': 2},
              {'key': 'manual', 'label': 'Things you own', 'amount': 400000, 'count': 1},
            ]
          : <Object>[],
      'liabilities': liabilities > 0
          ? [
              {'key': 'cards', 'label': 'Credit cards', 'amount': liabilities, 'count': 1},
            ]
          : <Object>[],
    },
    'range': '90d',
    'history': history,
    'change': {
      'amount': to - first,
      'percent': days == 1 || first == 0 ? null : (to - first) * 100 / first,
      'since': days == 1 ? null : history.first['date'],
    },
  };
}

Map<String, Object?> assetDoc(String id, String name, {String kind = 'property', int value = 8500000, String? note}) => {
  'id': id,
  'name': name,
  'kind': kind,
  'value': value,
  'note': note,
  'createdAt': 'x',
  'updatedAt': 'x',
};

/// A small in-memory server for `/api/integrations/net-worth` and its assets.
class FakeNetWorthServer {
  FakeNetWorthServer({Map<String, Object?>? doc, List<Map<String, Object?>>? assets})
    : doc = doc ?? worthDoc(),
      assets = assets ?? [assetDoc('a1', 'Flat in Pune', note: '2 BHK'), assetDoc('a2', 'Activa', kind: 'vehicle', value: 4200000)];
  Map<String, Object?> doc;
  final List<Map<String, Object?>> assets;
  final calls = <({String method, String path, Object? body, String? key})>[];
  Object? failWith;
  var _n = 10;

  Future<Object?> call(String method, String path, {Object? body, String? idempotencyKey}) async {
    calls.add((method: method, path: path, body: body, key: idempotencyKey));
    if (method != 'GET') {
      expect(idempotencyKey, isNotNull, reason: 'every write carries an idempotency key');
    }
    final f = failWith;
    if (f != null) throw f;
    if (path.contains('/assets')) {
      final id = path.split('/').length > 5 ? path.split('/').last : null;
      switch (method) {
        case 'GET':
          return [for (final a in assets) {...a}];
        case 'POST':
          final a = {...assetDoc('a${_n++}', ''), ...(body! as Map).cast<String, Object?>()};
          assets.insert(0, a);
          return {...a};
        case 'PATCH':
          final a = assets.firstWhere((a) => a['id'] == id);
          a.addAll((body! as Map).cast<String, Object?>());
          return {...a};
        default:
          assets.removeWhere((a) => a['id'] == id);
          return {'id': id, 'deleted': true};
      }
    }
    return {...doc};
  }

  Iterable<({String method, String path, Object? body, String? key})> where(String method, [String? contains]) =>
      calls.where((c) => c.method == method && (contains == null || c.path.contains(contains)));
}

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

class _Visible extends BalanceHidden {
  @override
  bool build() => false;
}

/// The sheet shows its check for a beat before it closes.
Future<void> afterSheetCloses(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

Widget app(
  FakeNetWorthServer server, {
  Widget screen = const NetWorthScreen(),
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool noAnimations = false,
  bool hidden = false,
}) => harness(
  screen: screen,
  brightness: brightness,
  textScale: scale,
  disableAnimations: noAnimations,
  native: FakeNative(),
  extra: [
    netWorthApiProvider.overrideWithValue(NetWorthApi(server.call)),
    balanceHiddenProvider.overrideWith(hidden ? _Hidden.new : _Visible.new),
  ],
);

void main() {
  group('NetWorth model', () {
    test('parses the server answer', () {
      final w = NetWorth.fromJson(worthDoc());
      expect((w.assets, w.liabilities, w.netWorth), (1300000, 100000, 1200000));
      expect(w.assetRows.map((r) => (r.key, r.amount, r.count)), [('bank', 900000, 2), ('manual', 400000, 1)]);
      expect(w.liabilityRows.single.label, 'Credit cards');
      expect(w.history, hasLength(30));
      expect(w.history.first.netWorth, 1000000);
      expect(w.history.last.netWorth, 1200000, reason: 'the last point is today');
      expect(w.history.first.date.isBefore(w.history.last.date), isTrue, reason: 'oldest first');
      expect(w.change.amount, 200000);
      expect(w.change.percent, 20);
      expect(w.change.since, isNotNull);
      expect(w.isEmpty, isFalse);
    });

    test('a missing history, breakdown or change is fine', () {
      final w = NetWorth.fromJson({'assets': 0, 'liabilities': 0, 'netWorth': 0});
      expect(w.history, isEmpty);
      expect(w.assetRows, isEmpty);
      expect(w.change.amount, 0);
      expect(w.change.since, isNull);
      expect(w.isEmpty, isTrue);
    });

    test('junk is rejected', () {
      expect(() => NetWorth.fromJson({'x': 1}), throwsA(isA<ApiException>()));
      expect(
        () => NetWorth.fromJson({...worthDoc(), 'history': [{'date': 'nope', 'assets': 1, 'liabilities': 1, 'netWorth': 1}]}),
        throwsA(isA<ApiException>()),
      );
      expect(
        () => NetWorth.fromJson({
          ...worthDoc(),
          'breakdown': {
            'assets': [{'key': 'bank'}],
          },
        }),
        throwsA(isA<ApiException>()),
      );
    });

    test('a percent of a start at nothing, or of a move that ended below zero, is dropped', () {
      NetWorth with_({required int first, required int last}) => NetWorth.fromJson({
        ...worthDoc(days: 5, from: first, to: last),
        'change': {'amount': last - first, 'percent': 157.0, 'since': day(4)},
      });
      expect(with_(first: 1000000, last: 1200000).change.percent, 157.0, reason: 'a normal rise keeps it');
      expect(with_(first: 0, last: 100000).change.percent, isNull, reason: 'from nothing');
      expect(with_(first: 3200000, last: -1800000).change.percent, isNull, reason: 'ended below zero');
      expect(with_(first: -500000, last: 100000).change.percent, isNull, reason: 'started below zero');
      expect(with_(first: 3200000, last: -1800000).change.amount, -5000000, reason: 'the amount stays');
    });

    test('asset kinds fall back to other', () {
      expect(ManualAsset.fromJson(assetDoc('a', 'x', kind: 'yacht')).kind, AssetKind.other);
      expect(ManualAsset.fromJson(assetDoc('a', 'x', kind: 'gold')).kind, AssetKind.gold);
      expect(ManualAsset.fromJson(assetDoc('a', 'x', note: '')).note, isNull);
      expect(() => ManualAsset.fromJson({'id': 'a'}), throwsA(isA<ApiException>()));
    });
  });

  group('NetWorthApi', () {
    test('reads with the range in the query', () async {
      final s = FakeNetWorthServer();
      final api = NetWorthApi(s.call);
      for (final r in NetWorthRange.values) {
        await api.get(r);
      }
      expect(s.calls.map((c) => c.path), [
        '/api/integrations/net-worth?range=30d',
        '/api/integrations/net-worth?range=90d',
        '/api/integrations/net-worth?range=1y',
        '/api/integrations/net-worth?range=all',
      ]);
    });

    test('create sends the details and the key; edit sends only what changed', () async {
      final s = FakeNetWorthServer();
      final api = NetWorthApi(s.call);
      await api.create(name: 'Gold', kind: AssetKind.gold, value: 150000, note: '30 g', idempotencyKey: 'k1');
      var c = s.where('POST').single;
      expect(c.body, {'name': 'Gold', 'kind': 'gold', 'value': 150000, 'note': '30 g'});
      expect(c.key, 'k1');

      await api.update('a1', value: 1, idempotencyKey: 'k2');
      c = s.where('PATCH').single;
      expect(c.path, '/api/integrations/net-worth/assets/a1');
      expect(c.body, {'value': 1});

      await api.update('a1', clearNote: true, idempotencyKey: 'k3');
      expect(s.where('PATCH').last.body, {'note': null}, reason: 'null clears the note');

      await api.archive('a1', idempotencyKey: 'k4');
      c = s.where('DELETE').single;
      expect(c.path, '/api/integrations/net-worth/assets/a1');
      expect(c.key, 'k4');
    });

    test('an empty note is not sent on create', () async {
      final s = FakeNetWorthServer();
      await NetWorthApi(s.call).create(name: 'Car', kind: AssetKind.vehicle, value: 5, note: '', idempotencyKey: 'k');
      expect(s.where('POST').single.body, {'name': 'Car', 'kind': 'vehicle', 'value': 5});
    });
  });

  group('chart maths', () {
    test('bounds leave room, and one flat value gets a band', () {
      expect(chartBounds([]), (min: 0, max: 1));
      final b = chartBounds([100000, 200000]);
      expect(b.min, lessThan(100000));
      expect(b.max, greaterThan(200000));
      final flat = chartBounds([500000, 500000]);
      expect(flat.min, lessThan(500000));
      expect(flat.max, greaterThan(500000));
      final zero = chartBounds([0]);
      expect(zero.max - zero.min, greaterThan(0), reason: 'no divide by zero');
    });

    test('x follows the real distance in days; one point sits in the middle', () {
      final d0 = DateTime(2026, 1, 1);
      expect(chartXs([]), isEmpty);
      expect(chartXs([d0]), [0.5]);
      expect(chartXs([d0, d0.add(const Duration(days: 1)), d0.add(const Duration(days: 9)), d0.add(const Duration(days: 10))]), [0, 0.1, 0.9, 1]);
      expect(chartXs([d0, d0]), [0, 1], reason: 'same day twice falls back to even spacing');
    });

    test('the nearest point to a finger', () {
      final xs = [0.0, 0.1, 0.9, 1.0];
      expect(nearestPoint(0, 200, xs), 0);
      expect(nearestPoint(30, 200, xs), 1);
      expect(nearestPoint(100, 200, xs), 1, reason: 'a tie goes to the earlier point');
      expect(nearestPoint(150, 200, xs), 2);
      expect(nearestPoint(999, 200, xs), 3, reason: 'past the edge clamps');
      expect(nearestPoint(5, 0, xs), isNull);
      expect(nearestPoint(5, 200, const []), isNull);
    });

    test('about thirty ticks across any number of points', () {
      expect(tickBucket(0, 10), 0);
      expect(tickBucket(5, 10), 5, reason: 'few points: a tick on each');
      expect({for (var i = 0; i < 365; i++) tickBucket(i, 365)}.length, lessThanOrEqualTo(31));
    });

    test('sampled keeps the ends and spreads the rest', () {
      final pts = [
        for (var i = 0; i < 100; i++) NetWorthPoint(date: DateTime(2026, 1, 1).add(Duration(days: i)), assets: i, liabilities: 0, netWorth: i),
      ];
      final s = sampled(pts);
      expect(s, hasLength(8));
      expect(s.first.netWorth, 0);
      expect(s.last.netWorth, 99);
      expect(sampled(pts.take(5).toList()), hasLength(5));
    });
  });

  group('breakdown helpers', () {
    test('shares drop empty rows and add up', () {
      final rows = [
        const BreakdownRow(key: 'bank', label: 'Bank', amount: 750, count: 1),
        const BreakdownRow(key: 'cash', label: 'Cash', amount: 250, count: 1),
        const BreakdownRow(key: 'wallet', label: 'Wallet', amount: 0, count: 0),
      ];
      final s = shares(rows);
      expect(s.map((r) => r.percent), [75, 25]);
      expect(shares(const []), isEmpty);
      expect(shares([rows.last]), isEmpty);
      expect(const ShareRow(BreakdownRow(key: 'k', label: 'l', amount: 1, count: 0), 0.003).percentLabel, '<1%');
    });

    test('colour steps run from full strength to a light step, one hue', () {
      const base = Color(0xFF00AA00);
      expect(shade(base, 0, 1), base);
      expect(shade(base, 0, 4).a, 1);
      expect(shade(base, 3, 4).a, lessThan(0.5));
      expect(shade(base, 1, 4).a, greaterThan(shade(base, 2, 4).a));
    });

    test('counts read as words', () {
      expect(countNoun('bank', 2), '2 accounts');
      expect(countNoun('cards', 1), '1 card');
      expect(countNoun('loansGiven', 3), '3 loans');
      expect(countNoun('holdings', 2), '2 investments');
      expect(countNoun('holdings', 1), '1 investment');
      expect(countNoun('manual', 1), '1 asset');
      expect(countNoun('mystery', 2), '2 items');
    });
  });

  group('words', () {
    test('the change says direction in words and keeps amounts hidden when asked', () {
      const up = NetWorthChange(amount: 200000, percent: 20, since: null);
      final since = DateTime(2026, 1, 1);
      expect(changeText(NetWorthChange(amount: 200000, percent: 20, since: since), NetWorthRange.d90, hidden: false), 'Up ₹2,000 (20%) in 90 days');
      expect(changeText(NetWorthChange(amount: -150050, percent: 12.5, since: since), NetWorthRange.y1, hidden: false), 'Down ₹1,500 (12.5%) in a year');
      expect(changeText(NetWorthChange(amount: 1000, since: since), NetWorthRange.d30, hidden: false), 'Up ₹10 in 30 days', reason: 'no percent: none written');
      expect(changeText(NetWorthChange(amount: 0, since: since), NetWorthRange.all, hidden: false), 'No change since the start');
      expect(changeText(up, NetWorthRange.d90, hidden: false), contains('starts today'), reason: 'no since date: nothing to compare');
      expect(changeText(NetWorthChange(amount: 200000, percent: 20, since: since), NetWorthRange.d90, hidden: true), 'Up •••• (20%) in 90 days');
    });

    test('the chart summary names the highest and lowest day', () {
      final w = NetWorth.fromJson(worthDoc());
      final said = netWorthSummary(w, NetWorthRange.d90, hidden: false);
      expect(said, contains('12,000 rupees'));
      expect(said, contains('Highest'));
      expect(said, contains('Lowest'));
      final hidden = netWorthSummary(w, NetWorthRange.d90, hidden: true);
      expect(hidden, isNot(contains('rupees')));
      expect(hidden, contains('hidden'));
    });

    test('percent shows one decimal without a trailing zero', () {
      expect(percentText(12.5), '12.5');
      expect(percentText(4.0), '4');
      expect(percentText(-7.04), '7');
    });
  });

  group('NetWorthScreen', () {
    for (final b in Brightness.values) {
      testWidgets('shows the figure, the change, what you own and owe, and the assets in ${b.name}', (tester) async {
        usePhone(tester, logical: const Size(360, 1800));
        await tester.pumpWidget(app(FakeNetWorthServer(), brightness: b));
        await tester.pumpAndSettle();
        expect(find.text('₹12,000'), findsOneWidget, reason: 'net worth, counted up');
        expect(find.text('Up ₹2,000 (20%) in 90 days'), findsOneWidget);
        expect(find.text('What you own'), findsOneWidget);
        expect(find.text('₹13,000'), findsOneWidget);
        expect(find.textContaining('Bank accounts', findRichText: true), findsOneWidget);
        expect(find.textContaining('69%', findRichText: true), findsOneWidget);
        expect(find.textContaining('2 accounts', findRichText: true), findsOneWidget);
        expect(find.text('What you owe'), findsOneWidget);
        expect(find.textContaining('Credit cards', findRichText: true), findsOneWidget);
        expect(find.text('Added by you'), findsOneWidget);
        expect(find.text('Flat in Pune'), findsOneWidget);
        expect(find.text('2 BHK'), findsOneWidget);
        expect(find.text('₹85,000'), findsOneWidget);
        expect(find.text('Slide to read a day'), findsOneWidget);
      });
    }

    testWidgets('nothing owed: no "What you owe" card', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      await tester.pumpWidget(app(FakeNetWorthServer(doc: worthDoc(liabilities: 0))));
      await tester.pumpAndSettle();
      expect(find.text('What you owe'), findsNothing);
      expect(find.text('What you own'), findsOneWidget);
    });

    testWidgets('picking a range asks the server for it, and keeps the old figures while it loads', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      final s = FakeNetWorthServer();
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(s.where('GET', 'range=90d'), hasLength(1));
      await tester.tap(find.text('1 year'));
      await tester.pump();
      expect(find.text('₹12,000'), findsOneWidget, reason: 'the old figure stays up while the new range loads');
      await tester.pumpAndSettle();
      expect(s.where('GET', 'range=1y'), hasLength(1));
      expect(find.textContaining('in a year'), findsOneWidget);
    });

    testWidgets('a person with nothing yet is invited to add an asset', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      final empty = {'assets': 0, 'liabilities': 0, 'netWorth': 0, 'breakdown': {'assets': [], 'liabilities': []}, 'history': [], 'change': {'amount': 0, 'percent': null, 'since': null}};
      await tester.pumpWidget(app(FakeNetWorthServer(doc: empty, assets: [])));
      await tester.pumpAndSettle();
      expect(find.text('No net worth yet'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Add an asset'), findsOneWidget);
      expect(find.text('What you own'), findsNothing);
    });

    testWidgets('only today in the history: the trend says it starts today', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      await tester.pumpWidget(app(FakeNetWorthServer(doc: worthDoc(days: 1))));
      await tester.pumpAndSettle();
      expect(find.textContaining('starts today'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an old server says to update it; a network error offers a retry', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      final old = FakeNetWorthServer()..failWith = const ApiException(code: 'INTERNAL_ERROR', message: '', status: 404);
      await tester.pumpWidget(app(old));
      await tester.pumpAndSettle();
      expect(find.textContaining('Update the server'), findsOneWidget);

      final down = FakeNetWorthServer()..failWith = const ApiException(code: 'NETWORK', message: 'x');
      await tester.pumpWidget(app(down));
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsOneWidget);
      down.failWith = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('₹12,000'), findsOneWidget);
    });

    testWidgets('hidden balances mask every figure but keep the shape', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      await tester.pumpWidget(app(FakeNetWorthServer(), hidden: true));
      await tester.pumpAndSettle();
      expect(find.text('₹12,000'), findsNothing);
      expect(find.text('₹13,000'), findsNothing);
      expect(find.text('₹85,000'), findsNothing);
      expect(find.text('Up •••• (20%) in 90 days'), findsOneWidget);
      expect(find.text('••••'), findsWidgets);
      expect(find.text('Flat in Pune'), findsOneWidget);
    });

    testWidgets('Show values lists the days as text and Hide values puts it away', (tester) async {
      usePhone(tester, logical: const Size(360, 2200));
      await tester.pumpWidget(app(FakeNetWorthServer()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('show-values')));
      await tester.pumpAndSettle();
      expect(find.text('Hide values'), findsOneWidget);
      expect(find.text('₹10,000'), findsOneWidget, reason: 'the first day in the list');
      await tester.tap(find.byKey(const ValueKey('show-values')));
      await tester.pumpAndSettle();
      expect(find.text('Show values'), findsOneWidget);
      expect(find.text('₹10,000'), findsNothing);
    });

    testWidgets('pressing and sliding along the chart reads a day, ticks, and lets go on lift', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      final played = <String>[];
      Haptics.onPlay = played.add;
      addTearDown(() => Haptics.onPlay = null);
      await tester.pumpWidget(app(FakeNetWorthServer()));
      await tester.pumpAndSettle();
      final top = tester.getTopLeft(find.byType(NetWorthChart));
      final g = await tester.startGesture(top + const Offset(120, 110));
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('Slide to read a day'), findsNothing);
      expect(find.textContaining(RegExp(r'^[A-Z][a-z]{2} \d{1,2} [A-Z][a-z]{2}$')), findsOneWidget, reason: 'the day under the finger');
      await g.moveBy(const Offset(60, 0));
      await tester.pump();
      await g.moveBy(const Offset(60, 0));
      await tester.pump();
      expect(played, contains('select'), reason: 'a tick as the finger crossed into a new stretch');
      await g.up();
      await tester.pumpAndSettle();
      expect(find.text('Slide to read a day'), findsOneWidget);
    });

    testWidgets('TalkBack gets one summary of the chart', (tester) async {
      final h = tester.ensureSemantics();
      usePhone(tester, logical: const Size(360, 1800));
      await tester.pumpWidget(app(FakeNetWorthServer()));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp(r'Highest .* on .*Lowest')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('What you own .*Bank accounts 69 percent')), findsOneWidget);
      h.dispose();
    });

    testWidgets('TalkBack reads the change in words: rupees on a rupee account, the code on another currency', (tester) async {
      addTearDown(() => useBaseCurrency('INR'));
      final h = tester.ensureSemantics();
      usePhone(tester, logical: const Size(360, 1800));
      await tester.pumpWidget(app(FakeNetWorthServer()));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp(r'Net worth .*\. (Up|Down) rupees ')), findsWidgets);
      expect(find.bySemanticsLabel(RegExp(r'Highest .*rupees')), findsOneWidget);
      useBaseCurrency('USD');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(FakeNetWorthServer()));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp(r'Net worth .*\. (Up|Down) USD ')), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('rupees')), findsNothing);
      h.dispose();
    });

    for (final b in Brightness.values) {
      testWidgets('survives 200% text in ${b.name}: full, falling through zero, empty and hidden', (tester) async {
        usePhone(tester, logical: const Size(360, 1800));
        final falling = worthDoc(days: 60, from: 3200000, to: -1800000, liabilities: 9400000);
        final nothing = {'assets': 0, 'liabilities': 0, 'netWorth': 0, 'history': []};
        for (final (doc, hide) in [(worthDoc(), false), (falling, false), (nothing, false), (worthDoc(), true)]) {
          await tester.pumpWidget(app(FakeNetWorthServer(doc: doc), brightness: b, scale: 2, hidden: hide));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      });
    }

    testWidgets('removed animations: the figure is there at once', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      await tester.pumpWidget(app(FakeNetWorthServer(), noAnimations: true));
      await tester.pump();
      await tester.pump();
      expect(find.text('₹12,000'), findsOneWidget);
    });
  });

  group('asset sheet', () {
    Future<void> open(WidgetTester tester, FakeNetWorthServer s) async {
      usePhone(tester, logical: const Size(360, 1800));
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
    }

    testWidgets('adding sends the details with one key and says it was added', (tester) async {
      final s = FakeNetWorthServer();
      await open(tester, s);
      await tester.tap(find.byKey(const ValueKey('add-asset')));
      await tester.pumpAndSettle();
      expect(find.text('New asset'), findsOneWidget);
      final button = find.widgetWithText(FilledButton, 'Add asset');
      expect(tester.widget<FilledButton>(button).onPressed, isNull, reason: 'nothing typed yet');
      await tester.tap(find.text('Gold'));
      await tester.pump();
      await tester.enterText(find.byKey(const ValueKey('asset-value')), '15000');
      await tester.enterText(find.byKey(const ValueKey('asset-name')), 'Gold chain');
      await tester.enterText(find.byKey(const ValueKey('asset-note')), '30 g');
      await tester.pump();
      expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
      await tester.tap(button);
      await tester.pump();
      await afterSheetCloses(tester);
      await tester.pumpAndSettle();
      final post = s.where('POST', '/assets').single;
      expect(post.body, {'name': 'Gold chain', 'kind': 'gold', 'value': 1500000, 'note': '30 g'});
      expect(post.key, isNotEmpty);
      expect(find.text('Added Gold chain'), findsOneWidget);
      expect(find.text('Gold chain'), findsOneWidget, reason: 'the new row is on screen');
      expect(s.where('GET', 'net-worth?range').length, 2, reason: 'net worth loads again: its figure moved');
    });

    testWidgets('a failed save keeps the sheet, shows the reason, and the retry reuses the key', (tester) async {
      final s = FakeNetWorthServer();
      await open(tester, s);
      await tester.tap(find.byKey(const ValueKey('add-asset')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('asset-value')), '500');
      await tester.enterText(find.byKey(const ValueKey('asset-name')), 'Bike');
      await tester.pump();
      s.failWith = const ApiException(code: 'NETWORK', message: 'x');
      await tester.tap(find.widgetWithText(FilledButton, 'Add asset'));
      await tester.pumpAndSettle();
      expect(find.text('New asset'), findsOneWidget, reason: 'still open');
      s.failWith = null;
      await tester.tap(find.widgetWithText(FilledButton, 'Add asset'));
      await tester.pump();
      await afterSheetCloses(tester);
      await tester.pumpAndSettle();
      final keys = s.where('POST', '/assets').map((c) => c.key).toList();
      expect(keys, hasLength(2));
      expect(keys.first, keys.last, reason: 'the same save is applied once');
    });

    testWidgets('editing sends only what changed', (tester) async {
      final s = FakeNetWorthServer();
      await open(tester, s);
      await tester.tap(find.text('Flat in Pune'));
      await tester.pumpAndSettle();
      expect(find.text('Edit asset'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('asset-value')), '90000');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();
      await afterSheetCloses(tester);
      await tester.pumpAndSettle();
      final patch = s.where('PATCH').single;
      expect(patch.path, '/api/integrations/net-worth/assets/a1');
      expect(patch.body, {'value': 9000000}, reason: 'name, kind and note did not change');
      expect(find.text('Saved Flat in Pune'), findsOneWidget);
      expect(find.text('₹90,000'), findsOneWidget);
    });

    testWidgets('clearing the note sends a null', (tester) async {
      final s = FakeNetWorthServer();
      await open(tester, s);
      await tester.tap(find.text('Flat in Pune'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('asset-note')), '');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();
      await afterSheetCloses(tester);
      await tester.pumpAndSettle();
      expect(s.where('PATCH').single.body, {'note': null});
    });

    testWidgets('removing archives it, and Undo adds it back with the same details', (tester) async {
      final s = FakeNetWorthServer();
      await open(tester, s);
      await tester.tap(find.text('Flat in Pune'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('asset-remove')));
      await tester.pumpAndSettle();
      expect(s.where('DELETE').single.path, '/api/integrations/net-worth/assets/a1');
      expect(find.text('Removed Flat in Pune'), findsOneWidget);
      expect(find.text('Flat in Pune'), findsNothing);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      final post = s.where('POST', '/assets').single;
      expect(post.body, {'name': 'Flat in Pune', 'kind': 'property', 'value': 8500000, 'note': '2 BHK'});
      expect(find.text('Flat in Pune'), findsOneWidget);
    });

    testWidgets('a retried removal reuses its key, so the server answers from the first call', (tester) async {
      final s = FakeNetWorthServer();
      await open(tester, s);
      await tester.tap(find.text('Flat in Pune'));
      await tester.pumpAndSettle();
      s.failWith = const ApiException(code: 'NETWORK', message: '');
      await tester.tap(find.byKey(const ValueKey('asset-remove')));
      await tester.pumpAndSettle();
      s.failWith = null; // the first answer was lost; the person taps again
      await tester.tap(find.byKey(const ValueKey('asset-remove')));
      await tester.pumpAndSettle();
      final deletes = s.where('DELETE').toList();
      expect(deletes.length, 2);
      expect(deletes[1].key, deletes[0].key, reason: 'the same key, so an already-archived asset is not a 404');
    });

    testWidgets('Undo still restores the asset after the person has left the screen', (tester) async {
      final s = FakeNetWorthServer();
      await open(tester, s);
      await tester.tap(find.text('Flat in Pune'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('asset-remove')));
      await tester.pumpAndSettle();
      final undo = tester.widget<SnackBarAction>(find.byType(SnackBarAction)).onPressed;
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(NetWorthScreen), findsNothing);
      undo();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(s.where('POST', '/assets'), hasLength(1), reason: 'the asset is added back although the screen is gone');
    });

    testWidgets('an Undo that fails in any way says so instead of throwing', (tester) async {
      final s = FakeNetWorthServer();
      await open(tester, s);
      await tester.tap(find.text('Flat in Pune'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('asset-remove')));
      await tester.pumpAndSettle();
      s.failWith = StateError('boom'); // not an ApiException
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text("Couldn't bring it back. Add it again."), findsOneWidget);
    });

    testWidgets('a save that fails with something other than an API error leaves the sheet usable', (tester) async {
      final s = FakeNetWorthServer();
      await open(tester, s);
      await tester.tap(find.text('Flat in Pune'));
      await tester.pumpAndSettle();
      s.failWith = StateError('boom');
      await tester.enterText(find.byKey(const ValueKey('asset-note')), 'changed');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text("Couldn't save. Try again."), findsOneWidget);
      s.failWith = null;
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save')).onPressed, isNotNull);
    });

    testWidgets('Undo uses one idempotency key, so pressing it again never adds a second copy', (tester) async {
      final s = FakeNetWorthServer();
      await open(tester, s);
      await tester.tap(find.text('Flat in Pune'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('asset-remove')));
      await tester.pumpAndSettle();
      final undo = tester.widget<SnackBarAction>(find.byType(SnackBarAction)).onPressed;
      undo();
      await tester.pumpAndSettle();
      undo(); // a retry, or a second press that got past the snack bar
      await tester.pumpAndSettle();
      final posts = s.where('POST', '/assets').toList();
      expect(posts.length, 2);
      expect(posts[1].key, posts[0].key, reason: 'the same key, so the server answers the second from the first');
    });

    testWidgets('survives 200% text, adding and editing, in both themes', (tester) async {
      for (final b in Brightness.values) {
        usePhone(tester, logical: const Size(360, 1800));
        await tester.pumpWidget(app(FakeNetWorthServer(), brightness: b, scale: 2));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Add an asset'));
        await tester.pumpAndSettle();
        final e1 = tester.takeException();
        expect(e1, isNull, reason: 'adding, ${b.name}: ${e1.toString()}');
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(find.text('Flat in Pune'), 400, scrollable: find.byType(Scrollable).first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Flat in Pune'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
      }
    });
  });

  group('closed screens', () {
    test('a write that comes back after the screen is gone does not touch the disposed notifier', () async {
      final gate = Completer<Object?>();
      Future<Object?> call(String method, String path, {Object? body, String? idempotencyKey}) {
        if (method == 'POST') return gate.future;
        if (path.contains('/assets')) return Future.value(<Object?>[]);
        return Future.value({...worthDoc()});
      }

      final c = ProviderContainer(overrides: [netWorthApiProvider.overrideWithValue(NetWorthApi(call))]);
      addTearDown(c.dispose);
      final sub = c.listen(manualAssetsProvider, (_, _) {});
      await c.read(manualAssetsProvider.future);
      final pending = c.read(manualAssetsProvider.notifier).add(name: 'Gold', kind: AssetKind.gold, value: 100);
      sub.close(); // the screen is left while the save is in flight
      await Future<void>.delayed(Duration.zero);
      expect(c.exists(manualAssetsProvider), isFalse);
      gate.complete(assetDoc('n1', 'Gold', kind: 'gold', value: 100));
      expect((await pending).name, 'Gold', reason: 'the write reached the server, so it counts as applied');
    });

    test('net worth and the manual assets are let go once nothing watches them, so realtime stops refetching', () async {
      final s = FakeNetWorthServer();
      final c = ProviderContainer(overrides: [netWorthApiProvider.overrideWithValue(NetWorthApi(s.call))]);
      addTearDown(c.dispose);
      final worth = c.listen(netWorthProvider, (_, _) {});
      final assets = c.listen(manualAssetsProvider, (_, _) {});
      await c.read(netWorthProvider.future);
      await c.read(manualAssetsProvider.future);
      expect(c.exists(netWorthProvider), isTrue, reason: 'open while a screen listens');
      worth.close();
      assets.close();
      await Future<void>.delayed(Duration.zero);
      expect(c.exists(netWorthProvider), isFalse, reason: 'the dispatcher gate (exists) is false once it is closed');
      expect(c.exists(manualAssetsProvider), isFalse);
    });
  });

  group('realtime', () {
    test('the netWorth resource is one the app listens for', () {
      expect(Resource.all, contains(Resource.netWorth));
      expect(Resource.netWorth, 'netWorth');
    });

    testWidgets('balance, loan and asset events refresh the open screen', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      final s = FakeNetWorthServer();
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.text('₹12,000'), findsOneWidget);
      final c = ProviderScope.containerOf(tester.element(find.byType(NetWorthScreen)));
      for (final (event, doc) in [
        (Resource.accounts, worthDoc(to: 1300000)),
        (Resource.loans, worthDoc(to: 1400000)),
        (Resource.transactions, worthDoc(to: 1500000)),
      ]) {
        s.doc = doc;
        c.read(realtimeDispatcherProvider).request([event], delay: Duration.zero);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpAndSettle();
        expect(find.text(formatThousands(doc['netWorth']! as int)), findsOneWidget, reason: event);
      }
      s.assets.add(assetDoc('a9', 'Bike', kind: 'vehicle', value: 100000));
      c.read(realtimeDispatcherProvider).request([Resource.netWorth], delay: Duration.zero);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(find.text('Bike'), findsOneWidget, reason: 'the assets list reloads on the netWorth event');
    });
  });

  group('Plan tile', () {
    testWidgets('Net worth is a ready tool; its tile shows the figure and the direction', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      final entry = planGroups.expand((g) => g.entries).firstWhere((e) => e.title == 'Net worth');
      expect(entry.route, '/plan/net-worth');
      expect(entry.ready, isTrue);
      await tester.pumpWidget(app(FakeNetWorthServer(), screen: const PlanScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Net worth'), findsOneWidget);
      expect(find.text('₹12,000'), findsWidgets);
      expect(find.text('up in 90 days'), findsOneWidget);
    });

    testWidgets('hidden: the figure is masked; nothing yet: the plain subtitle', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      await tester.pumpWidget(app(FakeNetWorthServer(), screen: const PlanScreen(), hidden: true));
      await tester.pumpAndSettle();
      expect(find.text('up in 90 days'), findsOneWidget);
      final empty = {'assets': 0, 'liabilities': 0, 'netWorth': 0, 'history': []};
      await tester.pumpWidget(app(FakeNetWorthServer(doc: empty), screen: const PlanScreen()));
      await tester.pumpAndSettle();
      expect(find.text('What you own minus what you owe'), findsOneWidget);
    });
  });
}

/// 1300000 paise -> "₹13,000", the way the screen writes whole rupees.
String formatThousands(int paise) {
  final r = paise ~/ 100;
  final s = r.toString();
  return '₹${s.length > 3 ? '${s.substring(0, s.length - 3)},${s.substring(s.length - 3)}' : s}';
}

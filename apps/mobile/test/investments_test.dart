import 'dart:async';

import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/backup_api.dart' show backupKinds;
import 'package:trace_money/core/api/holdings_api.dart';
import 'package:trace_money/core/holdings.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/features/investments/holding_card.dart';
import 'package:trace_money/features/investments/holding_sheets.dart';
import 'package:trace_money/features/investments/holdings_look.dart';
import 'package:trace_money/features/investments/investments_screen.dart';
import 'package:trace_money/features/plan/plan_screen.dart';
import 'package:trace_money/shared/account_reset.dart';
import 'package:trace_money/shared/haptics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

String _day(int ahead) {
  final d = DateTime.now().add(Duration(days: ahead));
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

Map<String, Object?> stockDoc({
  String id = 'h1',
  String name = 'Infosys',
  int invested = 1000000,
  int value = 1250000,
  String? units = '10.5',
  Map<String, Object?>? sip,
  String kind = 'stock',
  String? note,
}) => {
  'id': id,
  'name': name,
  'kind': kind,
  'note': note,
  'units': units,
  'invested': invested,
  'value': value,
  'gain': value - invested,
  'gainPercent': invested == 0 ? null : ((value - invested) * 1000 / invested).round() / 10,
  'valueUpdatedAt': DateTime.now().subtract(const Duration(days: 2)).toUtc().toIso8601String(),
  'sip': sip,
  'fd': null,
  'createdAt': '2026-01-01T00:00:00.000Z',
  'updatedAt': '2026-01-01T00:00:00.000Z',
};

Map<String, Object?> sipDoc({int amount = 500000, int day = 5, bool active = true}) => {
  'amount': amount,
  'dayOfMonth': day,
  'startDay': '2026-01-05',
  'active': active,
  'nextDue': active ? _day(9) : null,
};

Map<String, Object?> fdDoc({String id = 'fd1', int days = 214, bool matured = false}) => {
  'id': id,
  'name': 'Bank FD',
  'kind': 'fixed_deposit',
  'note': null,
  'units': null,
  'invested': 5000000,
  'value': 5180000,
  'gain': 180000,
  'gainPercent': 3.6,
  'valueUpdatedAt': null,
  'sip': null,
  'fd': {
    'principal': 5000000,
    'rateBps': 710,
    'startDay': '2026-03-12',
    'maturityDay': _day(days),
    'accrued': 180000,
    'maturityValue': 5355000,
    'termDays': 365,
    'daysToMaturity': matured ? 0 : days,
    'matured': matured,
  },
  'createdAt': '2026-03-12T00:00:00.000Z',
  'updatedAt': '2026-03-12T00:00:00.000Z',
};

/// A small in-memory server for `/api/integrations/holdings`, shaped like the real one.
class FakeHoldings {
  FakeHoldings({List<Map<String, Object?>>? holdings}) : holdings = holdings ?? [stockDoc(sip: sipDoc()), fdDoc()];
  final List<Map<String, Object?>> holdings;
  final calls = <({String method, String path, Object? body, String? key})>[];
  Object? failWith;

  /// Fails writes only; reads keep working.
  Object? failWrites;
  bool failOnce = false;
  int listCalls = 0;
  var _n = 100;

  static const base = '/api/integrations/holdings';

  List<({String method, String path, Object? body, String? key})> where(String method, [String? tail]) => [
    for (final c in calls)
      if (c.method == method && (tail == null || c.path.contains(tail))) c,
  ];

  Map<String, Object?> data() {
    final invested = holdings.fold<int>(0, (s, h) => s + (h['invested'] as int));
    final value = holdings.fold<int>(0, (s, h) => s + (h['value'] as int));
    final kinds = <String, List<Map<String, Object?>>>{};
    for (final h in holdings) {
      (kinds[h['kind']! as String] ??= []).add(h);
    }
    return {
      'holdings': [
        for (final h in holdings) {...h},
      ],
      'totals': {
        'count': holdings.length,
        'invested': invested,
        'value': value,
        'gain': value - invested,
        'gainPercent': invested == 0 ? null : ((value - invested) * 1000 / invested).round() / 10,
      },
      'byKind': [
        for (final e in kinds.entries)
          {
            'kind': e.key,
            'count': e.value.length,
            'invested': e.value.fold<int>(0, (s, h) => s + (h['invested'] as int)),
            'value': e.value.fold<int>(0, (s, h) => s + (h['value'] as int)),
            'gain': e.value.fold<int>(0, (s, h) => s + (h['gain'] as int)),
          },
      ],
      'upcomingSips': [
        for (final h in holdings)
          if (h['sip'] is Map && (h['sip']! as Map)['nextDue'] != null)
            {
              'holdingId': h['id'],
              'name': h['name'],
              'amount': (h['sip']! as Map)['amount'],
              'date': (h['sip']! as Map)['nextDue'],
            },
      ],
    };
  }

  Future<Object?> call(String method, String path, {Object? body, String? idempotencyKey}) async {
    calls.add((method: method, path: path, body: body, key: idempotencyKey));
    if (method != 'GET') {
      expect(idempotencyKey, isNotNull, reason: 'every write carries an idempotency key');
    }
    final w = method == 'GET' ? null : failWrites;
    if (w != null) {
      if (failOnce) failWrites = null;
      throw w;
    }
    final f = failWith;
    if (f != null) {
      if (failOnce) failWith = null;
      throw f;
    }
    final parts = path.split('/');
    final id = parts.length > 4 ? parts[4] : null;
    switch (method) {
      case 'GET':
        if (id == null) {
          listCalls++;
          return data();
        }
        if (id == 'sips') return {'sips': data()['upcomingSips']};
        return {
          ...holdings.firstWhere((h) => h['id'] == id),
          'history': [
            {'value': 1250000, 'at': '2026-10-20T10:00:00.000Z'},
            {'value': 1100000, 'at': '2026-09-20T10:00:00.000Z'},
          ],
        };
      case 'POST':
        if (path.endsWith('/value')) {
          final h = holdings.firstWhere((x) => x['id'] == id);
          final b = (body! as Map).cast<String, Object?>();
          final value = b['value'] as int? ?? 0;
          h['value'] = value;
          h['gain'] = value - (h['invested']! as int);
          return {...h};
        }
        final b = (body! as Map).cast<String, Object?>();
        final made = {
          ...stockDoc(
            id: 'n${_n++}',
            name: b['name']! as String,
            kind: b['kind']! as String,
            invested: (b['investedAmount'] as int?) ?? 0,
            value: (b['currentValue'] as int?) ?? (b['investedAmount'] as int?) ?? 0,
          ),
        };
        holdings.add(made);
        return {...made};
      case 'PATCH':
        final h = holdings.firstWhere((x) => x['id'] == id);
        final b = (body! as Map).cast<String, Object?>();
        if (b.containsKey('name')) h['name'] = b['name'];
        if (b.containsKey('note')) h['note'] = b['note'];
        if (b.containsKey('units')) h['units'] = b['units'];
        if (b.containsKey('investedAmount')) h['invested'] = b['investedAmount'];
        return {...h};
      default:
        holdings.removeWhere((x) => x['id'] == id);
        return {'id': id, 'deleted': true};
    }
  }
}

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

Widget app(
  FakeHoldings server, {
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool noAnimations = false,
  bool hidden = false,
  Widget screen = const InvestmentsScreen(),
}) => harness(
  screen: screen,
  brightness: brightness,
  textScale: scale,
  disableAnimations: noAnimations,
  native: FakeNative(),
  extra: [
    holdingsApiProvider.overrideWithValue(HoldingsApi(server.call)),
    if (hidden) balanceHiddenProvider.overrideWith(() => _Hidden()),
  ],
);

Future<void> afterSheetCloses(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pumpAndSettle();
}

Future<void> open(
  WidgetTester tester,
  FakeHoldings s, {
  double scale = 1,
  Brightness b = Brightness.light,
  bool hidden = false,
}) async {
  usePhone(tester, logical: const Size(360, 2400));
  await tester.pumpWidget(app(s, scale: scale, brightness: b, hidden: hidden));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => Haptics.onPlay = (_) {});
  tearDown(() => Haptics.onPlay = null);

  group('models and words', () {
    test('a holding keeps what the server computed', () {
      final h = Holding.fromJson(stockDoc(sip: sipDoc(), note: 'long term'));
      expect(
        (h.name, h.kind, h.invested, h.value, h.gain, h.gainPercent),
        ('Infosys', HoldingKind.stock, 1000000, 1250000, 250000, 25.0),
      );
      expect(h.units, '10.5');
      expect(h.note, 'long term');
      expect(h.sip!.dayOfMonth, 5);
      expect(h.sip!.active, isTrue);
      expect(h.sip!.nextDue, isNotNull);
      expect(h.fd, isNull);
      expect(h.valueUpdatedAt, isNotNull);
    });

    test('a deposit carries its terms and no units', () {
      final h = Holding.fromJson(fdDoc());
      expect(h.isDeposit, isTrue);
      expect(h.fd!.rateBps, 710);
      expect(h.fd!.ratePercent, 7.1);
      expect((h.fd!.accrued, h.fd!.maturityValue, h.fd!.daysToMaturity), (180000, 5355000, 214));
      expect(h.units, isNull);
    });

    test('percent stays null when nothing is invested; an unknown kind is other', () {
      final h = Holding.fromJson({...stockDoc(invested: 0, value: 0), 'kind': 'crypto'});
      expect(h.gainPercent, isNull);
      expect(h.kind, HoldingKind.other);
    });

    test('a holding missing its name, id or amounts is a bad response', () {
      for (final bad in [
        {...stockDoc(), 'name': null},
        {...stockDoc(), 'id': null},
        {...stockDoc(), 'value': 'x'},
        {...stockDoc(), 'invested': null},
        {
          ...stockDoc(),
          'sip': {'amount': 1},
        },
      ]) {
        expect(() => Holding.fromJson(bad), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'BAD_RESPONSE')));
      }
    });

    test('the list reads totals, kinds and upcoming SIPs; without totals they are added up', () {
      final r = HoldingsResult.fromJson(FakeHoldings().data());
      expect((r.holdings.length, r.totals.count, r.totals.value, r.totals.invested), (2, 2, 6430000, 6000000));
      expect(r.byKind.map((k) => k.kind), [HoldingKind.stock, HoldingKind.fixedDeposit]);
      expect(r.upcomingSips.single.name, 'Infosys');
      final bare = HoldingsResult.fromJson({
        'holdings': [stockDoc(), stockDoc(id: 'h2', invested: 1000000, value: 900000)],
      });
      expect((bare.totals.value, bare.totals.gain, bare.totals.gainPercent), (2150000, 150000, 7.5));
      expect(() => HoldingsResult.fromJson({'holdings': 'x'}), throwsA(isA<ApiException>()));
    });

    test('gain lines say the direction in words and symbol, and drop the percent when unknown', () {
      expect(gainLine(250000, 25.0), '+₹2,500 (25%)');
      expect(gainLine(-30000, 2.5), '−₹300 (2.5%)');
      expect(gainLine(0, null), 'No gain or loss');
      expect(gainLine(5000, null), '+₹50');
      expect(gainLine(250000, 25.0, hidden: true), '+•••• (25%)');
      expect(gainSpoken(250000, 12.4), 'up 2,500 rupees, 12.4 percent');
      expect(gainSpoken(-100, null, hidden: true), 'down, amount hidden');
    });

    test('maturity, SIP and rate lines', () {
      final fd = HoldingFd.fromJson((fdDoc()['fd']! as Map).cast());
      expect(maturityLine(fd), 'Matures in 214 days');
      expect(maturityLine(HoldingFd.fromJson((fdDoc(days: 1)['fd']! as Map).cast())), 'Matures tomorrow');
      expect(maturityLine(HoldingFd.fromJson((fdDoc(days: 0)['fd']! as Map).cast())), 'Matures today');
      expect(
        maturityLine(HoldingFd.fromJson((fdDoc(days: -3, matured: true)['fd']! as Map).cast())),
        startsWith('Matured on '),
      );
      expect(rateLabel(710), '7.1%');
      expect(rateLabel(725), '7.25%');
      expect(rateLabel(800), '8%');
      expect(ordinal(1), '1st');
      expect(ordinal(22), '22nd');
      expect(ordinal(11), '11th');
      final sip = HoldingSip.fromJson(sipDoc());
      expect(sipLine(sip, now: DateTime.now()), startsWith('SIP ₹5,000 on the 5th, next '));
      expect(sipLine(HoldingSip.fromJson(sipDoc(active: false))), 'SIP ₹5,000 on the 5th, paused');
      expect(sipLine(sip, hidden: true), startsWith('SIP •••• on the 5th'));
    });

    test('units and price checks, and the price times units hint', () {
      expect(validUnits('10.5'), isTrue);
      expect(validUnits('0.000001'), isTrue);
      expect(validUnits('0'), isFalse);
      expect(validUnits('1.1234567'), isFalse);
      expect(validUnits(''), isFalse);
      // The server keeps at most 1,000,000,000 units.
      expect(validUnits('1000000000'), isTrue);
      expect(validUnits('1000000000.000000'), isTrue);
      expect(validUnits('1000000000.000001'), isFalse);
      expect(validUnits('1000000001'), isFalse);
      expect(validUnits('999999999.999999'), isTrue);
      expect(validPrice('1850.25'), isTrue);
      expect(validPrice('1.12345'), isFalse);
      expect(trimUnits('12.500000'), '12.5');
      expect(trimUnits('12.000000'), '12');
      expect(previewTotal('10.5', '1850.25'), 1942763);
      expect(previewTotal('0.5', '0.0001'), 0);
      expect(previewTotal('x', '1'), isNull);
      expect(parseRateBps('7.1'), 710);
      expect(parseRateBps('7.25'), 725);
      expect(parseRateBps('0'), 0, reason: 'a deposit can earn nothing');
      expect(parseRateBps('101'), isNull);
      expect(parseRateBps('7.123'), isNull);
      expect(parseHoldingMoney('0'), 0);
      expect(parseHoldingMoney('1,250.5'), 125050);
      expect(parseHoldingMoney('abc'), isNull);
    });

    test('errors are plain words by the server codes, and never its text', () {
      String say(ApiException e) => holdingErrorText(e);
      ApiException err(String code, {int status = 400, String? ec}) => ApiException(
        code: code,
        message: 'raw server text',
        status: status,
        details: ec == null ? null : {'errorCode': ec},
      );
      // A zod flatten, as the web sends it for a refused deposit: no errorCode, the reasons in fieldErrors.
      ApiException refused(List<String> fd, {List<String>? name}) => ApiException(
        code: 'VALIDATION_ERROR',
        message: 'Holding data is invalid',
        status: 400,
        details: {
          'formErrors': <Object>[],
          'fieldErrors': {'fd': fd, 'name': ?name},
        },
      );
      expect(say(err('NOT_FOUND', status: 404)), isNot(contains('raw')));
      expect(say(err('NOT_FOUND', status: 404, ec: 'HOLDING_NOT_FOUND')), contains('no longer exists'));
      expect(say(const ApiException(code: 'NOT_FOUND_ROUTE', message: '', status: 404)), contains('Update the server'));
      expect(say(err('CONFLICT', status: 409, ec: 'HOLDING_LIMIT')), contains('500'));
      // The base currency refusal: the top-level code is BASE_CURRENCY_ONLY_TWO_DECIMALS, details.errorCode
      // UNSUPPORTED_BASE_CURRENCY. Either alone says it.
      expect(say(err('BASE_CURRENCY_ONLY_TWO_DECIMALS', ec: 'UNSUPPORTED_BASE_CURRENCY')), contains('two decimals'));
      expect(say(err('BASE_CURRENCY_ONLY_TWO_DECIMALS')), contains('two decimals'));
      expect(say(err('VALIDATION_ERROR', ec: 'UNSUPPORTED_BASE_CURRENCY')), contains('two decimals'));
      expect(say(err('VALIDATION_ERROR', ec: 'NOT_ALLOWED')), contains("can't be changed"));
      expect(say(err('VALIDATION_ERROR', ec: 'UNITS_REQUIRED')), contains('units'));
      expect(say(err('VALIDATION_ERROR', ec: 'VALUE_NOT_SETTABLE')), contains('fixed deposit'));
      // Each deposit reason has its own plain words (the server's strings from its deposit schema).
      expect(say(refused(['Maturity must be after the start'])), 'The maturity date has to be after the start date.');
      expect(
        say(refused(['A deposit can run for at most 50 years'])),
        startsWith('A deposit can run for at most 50 years.'),
      );
      expect(
        say(refused(['The deposit would be worth more than can be kept at maturity'])),
        startsWith('This deposit would be worth more than can be kept at maturity.'),
      );
      expect(
        say(refused(['Maturity must be after the start', 'A deposit can run for at most 50 years'])),
        contains('50 years'),
      );
      // Nothing is called "too large" without that reason.
      expect(say(err('VALIDATION_ERROR')), isNot(contains('too large')));
      expect(say(err('VALIDATION_ERROR')), isNot(contains('worth more')));
      expect(say(refused(['Enter a valid date as YYYY-MM-DD'])), isNot(contains('worth more')));
      expect(say(refused(['Enter a valid date as YYYY-MM-DD'])), contains("didn't go through"));
      expect(say(err('NETWORK')), contains("Couldn't reach"));
    });

    test('a deposit is checked before Save for the three things the server refuses', () {
      final start = DateTime(2026, 1, 1);
      String? problem({int principal = 5000000, int bps = 710, DateTime? end}) =>
          depositProblem(principal: principal, rateBps: bps, start: start, maturity: end ?? DateTime(2027, 1, 1));
      expect(problem(), isNull);
      expect(problem(end: start), contains('after the start'));
      expect(problem(end: DateTime(2025, 12, 31)), contains('after the start'));
      // 50 years is 18,250 days: exactly that is fine, one more day is not.
      expect(problem(end: start.add(const Duration(days: 365 * 50))), isNull);
      expect(problem(end: start.add(const Duration(days: 365 * 50 + 1))), contains('at most 50 years'));
      // Principal plus interest over 1e13 minor units.
      expect(problem(principal: 10000000000000, bps: 0), isNull);
      expect(
        problem(principal: 10000000000000, bps: 1),
        contains('worth more'),
        reason: 'any interest passes the limit',
      );
      expect(problem(principal: 10000000000000, bps: 710), contains('worth more than can be kept'));
      expect(problem(principal: 9999999999999, bps: 10000, end: DateTime(2027, 1, 1)), contains('worth more'));
      expect(
        daysBetween(DateTime(2026, 3, 28), DateTime(2026, 3, 30)),
        2,
        reason: 'calendar days across a clock change',
      );
      // Interest is rounded half up, as the server counts it: 100 * 5% for 73 days is 1.00 exactly.
      expect(simpleInterestMinor(100, 500, 73), BigInt.one);
      expect(simpleInterestMinor(1, 1, 1), BigInt.zero);
    });

    test('the gain percent worked from the holdings rounds half away from zero in whole numbers', () {
      HoldingTotals of(int invested, int value) =>
          HoldingTotals.of([Holding.fromJson(stockDoc(invested: invested, value: value))]);
      expect(of(3, 4).gainPercent, 33.3);
      expect(of(200, 201).gainPercent, 0.5);
      expect(of(3, 2).gainPercent, -33.3);
      expect(of(8, 7).gainPercent, -12.5);
      expect(of(1000000000000000, 1000000000000001).gainPercent, 0.0);
    });
  });

  group('api requests', () {
    test('a stock goes out with its amounts, units and SIP; a missing current value is left to the server', () async {
      final s = FakeHoldings();
      await HoldingsApi(s.call).create(
        name: 'Infosys',
        kind: HoldingKind.stock,
        units: '10.5',
        invested: 1000000,
        sip: SipInput(amount: 500000, dayOfMonth: 5, startDay: DateTime(2026, 1, 5)),
        idempotencyKey: 'k1',
      );
      final c = s.where('POST').single;
      expect(c.path, '/api/integrations/holdings');
      expect(c.key, 'k1');
      expect(c.body, {
        'name': 'Infosys',
        'kind': 'stock',
        'units': '10.5',
        'investedAmount': 1000000,
        'sip': {'amount': 500000, 'dayOfMonth': 5, 'startDay': '2026-01-05', 'active': true},
      });
    });

    test('a deposit sends only its terms: no units, invested, value or SIP', () async {
      final s = FakeHoldings();
      await HoldingsApi(s.call).create(
        name: 'Bank FD',
        kind: HoldingKind.fixedDeposit,
        units: '5',
        invested: 1,
        currentValue: 2,
        sip: SipInput(amount: 1, dayOfMonth: 1, startDay: DateTime(2026, 1, 1)),
        fd: FdInput(
          principal: 5000000,
          rateBps: 710,
          startDay: DateTime(2026, 3, 12),
          maturityDay: DateTime(2027, 3, 12),
        ),
        idempotencyKey: 'k',
      );
      expect(s.where('POST').single.body, {
        'name': 'Bank FD',
        'kind': 'fixed_deposit',
        'fd': {'principal': 5000000, 'rateBps': 710, 'startDay': '2026-03-12', 'maturityDay': '2027-03-12'},
      });
    });

    test('an edit sends only what changed, and clears with null', () async {
      final s = FakeHoldings();
      final api = HoldingsApi(s.call);
      await api.update('h1', name: 'Infy', idempotencyKey: 'a');
      await api.update('h1', clearNote: true, clearUnits: true, clearSip: true, idempotencyKey: 'b');
      await api.update('h1', invested: 5, units: '2', idempotencyKey: 'c');
      expect(s.where('PATCH')[0].body, {'name': 'Infy'});
      expect(s.where('PATCH')[1].body, {'note': null, 'units': null, 'sip': null});
      expect(s.where('PATCH')[2].body, {'units': '2', 'investedAmount': 5});
      expect(s.where('PATCH').every((c) => c.path.endsWith('/h1')), isTrue);
    });

    test('a value is a total or a price, to the value route; archive is a delete; sips and detail read', () async {
      final s = FakeHoldings();
      final api = HoldingsApi(s.call);
      await api.setValue('h1', value: 99, idempotencyKey: 'a');
      await api.setValue('h1', price: '1850.25', idempotencyKey: 'b');
      expect(s.where('POST')[0].body, {'value': 99});
      expect(s.where('POST')[1].body, {'price': '1850.25'});
      expect(s.where('POST').every((c) => c.path.endsWith('/h1/value')), isTrue);
      expect((await api.sips()).single.name, 'Infosys');
      await api.archive('h1', idempotencyKey: 'c');
      expect(s.where('DELETE').single.path, endsWith('/holdings/h1'));
      final d = await api.detail('fd1');
      expect(d.holding.name, 'Bank FD');
      expect(d.history.length, 2);
      expect(d.history.first.value, 1250000);
      expect(d.history.first.at, isNotNull);
    });
  });

  group('screen', () {
    for (final (b, scale) in variants) {
      testWidgets('shows the hero, kinds, SIPs and cards in $b at ${scale}x', (tester) async {
        final s = FakeHoldings();
        await open(tester, s, scale: scale, b: b);
        expect(find.text('Investments'), findsWidgets);
        expect(find.text('Worth now'), findsOneWidget);
        expect(find.text('₹64,300'), findsOneWidget);
        expect(find.text('Invested'), findsOneWidget);
        expect(find.text('₹60,000'), findsOneWidget);
        expect(find.textContaining('+₹4,300 (7.2%)'), findsWidgets);
        expect(find.text('By kind'), findsOneWidget);
        expect(find.text('SIPs coming up'), findsOneWidget);
        expect(find.text('Infosys'), findsWidgets);
        expect(find.text('Bank FD'), findsOneWidget);
        expect(find.text('Matures in 214 days'), findsOneWidget);
        expect(find.textContaining('SIP ₹5,000 on the 5th'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.textContaining('Do not add it here too'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.textContaining('Do not add it here too'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the large title stays on one line at 200% text instead of breaking inside the word', (tester) async {
      await open(tester, FakeHoldings(), scale: 2);
      final h = tester.getSize(find.text('Investments').first).height;
      // Two lines of the 200% title would be well over this; one line, shrunk to fit, is under it.
      expect(h, lessThan(110));
    });

    testWidgets('a loss is red with its word and symbol, not colour alone', (tester) async {
      final s = FakeHoldings(holdings: [stockDoc(invested: 1000000, value: 800000, units: null)]);
      await open(tester, s);
      expect(find.text('Loss'), findsOneWidget);
      expect(find.textContaining('−₹2,000 (20%)'), findsWidgets);
      expect(find.byType(GainText), findsWidgets);
    });

    testWidgets('hidden balances mask every amount', (tester) async {
      await open(tester, FakeHoldings(), hidden: true);
      expect(find.text('₹64,300'), findsNothing);
      expect(find.text('₹60,000'), findsNothing);
      expect(find.textContaining('₹'), findsNothing);
      expect(find.text('••••'), findsWidgets);
    });

    testWidgets('empty: an invitation with the double count warning and one action', (tester) async {
      final s = FakeHoldings(holdings: []);
      await open(tester, s);
      expect(find.text('No investments yet'), findsOneWidget);
      expect(find.text('Add an investment'), findsOneWidget);
      expect(find.textContaining('Do not add it here too'), findsOneWidget);
      await tester.tap(find.text('Add an investment'));
      await tester.pumpAndSettle();
      expect(find.text('New investment'), findsOneWidget);
    });

    testWidgets('an older server says to update it and offers Try again', (tester) async {
      final s = FakeHoldings()..failWith = const ApiException(code: 'BAD_RESPONSE', message: '', status: 404);
      await open(tester, s);
      expect(find.textContaining('Update the server'), findsOneWidget);
      s.failWith = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Worth now'), findsOneWidget);
    });

    testWidgets('another failure shows the reason and a retry', (tester) async {
      final s = FakeHoldings()..failWith = const ApiException(code: 'NETWORK', message: '');
      await open(tester, s);
      expect(find.textContaining("Couldn't reach the server"), findsOneWidget);
      s.failWith = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Worth now'), findsOneWidget);
    });

    testWidgets('one kind: no breakdown bar; no SIPs: no section', (tester) async {
      await open(tester, FakeHoldings(holdings: [stockDoc(units: null)]));
      expect(find.text('By kind'), findsNothing);
      expect(find.text('SIPs coming up'), findsNothing);
    });
  });

  group('add', () {
    Future<void> openAdd(WidgetTester tester, FakeHoldings s) async {
      await open(tester, s);
      await tester.tap(find.byTooltip('Add an investment'));
      await tester.pumpAndSettle();
    }

    testWidgets('a stock: the button waits for the name and amount, then sends one request with one key', (
      tester,
    ) async {
      final s = FakeHoldings(holdings: []);
      await openAdd(tester, s);
      final button = find.widgetWithText(FilledButton, 'Add investment');
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      expect(find.textContaining('Do not add it here too'), findsWidgets);
      await tester.enterText(find.byKey(const ValueKey('holding-amount')), '10000');
      await tester.enterText(find.byKey(const ValueKey('holding-name')), 'Infosys');
      await tester.enterText(find.byKey(const ValueKey('holding-units')), '10.5');
      await tester.enterText(find.byKey(const ValueKey('holding-current')), '12500');
      await tester.pump();
      expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
      await tester.tap(button);
      await tester.pump();
      await afterSheetCloses(tester);
      final post = s.where('POST').single;
      expect(post.body, {
        'name': 'Infosys',
        'kind': 'stock',
        'units': '10.5',
        'investedAmount': 1000000,
        'currentValue': 1250000,
      });
      expect(post.key, isNotEmpty);
      expect(find.text('Added Infosys'), findsOneWidget);
      expect(find.text('Infosys'), findsOneWidget);
    });

    testWidgets('units with seven decimals stop the button', (tester) async {
      final s = FakeHoldings(holdings: []);
      await openAdd(tester, s);
      await tester.enterText(find.byKey(const ValueKey('holding-amount')), '100');
      await tester.enterText(find.byKey(const ValueKey('holding-name')), 'Gold');
      await tester.enterText(find.byKey(const ValueKey('holding-units')), '1.1234567');
      await tester.pump();
      expect(
        (tester.widget<TextField>(find.byKey(const ValueKey('holding-units'))).controller!.text),
        isNot('1.1234567'),
        reason: 'the field refuses a seventh decimal',
      );
    });

    testWidgets('a SIP reminder needs an amount and a day, and goes out with the start date', (tester) async {
      final s = FakeHoldings(holdings: []);
      await openAdd(tester, s);
      await tester.tap(find.text('Mutual fund'));
      await tester.pump();
      await tester.enterText(find.byKey(const ValueKey('holding-amount')), '5000');
      await tester.enterText(find.byKey(const ValueKey('holding-name')), 'Index fund');
      final button = find.widgetWithText(FilledButton, 'Add investment');
      await tester.ensureVisible(find.byKey(const ValueKey('holding-sip-on')));
      await tester.tap(find.byKey(const ValueKey('holding-sip-on')));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(button).onPressed, isNull, reason: 'a SIP with no amount or day is not valid');
      await tester.enterText(find.byKey(const ValueKey('holding-sip-amount')), '500');
      await tester.enterText(find.byKey(const ValueKey('holding-sip-day')), '32');
      await tester.pump();
      expect(find.text('Pick a day of the month from 1 to 31.'), findsOneWidget);
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      await tester.enterText(find.byKey(const ValueKey('holding-sip-day')), '5');
      await tester.pump();
      await tester.tap(button);
      await tester.pump();
      await afterSheetCloses(tester);
      final body = s.where('POST').single.body! as Map;
      expect(body['kind'], 'mutual_fund');
      final sip = body['sip']! as Map;
      expect((sip['amount'], sip['dayOfMonth'], sip['active']), (50000, 5, true));
      expect(sip['startDay'], matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
    });

    testWidgets('a fixed deposit asks for principal, rate and dates, and sends only those', (tester) async {
      final s = FakeHoldings(holdings: []);
      await openAdd(tester, s);
      await tester.tap(find.text('Fixed deposit'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('holding-units')), findsNothing);
      expect(find.byKey(const ValueKey('holding-current')), findsNothing);
      expect(find.byKey(const ValueKey('holding-sip-on')), findsNothing);
      await tester.enterText(find.byKey(const ValueKey('holding-amount')), '50000');
      await tester.enterText(find.byKey(const ValueKey('holding-name')), 'Bank FD');
      await tester.enterText(find.byKey(const ValueKey('holding-rate')), '7.1');
      final button = find.widgetWithText(FilledButton, 'Add investment');
      await tester.pump();
      expect(tester.widget<FilledButton>(button).onPressed, isNull, reason: 'no maturity date yet');
      await tester.ensureVisible(find.byKey(const ValueKey('holding-fd-end')));
      await tester.tap(find.byKey(const ValueKey('holding-fd-end')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
      await tester.tap(button);
      await tester.pump();
      await afterSheetCloses(tester);
      final body = s.where('POST').single.body! as Map;
      expect(body.keys.toSet(), {'name', 'kind', 'fd'});
      final fd = body['fd']! as Map;
      expect((fd['principal'], fd['rateBps']), (5000000, 710));
      expect(DateTime.parse(fd['maturityDay']! as String).isAfter(DateTime.parse(fd['startDay']! as String)), isTrue);
    });

    testWidgets('a refusal keeps the sheet, says why, and the next try is a new action with a new key', (tester) async {
      final s = FakeHoldings(holdings: []);
      await openAdd(tester, s);
      s
        ..failWrites = const ApiException(
          code: 'CONFLICT',
          message: 'raw',
          status: 409,
          details: {'errorCode': 'HOLDING_LIMIT'},
        )
        ..failOnce = true;
      await tester.enterText(find.byKey(const ValueKey('holding-amount')), '100');
      await tester.enterText(find.byKey(const ValueKey('holding-name')), 'Gold');
      await tester.pump();
      final button = find.widgetWithText(FilledButton, 'Add investment');
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.textContaining('limit of 500'), findsOneWidget);
      expect(find.text('New investment'), findsOneWidget);
      await tester.tap(button);
      await tester.pump();
      await afterSheetCloses(tester);
      final posts = s.where('POST');
      expect(posts.length, 2);
      expect(posts[0].key, isNot(posts[1].key), reason: 'the server answered, so its key is spent');
      expect(find.text('Added Gold'), findsOneWidget);
    });

    testWidgets('no answer at all (no connection) keeps the key, so the retry is applied once', (tester) async {
      final s = FakeHoldings(holdings: []);
      await openAdd(tester, s);
      s
        ..failWrites = const ApiException(code: 'NETWORK', message: '')
        ..failOnce = true;
      await tester.enterText(find.byKey(const ValueKey('holding-amount')), '100');
      await tester.enterText(find.byKey(const ValueKey('holding-name')), 'Gold');
      await tester.pump();
      final button = find.widgetWithText(FilledButton, 'Add investment');
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.textContaining("Couldn't reach the server"), findsOneWidget);
      await tester.tap(button);
      await tester.pump();
      await afterSheetCloses(tester);
      final posts = s.where('POST');
      expect(posts.length, 2);
      expect(posts[0].key, posts[1].key, reason: 'a retry after a lost answer is the same action');
    });

    testWidgets(
      'the two-decimal base currency refusal is said plainly (top-level code, errorCode UNSUPPORTED_BASE_CURRENCY)',
      (tester) async {
        final s = FakeHoldings(holdings: []);
        await openAdd(tester, s);
        s.failWrites = const ApiException(
          code: 'BASE_CURRENCY_ONLY_TWO_DECIMALS',
          message: 'raw',
          status: 400,
          details: {'errorCode': 'UNSUPPORTED_BASE_CURRENCY'},
        );
        await tester.enterText(find.byKey(const ValueKey('holding-amount')), '100');
        await tester.enterText(find.byKey(const ValueKey('holding-name')), 'Gold');
        await tester.pump();
        await tester.tap(find.widgetWithText(FilledButton, 'Add investment'));
        await tester.pumpAndSettle();
        expect(find.textContaining("doesn't use two decimals"), findsOneWidget);
        expect(find.textContaining('raw'), findsNothing);
      },
    );

    testWidgets('a name is at most 60 characters, as the server keeps it', (tester) async {
      final s = FakeHoldings(holdings: []);
      await openAdd(tester, s);
      await tester.enterText(find.byKey(const ValueKey('holding-amount')), '100');
      await tester.enterText(find.byKey(const ValueKey('holding-name')), 'x' * 80);
      await tester.pump();
      final name = tester.widget<TextField>(find.byKey(const ValueKey('holding-name'))).controller!.text;
      expect(name.length, 60);
    });
  });

  group('open, update value, edit, archive', () {
    testWidgets('tapping a card opens its figures and recent values', (tester) async {
      final s = FakeHoldings();
      await open(tester, s);
      await tester.tap(find.byType(HoldingCard).first);
      await tester.pumpAndSettle();
      expect(find.text('Units'), findsOneWidget);
      expect(find.text('10.5'), findsOneWidget);
      expect(find.text('Recent values'), findsOneWidget);
      expect(find.byKey(const ValueKey('holding-update-value')), findsOneWidget);
    });

    testWidgets('a deposit has no Update value, and shows its interest and maturity', (tester) async {
      final s = FakeHoldings();
      await open(tester, s);
      await tester.tap(find.byType(HoldingCard).last);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('holding-update-value')), findsNothing);
      expect(find.text('Interest so far'), findsOneWidget);
      expect(find.text('Value at maturity'), findsOneWidget);
      expect(find.text('7.1% a year'), findsOneWidget);
    });

    testWidgets('update the total value', (tester) async {
      final s = FakeHoldings();
      await open(tester, s);
      await tester.tap(find.byType(HoldingCard).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('holding-update-value')));
      await tester.pumpAndSettle();
      expect(find.text('Update value'), findsWidgets);
      await tester.enterText(find.byKey(const ValueKey('holding-total')), '15000');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Update value'));
      await tester.pump();
      await afterSheetCloses(tester);
      final c = s.where('POST', '/h1/value').single;
      expect(c.body, {'value': 1500000});
      expect(c.key, isNotEmpty);
      expect(find.text('Updated Infosys'), findsOneWidget);
    });

    testWidgets('update by price per unit shows the total it comes to, and sends the price as text', (tester) async {
      final s = FakeHoldings();
      await open(tester, s);
      await tester.tap(find.byType(HoldingCard).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('holding-update-value')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Price per unit'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('holding-price')), '1850.25');
      await tester.pump();
      expect(find.textContaining('About ₹19,427.63 in total'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Update value'));
      await tester.pump();
      await afterSheetCloses(tester);
      expect(s.where('POST', '/h1/value').single.body, {'price': '1850.25'});
    });

    testWidgets('no units: no price mode; a server answer of UNITS_REQUIRED is said in words', (tester) async {
      final s = FakeHoldings(holdings: [stockDoc(units: null)]);
      await open(tester, s);
      await tester.tap(find.byType(HoldingCard).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('holding-update-value')));
      await tester.pumpAndSettle();
      expect(find.text('Price per unit'), findsNothing);
      s.failWith = const ApiException(
        code: 'VALIDATION_ERROR',
        message: 'raw',
        status: 400,
        details: {'errorCode': 'UNITS_REQUIRED'},
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Update value'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Add the number of units'), findsOneWidget);
    });

    testWidgets('edit sends only what changed', (tester) async {
      final s = FakeHoldings();
      await open(tester, s);
      await tester.tap(find.byType(HoldingCard).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('holding-edit')));
      await tester.pumpAndSettle();
      expect(find.text('Edit investment'), findsOneWidget);
      expect(find.byKey(const ValueKey('holding-current')), findsNothing, reason: 'value is set from its own sheet');
      await tester.enterText(find.byKey(const ValueKey('holding-name')), 'Infosys Ltd');
      await tester.enterText(find.byKey(const ValueKey('holding-note')), 'core');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();
      await afterSheetCloses(tester);
      final patch = s.where('PATCH').single;
      expect(patch.path, endsWith('/h1'));
      expect(patch.body, {'name': 'Infosys Ltd', 'note': 'core'});
      expect(find.text('Saved Infosys Ltd'), findsOneWidget);
    });

    testWidgets('switching a SIP off in an edit clears it with null', (tester) async {
      final s = FakeHoldings();
      await open(tester, s);
      await tester.tap(find.byType(HoldingCard).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('holding-edit')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('holding-sip-on')));
      await tester.tap(find.byKey(const ValueKey('holding-sip-on')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();
      await afterSheetCloses(tester);
      expect(s.where('PATCH').single.body, {'sip': null});
    });

    testWidgets('saving an edit with nothing changed sends nothing', (tester) async {
      final s = FakeHoldings();
      await open(tester, s);
      await tester.tap(find.byType(HoldingCard).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('holding-edit')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(s.where('PATCH'), isEmpty);
    });

    testWidgets('archive asks first, then removes the card; cancel leaves it', (tester) async {
      final s = FakeHoldings();
      await open(tester, s);
      await tester.tap(find.byType(HoldingCard).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('holding-archive')));
      await tester.pumpAndSettle();
      expect(findDialog, findsOneWidget);
      expect(find.textContaining('cannot be brought back'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(s.where('DELETE'), isEmpty);
      await tester.tap(find.byType(HoldingCard).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('holding-archive')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Archive').last);
      await tester.pumpAndSettle();
      final del = s.where('DELETE').single;
      expect(del.path, endsWith('/h1'));
      expect(del.key, isNotEmpty);
      expect(find.text('Archived Infosys'), findsOneWidget);
      expect(find.byType(HoldingCard), findsOneWidget);
    });

    testWidgets('a failed archive says why and keeps the card', (tester) async {
      final s = FakeHoldings();
      await open(tester, s);
      await tester.tap(find.byType(HoldingCard).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('holding-archive')));
      await tester.pumpAndSettle();
      s.failWith = const ApiException(code: 'NETWORK', message: '');
      await tester.tap(find.text('Archive').last);
      await tester.pumpAndSettle();
      expect(find.textContaining("Couldn't reach the server"), findsOneWidget);
      expect(find.byType(HoldingCard), findsNWidgets(2));
    });
  });

  group('hide balance', () {
    String fieldText(WidgetTester t, String key) => t.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;

    testWidgets('editing while hidden never draws the stored amounts, and an untouched amount stays as it was', (
      tester,
    ) async {
      final s = FakeHoldings();
      await open(tester, s, hidden: true);
      await tester.tap(find.byType(HoldingCard).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('holding-edit')));
      await tester.pumpAndSettle();
      expect(fieldText(tester, 'holding-amount'), isEmpty, reason: 'the invested figure is not drawn');
      await tester.ensureVisible(find.byKey(const ValueKey('holding-sip-amount')));
      expect(fieldText(tester, 'holding-sip-amount'), isEmpty, reason: 'nor the SIP amount');
      expect(find.text('••••'), findsWidgets, reason: 'dots stand in as the hint');
      expect(find.textContaining('10,000'), findsNothing);
      expect(find.textContaining('5,000'), findsNothing);
      // Save is on without retyping the amounts: only the name goes out.
      await tester.enterText(find.byKey(const ValueKey('holding-name')), 'Infosys Ltd');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();
      await afterSheetCloses(tester);
      expect(s.where('PATCH').single.body, {'name': 'Infosys Ltd'});
    });

    testWidgets('a typed amount replaces the hidden one', (tester) async {
      final s = FakeHoldings();
      await open(tester, s, hidden: true);
      await tester.tap(find.byType(HoldingCard).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('holding-edit')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('holding-amount')), '12000');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();
      await afterSheetCloses(tester);
      expect(s.where('PATCH').single.body, {'investedAmount': 1200000});
    });

    testWidgets('a deposit edited while hidden keeps its principal, and nothing of it is drawn', (tester) async {
      final s = FakeHoldings();
      await open(tester, s, hidden: true);
      await tester.tap(find.byType(HoldingCard).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('holding-edit')));
      await tester.pumpAndSettle();
      expect(fieldText(tester, 'holding-amount'), isEmpty);
      await tester.enterText(find.byKey(const ValueKey('holding-name')), 'Bank FD 2');
      await tester.pump();
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save')).onPressed, isNotNull);
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();
      await afterSheetCloses(tester);
      expect(s.where('PATCH').single.body, {'name': 'Bank FD 2'});
    });

    testWidgets('Update value while hidden starts empty with dots, and waits for a figure', (tester) async {
      final s = FakeHoldings();
      await open(tester, s, hidden: true);
      await tester.tap(find.byType(HoldingCard).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('holding-update-value')));
      await tester.pumpAndSettle();
      expect(fieldText(tester, 'holding-total'), isEmpty);
      expect(find.textContaining('12,500'), findsNothing);
      final save = find.widgetWithText(FilledButton, 'Update value');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.enterText(find.byKey(const ValueKey('holding-total')), '13000');
      await tester.pump();
      expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
    });

    testWidgets('units reveal wealth, so they are dots while hidden: card, detail, edit form and Update value', (
      tester,
    ) async {
      final s = FakeHoldings();
      await open(tester, s, hidden: true);
      expect(find.textContaining('10.5'), findsNothing);
      expect(find.text('Stock · •••• units'), findsOneWidget);
      await tester.tap(find.byType(HoldingCard).first);
      await tester.pumpAndSettle();
      expect(find.text('10.5'), findsNothing);
      expect(find.text('Units'), findsOneWidget);
      expect(find.text('••••'), findsWidgets);
      // The edit form: units start empty with dots, and left alone they are unchanged.
      await tester.tap(find.byKey(const ValueKey('holding-edit')));
      await tester.pumpAndSettle();
      expect(fieldText(tester, 'holding-units'), isEmpty);
      await tester.enterText(find.byKey(const ValueKey('holding-name')), 'Infosys Ltd');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();
      await afterSheetCloses(tester);
      expect(s.where('PATCH').single.body, {'name': 'Infosys Ltd'}, reason: 'units are not cleared by being masked');
      // Update value: the "Now" line.
      await tester.tap(find.byType(HoldingCard).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('holding-update-value')));
      await tester.pumpAndSettle();
      expect(find.textContaining('10.5'), findsNothing);
      expect(find.textContaining('•••• units'), findsWidgets);
    });

    testWidgets('typing units while hidden replaces them', (tester) async {
      final s = FakeHoldings();
      await open(tester, s, hidden: true);
      await tester.tap(find.byType(HoldingCard).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('holding-edit')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('holding-units')), '12');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();
      await afterSheetCloses(tester);
      expect(s.where('PATCH').single.body, {'units': '12'});
    });

    testWidgets('not hidden: the edit form still shows what is saved', (tester) async {
      final s = FakeHoldings();
      await open(tester, s);
      await tester.tap(find.byType(HoldingCard).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('holding-edit')));
      await tester.pumpAndSettle();
      expect(fieldText(tester, 'holding-amount'), '10000');
    });
  });

  group('boundaries', () {
    testWidgets('price mode: a total over the limit keeps Update value off', (tester) async {
      final s = FakeHoldings(holdings: [stockDoc(units: '1000000000')]);
      await open(tester, s);
      await tester.tap(find.byType(HoldingCard).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('holding-update-value')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Price per unit'));
      await tester.pumpAndSettle();
      final save = find.widgetWithText(FilledButton, 'Update value');
      // 1e9 units at 99,999,999 each is 9.9e16 minor units, far over 1e13.
      await tester.enterText(find.byKey(const ValueKey('holding-price')), '99999999');
      await tester.pump();
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      // 1e9 units at 100 each is exactly 1e13 minor units: allowed. At 100.0001 it is over.
      await tester.enterText(find.byKey(const ValueKey('holding-price')), '100');
      await tester.pump();
      expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
      await tester.enterText(find.byKey(const ValueKey('holding-price')), '100.0001');
      await tester.pump();
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
    });

    test('which answers spend a key', () {
      ApiException e(String code, int? status) => ApiException(code: code, message: '', status: status);
      expect(keyIsSpent(e('VALIDATION_ERROR', 400)), isTrue);
      expect(keyIsSpent(e('CONFLICT', 409)), isTrue);
      expect(keyIsSpent(e('NOT_FOUND', 404)), isTrue);
      expect(keyIsSpent(e('INTERNAL_ERROR', 500)), isFalse);
      expect(keyIsSpent(e('INTERNAL_ERROR', 503)), isFalse);
      expect(keyIsSpent(e('IDEMPOTENCY_CONFLICT', 409)), isFalse, reason: 'still being applied');
      expect(keyIsSpent(e('NETWORK', null)), isFalse);
      expect(keyIsSpent(Exception('x')), isFalse);
    });

    test('the price times units hint at the limit', () {
      expect(previewTotal('1000000000', '100'), 10000000000000);
      expect(previewTotal('1000000000', '100.0001'), isNull);
      expect(previewTotal('0.000001', '0.0001'), 0);
    });

    testWidgets('units are capped at a billion in the field and in the check', (tester) async {
      final s = FakeHoldings(holdings: []);
      usePhone(tester, logical: const Size(360, 2400));
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add an investment'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('holding-amount')), '100');
      await tester.enterText(find.byKey(const ValueKey('holding-name')), 'Penny');
      final button = find.widgetWithText(FilledButton, 'Add investment');
      await tester.enterText(find.byKey(const ValueKey('holding-units')), '1000000000');
      await tester.pump();
      expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
      await tester.enterText(find.byKey(const ValueKey('holding-units')), '1000000001');
      await tester.pump();
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
    });

    testWidgets('a deposit with a maturity before the start says so before Save', (tester) async {
      final s = FakeHoldings(holdings: []);
      usePhone(tester, logical: const Size(360, 2400));
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add an investment'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fixed deposit').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('holding-amount')), '50000');
      await tester.enterText(find.byKey(const ValueKey('holding-name')), 'Bank FD');
      await tester.enterText(find.byKey(const ValueKey('holding-rate')), '7.1');
      await tester.ensureVisible(find.byKey(const ValueKey('holding-fd-end')));
      await tester.tap(find.byKey(const ValueKey('holding-fd-end')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      final button = find.widgetWithText(FilledButton, 'Add investment');
      expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
      // Move the maturity back to a day before the start, in the picker's typed-date mode.
      await tester.tap(find.byKey(const ValueKey('holding-fd-end')));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '01/01/2020');
      await tester.pump();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('The maturity date has to be after the start date.'), findsOneWidget);
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
    });
  });

  group('archive keys', () {
    Future<void> tapArchive(WidgetTester tester) async {
      await tester.tap(find.byType(HoldingCard).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('holding-archive')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Archive').last);
      await tester.pumpAndSettle();
    }

    testWidgets('a retry after a lost answer carries the same key', (tester) async {
      final s = FakeHoldings();
      await open(tester, s);
      s
        ..failWrites = const ApiException(code: 'NETWORK', message: '')
        ..failOnce = true;
      await tapArchive(tester);
      expect(find.textContaining("Couldn't reach the server"), findsOneWidget);
      await tapArchive(tester);
      final dels = s.where('DELETE');
      expect(dels.length, 2);
      expect(dels[0].key, dels[1].key);
      expect(find.text('Archived Infosys'), findsOneWidget);
    });

    testWidgets('a refusal spends the key: the next try has a new one', (tester) async {
      final s = FakeHoldings();
      await open(tester, s);
      s
        ..failWrites = const ApiException(code: 'VALIDATION_ERROR', message: '', status: 400)
        ..failOnce = true;
      await tapArchive(tester);
      await tapArchive(tester);
      final dels = s.where('DELETE');
      expect(dels.length, 2);
      expect(dels[0].key, isNot(dels[1].key));
    });

    testWidgets('a server error (answer maybe lost at a gateway) keeps the key', (tester) async {
      final s = FakeHoldings();
      await open(tester, s);
      s
        ..failWrites = const ApiException(code: 'INTERNAL_ERROR', message: '', status: 503)
        ..failOnce = true;
      await tapArchive(tester);
      await tapArchive(tester);
      final dels = s.where('DELETE');
      expect(dels.length, 2);
      expect(dels[0].key, dels[1].key);
    });

    testWidgets('not found on the retry of a lost answer counts as archived', (tester) async {
      final s = FakeHoldings();
      await open(tester, s);
      s
        ..failWrites = const ApiException(code: 'NETWORK', message: '')
        ..failOnce = true;
      await tapArchive(tester);
      // The first call did reach the server: the holding is gone there.
      s.holdings.removeWhere((h) => h['id'] == 'h1');
      s.failWrites = const ApiException(
        code: 'NOT_FOUND',
        message: 'raw',
        status: 404,
        details: {'errorCode': 'HOLDING_NOT_FOUND'},
      );
      s.failOnce = true;
      await tester.pumpAndSettle();
      await tapArchive(tester);
      expect(find.text('Archived Infosys'), findsOneWidget);
      expect(find.textContaining('no longer exists'), findsNothing);
    });

    testWidgets('not found with no lost answer before it says so and refreshes the list', (tester) async {
      final s = FakeHoldings();
      await open(tester, s);
      s.holdings.removeWhere((h) => h['id'] == 'h1');
      await tester.pumpAndSettle();
      s
        ..failWrites = const ApiException(
          code: 'NOT_FOUND',
          message: 'raw',
          status: 404,
          details: {'errorCode': 'HOLDING_NOT_FOUND'},
        )
        ..failOnce = true;
      await tapArchive(tester);
      expect(find.textContaining('no longer exists'), findsOneWidget);
      expect(find.byType(HoldingCard), findsOneWidget, reason: 'the list was reloaded without it');
    });
  });

  group('reload order', () {
    test('only the latest started reload is applied, whatever order the answers come back in', () async {
      final answers = <Completer<Object?>>[];
      final api = HoldingsApi((m, p, {body, idempotencyKey}) {
        final c = Completer<Object?>();
        answers.add(c);
        return c.future;
      });
      final c = ProviderContainer(overrides: [holdingsApiProvider.overrideWithValue(api)]);
      addTearDown(c.dispose);
      c.listen(holdingsProvider, (_, _) {});
      answers[0].complete(FakeHoldings(holdings: [stockDoc(name: 'First')]).data());
      await c.read(holdingsProvider.future);
      final n = c.read(holdingsProvider.notifier);
      final older = n.refresh();
      final newer = n.refresh();
      answers[2].complete(FakeHoldings(holdings: [stockDoc(name: 'Newer')]).data());
      await newer;
      answers[1].complete(FakeHoldings(holdings: [stockDoc(name: 'Older')]).data());
      await older;
      expect(c.read(holdingsProvider).value!.holdings.single.name, 'Newer');
    });
  });

  group('realtime, Plan and Disconnect', () {
    test('the holdings resource is one the app listens for', () {
      expect(Resource.all, contains(Resource.holdings));
      expect(Resource.holdings, 'holdings');
    });

    testWidgets('a holdings event refreshes the open screen', (tester) async {
      final s = FakeHoldings();
      await open(tester, s);
      expect(find.text('Bank FD'), findsOneWidget);
      s.holdings.add(stockDoc(id: 'h9', name: 'Gold coins', kind: 'gold', units: null));
      final c = ProviderScope.containerOf(tester.element(find.byType(InvestmentsScreen)));
      c.read(realtimeDispatcherProvider).request([Resource.holdings], delay: Duration.zero);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(find.text('Gold coins'), findsOneWidget);
    });

    test('closed, the list is let go, so realtime stops refetching it', () async {
      final s = FakeHoldings();
      final c = ProviderContainer(overrides: [holdingsApiProvider.overrideWithValue(HoldingsApi(s.call))]);
      addTearDown(c.dispose);
      final sub = c.listen(holdingsProvider, (_, _) {});
      await c.read(holdingsProvider.future);
      expect(c.exists(holdingsProvider), isTrue);
      sub.close();
      await Future<void>.delayed(Duration.zero);
      expect(c.exists(holdingsProvider), isFalse, reason: 'the dispatcher gate (exists) is false once it is closed');
    });

    test('a backup lists investments, and a payload without them still reads', () {
      final k = backupKinds.firstWhere((k) => k.key == 'holdings');
      expect((k.label, k.one), ('Investments', 'investment'));
      expect(backupKinds.where((k) => k.key == 'manualAssets'), isNotEmpty, reason: 'older kinds stay');
    });

    test('Plan lists Investments with its route', () {
      final e = planGroups.expand((g) => g.entries).firstWhere((e) => e.title == 'Investments');
      expect(e.route, '/plan/investments');
      expect(e.ready, isTrue);
    });

    testWidgets('the Plan tile shows what the holdings are worth and the direction', (tester) async {
      usePhone(tester, logical: const Size(360, 2400));
      await tester.pumpWidget(app(FakeHoldings(), screen: const PlanScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Investments'), findsOneWidget);
      expect(find.text('₹64,300'), findsWidgets);
      expect(find.text('up 7.2%'), findsOneWidget);
    });

    testWidgets('Disconnect lets go of the holdings: they load again for the next account', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      final s = FakeHoldings();
      await tester.pumpWidget(
        harness(
          screen: Scaffold(
            body: Consumer(
              builder: (context, ref, _) {
                ref.watch(holdingsProvider);
                return TextButton(
                  onPressed: () => resetAccountData(ProviderScope.containerOf(context)),
                  child: const Text('reset'),
                );
              },
            ),
          ),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [holdingsApiProvider.overrideWithValue(HoldingsApi(s.call))],
        ),
      );
      await tester.pumpAndSettle();
      expect(s.listCalls, 1);
      await tester.tap(find.text('reset'));
      await tester.pumpAndSettle();
      expect(s.listCalls, 2, reason: 'the old account\'s list was dropped and read again');
    });
  });
}

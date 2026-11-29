import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/tax_api.dart';
import 'package:trace_money/core/data.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/core/tax.dart';
import 'package:trace_money/features/plan/plan_screen.dart';
import 'package:trace_money/features/tax/deductible_row.dart';
import 'package:trace_money/features/tax/deductible_sheet.dart';
import 'package:trace_money/features/tax/month_strip.dart';
import 'package:trace_money/features/tax/tax_screen.dart';
import 'package:trace_money/core/money.dart' show baseCurrencyCode;
import 'package:trace_money/shared/widgets.dart' show ListRow, Skeleton;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

// ---------------------------------------------------------------------------------------------------------------
// A tiny HTTP stand-in for the API tests.

class _Auth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async => (baseUrl: 'https://x.test', authorization: 'Bearer k');
}

class _Reply {
  const _Reply(this.status, this.body);
  final int status;
  final String body;
}

class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  final bodies = <String>[];
  final replies = <_Reply>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    requests.add(o);
    bodies.add(o.data is String ? o.data as String : jsonEncode(o.data));
    final r = replies.removeAt(0);
    return ResponseBody.fromString(
      r.body,
      r.status,
      headers: {
        Headers.contentTypeHeader: [r.body.startsWith('{') ? 'application/json' : 'text/csv'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

String _ok(Object data) => jsonEncode({'success': true, 'data': data, 'requestId': 'r'});
String _fail(String code, {String message = 'x'}) => jsonEncode({
  'success': false,
  'error': {'code': code, 'message': message},
  'requestId': 'r',
});

(TaxApi, _Adapter) _api() {
  final a = _Adapter();
  return (TaxApi(ReviewApi(auth: _Auth(), dio: Dio()..httpClientAdapter = a)), a);
}

// ---------------------------------------------------------------------------------------------------------------
// Fakes for the screens.

class _FakeTax extends TaxApi {
  _FakeTax() : super(ReviewApi(auth: _Auth()));

  /// Years asked for (null is "the current one").
  final summaries = <int?>[];
  final changes = <({List<String> add, List<String> remove, String key})>[];
  final overrides = <({String id, bool? value, String key})>[];
  final exports = <int>[];

  Map<String, dynamic> Function(int? fy) doc = (fy) => taxJson(fy: fy ?? 2026);
  Object? summaryError;
  Object? changeError;
  Object? overrideError;
  Object? exportError;
  Completer<void>? holdChange;
  var marked = <String>['health', 'education'];

  @override
  Future<TaxSummary> summary({int? fy}) async {
    summaries.add(fy);
    if (summaryError != null) throw summaryError!;
    return TaxSummary.fromJson({...doc(fy), 'deductibleCategories': marked});
  }

  @override
  Future<List<String>> changeCategories({
    List<String> add = const [],
    List<String> remove = const [],
    required String idempotencyKey,
  }) async {
    changes.add((add: add, remove: remove, key: idempotencyKey));
    await holdChange?.future;
    if (changeError != null) throw changeError!;
    marked = [
      for (final m in marked)
        if (!remove.contains(m)) m,
      ...add.where((a) => !marked.contains(a)),
    ];
    return marked;
  }

  @override
  Future<bool?> setDeductible(String transactionId, {required bool? deductible, required String idempotencyKey}) async {
    overrides.add((id: transactionId, value: deductible, key: idempotencyKey));
    if (overrideError != null) throw overrideError!;
    return deductible;
  }

  @override
  Future<TaxExportFile> export({required int fy}) async {
    exports.add(fy);
    if (exportError != null) throw exportError!;
    return TaxExportFile(csv: 'section,name,amount (INR)\nTotals,Income,5150.00\n', fileName: 'tax-summary-${fyLabel(fy)}.csv');
  }
}

class _FakeFiles implements DataFiles {
  final shared = <({String csv, String name})>[];
  Completer<void>? hold;

  @override
  Future<void> shareCsv({required String csv, required String fileName}) async {
    await hold?.future;
    shared.add((csv: csv, name: fileName));
  }

  @override
  Future<PickedCsv?> pickCsv() async => null;

  @override
  Future<void> sweep() async {}
}

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

class _Opened extends TaxOpenedNotifier {
  @override
  bool build() => true;
}

class _NotOpened extends TaxOpenedNotifier {
  @override
  bool build() => false;
}

class _Visible extends BalanceHidden {
  @override
  bool build() => false;
}

Widget _app(
  _FakeTax api, {
  Widget screen = const _Screen(),
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool hidden = false,
  _FakeFiles? files,
  bool noAnimations = false,
  bool opened = false,
}) => harness(
  screen: screen,
  brightness: brightness,
  textScale: scale,
  disableAnimations: noAnimations,
  native: FakeNative(),
  extra: [
    taxApiProvider.overrideWithValue(api),
    balanceHiddenProvider.overrideWith(hidden ? _Hidden.new : _Visible.new),
    taxOpenedProvider.overrideWith(opened ? _Opened.new : _NotOpened.new),
    if (files != null) dataFilesProvider.overrideWithValue(files),
  ],
);

class _Screen extends StatelessWidget {
  const _Screen();
  @override
  Widget build(BuildContext context) => TaxScreen(now: DateTime(2026, 10, 25));
}

ApiException _status(int status, String code) => ApiException(code: code, message: '', status: status);

void main() {
  group('model', () {
    test('financial year labels', () {
      expect(fyLabel(2025), '2025-26');
      expect(fyLabel(2099), '2099-00');
      expect(fyLabel(2009), '2009-10');
    });

    test('parses the answer', () {
      final s = TaxSummary.fromJson(taxJson());
      expect(s.fy, 2026);
      expect(s.label, '2026-27');
      expect(s.currency, 'INR');
      expect(s.byMonth, hasLength(12));
      expect(s.byMonth.first.month, '2026-04');
      expect(s.byMonth.last.month, '2027-03');
      expect(s.byMonth.first.year, 2026);
      expect(s.byMonth.last.number, 3);
      expect(s.income, 51500000);
      expect(s.expense, 23300000);
      expect(s.saved, 28200000);
      expect(s.deductible, 3900000);
      expect(s.deductibleByCategory.map((c) => c.category), ['health', 'education']);
      expect(s.deductibleCategories, ['health', 'education']);
      expect(s.availableYears, [2026, 2025, 2024]);
      expect(s.isEmpty, isFalse);
      expect(s.deductibleShare, closeTo(3900000 / 23300000, 1e-9));
    });

    test('an empty year, and a share that never leaves 0 to 1', () {
      expect(TaxSummary.fromJson(taxJson(empty: true)).isEmpty, isTrue);
      expect(TaxSummary.fromJson(taxJson(empty: true)).deductibleShare, 0);
      final over = TaxSummary.fromJson({...taxJson(), 'expense': 100, 'deductible': {'total': 500, 'byCategory': []}});
      expect(over.deductibleShare, 1, reason: 'a refund can leave more deductible than net spending');
    });

    test('a bad answer is BAD_RESPONSE, never a crash', () {
      for (final bad in [
        <String, dynamic>{},
        {...taxJson(), 'income': 'x'},
        {...taxJson(), 'byMonth': [{'month': '2026-13', 'income': 1, 'expense': 1, 'deductible': 1}]},
        {...taxJson(), 'byMonth': [{'month': '2026-04', 'income': 1}]},
      ]) {
        expect(
          () => TaxSummary.fromJson(bad),
          throwsA(isA<ApiException>().having((e) => e.code, 'code', 'BAD_RESPONSE')),
        );
      }
    });

    test('error words are fixed copy, and an old server is told apart', () {
      expect(taxUnsupported(_status(404, 'NOT_FOUND_ROUTE')), isTrue);
      expect(taxUnsupported(_status(404, 'NOT_FOUND')), isFalse);
      expect(taxErrorMessage(_status(404, 'NOT_FOUND_ROUTE')), contains('Update the server'));
      expect(taxErrorMessage(_status(404, 'NOT_FOUND')), contains('not an expense'));
      expect(taxErrorMessage(_status(400, 'VALIDATION_ERROR')), contains('50'));
      expect(taxErrorMessage(StateError('x')), 'Something went wrong. Try again.');
    });
  });

  group('requests', () {
    test('summary asks for a year, or the current one', () async {
      final (api, a) = _api();
      a.replies
        ..add(_Reply(200, _ok(taxJson())))
        ..add(_Reply(200, _ok(taxJson(fy: 2025))));
      await api.summary();
      await api.summary(fy: 2025);
      expect(a.requests[0].uri.path, '/api/integrations/tax');
      expect(a.requests[0].uri.hasQuery, isFalse);
      expect(a.requests[1].uri.toString(), 'https://x.test/api/integrations/tax?fy=2025');
      expect(a.requests[0].headers.containsKey('Idempotency-Key'), isFalse);
    });

    test('changing categories sends only the difference with the person\'s key', () async {
      final (api, a) = _api();
      a.replies.add(_Reply(200, _ok({'deductibleCategories': ['food']})));
      final now = await api.changeCategories(add: ['food'], idempotencyKey: 'mob-1');
      expect(now, ['food']);
      expect(a.requests.single.method, 'PATCH');
      expect(a.requests.single.uri.path, '/api/integrations/tax/settings');
      expect(a.requests.single.headers['Idempotency-Key'], 'mob-1');
      expect(jsonDecode(a.bodies.single), {'add': ['food']});
    });

    test('removing sends only remove', () async {
      final (api, a) = _api();
      a.replies.add(_Reply(200, _ok({'deductibleCategories': <String>[]})));
      await api.changeCategories(remove: ['food'], idempotencyKey: 'k');
      expect(jsonDecode(a.bodies.single), {'remove': ['food']});
    });

    test('the per expense setting: true, false and null (back to the rule)', () async {
      final (api, a) = _api();
      for (final v in [true, false, null]) {
        a.replies.add(_Reply(200, _ok({'id': 't1', 'deductible': v})));
        expect(await api.setDeductible('t1', deductible: v, idempotencyKey: 'k$v'), v);
      }
      expect(a.requests.map((r) => r.uri.path).toSet(), {'/api/integrations/tax/transactions/t1'});
      expect(a.bodies.map(jsonDecode), [
        {'deductible': true},
        {'deductible': false},
        {'deductible': null},
      ]);
      expect(a.requests.first.headers['Idempotency-Key'], 'ktrue');
    });

    test('the export names the file after the year', () async {
      final (api, a) = _api();
      a.replies.add(_Reply(200, 'section,name,amount (INR)\nTotals,Income,1.00\n'));
      final f = await api.export(fy: 2025);
      expect(a.requests.single.uri.toString(), 'https://x.test/api/integrations/tax/export?fy=2025');
      expect(f.fileName, 'tax-summary-2025-26.csv');
      expect(f.csv, startsWith('section,name'));
    });

    test('a 404 comes back as an ApiException the screen can call "old server"', () async {
      final (api, a) = _api();
      a.replies.add(_Reply(404, _fail('NOT_FOUND_ROUTE')));
      await expectLater(api.summary(), throwsA(predicate<Object>((e) => taxUnsupported(e))));
    });
  });

  group('screen', () {
    for (final b in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('fits in ${b.name} at ${scale}x text', (tester) async {
          usePhone(tester, logical: const Size(360, 2400));
          await tester.pumpWidget(_app(_FakeTax(), brightness: b, scale: scale));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('Saved in 2026-27'), findsOneWidget);
          expect(find.text('Share summary'), findsOneWidget);
          expect(find.text('2025-26'), findsOneWidget, reason: 'the year pills');
        });
      }
    }

    testWidgets('shows what was saved, the deductible share and the lists', (tester) async {
      usePhone(tester, logical: const Size(360, 2400));
      await tester.pumpWidget(_app(_FakeTax()));
      await tester.pumpAndSettle();
      expect(find.text('₹2,82,000'), findsOneWidget);
      expect(find.text('₹5,15,000'), findsOneWidget);
      expect(find.text('₹2,33,000'), findsOneWidget);
      expect(find.text('₹39,000'), findsOneWidget);
      expect(find.text('17% of what you spent'), findsOneWidget);
      expect(find.text('87 transactions counted'), findsOneWidget);
      expect(find.text('Health'), findsOneWidget);
      expect(find.text('Salary'), findsOneWidget);
      expect(find.text('2 categories switched on'), findsOneWidget);
    });

    testWidgets('more went out than came in: it says overspent, in words', (tester) async {
      usePhone(tester, logical: const Size(360, 2400));
      final api = _FakeTax()..doc = (fy) => {...taxJson(), 'saved': -500000, 'income': 100000, 'expense': 600000};
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();
      expect(find.text('Overspent in 2026-27'), findsOneWidget);
      expect(find.text('\u2212\u202F₹5,000'), findsOneWidget);
    });

    testWidgets('hide balance masks every amount', (tester) async {
      usePhone(tester, logical: const Size(360, 2400));
      await tester.pumpWidget(_app(_FakeTax(), hidden: true));
      await tester.pumpAndSettle();
      expect(find.textContaining('₹'), findsNothing);
      expect(find.text('••••'), findsWidgets);
      expect(find.text('Saved in 2026-27'), findsOneWidget);
    });

    testWidgets('picking another year loads it', (tester) async {
      usePhone(tester, logical: const Size(360, 2400));
      final api = _FakeTax();
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();
      expect(api.summaries, [null]);
      await tester.tap(find.text('2025-26'));
      await tester.pumpAndSettle();
      expect(api.summaries, [null, 2025]);
      expect(find.text('Saved in 2025-26'), findsOneWidget);
      expect(find.text('2026-27'), findsOneWidget, reason: 'the pills stay while the other year loads');
    });

    testWidgets('a year with nothing in it says so and keeps the pills', (tester) async {
      usePhone(tester, logical: const Size(360, 2400));
      final api = _FakeTax()..doc = (fy) => taxJson(fy: fy ?? 2026, empty: fy != null);
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2025-26'));
      await tester.pumpAndSettle();
      expect(find.text('Nothing counted in 2025-26'), findsOneWidget);
      expect(find.text('Share summary'), findsNothing);
      expect(find.text('2026-27'), findsOneWidget);
    });

    testWidgets('an older server gets a plain "update the server" state', (tester) async {
      usePhone(tester, logical: const Size(360, 1600));
      final api = _FakeTax()..summaryError = _status(404, 'NOT_FOUND_ROUTE');
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();
      expect(find.text('Update the server'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an error shows Try again, which loads again', (tester) async {
      usePhone(tester, logical: const Size(360, 1600));
      final api = _FakeTax()..summaryError = _status(500, 'INTERNAL_ERROR');
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsOneWidget);
      api.summaryError = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Saved in 2026-27'), findsOneWidget);
    });

    testWidgets('Share summary hands the CSV, with the spreadsheet mark, to the share sheet', (tester) async {
      usePhone(tester, logical: const Size(360, 2400));
      final api = _FakeTax();
      final files = _FakeFiles();
      await tester.pumpWidget(_app(api, files: files));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share summary'));
      await tester.pumpAndSettle();
      expect(api.exports, [2026]);
      expect(files.shared, hasLength(1));
      expect(files.shared.single.name, 'tax-summary-2026-27.csv');
      expect(files.shared.single.csv, startsWith('﻿section,name'));
    });

    testWidgets('a second tap while the file is on its way does nothing', (tester) async {
      usePhone(tester, logical: const Size(360, 2400));
      final api = _FakeTax();
      final files = _FakeFiles()..hold = Completer<void>();
      await tester.pumpWidget(_app(api, files: files));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share summary'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Share summary'), findsNothing, reason: 'the button shows progress');
      final c = ProviderScope.containerOf(tester.element(find.byType(TaxScreen)));
      await c.read(taxShareProvider.notifier).share(2026);
      expect(api.exports, [2026], reason: 'busy: the second request is ignored');
      files.hold!.complete();
      await tester.pumpAndSettle();
      expect(files.shared, hasLength(1));
    });

    testWidgets('a failed share says why and can be tried again', (tester) async {
      usePhone(tester, logical: const Size(360, 2400));
      final api = _FakeTax()..exportError = _status(404, 'NOT_FOUND_ROUTE');
      await tester.pumpWidget(_app(api, files: _FakeFiles()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share summary'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Update the server'), findsOneWidget);
      expect(find.text('Share summary'), findsOneWidget);
    });

    testWidgets('a transaction event loads the open year again', (tester) async {
      usePhone(tester, logical: const Size(360, 2400));
      final api = _FakeTax();
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();
      expect(api.summaries, hasLength(1));
      final c = ProviderScope.containerOf(tester.element(find.byType(TaxScreen)));
      c.read(realtimeDispatcherProvider).request([Resource.transactions], delay: Duration.zero);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(api.summaries, hasLength(2));
      c.read(realtimeDispatcherProvider).request([Resource.goals], delay: Duration.zero);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(api.summaries, hasLength(2), reason: 'a goals event is not a tax event');
    });

    test('the tax summary is let go once the screen is closed, so realtime stops refetching', () async {
      final api = _FakeTax();
      final c = ProviderContainer(overrides: [taxApiProvider.overrideWithValue(api)]);
      addTearDown(c.dispose);
      final sub = c.listen(taxSummaryProvider(null), (_, _) {});
      final year = c.listen(taxYearProvider, (_, _) {});
      await c.read(taxSummaryProvider(null).future);
      expect(c.exists(taxYearProvider), isTrue);
      sub.close();
      year.close();
      await Future<void>.delayed(Duration.zero);
      expect(c.exists(taxYearProvider), isFalse);
      expect(c.exists(taxSummaryProvider(null)), isFalse);
    });
  });

  group('month strip', () {
    TaxSummary s() => TaxSummary.fromJson(taxJson());

    test('names and initials', () {
      final m = s().byMonth;
      expect(monthName(m.first), 'April 2026');
      expect(monthName(m.last), 'March 2027');
      expect(m.map(monthInitial).join(), 'AMJJASONDJFM');
    });

    test('months that have not started are future, this month is not', () {
      final m = s().byMonth;
      final now = DateTime(2026, 10, 25);
      expect(monthIsFuture(m[5], now), isFalse, reason: 'September');
      expect(monthIsFuture(m[6], now), isFalse, reason: 'October is this month');
      expect(monthIsFuture(m[7], now), isTrue, reason: 'November');
    });

    test('the spoken summary names the year and the biggest month; amounts hidden when asked', () {
      final text = taxStripSummary(s(), hidden: false);
      expect(text, contains('2026-27'));
      expect(text, contains('Highest August 2026'));
      expect(text, contains('52,000 rupees'));
      final hidden = taxStripSummary(s(), hidden: true);
      expect(hidden, contains('hidden'));
      expect(hidden, isNot(contains('52,000')));
    });

    testWidgets('stepping with TalkBack reads one month at a time and skips months that have not started', (tester) async {
      final handle = tester.ensureSemantics();
      usePhone(tester, logical: const Size(360, 1600));
      final sum = s();
      await tester.pumpWidget(
        _app(
          _FakeTax(),
          screen: Scaffold(
            body: SingleChildScrollView(
              child: TaxMonthStrip(
                months: sum.byMonth,
                hidden: false,
                summary: taxStripSummary(sum, hidden: false),
                now: DateTime(2026, 8, 10),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Highest: August 2026'), findsOneWidget);
      final node = find.semantics.byLabel(RegExp('Spending by month'));
      tester.semantics.increase(node);
      await tester.pumpAndSettle();
      expect(find.text('April 2026'), findsOneWidget);
      for (var i = 0; i < 10; i++) {
        tester.semantics.increase(node);
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.text('August 2026'), findsOneWidget, reason: 'stops at this month: later months have not started');
      tester.semantics.decrease(node);
      await tester.pumpAndSettle();
      expect(find.text('July 2026'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a tap on a bar reads that month; a tap on the lit month lets go', (tester) async {
      usePhone(tester, logical: const Size(360, 1600));
      final sum = s();
      await tester.pumpWidget(
        _app(
          _FakeTax(),
          screen: Scaffold(
            body: SingleChildScrollView(
              child: TaxMonthStrip(
                months: sum.byMonth,
                hidden: false,
                summary: taxStripSummary(sum, hidden: false),
                now: DateTime(2026, 10, 25),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final box = tester.getRect(find.byType(TaxMonthStrip));
      final chartTop = box.top + 100;
      await tester.tapAt(Offset(box.left + box.width * (1.5 / 12), chartTop));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('May 2026'), findsOneWidget);
      await tester.tapAt(Offset(box.left + box.width * (1.5 / 12), chartTop));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Highest: August 2026'), findsOneWidget);
      // A month that has not started cannot be lit.
      await tester.tapAt(Offset(box.left + box.width * (9.5 / 12), chartTop));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Highest: August 2026'), findsOneWidget);
    });

    testWidgets('the readout shows the deductible part of the month; hidden masks it', (tester) async {
      final handle = tester.ensureSemantics();
      usePhone(tester, logical: const Size(360, 1600));
      final sum = s();
      Widget strip(bool hidden) => _app(
        _FakeTax(),
        hidden: hidden,
        screen: Scaffold(
          body: SingleChildScrollView(
            child: TaxMonthStrip(
              months: sum.byMonth,
              hidden: hidden,
              summary: taxStripSummary(sum, hidden: hidden),
              now: DateTime(2026, 10, 25),
            ),
          ),
        ),
      );
      await tester.pumpWidget(strip(false));
      await tester.pumpAndSettle();
      expect(find.text('₹6,000 of it is deductible'), findsOneWidget);
      await tester.pumpWidget(strip(true));
      await tester.pumpAndSettle();
      expect(find.text('•••• of it is deductible'), findsOneWidget);
      expect(find.textContaining('₹'), findsNothing);
      handle.dispose();
    });
  });

  group('what counts as deductible', () {
    TaxSummary s() => TaxSummary.fromJson(taxJson());

    test('the list is what is marked plus what was spent on, marked first then the biggest', () {
      final rows = deductibleChoices(s());
      expect(rows.map((r) => r.key), ['health', 'education', 'rent', 'food', 'shopping', 'transport']);
      expect(rows.map((r) => r.on), [true, true, false, false, false, false]);
      expect(rows.first.spent, 2400000);
    });

    test('a marked category with no spending this year is still listed, so it can be switched off', () {
      final rows = deductibleChoices(TaxSummary.fromJson({...taxJson(), 'deductibleCategories': ['health', 'Gifts ']}));
      final gifts = rows.firstWhere((r) => r.key == 'gifts');
      expect(gifts.on, isTrue);
      expect(gifts.spent, 0);
    });

    /// A name in the sheet (the same name is also in the lists behind it).
    Finder inSheet(String name) => find.descendant(of: find.byType(DeductibleSheet), matching: find.text(name));

    Future<void> open(WidgetTester tester, _FakeTax api, {bool hidden = false, double scale = 1}) async {
      usePhone(tester, logical: const Size(360, 2400));
      await tester.pumpWidget(_app(api, hidden: hidden, scale: scale));
      await tester.pumpAndSettle();
      await tester.tap(find.text('What counts as deductible'));
      await tester.pumpAndSettle();
    }

    testWidgets('lists the categories with their spending and the state of each', (tester) async {
      final api = _FakeTax();
      await open(tester, api);
      expect(find.text('Deductible categories'), findsOneWidget);
      expect(find.text('₹90,000 spent in 2026-27'), findsOneWidget);
      final health = tester.widget<Switch>(find.descendant(of: find.widgetWithText(ListRow, 'Health'), matching: find.byType(Switch)));
      expect(health.value, isTrue);
    });

    testWidgets('switching one on sends only that name and then shows it on', (tester) async {
      final api = _FakeTax();
      await open(tester, api);
      await tester.tap(inSheet('Rent'));
      await tester.pumpAndSettle();
      expect(api.changes, hasLength(1));
      expect(api.changes.single.add, ['rent']);
      expect(api.changes.single.remove, isEmpty);
      expect(api.changes.single.key, isNotEmpty);
      final rent = tester.widget<Switch>(find.descendant(of: find.widgetWithText(ListRow, 'Rent'), matching: find.byType(Switch)));
      expect(rent.value, isTrue);
      expect(api.summaries.length, greaterThan(1), reason: 'the figures load again: what counts moved');
    });

    testWidgets('switching one off sends a remove', (tester) async {
      final api = _FakeTax();
      await open(tester, api);
      await tester.tap(inSheet('Health'));
      await tester.pumpAndSettle();
      expect(api.changes.single.remove, ['health']);
      expect(api.changes.single.add, isEmpty);
    });

    testWidgets('while a change is out the switch shows where it is going and ignores another tap on that row', (tester) async {
      final api = _FakeTax()..holdChange = Completer<void>();
      await open(tester, api);
      await tester.tap(inSheet('Rent'));
      await tester.pump();
      var rent = tester.widget<Switch>(find.descendant(of: find.widgetWithText(ListRow, 'Rent'), matching: find.byType(Switch)));
      expect(rent.value, isTrue, reason: 'optimistic while pending');
      expect(rent.onChanged, isNull, reason: 'not tappable while pending');
      await tester.tap(inSheet('Rent'));
      await tester.pump();
      expect(api.changes, hasLength(1));
      // Another row still works meanwhile.
      await tester.tap(inSheet('Food'));
      await tester.pump();
      expect(api.changes, hasLength(2));
      api.holdChange!.complete();
      await tester.pumpAndSettle();
      rent = tester.widget<Switch>(find.descendant(of: find.widgetWithText(ListRow, 'Rent'), matching: find.byType(Switch)));
      expect(rent.value, isTrue);
    });

    testWidgets('a refused change puts the switch back and says why', (tester) async {
      final api = _FakeTax()..changeError = _status(400, 'VALIDATION_ERROR');
      await open(tester, api);
      await tester.tap(inSheet('Rent'));
      await tester.pumpAndSettle();
      final rent = tester.widget<Switch>(find.descendant(of: find.widgetWithText(ListRow, 'Rent'), matching: find.byType(Switch)));
      expect(rent.value, isFalse);
      expect(find.textContaining('up to 50'), findsOneWidget);
    });

    testWidgets('hide balance masks the spending under each name', (tester) async {
      await open(tester, _FakeTax(), hidden: true);
      expect(find.textContaining('₹'), findsNothing);
      expect(find.text('•••• spent in 2026-27'), findsWidgets);
    });

    test('a change still reloads the years when the sheet is closed before the server answers', () async {
      final api = _FakeTax()..holdChange = Completer<void>();
      final c = ProviderContainer(overrides: [taxApiProvider.overrideWithValue(api)]);
      addTearDown(c.dispose);
      final summary = c.listen(taxSummaryProvider(null), (_, _) {});
      await c.read(taxSummaryProvider(null).future);
      final sheet = c.listen(taxCategoriesProvider, (_, _) {});
      final pending = c.read(taxCategoriesProvider.notifier).toggle('Rent', true);
      await Future<void>.delayed(Duration.zero);
      sheet.close(); // the sheet is closed while the request is out
      await Future<void>.delayed(Duration.zero);
      expect(c.exists(taxCategoriesProvider), isTrue, reason: 'kept alive until the answer lands');
      api.holdChange!.complete();
      await pending;
      await c.read(taxSummaryProvider(null).future);
      expect(api.changes.single.add, ['rent'], reason: 'names go lower case and trimmed');
      expect(api.summaries, [null, null], reason: 'the year behind the sheet loaded again');
      await Future<void>.delayed(Duration.zero);
      expect(c.exists(taxCategoriesProvider), isFalse, reason: 'and is let go afterwards');
      summary.close();
    });

    testWidgets('fits at 200% text', (tester) async {
      await open(tester, _FakeTax(), scale: 2);
      expect(tester.takeException(), isNull);
    });
  });

  group('per expense setting', () {
    LedgerTransaction txn({bool? deductible, String type = 'expense'}) => LedgerTransaction(
      id: 't1',
      account: 'a1',
      type: type,
      amount: 25000,
      date: DateTime(2026, 10, 1),
      deductible: deductible,
    );

    Widget row(_FakeTax api, LedgerTransaction t, {double scale = 1}) => _app(
      api,
      scale: scale,
      screen: Scaffold(
        body: SingleChildScrollView(child: TaxDeductibleRow(txn: t)),
      ),
    );

    test('the words', () {
      expect(deductibleWord(null), 'Automatic');
      expect(deductibleWord(true), 'Yes');
      expect(deductibleWord(false), 'No');
    });

    test('LedgerTransaction reads the flag from the list answer', () {
      final j = {...ledgerJson().first, 'deductible': true};
      expect(LedgerTransaction.fromJson(j).deductible, isTrue);
      expect(LedgerTransaction.fromJson(ledgerJson().first).deductible, isNull);
    });

    testWidgets('shows what the expense has now', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      await tester.pumpWidget(row(_FakeTax(), txn(deductible: false)));
      await tester.pumpAndSettle();
      expect(find.text('Tax deductible'), findsOneWidget);
      expect(find.text('No'), findsOneWidget);
    });

    testWidgets('choosing Always deductible sends true and the row follows', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      final api = _FakeTax();
      await tester.pumpWidget(row(api, txn()));
      await tester.pumpAndSettle();
      expect(find.text('Automatic'), findsOneWidget);
      await tester.tap(find.text('Tax deductible'));
      await tester.pumpAndSettle();
      expect(find.text('Always deductible'), findsOneWidget);
      await tester.tap(find.text('Always deductible'));
      await tester.pumpAndSettle();
      expect(api.overrides.single.id, 't1');
      expect(api.overrides.single.value, isTrue);
      expect(api.overrides.single.key, isNotEmpty);
      expect(find.text('Yes'), findsOneWidget);
    });

    testWidgets('Automatic sends null, which hands the expense back to its category', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      final api = _FakeTax();
      await tester.pumpWidget(row(api, txn(deductible: true)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tax deductible'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Automatic'));
      await tester.pumpAndSettle();
      expect(api.overrides.single.value, isNull);
      expect(find.text('Automatic'), findsOneWidget);
    });

    testWidgets('closing the list, or choosing what it already is, sends nothing', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      final api = _FakeTax();
      await tester.pumpWidget(row(api, txn(deductible: true)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tax deductible'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Always deductible'));
      await tester.pumpAndSettle();
      expect(api.overrides, isEmpty);
      await tester.tap(find.text('Tax deductible'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(180, 20));
      await tester.pumpAndSettle();
      expect(api.overrides, isEmpty);
    });

    testWidgets('a failure leaves the old value and says why in the row', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      final api = _FakeTax()..overrideError = _status(404, 'NOT_FOUND');
      await tester.pumpWidget(row(api, txn()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tax deductible'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Never deductible'));
      await tester.pumpAndSettle();
      expect(find.text('Automatic'), findsOneWidget);
      expect(find.textContaining('not an expense'), findsOneWidget);
    });

    testWidgets('an older server is told apart in the same place', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      final api = _FakeTax()..overrideError = _status(404, 'NOT_FOUND_ROUTE');
      await tester.pumpWidget(row(api, txn()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tax deductible'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Always deductible'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Update the server'), findsOneWidget);
    });

    testWidgets('fits at 200% text', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      await tester.pumpWidget(row(_FakeTax(), txn(deductible: true), scale: 2));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tax deductible'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('Plan tile', () {
    testWidgets('Tax year is a ready tool; its tile shows the deductible total for this year', (tester) async {
      usePhone(tester, logical: const Size(360, 2400));
      final entry = planGroups.expand((g) => g.entries).firstWhere((e) => e.title == 'Tax year');
      expect(entry.route, '/plan/tax');
      expect(entry.ready, isTrue);
      await tester.pumpWidget(_app(_FakeTax(), screen: const PlanScreen(), opened: true));
      await tester.pumpAndSettle();
      expect(find.text('Tax year'), findsOneWidget);
      expect(find.text('₹39,000'), findsWidgets);
      expect(find.text('deductible in 2026-27'), findsOneWidget);
    });

    testWidgets('hidden masks the figure; an empty year and an old server keep the plain subtitle', (tester) async {
      usePhone(tester, logical: const Size(360, 2400));
      await tester.pumpWidget(_app(_FakeTax(), screen: const PlanScreen(), hidden: true, opened: true));
      await tester.pumpAndSettle();
      expect(find.text('deductible in 2026-27'), findsOneWidget);
      final empty = _FakeTax()..doc = (fy) => taxJson(empty: true);
      await tester.pumpWidget(_app(empty, screen: const PlanScreen(), opened: true));
      await tester.pumpAndSettle();
      expect(find.text('Deductible spending and totals'), findsOneWidget);
      final old = _FakeTax()..summaryError = _status(404, 'NOT_FOUND_ROUTE');
      await tester.pumpWidget(_app(old, screen: const PlanScreen(), opened: true));
      await tester.pumpAndSettle();
      expect(find.text('Deductible spending and totals'), findsOneWidget);
    });
  });
  group('review fixes', () {
    testWidgets('the Plan tile is plain, and asks the server for nothing, until the Tax screen has been opened', (tester) async {
      usePhone(tester, logical: const Size(360, 2400));
      final api = _FakeTax();
      await tester.pumpWidget(_app(api, screen: const PlanScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Deductible spending and totals'), findsOneWidget);
      expect(find.text('deductible in 2026-27'), findsNothing);
      expect(api.summaries, isEmpty, reason: 'no request for a tile nobody has opened yet');
    });

    testWidgets('opening the Tax screen is what turns the tile on', (tester) async {
      usePhone(tester, logical: const Size(360, 2400));
      final api = _FakeTax();
      await tester.pumpWidget(harness(
        screen: const _Screen(),
        brightness: Brightness.light,
        native: FakeNative(),
        extra: [taxApiProvider.overrideWithValue(api)],
      ));
      await tester.pumpAndSettle();
      final c = ProviderScope.containerOf(tester.element(find.byType(TaxScreen)));
      expect(c.read(taxOpenedProvider), isTrue);
    });

    testWidgets('a transaction event does not reload the Plan tile while the Tax screen is closed', (tester) async {
      usePhone(tester, logical: const Size(360, 2400));
      final api = _FakeTax();
      await tester.pumpWidget(_app(api, screen: const PlanScreen(), opened: true));
      await tester.pumpAndSettle();
      expect(api.summaries, [null]);
      final c = ProviderScope.containerOf(tester.element(find.byType(PlanScreen)));
      c.read(realtimeDispatcherProvider).request([Resource.transactions], delay: Duration.zero);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(api.summaries, [null], reason: 'refreshed by opening the screen or pulling to refresh, not by every event');
    });

    testWidgets('opening the screen loads again a year the Plan tile already holds', (tester) async {
      usePhone(tester, logical: const Size(360, 2400));
      final api = _FakeTax();
      await tester.pumpWidget(_app(
        api,
        opened: true,
        screen: Column(
          children: [
            Consumer(
              builder: (context, ref, _) {
                ref.watch(taxSummaryProvider(null)); // what the Plan tile holds
                return const SizedBox.shrink();
              },
            ),
            const Expanded(child: _Screen()),
          ],
        ),
      ));
      await tester.pumpAndSettle();
      expect(api.summaries, [null, null], reason: 'the held copy may be old: opening the screen asks again');
      expect(find.text('Saved in 2026-27'), findsOneWidget);
    });

    testWidgets('pull to refresh reloads the year (the way to see edits made on the web)', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      final api = _FakeTax();
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();
      expect(api.summaries, [null]);
      await tester.fling(find.byType(Scrollable).first, const Offset(0, 500), 1000);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(api.summaries.length, greaterThan(1));
    });

    test('"now" is read in the person\'s time zone, from where the year starts, not on the phone', () {
      final s = TaxSummary.fromJson(taxJson()); // starts 2026-03-31T18:30Z: India, UTC+5:30
      // 18:00 UTC on 31 October is 23:30 there: still October, November has not started.
      final before = s.wallNow(DateTime.utc(2026, 10, 31, 18, 0));
      expect((before.month, before.day, before.hour), (10, 31, 23));
      expect(monthIsFuture(s.byMonth[7], before), isTrue, reason: 'November');
      expect(monthIsFuture(s.byMonth[6], before), isFalse, reason: 'October');
      // 19:00 UTC is 00:30 on 1 November there.
      final after = s.wallNow(DateTime.utc(2026, 10, 31, 19, 0));
      expect((after.month, after.day), (11, 1));
      expect(monthIsFuture(s.byMonth[7], after), isFalse);
      expect(monthIsFuture(s.byMonth[8], after), isTrue);
    });

    test('a zone behind UTC reads the other way round', () {
      // New York in April: UTC-4, so the year starts at 04:00Z.
      final s = TaxSummary.fromJson({...taxJson(), 'start': '2026-04-01T04:00:00.000Z'});
      final w = s.wallNow(DateTime.utc(2026, 11, 1, 2, 0)); // 22:00 on 31 October there
      expect((w.month, w.day, w.hour), (10, 31, 22));
    });

    testWidgets('the lit month stays lit when the figures reload, and clears for another year', (tester) async {
      final handle = tester.ensureSemantics();
      usePhone(tester, logical: const Size(360, 1600));
      TaxSummary year(int fy, {int bump = 0}) => TaxSummary.fromJson({
        ...taxJson(fy: fy),
        'byMonth': [
          for (final m in (taxJson(fy: fy)['byMonth'] as List).cast<Map<String, dynamic>>())
            {...m, 'expense': (m['expense'] as int) + (m['expense'] as int > 0 ? bump : 0)},
        ],
      });
      // One tree for the whole test, fed new figures through a notifier: a fresh harness would drop the state.
      final shown = ValueNotifier(year(2026));
      addTearDown(shown.dispose);
      Widget strip() => _app(
        _FakeTax(),
        screen: Scaffold(
          body: SingleChildScrollView(
            child: ValueListenableBuilder<TaxSummary>(
              valueListenable: shown,
              builder: (_, s, _) => TaxMonthStrip(
                months: s.byMonth,
                hidden: false,
                summary: taxStripSummary(s, hidden: false),
                now: DateTime(2026, 10, 25),
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(strip());
      await tester.pumpAndSettle();
      tester.semantics.increase(find.semantics.byLabel(RegExp('Spending by month')));
      await tester.pumpAndSettle();
      expect(find.text('April 2026'), findsOneWidget);
      shown.value = year(2026, bump: 100);
      await tester.pumpAndSettle();
      expect(find.text('April 2026'), findsOneWidget, reason: 'a refresh keeps the lit month');
      shown.value = year(2025);
      await tester.pumpAndSettle();
      expect(find.text('April 2026'), findsNothing);
      expect(find.textContaining('Highest'), findsOneWidget, reason: 'another year starts from the highest month');
      handle.dispose();
    });

    test('an answer in a currency with other than two decimals is refused, not shown ten or a hundred times off', () {
      for (final e in [0, 3]) {
        expect(
          () => TaxSummary.fromJson({...taxJson(), 'exponent': e, 'currency': e == 0 ? 'JPY' : 'KWD'}),
          throwsA(isA<ApiException>().having((x) => x.code, 'code', 'UNSUPPORTED_BASE_CURRENCY')),
        );
      }
      expect(TaxSummary.fromJson({...taxJson(), 'exponent': 2}).exponent, 2);
      expect(taxErrorMessage(const ApiException(code: 'UNSUPPORTED_BASE_CURRENCY', message: '')), contains('this currency'));
    });

    test('with no currency in the answer the person\'s own base is used, never a hard-coded one', () {
      final s = TaxSummary.fromJson({...taxJson(), 'currency': null});
      expect(s.currency, baseCurrencyCode);
    });

    testWidgets('the screen says so plainly when the answer is in a currency it cannot show', (tester) async {
      usePhone(tester, logical: const Size(360, 1600));
      final api = _FakeTax()..summaryError = const ApiException(code: 'UNSUPPORTED_BASE_CURRENCY', message: '');
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();
      expect(find.textContaining("can't show amounts in this currency"), findsOneWidget);
    });

    testWidgets('the per expense row takes a new value when its expense is reloaded, so a real change is not swallowed', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      final api = _FakeTax();
      LedgerTransaction txn(bool? d) =>
          LedgerTransaction(id: 't1', account: 'a1', type: 'expense', amount: 25000, date: DateTime(2026, 10, 1), deductible: d);
      Widget row(bool? d) => _app(api, screen: Scaffold(body: SingleChildScrollView(child: TaxDeductibleRow(txn: txn(d)))));
      await tester.pumpWidget(row(null));
      await tester.pumpAndSettle();
      expect(find.text('Automatic'), findsOneWidget);
      await tester.pumpWidget(row(true)); // the list reloaded and the expense is now flagged
      await tester.pumpAndSettle();
      expect(find.text('Yes'), findsOneWidget);
      await tester.tap(find.text('Tax deductible'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Automatic'));
      await tester.pumpAndSettle();
      expect(api.overrides.single.value, isNull, reason: 'going back to Automatic is a real change from Yes');
    });

    testWidgets('a split purchase gets no flag of its own: its lines follow their categories', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      final api = _FakeTax();
      final split = LedgerTransaction(
        id: 't1',
        account: 'a1',
        type: 'expense',
        amount: 25000,
        date: DateTime(2026, 10, 1),
        splitGroupId: 'g1',
      );
      await tester.pumpWidget(_app(api, screen: Scaffold(body: SingleChildScrollView(child: TaxDeductibleRow(txn: split)))));
      await tester.pumpAndSettle();
      expect(find.text('Set per category for split purchases'), findsOneWidget);
      await tester.tap(find.text('Tax deductible'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Always deductible'), findsNothing, reason: 'nothing opens');
      expect(api.overrides, isEmpty);
    });

    testWidgets('the categories sheet shows a failure with Try again instead of loading for ever', (tester) async {
      usePhone(tester, logical: const Size(360, 1200));
      final api = _FakeTax()..summaryError = _status(500, 'INTERNAL_ERROR');
      await tester.pumpWidget(_app(api, screen: const Scaffold(body: DeductibleSheet(fy: 2025))));
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsOneWidget);
      expect(find.byType(Skeleton), findsNothing);
      api.summaryError = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Health'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
    });
  });
}

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trace_money/shared/app_shell.dart' show NewEntryButton;
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/budgets_api.dart' show isOldServer;
import 'package:trace_money/core/api/currencies_api.dart';
import 'package:trace_money/core/currencies.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/transactions_api.dart';
import 'package:trace_money/core/api/txn_extras_api.dart';
import 'package:trace_money/core/money.dart' show useBaseCurrency;
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/txn_extras.dart';
import 'package:trace_money/features/activity/activity_screen.dart';
import 'package:trace_money/features/activity/add_transaction_sheet.dart';
import 'package:trace_money/features/activity/ledger_detail_sheet.dart';
import 'package:trace_money/features/settings/settings_screen.dart';
import 'package:trace_money/features/txn_extras/split_editor.dart';
import 'package:trace_money/features/txn_extras/tag_widgets.dart';
import 'package:trace_money/shared/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

// Tags, split purchases and receipt photos: the limits, what goes over the
// wire (raw photo bytes, split lines, tags), the add and detail flows, old
// servers, and layout at 1x and 2x text.

class _NoAuth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async => null;
}

/// Records requests with their raw body bytes and headers.
class _Raw implements HttpClientAdapter {
  _Raw(this.handler);
  final ({int status, Object? body, List<int>? bytes}) Function(RequestOptions o) handler;
  final seen = <({RequestOptions options, Uint8List body})>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final body = requestStream == null ? Uint8List(0) : Uint8List.fromList(await requestStream.expand((b) => b).toList());
    seen.add((options: options, body: body));
    final r = handler(options);
    if (r.bytes != null) {
      return ResponseBody.fromBytes(r.bytes!, r.status, headers: {
        Headers.contentTypeHeader: ['image/png'],
      });
    }
    return ResponseBody.fromString(jsonEncode(r.body), r.status, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

({int status, Object? body, List<int>? bytes}) ok(Object? data, {int status = 200}) =>
    (status: status, body: {'success': true, 'data': data, 'requestId': 'r'}, bytes: null);

({int status, Object? body, List<int>? bytes}) fail(int status, String code, {String? reason, String message = ''}) => (
  status: status,
  body: {
    'success': false,
    'error': {'code': code, 'message': message, 'reason': ?reason},
    'requestId': 'r',
  },
  bytes: null,
);

({_Raw adapter, TxnExtrasApi api, ReviewApi review}) makeApi(({int status, Object? body, List<int>? bytes}) Function(RequestOptions) h) {
  final adapter = _Raw(h);
  final review = ReviewApi(
    auth: FixedAuth('https://money.example.com', 'etk_test'),
    dio: Dio()..httpClientAdapter = adapter,
    idempotencyKeys: () => 'auto-key',
  );
  return (adapter: adapter, api: TxnExtrasApi(review), review: review);
}

final Uint8List tinyPng = Uint8List.fromList(img.encodePng(img.Image(width: 4, height: 4)));

class _FakeTx extends TransactionsApi {
  _FakeTx() : super(ReviewApi(auth: _NoAuth()));
  final created = <Map<String, Object?>>[];
  final updated = <Map<String, Object?>>[];
  final keys = <String?>[];

  @override
  Future<String> create({
    required String accountId,
    required String type,
    int? amount,
    int? originalAmount,
    String? originalCurrency,
    double? rate,
    required String category,
    required DateTime date,
    String? description,
    List<String>? tags,
    List<SplitLine>? splits,
    String? idempotencyKey,
  }) async {
    keys.add(idempotencyKey);
    created.add({
      'accountId': accountId,
      'amount': amount,
      'originalAmount': originalAmount,
      'originalCurrency': originalCurrency,
      'category': category,
      'tags': tags,
      'splits': splits == null ? null : [for (final l in splits) '${l.category}:${l.amount}'],
    });
    return 'new1';
  }

  @override
  Future<void> update(String id, {String? description, String? category, DateTime? date, List<String>? tags, String? idempotencyKey}) async {
    updated.add({'id': id, 'tags': tags});
  }
}

class _ConfirmApi extends ReviewApi {
  _ConfirmApi(this.confirmed) : super(auth: _NoAuth());
  final List<String> confirmed;
  @override
  Future<void> confirm(String transactionId, {String? idempotencyKey}) async => confirmed.add(transactionId);
}

class _FakeExtras extends TxnExtrasApi {
  _FakeExtras() : super(ReviewApi(auth: _NoAuth()));
  final uploads = <({String id, int size, String? key})>[];
  final deleted = <String>[];
  final deleteKeys = <String?>[];
  int imageFetches = 0;
  ApiException? failDelete;
  final replaced = <List<String>>[];
  List<ReceiptMeta> existing = [];
  ApiException? failUpload;
  ApiException? failReceipts;
  ApiException? failReplace;
  SplitInfo? splitInfo;

  @override
  Future<List<({String tag, int count})>> tags() async => [(tag: 'trip', count: 3), (tag: 'work', count: 1), (tag: 'loan:abc', count: 1)];

  @override
  Future<List<ReceiptMeta>> receipts(String id) async {
    final f = failReceipts;
    if (f != null) throw f;
    return [...existing];
  }

  @override
  Future<ReceiptMeta> uploadReceipt(String id, Uint8List bytes, {String? idempotencyKey}) async {
    final f = failUpload;
    if (f != null) {
      failUpload = null;
      throw f;
    }
    uploads.add((id: id, size: bytes.length, key: idempotencyKey));
    final meta = ReceiptMeta(id: 'r${uploads.length}', contentType: 'image/png', size: bytes.length);
    existing = [...existing, meta];
    return meta;
  }

  @override
  Future<Uint8List> receiptBytes(String receiptId) async {
    imageFetches++;
    return tinyPng;
  }

  @override
  Future<void> deleteReceipt(String receiptId, {String? idempotencyKey}) async {
    deleteKeys.add(idempotencyKey);
    final f = failDelete;
    if (f != null) {
      failDelete = null;
      throw f;
    }
    deleted.add(receiptId);
    existing = [
      for (final r in existing)
        if (r.id != receiptId) r,
    ];
  }

  @override
  Future<SplitInfo> splits(String id) async => splitInfo ?? SplitInfo(splitGroupId: null, total: 0, lines: const []);

  @override
  Future<void> replaceSplits(String id, List<SplitLine> lines, {String? idempotencyKey}) async {
    final f = failReplace;
    if (f != null) throw f;
    replaced.add([for (final l in lines) '${l.category}:${l.amount}']);
  }
}

class _FakePicker implements ReceiptPicker {
  _FakePicker(this.bytes);
  Uint8List? bytes;
  ReceiptSource? last;
  Object? error;
  @override
  Future<Uint8List?> pick(ReceiptSource source) async {
    last = source;
    final e = error;
    if (e != null) throw e;
    return bytes;
  }
}

/// A widget labelled for the screen reader (works without a semantics tree).
Finder sem(String label) => find.byWidgetPredicate((w) => w is Semantics && w.properties.label == label, description: 'Semantics "$label"');

/// In the split editor: gives each blank line the next category in [names]
/// (the tile that is on top, in the category sheet).
Future<void> pickCategories(WidgetTester tester, List<String> names) async {
  for (final name in names) {
    await tester.tap(find.text('Choose category').first);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(Wrap), matching: find.text(name)).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done').last);
    await tester.pumpAndSettle();
  }
}

Future<void> closeSheet(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

LedgerTransaction txnRow(String id, {Map<String, Object?> more = const {}}) =>
    LedgerTransaction.fromJson({...ledgerJson().firstWhere((m) => m['_id'] == id), ...more});


/// The Transactions tab with the shell's round New entry button over it, as the app shows it.
Widget withNewEntry(Widget screen) =>
    Stack(children: [screen, const Positioned(right: 16, bottom: 24, child: NewEntryButton())]);

void main() {
  group('tag rules', () {
    test('a tag is trimmed, lower case and has single spaces', () {
      expect(normaliseTag('  Road   Trip '), 'road trip');
    });

    test('link tags are not the person\'s to see', () {
      expect(userTags(['trip', 'loan:abc', 'repayment:9', 'credit_statement:1', 'loan_principal', 'work']), ['trip', 'work']);
    });

    test('limits: 40 characters, no colon or semicolon, no repeats, at most 10', () {
      expect(tagProblem('trip', const []), isNull);
      expect(tagProblem('a' * 40, const []), isNull);
      expect(tagProblem('a' * 41, const []), contains('40'));
      expect(tagProblem('a:b', const []), contains(':'));
      expect(tagProblem('a;b', const []), contains(';'));
      expect(tagProblem('Trip', ['trip']), 'Already added.');
      expect(tagProblem('eleven', [for (var i = 0; i < 10; i++) 't$i']), contains('10'));
      expect(tagProblem('   ', const []), isNull, reason: 'empty is ignored, not an error');
    });
  });

  group('split rules', () {
    test('equal shares put the leftover paise on the first lines', () {
      expect(equalShares(10000, 3), [3334, 3333, 3333]);
      expect(equalShares(10000, 4), [2500, 2500, 2500, 2500]);
      expect(equalShares(5, 2), [3, 2]);
    });

    test('a split is valid with 2 to 20 lines that add up exactly', () {
      SplitLine l(String c, int a) => SplitLine(category: c, amount: a);
      expect(splitIsValid([l('food', 600), l('bills', 400)], 1000), isTrue);
      expect(splitIsValid([l('food', 600), l('bills', 399)], 1000), isFalse, reason: 'one paisa short');
      expect(splitIsValid([l('food', 1000)], 1000), isFalse, reason: 'one line is not a split');
      expect(splitIsValid([l('', 600), l('bills', 400)], 1000), isFalse, reason: 'a category each');
      expect(splitIsValid([l('food', 1000), l('bills', 0)], 1000), isFalse, reason: 'no zero lines');
      expect(splitIsValid([for (var i = 0; i < 20; i++) l('c$i', 50)], 1000), isTrue);
      expect(splitIsValid([for (var i = 0; i < 21; i++) l('c$i', 50)], 1050), isFalse, reason: 'more than 20');
    });
  });

  group('error messages', () {
    String msg(ApiException e, String what) => extrasErrorMessage(e, what: what);

    test('an old server (plain 404) says to update it, for each feature', () {
      const old = ApiException(code: 'BAD_RESPONSE', message: '', status: 404);
      expect(isOldServer(old), isTrue);
      expect(msg(old, 'receipts'), 'Update the server to use receipts.');
      expect(msg(old, 'splits'), 'Update the server to use splits.');
    });

    test('receipt reasons have their own words', () {
      ApiException r(String reason) => ApiException(code: 'VALIDATION_ERROR', message: 'x', status: 400, reason: reason);
      expect(msg(r('TOO_LARGE'), 'receipts'), contains('too large'));
      expect(msg(r('UNSUPPORTED_TYPE'), 'receipts'), contains('JPEG'));
      expect(msg(r('TOO_MANY'), 'receipts'), contains('5 receipts'));
      expect(msg(r('QUOTA_EXCEEDED'), 'receipts'), contains('limit'));
    });

    test('a 409 shows the server\'s own words, and says why only when it sent none', () {
      const told = ApiException(code: 'CONFLICT', message: 'This capture is not reviewed yet.', status: 409);
      expect(msg(told, 'splits'), 'This capture is not reviewed yet.');
      const silent = ApiException(code: 'CONFLICT', message: '', status: 409);
      expect(msg(silent, 'splits'), contains("can't be split"));
    });

    test('the API\'s own not found stays not found, with the right noun', () {
      const gone = ApiException(code: 'NOT_FOUND', message: 'x', status: 404);
      expect(isOldServer(gone), isFalse);
      expect(msg(gone, 'splits'), 'This transaction no longer exists.');
      expect(msg(gone, 'receipts'), contains('receipt'));
    });
  });

  group('compressReceipt', () {
    test('a photo that already fits is returned as it is', () async {
      final small = Uint8List.fromList(List.filled(1000, 7));
      expect(identical(await compressReceipt(small), small), isTrue);
    });

    test('a big photo is shrunk to a JPEG under the limit, longest side at most 2000', () async {
      final rnd = math.Random(1);
      final big = img.Image(width: 2300, height: 1500);
      for (final p in big) {
        p.setRgb(rnd.nextInt(256), rnd.nextInt(256), rnd.nextInt(256));
      }
      final png = Uint8List.fromList(img.encodePng(big, level: 0));
      expect(png.length, greaterThan(maxReceiptBytes), reason: 'the fixture is too big on purpose');
      final out = await compressReceipt(png);
      expect(out.length, lessThanOrEqualTo(maxReceiptBytes));
      final back = img.decodeJpg(out)!;
      expect(math.max(back.width, back.height), lessThanOrEqualTo(receiptLongSide));
    });

    test('something that is not an image and too big says it cannot be read, not that it is too large', () async {
      expect(compressReceipt(Uint8List(maxReceiptBytes + 10)), throwsA(isA<ReceiptUnreadable>()));
    });

    test('a file with too many pixels is refused before it is decoded', () {
      final wide = Uint8List.fromList(img.encodePng(img.Image(width: 400, height: 300)));
      expect(() => reencodeReceipt(wide, maxPixels: 100000), throwsA(isA<ReceiptUnreadable>()));
      expect(reencodeReceipt(wide), isNotNull, reason: 'under the cap it is fine');
    });

    test('a photo taken sideways comes out upright', () {
      // 300 wide, 100 high, flagged "rotate 90 degrees": upright it is 100 wide, 300 high.
      final sideways = img.Image(width: 300, height: 100);
      img.fill(sideways, color: img.ColorRgb8(200, 30, 30));
      sideways.exif.imageIfd.orientation = 6;
      final jpg = Uint8List.fromList(img.encodeJpg(sideways, quality: 90));
      final out = reencodeReceipt(jpg)!;
      final back = img.decodeJpg(out)!;
      expect(back.height, greaterThan(back.width));
      expect((back.width, back.height), (100, 300));
    });
  });

  group('requests', () {
    test('a receipt goes up as the raw bytes, octet-stream, with the given key', () async {
      final t = makeApi((o) => ok({'id': 'r1', 'transactionId': 't1', 'contentType': 'image/jpeg', 'size': 5, 'createdAt': '2026-10-24T10:00:00.000Z'}, status: 201));
      final bytes = Uint8List.fromList([1, 2, 3, 4, 5]);
      final meta = await t.api.uploadReceipt('t/1', bytes, idempotencyKey: 'rcpt-1');
      final r = t.adapter.seen.single;
      expect(r.options.method, 'POST');
      expect(r.options.uri.path, '/api/integrations/transactions/t%2F1/receipts');
      expect(r.options.headers['Idempotency-Key'], 'rcpt-1');
      expect(r.options.headers['Authorization'], 'Bearer etk_test');
      expect(r.options.contentType, 'application/octet-stream');
      expect(r.body, bytes, reason: 'the body is the file, not JSON');
      expect(meta.id, 'r1');
      expect(meta.contentType, 'image/jpeg');
    });

    test('without a key a fresh one is made', () async {
      final t = makeApi((o) => ok({'id': 'r1', 'transactionId': 't1', 'contentType': 'image/png', 'size': 1}, status: 201));
      await t.api.uploadReceipt('t1', Uint8List.fromList([9]));
      expect(t.adapter.seen.single.options.headers['Idempotency-Key'], 'auto-key');
    });

    test('an upload refusal keeps its reason', () async {
      final t = makeApi((o) => fail(400, 'VALIDATION_ERROR', reason: 'TOO_LARGE'));
      await expectLater(
        t.api.uploadReceipt('t1', Uint8List.fromList([1])),
        throwsA(isA<ApiException>().having((e) => e.reason, 'reason', 'TOO_LARGE')),
      );
    });

    test('a receipt image comes back as bytes; a failure is mapped from the envelope', () async {
      var good = true;
      final t = makeApi((o) => good ? (status: 200, body: null, bytes: tinyPng) : fail(404, 'NOT_FOUND', message: 'gone'));
      expect(await t.api.receiptBytes('r1'), tinyPng);
      expect(t.adapter.seen.single.options.uri.path, '/api/integrations/receipts/r1');
      good = false;
      await expectLater(t.api.receiptBytes('r1'), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'NOT_FOUND')));
    });

    test('an error on a receipt image is read from its bytes: a missing receipt stays NOT_FOUND', () async {
      final t = makeApi((o) => fail(404, 'NOT_FOUND', message: 'Receipt not found'));
      await expectLater(
        t.api.receiptBytes('r1'),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'NOT_FOUND').having((e) => isOldServer(e), 'old server', isFalse)),
      );
      // A plain 404 with no envelope is the old server.
      final old = makeApi((o) => (status: 404, body: null, bytes: utf8.encode('<html>nope</html>')));
      await expectLater(old.api.receiptBytes('r1'), throwsA(isA<ApiException>().having((e) => isOldServer(e), 'old server', isTrue)));
    });

    test('the same when Dio throws the bad response itself, with the body as bytes', () async {
      final adapter = _Raw((o) => fail(404, 'NOT_FOUND', message: 'Receipt not found'));
      final dio = Dio()..httpClientAdapter = adapter;
      dio.interceptors.add(
        InterceptorsWrapper(
          onResponse: (res, handler) => handler.reject(DioException.badResponse(statusCode: res.statusCode ?? 0, requestOptions: res.requestOptions, response: res)),
        ),
      );
      final api = TxnExtrasApi(ReviewApi(auth: FixedAuth('https://money.example.com', 'etk_test'), dio: dio));
      await expectLater(api.receiptBytes('r1'), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'NOT_FOUND')));
    });

    test('receipts and splits are read from the envelope', () async {
      final t = makeApi((o) {
        if (o.uri.path.endsWith('/receipts')) {
          return ok([
            {'id': 'a', 'transactionId': 't1', 'contentType': 'image/png', 'size': 10, 'createdAt': '2026-10-24T10:00:00.000Z'},
            {'id': 'b', 'transactionId': 't1', 'contentType': 'image/jpeg', 'size': 20},
          ]);
        }
        return ok({
          'splitGroupId': 'g1',
          'total': 1000,
          'lines': [
            {'id': 'l1', 'category': 'food', 'amount': 600, 'description': 'Dinner'},
            {'id': 'l2', 'category': 'bills', 'amount': 400, 'description': null},
          ],
        });
      });
      final receipts = await t.api.receipts('t1');
      expect([for (final r in receipts) r.id], ['a', 'b']);
      expect(receipts.first.createdAt, isNotNull);
      final split = await t.api.splits('t1');
      expect(split.isSplit, isTrue);
      expect(split.total, 1000);
      expect(split.lines.first.description, 'Dinner');
      expect(split.lines.last.description, isNull);
    });

    test('a plain row answers one line and no group: not a split', () async {
      final t = makeApi((o) => ok({'splitGroupId': null, 'total': 500, 'lines': [{'id': 'l1', 'category': 'food', 'amount': 500}]}));
      expect((await t.api.splits('t1')).isSplit, isFalse);
    });

    test('replacing the split sends the lines with a key', () async {
      final t = makeApi((o) => ok({'ok': true}));
      await t.api.replaceSplits(
        't1',
        const [SplitLine(category: ' food ', amount: 600, description: ' Dinner '), SplitLine(category: 'bills', amount: 400)],
        idempotencyKey: 'split-1',
      );
      final r = t.adapter.seen.single;
      expect(r.options.method, 'PUT');
      expect(r.options.uri.path, '/api/integrations/transactions/t1/splits');
      expect(r.options.headers['Idempotency-Key'], 'split-1');
      expect(jsonDecode(utf8.decode(r.body)), {
        'splits': [
          {'category': 'food', 'amount': 600, 'description': 'Dinner'},
          {'category': 'bills', 'amount': 400},
        ],
      });
    });

    test('create sends tags and split lines; update sends tags (empty clears)', () async {
      final t = makeApi((o) => ok({'id': 'x'}, status: 201));
      final tx = TransactionsApi(t.review);
      await tx.create(
        accountId: 'a',
        type: 'expense',
        amount: 1000,
        category: 'food',
        date: DateTime.utc(2026),
        tags: const ['trip'],
        splits: const [SplitLine(category: 'food', amount: 600), SplitLine(category: 'bills', amount: 400)],
      );
      final body = jsonDecode(utf8.decode(t.adapter.seen.single.body)) as Map;
      expect(body['tags'], ['trip']);
      expect(body['amount'], 1000);
      expect((body['splits'] as List).length, 2);

      await tx.update('t1', tags: const []);
      expect(jsonDecode(utf8.decode(t.adapter.seen.last.body)), {'tags': <String>[]});
    });

    test('create leaves tags and splits out when there are none', () async {
      final t = makeApi((o) => ok({'id': 'x'}, status: 201));
      await TransactionsApi(t.review).create(accountId: 'a', type: 'expense', amount: 1, category: 'x', date: DateTime.utc(2026), tags: const []);
      final body = jsonDecode(utf8.decode(t.adapter.seen.single.body)) as Map;
      expect(body.containsKey('tags'), isFalse);
      expect(body.containsKey('splits'), isFalse);
    });

    test('the ledger filters by tag on the server', () async {
      final t = makeApi((o) => ok({'data': [], 'total': 0, 'skip': 0, 'limit': 30}));
      await t.review.transactions(tag: 'trip');
      expect(t.adapter.seen.single.options.uri.queryParameters['tag'], 'trip');
    });

    test('tags come back without link tags in the suggestions provider', () async {
      final c = ProviderContainer(overrides: [txnExtrasApiProvider.overrideWithValue(_FakeExtras())]);
      addTearDown(c.dispose);
      expect(await c.read(tagSuggestionsProvider.future), ['trip', 'work']);
    });

    test('a ledger row reads its tags, receipts and split group', () {
      final row = txnRow('l3', more: {'tags': ['trip', 'loan:1'], 'attachments': ['r1', 'r2'], 'splitGroupId': 'g1'});
      expect(row.tags, ['trip', 'loan:1']);
      expect(row.attachments, ['r1', 'r2']);
      expect(row.splitGroupId, 'g1');
      expect(txnRow('l1').tags, isEmpty, reason: 'an older server sends none');
      expect(txnRow('l1').splitGroupId, isNull);
    });
  });

  group('activity by tag', () {
    test('a tag filter reads the tagged page loader, and others do not', () async {
      final calls = <String>[];
      final c = ProviderContainer(
        overrides: [
          transactionFetcherProvider.overrideWithValue(({required skip, required limit, type, accountId, search, category, dateFrom, dateTo}) async {
            calls.add('plain');
            return const TransactionPage();
          }),
          taggedTransactionFetcherProvider.overrideWithValue(({required skip, required limit, required tag, type, accountId, search, category, dateFrom, dateTo}) async {
            calls.add('tag:$tag');
            return const TransactionPage();
          }),
        ],
      );
      addTearDown(c.dispose);
      final feed = c.read(activityFeedProvider.notifier);
      await Future<void>.delayed(Duration.zero);
      await feed.setFilter(const ActivityFilter(tag: 'trip'));
      await feed.setFilter(const ActivityFilter());
      expect(calls, containsAllInOrder(['plain', 'tag:trip', 'plain']));
      expect(const ActivityFilter(tag: 'trip').hasSheetFilters, isTrue);
      expect(const ActivityFilter(tag: 'trip').copyWith(tag: () => null).tag, isNull);
    });
  });

  group('tag editor', () {
    Future<List<String>> pump(WidgetTester tester, {List<String> start = const [], double scale = 1}) async {
      usePhone(tester);
      var tags = [...start];
      await tester.pumpWidget(
        harness(
          screen: Scaffold(
            body: StatefulBuilder(
              builder: (context, set) => Padding(
                padding: const EdgeInsets.all(16),
                child: TagEditor(tags: tags, onChanged: (v) => set(() => tags = v)),
              ),
            ),
          ),
          brightness: Brightness.light,
          textScale: scale,
          native: FakeNative(),
          extra: [txnExtrasApiProvider.overrideWithValue(_FakeExtras())],
        ),
      );
      await tester.pumpAndSettle();
      return tags;
    }

    testWidgets('Enter adds a normalised tag, a comma ends one, a suggestion adds in one tap', (tester) async {
      await pump(tester);
      await tester.enterText(find.byType(TextField), '  Road Trip ');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('road trip'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'food,cafe,');
      await tester.pumpAndSettle();
      expect(find.text('food'), findsOneWidget);
      expect(find.text('cafe'), findsOneWidget);
      expect(find.text('3 of 10'), findsOneWidget);

      await tester.tap(find.text('trip'));
      await tester.pumpAndSettle();
      expect(find.text('4 of 10'), findsOneWidget, reason: 'the suggestion became a tag');
    });

    testWidgets('a colon, a repeat and a long tag are refused in place', (tester) async {
      await pump(tester, start: const ['trip']);
      await tester.enterText(find.byType(TextField), 'a:b');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text("Tags can't contain : or ;"), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'TRIP');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Already added.'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'x' * 41);
      await tester.pump();
      expect(find.text('Tags can be up to 40 characters.'), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byWidgetPredicate((w) => w is Semantics && (w.properties.label ?? '').startsWith('Tag ') && (w.properties.label ?? '').endsWith('. Remove')), findsOneWidget, reason: 'only trip; nothing was added');
      expect(find.text('Tags can be up to 40 characters.'), findsOneWidget);
    });

    testWidgets('at ten tags the field closes and says so', (tester) async {
      await pump(tester, start: [for (var i = 0; i < 10; i++) 't$i']);
      expect(find.text('Up to 10 tags'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
    });

    testWidgets('a tag is removed with its cross', (tester) async {
      await pump(tester, start: const ['trip', 'work']);
      await tester.tap(sem('Tag trip. Remove'));
      await tester.pumpAndSettle();
      expect(sem('Tag trip. Remove'), findsNothing);
      expect(find.text('1 of 10'), findsOneWidget);
    });
  });

  group('split editor', () {
    Future<void> openEditor(WidgetTester tester, {int total = 10000, List<SplitLine> initial = const [], double scale = 1, Brightness b = Brightness.light, Future<String?> Function(List<SplitLine>)? save}) async {
      usePhone(tester, logical: const Size(360, 900));
      await tester.pumpWidget(
        harness(
          screen: Scaffold(body: SplitEditorSheet(total: total, initial: initial, save: save, firstCategory: 'food')),
          brightness: b,
          textScale: scale,
          native: FakeNative(),
        ),
      );
      await tester.pumpAndSettle();
    }

    FilledButton useButton(WidgetTester tester) => tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Use this split'));
    Finder amountField(int i) => find.byType(TextField).at(i);

    testWidgets('it starts with the whole amount on one line and a blank second; nothing to save until it adds up', (tester) async {
      await openEditor(tester);
      expect(find.text('₹100.00'), findsNothing, reason: 'the total is in the caption, the left figure is zero');
      expect(find.text('Adds up'), findsNothing);
      expect(find.text('Fill in every line'), findsOneWidget);
      expect(find.text('Total ₹100.00'), findsOneWidget);
      expect(useButton(tester).onPressed, isNull, reason: 'the second line has no category or amount');
    });

    testWidgets('the figure says how much is left, then over, then that it adds up', (tester) async {
      await openEditor(tester, initial: const [SplitLine(category: 'food', amount: 6000), SplitLine(category: 'bills', amount: 3000)]);
      expect(find.text('₹10.00 left'), findsOneWidget);
      expect(useButton(tester).onPressed, isNull);

      await tester.enterText(amountField(1), '50');
      await tester.pump();
      expect(find.text('₹10.00 over'), findsOneWidget);
      expect(useButton(tester).onPressed, isNull);

      await tester.enterText(amountField(1), '40');
      await tester.pump();
      expect(find.text('Adds up'), findsOneWidget);
      expect(useButton(tester).onPressed, isNotNull);
    });

    testWidgets('Split equally shares the total, leftover paise first', (tester) async {
      await openEditor(tester, total: 10000, initial: const [SplitLine(category: 'food', amount: 1), SplitLine(category: 'bills', amount: 1), SplitLine(category: 'rent', amount: 1)]);
      await tester.tap(find.text('Split equally'));
      await tester.pump();
      expect(tester.widget<TextField>(amountField(0)).controller!.text, '33.34');
      expect(tester.widget<TextField>(amountField(1)).controller!.text, '33.33');
      expect(find.text('Adds up'), findsOneWidget);
    });

    testWidgets('lines can be added up to 20 and removed down to 2', (tester) async {
      await openEditor(tester, initial: const [SplitLine(category: 'food', amount: 5000), SplitLine(category: 'bills', amount: 5000)]);
      expect(find.byTooltip('Remove line 1'), findsNothing, reason: 'two lines is the least');
      final list = find.byType(Scrollable).first;
      for (var i = 0; i < 18; i++) {
        await tester.dragUntilVisible(find.text('Add line'), list, const Offset(0, -200));
        await tester.tap(find.text('Add line'));
        await tester.pump();
      }
      await tester.dragUntilVisible(find.text('Up to 20 lines.'), list, const Offset(0, -200));
      expect(find.text('Up to 20 lines.'), findsOneWidget);
      await tester.dragUntilVisible(find.byTooltip('Remove line 20'), list, const Offset(0, -200));
      await tester.tap(find.byTooltip('Remove line 20'));
      await tester.pumpAndSettle();
      expect(find.text('Up to 20 lines.'), findsNothing, reason: 'back to 19');
    });

    testWidgets('a category is picked from the tiles and shown on the line', (tester) async {
      await openEditor(tester, initial: const [SplitLine(category: 'food', amount: 5000), SplitLine(category: '', amount: 5000)]);
      await tester.tap(find.text('Choose category'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(Wrap), matching: find.text('Transport')).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Transport'), findsOneWidget);
      expect(useButton(tester).onPressed, isNotNull);
    });

    testWidgets('with a save callback it stays open on a failure, then closes on success', (tester) async {
      var fail = true;
      final saved = <List<SplitLine>>[];
      await openEditor(
        tester,
        initial: const [SplitLine(category: 'food', amount: 6000), SplitLine(category: 'bills', amount: 4000)],
        save: (lines) async {
          if (fail) return 'Update the server to use splits.';
          saved.add(lines);
          return null;
        },
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save split'));
      await tester.pumpAndSettle();
      expect(find.text('Update the server to use splits.'), findsOneWidget);
      expect(saved, isEmpty);
      fail = false;
      await tester.tap(find.widgetWithText(FilledButton, 'Save split'));
      await closeSheet(tester);
      expect(saved.single.map((l) => l.amount), [6000, 4000]);
    });

    testWidgets('the amount prefix is the base currency symbol, not a fixed rupee sign', (tester) async {
      useBaseCurrency('USD');
      addTearDown(() => useBaseCurrency('INR'));
      await openEditor(tester, initial: const [SplitLine(category: 'food', amount: 6000), SplitLine(category: 'bills', amount: 4000)]);
      expect(find.text(r'$ '), findsNWidgets(2));
      expect(find.text('₹ '), findsNothing);
    });

    testWidgets('hide balance masks the totals', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      await tester.pumpWidget(
        harness(
          screen: const Scaffold(body: SplitEditorSheet(total: 10000, initial: [SplitLine(category: 'food', amount: 6000), SplitLine(category: 'bills', amount: 3000)])),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [balanceHiddenProvider.overrideWith(() => _Hidden())],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Total ••••'), findsOneWidget);
      expect(find.text('•••• left'), findsOneWidget);
      expect(find.textContaining('₹'), findsWidgets, reason: 'the typed amounts and rupee prefixes remain');
      expect(find.text('Total ₹100.00'), findsNothing);
    });
  });

  group('add a transaction with extras', () {
    late _FakeTx tx;
    late _FakeExtras extras;
    late _FakePicker picker;
    late List<String> confirmed;

    Future<void> openAdd(WidgetTester tester) async {
      usePhone(tester, logical: const Size(400, 1000));
      tx = _FakeTx();
      extras = _FakeExtras();
      picker = _FakePicker(tinyPng);
      confirmed = [];
      await tester.pumpWidget(
        harness(
          screen: withNewEntry(const ActivityScreen()),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [
            transactionsApiProvider.overrideWithValue(tx),
            txnExtrasApiProvider.overrideWithValue(extras),
            receiptPickerProvider.overrideWithValue(picker),
            reviewApiProvider.overrideWithValue(_ConfirmApi(confirmed)),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('New entry'));
      await tester.pumpAndSettle();
    }

    Finder inSheet(Finder f) => find.descendant(of: find.byType(AddTransactionSheet), matching: f);

    Future<void> typeAmount(WidgetTester tester, String digits) async {
      for (final d in digits.split('')) {
        await tester.tap(find.descendant(of: find.byType(AmountKeypad), matching: find.text(d)));
        await tester.pump();
      }
    }

    // The sheet's list builds only what is near the screen: scroll to it.
    Future<void> scrollTo(WidgetTester tester, Finder f) async {
      await tester.dragUntilVisible(f, inSheet(find.byType(Scrollable)).first, const Offset(0, -150));
      await tester.pumpAndSettle();
    }

    testWidgets('tags, a split and a receipt are sent: the lines and tags in the create, the photo after it', (tester) async {
      await openAdd(tester);
      await typeAmount(tester, '300');

      await scrollTo(tester, inSheet(find.text('Split')));
      await tester.tap(inSheet(find.text('Split')));
      await tester.pumpAndSettle();
      expect(find.text('Total ₹300.00'), findsOneWidget);
      await tester.tap(find.text('Split equally'));
      await tester.pump();
      await pickCategories(tester, ['Food', 'Bills']);
      await tester.tap(find.widgetWithText(FilledButton, 'Use this split'));
      await tester.pumpAndSettle();
      expect(inSheet(find.text('Split in 2')), findsOneWidget);

      await scrollTo(tester, inSheet(find.text('Add tags')));
      await tester.tap(inSheet(find.text('Add tags')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Trip');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(inSheet(find.text('1 tag')), findsOneWidget);

      await scrollTo(tester, inSheet(find.text('Add receipt')));
      await tester.tap(inSheet(find.text('Add receipt')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose from gallery'));
      await tester.pumpAndSettle();
      expect(picker.last, ReceiptSource.gallery);
      expect(inSheet(find.text('1 receipt')), findsOneWidget);

      final add = find.widgetWithText(FilledButton, 'Add expense');
      expect(tester.widget<FilledButton>(add).onPressed, isNotNull, reason: 'the split brings the categories');
      await tester.tap(add);
      await closeSheet(tester);

      expect(tx.created, [
        {
          'accountId': 'acc1',
          'amount': 30000,
          'originalAmount': null,
          'originalCurrency': null,
          'category': 'food',
          'tags': ['trip'],
          'splits': ['food:15000', 'bills:15000'],
        },
      ]);
      expect(confirmed, isEmpty, reason: 'a split is never queued for review');
      expect(extras.uploads.map((u) => u.id), ['new1'], reason: 'the photo goes to the new transaction');
      expect(extras.uploads.single.size, tinyPng.length);
      expect(find.byType(AddTransactionSheet), findsNothing);
    });

    testWidgets('a plain add sends no split and still marks it reviewed', (tester) async {
      await openAdd(tester);
      await typeAmount(tester, '40');
      await tester.tap(find.descendant(of: find.byType(AddTransactionSheet), matching: find.text('Food')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add expense'));
      await closeSheet(tester);
      expect(tx.created.single['splits'], isNull);
      expect(tx.created.single['tags'], isEmpty);
      expect(confirmed, ['new1']);
      expect(extras.uploads, isEmpty);
    });

    testWidgets('a split cannot start without an amount', (tester) async {
      await openAdd(tester);
      await scrollTo(tester, inSheet(find.text('Split')));
      await tester.tap(inSheet(find.text('Split')));
      await tester.pumpAndSettle();
      expect(find.text('Enter the amount first, then split it.'), findsOneWidget);
      expect(find.byType(SplitEditorSheet), findsNothing);
    });

    testWidgets('changing the amount after a split blocks the save until it is fixed', (tester) async {
      await openAdd(tester);
      await typeAmount(tester, '100');
      await scrollTo(tester, inSheet(find.text('Split')));
      await tester.tap(inSheet(find.text('Split')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Split equally'));
      await tester.pump();
      await pickCategories(tester, ['Food', 'Bills']);
      await tester.tap(find.widgetWithText(FilledButton, 'Use this split'));
      await tester.pumpAndSettle();
      expect(inSheet(find.text('Split in 2')), findsOneWidget);

      await typeAmount(tester, '5');
      await scrollTo(tester, inSheet(find.text('Fix the split')));
      expect(inSheet(find.text('Fix the split')), findsOneWidget);
      expect(inSheet(find.textContaining("don't add up")), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Add expense')).onPressed, isNull);
    });

    testWidgets('switching to a credit drops the split', (tester) async {
      await openAdd(tester);
      await typeAmount(tester, '100');
      await scrollTo(tester, inSheet(find.text('Split')));
      await tester.tap(inSheet(find.text('Split')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Split equally'));
      await tester.pump();
      await pickCategories(tester, ['Food', 'Bills']);
      await tester.tap(find.widgetWithText(FilledButton, 'Use this split'));
      await tester.pumpAndSettle();
      await tester.drag(inSheet(find.byType(Scrollable)).first, const Offset(0, 1500));
      await tester.pumpAndSettle();
      await tester.tap(inSheet(find.text('Received')));
      await tester.pumpAndSettle();
      expect(inSheet(find.text('Split in 2')), findsNothing);
      expect(inSheet(find.text('Split')), findsNothing, reason: 'income cannot be split');
    });

    testWidgets('a photo that does not upload keeps the transaction, locks the form and retries only the photo', (tester) async {
      await openAdd(tester);
      extras.failUpload = const ApiException(code: 'VALIDATION_ERROR', message: 'x', status: 400, reason: 'TOO_LARGE');
      await typeAmount(tester, '40');
      await tester.tap(inSheet(find.text('Food')));
      await tester.pumpAndSettle();
      await scrollTo(tester, inSheet(find.text('Add receipt')));
      await tester.tap(inSheet(find.text('Add receipt')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Take a photo'));
      await tester.pumpAndSettle();
      expect(picker.last, ReceiptSource.camera);

      await tester.tap(find.widgetWithText(FilledButton, 'Add expense'));
      await closeSheet(tester);
      expect(tx.created, hasLength(1));
      expect(find.byType(AddTransactionSheet), findsOneWidget, reason: 'stays open');
      expect(find.textContaining("The transaction is saved, but a photo didn't upload."), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Try uploading again'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Add expense'), findsNothing, reason: 'no second add');

      await tester.tap(find.widgetWithText(FilledButton, 'Try uploading again'));
      await closeSheet(tester);
      expect(tx.created, hasLength(1), reason: 'the transaction is not added twice');
      expect(extras.uploads.single.id, 'new1');
      expect(find.byType(AddTransactionSheet), findsNothing);
    });

    testWidgets('after a failed photo the person can finish without it', (tester) async {
      await openAdd(tester);
      extras.failUpload = const ApiException(code: 'NETWORK', message: '');
      await typeAmount(tester, '40');
      await tester.tap(inSheet(find.text('Food')));
      await tester.pumpAndSettle();
      await scrollTo(tester, inSheet(find.text('Add receipt')));
      await tester.tap(inSheet(find.text('Add receipt')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose from gallery'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add expense'));
      await closeSheet(tester);
      await tester.tap(find.text('Done without the photos'));
      await tester.pumpAndSettle();
      expect(find.byType(AddTransactionSheet), findsNothing);
      expect(find.text('Added ₹40.00'), findsOneWidget);
    });

    testWidgets('a photo can be removed before saving, after asking', (tester) async {
      await openAdd(tester);
      await scrollTo(tester, inSheet(find.text('Add receipt')));
      await tester.tap(inSheet(find.text('Add receipt')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose from gallery'));
      await tester.pumpAndSettle();
      expect(inSheet(find.text('1 receipt')), findsOneWidget);
      await tester.drag(inSheet(find.byType(Scrollable)).first, const Offset(0, -400));
      await tester.pumpAndSettle();
      await tester.tap(sem('Remove photo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove').last);
      await tester.pumpAndSettle();
      expect(inSheet(find.text('Add receipt')), findsOneWidget);
    });

    testWidgets('a denied camera says how to allow it and offers the gallery', (tester) async {
      await openAdd(tester);
      picker.error = PlatformException(code: 'camera_access_denied');
      await scrollTo(tester, inSheet(find.text('Add receipt')));
      await tester.tap(inSheet(find.text('Add receipt')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Take a photo'));
      await tester.pumpAndSettle();
      expect(find.textContaining('camera is off'), findsOneWidget);
      expect(inSheet(find.text('1 receipt')), findsNothing, reason: 'nothing was added');
    });
  });

  group('transaction detail', () {
    late _FakeTx tx;
    late _FakeExtras extras;
    late _FakePicker picker;

    Future<void> openDetail(WidgetTester tester, LedgerTransaction row, {double scale = 1, Brightness b = Brightness.light, Size size = const Size(400, 1400)}) async {
      usePhone(tester, logical: size);
      await tester.pumpWidget(
        harness(
          screen: Scaffold(body: LedgerDetailSheet(txn: row)),
          brightness: b,
          textScale: scale,
          native: FakeNative(),
          extra: [
            transactionsApiProvider.overrideWithValue(tx),
            txnExtrasApiProvider.overrideWithValue(extras),
            receiptPickerProvider.overrideWithValue(picker),
          ],
        ),
      );
      await tester.pumpAndSettle();
    }

    setUp(() {
      tx = _FakeTx();
      extras = _FakeExtras();
      picker = _FakePicker(tinyPng);
    });

    testWidgets('own tags show as pills and link tags stay out of sight', (tester) async {
      await openDetail(tester, txnRow('l3', more: {'tags': ['trip', 'loan:abc', 'loan_principal']}));
      expect(find.text('trip'), findsOneWidget);
      expect(find.textContaining('loan'), findsNothing);
      expect(find.text('Edit tags'), findsOneWidget);
    });

    testWidgets('tags are changed from the detail and saved with a PATCH', (tester) async {
      await openDetail(tester, txnRow('l3'));
      expect(find.text('Add tags'), findsOneWidget);
      await tester.tap(find.text('Add tags'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'work');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done').last);
      await tester.pumpAndSettle();
      expect(tx.updated.single, {'id': 'l3', 'tags': ['work']});
      expect(find.text('work'), findsOneWidget);
      expect(find.text('Edit tags'), findsOneWidget);
    });

    testWidgets('a plain expense offers a split; saving sends the lines and closes with a toast', (tester) async {
      await openDetail(tester, txnRow('l3'));
      await tester.tap(find.text('Split across categories'));
      await tester.pumpAndSettle();
      expect(find.text('Total ₹328.96'), findsOneWidget);
      await tester.tap(find.text('Split equally'));
      await tester.pump();
      await pickCategories(tester, ['Bills']);
      await tester.tap(find.widgetWithText(FilledButton, 'Save split'));
      await closeSheet(tester);
      expect(extras.replaced.single, ['food:16448', 'bills:16448']);
    });

    testWidgets('a split row shows its lines and the total, and Edit split opens them', (tester) async {
      extras.splitInfo = const SplitInfo(
        splitGroupId: 'g1',
        total: 10000,
        lines: [SplitLine(category: 'food', amount: 6000, id: 'a'), SplitLine(category: 'bills', amount: 4000, id: 'b')],
      );
      await openDetail(tester, txnRow('l3', more: {'splitGroupId': 'g1'}));
      expect(find.text('₹60.00'), findsOneWidget);
      expect(find.text('₹40.00'), findsOneWidget);
      expect(find.text('Together ₹100.00'), findsOneWidget);
      await tester.tap(find.text('Edit split'));
      await tester.pumpAndSettle();
      expect(find.text('Adds up'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Save split'), findsOneWidget);
    });

    testWidgets('an older server says to update it, in the editor and for receipts', (tester) async {
      extras.failReceipts = const ApiException(code: 'BAD_RESPONSE', message: '', status: 404);
      extras.failReplace = const ApiException(code: 'BAD_RESPONSE', message: '', status: 404);
      await openDetail(tester, txnRow('l3'));
      expect(find.text('Update the server to attach receipts.'), findsOneWidget);
      await tester.tap(find.text('Split across categories'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Split equally'));
      await tester.pump();
      await pickCategories(tester, ['Bills']);
      await tester.tap(find.widgetWithText(FilledButton, 'Save split'));
      await tester.pumpAndSettle();
      expect(find.text('Update the server to use splits.'), findsOneWidget);
    });

    testWidgets('receipts show as thumbnails; a photo is added, uploaded and listed', (tester) async {
      extras.existing = [const ReceiptMeta(id: 'r0', contentType: 'image/png', size: 100)];
      await openDetail(tester, txnRow('l3'));
      expect(sem('Receipt 1 of 1. Open'), findsOneWidget);
      await tester.tap(sem('Add receipt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose from gallery'));
      await tester.pumpAndSettle();
      expect(extras.uploads.single.id, 'l3');
      expect(sem('Receipt 2 of 2. Open'), findsOneWidget);
    });

    testWidgets('a failed upload shows its reason and a tap on the photo retries with the same key', (tester) async {
      extras.failUpload = const ApiException(code: 'VALIDATION_ERROR', message: 'x', status: 400, reason: 'UNSUPPORTED_TYPE');
      await openDetail(tester, txnRow('l3'));
      await tester.tap(sem('Add receipt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose from gallery'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Only JPEG, PNG, WebP or HEIC photos work.'), findsOneWidget);
      await tester.tap(sem('Photo did not upload. Try again'));
      await tester.pumpAndSettle();
      expect(extras.uploads, hasLength(1));
      expect(find.textContaining('Only JPEG'), findsNothing);
    });

    testWidgets('five receipts is the most: no add tile', (tester) async {
      extras.existing = [for (var i = 0; i < 5; i++) ReceiptMeta(id: 'r$i', contentType: 'image/png', size: 1)];
      await openDetail(tester, txnRow('l3'));
      expect(sem('Add receipt'), findsNothing);
      expect(find.textContaining('5 receipts is the most'), findsOneWidget);
    });

    testWidgets('the viewer opens a photo and deletes it after asking', (tester) async {
      extras.existing = [const ReceiptMeta(id: 'r0', contentType: 'image/png', size: 100), const ReceiptMeta(id: 'r1', contentType: 'image/png', size: 100)];
      await openDetail(tester, txnRow('l3'));
      await tester.tap(sem('Receipt 2 of 2. Open'));
      await tester.pumpAndSettle();
      expect(find.text('2 of 2'), findsOneWidget);
      await tester.tap(find.byTooltip('Delete receipt'));
      await tester.pumpAndSettle();
      expect(find.text('Delete this receipt?'), findsOneWidget);
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();
      expect(extras.deleted, ['r1']);
      expect(find.text('1 of 1'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(sem('Receipt 2 of 2. Open'), findsNothing);
    });

    testWidgets('a transfer has no tags, split or receipts', (tester) async {
      await openDetail(tester, txnRow('l4'));
      expect(find.text('Add tags'), findsNothing);
      expect(find.text('Split across categories'), findsNothing);
      expect(find.text('Receipts'.toUpperCase()), findsNothing);
    });

    testWidgets('income can have tags and receipts but not a split', (tester) async {
      await openDetail(tester, txnRow('l1'));
      expect(find.text('Add tags'), findsOneWidget);
      expect(find.text('Split across categories'), findsNothing);
      expect(find.text('Receipts'), findsOneWidget);
    });
  });

  group('detail follow-ups', () {
    late _FakeTx tx;
    late _FakeExtras extras;

    Future<void> openDetail(WidgetTester tester, LedgerTransaction row, {bool hidden = false}) async {
      usePhone(tester, logical: const Size(400, 1400));
      tx = _FakeTx();
      extras = _FakeExtras();
      await tester.pumpWidget(
        harness(
          screen: Scaffold(body: LedgerDetailSheet(txn: row)),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [
            transactionsApiProvider.overrideWithValue(tx),
            txnExtrasApiProvider.overrideWithValue(extras),
            if (hidden) balanceHiddenProvider.overrideWith(() => _Hidden()),
          ],
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a retried receipt delete reuses its key', (tester) async {
      await openDetail(tester, txnRow('l3'));
      extras.existing = [const ReceiptMeta(id: 'r0', contentType: 'image/png', size: 1)];
      ProviderScope.containerOf(tester.element(find.byType(LedgerDetailSheet))).invalidate(transactionReceiptsProvider('l3'));
      await tester.pumpAndSettle();
      extras.failDelete = const ApiException(code: 'NETWORK', message: '');
      await tester.tap(sem('Receipt 1 of 1. Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete receipt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();
      expect(find.text("Couldn't reach the server. Check your connection."), findsOneWidget);
      expect(tester.getSize(find.byType(InlineMessage)).height, lessThan(200), reason: 'the message must not cover the viewer');
      await tester.tap(find.byTooltip('Delete receipt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();
      expect(extras.deleteKeys, hasLength(2));
      expect(extras.deleteKeys.first, isNotNull);
      expect(extras.deleteKeys.first, extras.deleteKeys.last, reason: 'one key per receipt: applied once');
      expect(extras.deleted, ['r0']);
    });

    testWidgets('deleting a receipt that is already gone counts as done', (tester) async {
      await openDetail(tester, txnRow('l3'));
      extras.existing = [const ReceiptMeta(id: 'r0', contentType: 'image/png', size: 1)];
      ProviderScope.containerOf(tester.element(find.byType(LedgerDetailSheet))).invalidate(transactionReceiptsProvider('l3'));
      await tester.pumpAndSettle();
      extras.failDelete = const ApiException(code: 'NOT_FOUND', message: 'Receipt not found', status: 404);
      extras.existing = [];
      await tester.tap(sem('Receipt 1 of 1. Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete receipt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('no longer exists'), findsNothing, reason: 'no error: it is gone, which is what was asked');
      expect(find.byTooltip('Delete receipt'), findsNothing, reason: 'the viewer closed with the last photo');
    });

    testWidgets('a repeating payment cannot be split and says why', (tester) async {
      await openDetail(tester, txnRow('l3', more: {'recurringId': 'series1'}));
      expect(find.text("A payment in a repeating series can't be split."), findsOneWidget);
      expect(tester.widget<ListRow>(find.widgetWithText(ListRow, 'Split across categories')).onTap, isNull);
    });

    testWidgets('a spend in another currency cannot be split and says why', (tester) async {
      await openDetail(tester, txnRow('l3', more: {'originalCurrency': 'USD'}));
      expect(find.text("A spend in another currency can't be split."), findsOneWidget);
      expect(tester.widget<ListRow>(find.widgetWithText(ListRow, 'Split across categories')).onTap, isNull);
    });

    testWidgets('hide balance masks the split lines and the total in the detail', (tester) async {
      await openDetail(tester, txnRow('l3', more: {'splitGroupId': 'g1'}), hidden: true);
      extras.splitInfo = const SplitInfo(
        splitGroupId: 'g1',
        total: 10000,
        lines: [SplitLine(category: 'food', amount: 6000, id: 'a'), SplitLine(category: 'bills', amount: 4000, id: 'b')],
      );
      ProviderScope.containerOf(tester.element(find.byType(LedgerDetailSheet))).invalidate(ledgerSplitsProvider('l3'));
      await tester.pumpAndSettle();
      expect(find.text('₹60.00'), findsNothing);
      expect(find.text('₹40.00'), findsNothing);
      expect(find.text('Together ••••'), findsOneWidget);
      expect(find.text('••••'), findsWidgets);
    });

    testWidgets('Disconnect drops the receipt photos, tags and split lines held in memory', (tester) async {
      usePhone(tester, logical: const Size(400, 1800));
      final fake = _FakeExtras();
      await tester.pumpWidget(
        harness(
          screen: const SettingsScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [txnExtrasApiProvider.overrideWithValue(fake)],
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(tester.element(find.byType(SettingsScreen)));
      final sub = container.listen(receiptImageProvider('r1'), (_, _) {});
      addTearDown(sub.close);
      await container.read(receiptImageProvider('r1').future);
      expect(fake.imageFetches, 1);
      await tester.dragUntilVisible(find.widgetWithText(ListRow, 'Disconnect'), find.byType(Scrollable).first, const Offset(0, -300));
      await tester.scrollUntilVisible(find.widgetWithText(ListRow, 'Disconnect'), 300, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.widgetWithText(ListRow, 'Disconnect'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: findDialog, matching: find.text('Disconnect')));
      await tester.pumpAndSettle();
      await container.read(receiptImageProvider('r1').future);
      expect(fake.imageFetches, 2, reason: 'the cached photo was dropped, so it is fetched again');
    });
  });

  group('with currencies', () {
    CurrencyTable table({String base = 'INR', bool flags = false}) => CurrencyTable.fromJson({
      'base': base,
      'canChangeBase': false,
      'currencies': [
        {'code': 'INR', 'name': 'Indian Rupee', 'exponent': 2, if (flags) 'supportedAsBase': true},
        {'code': 'USD', 'name': 'US Dollar', 'exponent': 2, if (flags) 'supportedAsBase': true},
        {'code': 'JPY', 'name': 'Japanese Yen', 'exponent': 0, if (flags) 'supportedAsBase': false},
      ],
      'rates': {'USD': 83.3333, 'JPY': 0.55},
      'rateDate': DateTime.utc(2026, 10, 24).toIso8601String(),
      'stale': false,
    });

    late _FakeTx tx;

    Future<void> openAdd(WidgetTester tester, CurrencyTable t) async {
      usePhone(tester, logical: const Size(400, 1000));
      tx = _FakeTx();
      await tester.pumpWidget(
        harness(
          screen: withNewEntry(const ActivityScreen()),
          brightness: Brightness.light,
          native: FakeNative(),
          defaultCurrencies: false,
          extra: [
            transactionsApiProvider.overrideWithValue(tx),
            txnExtrasApiProvider.overrideWithValue(_FakeExtras()),
            reviewApiProvider.overrideWithValue(_ConfirmApi([])),
            currenciesProvider.overrideWith((ref) async => t),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('New entry'));
      await tester.pumpAndSettle();
    }

    Finder inSheet(Finder f) => find.descendant(of: find.byType(AddTransactionSheet), matching: f);

    Future<void> typeAmount(WidgetTester tester, String digits) async {
      for (final d in digits.split('')) {
        await tester.tap(find.descendant(of: find.byType(AmountKeypad), matching: find.text(d)));
        await tester.pump();
      }
    }

    Future<void> makeSplit(WidgetTester tester) async {
      await tester.dragUntilVisible(inSheet(find.text('Split')), inSheet(find.byType(Scrollable)).first, const Offset(0, -150));
      await tester.pumpAndSettle();
      await tester.tap(inSheet(find.text('Split')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Split equally'));
      await tester.pump();
      await pickCategories(tester, ['Food', 'Bills']);
      await tester.tap(find.widgetWithText(FilledButton, 'Use this split'));
      await tester.pumpAndSettle();
    }

    testWidgets('choosing another currency drops the split and hides the Split chip (the server cannot split a foreign spend)', (tester) async {
      await openAdd(tester, table());
      await typeAmount(tester, '300');
      await makeSplit(tester);
      expect(inSheet(find.text('Split in 2')), findsOneWidget);

      await tester.drag(inSheet(find.byType(Scrollable)).first, const Offset(0, 1500));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('currencyChip')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('currency-USD')));
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(inSheet(find.text('Add tags')), inSheet(find.byType(Scrollable)).first, const Offset(0, -150));
      expect(inSheet(find.text('Split in 2')), findsNothing);
      expect(inSheet(find.text('Split')), findsNothing);
      expect(inSheet(find.text('Add tags')), findsOneWidget, reason: 'tags and receipts stay');

      // Back to rupees: the split is gone, not silently kept.
      await tester.drag(inSheet(find.byType(Scrollable)).first, const Offset(0, 1500));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('currencyChip')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('currency-INR')));
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(inSheet(find.text('Split')), inSheet(find.byType(Scrollable)).first, const Offset(0, -150));
      expect(inSheet(find.text('Split')), findsOneWidget);
      expect(inSheet(find.text('Split in 2')), findsNothing);
    });

    testWidgets('a foreign spend with tags is sent with its original amount and no split', (tester) async {
      await openAdd(tester, table());
      await tester.tap(find.byKey(const Key('currencyChip')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('currency-USD')));
      await tester.pumpAndSettle();
      await typeAmount(tester, '12');
      await tester.tap(inSheet(find.text('Food')));
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(inSheet(find.text('Add tags')), inSheet(find.byType(Scrollable)).first, const Offset(0, -150));
      await tester.pumpAndSettle();
      await tester.tap(inSheet(find.text('Add tags')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Trip');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add expense'));
      await closeSheet(tester);
      expect(tx.created, hasLength(1));
      final sent = tx.created.single;
      expect(sent['tags'], ['trip']);
      expect(sent['originalAmount'], 1200, reason: 'the dollars as typed, in cents');
      expect(sent['originalCurrency'], 'USD');
      expect(sent['amount'], isNull, reason: 'the server converts; no base amount is sent');
      expect(sent['splits'], isNull);
    });

    testWidgets('when the base currency is not supported, a split cannot be saved either', (tester) async {
      await openAdd(tester, table(base: 'JPY', flags: true));
      expect(find.byKey(const Key('baseBlocked')), findsOneWidget);
      await typeAmount(tester, '300');
      await makeSplit(tester);
      expect(inSheet(find.text('Split in 2')), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Add expense')).onPressed, isNull);
      expect(tx.created, isEmpty);
    });

    testWidgets('with a base the app cannot hold, the detail offers no split (new or existing) and says why', (tester) async {
      for (final split in [false, true]) {
        usePhone(tester, logical: const Size(400, 1600));
        final extras = _FakeExtras()
          ..splitInfo = const SplitInfo(
            splitGroupId: 'g1',
            total: 10000,
            lines: [SplitLine(category: 'food', amount: 6000, id: 'a'), SplitLine(category: 'bills', amount: 4000, id: 'b')],
          );
        await tester.pumpWidget(
          harness(
            screen: Scaffold(body: LedgerDetailSheet(txn: txnRow('l3', more: split ? {'splitGroupId': 'g1'} : const {}))),
            brightness: Brightness.light,
            native: FakeNative(),
            defaultCurrencies: false,
            extra: [txnExtrasApiProvider.overrideWithValue(extras), currenciesProvider.overrideWith((ref) async => table(base: 'JPY', flags: true))],
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining("Splitting isn't available while your currency (JPY)"), findsOneWidget, reason: 'split=$split');
        final row = find.widgetWithText(ListRow, split ? 'Edit split' : 'Split across categories');
        expect(tester.widget<ListRow>(row).onTap, isNull);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('hide balance masks a foreign row: the hero, Paid in, Converted and the approximate figure', (tester) async {
      usePhone(tester, logical: const Size(400, 1600));
      await tester.pumpWidget(
        harness(
          screen: Scaffold(
            body: LedgerDetailSheet(
              txn: txnRow('l3', more: {'originalAmount': 1250, 'originalCurrency': 'USD', 'originalExponent': 2, 'rate': 83.3333, 'rateSource': 'provider'}),
            ),
          ),
          brightness: Brightness.light,
          native: FakeNative(),
          defaultCurrencies: false,
          extra: [
            txnExtrasApiProvider.overrideWithValue(_FakeExtras()),
            currenciesProvider.overrideWith((ref) async => table()),
            balanceHiddenProvider.overrideWith(() => _Hidden()),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining(r'$12.50'), findsNothing);
      expect(find.textContaining('≈ ••••'), findsOneWidget);
      expect(find.text('USD · ••••'), findsOneWidget);
      expect(find.widgetWithText(ListRow, 'Converted'), findsOneWidget);
      expect(find.descendant(of: find.widgetWithText(ListRow, 'Converted'), matching: find.text('••••')), findsOneWidget);
      expect(find.textContaining('₹328.96'), findsNothing);
    });

    testWidgets('a foreign row in the detail says it cannot be split, shows what was paid, and keeps tags and receipts', (tester) async {
      usePhone(tester, logical: const Size(400, 1600));
      final extras = _FakeExtras();
      await tester.pumpWidget(
        harness(
          screen: Scaffold(
            body: LedgerDetailSheet(
              txn: txnRow('l3', more: {'originalAmount': 1250, 'originalCurrency': 'USD', 'originalExponent': 2, 'rate': 83.3333, 'rateSource': 'provider'}),
            ),
          ),
          brightness: Brightness.light,
          native: FakeNative(),
          defaultCurrencies: false,
          extra: [txnExtrasApiProvider.overrideWithValue(extras), currenciesProvider.overrideWith((ref) async => table())],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Paid in'), findsOneWidget);
      expect(find.text("A spend in another currency can't be split."), findsOneWidget);
      expect(tester.widget<ListRow>(find.widgetWithText(ListRow, 'Split across categories')).onTap, isNull);
      expect(find.text('Add tags'), findsOneWidget);
    });
  });

  group('layout', () {
    final screens = <String, Widget Function()>{
      'split editor': () => const SplitEditorSheet(
        total: 12345678,
        initial: [
          SplitLine(category: 'groceries', amount: 6000000),
          SplitLine(category: 'entertainment', amount: 3000000),
          SplitLine(category: 'subscriptions', amount: 3345678),
        ],
      ),
      'add sheet': () => const AddTransactionSheet(),
      'detail sheet with extras': () => LedgerDetailSheet(txn: txnRow('l3', more: {'tags': ['a-rather-long-tag-name-for-a-trip', 'work', 'food', 'cafe']})),
    };
    for (final MapEntry(key: name, value: build) in screens.entries) {
      for (final brightness in Brightness.values) {
        for (final scale in [1.0, 2.0]) {
          testWidgets('$name fits at ${scale}x text in ${brightness.name}', (tester) async {
            usePhone(tester);
            final extras = _FakeExtras()..existing = [for (var i = 0; i < 3; i++) ReceiptMeta(id: 'r$i', contentType: 'image/png', size: 1)];
            await tester.pumpWidget(
              harness(
                screen: Scaffold(body: build()),
                brightness: brightness,
                textScale: scale,
                native: FakeNative(),
                extra: [
                  transactionsApiProvider.overrideWithValue(_FakeTx()),
                  txnExtrasApiProvider.overrideWithValue(extras),
                ],
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            final scrollables = find.byType(Scrollable);
            if (scrollables.evaluate().isNotEmpty) {
              await tester.drag(scrollables.first, const Offset(0, -3000));
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
            }
          });
        }
      }
    }

    testWidgets('the tags sheet fits at 2x text', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        harness(
          screen: Scaffold(
            body: Builder(
              builder: (context) => TextButton(onPressed: () => showTagsSheet(context, const ['trip', 'work', 'food']), child: const Text('open')),
            ),
          ),
          brightness: Brightness.dark,
          textScale: 2,
          native: FakeNative(),
          extra: [txnExtrasApiProvider.overrideWithValue(_FakeExtras())],
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('3 of 10'), findsOneWidget);
    });
  });
}

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

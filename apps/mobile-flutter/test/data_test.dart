import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/data_api.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/data.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/data/data_screen.dart';
import 'package:trace_money/features/data/export_screen.dart';
import 'package:trace_money/features/data/import_screen.dart';
import 'package:trace_money/features/data/mapping_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

// ---------------------------------------------------------------------------------------------------------------
// A tiny HTTP stand-in: records what was asked, answers from a queue.

class _Auth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async =>
      (baseUrl: 'https://x.test', authorization: 'Bearer k');
}

class _Reply {
  const _Reply(this.status, this.body, {this.headers = const {}});
  final int status;
  final String body;
  final Map<String, List<String>> headers;
}

class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  final bodies = <String>[];
  final replies = <_Reply>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? s,
    Future<void>? c,
  ) async {
    requests.add(o);
    bodies.add(o.data is String ? o.data as String : jsonEncode(o.data));
    final r = replies.removeAt(0);
    return ResponseBody.fromString(
      r.body,
      r.status,
      headers: {
        Headers.contentTypeHeader: [
          r.body.startsWith('{') ? 'application/json' : 'text/csv',
        ],
        ...r.headers,
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

String _ok(Object data) =>
    jsonEncode({'success': true, 'data': data, 'requestId': 'r'});
String _fail(
  String code, {
  Map<String, Object?>? details,
  String message = 'x',
}) => jsonEncode({
  'success': false,
  'error': {'code': code, 'message': message, 'details': ?details},
  'requestId': 'r',
});

(DataApi, _Adapter) _api() {
  final a = _Adapter();
  final dio = Dio()..httpClientAdapter = a;
  return (DataApi(ReviewApi(auth: _Auth(), dio: dio)), a);
}

Map<String, Object?> _previewJson({
  int total = 5,
  int valid = 4,
  int dup = 1,
  int invalid = 1,
  int importCount = 3,
  bool ambiguous = false,
  List<String> warnings = const [],
  List<Map<String, Object?>>? errors,
}) => {
  'account': {'name': 'HDFC Savings'},
  'delimiter': ',',
  'headers': ['Date', 'Narration', 'Amount'],
  'mapping': {'date': 'Date', 'amount': 'Amount', 'description': 'Narration'},
  'totalRows': total,
  'validCount': valid,
  'duplicateCount': dup,
  'invalidCount': invalid,
  'importCount': importCount,
  'incomeTotal': 150000,
  'expenseTotal': 42000,
  'errors':
      errors ??
      [
        {'row': 4, 'field': 'date', 'message': 'Cannot read the date "x"'},
      ],
  'sample': [
    {
      'row': 1,
      'date': '2026-10-05',
      'type': 'expense',
      'amount': 25000,
      'description': 'Swiggy',
      'category': 'food',
      'tags': <String>[],
      'duplicate': false,
    },
    {
      'row': 2,
      'date': '2026-10-06',
      'type': 'income',
      'amount': 150000,
      'description': 'Salary',
      'tags': <String>[],
      'duplicate': true,
    },
  ],
  'ambiguousDates': ambiguous,
  'warnings': warnings,
};

Map<String, Object?> _resultJson({
  int imported = 3,
  int skipped = 1,
  int invalid = 1,
  int failed = 0,
}) => {
  'account': {'name': 'HDFC Savings'},
  'totalRows': imported + skipped + invalid + failed,
  'imported': imported,
  'skippedDuplicates': skipped,
  'invalidCount': invalid,
  'failed': failed,
  'errors': <Object>[],
};

// ---------------------------------------------------------------------------------------------------------------
// Fakes for the screens.

class _FakeFiles implements DataFiles {
  _FakeFiles({this.pick, this.pickError});
  PickedCsv? pick;
  Object? pickError;
  final shared = <({String csv, String name})>[];
  var swept = 0;

  @override
  Future<void> shareCsv({
    required String csv,
    required String fileName,
  }) async => shared.add((csv: csv, name: fileName));

  @override
  Future<PickedCsv?> pickCsv() async {
    if (pickError != null) throw pickError!;
    return pick;
  }

  @override
  Future<void> sweep() async => swept++;
}

class _FakeApi implements DataApi {
  final exports = <({String? accountId, DateTime? from, DateTime? to})>[];
  final previews = <ImportRequest>[];
  final commits = <({ImportRequest req, String key, bool dup, bool adjust})>[];

  ExportFile exportFile = const ExportFile(
    csv: 'date,type\n2026-10-05,expense\n',
    rows: 1,
    truncated: false,
  );
  Object? exportError;
  final previewQueue = <Object>[]; // ImportPreview or an error
  final commitQueue = <Object>[]; // ImportResult or an error
  Completer<void>? holdPreview;
  Completer<void>? holdCommit;

  @override
  Future<ExportFile> exportTransactions({
    String? accountId,
    DateTime? from,
    DateTime? to,
  }) async {
    exports.add((accountId: accountId, from: from, to: to));
    if (exportError != null) throw exportError!;
    return exportFile;
  }

  @override
  Future<ImportPreview> preview(ImportRequest r) async {
    previews.add(r);
    final h = holdPreview;
    if (h != null) await h.future;
    final next = previewQueue.isEmpty
        ? ImportPreview.fromJson(_previewJson())
        : previewQueue.removeAt(0);
    if (next is ImportPreview) return next;
    throw next;
  }

  @override
  Future<ImportResult> commit(
    ImportRequest r, {
    required String idempotencyKey,
    bool includeDuplicates = false,
    bool adjustBalance = false,
  }) async {
    commits.add((
      req: r,
      key: idempotencyKey,
      dup: includeDuplicates,
      adjust: adjustBalance,
    ));
    final hold = holdCommit;
    if (hold != null) await hold.future;
    final next = commitQueue.isEmpty
        ? ImportResult.fromJson(_resultJson())
        : commitQueue.removeAt(0);
    if (next is ImportResult) return next;
    throw next;
  }
}

const _file = PickedCsv(
  name: 'statement.csv',
  text: 'Date,Narration,Amount\n05/10/2026,Swiggy,-250\n',
  rows: 1,
);

ProviderContainer _container(_FakeApi api, _FakeFiles files) {
  final c = ProviderContainer(
    overrides: [
      dataApiProvider.overrideWithValue(api),
      dataFilesProvider.overrideWithValue(files),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  group('file helpers', () {
    test('countCsvRows counts records, not lines, and ignores the header and blank lines', () {
      expect(countCsvRows(''), 0);
      expect(countCsvRows('a,b\n'), 0);
      expect(countCsvRows('a,b\n1,2\n3,4\n'), 2);
      expect(countCsvRows('a,b\r\n1,2\r\n\r\n3,4'), 2);
      // A quoted note with a line break is still one record.
      expect(countCsvRows('a,b\n"line one\nline two",2\n3,4\n'), 2);
    });

    test(
      'decodeCsvBytes drops a byte-order mark and falls back to Latin-1',
      () {
        expect(
          decodeCsvBytes(
            Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode('a,b')]),
          ),
          'a,b',
        );
        expect(decodeCsvBytes(Uint8List.fromList(utf8.encode('café'))), 'café');
        expect(
          decodeCsvBytes(Uint8List.fromList([0x63, 0x61, 0x66, 0xE9])),
          'café',
        );
      },
    );

    test('csvFromBytes refuses an empty, a too big and a too long file', () {
      DataFileProblem? problem(Uint8List b) {
        try {
          csvFromBytes('f.csv', b);
        } on DataFileException catch (e) {
          return e.problem;
        }
        return null;
      }

      expect(problem(Uint8List(0)), DataFileProblem.empty);
      expect(
        problem(Uint8List.fromList(utf8.encode('  \n '))),
        DataFileProblem.empty,
      );
      expect(
        problem(Uint8List(DataApi.maxFileBytes + 1)),
        DataFileProblem.tooBig,
      );
      final rows = 'a\n${List.filled(DataApi.maxRows + 1, 'x').join('\n')}';
      expect(
        problem(Uint8List.fromList(utf8.encode(rows))),
        DataFileProblem.tooManyRows,
      );
      final ok = csvFromBytes(
        'f.csv',
        Uint8List.fromList(utf8.encode('a\nx\ny')),
      );
      expect(ok.rows, 2);
      expect(ok.name, 'f.csv');
    });

    test('the size limit is the server\'s: 1,000,000 characters, not bytes', () {
      expect(DataApi.maxFileBytes, 1000000);
      PickedCsv ok(String text) => csvFromBytes('f.csv', Uint8List.fromList(utf8.encode(text)));
      DataFileProblem? problem(String text) {
        try {
          ok(text);
        } on DataFileException catch (e) {
          return e.problem;
        }
        return null;
      }

      // 520,000 two-byte characters are 1.04 MB of bytes but well under 1,000,000 characters.
      expect(ok('a\n${List.filled(520000, 'é').join()}').rows, 1);
      expect(problem('a\n${List.filled(DataApi.maxFileBytes, 'x').join()}'), DataFileProblem.tooBig);
      // Escaping the file into JSON must still fit the server's body cap.
      expect(problem('a\n${List.filled(600000, '\n').join()}x'), DataFileProblem.tooBig);
    });

    test('countCsvRows reads quotes like the server: only at the start of a cell', () {
      // A mid-cell quote (inches) is plain text and swallows nothing.
      expect(countCsvRows('a,b\n12" pizza,2\n3,4\n5,6\n'), 3);
      expect(countCsvRows('a,b\n"12"" pizza",2\n3,4\n'), 2);
      expect(countCsvRows('a;b\n"1;2";3\n4;5\n'), 2);
      expect(countCsvRows('a,b\n\n  \n1,2\n'), 1);
      expect(countCsvRows('\uFEFFa,b\n1,2\n'), 1);
      // A space before the quote means the cell did not start with one.
      expect(countCsvRows('a,b\n 1" x,2\n3,4\n'), 2);
    });

    test('three months back clamps to the last day of that month', () {
      DateTime? from(DateTime d) => periodRange(ExportPeriod.threeMonths, d).from;
      expect(from(DateTime(2026, 5, 31)), DateTime(2026, 2, 28));
      expect(from(DateTime(2024, 5, 31)), DateTime(2024, 2, 29));
      expect(from(DateTime(2026, 12, 31)), DateTime(2026, 9, 30));
      expect(from(DateTime(2026, 1, 31)), DateTime(2025, 10, 31));
      expect(from(DateTime(2026, 3, 30)), DateTime(2025, 12, 30));
    });

    test('periodRange gives the phone-day ranges', () {
      final today = DateTime(2026, 10, 24, 15);
      expect(periodRange(ExportPeriod.thisMonth, today), (
        from: DateTime(2026, 10, 1),
        to: DateTime(2026, 10, 24),
      ));
      expect(periodRange(ExportPeriod.threeMonths, today), (
        from: DateTime(2026, 7, 24),
        to: DateTime(2026, 10, 24),
      ));
      expect(periodRange(ExportPeriod.thisYear, today), (
        from: DateTime(2026, 1, 1),
        to: DateTime(2026, 10, 24),
      ));
      expect(periodRange(ExportPeriod.everything, today), (
        from: null,
        to: null,
      ));
      expect(
        periodRange(
          ExportPeriod.custom,
          today,
          from: DateTime(2026, 3, 1),
          to: DateTime(2026, 3, 31),
        ),
        (from: DateTime(2026, 3, 1), to: DateTime(2026, 3, 31)),
      );
      // Three months back across a year end.
      expect(
        periodRange(ExportPeriod.threeMonths, DateTime(2026, 2, 10)).from,
        DateTime(2025, 11, 10),
      );
    });
  });

  group('DataApi', () {
    test('export asks for the account and dates, reads the row count and the truncated flag', () async {
      final (api, a) = _api();
      a.replies.add(
        const _Reply(
          200,
          'date,type\n2026-10-05,expense\n',
          headers: {
            'x-export-rows': ['20000'],
            'x-export-truncated': ['true'],
          },
        ),
      );
      final f = await api.exportTransactions(
        accountId: 'acc1',
        from: DateTime(2026, 10, 1),
        to: DateTime(2026, 10, 24),
      );
      expect(a.requests.single.method, 'GET');
      expect(
        a.requests.single.uri.path,
        '/api/integrations/export/transactions',
      );
      expect(a.requests.single.uri.queryParameters, {
        'accountId': 'acc1',
        'dateFrom': '2026-10-01',
        'dateTo': '2026-10-24',
      });
      expect(a.requests.single.headers['Authorization'], 'Bearer k');
      expect(f.rows, 20000);
      expect(f.truncated, isTrue);
      expect(f.csv, startsWith('date,type'));
    });

    test(
      'export without headers counts the data lines and is not truncated',
      () async {
        final (api, a) = _api();
        a.replies.add(const _Reply(200, 'a,b\n1,2\n3,4\n'));
        final f = await api.exportTransactions();
        expect(a.requests.single.uri.query, isEmpty);
        expect(f.rows, 2);
        expect(f.truncated, isFalse);
      },
    );

    test(
      'a failed export maps the envelope; an older server is a plain 404',
      () async {
        final (api, a) = _api();
        a.replies.add(_Reply(400, _fail('VALIDATION_ERROR')));
        await expectLater(
          api.exportTransactions(),
          throwsA(
            isA<ApiException>().having(
              (e) => e.code,
              'code',
              'VALIDATION_ERROR',
            ),
          ),
        );
        a.replies.add(const _Reply(404, '<html>Not found</html>'));
        try {
          await api.exportTransactions();
          fail('should throw');
        } on ApiException catch (e) {
          expect(importUnsupported(e), isTrue);
          expect(dataErrorMessage(e), contains('Update the server'));
        }
      },
    );

    test(
      'preview sends the file and settings and parses every field',
      () async {
        final (api, a) = _api();
        a.replies.add(
          _Reply(
            200,
            _ok(
              _previewJson(ambiguous: true, warnings: ['Dates look ambiguous']),
            ),
          ),
        );
        final p = await api.preview(
          const ImportRequest(
            accountId: 'acc1',
            csv: 'Date,Amount\n1,2\n',
            mapping: ImportMapping(date: 'Date', amount: 'Amount'),
            dateOrder: DateOrder.dmy,
            amountSign: AmountSign.expense,
          ),
        );
        final sent = jsonDecode(a.bodies.single) as Map<String, dynamic>;
        expect(a.requests.single.uri.path, '/api/integrations/import/preview');
        expect(sent['accountId'], 'acc1');
        expect(sent['csv'], 'Date,Amount\n1,2\n');
        expect(sent['mapping'], {'date': 'Date', 'amount': 'Amount'});
        expect(sent['dateOrder'], 'dmy');
        expect(sent['amountSign'], 'expense');
        expect(
          a.requests.single.headers.containsKey('Idempotency-Key'),
          isFalse,
        );
        expect(p.accountName, 'HDFC Savings');
        expect(p.importCount, 3);
        expect(p.duplicateCount, 1);
        expect(p.invalidCount, 1);
        expect(p.incomeTotal, 150000);
        expect(p.ambiguousDates, isTrue);
        expect(p.warnings, ['Dates look ambiguous']);
        expect(p.mapping.amount, 'Amount');
        expect(p.sample.first.description, 'Swiggy');
        expect(p.sample.last.isIncome, isTrue);
        expect(p.sample.last.duplicate, isTrue);
        expect(p.errors.single.row, 4);
      },
    );

    test('preview and commit wait longer than the default for the server', () async {
      final (api, a) = _api();
      a.replies.add(_Reply(200, _ok(_previewJson())));
      await api.preview(const ImportRequest(accountId: 'a', csv: 'x'));
      expect(a.requests.single.receiveTimeout, DataApi.previewTimeout);
      a.replies.add(_Reply(201, _ok(_resultJson())));
      await api.commit(const ImportRequest(accountId: 'a', csv: 'x'), idempotencyKey: 'mob-1');
      expect(a.requests.last.receiveTimeout, DataApi.commitTimeout);
      expect(DataApi.commitTimeout, greaterThan(const Duration(seconds: 60)));
    });

    test('preview leaves out settings that were not chosen', () async {
      final (api, a) = _api();
      a.replies.add(_Reply(200, _ok(_previewJson())));
      await api.preview(const ImportRequest(accountId: 'a', csv: 'x'));
      expect((jsonDecode(a.bodies.single) as Map).keys.toSet(), {
        'accountId',
        'csv',
      });
    });

    test('commit sends the idempotency key and both switches', () async {
      final (api, a) = _api();
      a.replies.add(_Reply(201, _ok(_resultJson(failed: 2))));
      final r = await api.commit(
        const ImportRequest(
          accountId: 'acc1',
          csv: 'x',
          dateOrder: DateOrder.mdy,
        ),
        idempotencyKey: 'mob-abc',
        includeDuplicates: true,
      );
      expect(a.requests.single.headers['Idempotency-Key'], 'mob-abc');
      final sent = jsonDecode(a.bodies.single) as Map<String, dynamic>;
      expect(sent['includeDuplicates'], true);
      expect(sent['adjustBalance'], false);
      expect(sent['dateOrder'], 'mdy');
      expect(r.imported, 3);
      expect(r.failed, 2);
    });

    test(
      'a file the server cannot map carries its headers and what is missing',
      () async {
        final (api, a) = _api();
        a.replies.add(
          _Reply(
            400,
            _fail(
              'VALIDATION_ERROR',
              details: {
                'code': 'NEEDS_MAPPING',
                'headers': ['A', 'B'],
                'missingColumns': ['date', 'amount'],
              },
            ),
          ),
        );
        try {
          await api.preview(const ImportRequest(accountId: 'a', csv: 'x'));
          fail('should throw');
        } on ApiException catch (e) {
          final m = needsMapping(e)!;
          expect(m.headers, ['A', 'B']);
          expect(m.missing, ['date', 'amount']);
          expect(importCode(e), 'NEEDS_MAPPING');
        }
      },
    );

    test('error copy is fixed words for every code the import can answer', () {
      String msg(
        String code, {
        int status = 400,
        Map<String, Object?>? details,
      }) => dataErrorMessage(
        ApiException(
          code: code,
          message: 'raw server text',
          status: status,
          details: details,
        ),
      );
      expect(
        msg('VALIDATION_ERROR', details: {'code': 'NEEDS_DATE_ORDER'}),
        contains('day first or month first'),
      );
      expect(
        msg('VALIDATION_ERROR', details: {'code': 'TOO_MANY_EXISTING'}),
        contains('Split it'),
      );
      expect(
        msg('VALIDATION_ERROR', details: {'code': 'INVALID_CSV'}),
        contains('CSV'),
      );
      expect(msg('CONFLICT', status: 409), contains('Another import'));
      expect(msg('X', status: 413), contains('too big'));
      expect(msg('NOT_FOUND', status: 404), contains('account'));
      expect(msg('VALIDATION_ERROR'), isNot(contains('raw server text')));
      expect(
        dataErrorMessage(StateError('x')),
        'Something went wrong. Try again.',
      );
    });

    test('the mapping knows when it is enough to read a file', () {
      expect(const ImportMapping(date: 'D', amount: 'A').isComplete, isTrue);
      expect(
        const ImportMapping(date: 'D', debit: 'O', credit: 'I').isComplete,
        isTrue,
      );
      expect(const ImportMapping(date: 'D', debit: 'O').isComplete, isFalse);
      expect(const ImportMapping(amount: 'A').isComplete, isFalse);
      expect(
        const ImportMapping(
          date: 'D',
          amount: 'A',
        ).copyWith(amount: null, debit: 'O', credit: 'I').toJson(),
        {'date': 'D', 'debit': 'O', 'credit': 'I'},
      );
    });
  });

  group('export', () {
    test('shares the file and remembers the row count', () async {
      final api = _FakeApi()
        ..exportFile = const ExportFile(
          csv: 'a\n1\n2\n',
          rows: 2,
          truncated: true,
        );
      final files = _FakeFiles();
      final c = _container(api, files);
      final sub = c.listen(exportProvider, (_, _) {});
      addTearDown(sub.close);
      final n = c.read(exportProvider.notifier);
      n.setAccount('acc1');
      n.setPeriod(ExportPeriod.thisYear);
      await n.run(today: DateTime(2026, 10, 24));
      final s = c.read(exportProvider);
      expect(api.exports.single.accountId, 'acc1');
      expect(api.exports.single.from, DateTime(2026, 1, 1));
      expect(files.shared.single.csv, 'a\n1\n2\n');
      expect(
        files.shared.single.name,
        matches(RegExp(r'^expenses-\d{4}-\d{2}-\d{2}\.csv$')),
      );
      expect(s.phase, ExportPhase.done);
      expect(s.rows, 2);
      expect(s.truncated, isTrue);
    });

    test('nothing to export is said, not shared', () async {
      final api = _FakeApi()
        ..exportFile = const ExportFile(csv: 'a\n', rows: 0, truncated: false);
      final files = _FakeFiles();
      final c = _container(api, files);
      final sub = c.listen(exportProvider, (_, _) {});
      addTearDown(sub.close);
      await c.read(exportProvider.notifier).run();
      expect(files.shared, isEmpty);
      expect(c.read(exportProvider).rows, 0);
      expect(c.read(exportProvider).phase, ExportPhase.idle);
    });

    test('a failure keeps the choices and clears when they change; a bad custom range does not run', () async {
      final api = _FakeApi()
        ..exportError = const ApiException(code: 'NETWORK', message: '');
      final c = _container(api, _FakeFiles());
      final sub = c.listen(exportProvider, (_, _) {});
      addTearDown(sub.close);
      final n = c.read(exportProvider.notifier);
      n.setAccount('acc2');
      await n.run();
      expect(c.read(exportProvider).error, isA<ApiException>());
      expect(c.read(exportProvider).accountId, 'acc2');
      n.setPeriod(ExportPeriod.custom);
      expect(c.read(exportProvider).error, isNull);
      n.setFrom(DateTime(2026, 5, 2));
      n.setTo(DateTime(2026, 5, 1));
      expect(c.read(exportProvider).rangeValid, isFalse);
      api.exports.clear();
      await n.run();
      expect(api.exports, isEmpty);
    });
  });

  group('import flow', () {
    Future<(ProviderContainer, _FakeApi, _FakeFiles)> started({
      _FakeApi? api,
    }) async {
      final a = api ?? _FakeApi();
      final files = _FakeFiles(pick: _file);
      final c = _container(a, files);
      final sub = c.listen(importProvider, (_, _) {});
      addTearDown(sub.close);
      return (c, a, files);
    }

    test('the preview runs once both the file and the account are chosen, in either order', () async {
      final (c, api, _) = await started();
      final n = c.read(importProvider.notifier);
      await n.setAccount('acc1');
      expect(api.previews, isEmpty);
      await n.pickFile();
      expect(api.previews, hasLength(1));
      expect(c.read(importProvider).previewPhase, PreviewPhase.ready);
      expect(c.read(importProvider).preview!.importCount, 3);
      // The server's own guess of the columns becomes the working mapping.
      expect(
        c.read(importProvider).mapping,
        const ImportMapping(
          date: 'Date',
          amount: 'Amount',
          description: 'Narration',
        ),
      );
      // Another account asks again.
      await n.setAccount('acc2');
      expect(api.previews, hasLength(2));
      expect(api.previews.last.accountId, 'acc2');
    });

    test('a file that cannot be used is said and nothing is sent', () async {
      final api = _FakeApi();
      final files = _FakeFiles(
        pickError: const DataFileException(DataFileProblem.tooBig),
      );
      final c = _container(api, files);
      final sub = c.listen(importProvider, (_, _) {});
      addTearDown(sub.close);
      await c.read(importProvider.notifier).setAccount('acc1');
      await c.read(importProvider.notifier).pickFile();
      expect(c.read(importProvider).fileError!.problem, DataFileProblem.tooBig);
      expect(c.read(importProvider).file, isNull);
      expect(api.previews, isEmpty);
    });

    test('ambiguous dates block the commit until day first or month first is chosen', () async {
      final api = _FakeApi()
        ..previewQueue.addAll([
          ImportPreview.fromJson(_previewJson(ambiguous: true)),
          ImportPreview.fromJson(_previewJson(ambiguous: true)),
        ]);
      final (c, _, _) = await started(api: api);
      final n = c.read(importProvider.notifier);
      await n.setAccount('acc1');
      await n.pickFile();
      expect(c.read(importProvider).needsDateOrder, isTrue);
      expect(c.read(importProvider).canCommit, isFalse);
      await n.commit();
      expect(api.commits, isEmpty);
      await n.setDateOrder(DateOrder.dmy);
      expect(api.previews.last.dateOrder, DateOrder.dmy);
      expect(c.read(importProvider).canCommit, isTrue);
    });

    test('a file the server cannot map fails the preview with its headers, and the columns sheet answer reads it', () async {
      final api = _FakeApi()
        ..previewQueue.add(
          ApiException(
            code: 'VALIDATION_ERROR',
            message: '',
            status: 400,
            details: {
              'code': 'NEEDS_MAPPING',
              'headers': ['A', 'B'],
              'missingColumns': ['date'],
            },
          ),
        );
      final (c, _, _) = await started(api: api);
      final n = c.read(importProvider.notifier);
      await n.setAccount('acc1');
      await n.pickFile();
      expect(c.read(importProvider).previewPhase, PreviewPhase.failed);
      expect(needsMapping(c.read(importProvider).previewError!)!.headers, [
        'A',
        'B',
      ]);
      await n.setColumns(
        const ImportMapping(date: 'A', amount: 'B'),
        sign: AmountSign.expense,
      );
      expect(
        api.previews.last.mapping,
        const ImportMapping(date: 'A', amount: 'B'),
      );
      expect(api.previews.last.amountSign, AmountSign.expense);
      expect(c.read(importProvider).previewPhase, PreviewPhase.ready);
    });

    test('an old preview answer that arrives late is dropped', () async {
      final api = _FakeApi();
      final (c, _, _) = await started(api: api);
      final n = c.read(importProvider.notifier);
      await n.setAccount('acc1');
      await n.pickFile();
      api.holdPreview = Completer<void>();
      api.previewQueue.add(
        ImportPreview.fromJson(_previewJson(importCount: 99)),
      );
      final slow = n.setAccount('acc2');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      api.previewQueue.add(
        ImportPreview.fromJson(_previewJson(importCount: 7)),
      );
      final fast = n.setAccount('acc3');
      api.holdPreview!.complete();
      await Future.wait([slow, fast]);
      expect(c.read(importProvider).accountId, 'acc3');
      expect(c.read(importProvider).preview!.importCount, 7);
    });

    test('commit writes once, sends the switches, and a retry of the same request reuses its key', () async {
      final api = _FakeApi()
        ..commitQueue.add(const ApiException(code: 'NETWORK', message: ''));
      final (c, _, _) = await started(api: api);
      final n = c.read(importProvider.notifier);
      await n.setAccount('acc1');
      await n.pickFile();
      await n.setAdjustBalance(true);
      await n.commit();
      // A lost answer: the file is read again, and the person is told why.
      expect(c.read(importProvider).lostHere, isTrue);
      expect(c.read(importProvider).commitPhase, CommitPhase.idle);
      await n.commit();
      expect(api.commits, hasLength(2));
      expect(api.commits[1].key, api.commits[0].key);
      expect(api.commits[1].adjust, isTrue);
      expect(api.commits[1].dup, isFalse);
      expect(c.read(importProvider).commitPhase, CommitPhase.done);
      expect(c.read(importProvider).result!.imported, 3);
    });

    test(
      'a changed request gets a new key, and so does the try after a refusal',
      () async {
        final api = _FakeApi()
          ..commitQueue.addAll([
            const ApiException(
              code: 'VALIDATION_ERROR',
              message: '',
              status: 400,
              details: {'code': 'NEEDS_DATE_ORDER'},
            ),
            const ApiException(code: 'NETWORK', message: ''),
          ]);
        final (c, _, _) = await started(api: api);
        final n = c.read(importProvider.notifier);
        await n.setAccount('acc1');
        await n.pickFile();
        await n.commit(); // refused
        await n.commit(); // network error: same request as the second try
        await n.commit(); // succeeds
        expect(api.commits[1].key, isNot(api.commits[0].key));
        expect(api.commits[2].key, api.commits[1].key);
        await n.setAdjustBalance(true);
      },
    );

    const lostTimeout = ApiException(code: 'TIMEOUT', message: '');

    test('a lost Add reads the file again, keeps its key and says so', () async {
      final api = _FakeApi()..commitQueue.add(lostTimeout);
      final (c, _, _) = await started(api: api);
      final n = c.read(importProvider.notifier);
      await n.setAccount('acc1');
      await n.pickFile();
      expect(api.previews, hasLength(1));
      await n.commit();
      expect(api.previews, hasLength(2));
      final s = c.read(importProvider);
      expect(s.lostHere, isTrue);
      expect(s.commitPhase, CommitPhase.idle);
      expect(s.previewPhase, PreviewPhase.ready);
      await n.commit();
      expect(api.commits, hasLength(2));
      expect(api.commits[1].key, api.commits[0].key);
      expect(c.read(importProvider).lostHere, isFalse);
      expect(c.read(importProvider).result!.imported, 3);
    });

    test('while it is read again Add stays off and the old preview is gone', () async {
      final api = _FakeApi()..commitQueue.add(lostTimeout);
      final (c, _, _) = await started(api: api);
      final n = c.read(importProvider.notifier);
      await n.setAccount('acc1');
      await n.pickFile();
      api.holdPreview = Completer<void>();
      final commit = n.commit();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final s = c.read(importProvider);
      expect(s.lostHere, isTrue);
      expect(s.preview, isNull);
      expect(s.canCommit, isFalse);
      api.holdPreview!.complete();
      await commit;
      expect(c.read(importProvider).canCommit, isTrue);
    });

    test('after a lost Add the rows it may have written cannot be added again by switching on the ones already there', () async {
      final api = _FakeApi()..commitQueue.add(lostTimeout);
      final (c, _, _) = await started(api: api);
      final n = c.read(importProvider.notifier);
      await n.setAccount('acc1');
      await n.pickFile();
      await n.commit(); // lost
      final asked = api.previews.length;
      await n.setIncludeDuplicates(true);
      expect(c.read(importProvider).includeDuplicates, isFalse);
      expect(api.previews, hasLength(asked));
      await n.commit(); // the retry: same key, still without duplicates
      expect(api.commits, hasLength(2));
      expect(api.commits[1].key, api.commits[0].key);
      expect(api.commits[1].dup, isFalse);
    });

    test('dismissing the note takes the note away but the duplicates switch stays locked', () async {
      final api = _FakeApi()..commitQueue.add(lostTimeout);
      final (c, _, _) = await started(api: api);
      final n = c.read(importProvider.notifier);
      await n.setAccount('acc1');
      await n.pickFile();
      await n.commit(); // lost
      n.dismissLostAnswer();
      expect(c.read(importProvider).lostHere, isFalse);
      expect(c.read(importProvider).duplicatesLocked, isTrue);
      final asked = api.previews.length;
      await n.setIncludeDuplicates(true);
      expect(c.read(importProvider).includeDuplicates, isFalse);
      expect(api.previews, hasLength(asked));
    });

    test('the duplicates switch stays locked off for the whole screen, whatever file, account or setting changes', () async {
      final api = _FakeApi()..commitQueue.add(lostTimeout);
      final (c, _, _) = await started(api: api);
      final n = c.read(importProvider.notifier);
      await n.setAccount('acc1');
      await n.pickFile();
      await n.commit(); // lost
      expect(c.read(importProvider).duplicatesLocked, isTrue);
      await n.setAccount('acc2');
      await n.pickFile();
      await n.setDateOrder(DateOrder.mdy);
      await n.setColumns(const ImportMapping(date: 'Date', amount: 'Amount'), sign: AmountSign.expense);
      await n.setAdjustBalance(true);
      await n.setIncludeDuplicates(true);
      final s = c.read(importProvider);
      expect(s.duplicatesLocked, isTrue);
      expect(s.includeDuplicates, isFalse);
      expect(s.addDuplicates, isFalse);
      await n.commit();
      expect(api.commits.last.dup, isFalse);
      // Another Add on another file and account still sends no duplicates.
      expect(api.commits.every((e) => !e.dup), isTrue);
    });

    test('a switch that was already on before the Add is lost goes off and stays off', () async {
      final api = _FakeApi()..commitQueue.add(lostTimeout);
      final (c, _, _) = await started(api: api);
      final n = c.read(importProvider.notifier);
      await n.setAccount('acc1');
      await n.pickFile();
      await n.setIncludeDuplicates(true);
      expect(c.read(importProvider).includeDuplicates, isTrue);
      await n.commit(); // sent with the duplicates, answer lost
      expect(api.commits.first.dup, isTrue);
      final s = c.read(importProvider);
      expect(s.includeDuplicates, isFalse);
      expect(s.duplicatesLocked, isTrue);
      await n.commit(); // the retry is a different request: no duplicates, a new key
      expect(api.commits[1].dup, isFalse);
      expect(api.commits[1].key, isNot(api.commits[0].key));
    });

    test('the lost record is kept across file picks and cleared only by a dismiss or an Add that goes through for that file and account', () async {
      final api = _FakeApi()..commitQueue.add(lostTimeout);
      final (c, _, files) = await started(api: api);
      final n = c.read(importProvider.notifier);
      await n.setAccount('acc1');
      await n.pickFile();
      await n.commit(); // lost
      final lostFile = c.read(importProvider).lostFile;
      expect(lostFile, isNotNull);
      files.pick = const PickedCsv(name: 'other.csv', text: 'Date,Narration,Amount\n06/10/2026,Zomato,-100\n', rows: 1);
      await n.pickFile();
      expect(c.read(importProvider).lostFile, same(lostFile));
      expect(c.read(importProvider).lostAccountId, 'acc1');
      expect(c.read(importProvider).lostHere, isFalse); // the note is about the other file
      await n.commit(); // goes through for the new file: does not settle the old one
      expect(c.read(importProvider).lostAccountId, 'acc1');
      n.dismissLostAnswer();
      expect(c.read(importProvider).lostAccountId, isNull);
    });

    test('an Add that goes through for the lost file and account settles the note', () async {
      final api = _FakeApi()..commitQueue.add(lostTimeout);
      final (c, _, _) = await started(api: api);
      final n = c.read(importProvider.notifier);
      await n.setAccount('acc1');
      await n.pickFile();
      await n.commit(); // lost
      await n.commit();
      expect(c.read(importProvider).lostAccountId, isNull);
      expect(c.read(importProvider).duplicatesLocked, isTrue); // the lock is for the screen, not the note
    });

    test('while an Add is on its way the file, account and settings cannot be changed', () async {
      final api = _FakeApi();
      final (c, _, files) = await started(api: api);
      final n = c.read(importProvider.notifier);
      await n.setAccount('acc1');
      await n.pickFile();
      api.holdCommit = Completer<void>();
      final commit = n.commit();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(c.read(importProvider).commitPhase, CommitPhase.busy);
      final previews = api.previews.length;
      files.pick = const PickedCsv(name: 'other.csv', text: 'x', rows: 1);
      await n.pickFile();
      await n.setAccount('acc2');
      await n.setDateOrder(DateOrder.dmy);
      await n.setColumns(const ImportMapping(date: 'D', amount: 'A'));
      await n.setAdjustBalance(true);
      await n.setIncludeDuplicates(true);
      final s = c.read(importProvider);
      expect(s.file!.name, 'statement.csv');
      expect(s.accountId, 'acc1');
      expect(s.dateOrder, isNull);
      expect(s.adjustBalance, isFalse);
      expect(s.includeDuplicates, isFalse);
      expect(api.previews, hasLength(previews));
      api.holdCommit!.complete();
      await commit;
      expect(c.read(importProvider).commitPhase, CommitPhase.done);
    });

    test('every field that changes the request gives a new key and a fresh preview', () async {
      // The first Add is refused with a 409, which keeps its key for a retry of the same request.
      Future<void> check(String field, Future<void> Function(ImportNotifier n) change, {bool needsAnswer = true}) async {
        final api = _FakeApi()
          ..commitQueue.add(const ApiException(code: 'CONFLICT', message: '', status: 409));
        final (c, _, _) = await started(api: api);
        final n = c.read(importProvider.notifier);
        await n.setAccount('acc1');
        await n.pickFile();
        await n.commit();
        final key = api.commits.first.key;
        // The same request again: the same key.
        await n.commit();
        expect(api.commits[1].key, key, reason: '$field: same request');
        // A changed field: a preview first, then a new key.
        final c2 = _FakeApi()
          ..commitQueue.add(const ApiException(code: 'CONFLICT', message: '', status: 409));
        final (cc, _, _) = await started(api: c2);
        final nn = cc.read(importProvider.notifier);
        await nn.setAccount('acc1');
        await nn.pickFile();
        await nn.commit();
        final first = c2.commits.first.key;
        final asked = c2.previews.length;
        await change(nn);
        expect(c2.previews.length, greaterThan(asked), reason: '$field: fresh preview');
        await nn.commit();
        expect(c2.commits[1].key, isNot(first), reason: '$field: new key');
      }

      await check('mapping', (n) => n.setColumns(const ImportMapping(date: 'Date', amount: 'Amount')));
      await check('dateOrder', (n) => n.setDateOrder(DateOrder.mdy));
      await check('amountSign', (n) => n.setColumns(const ImportMapping(date: 'Date', amount: 'Amount', description: 'Narration'), sign: AmountSign.income));
      await check('includeDuplicates', (n) => n.setIncludeDuplicates(true));
      await check('adjustBalance', (n) => n.setAdjustBalance(true));
    });

    test('a read that fails after a lost Add keeps the note and the key', () async {
      final api = _FakeApi()
        ..previewQueue.addAll([
          ImportPreview.fromJson(_previewJson()),
          const ApiException(code: 'NETWORK', message: ''),
          ImportPreview.fromJson(_previewJson()),
        ])
        ..commitQueue.add(lostTimeout);
      final (c, _, _) = await started(api: api);
      final n = c.read(importProvider.notifier);
      await n.setAccount('acc1');
      await n.pickFile();
      await n.commit(); // lost, and the read after it fails
      var s = c.read(importProvider);
      expect(s.previewPhase, PreviewPhase.failed);
      expect(s.lostHere, isTrue);
      await n.runPreview(); // Try again
      s = c.read(importProvider);
      expect(s.previewPhase, PreviewPhase.ready);
      expect(s.lostHere, isTrue);
      await n.commit();
      expect(api.commits[1].key, api.commits[0].key);
    });

    test('a success status with a reply the app cannot read, and a server fault, count as lost', () async {
      for (final e in const [
        ApiException(code: 'BAD_RESPONSE', message: '', status: 201),
        ApiException(code: 'INTERNAL_ERROR', message: '', status: 502),
      ]) {
        final api = _FakeApi()..commitQueue.add(e);
        final (c, _, _) = await started(api: api);
        final n = c.read(importProvider.notifier);
        await n.setAccount('acc1');
        await n.pickFile();
        await n.commit();
        expect(c.read(importProvider).lostHere, isTrue, reason: '${e.status}');
        expect(api.previews, hasLength(2));
        await n.commit();
        expect(api.commits[1].key, api.commits[0].key, reason: '${e.status}');
      }
    });

    test('a lost Add belongs to its account: another account does not show it, the same one does again', () async {
      final api = _FakeApi()..commitQueue.add(lostTimeout);
      final (c, _, _) = await started(api: api);
      final n = c.read(importProvider.notifier);
      await n.setAccount('acc1');
      await n.pickFile();
      await n.commit(); // lost for acc1
      expect(c.read(importProvider).lostHere, isTrue);
      expect(c.read(importProvider).lostAccountName, 'HDFC Savings');
      await n.setAccount('acc2');
      expect(c.read(importProvider).lostHere, isFalse);
      expect(c.read(importProvider).lostAccountId, 'acc1');
      // The duplicates switch is locked on the other account too.
      await n.setIncludeDuplicates(true);
      expect(c.read(importProvider).includeDuplicates, isFalse);
      // An Add that goes through for acc2 does not settle acc1's.
      await n.commit();
      expect(c.read(importProvider).commitPhase, CommitPhase.done);
      expect(c.read(importProvider).lostAccountId, 'acc1');
      await n.setAccount('acc1');
      expect(c.read(importProvider).lostHere, isTrue);
    });

    test('a 409 (another import is running) is not a lost answer and keeps its key', () async {
      final api = _FakeApi()
        ..commitQueue.add(const ApiException(code: 'CONFLICT', message: '', status: 409));
      final (c, _, _) = await started(api: api);
      final n = c.read(importProvider.notifier);
      await n.setAccount('acc1');
      await n.pickFile();
      await n.commit();
      expect(c.read(importProvider).lostHere, isFalse);
      expect(c.read(importProvider).commitError, isA<ApiException>());
      expect(api.previews, hasLength(1));
      await n.commit();
      expect(api.commits[1].key, api.commits[0].key);
    });

    test('the balance switch asks again on every flip', () async {
      final api = _FakeApi();
      final (c, _, _) = await started(api: api);
      final n = c.read(importProvider.notifier);
      await n.setAccount('acc1');
      await n.pickFile();
      expect(api.previews, hasLength(1));
      await n.setAdjustBalance(true);
      expect(api.previews, hasLength(2));
      await n.setAdjustBalance(false);
      expect(api.previews, hasLength(3));
    });

    test('there is nothing to commit when every row is already there, unless duplicates are switched on', () async {
      final api = _FakeApi()
        ..previewQueue.addAll([
          for (var i = 0; i < 2; i++)
            ImportPreview.fromJson(
              _previewJson(importCount: 0, dup: 4, valid: 4, invalid: 1),
            ),
        ]);
      final (c, _, _) = await started(api: api);
      final n = c.read(importProvider.notifier);
      await n.setAccount('acc1');
      await n.pickFile();
      expect(c.read(importProvider).canCommit, isFalse);
      expect(c.read(importProvider).willImport, 0);
      await n.setIncludeDuplicates(true);
      expect(c.read(importProvider).canCommit, isTrue);
      expect(c.read(importProvider).willImport, 4);
    });
  });

  group('screens', () {
    // A new key each time, so a second screen in the same test starts from nothing.
    Widget screen(
      Widget w, {
      required _FakeApi api,
      required _FakeFiles files,
      required Brightness b,
      double scale = 1,
      bool hidden = false,
    }) => KeyedSubtree(
      key: UniqueKey(),
      child: harness(
        screen: w,
        brightness: b,
        textScale: scale,
        native: FakeNative(),
        extra: [
          dataApiProvider.overrideWithValue(api),
          dataFilesProvider.overrideWithValue(files),
          if (hidden) balanceHiddenProvider.overrideWith(() => _Hidden()),
        ],
      ),
    );

    for (final (b, scale) in variants) {
      testWidgets(
        'Your data, Export and Import fit in ${b.name} at ${scale}x text',
        (t) async {
          usePhone(t, logical: const Size(360, 2400));
          for (final w in [
            const DataScreen(),
            const ExportScreen(),
            const ImportScreen(),
          ]) {
            await t.pumpWidget(
              screen(
                w,
                api: _FakeApi(),
                files: _FakeFiles(),
                b: b,
                scale: scale,
              ),
            );
            await t.pumpAndSettle();
            expect(t.takeException(), isNull, reason: '${w.runtimeType}');
          }
        },
      );
    }

    testWidgets(
      'Export: choose an account and a period, share the file, see the count',
      (t) async {
        usePhone(t, logical: const Size(360, 1800));
        final api = _FakeApi()
          ..exportFile = const ExportFile(
            csv: 'a\n1\n2\n3\n',
            rows: 1204,
            truncated: false,
          );
        final files = _FakeFiles();
        await t.pumpWidget(
          screen(
            const ExportScreen(),
            api: api,
            files: files,
            b: Brightness.light,
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.text('ICICI Credit Card'));
        await t.pump();
        await t.tap(find.text('Everything'));
        await t.pump();
        await t.tap(find.text('Export CSV'));
        await t.pumpAndSettle();
        expect(api.exports.single.accountId, 'acc2');
        expect(api.exports.single.from, isNull);
        expect(files.shared, hasLength(1));
        expect(
          find.textContaining('1,204 transactions exported'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Export: a truncated file says so, and an older server says to update it',
      (t) async {
        usePhone(t, logical: const Size(360, 1800));
        final api = _FakeApi()
          ..exportFile = const ExportFile(
            csv: 'a\n1\n',
            rows: 20000,
            truncated: true,
          );
        await t.pumpWidget(
          screen(
            const ExportScreen(),
            api: api,
            files: _FakeFiles(),
            b: Brightness.light,
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.text('Export CSV'));
        await t.pumpAndSettle();
        expect(find.textContaining('stops at 20,000 rows'), findsOneWidget);

        final old = _FakeApi()
          ..exportError = const ApiException(
            code: 'BAD_RESPONSE',
            message: '',
            status: 404,
          );
        await t.pumpWidget(
          screen(
            const ExportScreen(),
            api: old,
            files: _FakeFiles(),
            b: Brightness.light,
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.text('Export CSV'));
        await t.pumpAndSettle();
        expect(find.textContaining('Update the server'), findsOneWidget);
      },
    );

    testWidgets('Import: pick, preview, choose date order, add, done', (
      t,
    ) async {
      usePhone(t, logical: const Size(360, 3000));
      final api = _FakeApi()
        ..previewQueue.addAll([
          ImportPreview.fromJson(_previewJson(ambiguous: true)),
          ImportPreview.fromJson(_previewJson(ambiguous: true)),
        ]);
      await t.pumpWidget(
        screen(
          const ImportScreen(),
          api: api,
          files: _FakeFiles(pick: _file),
          b: Brightness.light,
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.textContaining('Choose a file and the account'),
        findsOneWidget,
      );
      await t.tap(find.text('HDFC Savings'));
      await t.pumpAndSettle();
      await t.tap(find.text('Choose a CSV file'));
      await t.pumpAndSettle();
      expect(find.text('statement.csv'), findsOneWidget);
      expect(find.textContaining('New transactions to add'), findsOneWidget);
      expect(find.text('Already there'), findsWidgets);
      // The commit button waits for the date order.
      final button = find.widgetWithText(FilledButton, 'Add 3 transactions');
      expect(button, findsOneWidget);
      expect(t.widget<FilledButton>(button).onPressed, isNull);
      await t.tap(find.text('Day first'));
      await t.pumpAndSettle();
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Add 3 transactions'),
            )
            .onPressed,
        isNotNull,
      );
      await t.tap(find.widgetWithText(FilledButton, 'Add 3 transactions'));
      await t.pumpAndSettle();
      expect(api.commits.single.req.dateOrder, DateOrder.dmy);
      expect(find.text('Transactions added'), findsOneWidget);
      expect(find.text('Import another file'), findsOneWidget);
    });

    testWidgets('Import: totals are masked when the balance is hidden', (
      t,
    ) async {
      usePhone(t, logical: const Size(360, 3000));
      await t.pumpWidget(
        screen(
          const ImportScreen(),
          api: _FakeApi(),
          files: _FakeFiles(pick: _file),
          b: Brightness.light,
          hidden: true,
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('HDFC Savings'));
      await t.pumpAndSettle();
      await t.tap(find.text('Choose a CSV file'));
      await t.pumpAndSettle();
      expect(find.text('Money in'), findsOneWidget);
      expect(find.textContaining('₹'), findsNothing);
      expect(find.text('••••'), findsWidgets);
    });

    testWidgets(
      'Import: a file with unknown columns opens the columns sheet and reads the choice',
      (t) async {
        usePhone(t, logical: const Size(360, 3000));
        final api = _FakeApi()
          ..previewQueue.add(
            ApiException(
              code: 'VALIDATION_ERROR',
              message: '',
              status: 400,
              details: {
                'code': 'NEEDS_MAPPING',
                'headers': ['When', 'How much'],
                'missingColumns': ['date', 'amount'],
              },
            ),
          );
        await t.pumpWidget(
          screen(
            const ImportScreen(),
            api: api,
            files: _FakeFiles(pick: _file),
            b: Brightness.light,
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.text('HDFC Savings'));
        await t.pumpAndSettle();
        await t.tap(find.text('Choose a CSV file'));
        await t.pumpAndSettle();
        expect(find.text('Match your columns'), findsOneWidget);
        await t.tap(find.text('Choose columns'));
        await t.pumpAndSettle();
        expect(find.text('Match your columns'), findsWidgets);
        await t.tap(find.text('Date'));
        await t.pumpAndSettle();
        await t.tap(find.text('When'));
        await t.pumpAndSettle();
        await t.tap(find.text('Amount'));
        await t.pumpAndSettle();
        await t.tap(find.text('How much'));
        await t.pumpAndSettle();
        await t.tap(find.text('Read the file'));
        await t.pumpAndSettle();
        expect(
          api.previews.last.mapping,
          const ImportMapping(date: 'When', amount: 'How much'),
        );
        expect(find.textContaining('New transactions to add'), findsOneWidget);
      },
    );

    testWidgets(
      'Import: an older server and a file that is too big are said in plain words',
      (t) async {
        usePhone(t, logical: const Size(360, 3000));
        final api = _FakeApi()
          ..previewQueue.add(
            const ApiException(code: 'BAD_RESPONSE', message: '', status: 404),
          );
        await t.pumpWidget(
          screen(
            const ImportScreen(),
            api: api,
            files: _FakeFiles(pick: _file),
            b: Brightness.light,
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.text('HDFC Savings'));
        await t.pumpAndSettle();
        await t.tap(find.text('Choose a CSV file'));
        await t.pumpAndSettle();
        expect(find.textContaining('Update the server'), findsOneWidget);
        expect(find.text('Try again'), findsNothing);

        await t.pumpWidget(
          screen(
            const ImportScreen(),
            api: _FakeApi(),
            files: _FakeFiles(
              pickError: const DataFileException(DataFileProblem.tooBig),
            ),
            b: Brightness.light,
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.text('Choose a CSV file'));
        await t.pumpAndSettle();
        expect(find.textContaining('over 1 MB'), findsWidgets);
      },
    );

    testWidgets('Import: a network failure offers Try again, an older server does not', (t) async {
      usePhone(t, logical: const Size(360, 3000));
      final net = _FakeApi()
        ..previewQueue.add(const ApiException(code: 'NETWORK', message: ''));
      await t.pumpWidget(
        screen(const ImportScreen(), api: net, files: _FakeFiles(pick: _file), b: Brightness.light),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('HDFC Savings'));
      await t.pumpAndSettle();
      await t.tap(find.text('Choose a CSV file'));
      await t.pumpAndSettle();
      expect(find.text('Try again'), findsOneWidget);
      expect(find.textContaining('Update the server'), findsNothing);
    });

    testWidgets('Import: an unreadable amount cell is not echoed when the balance is hidden', (t) async {
      usePhone(t, logical: const Size(360, 3200));
      final errors = [
        {'row': 4, 'field': 'amount', 'message': 'Cannot read the amount "12,345.00 CR"'},
        {'row': 5, 'field': 'date', 'message': 'Cannot read the date "31-13-2026"'},
      ];
      Future<void> run({required bool hidden}) async {
        final api = _FakeApi()
          ..previewQueue.add(ImportPreview.fromJson(_previewJson(errors: errors)));
        await t.pumpWidget(
          screen(const ImportScreen(), api: api, files: _FakeFiles(pick: _file), b: Brightness.light, hidden: hidden),
        );
        await t.pumpAndSettle();
        await t.tap(find.text('HDFC Savings'));
        await t.pumpAndSettle();
        await t.tap(find.text('Choose a CSV file'));
        await t.pumpAndSettle();
      }

      await run(hidden: false);
      expect(find.textContaining('12,345.00'), findsOneWidget);
      await run(hidden: true);
      expect(find.textContaining('12,345.00'), findsNothing);
      expect(find.textContaining('amount: Cannot read the amount'), findsOneWidget);
      // A date cell is not money: its message stays.
      expect(find.textContaining('31-13-2026'), findsOneWidget);
    });

    testWidgets('Import: both switches speak their name and state, and a tap on the row flips them', (t) async {
      final handle = t.ensureSemantics();
      usePhone(t, logical: const Size(360, 3000));
      final api = _FakeApi();
      await t.pumpWidget(
        screen(const ImportScreen(), api: api, files: _FakeFiles(pick: _file), b: Brightness.light),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('HDFC Savings'));
      await t.pumpAndSettle();
      await t.tap(find.text('Choose a CSV file'));
      await t.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('Add the ones already there, off')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Change the account balance, off')), findsOneWidget);
      await t.tap(find.text('Change the account balance'));
      await t.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('Change the account balance, on')), findsOneWidget);
      await t.tap(find.text('Add the ones already there'));
      await t.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('Add the ones already there, on')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('the copy says what is left out of an export and where an import goes', (t) async {
      usePhone(t, logical: const Size(360, 2400));
      await t.pumpWidget(screen(const ExportScreen(), api: _FakeApi(), files: _FakeFiles(), b: Brightness.light));
      await t.pumpAndSettle();
      expect(find.textContaining('transfers'), findsOneWidget);
      expect(find.textContaining('planned payments that have not happened'), findsOneWidget);
      await t.pumpWidget(screen(const ImportScreen(), api: _FakeApi(), files: _FakeFiles(), b: Brightness.light));
      await t.pumpAndSettle();
      expect(find.textContaining('All rows go into the account you pick'), findsOneWidget);
      expect(find.textContaining('Every row goes into this account'), findsOneWidget);
    });

    testWidgets('Import: a lost Add says so above a failed read, and again on the preview with the duplicates switch off', (t) async {
      usePhone(t, logical: const Size(360, 3200));
      // First a read that fails after the lost Add.
      final failing = _FakeApi()
        ..previewQueue.addAll([
          ImportPreview.fromJson(_previewJson()),
          const ApiException(code: 'NETWORK', message: ''),
        ])
        ..commitQueue.add(const ApiException(code: 'TIMEOUT', message: ''));
      await t.pumpWidget(
        screen(const ImportScreen(), api: failing, files: _FakeFiles(pick: _file), b: Brightness.light),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('HDFC Savings'));
      await t.pumpAndSettle();
      await t.tap(find.text('Choose a CSV file'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Add 3 transactions'));
      await t.pumpAndSettle();
      expect(find.textContaining('The server did not answer'), findsOneWidget);
      expect(find.textContaining('may have been added to HDFC Savings'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      // Then a read that works: the note stays, the switch is off and cannot be turned on.
      final ok = _FakeApi()..commitQueue.add(const ApiException(code: 'TIMEOUT', message: ''));
      await t.pumpWidget(
        screen(const ImportScreen(), api: ok, files: _FakeFiles(pick: _file), b: Brightness.light),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('HDFC Savings'));
      await t.pumpAndSettle();
      await t.tap(find.text('Choose a CSV file'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Add 3 transactions'));
      await t.pumpAndSettle();
      expect(find.textContaining('The server did not answer'), findsOneWidget);
      expect(find.text('Off for now: some rows may already be added'), findsOneWidget);
      await t.tap(find.text('Add the ones already there'), warnIfMissed: false);
      await t.pumpAndSettle();
      expect(find.text('Off for now: some rows may already be added'), findsOneWidget);
      await t.tap(find.text('Dismiss'));
      await t.pumpAndSettle();
      expect(find.textContaining('The server did not answer'), findsNothing);
      // The switch stays locked for the rest of the screen.
      expect(find.text('Off for now: some rows may already be added'), findsOneWidget);
    });

    testWidgets(
      'the columns sheet shows the money-in and money-out form and cannot continue half filled',
      (t) async {
        usePhone(t, logical: const Size(360, 1800));
        ColumnChoice? got;
        await t.pumpWidget(
          harness(
            screen: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () async => got = await showMappingSheet(
                      context,
                      headers: const ['Date', 'Out', 'In'],
                      initial: const ImportMapping(),
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
            brightness: Brightness.light,
            native: FakeNative(),
          ),
        );
        await t.tap(find.text('open'));
        await t.pumpAndSettle();
        expect(
          t
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Read the file'),
              )
              .onPressed,
          isNull,
        );
        await t.tap(find.text('Money in and out'));
        await t.pumpAndSettle();
        expect(find.text('Money out'), findsOneWidget);
        expect(find.text('Money in'), findsOneWidget);
        expect(got, isNull);
      },
    );
  });
}

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

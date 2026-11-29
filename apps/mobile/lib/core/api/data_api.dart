import 'dart:convert';

import 'api_error.dart';
import 'idempotency.dart';
import 'review_api.dart';

/// How the dates in a file read when a cell like 04/05/2026 could be either. The server has no default: the person
/// says, or a file whose dates cannot be told apart is not imported.
enum DateOrder {
  /// 31/12/2026
  dmy('dmy'),

  /// 12/31/2026
  mdy('mdy'),

  /// 2026-12-31 (a four-digit year first).
  ymd('ymd');

  const DateOrder(this.wire);
  final String wire;
}

/// How the sign of an amount reads: negative is spending ("signed"), or every row is spending or income.
enum AmountSign {
  signed('signed'),
  expense('expense'),
  income('income');

  const AmountSign(this.wire);
  final String wire;
}

/// Which column of the file feeds which field, by header text. Either [amount] or both [debit] and [credit].
class ImportMapping {
  const ImportMapping({
    this.date,
    this.amount,
    this.debit,
    this.credit,
    this.type,
    this.description,
    this.category,
    this.note,
    this.tags,
  });

  final String? date;
  final String? amount;
  final String? debit;
  final String? credit;
  final String? type;
  final String? description;
  final String? category;
  final String? note;
  final String? tags;

  /// Enough to preview: a date and an amount (or a debit and a credit column).
  bool get isComplete =>
      date != null && (amount != null || (debit != null && credit != null));

  ImportMapping copyWith({
    Object? date = _keep,
    Object? amount = _keep,
    Object? debit = _keep,
    Object? credit = _keep,
    Object? type = _keep,
    Object? description = _keep,
    Object? category = _keep,
    Object? note = _keep,
    Object? tags = _keep,
  }) => ImportMapping(
    date: identical(date, _keep) ? this.date : date as String?,
    amount: identical(amount, _keep) ? this.amount : amount as String?,
    debit: identical(debit, _keep) ? this.debit : debit as String?,
    credit: identical(credit, _keep) ? this.credit : credit as String?,
    type: identical(type, _keep) ? this.type : type as String?,
    description: identical(description, _keep)
        ? this.description
        : description as String?,
    category: identical(category, _keep) ? this.category : category as String?,
    note: identical(note, _keep) ? this.note : note as String?,
    tags: identical(tags, _keep) ? this.tags : tags as String?,
  );

  Map<String, String> toJson() => {
    'date': ?date,
    'amount': ?amount,
    'debit': ?debit,
    'credit': ?credit,
    'type': ?type,
    'description': ?description,
    'category': ?category,
    'note': ?note,
    'tags': ?tags,
  };

  factory ImportMapping.fromJson(Object? j) {
    if (j is! Map) return const ImportMapping();
    String? text(String k) {
      final v = j[k];
      return v is String && v.trim().isNotEmpty ? v : null;
    }

    return ImportMapping(
      date: text('date'),
      amount: text('amount'),
      debit: text('debit'),
      credit: text('credit'),
      type: text('type'),
      description: text('description'),
      category: text('category'),
      note: text('note'),
      tags: text('tags'),
    );
  }

  static const _keep = Object();

  @override
  bool operator ==(Object other) =>
      other is ImportMapping && _sameMap(other.toJson(), toJson());

  @override
  int get hashCode =>
      Object.hashAll([for (final e in toJson().entries) '${e.key}=${e.value}']);
}

bool _sameMap(Map<String, String> a, Map<String, String> b) {
  if (a.length != b.length) return false;
  for (final e in a.entries) {
    if (b[e.key] != e.value) return false;
  }
  return true;
}

/// What goes to preview and commit.
class ImportRequest {
  const ImportRequest({
    required this.accountId,
    required this.csv,
    this.mapping,
    this.dateOrder,
    this.amountSign,
  });

  final String accountId;
  final String csv;
  final ImportMapping? mapping;
  final DateOrder? dateOrder;
  final AmountSign? amountSign;

  Map<String, Object?> toJson() => {
    'accountId': accountId,
    'csv': csv,
    if (mapping != null && mapping!.toJson().isNotEmpty)
      'mapping': mapping!.toJson(),
    if (dateOrder != null) 'dateOrder': dateOrder!.wire,
    if (amountSign != null) 'amountSign': amountSign!.wire,
  };
}

/// One line the server could not read: the file's row number (1 is the first data row), the field and why.
class ImportIssue {
  const ImportIssue({
    required this.row,
    required this.field,
    required this.message,
  });
  final int row;
  final String field;
  final String message;

  factory ImportIssue.fromJson(Map<String, dynamic> j) => ImportIssue(
    row: (j['row'] as num?)?.toInt() ?? 0,
    field: j['field']?.toString() ?? '',
    message: j['message']?.toString() ?? '',
  );
}

/// One of the first rows of the file as the server read it.
class ImportSample {
  const ImportSample({
    required this.row,
    required this.date,
    required this.isIncome,
    required this.amount,
    required this.description,
    this.category,
    this.tags = const [],
    this.duplicate = false,
  });

  final int row;
  final String date;
  final bool isIncome;

  /// Paise, never negative.
  final int amount;
  final String description;
  final String? category;
  final List<String> tags;
  final bool duplicate;

  factory ImportSample.fromJson(Map<String, dynamic> j) {
    final amount = j['amount'];
    final tags = j['tags'];
    final category = j['category'];
    return ImportSample(
      row: (j['row'] as num?)?.toInt() ?? 0,
      date: j['date']?.toString() ?? '',
      isIncome: j['type'] == 'income',
      amount: amount is num ? amount.toInt().abs() : 0,
      description: j['description']?.toString() ?? '',
      category: category is String && category.trim().isNotEmpty
          ? category
          : null,
      tags: tags is List ? [for (final t in tags) t.toString()] : const [],
      duplicate: j['duplicate'] == true,
    );
  }
}

/// `POST /import/preview`: nothing is written; this is what a commit would do.
class ImportPreview {
  const ImportPreview({
    required this.accountName,
    required this.headers,
    required this.mapping,
    required this.totalRows,
    required this.validCount,
    required this.duplicateCount,
    required this.invalidCount,
    required this.importCount,
    required this.incomeTotal,
    required this.expenseTotal,
    required this.errors,
    required this.sample,
    required this.ambiguousDates,
    required this.warnings,
  });

  final String accountName;
  final List<String> headers;
  final ImportMapping mapping;
  final int totalRows;
  final int validCount;
  final int duplicateCount;
  final int invalidCount;

  /// What a commit would add with the default settings (duplicates left out).
  final int importCount;

  /// Paise.
  final int incomeTotal;
  final int expenseTotal;
  final List<ImportIssue> errors;
  final List<ImportSample> sample;

  /// Some dates read two ways (04/05/2026): a date order must be chosen before anything is imported.
  final bool ambiguousDates;
  final List<String> warnings;

  factory ImportPreview.fromJson(Object? data) {
    if (data is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final j = data.cast<String, dynamic>();
    int n(String k) => (j[k] as num?)?.toInt() ?? 0;
    List<T> list<T>(String k, T Function(Map<String, dynamic>) f) {
      final v = j[k];
      return v is List
          ? [
              for (final e in v)
                if (e is Map) f(e.cast<String, dynamic>()),
            ]
          : <T>[];
    }

    final account = j['account'];
    final headers = j['headers'];
    final warnings = j['warnings'];
    return ImportPreview(
      accountName: account is Map ? (account['name']?.toString() ?? '') : '',
      headers: headers is List
          ? [for (final h in headers) h.toString()]
          : const [],
      mapping: ImportMapping.fromJson(j['mapping']),
      totalRows: n('totalRows'),
      validCount: n('validCount'),
      duplicateCount: n('duplicateCount'),
      invalidCount: n('invalidCount'),
      importCount: n('importCount'),
      incomeTotal: n('incomeTotal'),
      expenseTotal: n('expenseTotal'),
      errors: list('errors', ImportIssue.fromJson),
      sample: list('sample', ImportSample.fromJson),
      ambiguousDates: j['ambiguousDates'] == true,
      warnings: warnings is List
          ? [for (final w in warnings) w.toString()]
          : const [],
    );
  }
}

/// `POST /import/commit` (201).
class ImportResult {
  const ImportResult({
    required this.totalRows,
    required this.imported,
    required this.skippedDuplicates,
    required this.invalidCount,
    required this.failed,
    required this.errors,
  });

  final int totalRows;
  final int imported;
  final int skippedDuplicates;
  final int invalidCount;

  /// Valid rows the server could not write.
  final int failed;
  final List<ImportIssue> errors;

  factory ImportResult.fromJson(Object? data) {
    if (data is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final j = data.cast<String, dynamic>();
    int n(String k) => (j[k] as num?)?.toInt() ?? 0;
    final errors = j['errors'];
    return ImportResult(
      totalRows: n('totalRows'),
      imported: n('imported'),
      skippedDuplicates: n('skippedDuplicates'),
      invalidCount: n('invalidCount'),
      failed: n('failed'),
      errors: errors is List
          ? [
              for (final e in errors)
                if (e is Map) ImportIssue.fromJson(e.cast<String, dynamic>()),
            ]
          : const [],
    );
  }
}

/// A downloaded export: the file text and what the server said about it.
class ExportFile {
  const ExportFile({
    required this.csv,
    required this.rows,
    required this.truncated,
  });
  final String csv;
  final int rows;

  /// The server stopped at its row limit; a shorter date range gets the rest.
  final bool truncated;
}

/// The reason code the import routes put in `error.details.code` (or the envelope's own `reason`), such as
/// `NEEDS_MAPPING`, `INVALID_CSV`, `NEEDS_DATE_ORDER`, `TOO_MANY_EXISTING`.
String? importCode(Object error) {
  if (error is! ApiException) return null;
  final c = error.details?['code'];
  return c is String ? c : error.reason;
}

/// A file the server could not map to columns by itself: the headers it saw, and which fields it still needs.
({List<String> headers, List<String> missing})? needsMapping(Object error) {
  if (error is! ApiException || importCode(error) != 'NEEDS_MAPPING') {
    return null;
  }
  List<String> strings(Object? v) =>
      v is List ? [for (final e in v) e.toString()] : const [];
  return (
    headers: strings(error.details?['headers']),
    missing: strings(error.details?['missingColumns']),
  );
}

/// True when the server has no such route (an older server): a plain 404 without the API's own envelope code.
bool importUnsupported(Object error) =>
    error is ApiException &&
    error.status == 404 &&
    error.code != 'NOT_FOUND' &&
    error.code != 'NOT_FOUND_ACCOUNT';

/// Words for a failed export or import that the screen can show as they are. Nothing from the file or the server's
/// own text is shown, only fixed copy.
String dataErrorMessage(Object error) {
  if (error is! ApiException) return 'Something went wrong. Try again.';
  if (importUnsupported(error)) {
    return 'This server is too old for this. Update the server first.';
  }
  switch (importCode(error)) {
    case 'NEEDS_DATE_ORDER':
      return 'Some dates could be read two ways. Choose day first or month first, then try again.';
    case 'TOO_MANY_EXISTING':
      return 'This file covers too many days that already have transactions. Split it into shorter periods.';
    case 'INVALID_CSV':
      return "This file isn't a CSV the server can read. Export it again as CSV.";
    case 'NEEDS_MAPPING':
      return 'Match the file’s columns first.';
  }
  if (error.code == 'CONFLICT' || error.status == 409) {
    return 'Another import is running on this account. Try again in a minute.';
  }
  if (error.status == 413) {
    return 'This file is too big. Split it into smaller files.';
  }
  if (error.code == 'NOT_FOUND' || error.status == 404) {
    return 'That account is no longer available. Pick another one.';
  }
  return error.plainMessage;
}

/// Export and import over `/api/integrations/export/transactions` and `/import/preview|commit`. An older server
/// answers 404, which callers show as "update the server" (see [importUnsupported]).
class DataApi {
  const DataApi(this._api);
  final ReviewApi _api;

  /// Largest file the server takes: it counts characters of the text and refuses above 1,000,000.
  static const maxFileBytes = 1000000;

  /// A file is read in full only up to this many bytes (four per character is the most UTF-8 spends); past it the
  /// file cannot be under the character limit and is refused before reading.
  static const maxReadBytes = maxFileBytes * 4;

  /// The server's cap on the whole request body, which holds the file as escaped JSON text.
  static const maxBodyBytes = 1090000;

  /// The server may spend up to 60 seconds on 500 rows; the app waits a little longer than it.
  static const previewTimeout = Duration(seconds: 70);
  static const commitTimeout = Duration(seconds: 80);

  /// Most rows one import takes.
  static const maxRows = 500;

  static const _export = '/api/integrations/export/transactions';
  static const _preview = '/api/integrations/import/preview';
  static const _commit = '/api/integrations/import/commit';

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Transactions as CSV, optionally for one account and a date range (both ends included).
  Future<ExportFile> exportTransactions({
    String? accountId,
    DateTime? from,
    DateTime? to,
  }) async {
    final q = <String, String>{
      'accountId': ?accountId,
      if (from != null) 'dateFrom': _date(from),
      if (to != null) 'dateTo': _date(to),
    };
    final path = q.isEmpty
        ? _export
        : '$_export?${Uri(queryParameters: q).query}';
    final res = await _api.getText(path);
    final rows = int.tryParse(res.headers['x-export-rows'] ?? '');
    return ExportFile(
      csv: res.body,
      rows: rows ?? _countRows(res.body),
      truncated: res.headers['x-export-truncated']?.toLowerCase() == 'true',
    );
  }

  /// Data rows when the server sent no count: lines minus the header, ignoring a trailing newline.
  static int _countRows(String csv) {
    final lines = const LineSplitter()
        .convert(csv)
        .where((l) => l.trim().isNotEmpty)
        .length;
    return lines > 0 ? lines - 1 : 0;
  }

  /// A dry run: what would be imported, skipped as a duplicate or refused. Writes nothing.
  Future<ImportPreview> preview(ImportRequest r) async =>
      ImportPreview.fromJson(
        await _api.request('POST', _preview, body: r.toJson(), receiveTimeout: previewTimeout),
      );

  /// Writes the rows. [idempotencyKey] is made once per attempt and reused if the same attempt is retried.
  Future<ImportResult> commit(
    ImportRequest r, {
    required String idempotencyKey,
    bool includeDuplicates = false,
    bool adjustBalance = false,
  }) async => ImportResult.fromJson(
    await _api.request(
      'POST',
      _commit,
      body: {
        ...r.toJson(),
        'includeDuplicates': includeDuplicates,
        'adjustBalance': adjustBalance,
      },
      idempotencyKey: idempotencyKey,
      receiveTimeout: commitTimeout,
    ),
  );

  /// A fresh key for one import attempt.
  static String newKey() => newIdempotencyKey();
}

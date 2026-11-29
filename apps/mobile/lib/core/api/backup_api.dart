import 'dart:convert';
import 'dart:typed_data';

import '../offload.dart';
import 'api_error.dart';
import 'budgets_api.dart' show isOldServer;

/// The passphrase is 12 to 256 characters; the server refuses anything else.
const minPassphraseLength = 12;
const maxPassphraseLength = 256;

/// The server answers a restore with at most about 4 MB of file (Vercel's request limit). Bigger files are not
/// even read.
const maxBackupFileBytes = 4 * 1000 * 1000;

/// What a backup holds, in the order the server lists it, with the words the screens use. The key is the
/// server's name for the kind (`counts` in both answers).
const backupKinds = <({String key, String label, String one})>[
  (key: 'accounts', label: 'Accounts', one: 'account'),
  (key: 'transactions', label: 'Transactions', one: 'transaction'),
  (key: 'budgets', label: 'Budgets', one: 'budget'),
  (key: 'goals', label: 'Goals', one: 'goal'),
  (key: 'loans', label: 'Loans', one: 'loan'),
  (key: 'repayments', label: 'Loan repayments', one: 'repayment'),
  (key: 'sinkingFunds', label: 'Sinking funds', one: 'sinking fund'),
  (key: 'manualAssets', label: 'Assets you added', one: 'asset'),
  (key: 'holdings', label: 'Investments', one: 'investment'),
  (key: 'rules', label: 'Categorise rules', one: 'rule'),
  (key: 'subscriptionDecisions', label: 'Subscription choices', one: 'choice'),
  (key: 'spendLimit', label: 'Spend limit', one: 'limit'),
];

/// A backup the server just made: the file as text (what is saved and shared, never changed by the app), when it
/// was made, and how many rows of each kind went in.
class BackupMade {
  const BackupMade({
    required this.file,
    required this.createdAt,
    required this.counts,
    required this.omitted,
    this.warnings = const [],
  });

  /// `jsonEncode` of the server's `backup` object. The bytes the person keeps.
  final String file;
  final DateTime createdAt;
  final Map<String, int> counts;

  /// Rows the server could not put in (a transaction of a deleted account, say). Empty when nothing was left out.
  final Map<String, int> omitted;

  /// Plain sentences from the server about what is not in the file (receipts, say). Shown as they are.
  final List<String> warnings;

  int get total => counts.values.fold(0, (a, b) => a + b);
  int get omittedTotal => omitted.values.fold(0, (a, b) => a + b);
}

/// How many rows of one kind a restore would add and how many are already here.
class RestoreCount {
  const RestoreCount({
    required this.inBackup,
    required this.toCreate,
    required this.existing,
  });
  final int inBackup;
  final int toCreate;
  final int existing;
}

/// What the backup's currency means for this account: the one it was made in, the one set here, and whether a
/// restore would set the base currency (an account that has none yet).
class BaseCurrencyChange {
  const BaseCurrencyChange({
    required this.inBackup,
    required this.current,
    required this.willSet,
  });
  final String? inBackup;
  final String? current;
  final bool willSet;
}

/// The server's answer to a restore, real or dry run.
class RestoreReport {
  const RestoreReport({
    required this.dryRun,
    required this.restored,
    required this.createdAt,
    required this.counts,
    required this.warnings,
    this.baseCurrency,
  });

  final bool dryRun;
  final bool restored;

  /// When the backup file was made (null if the server did not say).
  final DateTime? createdAt;
  final Map<String, RestoreCount> counts;

  /// Plain sentences from the server, shown as they are.
  final List<String> warnings;

  /// Null from a server that does not report it.
  final BaseCurrencyChange? baseCurrency;

  int get toCreate => counts.values.fold(0, (a, b) => a + b.toCreate);
  int get existing => counts.values.fold(0, (a, b) => a + b.existing);
  int get inBackup => counts.values.fold(0, (a, b) => a + b.inBackup);
}

/// A backup file the person picked, read and checked to be an object with the format name, not yet opened (the
/// server does that with the passphrase). Only the text is kept: it is sent as it is.
class BackupFile {
  const BackupFile({
    required this.name,
    required this.text,
    required this.createdAt,
  });
  final String name;
  final String text;
  final DateTime? createdAt;
}

/// Why a picked file is not a backup, in the words shown to the person.
class BackupFileProblem implements Exception {
  const BackupFileProblem(this.message);
  final String message;
  @override
  String toString() => 'BackupFileProblem';
}

/// Checks the picked file without opening it: small enough, JSON, an object, and the format name the server
/// writes. Throws [BackupFileProblem] with plain words otherwise. Nothing in the file is logged.
BackupFile parseBackupFile(String name, String text) {
  final r = _check(text);
  final problem = r.problem;
  if (problem != null) throw BackupFileProblem(problem);
  return _file(name, text, r.createdAt);
}

/// The same check from the file's bytes, with the reading as text and the decoding done on another isolate: a
/// backup file can be 4 MB. Only the text and the made-at time come back.
Future<BackupFile> parseBackupBytes(String name, Uint8List bytes) async {
  final r = await offload(() => _checkBytes(bytes));
  final problem = r.problem;
  if (problem != null) throw BackupFileProblem(problem);
  return _file(name, r.text!, r.createdAt);
}

BackupFile _file(String name, String text, String? createdAt) => BackupFile(
  name: name,
  text: text,
  createdAt: createdAt == null ? null : DateTime.tryParse(createdAt)?.toLocal(),
);

const _notABackup = "This isn't a backup file from Expense Tracker.";
const _tooBigFile =
    'This file is too big to restore here. A backup file is at most about 4 MB.';

/// Records, not exceptions, so the answer can come back from another isolate.
({String? text, String? createdAt, String? problem}) _checkBytes(
  Uint8List bytes,
) {
  if (bytes.length > maxBackupFileBytes) {
    return (text: null, createdAt: null, problem: _tooBigFile);
  }
  final String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    return (text: null, createdAt: null, problem: _notABackup);
  }
  final r = _check(text);
  return (
    text: r.problem == null ? text : null,
    createdAt: r.createdAt,
    problem: r.problem,
  );
}

({String? createdAt, String? problem}) _check(String text) {
  if (text.length > maxBackupFileBytes) {
    return (createdAt: null, problem: _tooBigFile);
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException {
    return (createdAt: null, problem: _notABackup);
  }
  if (decoded is! Map || decoded['format'] != 'expense-tracker-backup') {
    return (createdAt: null, problem: _notABackup);
  }
  final made = decoded['createdAt'];
  return (createdAt: made is String ? made : null, problem: null);
}

const _backupTookLong = 'The backup took too long. Try again.';
const _restoreTookLong =
    'The restore took too long and may still be running. Wait a minute, then check the backup again.';

/// The words for a failed backup or restore. Never the server's own text, never the passphrase: the codes the
/// server sends are mapped to fixed sentences, and anything unknown gets generic words.
String backupErrorText(Object e, {required bool restoring}) {
  if (e is BackupFileProblem) return e.message;
  if (e is! ApiException) {
    return restoring
        ? "Couldn't restore. Try again."
        : "Couldn't make the backup. Try again.";
  }
  if (isOldServer(e)) {
    return "This server can't make or restore backups from the app yet. Update the server.";
  }
  // The phone gave up waiting, or the server cut its own job off. Either way a restore may still be running.
  if (e.code == 'TIMEOUT') {
    return restoring ? _restoreTookLong : _backupTookLong;
  }
  if (e.code == 'INTERNAL_ERROR' || (e.status ?? 0) >= 500) {
    if (e.reason == 'timeout') {
      return restoring ? _restoreTookLong : _backupTookLong;
    }
    return e.plainMessage;
  }
  if (e.status == 413 && restoring) {
    // The platform's own limit on what it accepts, answered before the server's code runs.
    return 'This file is too big to restore through this server. A backup file is at most about 4 MB.';
  }
  if (e.status == 413 ||
      e.code == 'TOO_LARGE_FOR_RESPONSE' ||
      e.reason == 'too_large_for_response') {
    return 'Your data is too big for one backup file. Export your transactions as a CSV file instead.';
  }
  if (e.code == 'BASE_CURRENCY_UNKNOWN' ||
      e.reason == 'BASE_CURRENCY_UNKNOWN') {
    return 'This older backup does not record its currency. Restore it into an account whose base currency is INR.';
  }
  if (e.code == 'BASE_CURRENCY_MISMATCH' ||
      e.reason == 'BASE_CURRENCY_MISMATCH') {
    return 'This backup uses a different base currency. Restore it into an account with the same base currency.';
  }
  switch (e.reason) {
    case 'unreadable':
      return "That passphrase doesn't open this file, or the file has changed.";
    case 'invalid':
      return "This server can't read this backup. It may be from a newer version. Update the server and the app.";
    case 'too_large':
      return restoring
          ? 'This file is too big to restore through this server. A backup file is at most about 4 MB.'
          : 'There is too much data for one backup file. Export your transactions as a CSV file instead.';
    case 'timeout':
      // A 4xx timeout is the upload being too slow to arrive, not a slow job.
      return 'The upload was too slow. Try again on a better connection.';
    case 'busy':
      return 'The server is busy opening other backups. Try again in a minute.';
  }
  if (e.code == 'IDEMPOTENCY_CONFLICT' || e.code == 'CONFLICT') {
    return restoring
        ? 'This restore is already running, or the file changed. Check the backup again.'
        : 'A backup is already being made. Try again in a minute.';
  }
  if (e.isRateLimited) {
    return 'Too many backup attempts. Wait a few minutes and try again.';
  }
  if (e.code == 'VALIDATION_ERROR') {
    return 'The passphrase must be $minPassphraseLength to $maxPassphraseLength characters.';
  }
  return e.plainMessage;
}

/// How the app reaches the server for a backup: like `ReviewApi.request`, with a longer wait for the answer.
typedef TimedCall = Future<Object?> Function(
  String method,
  String path, {
  Object? body,
  String? idempotencyKey,
  Duration? receiveTimeout,
});

/// Encrypted backup over `/api/integrations/backup` and `/backup/restore` (web `src/lib/backup-service.ts`,
/// `docs/backup.md`). The passphrase goes in the request body of one call and is not kept: nothing here stores,
/// logs or returns it.
class BackupApi {
  BackupApi(this._call);
  final TimedCall _call;

  static const _base = '/api/integrations/backup';

  /// The server cuts a backup or restore job off at 50 seconds; the phone waits a little longer than that for the
  /// answer (the shared limit of 30 seconds would give up on a big account first).
  static const wait = Duration(seconds: 65);

  /// Makes a backup protected by [passphrase]. An older server answers 404 (see [backupErrorText]).
  Future<BackupMade> create(String passphrase) async {
    final data = await _call(
      'POST',
      _base,
      body: {'passphrase': passphrase},
      receiveTimeout: wait,
    );
    final m = _map(data);
    final file = m['backup'];
    final made = m['createdAt'];
    if (file is! Map || made is! String) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return BackupMade(
      // A few megabytes of text: written out on another isolate, as the server's own object, not changed.
      file: await offload(() => jsonEncode(file)),
      createdAt: DateTime.tryParse(made)?.toLocal() ?? DateTime.now(),
      counts: _ints(m['counts']),
      omitted: _ints(m['omitted']),
      warnings: _warnings(m['warnings']),
    );
  }

  /// Opens [file] with [passphrase]. With [dryRun] nothing is written and no [key] is needed; a real restore
  /// carries [key] (one per user action, kept across a retry so a lost answer is not applied twice).
  Future<RestoreReport> restore(
    BackupFile file,
    String passphrase, {
    required bool dryRun,
    String? key,
  }) async {
    // The body is put together as text around the file's own text (already known to be valid JSON), so the 4 MB
    // file is not encoded again on the UI isolate.
    final body =
        '{"passphrase":${jsonEncode(passphrase)},"backup":${file.text},"dryRun":$dryRun,"mode":"merge"}';
    final data = await _call(
      'POST',
      '$_base/restore',
      body: body,
      idempotencyKey: dryRun ? null : key,
      receiveTimeout: wait,
    );
    final m = _map(data);
    final counts = <String, RestoreCount>{};
    final raw = m['counts'];
    if (raw is Map) {
      for (final e in raw.entries) {
        final v = e.value;
        if (v is! Map) continue;
        counts[e.key.toString()] = RestoreCount(
          inBackup: _int(v['inBackup']),
          toCreate: _int(v['toCreate']),
          existing: _int(v['existing']),
        );
      }
    }
    final made = m['backupCreatedAt'];
    final base = m['baseCurrency'];
    return RestoreReport(
      dryRun: m['dryRun'] == true,
      restored: m['restored'] == true,
      createdAt: made is String ? DateTime.tryParse(made)?.toLocal() : null,
      counts: counts,
      warnings: _warnings(m['warnings']),
      baseCurrency: base is Map
          ? BaseCurrencyChange(
              inBackup: base['inBackup'] is String
                  ? base['inBackup'] as String
                  : null,
              current: base['current'] is String
                  ? base['current'] as String
                  : null,
              willSet: base['willSet'] == true,
            )
          : null,
    );
  }

  static Map<String, dynamic> _map(Object? data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return data.cast<String, dynamic>();
    throw const ApiException(code: 'BAD_RESPONSE', message: '');
  }

  static List<String> _warnings(Object? v) => [
    if (v is List)
      for (final w in v)
        if (w is String && w.trim().isNotEmpty) w.trim(),
  ];

  static int _int(Object? v) => v is num ? v.toInt() : 0;

  static Map<String, int> _ints(Object? v) => {
    if (v is Map)
      for (final e in v.entries)
        if (e.value is num && (e.value as num) > 0)
          e.key.toString(): (e.value as num).toInt(),
  };
}

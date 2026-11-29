import 'dart:convert';

import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/backup_api.dart';
import 'package:trace_money/core/backup.dart';
import 'package:trace_money/core/secure_window.dart';

// Shared by test/backup_test.dart and tool/shots/shots_test.dart: a believable backup server and file picker.

const goodPass = 'correct horse battery';

String fileText({
  String format = 'expense-tracker-backup',
  String createdAt = '2026-10-20T10:00:00.000Z',
}) => jsonEncode({
  'format': format,
  'v': 2,
  'createdAt': createdAt,
  'kdf': {'name': 'scrypt'},
  'cipher': {'name': 'aes-256-gcm'},
  'ciphertext': 'AAAA',
});

BackupFile backupFile({
  String name = 'expense-tracker-backup-2026-10-20.etbackup',
}) => parseBackupFile(name, fileText());

Map<String, Object?> madeDoc({
  Map<String, Object?>? omitted,
  List<String> warnings = const [],
}) => {
  'backup': {
    'format': 'expense-tracker-backup',
    'v': 2,
    'createdAt': '2026-10-24T09:30:00.000Z',
    'kdf': {'name': 'scrypt', 'N': 131072},
    'cipher': {'name': 'aes-256-gcm'},
    'ciphertext': 'QUJD',
  },
  'createdAt': '2026-10-24T09:30:00.000Z',
  'counts': {
    'accounts': 3,
    'transactions': 120,
    'budgets': 0,
    'goals': 2,
    'spendLimit': 1,
  },
  'omitted': omitted ?? <String, Object?>{},
  'warnings': warnings,
};

Map<String, Object?> reportDoc({
  bool dryRun = true,
  int tx = 40,
  int txExisting = 80,
  List<String> warnings = const [],
  Map<String, Object?>? baseCurrency,
}) => {
  'dryRun': dryRun,
  'restored': !dryRun,
  'backupCreatedAt': '2026-10-20T10:00:00.000Z',
  'counts': {
    'accounts': {'inBackup': 3, 'toCreate': 1, 'existing': 2},
    'transactions': {
      'inBackup': tx + txExisting,
      'toCreate': tx,
      'existing': txExisting,
    },
    'budgets': {'inBackup': 0, 'toCreate': 0, 'existing': 0},
  },
  'warnings': warnings,
  'baseCurrency': ?baseCurrency,
};

class Call {
  Call(this.method, this.path, this.body, this.key, this.receiveTimeout);
  final String method;
  final String path;
  final Object? body;
  final String? key;
  final Duration? receiveTimeout;

  /// The body as a map: a restore sends its JSON as text.
  Map<String, Object?> get json {
    final b = body;
    final decoded = b is String ? jsonDecode(b) : b;
    return (decoded! as Map).cast<String, Object?>();
  }
}

/// The server the app talks to, as far as backup goes.
class FakeBackupServer {
  final calls = <Call>[];
  Object? createError;

  /// For a test of how an odd passphrase travels: any passphrase opens the file.
  bool acceptAnyPassphrase = false;
  Object? Function(Call call)? restoreError;
  Map<String, Object?> made = madeDoc();
  Map<String, Object?> Function({required bool dryRun}) report = ({
    required dryRun,
  }) => reportDoc(dryRun: dryRun);

  Future<Object?> call(
    String method,
    String path, {
    Object? body,
    String? idempotencyKey,
    Duration? receiveTimeout,
  }) async {
    final c = Call(method, path, body, idempotencyKey, receiveTimeout);
    calls.add(c);
    if (path.endsWith('/backup/restore')) {
      final e = restoreError?.call(c);
      if (e != null) throw e;
      final m = c.json;
      if (m['passphrase'] != goodPass && !acceptAnyPassphrase) {
        throw const ApiException(
          code: 'VALIDATION_ERROR',
          message: 'server says nope',
          status: 400,
          reason: 'unreadable',
        );
      }
      return report(dryRun: m['dryRun'] == true);
    }
    final e = createError;
    if (e != null) throw e;
    return made;
  }

  Iterable<Call> get restores =>
      calls.where((c) => c.path.endsWith('/restore'));
  Iterable<Call> get dryRuns => restores.where((c) => c.json['dryRun'] == true);
  Iterable<Call> get real => restores.where((c) => c.json['dryRun'] == false);
}

class FakeFiles implements BackupFiles {
  BackupFile? next;
  Object? pickError;
  int picks = 0;
  int discards = 0;
  Object? shareError;
  final shared = <({String name, String text})>[];

  @override
  Future<BackupFile?> pick() async {
    picks++;
    final e = pickError;
    if (e != null) throw e;
    return next;
  }

  @override
  Future<void> share(String name, String text) async {
    final e = shareError;
    if (e != null) throw e;
    shared.add((name: name, text: text));
  }

  @override
  Future<void> discard() async => discards++;
}

/// Records when the window was asked to be kept out of screenshots and recordings.
class FakeSecureWindow implements SecureWindow {
  final log = <bool>[];

  @override
  Future<void> set(bool on) async => log.add(on);
}

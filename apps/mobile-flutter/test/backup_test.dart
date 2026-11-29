import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/backup_api.dart';
import 'package:trace_money/core/api/idempotency.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/backup.dart';
import 'package:trace_money/core/offload.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/core/secure_window.dart';
import 'package:trace_money/features/backup/backup_screen.dart';
import 'package:trace_money/features/backup/backup_sheet.dart';
import 'package:trace_money/features/backup/passphrase_field.dart';
import 'package:trace_money/features/settings/settings_screen.dart';
import 'package:trace_money/shared/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';

import 'helpers/backup_fakes.dart';
import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

Widget app(
  FakeBackupServer server,
  FakeFiles files, {
  FakeSecureWindow? secure,
  Widget screen = const BackupScreen(),
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool noAnimations = false,
}) => harness(
  screen: screen,
  brightness: brightness,
  textScale: scale,
  disableAnimations: noAnimations,
  native: FakeNative(),
  extra: [
    backupApiProvider.overrideWithValue(BackupApi(server.call)),
    backupFilesProvider.overrideWithValue(files),
    secureWindowProvider.overrideWithValue(secure ?? FakeSecureWindow()),
  ],
);

Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pumpAndSettle();
}

/// At 200% text the second card is below the fold of a lazy list: scroll until it is built and on screen.
Future<void> reveal(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(
    f.hitTestable(),
    200,
    scrollable: find.byType(Scrollable).first,
  );
}

Future<void> openBackup(WidgetTester tester) async {
  await reveal(tester, find.byKey(const ValueKey('backup-start')));
  await tester.tap(find.byKey(const ValueKey('backup-start')));
  await tester.pumpAndSettle();
}

Future<void> typeBackupPass(WidgetTester tester, String a, [String? b]) async {
  await tester.enterText(find.byKey(const ValueKey('backup-pass')), a);
  await tester.enterText(find.byKey(const ValueKey('backup-again')), b ?? a);
  await tester.pump();
}

Future<void> tapText(WidgetTester tester, String label) async {
  final f = find.text(label);
  await tester.ensureVisible(f);
  await tester.tap(f);
}

void main() {
  // A real isolate never finishes under the fake clock of a widget test; the isolate path has its own plain tests.
  setUpAll(() => offloadToIsolate = false);
  tearDownAll(() => offloadToIsolate = true);

  group('backup file check', () {
    test('accepts a file with the format name and reads when it was made', () {
      final f = parseBackupFile('b.etbackup', fileText());
      expect(f.name, 'b.etbackup');
      expect(f.text, fileText());
      expect(f.createdAt, isNotNull);
      expect(f.createdAt!.toUtc().year, 2026);
    });

    test('refuses text that is not JSON, not an object, or not a backup', () {
      for (final bad in [
        'hello',
        '[1,2]',
        '"x"',
        '{}',
        fileText(format: 'something-else'),
      ]) {
        expect(
          () => parseBackupFile('x', bad),
          throwsA(isA<BackupFileProblem>()),
          reason: bad,
        );
      }
    });

    test('refuses a file past 4 MB without parsing it', () {
      final big = 'x' * (maxBackupFileBytes + 1);
      expect(
        () => parseBackupFile('x', big),
        throwsA(
          isA<BackupFileProblem>().having(
            (e) => e.message,
            'message',
            contains('too big'),
          ),
        ),
      );
    });

    test('the file problem never carries file text', () {
      try {
        parseBackupFile('x', 'my secret text');
        fail('should throw');
      } on BackupFileProblem catch (e) {
        expect(e.message, isNot(contains('secret')));
        expect(e.toString(), isNot(contains('secret')));
      }
    });

    test('file name carries the day', () {
      expect(
        backupFileName(DateTime(2026, 10, 4, 23, 59)),
        'expense-tracker-backup-2026-10-04.etbackup',
      );
    });
  });

  group('error words', () {
    ApiException err({
      String code = 'VALIDATION_ERROR',
      int? status = 400,
      String? reason,
      String message = 'hunter2 in the server text',
    }) => ApiException(
      code: code,
      message: message,
      status: status,
      reason: reason,
    );

    test('each server reason has fixed words, never the server text', () {
      final cases = {
        'unreadable': "doesn't open this file",
        'invalid': 'newer version',
        'too_large': 'too big',
        'timeout': 'too slow',
        'busy': 'busy',
      };
      for (final e in cases.entries) {
        final text = backupErrorText(err(reason: e.key), restoring: true);
        expect(text, contains(e.value), reason: e.key);
        expect(text, isNot(contains('hunter2')));
      }
    });

    test(
      'a too-big backup points to the CSV export and does not invite a retry',
      () {
        for (final e in [
          err(status: 413, code: 'TOO_LARGE_FOR_RESPONSE'),
          err(reason: 'too_large_for_response'),
        ]) {
          final text = backupErrorText(e, restoring: false);
          expect(text, contains('CSV'));
          expect(text, isNot(contains('Try again')));
        }
        expect(
          backupErrorText(err(reason: 'too_large'), restoring: false),
          contains('CSV'),
        );
      },
    );

    test('an old server and rate limits and network failures', () {
      expect(
        backupErrorText(
          err(code: 'NOT_FOUND_ROUTE', status: 404),
          restoring: false,
        ),
        contains('Update the server'),
      );
      expect(
        backupErrorText(
          err(code: 'RATE_LIMITED', status: 429),
          restoring: false,
        ),
        contains('Too many backup attempts'),
      );
      expect(
        backupErrorText(err(code: 'NETWORK', status: null), restoring: true),
        contains('reach the server'),
      );
      expect(
        backupErrorText(
          err(code: 'IDEMPOTENCY_CONFLICT', status: 409),
          restoring: true,
        ),
        contains('already running'),
      );
      expect(
        backupErrorText(StateError('passphrase hunter2'), restoring: true),
        isNot(contains('hunter2')),
      );
    });

    test('a restore refused with 413 by the platform says the file is too big for this server', () {
      final text = backupErrorText(
        err(code: 'BAD_RESPONSE', status: 413),
        restoring: true,
      );
      expect(text, contains('too big to restore'));
      expect(
        text,
        isNot(contains('CSV')),
        reason: 'the CSV advice is for making a backup, not for a file already made',
      );
    });

    test('a busy restore and a busy backup both say to wait', () {
      for (final restoring in [true, false]) {
        final text = backupErrorText(
          err(code: 'RATE_LIMITED', status: 429, reason: 'busy'),
          restoring: restoring,
        );
        expect(text, contains('busy'), reason: '$restoring');
        expect(
          text,
          isNot(contains('Too many backup attempts')),
          reason: 'busy is not the attempts limit',
        );
      }
    });

    test('a job the server cut off is a slow job, not a slow upload', () {
      final cut = err(code: 'INTERNAL_ERROR', status: 500, reason: 'timeout');
      expect(
        backupErrorText(cut, restoring: false),
        'The backup took too long. Try again.',
      );
      final restore = backupErrorText(cut, restoring: true);
      expect(restore, contains('may still be running'));
      expect(restore, isNot(contains('upload')));
      // Only a 4xx timeout means the upload did not arrive in time.
      expect(
        backupErrorText(err(reason: 'timeout'), restoring: true),
        contains('upload was too slow'),
      );
    });

    test(
      'the phone giving up on the answer says a restore may still be running',
      () {
        final gaveUp = err(code: 'TIMEOUT', status: null);
        expect(
          backupErrorText(gaveUp, restoring: true),
          contains('may still be running'),
        );
        expect(
          backupErrorText(gaveUp, restoring: false),
          'The backup took too long. Try again.',
        );
      },
    );

    test('an older backup with no recorded currency has its own words, by code or by reason', () {
      for (final e in [
        err(code: 'BASE_CURRENCY_UNKNOWN'),
        err(reason: 'BASE_CURRENCY_UNKNOWN'),
      ]) {
        expect(
          backupErrorText(e, restoring: true),
          'This older backup does not record its currency. Restore it into an account whose base currency is INR.',
        );
      }
    });

    test(
      'a different base currency has its own words, by code or by reason',
      () {
        for (final e in [
          err(code: 'BASE_CURRENCY_MISMATCH'),
          err(reason: 'BASE_CURRENCY_MISMATCH'),
        ]) {
          expect(
            backupErrorText(e, restoring: true),
            contains('same base currency'),
          );
        }
      },
    );

    test('a code the app does not know degrades to generic words, never the server text', () {
      final text = backupErrorText(
        err(code: 'SOMETHING_NEW', status: 400, message: 'hunter2 secret'),
        restoring: true,
      );
      expect(text, 'Something went wrong. Try again.');
      expect(
        backupErrorText(
          err(code: 'SOMETHING_NEW', status: 418, reason: 'strange'),
          restoring: false,
        ),
        isNot(contains('strange')),
      );
    });
  });

  group('passphrase strength', () {
    test(
      'short is too short, a phrase is stronger than a word of the same length',
      () {
        expect(passphraseStrength(''), PassphraseStrength.tooShort);
        expect(passphraseStrength('elevenchars'), PassphraseStrength.tooShort);
        expect(passphraseStrength('twelvecharss'), PassphraseStrength.okay);
        expect(
          passphraseStrength('correct horse battery'),
          PassphraseStrength.strong,
        );
        expect(passphraseStrength('a' * 20), PassphraseStrength.strong);
        expect(passphraseStrength('a' * 16), PassphraseStrength.okay);
      },
    );
  });

  group('BackupApi', () {
    test('create posts only the passphrase and keeps the file exactly as sent', () async {
      final s = FakeBackupServer();
      final made = await BackupApi(s.call).create(goodPass);
      final c = s.calls.single;
      expect((c.method, c.path), ('POST', '/api/integrations/backup'));
      expect(c.body, {'passphrase': goodPass});
      expect(
        c.receiveTimeout,
        BackupApi.wait,
        reason:
            'longer than the shared 30 seconds, past the server cut-off of 50',
      );
      expect(BackupApi.wait, greaterThan(const Duration(seconds: 50)));
      expect(jsonDecode(made.file), (s.made['backup']! as Map));
      expect(made.counts, {
        'accounts': 3,
        'transactions': 120,
        'goals': 2,
        'spendLimit': 1,
      }, reason: 'zero counts are dropped');
      expect(made.total, 126);
      expect(made.createdAt.toUtc().hour, 9);
    });

    test('a answer without the file is a bad response', () async {
      final s = FakeBackupServer()
        ..made = {
          'createdAt': '2026-10-24T09:30:00.000Z',
          'counts': <String, Object?>{},
        };
      await expectLater(
        BackupApi(s.call).create(goodPass),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'BAD_RESPONSE'),
        ),
      );
    });

    test('dry run sends no key; a real restore sends the key it is given and merge mode', () async {
      final s = FakeBackupServer();
      final api = BackupApi(s.call);
      final dry = await api.restore(
        backupFile(),
        goodPass,
        dryRun: true,
        key: 'ignored',
      );
      final real = await api.restore(
        backupFile(),
        goodPass,
        dryRun: false,
        key: 'mob-1',
      );
      expect(s.dryRuns.single.key, isNull);
      expect(s.real.single.key, 'mob-1');
      final body = s.real.single.json;
      expect(body['mode'], 'merge');
      expect(
        body['backup'],
        isA<Map>(),
        reason: 'the file object, not its text',
      );
      expect((body['backup'] as Map)['format'], 'expense-tracker-backup');
      expect(dry.dryRun, isTrue);
      expect(real.restored, isTrue);
      expect(dry.counts['transactions']!.toCreate, 40);
      expect((dry.toCreate, dry.existing, dry.inBackup), (41, 82, 123));
    });

    test('warnings come through as plain text, blanks dropped', () async {
      final s = FakeBackupServer()
        ..report = ({required dryRun}) => reportDoc(
          dryRun: dryRun,
          warnings: ['  One thing.  ', '', 'Another.'],
        );
      final r = await BackupApi(s.call)
          .restore(backupFile(), goodPass, dryRun: true);
      expect(r.warnings, ['One thing.', 'Another.']);
    });

    test('the restore body is made around the file text, not encoded again', () async {
      final s = FakeBackupServer();
      final f = backupFile();
      await BackupApi(s.call).restore(f, goodPass, dryRun: true);
      final c = s.calls.single;
      expect(
        c.body,
        isA<String>(),
        reason:
            'sent as text so the 4 MB file is not re-encoded on the UI isolate',
      );
      expect(c.body as String, contains('"backup":${f.text}'));
      expect(c.receiveTimeout, BackupApi.wait);
      expect(c.json['passphrase'], goodPass);
      expect(c.json['dryRun'], isTrue);
      expect(c.json['mode'], 'merge');
    });

    test(
      'a passphrase with quotes and backslashes stays one valid JSON string',
      () async {
        final s = FakeBackupServer()..acceptAnyPassphrase = true;
        const odd = r'pa"ss\phrase with \n and "quotes"';
        await BackupApi(s.call).restore(backupFile(), odd, dryRun: true);
        expect(s.calls.single.json['passphrase'], odd);
      },
    );

    test('the backup answer carries the server warnings', () async {
      final s = FakeBackupServer()
        ..made = madeDoc(
          warnings: ['2 receipts are not included in the backup.', ''],
        );
      final made = await BackupApi(s.call).create(goodPass);
      expect(made.warnings, ['2 receipts are not included in the backup.']);
    });

    test('the restore report carries the base currency, or null from an older server', () async {
      final s = FakeBackupServer()
        ..report = ({required dryRun}) => reportDoc(
          dryRun: dryRun,
          baseCurrency: {'inBackup': 'USD', 'current': null, 'willSet': true},
        );
      final r = await BackupApi(s.call)
          .restore(backupFile(), goodPass, dryRun: true);
      expect(
        (
          r.baseCurrency!.inBackup,
          r.baseCurrency!.current,
          r.baseCurrency!.willSet,
        ),
        ('USD', null, true),
      );
      final old = FakeBackupServer();
      expect(
        (await BackupApi(
          old.call,
        ).restore(backupFile(), goodPass, dryRun: true)).baseCurrency,
        isNull,
      );
    });
  });

  group('off the UI isolate', () {
    setUp(() => offloadToIsolate = true);
    tearDown(() => offloadToIsolate = false);

    test('a picked file is checked on another isolate and a refusal comes back as words', () async {
      final f = await parseBackupBytes(
        'b.etbackup',
        Uint8List.fromList(utf8.encode(fileText())),
      );
      expect(f.text, fileText(), reason: 'the text comes back as it is');
      expect(f.createdAt!.toUtc().year, 2026);
      await expectLater(
        parseBackupBytes('x', Uint8List.fromList(utf8.encode('not json'))),
        throwsA(
          isA<BackupFileProblem>().having(
            (e) => e.message,
            'message',
            contains("isn't a backup"),
          ),
        ),
      );
    });

    test(
      'bytes that are not text, or too many, are refused with words',
      () async {
        await expectLater(
          parseBackupBytes('x', Uint8List.fromList([0xff, 0xfe, 0xfd])),
          throwsA(
            isA<BackupFileProblem>().having(
              (e) => e.message,
              'message',
              contains("isn't a backup"),
            ),
          ),
        );
        await expectLater(
          parseBackupBytes('x', Uint8List(maxBackupFileBytes + 1)),
          throwsA(
            isA<BackupFileProblem>().having(
              (e) => e.message,
              'message',
              contains('too big'),
            ),
          ),
        );
      },
    );

    test('the file made by the server is written out on another isolate, unchanged', () async {
      final s = FakeBackupServer();
      final made = await BackupApi(s.call).create(goodPass);
      expect(jsonDecode(made.file), (s.made['backup']! as Map));
    });

    test('a big answer is decoded on another isolate, a body that is text is sent as it is', () async {
      final seen = <RequestOptions>[];
      final dio = Dio()
        ..httpClientAdapter = _Adapter((o) {
          seen.add(o);
          return jsonEncode({
            'success': true,
            'data': {'blob': 'x' * 300000},
            'requestId': 'r',
          });
        });
      final api = ReviewApi(auth: FixedAuth('https://x.test', 'k'), dio: dio);
      final data = await api.request(
        'POST',
        '/p',
        body: '{"a":1}',
        receiveTimeout: const Duration(seconds: 65),
      );
      expect((data! as Map)['blob'], hasLength(300000));
      expect(
        seen.single.data,
        '{"a":1}',
        reason: 'text goes out as it is, not encoded a second time',
      );
      expect(
        seen.single.headers[Headers.contentTypeHeader] ??
            seen.single.contentType,
        contains('application/json'),
      );
      expect(seen.single.receiveTimeout, const Duration(seconds: 65));
    });

    test('without a receiveTimeout the shared 30 seconds apply', () async {
      final seen = <RequestOptions>[];
      final dio = Dio()
        ..httpClientAdapter = _Adapter((o) {
          seen.add(o);
          return jsonEncode({
            'success': true,
            'data': <String, Object?>{},
            'requestId': 'r',
          });
        });
      await ReviewApi(
        auth: FixedAuth('https://x.test', 'k'),
        dio: dio,
      ).request('GET', '/p');
      expect(seen.single.receiveTimeout, const Duration(seconds: 30));
    });
  });

  group('temporary backup files', () {
    test('share writes etbackup-*/<name> in the cache, hands it over, and a later sweep removes it', () async {
      final cache = await Directory.systemTemp.createTemp('cache-test');
      addTearDown(() => cache.delete(recursive: true));
      final shared = <ShareParams>[];
      final files = DeviceBackupFiles(
        cache: cache,
        sharer: (p) async => shared.add(p),
      );
      await files.share(
        'expense-tracker-backup-2026-10-24.etbackup',
        fileText(),
      );
      final folders = cache.listSync().whereType<Directory>().toList();
      expect(folders, hasLength(1));
      expect(
        folders.single.uri.pathSegments.where((s) => s.isNotEmpty).last,
        startsWith(DeviceBackupFiles.folderPrefix),
      );
      final file = File(
        '${folders.single.path}/expense-tracker-backup-2026-10-24.etbackup',
      );
      expect(
        file.readAsStringSync(),
        fileText(),
        reason: 'the file is exactly what the server made',
      );
      expect(shared.single.files!.single.path, file.path);
      expect(shared.single.fileNameOverrides, [
        'expense-tracker-backup-2026-10-24.etbackup',
      ]);
      expect(
        file.existsSync(),
        isTrue,
        reason: 'still there for the app it was shared with',
      );

      // The next share sweeps the first and leaves one folder.
      await files.share(
        'expense-tracker-backup-2026-10-25.etbackup',
        fileText(),
      );
      expect(cache.listSync().whereType<Directory>(), hasLength(1));
      expect(file.existsSync(), isFalse);

      await DeviceBackupFiles.sweepStale(cache: cache);
      expect(cache.listSync().whereType<Directory>(), isEmpty);
    });

    test('discard removes what share made', () async {
      final cache = await Directory.systemTemp.createTemp('cache-test');
      addTearDown(() => cache.delete(recursive: true));
      final files = DeviceBackupFiles(cache: cache, sharer: (p) async {});
      await files.share('b.etbackup', fileText());
      expect(cache.listSync(), isNotEmpty);
      await files.discard();
      expect(cache.listSync(), isEmpty);
    });

    test('the sweep removes our folders and leaves everything else', () async {
      final cache = await Directory.systemTemp.createTemp('cache-test');
      addTearDown(() => cache.delete(recursive: true));
      final ours = await Directory(
        '${cache.path}/${DeviceBackupFiles.folderPrefix}abc',
      ).create();
      await File('${ours.path}/expense-tracker-backup-2026-10-24.etbackup')
          .writeAsString('x');
      final other = await Directory('${cache.path}/image_cache').create();
      await File(
        '${cache.path}/${DeviceBackupFiles.folderPrefix}file-not-folder',
      ).writeAsString('x');
      await DeviceBackupFiles.sweepStale(cache: cache);
      expect(ours.existsSync(), isFalse);
      expect(other.existsSync(), isTrue);
      expect(
        File('${cache.path}/${DeviceBackupFiles.folderPrefix}file-not-folder')
            .existsSync(),
        isTrue,
      );
    });
  });

  group('Backup screen', () {
    for (final (b, scale) in variants) {
      testWidgets('fits in ${b.name} at ${scale}x text', (tester) async {
        usePhone(tester);
        await tester.pumpWidget(
          app(FakeBackupServer(), FakeFiles(), brightness: b, scale: scale),
        );
        await settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('Backup and restore'), findsWidgets);
        expect(find.byKey(const ValueKey('backup-start')), findsOneWidget);
        await reveal(tester, find.byKey(const ValueKey('restore-start')));
        expect(find.byKey(const ValueKey('restore-start')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('Settings has a Backup and restore row', (tester) async {
      usePhone(tester, logical: const Size(360, 2400));
      await tester.pumpWidget(
        harness(
          screen: const SettingsScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Backup and restore'), findsOneWidget);
    });
  });

  group('Back up now', () {
    for (final (b, scale) in variants) {
      testWidgets(
        'the sheet fits in ${b.name} at ${scale}x text, form and result',
        (tester) async {
          usePhone(tester);
          await tester.pumpWidget(
            app(FakeBackupServer(), FakeFiles(), brightness: b, scale: scale),
          );
          await settle(tester);
          await openBackup(tester);
          expect(tester.takeException(), isNull);
          expect(find.text('Choose a passphrase'), findsOneWidget);
          await typeBackupPass(tester, goodPass);
          await tapText(tester, 'Make backup');
          await settle(tester);
          expect(tester.takeException(), isNull);
          expect(find.byKey(const ValueKey('backup-share')), findsOneWidget);
        },
      );
    }

    testWidgets(
      'the passphrase boxes are hidden and not learned by the keyboard',
      (tester) async {
        usePhone(tester);
        await tester.pumpWidget(app(FakeBackupServer(), FakeFiles()));
        await settle(tester);
        await openBackup(tester);
        for (final k in ['backup-pass', 'backup-again']) {
          final field = tester.widget<TextField>(find.byKey(ValueKey(k)));
          expect(field.obscureText, isTrue, reason: k);
          expect(field.enableSuggestions, isFalse, reason: k);
          expect(field.autocorrect, isFalse, reason: k);
          expect(field.enableIMEPersonalizedLearning, isFalse, reason: k);
          expect(field.autofillHints, isNull, reason: k);
        }
        await tester.tap(find.byTooltip('Show passphrase').first);
        await tester.pump();
        expect(
          tester
              .widget<TextField>(find.byKey(const ValueKey('backup-pass')))
              .obscureText,
          isFalse,
        );
        await tester.tap(find.byTooltip('Hide passphrase').first);
        await tester.pump();
        expect(
          tester
              .widget<TextField>(find.byKey(const ValueKey('backup-pass')))
              .obscureText,
          isTrue,
        );
      },
    );

    testWidgets('Make backup needs 12 characters typed twice the same', (
      tester,
    ) async {
      usePhone(tester);
      final s = FakeBackupServer();
      await tester.pumpWidget(app(s, FakeFiles()));
      await settle(tester);
      await openBackup(tester);
      FilledButton button() => tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Make backup'),
      );
      expect(button().onPressed, isNull);
      await typeBackupPass(tester, 'short');
      expect(button().onPressed, isNull, reason: 'too short');
      expect(find.text('Use at least 12 characters'), findsOneWidget);
      await typeBackupPass(tester, goodPass, 'correct horse batter');
      expect(button().onPressed, isNull, reason: 'second box differs');
      expect(find.text("These don't match yet"), findsOneWidget);
      await typeBackupPass(tester, goodPass);
      expect(button().onPressed, isNotNull);
      expect(find.text("These don't match yet"), findsNothing);
      expect(s.calls, isEmpty, reason: 'nothing is sent until the button');
    });

    testWidgets(
      'a good backup shows what went in, then Share hands the file over unchanged',
      (tester) async {
        usePhone(tester);
        final s = FakeBackupServer();
        final files = FakeFiles();
        await tester.pumpWidget(app(s, files));
        await settle(tester);
        await openBackup(tester);
        await typeBackupPass(tester, goodPass);
        await tapText(tester, 'Make backup');
        await settle(tester);
        expect(find.text('Backup ready'), findsOneWidget);
        expect(
          find.text('126'),
          findsOneWidget,
          reason: 'rows locked in one file',
        );
        expect(find.text('Transactions'), findsOneWidget);
        expect(find.text('120'), findsOneWidget);
        expect(
          find.text('Budgets'),
          findsNothing,
          reason: 'an empty kind is not listed',
        );
        expect(find.textContaining('could not be included'), findsNothing);
        expect(s.calls.single.body, {'passphrase': goodPass});
        // The passphrase boxes are gone and cleared.
        expect(find.byKey(const ValueKey('backup-pass')), findsNothing);

        await tester.tap(find.byKey(const ValueKey('backup-share')));
        await settle(tester);
        expect(files.shared, hasLength(1));
        expect(
          files.shared.single.name,
          'expense-tracker-backup-2026-10-24.etbackup',
        );
        expect(
          jsonDecode(files.shared.single.text),
          (s.made['backup']! as Map),
        );

        await tapText(tester, 'Done');
        await settle(tester);
        expect(
          files.discards,
          0,
          reason: 'the file stays when the sheet closes (the app it went to may still be reading it); the next share and the start-up sweep remove it',
        );
      },
    );

    testWidgets('rows the server could not include are said plainly', (
      tester,
    ) async {
      usePhone(tester);
      final s = FakeBackupServer()
        ..made = madeDoc(omitted: {'transactions': 2});
      await tester.pumpWidget(app(s, FakeFiles()));
      await settle(tester);
      await openBackup(tester);
      await typeBackupPass(tester, goodPass);
      await tapText(tester, 'Make backup');
      await settle(tester);
      expect(find.text('2 rows could not be included.'), findsOneWidget);
    });

    testWidgets(
      'the server warnings about what is not in the file are shown as they are',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1400));
        final s = FakeBackupServer()
          ..made = madeDoc(
            warnings: ['2 receipts are not included in the backup.'],
          );
        await tester.pumpWidget(app(s, FakeFiles()));
        await settle(tester);
        await openBackup(tester);
        await typeBackupPass(tester, goodPass);
        await tapText(tester, 'Make backup');
        await settle(tester);
        expect(
          find.text('2 receipts are not included in the backup.'),
          findsOneWidget,
        );
      },
    );

    testWidgets('a share sheet that fails can be tried again', (tester) async {
      usePhone(tester);
      final files = FakeFiles()..shareError = StateError('no share');
      await tester.pumpWidget(app(FakeBackupServer(), files));
      await settle(tester);
      await openBackup(tester);
      await typeBackupPass(tester, goodPass);
      await tapText(tester, 'Make backup');
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('backup-share')));
      await settle(tester);
      expect(
        find.text("Couldn't open the share sheet. Try again."),
        findsOneWidget,
      );
      files.shareError = null;
      await tester.tap(find.byKey(const ValueKey('backup-share')));
      await settle(tester);
      expect(files.shared, hasLength(1));
      expect(
        find.text("Couldn't open the share sheet. Try again."),
        findsNothing,
      );
    });

    for (final (error, words) in <(ApiException, String)>[
      (
        const ApiException(code: 'X', message: 'too big', status: 413),
        'CSV file',
      ),
      (
        const ApiException(code: 'NOT_FOUND_ROUTE', message: '', status: 404),
        'Update the server',
      ),
      (
        const ApiException(code: 'RATE_LIMITED', message: '', status: 429),
        'Too many backup attempts',
      ),
      (
        const ApiException(
          code: 'VALIDATION_ERROR',
          message: 'x',
          status: 400,
          reason: 'busy',
        ),
        'busy',
      ),
    ]) {
      testWidgets('a failed backup says "$words" and stays on the form', (
        tester,
      ) async {
        usePhone(tester);
        final s = FakeBackupServer()..createError = error;
        await tester.pumpWidget(app(s, FakeFiles()));
        await settle(tester);
        await openBackup(tester);
        await typeBackupPass(tester, goodPass);
        await tapText(tester, 'Make backup');
        await settle(tester);
        expect(find.textContaining(words), findsOneWidget);
        expect(find.byKey(const ValueKey('backup-pass')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(InlineMessage),
            matching: find.textContaining(goodPass),
          ),
          findsNothing,
          reason: 'the passphrase is never shown back',
        );
      });
    }
  });

  group('Restore', () {
    Future<void> pickAndOpen(WidgetTester tester) async {
      await reveal(tester, find.byKey(const ValueKey('restore-start')));
      await tester.tap(find.byKey(const ValueKey('restore-start')));
      await settle(tester);
    }

    testWidgets('backing out of the picker does nothing', (tester) async {
      usePhone(tester);
      final files = FakeFiles();
      await tester.pumpWidget(app(FakeBackupServer(), files));
      await settle(tester);
      await pickAndOpen(tester);
      expect(files.picks, 1);
      expect(find.text('Restore backup'), findsNothing);
    });

    testWidgets(
      'a file that is not a backup is said plainly and nothing is sent',
      (tester) async {
        usePhone(tester);
        final s = FakeBackupServer();
        final files = FakeFiles()
          ..pickError = const BackupFileProblem(
            "This isn't a backup file from Expense Tracker.",
          );
        await tester.pumpWidget(app(s, files));
        await settle(tester);
        await pickAndOpen(tester);
        expect(
          find.text("This isn't a backup file from Expense Tracker."),
          findsOneWidget,
        );
        expect(s.calls, isEmpty);
        expect(find.text('Restore backup'), findsNothing);
      },
    );

    for (final (b, scale) in variants) {
      testWidgets('every step fits in ${b.name} at ${scale}x text', (
        tester,
      ) async {
        usePhone(tester);
        final files = FakeFiles()..next = backupFile();
        final s = FakeBackupServer()
          ..report = ({required dryRun}) => reportDoc(
            dryRun: dryRun,
            warnings: [
              '5 rows in the backup already exist in your trash and were not restored.',
            ],
          );
        await tester.pumpWidget(app(s, files, brightness: b, scale: scale));
        await settle(tester);
        await pickAndOpen(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('Type the passphrase'), findsOneWidget);
        await tester.enterText(
          find.byKey(const ValueKey('restore-pass')),
          goodPass,
        );
        await tester.pump();
        await tapText(tester, 'Check backup');
        await settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('Preview'), findsOneWidget);
        await tapText(tester, 'Restore 41 rows');
        await settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('Restored'), findsWidgets);
      });
    }

    testWidgets(
      'the whole flow: check shows counts and warnings, nothing is written until Restore',
      (tester) async {
        usePhone(tester);
        final files = FakeFiles()..next = backupFile();
        final s = FakeBackupServer()
          ..report = ({required dryRun}) => reportDoc(
            dryRun: dryRun,
            warnings: [
              'Balances of accounts that already exist are not recalculated.',
            ],
          );
        await tester.pumpWidget(app(s, files));
        await settle(tester);
        await pickAndOpen(tester);
        expect(
          find.text('expense-tracker-backup-2026-10-20.etbackup'),
          findsOneWidget,
        );
        await tester.enterText(
          find.byKey(const ValueKey('restore-pass')),
          goodPass,
        );
        await tester.pump();
        await tapText(tester, 'Check backup');
        await settle(tester);

        expect(s.dryRuns, hasLength(1));
        expect(s.real, isEmpty, reason: 'a check writes nothing');
        expect(find.text('41'), findsOneWidget);
        expect(find.text('rows will be added'), findsOneWidget);
        expect(find.text('Accounts'), findsOneWidget);
        expect(find.text('1 to add'), findsOneWidget);
        expect(find.text('2 already here'), findsOneWidget);
        expect(find.text('40 to add'), findsOneWidget);
        expect(find.text('Budgets'), findsNothing);
        expect(
          find.text(
            'Balances of accounts that already exist are not recalculated.',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining('Everything you have now stays as it is'),
          findsOneWidget,
        );

        await tapText(tester, 'Restore 41 rows');
        await settle(tester);
        expect(s.real, hasLength(1));
        expect(s.real.single.key, isNotNull);
        expect(find.text('rows added'), findsOneWidget);
        await tapText(tester, 'Done');
        await settle(tester);
        expect(
          find.textContaining('Restored. Your accounts'),
          findsOneWidget,
          reason: 'the screen says it worked',
        );
      },
    );

    testWidgets(
      'a wrong passphrase says so and the sheet stays for another try',
      (tester) async {
        usePhone(tester);
        final files = FakeFiles()..next = backupFile();
        final s = FakeBackupServer();
        await tester.pumpWidget(app(s, files));
        await settle(tester);
        await pickAndOpen(tester);
        await tester.enterText(
          find.byKey(const ValueKey('restore-pass')),
          'not the right one',
        );
        await tester.pump();
        await tapText(tester, 'Check backup');
        await settle(tester);
        expect(
          find.text(
            "That passphrase doesn't open this file, or the file has changed.",
          ),
          findsOneWidget,
        );
        expect(
          find.text('server says nope'),
          findsNothing,
          reason: 'never the server text',
        );
        expect(
          find.descendant(
            of: find.byType(InlineMessage),
            matching: find.textContaining('not the right one'),
          ),
          findsNothing,
          reason: 'the passphrase is never shown back',
        );
        await tester.enterText(
          find.byKey(const ValueKey('restore-pass')),
          goodPass,
        );
        await tester.pump();
        expect(
          find.textContaining("doesn't open"),
          findsNothing,
          reason: 'typing clears the message',
        );
        await tapText(tester, 'Check backup');
        await settle(tester);
        expect(find.text('Preview'), findsOneWidget);
        expect(s.dryRuns, hasLength(2));
      },
    );

    testWidgets(
      'the passphrase needs 12 characters before Check backup works',
      (tester) async {
        usePhone(tester);
        final files = FakeFiles()..next = backupFile();
        await tester.pumpWidget(app(FakeBackupServer(), files));
        await settle(tester);
        await pickAndOpen(tester);
        FilledButton button() => tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Check backup'),
        );
        expect(button().onPressed, isNull);
        await tester.enterText(
          find.byKey(const ValueKey('restore-pass')),
          'short',
        );
        await tester.pump();
        expect(button().onPressed, isNull);
        await tester.enterText(
          find.byKey(const ValueKey('restore-pass')),
          goodPass,
        );
        await tester.pump();
        expect(button().onPressed, isNotNull);
        final field = tester.widget<TextField>(
          find.byKey(const ValueKey('restore-pass')),
        );
        expect(field.obscureText, isTrue);
        expect(field.enableSuggestions, isFalse);
      },
    );

    testWidgets(
      'a retry of the real restore after a lost answer uses the same key',
      (tester) async {
        usePhone(tester);
        final files = FakeFiles()..next = backupFile();
        final s = FakeBackupServer();
        var failures = 1;
        s.restoreError = (c) {
          if (c.json['dryRun'] == false && failures-- > 0) {
            return const ApiException(code: 'NETWORK', message: '');
          }
          return null;
        };
        await tester.pumpWidget(app(s, files));
        await settle(tester);
        await pickAndOpen(tester);
        await tester.enterText(
          find.byKey(const ValueKey('restore-pass')),
          goodPass,
        );
        await tester.pump();
        await tapText(tester, 'Check backup');
        await settle(tester);
        await tapText(tester, 'Restore 41 rows');
        await settle(tester);
        expect(find.textContaining('reach the server'), findsOneWidget);
        expect(
          find.text('Preview'),
          findsOneWidget,
          reason: 'still on the preview',
        );
        await tapText(tester, 'Restore 41 rows');
        await settle(tester);
        expect(s.real, hasLength(2));
        expect(
          s.real.first.key,
          s.real.last.key,
          reason: 'one key per restore action',
        );
        expect(idempotencyKeyPattern.hasMatch(s.real.first.key!), isTrue);
        expect(find.text('rows added'), findsOneWidget);
      },
    );

    testWidgets('a backup with nothing new offers no Restore button', (
      tester,
    ) async {
      usePhone(tester);
      final files = FakeFiles()..next = backupFile();
      final s = FakeBackupServer()
        ..report = ({required dryRun}) => {
          'dryRun': dryRun,
          'restored': false,
          'backupCreatedAt': '2026-10-20T10:00:00.000Z',
          'counts': {
            'accounts': {'inBackup': 2, 'toCreate': 0, 'existing': 2},
          },
          'warnings': <String>[],
        };
      await tester.pumpWidget(app(s, files));
      await settle(tester);
      await pickAndOpen(tester);
      await tester.enterText(
        find.byKey(const ValueKey('restore-pass')),
        goodPass,
      );
      await tester.pump();
      await tapText(tester, 'Check backup');
      await settle(tester);
      expect(find.text('Nothing new in this backup'), findsOneWidget);
      expect(find.textContaining('Restore 0'), findsNothing);
      expect(find.text('Close'), findsOneWidget);
      expect(s.real, isEmpty);
    });

    testWidgets('a restore asks the app to refresh everything it shows', (
      tester,
    ) async {
      usePhone(tester);
      final files = FakeFiles()..next = backupFile();
      final s = FakeBackupServer();
      await tester.pumpWidget(app(s, files));
      await settle(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(BackupScreen)),
      );
      final before = container.read(realtimeDispatcherProvider).rounds;
      await pickAndOpen(tester);
      await tester.enterText(
        find.byKey(const ValueKey('restore-pass')),
        goodPass,
      );
      await tester.pump();
      await tapText(tester, 'Check backup');
      await settle(tester);
      expect(
        container.read(realtimeDispatcherProvider).rounds,
        before,
        reason: 'a check refreshes nothing',
      );
      await tapText(tester, 'Restore 41 rows');
      await settle(tester);
      expect(
        container.read(realtimeDispatcherProvider).rounds,
        greaterThan(before),
      );
    });

    testWidgets('an old server gets plain words on the check', (tester) async {
      usePhone(tester);
      final files = FakeFiles()..next = backupFile();
      final s = FakeBackupServer()
        ..restoreError = (_) => const ApiException(
          code: 'NOT_FOUND_ROUTE',
          message: '',
          status: 404,
        );
      await tester.pumpWidget(app(s, files));
      await settle(tester);
      await pickAndOpen(tester);
      await tester.enterText(
        find.byKey(const ValueKey('restore-pass')),
        goodPass,
      );
      await tester.pump();
      await tapText(tester, 'Check backup');
      await settle(tester);
      expect(find.textContaining('Update the server'), findsOneWidget);
    });

    for (final (error, words) in <(ApiException, String)>[
      (
        const ApiException(
          code: 'BAD_RESPONSE',
          message: 'Payload Too Large',
          status: 413,
        ),
        'too big to restore',
      ),
      (
        const ApiException(
          code: 'RATE_LIMITED',
          message: 'busy',
          status: 429,
          reason: 'busy',
        ),
        'busy opening other backups',
      ),
      (
        const ApiException(
          code: 'INTERNAL_ERROR',
          message: 'cut',
          status: 500,
          reason: 'timeout',
        ),
        'may still be running',
      ),
      (
        const ApiException(
          code: 'BASE_CURRENCY_MISMATCH',
          message: 'x',
          status: 400,
        ),
        'same base currency',
      ),
      (
        const ApiException(
          code: 'BASE_CURRENCY_UNKNOWN',
          message: 'x',
          status: 400,
        ),
        'does not record its currency',
      ),
      (
        const ApiException(
          code: 'SOMETHING_NEW',
          message: 'raw server text',
          status: 400,
        ),
        'Something went wrong',
      ),
    ]) {
      testWidgets(
        'a check that fails with "$words" says so and the sheet stays',
        (tester) async {
          usePhone(tester);
          final files = FakeFiles()..next = backupFile();
          final s = FakeBackupServer()..restoreError = (_) => error;
          await tester.pumpWidget(app(s, files));
          await settle(tester);
          await pickAndOpen(tester);
          await tester.enterText(
            find.byKey(const ValueKey('restore-pass')),
            goodPass,
          );
          await tester.pump();
          await tapText(tester, 'Check backup');
          await settle(tester);
          expect(find.textContaining(words), findsOneWidget);
          expect(find.text('raw server text'), findsNothing);
          expect(find.byKey(const ValueKey('restore-pass')), findsOneWidget);
        },
      );
    }

    testWidgets(
      'a restore that times out says it may still be running and a retry keeps the same key',
      (tester) async {
        usePhone(tester);
        final files = FakeFiles()..next = backupFile();
        final s = FakeBackupServer();
        var failures = 1;
        s.restoreError = (c) {
          if (c.json['dryRun'] == false && failures-- > 0) {
            return const ApiException(code: 'TIMEOUT', message: '');
          }
          return null;
        };
        await tester.pumpWidget(app(s, files));
        await settle(tester);
        await pickAndOpen(tester);
        await tester.enterText(
          find.byKey(const ValueKey('restore-pass')),
          goodPass,
        );
        await tester.pump();
        await tapText(tester, 'Check backup');
        await settle(tester);
        await tapText(tester, 'Restore 41 rows');
        await settle(tester);
        expect(find.textContaining('may still be running'), findsOneWidget);
        expect(
          find.text('Preview'),
          findsOneWidget,
          reason: 'still on the preview, ready to try again',
        );
        await tapText(tester, 'Restore 41 rows');
        await settle(tester);
        expect(s.real, hasLength(2));
        expect(
          s.real.first.key,
          s.real.last.key,
          reason: 'the retry is the same restore, not a second one',
        );
        expect(find.text('rows added'), findsOneWidget);
      },
    );

    testWidgets('the preview says when a restore will set the base currency', (
      tester,
    ) async {
      usePhone(tester);
      final files = FakeFiles()..next = backupFile();
      final s = FakeBackupServer()
        ..report = ({required dryRun}) => reportDoc(
          dryRun: dryRun,
          baseCurrency: {'inBackup': 'USD', 'current': null, 'willSet': true},
        );
      await tester.pumpWidget(app(s, files));
      await settle(tester);
      await pickAndOpen(tester);
      await tester.enterText(
        find.byKey(const ValueKey('restore-pass')),
        goodPass,
      );
      await tester.pump();
      await tapText(tester, 'Check backup');
      await settle(tester);
      expect(
        find.text(
          'Your base currency will be set to USD, the one this backup was made with.',
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'no currency line when the base currency is already set, or the server does not say',
      (tester) async {
        for (final base in <Map<String, Object?>?>[
          {'inBackup': 'INR', 'current': 'INR', 'willSet': false},
          null,
        ]) {
          usePhone(tester);
          final files = FakeFiles()..next = backupFile();
          final s = FakeBackupServer()
            ..report = ({required dryRun}) =>
                reportDoc(dryRun: dryRun, baseCurrency: base);
          await tester.pumpWidget(app(s, files));
          await settle(tester);
          await pickAndOpen(tester);
          await tester.enterText(
            find.byKey(const ValueKey('restore-pass')),
            goodPass,
          );
          await tester.pump();
          await tapText(tester, 'Check backup');
          await settle(tester);
          expect(find.text('Preview'), findsOneWidget);
          expect(
            find.textContaining('base currency'),
            findsNothing,
            reason: '$base',
          );
          await tester.pumpWidget(const SizedBox());
        }
      },
    );
  });

  group('screen protection', () {
    testWidgets(
      'the native channel gets set(true) on enter and set(false) on leave',
      (tester) async {
        usePhone(tester);
        final calls = <MethodCall>[];
        const channel = MethodChannel('expense_companion/secure_window');
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          (call) async {
            calls.add(call);
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            channel,
            null,
          ),
        );
        // The real channel implementation, not the fake: only the platform side is mocked.
        await tester.pumpWidget(
          harness(
            screen: const BackupScreen(),
            brightness: Brightness.light,
            native: FakeNative(),
            extra: [
              backupApiProvider.overrideWithValue(
                BackupApi(FakeBackupServer().call),
              ),
              backupFilesProvider.overrideWithValue(FakeFiles()),
            ],
          ),
        );
        await settle(tester);
        expect(
          [for (final c in calls) (c.method, c.arguments)],
          [('set', true)],
        );
        await tester.pumpWidget(const SizedBox());
        expect(
          [for (final c in calls) (c.method, c.arguments)],
          [('set', true), ('set', false)],
        );
      },
    );

    testWidgets(
      'a window that cannot be protected right now does not break the screen',
      (tester) async {
        usePhone(tester);
        const channel = MethodChannel('expense_companion/secure_window');
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          (call) async {
            throw PlatformException(code: 'no_activity', message: 'No window');
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            channel,
            null,
          ),
        );
        await tester.pumpWidget(
          harness(
            screen: const BackupScreen(),
            brightness: Brightness.light,
            native: FakeNative(),
            extra: [
              backupApiProvider.overrideWithValue(
                BackupApi(FakeBackupServer().call),
              ),
              backupFilesProvider.overrideWithValue(FakeFiles()),
            ],
          ),
        );
        await settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('Backup and restore'), findsWidgets);
      },
    );

    testWidgets(
      'the window is kept out of screenshots while the backup screen is open',
      (tester) async {
        usePhone(tester);
        final secure = FakeSecureWindow();
        await tester.pumpWidget(
          app(FakeBackupServer(), FakeFiles(), secure: secure),
        );
        await settle(tester);
        expect(secure.log, [true]);
        await tester.pumpWidget(const SizedBox());
        expect(secure.log, [
          true,
          false,
        ], reason: 'cleared again when the screen is left');
      },
    );
  });
}

/// A Dio adapter that answers every request with the text [answer] makes, and remembers what it was asked.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.answer);
  final String Function(RequestOptions) answer;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    answer(options),
    200,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );

  @override
  void close({bool force = false}) {}
}

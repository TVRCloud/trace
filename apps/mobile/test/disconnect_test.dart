import 'dart:async';
import 'dart:io';

import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/goals_api.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/tax_api.dart';
import 'package:trace_money/core/goals.dart';
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/native/capture_native.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/core/realtime/realtime_service.dart';
import 'package:trace_money/core/realtime/sse.dart';
import 'package:trace_money/core/private_files.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/tax.dart';
import 'package:trace_money/core/txn_extras.dart';
import 'package:trace_money/core/api/api_error.dart' show ApiException;
import 'package:trace_money/features/activity/activity_screen.dart';
import 'package:trace_money/features/connect/connect_screen.dart';
import 'package:trace_money/features/home/home_screen.dart';
import 'package:trace_money/features/plan/plan_screen.dart';
import 'package:trace_money/features/settings/settings_screen.dart';
import 'package:trace_money/shared/account_reset.dart';
import 'package:trace_money/shared/widgets.dart';
import 'package:trace_money/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

class _Auth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async => (baseUrl: 'https://x.test', authorization: 'Bearer k');
}

class _CountingGoals extends GoalsNotifier {
  _CountingGoals(this.onBuild);
  final void Function() onBuild;

  @override
  Future<List<SavingsGoal>> build() {
    onBuild();
    return Future.value(const <SavingsGoal>[]);
  }
}

class _Tax extends TaxApi {
  _Tax() : super(ReviewApi(auth: _Auth()));
  var calls = 0;

  @override
  Future<TaxSummary> summary({int? fy}) async {
    calls++;
    return TaxSummary.fromJson(taxJson());
  }
}

/// A phone that writes down what happens to it, in order.
class _RecordingNative extends FakeNative {
  _RecordingNative(this.events, {this.onStep});
  final List<String> events;

  /// Called at each step, to write down what the app looks like at that moment.
  final String Function(String step)? onStep;
  var outboxReads = 0;

  /// Run once, the first time a channel is switched off.
  void Function()? toggleHook;

  /// Run at each channel switch (to see what a request would carry at that moment).
  Future<void> Function()? probe;

  /// Make the key removal fail (a broken keystore).
  bool failClear = false;

  void _note(String step) => events.add(onStep?.call(step) ?? step);

  @override
  Future<void> toggleChannel(CaptureChannel channel, bool enabled) {
    _note('toggle ${channel.name}');
    final hook = toggleHook;
    toggleHook = null;
    hook?.call();
    return Future<void>(() async {
      await probe?.call();
      await super.toggleChannel(channel, enabled);
    });
  }

  @override
  Future<void> clearCredentials() {
    _note('clearCredentials');
    if (failClear) throw StateError('keystore');
    return super.clearCredentials();
  }

  @override
  Future<void> setCredentials(String serverUrl, String apiKey) {
    _note('setCredentials');
    return super.setCredentials(serverUrl, apiKey);
  }

  @override
  Future<List<OutboxEntry>> outboxLog(int limit) {
    outboxReads++;
    return super.outboxLog(limit);
  }
}

class _RecordingHomeCache extends MemoryHomeCache {
  _RecordingHomeCache(this.onClear);
  final void Function() onClear;

  @override
  Future<void> clear() {
    onClear();
    return super.clear();
  }
}

/// A transport that never connects (only the restart call is of interest).
class _NoTransport implements RealtimeTransport {
  @override
  Stream<RealtimeEvent> events() => const Stream.empty();

  @override
  Future<({int now, List<String> changed})> changes({int? since}) async => (now: 0, changed: const <String>[]);
}

/// The live connection, writing down when it is restarted.
class _RecordingRealtime extends RealtimeService {
  _RecordingRealtime(RealtimeDispatcher dispatcher, this.onRestart)
    : super(transport: _NoTransport(), dispatcher: dispatcher, onStatus: (_) {});
  final void Function() onRestart;

  @override
  void restart() {
    onRestart();
    super.restart();
  }
}

/// image_picker with no platform: hands back the file the test made.
class _FakePicker extends ImagePickerPlatform with MockPlatformInterfaceMixin {
  _FakePicker(this.path);
  final String path;

  @override
  Future<XFile?> getImageFromSource({required ImageSource source, ImagePickerOptions options = const ImagePickerOptions()}) async =>
      XFile(path);
}

void _chmod(String mode, String path) => Process.runSync('chmod', [mode, path]);

/// Why the permission tests cannot run here, or false when they can: no chmod on Windows, and root can delete from a
/// read-only folder anyway.
Object get _noChmod {
  if (Platform.isWindows) return 'no chmod';
  final d = Directory.systemTemp.createTempSync('chmod_probe');
  try {
    File('${d.path}/f').writeAsStringSync('x');
    _chmod('555', d.path);
    try {
      File('${d.path}/f').deleteSync();
      return 'runs as root: a read-only folder does not stop it';
    } on FileSystemException {
      return false;
    }
  } finally {
    _chmod('755', d.path);
    d.deleteSync(recursive: true);
  }
}

/// Writes a file whose last change was [age] ago.
File _file(String path, {Duration age = Duration.zero, String text = 'x'}) {
  final f = File(path)
    ..createSync(recursive: true)
    ..writeAsStringSync(text);
  f.setLastModifiedSync(DateTime.now().subtract(age));
  return f;
}

const _uuid = '3f2a9c1e-5b7d-4e8a-9c1d-2b3a4c5d6e7f';

void main() {
  group('wipePrivateFiles', () {
    late Directory cache;
    const old = Duration(hours: 48);

    String p(String rest) => '${cache.path}/$rest';

    setUp(() {
      cache = Directory.systemTemp.createTempSync('disconnect_test');
      _file(p('share_plus/transactions.csv'), text: 'date,amount\n2026-10-05,-250\n');
      _file(p('exports/expenses-2026-10-05.csv'));
      _file(p('etbackup-1/backup.etbackup'), text: '{}');
      _file(p('etbackup-2/other.etbackup'), text: '{}');
      // What image_picker leaves for a receipt photo: a copy of a gallery pick in a folder named by a UUID, the
      // resized copy at the top, and a camera photo named by a UUID.
      _file(p('$_uuid/receipt.jpg'));
      _file(p('scaled_receipt.jpg'));
      _file(p('${_uuid}1234567890.jpg'));
      // Not ours: the update installer's download, another plugin's folder, loose files and folders of other shapes.
      _file(p('updates/update.apk'));
      _file(p('image_picker/photo.jpg'));
      _file(p('notes.jpg'));
      _file(p('scaled.txt'));
      _file(p('my-folder/keep.jpg'));
      _file(p('$_uuid-copy/keep.jpg'));
    });

    tearDown(() {
      for (final d in ['exports', 'share_plus']) {
        if (Directory(p(d)).existsSync()) _chmod('755', p(d));
      }
      if (cache.existsSync()) cache.deleteSync(recursive: true);
    });

    test('removes the share sheet copies, CSV exports, backup files and image_picker photo copies', () async {
      final r = await wipePrivateFiles(cache: cache);
      expect(r.ok, isTrue);
      expect(Directory(p('share_plus')).existsSync(), isFalse, reason: 'share_plus keeps every shared file');
      expect(Directory(p('exports')).existsSync(), isFalse);
      expect(Directory(p('etbackup-1')).existsSync(), isFalse);
      expect(Directory(p('etbackup-2')).existsSync(), isFalse);
      expect(Directory(p(_uuid)).existsSync(), isFalse, reason: 'a gallery pick copied by image_picker');
      expect(File(p('scaled_receipt.jpg')).existsSync(), isFalse, reason: 'the resized copy');
      expect(File(p('${_uuid}1234567890.jpg')).existsSync(), isFalse, reason: 'a camera photo');
      expect(r.removed, greaterThanOrEqualTo(7));
    });

    test('leaves everything else in the cache alone', () async {
      await wipePrivateFiles(cache: cache);
      for (final keep in ['updates/update.apk', 'image_picker/photo.jpg', 'notes.jpg', 'scaled.txt', 'my-folder/keep.jpg', '$_uuid-copy/keep.jpg']) {
        expect(File(p(keep)).existsSync(), isTrue, reason: keep);
      }
    });

    test('image_picker shapes are matched exactly', () {
      bool f(String name) => isImagePickerLeftover(File('/c/$name'));
      expect(f('scaled_a.JPG'), isTrue);
      expect(f('scaled_a.pdf'), isFalse);
      expect(f('${_uuid}0123.jpg'), isTrue);
      expect(f('$_uuid.png'), isTrue);
      expect(f('${_uuid}abc.jpg'), isFalse);
      expect(f('photo.jpg'), isFalse);
    });

    test('a UUID-named folder is image_picker\'s only when it holds that one image file', () {
      bool d(String rel) => isImagePickerLeftover(Directory(p(rel)));
      _file(p('3f2a9c1e-5b7d-4e8a-9c1d-2b3a4c5d6e01/a.jpg'));
      _file(p('3f2a9c1e-5b7d-4e8a-9c1d-2b3a4c5d6e02/a.jpg'));
      _file(p('3f2a9c1e-5b7d-4e8a-9c1d-2b3a4c5d6e02/b.jpg'));
      _file(p('3f2a9c1e-5b7d-4e8a-9c1d-2b3a4c5d6e03/notes.txt'));
      _file(p('3f2a9c1e-5b7d-4e8a-9c1d-2b3a4c5d6e04/photo.jpg'));
      _file(p('3f2a9c1e-5b7d-4e8a-9c1d-2b3a4c5d6e04/sub/x.jpg'));
      Directory(p('3f2a9c1e-5b7d-4e8a-9c1d-2b3a4c5d6e05')).createSync();
      expect(d('3f2a9c1e-5b7d-4e8a-9c1d-2b3a4c5d6e01'), isTrue, reason: 'one image file');
      expect(d('3f2a9c1e-5b7d-4e8a-9c1d-2b3a4c5d6e02'), isFalse, reason: 'two files');
      expect(d('3f2a9c1e-5b7d-4e8a-9c1d-2b3a4c5d6e03'), isFalse, reason: 'not an image');
      expect(d('3f2a9c1e-5b7d-4e8a-9c1d-2b3a4c5d6e04'), isFalse, reason: 'an image and a folder');
      expect(d('3f2a9c1e-5b7d-4e8a-9c1d-2b3a4c5d6e05'), isFalse, reason: 'empty');
      expect(d('${_uuid}x'), isFalse, reason: 'not a UUID name');
      expect(d('updates'), isFalse);
    });

    test('folders of other shapes survive a wipe, however UUID-like', () async {
      _file(p('3f2a9c1e-5b7d-4e8a-9c1d-2b3a4c5d6e02/a.jpg'));
      _file(p('3f2a9c1e-5b7d-4e8a-9c1d-2b3a4c5d6e02/b.jpg'));
      _file(p('3f2a9c1e-5b7d-4e8a-9c1d-2b3a4c5d6e03/notes.txt'));
      await wipePrivateFiles(cache: cache);
      expect(File(p('3f2a9c1e-5b7d-4e8a-9c1d-2b3a4c5d6e02/a.jpg')).existsSync(), isTrue);
      expect(File(p('3f2a9c1e-5b7d-4e8a-9c1d-2b3a4c5d6e03/notes.txt')).existsSync(), isTrue);
    });

    test('at start-up only what is a day old goes: a share in flight survives, everything goes on Disconnect', () async {
      // Rebuild with a mix of ages.
      cache.deleteSync(recursive: true);
      cache = Directory.systemTemp.createTempSync('disconnect_age');
      _file(p('share_plus/old.csv'), age: old);
      _file(p('share_plus/fresh.csv'), age: const Duration(hours: 1));
      _file(p('exports/old.csv'), age: old);
      _file(p('exports/fresh.csv'), age: const Duration(hours: 2));
      _file(p('etbackup-old/b.etbackup'), age: old);
      Process.runSync('touch', ['-t', '202401010000', p('etbackup-old')]);
      _file(p('etbackup-fresh/b.etbackup'));
      _file(p('scaled_old.jpg'), age: old);
      _file(p('scaled_fresh.jpg'), age: const Duration(minutes: 5));

      final r = await wipePrivateFiles(cache: cache, olderThan: const Duration(hours: 24));
      expect(r.ok, isTrue);
      expect(File(p('share_plus/old.csv')).existsSync(), isFalse);
      expect(File(p('share_plus/fresh.csv')).existsSync(), isTrue, reason: 'the receiving app may still be reading it');
      expect(File(p('exports/old.csv')).existsSync(), isFalse);
      expect(File(p('exports/fresh.csv')).existsSync(), isTrue);
      expect(Directory(p('etbackup-old')).existsSync(), isFalse);
      expect(Directory(p('etbackup-fresh')).existsSync(), isTrue);
      expect(File(p('scaled_old.jpg')).existsSync(), isFalse);
      expect(File(p('scaled_fresh.jpg')).existsSync(), isTrue);

      await wipePrivateFiles(cache: cache); // Disconnect: no age limit
      expect(Directory(p('share_plus')).existsSync(), isFalse);
      expect(Directory(p('exports')).existsSync(), isFalse);
      expect(Directory(p('etbackup-fresh')).existsSync(), isFalse);
      expect(File(p('scaled_fresh.jpg')).existsSync(), isFalse);
    });

    test('can run twice, and on a cache with nothing in it', () async {
      await wipePrivateFiles(cache: cache);
      await wipePrivateFiles(cache: cache);
      final empty = Directory.systemTemp.createTempSync('disconnect_empty');
      addTearDown(() => empty.deleteSync(recursive: true));
      final r = await wipePrivateFiles(cache: empty);
      expect(r.ok, isTrue);
      expect(r.removed, 0);
      expect(empty.existsSync(), isTrue);
    });

    test('with no cache folder on the platform it does nothing, says ok and does not throw', () async {
      final r = await wipePrivateFiles();
      expect(r.ok, isTrue);
      expect(r.removed, 0);
    });

    test('a file that cannot be removed is counted, not hidden', () async {
      _chmod('555', p('exports')); // its files cannot be deleted
      final r = await wipePrivateFiles(cache: cache);
      expect(r.ok, isFalse);
      expect(r.failed, greaterThan(0));
      expect(File(p('exports/expenses-2026-10-05.csv')).existsSync(), isTrue);
      expect(Directory(p('share_plus')).existsSync(), isFalse, reason: 'the rest still went');
    }, skip: _noChmod);

    test('Disconnect tries once more, and logs only how many were left (never a name or a path)', () async {
      final logged = <String>[];
      final saved = debugPrint;
      debugPrint = (String? m, {int? wrapWidth}) => logged.add(m ?? '');
      addTearDown(() => debugPrint = saved);
      _chmod('555', p('exports'));
      // Free the file during the wait before the second try.
      Future<void>.delayed(const Duration(milliseconds: 20), () => _chmod('755', p('exports')));
      final r = await wipePrivateFilesNow(cache: cache, retryAfter: const Duration(milliseconds: 150));
      expect(r.ok, isTrue, reason: 'the second try got it');
      expect(File(p('exports/expenses-2026-10-05.csv')).existsSync(), isFalse);
      expect(logged, isEmpty);

      // And when it still fails: reported, with a count and nothing else.
      _file(p('exports/again.csv'));
      _chmod('555', p('exports'));
      final r2 = await wipePrivateFilesNow(cache: cache, retryAfter: const Duration(milliseconds: 1));
      expect(r2.ok, isFalse);
      expect(logged, hasLength(1));
      expect(logged.single, contains('${r2.failed}'));
      expect(logged.single, isNot(contains(cache.path)));
      expect(logged.single, isNot(contains('again.csv')));
    }, skip: _noChmod);
  });

  group('the receipt photo copy', () {
    Uint8List jpg() => Uint8List.fromList(img.encodeJpg(img.Image(width: 16, height: 16)));

    Future<void> withPicker(String path, Future<void> Function() body) async {
      final saved = ImagePickerPlatform.instance;
      ImagePickerPlatform.instance = _FakePicker(path);
      try {
        await body();
      } finally {
        ImagePickerPlatform.instance = saved;
      }
    }

    test('inside the cache folder it is deleted as soon as the photo has been read', () async {
      final cache = Directory.systemTemp.createTempSync('picker_cache');
      addTearDown(() => cache.deleteSync(recursive: true));
      final file = File('${cache.path}/scaled_receipt.jpg')..writeAsBytesSync(jpg());
      await withPicker(file.path, () async {
        final bytes = await ImageReceiptPicker(cacheDir: () async => cache).pick(ReceiptSource.gallery);
        expect(bytes, isNotNull);
        expect(bytes, isNotEmpty);
      });
      expect(file.existsSync(), isFalse, reason: 'only the bytes in memory are kept');
    });

    test('outside the cache folder (the person\'s own photo) it is never touched', () async {
      final cache = Directory.systemTemp.createTempSync('picker_cache');
      final own = Directory.systemTemp.createTempSync('picker_own');
      addTearDown(() {
        cache.deleteSync(recursive: true);
        own.deleteSync(recursive: true);
      });
      final file = File('${own.path}/holiday.jpg')..writeAsBytesSync(jpg());
      await withPicker(file.path, () async {
        expect(await ImageReceiptPicker(cacheDir: () async => cache).pick(ReceiptSource.gallery), isNotNull);
      });
      expect(file.existsSync(), isTrue);
    });

    test('a path that only starts like the cache folder is not inside it', () async {
      final cache = Directory.systemTemp.createTempSync('picker_cache');
      final sibling = Directory('${cache.path}-other')..createSync();
      addTearDown(() {
        cache.deleteSync(recursive: true);
        sibling.deleteSync(recursive: true);
      });
      final file = File('${sibling.path}/a.jpg')..writeAsBytesSync(jpg());
      await withPicker(file.path, () async {
        expect(await ImageReceiptPicker(cacheDir: () async => cache).pick(ReceiptSource.gallery), isNotNull);
      });
      expect(file.existsSync(), isTrue);
    });

    test('with no cache folder known nothing is deleted, and the photo still comes back', () async {
      final own = Directory.systemTemp.createTempSync('picker_none');
      addTearDown(() => own.deleteSync(recursive: true));
      final file = File('${own.path}/a.jpg')..writeAsBytesSync(jpg());
      await withPicker(file.path, () async {
        expect(await ImageReceiptPicker(cacheDir: () async => null).pick(ReceiptSource.camera), isNotNull);
      });
      expect(file.existsSync(), isTrue);
    });
  });

  group('Activity feed with no key on the phone', () {
    test('the ledger is empty, with no error to flash', () async {
      final c = ProviderContainer(
        overrides: [
          transactionFetcherProvider.overrideWithValue(({required skip, required limit, type, accountId, search, category, dateFrom, dateTo}) {
            throw const ApiException(code: 'NOT_CONNECTED', message: '');
          }),
        ],
      );
      addTearDown(c.dispose);
      c.listen(activityFeedProvider, (_, _) {});
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      final s = c.read(activityFeedProvider);
      expect(s.error, isNull);
      expect(s.loading, isFalse);
      expect(s.items, isEmpty);
    });

    test('any other failure is still an error', () async {
      final c = ProviderContainer(
        overrides: [
          transactionFetcherProvider.overrideWithValue(({required skip, required limit, type, accountId, search, category, dateFrom, dateTo}) {
            throw const ApiException(code: 'INTERNAL_ERROR', message: '', status: 500);
          }),
        ],
      );
      addTearDown(c.dispose);
      c.listen(activityFeedProvider, (_, _) {});
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(c.read(activityFeedProvider).error, isNotNull);
    });
  });

  group('resetAccountData', () {
    Widget probe() => Consumer(
      builder: (context, ref, _) {
        ref.watch(reviewInboxProvider);
        ref.watch(goalsProvider);
        ref.watch(taxSummaryProvider(null));
        ref.watch(activityFeedProvider);
        ref.watch(outboxLogProvider);
        return TextButton(onPressed: () => resetAccountData(ProviderScope.containerOf(context)), child: const Text('reset'));
      },
    );

    testWidgets('everything held about the old account loads again, and what keeps state starts over', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      var inbox = 0, goals = 0, feed = 0;
      final tax = _Tax();
      final native = _RecordingNative([]);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        harness(
          screen: Scaffold(body: probe()),
          brightness: Brightness.light,
          native: native,
          defaultInbox: false,
          fetcher: ({required skip, required limit, type, accountId, search, category, dateFrom, dateTo}) {
            feed++;
            return fakeFetch(skip: skip, limit: limit);
          },
          extra: [
            prefsProvider.overrideWithValue(prefs),
            reviewInboxProvider.overrideWith((ref) async {
              inbox++;
              return ReviewInbox.fromJson(inboxJson());
            }),
            goalsProvider.overrideWith(() => _CountingGoals(() => goals++)),
            taxApiProvider.overrideWithValue(tax),
          ],
        ),
      );
      await tester.pumpAndSettle();
      final c = ProviderScope.containerOf(tester.element(find.text('reset')));
      c.read(taxOpenedProvider.notifier).open();
      c.read(searchHistoryProvider.notifier).add('swiggy');
      PaintingBinding.instance.imageCache.putIfAbsent('receipt-key', () => _NeverImage());
      expect((inbox, goals, tax.calls), (1, 1, 1));
      expect(c.read(searchHistoryProvider), ['swiggy']);
      expect(PaintingBinding.instance.imageCache.containsKey('receipt-key'), isTrue);
      final feedBefore = feed;
      final reads = native.outboxReads;
      final tick = c.read(outboxTickProvider);
      expect(c.read(activityFeedProvider).items, isNotEmpty);

      await tester.tap(find.text('reset'));
      await tester.pumpAndSettle();

      expect(inbox, 2, reason: 'reviewInboxProvider');
      expect(goals, 2, reason: 'goalsProvider');
      expect(tax.calls, 2, reason: 'taxSummaryProvider');
      expect(feed, greaterThan(feedBefore), reason: 'the Activity feed started over and loaded again');
      expect(c.read(taxOpenedProvider), isFalse, reason: 'the Tax tile is plain again for the next account');
      expect(c.read(searchHistoryProvider), isEmpty, reason: 'typed searches of the old account');
      expect(prefs.getStringList('pref.searches.v1') ?? const [], isEmpty);
      expect(c.read(outboxTickProvider), greaterThan(tick), reason: 'the capture status reads again');
      expect(native.outboxReads, greaterThan(reads), reason: 'the capture log is read again');
      expect(PaintingBinding.instance.imageCache.containsKey('receipt-key'), isFalse, reason: 'decoded receipt photos');
    });
  });

  group('Disconnect', () {
    testWidgets('ends the session before anything else, then wipes, and the order is what the phone saw', (tester) async {
      usePhone(tester, logical: const Size(400, 2400));
      final events = <String>[];
      late ProviderContainer container;
      String at(String step) => '$step (session ${container.read(sessionProvider)})';
      final native = _RecordingNative(events, onStep: at);
      native.probe = () async {
        final h = await container.read(authSourceProvider).header();
        events.add('request would carry ${h == null ? 'no key' : 'the old key'}');
      };
      var goals = 0;
      final cacheDir = Directory.systemTemp.createTempSync('disconnect_flow');
      addTearDown(() => cacheDir.deleteSync(recursive: true));
      _file('${cacheDir.path}/share_plus/transactions.csv', text: 'date,amount\n');
      _file('${cacheDir.path}/exports/expenses.csv');
      _file('${cacheDir.path}/$_uuid/receipt.jpg');
      _file('${cacheDir.path}/updates/update.apk');
      await tester.pumpWidget(
        harness(
          screen: const SettingsScreen(),
          brightness: Brightness.light,
          native: native,
          extra: [
            sessionProvider.overrideWith(() => Session(true)),
            goalsProvider.overrideWith(() => _CountingGoals(() => goals++)),
            homeCacheProvider.overrideWith((ref) => _RecordingHomeCache(() => events.add(at('home cache cleared')))),
            // The real wipe, on a folder of our own.
            privateCacheDirProvider.overrideWithValue(() async => cacheDir),
          ],
        ),
      );
      await tester.pumpAndSettle();
      container = ProviderScope.containerOf(tester.element(find.byType(SettingsScreen)));
      container.listen(goalsProvider, (_, _) {}); // somebody holds it, as the Plan tab does
      await tester.pump();
      final before = goals;
      await tester.scrollUntilVisible(find.widgetWithText(ListRow, 'Disconnect'), 300, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.widgetWithText(ListRow, 'Disconnect'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: findDialog, matching: find.text('Disconnect')));
      await tester.pumpAndSettle();
      // The wipe does real file work, which only moves on in real time.
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
        await tester.pump();
      }

      expect(events, [
        'toggle sms (session false)',
        'request would carry no key',
        'toggle notification (session false)',
        'request would carry no key',
        'clearCredentials (session false)',
        'home cache cleared (session false)',
      ], reason: 'the session ended and the key was withheld before the first await: no request carries the old key');
      expect(container.read(disconnectingProvider), isFalse, reason: 'over once the key is gone from the phone');
      expect(container.read(sessionProvider), isFalse);
      expect(goals, greaterThan(before), reason: 'the goals of the old account are dropped');
      // The real wipe ran on the folder.
      expect(Directory('${cacheDir.path}/share_plus').existsSync(), isFalse);
      expect(Directory('${cacheDir.path}/exports').existsSync(), isFalse);
      expect(Directory('${cacheDir.path}/$_uuid').existsSync(), isFalse);
      expect(File('${cacheDir.path}/updates/update.apk').existsSync(), isTrue, reason: 'not ours');
    });

    testWidgets('the rest of the Disconnect still happens when the screen is gone before it ends', (tester) async {
      usePhone(tester, logical: const Size(400, 2400));
      final events = <String>[];
      var wipes = 0;
      late ProviderContainer container;
      final native = _RecordingNative(events, onStep: (s) => '$s (session ${container.read(sessionProvider)})');
      var show = true;
      late StateSetter rebuild;
      await tester.pumpWidget(
        harness(
          screen: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return show ? const SettingsScreen() : const Scaffold(body: Text('connect'));
            },
          ),
          brightness: Brightness.light,
          native: native,
          extra: [
            sessionProvider.overrideWith(() => Session(true)),
            privateFilesWiperProvider.overrideWith((ref) => () async {
              wipes++;
              return const WipeResult();
            }),
          ],
        ),
      );
      await tester.pumpAndSettle();
      container = ProviderScope.containerOf(tester.element(find.byType(SettingsScreen)));
      await tester.scrollUntilVisible(find.widgetWithText(ListRow, 'Disconnect'), 300, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.widgetWithText(ListRow, 'Disconnect'));
      await tester.pumpAndSettle();
      // The session ends the moment Disconnect is confirmed; the router then leaves Settings. Do the same here the
      // first time the phone is asked to switch a channel off.
      native.toggleHook = () => rebuild(() => show = false);
      await tester.tap(find.descendant(of: findDialog, matching: find.text('Disconnect')));
      await tester.pumpAndSettle();
      expect(find.text('connect'), findsOneWidget);
      expect(events, contains('clearCredentials (session false)'));
      expect(wipes, 1, reason: 'finished although the screen that started it was disposed halfway');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Cancel wipes nothing', (tester) async {
      usePhone(tester, logical: const Size(400, 2400));
      var wipes = 0;
      await tester.pumpWidget(
        harness(
          screen: const SettingsScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [
            privateFilesWiperProvider.overrideWith((ref) => () async {
              wipes++;
              return const WipeResult();
            }),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.widgetWithText(ListRow, 'Disconnect'), 300, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.widgetWithText(ListRow, 'Disconnect'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: findDialog, matching: find.text('Cancel')));
      await tester.pumpAndSettle();
      expect(wipes, 0);
    });
  });

  group('Disconnect that fails', () {
    testWidgets('puts the app back as it was: connected, the key in use, and says so', (tester) async {
      usePhone(tester, logical: const Size(400, 2400));
      final events = <String>[];
      var wipes = 0;
      var goals = 0;
      final native = _RecordingNative(events)..failClear = true;
      await tester.pumpWidget(
        harness(
          screen: const SettingsScreen(),
          brightness: Brightness.light,
          native: native,
          extra: [
            sessionProvider.overrideWith(() => Session(true)),
            goalsProvider.overrideWith(() => _CountingGoals(() => goals++)),
            privateFilesWiperProvider.overrideWith((ref) => () async {
              wipes++;
              return const WipeResult();
            }),
          ],
        ),
      );
      await tester.pumpAndSettle();
      final c = ProviderScope.containerOf(tester.element(find.byType(SettingsScreen)));
      c.listen(goalsProvider, (_, _) {});
      await tester.pump();
      final before = goals;
      final apiBefore = c.read(reviewApiProvider);
      await tester.scrollUntilVisible(find.widgetWithText(ListRow, 'Disconnect'), 300, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.widgetWithText(ListRow, 'Disconnect'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: findDialog, matching: find.text('Disconnect')));
      await tester.pumpAndSettle();

      expect(c.read(sessionProvider), isTrue, reason: 'still connected: the key is still on the phone');
      expect(c.read(disconnectingProvider), isFalse);
      expect(await c.read(authSourceProvider).header(), isNotNull, reason: 'the key is in use again');
      expect(identical(c.read(reviewApiProvider), apiBefore), isFalse, reason: 'a client built on it, not on the withheld key');
      expect(native.connected, isTrue);
      expect(find.textContaining("Couldn't disconnect this phone"), findsOneWidget);
      expect(wipes, 0, reason: 'nothing of the account was wiped');
      expect(goals, before, reason: 'and nothing was reset');
    });
  });

  group('No key on the phone: screens still on their way out show nothing alarming', () {
    testWidgets('the shared error widgets stay quiet for "not connected" and speak for everything else', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      await tester.pumpWidget(
        harness(
          screen: Scaffold(
            body: Column(
              children: [
                ErrorState(message: ApiException.notConnectedMessage, onRetry: () {}),
                InlineMessage(message: ApiException.notConnectedMessage),
                ErrorState(message: 'The server had a problem. Try again.', onRetry: () {}),
              ],
            ),
          ),
          brightness: Brightness.light,
          native: FakeNative(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(ApiException.notConnectedMessage), findsNothing);
      expect(find.text('The server had a problem. Try again.'), findsOneWidget);
      expect(find.text("Couldn't load"), findsOneWidget, reason: 'only the real failure');
      expect(const ApiException(code: 'NOT_CONNECTED', message: '').userMessage, ApiException.notConnectedMessage);
      expect(const ApiException(code: 'NOT_CONNECTED', message: '').plainMessage, ApiException.notConnectedMessage);
    });

    testWidgets('Home, Activity and Plan mounted together, asking with no key, flash no error', (tester) async {
      usePhone(tester, logical: const Size(400, 2400));
      // The real API and the real providers, with a phone that has no key (what is left after Disconnect).
      final native = FakeNative(connected: false);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            captureNativeProvider.overrideWithValue(native),
            sessionProvider.overrideWith(() => Session(false)),
          ],
          retry: (_, _) => null,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: const IndexedStack(children: [HomeScreen(), ActivityScreen(), PlanScreen()]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(ApiException.notConnectedMessage), findsNothing);
      expect(find.text("Couldn't load"), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Connect with a key for another account', () {
    testWidgets('the new key is in use before anything else is awaited, then the old account is dropped', (tester) async {
      usePhone(tester, logical: const Size(400, 1200));
      final events = <String>[];
      late ProviderContainer container;
      late ReviewApi apiBefore;
      var goals = 0;
      var wipes = 0;
      String at(String step) => '$step (new client ${!identical(container.read(reviewApiProvider), apiBefore)})';
      final native = _RecordingNative(events, onStep: at);
      final gate = Completer<void>();
      await tester.pumpWidget(
        harness(
          screen: Column(
            children: [
              Consumer(
                builder: (context, ref, _) {
                  ref.watch(goalsProvider); // held by another screen, as the Plan tab does
                  return const SizedBox.shrink();
                },
              ),
              const Expanded(child: ConnectScreen()),
            ],
          ),
          brightness: Brightness.light,
          native: native,
          extra: [
            keyVerifierProvider.overrideWithValue((url, key) async => 'Amegh'),
            goalsProvider.overrideWith(() => _CountingGoals(() => goals++)),
            homeCacheProvider.overrideWith((ref) => _RecordingHomeCache(() => events.add(at('home cache cleared')))),
            realtimeServiceProvider.overrideWith(
              (ref) => _RecordingRealtime(ref.read(realtimeDispatcherProvider), () => events.add(at('restart live updates'))),
            ),
            privateFilesWiperProvider.overrideWith((ref) => () async {
              wipes++;
              events.add(at('wipe'));
              await gate.future; // the clean-up takes its time
              return const WipeResult();
            }),
          ],
        ),
      );
      await tester.pumpAndSettle();
      container = ProviderScope.containerOf(tester.element(find.byType(ConnectScreen)));
      apiBefore = container.read(reviewApiProvider);
      final before = goals;
      await tester.enterText(find.widgetWithText(TextFormField, 'Server address'), 'https://money.example.com');
      await tester.enterText(find.widgetWithText(TextFormField, 'API key'), 'etk_${'ab' * 32}');
      await tester.tap(find.widgetWithText(FilledButton, 'Connect'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      // The file clean-up is still running (held up), and the person already sees they are connected.
      expect(wipes, 1);
      expect(find.text('Connected as Amegh'), findsOneWidget, reason: 'visible before the wipe finishes');
      gate.complete();
      await tester.pumpAndSettle();
      expect(events.first, 'setCredentials (new client false)', reason: 'nothing is renewed before the key is stored');
      expect(events.skip(1).toList(), [
        'restart live updates (new client true)',
        'home cache cleared (new client true)',
        'wipe (new client true)',
      ], reason: 'the key header and the client are renewed, and the live connection restarted, before any other await');
      expect(goals, greaterThan(before), reason: 'the old account\'s goals are not shown to the new one');
      expect(wipes, 1);
    });

    testWidgets('a clean-up step that fails cannot skip the restart or leave the screen on its spinner', (tester) async {
      usePhone(tester, logical: const Size(400, 1200));
      final events = <String>[];
      await tester.pumpWidget(
        harness(
          screen: const ConnectScreen(),
          brightness: Brightness.light,
          native: FakeNative(connected: false),
          extra: [
            keyVerifierProvider.overrideWithValue((url, key) async => 'Amegh'),
            homeCacheProvider.overrideWith((ref) => _RecordingHomeCache(() => throw StateError('disk'))),
            realtimeServiceProvider.overrideWith(
              (ref) => _RecordingRealtime(ref.read(realtimeDispatcherProvider), () => events.add('restart')),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'Server address'), 'https://money.example.com');
      await tester.enterText(find.widgetWithText(TextFormField, 'API key'), 'etk_${'ab' * 32}');
      await tester.tap(find.widgetWithText(FilledButton, 'Connect'));
      await tester.pumpAndSettle();
      expect(events, ['restart'], reason: 'restarted before the step that failed');
      expect(find.text('Something went wrong. Try again.'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Connect'), findsOneWidget, reason: 'back to the form, not stuck verifying');
      expect(tester.takeException(), isNull);
    });

    testWidgets('typed searches of the old account are gone', (tester) async {
      usePhone(tester, logical: const Size(400, 1200));
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        harness(
          screen: const ConnectScreen(),
          brightness: Brightness.light,
          native: FakeNative(connected: false),
          extra: [
            prefsProvider.overrideWithValue(prefs),
            keyVerifierProvider.overrideWithValue((url, key) async => 'Amegh'),
            privateCacheDirProvider.overrideWithValue(() async => null),
          ],
        ),
      );
      await tester.pumpAndSettle();
      final c = ProviderScope.containerOf(tester.element(find.byType(ConnectScreen)));
      c.read(searchHistoryProvider.notifier).add('swiggy');
      await tester.enterText(find.widgetWithText(TextFormField, 'Server address'), 'https://money.example.com');
      await tester.enterText(find.widgetWithText(TextFormField, 'API key'), 'etk_${'ab' * 32}');
      await tester.tap(find.widgetWithText(FilledButton, 'Connect'));
      await tester.pumpAndSettle();
      expect(c.read(searchHistoryProvider), isEmpty);
    });
  });
}

/// An image the cache holds that never finishes loading (enough to be an entry).
class _NeverImage extends ImageStreamCompleter {}

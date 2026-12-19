import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/update.dart';
import 'package:trace_money/core/update_models.dart';
import 'package:trace_money/features/home/home_screen.dart';
import 'package:trace_money/features/settings/settings_screen.dart';
import 'package:trace_money/features/update/update_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

final apkBytes = utf8.encode('pretend this is an apk');
final apkSha = sha256.convert(apkBytes).toString();

AppRelease release({
  int build = 11,
  String? sha,
  int size = 25 * 1024 * 1024,
}) => AppRelease(
  version: '1.1.0',
  build: build,
  url:
      'https://github.com/TVRCloud/trace/releases/download/v1.1.0/trace-1.1.0-$build.apk',
  notes: 'Faster Home.',
  sizeBytes: size,
  sha256: sha ?? apkSha,
);

Future<SharedPreferences> prefs([Map<String, Object> v = const {}]) async {
  SharedPreferences.setMockInitialValues(v);
  return SharedPreferences.getInstance();
}

class Rig {
  Rig(this.container, this.native, this.calls, this.dir);
  final ProviderContainer container;
  final FakeUpdateNative native;
  final List<String> calls;
  final Directory dir;
  AppUpdate get update => container.read(appUpdateProvider.notifier);
  UpdateState get state => container.read(appUpdateProvider);
}

Future<Rig> rig({
  AppRelease? latest,
  Object? sourceError,
  bool connected = true,
  bool canInstall = true,
  List<int>? downloaded,
  Object? downloadError,
  Map<String, Object> prefValues = const {},
  int build = 10,
}) async {
  final dir = Directory.systemTemp.createTempSync('update_test');
  addTearDown(() => dir.deleteSync(recursive: true));
  final native = FakeUpdateNative(canInstall: canInstall)
    ..path = '${dir.path}/update.apk';
  final calls = <String>[];
  final c = ProviderContainer(
    overrides: [
      sessionProvider.overrideWith(() => Session(connected)),
      prefsProvider.overrideWithValue(await prefs(prefValues)),
      currentBuildProvider.overrideWithValue(build),
      updateNativeProvider.overrideWithValue(native),
      releaseSourceProvider.overrideWithValue(() async {
        calls.add('latest');
        if (sourceError != null) throw sourceError;
        return latest;
      }),
      downloaderProvider.overrideWithValue((
        url,
        path,
        onProgress,
        cancel,
      ) async {
        calls.add('download:$url');
        if (downloadError != null) throw downloadError;
        onProgress(0.5);
        File(path).writeAsBytesSync(downloaded ?? apkBytes);
        onProgress(1);
      }),
    ],
  );
  addTearDown(c.dispose);
  c.listen(appUpdateProvider, (_, _) {});
  return Rig(c, native, calls, dir);
}

/// Serves canned responses by URL and records every request.
class _Hops implements HttpClientAdapter {
  _Hops(this.routes);
  final Map<String, ResponseBody Function()> routes;
  final seen = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    seen.add(options.uri.toString());
    final r = routes[options.uri.toString()];
    if (r == null) throw StateError('unexpected request ${options.uri}');
    return r();
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _redirect(String to) => ResponseBody.fromBytes(
  const [],
  302,
  headers: {
    'location': [to],
  },
);
ResponseBody _file() => ResponseBody.fromBytes(
  const [1, 2, 3],
  200,
  headers: {
    'content-length': ['3'],
  },
);

void main() {
  group('download link checks', () {
    bool ok(String u) => isAllowedDownloadUri(Uri.parse(u));

    test('only https on GitHub', () {
      expect(
        ok('https://release-assets.githubusercontent.com/x?sig=1'),
        isTrue,
      );
      expect(ok('https://objects.githubusercontent.com/x'), isTrue);
      expect(ok('https://github.com/o/r/releases/download/v1/a.apk'), isTrue);
      expect(ok('https://GITHUB.com/o/r/releases/download/v1/a.apk'), isTrue);
    });

    test('everything else is refused', () {
      expect(
        ok('http://objects.githubusercontent.com/x'),
        isFalse,
        reason: 'cleartext',
      );
      expect(
        ok('https://evil.example.org/a.apk'),
        isFalse,
        reason: 'unknown host',
      );
      expect(
        ok('https://githubusercontent.com.evil.org/a'),
        isFalse,
        reason: 'look-alike suffix',
      );
      expect(ok('https://notgithub.com/a'), isFalse, reason: 'look-alike');
      expect(
        ok('https://user:pw@objects.githubusercontent.com/x'),
        isFalse,
        reason: 'credentials in link',
      );
      expect(
        ok('https://objects.githubusercontent.com:8443/x'),
        isFalse,
        reason: 'odd port',
      );
      expect(ok('https://10.0.0.5/a.apk'), isFalse, reason: 'raw IP');
      expect(
        ok('https://api.trace.example.com/dl'),
        isFalse,
        reason: 'not the API either: the link is direct',
      );
      expect(ok('file:///data/a.apk'), isFalse);
    });

    test('redirects are followed one checked hop at a time', () async {
      final dir = Directory.systemTemp.createTempSync('dl');
      addTearDown(() => dir.deleteSync(recursive: true));
      final hops = _Hops({
        'https://github.com/o/r/releases/download/v1/a.apk': () =>
            _redirect('https://objects.githubusercontent.com/a?sig=1'),
        'https://objects.githubusercontent.com/a?sig=1': _file,
      });
      final dio = Dio()..httpClientAdapter = hops;
      await downloadChecked(
        dio,
        'https://github.com/o/r/releases/download/v1/a.apk',
        '${dir.path}/u.apk',
        allowed: isAllowedDownloadUri,
        onProgress: (_) {},
      );
      expect(hops.seen, [
        'https://github.com/o/r/releases/download/v1/a.apk',
        'https://objects.githubusercontent.com/a?sig=1',
      ]);
      expect(File('${dir.path}/u.apk').readAsBytesSync(), [1, 2, 3]);
    });

    test('a redirect to cleartext or an unknown host is refused before it is requested', () async {
      final dir = Directory.systemTemp.createTempSync('dl');
      addTearDown(() => dir.deleteSync(recursive: true));
      for (final bad in [
        'http://objects.githubusercontent.com/a',
        'https://evil.example.org/a',
      ]) {
        final hops = _Hops({
          'https://github.com/o/r/releases/download/v1/a.apk': () =>
              _redirect(bad),
        });
        final dio = Dio()..httpClientAdapter = hops;
        await expectLater(
          downloadChecked(
            dio,
            'https://github.com/o/r/releases/download/v1/a.apk',
            '${dir.path}/u.apk',
            allowed: isAllowedDownloadUri,
            onProgress: (_) {},
          ),
          throwsA(isA<UnsafeDownloadException>()),
        );
        expect(hops.seen, [
          'https://github.com/o/r/releases/download/v1/a.apk',
        ], reason: 'the bad hop was never fetched');
      }
    });

    test('a redirect loop stops after a few hops', () async {
      final dir = Directory.systemTemp.createTempSync('dl');
      addTearDown(() => dir.deleteSync(recursive: true));
      final hops = _Hops({
        'https://money.example.com/dl': () =>
            _redirect('https://money.example.com/dl'),
      });
      final dio = Dio()..httpClientAdapter = hops;
      await expectLater(
        downloadChecked(
          dio,
          'https://money.example.com/dl',
          '${dir.path}/u.apk',
          allowed: (_) => true,
          onProgress: (_) {},
        ),
        throwsA(isA<UnsafeDownloadException>()),
      );
      expect(hops.seen.length, 4);
    });
  });

  test('buildOf and formatBytes', () {
    expect(buildOf('1.0.0+10'), 10);
    expect(buildOf('1.0.0'), 0);
    expect(formatBytes(25 * 1024 * 1024), '25.0 MB');
    expect(formatBytes(2048), '2 KB');
  });

  group('check', () {
    test('a newer build is offered', () async {
      final r = await rig(latest: release());
      await r.update.check();
      expect(r.state.phase, UpdatePhase.available);
      expect(r.state.release!.version, '1.1.0');
    });

    test('the same or an older build is not', () async {
      for (final b in [10, 9]) {
        final r = await rig(latest: release(build: b));
        await r.update.check();
        expect(r.state.phase, UpdatePhase.idle);
      }
    });

    test(
      'asked by the person: up to date says so, a failure says so',
      () async {
        final r = await rig(latest: release(build: 10));
        await r.update.check(force: true);
        expect(r.state.phase, UpdatePhase.upToDate);
        final bad = await rig(sourceError: Exception('offline'));
        await bad.update.check(force: true);
        expect(bad.state.phase, UpdatePhase.failed);
      },
    );

    test('the automatic check is silent when it fails', () async {
      final r = await rig(sourceError: Exception('offline'));
      await r.update.check();
      expect(r.state.phase, UpdatePhase.idle);
    });

    test('the automatic check runs at most every 12 hours; a forced one always runs', () async {
      final r = await rig(latest: release(build: 10));
      final t = DateTime(2026, 10, 16, 8);
      await r.update.check(now: t);
      await r.update.check(now: t.add(const Duration(hours: 11)));
      expect(r.calls.where((c) => c == 'latest').length, 1);
      await r.update.check(now: t.add(const Duration(hours: 13)));
      expect(r.calls.where((c) => c == 'latest').length, 2);
      await r.update.check(
        force: true,
        now: t.add(const Duration(hours: 13, minutes: 1)),
      );
      expect(r.calls.where((c) => c == 'latest').length, 3);
    });

    test('nothing is asked while the phone is not connected', () async {
      final r = await rig(latest: release(), connected: false);
      await r.update.check(force: true);
      expect(r.calls, isEmpty);
    });
  });

  group('install', () {
    test('downloads, verifies and hands the file to Android', () async {
      final r = await rig(latest: release());
      await r.update.check();
      await r.update.install();
      expect(r.calls.where((c) => c.startsWith('download')), [
        'download:${release().url}',
      ], reason: 'straight from the release link');
      expect(r.native.calls, ['prepare', 'install:${r.native.path}']);
      expect(r.state.phase, UpdatePhase.installing);
    });

    test('an update with no hash is refused: nothing downloaded or installed', () async {
      final r = await rig(
        latest: AppRelease(version: '1.1.0', build: 11, url: release().url),
      );
      await r.update.check();
      await r.update.install();
      expect(r.state.phase, UpdatePhase.failed);
      expect(r.state.message, contains("can't be verified"));
      expect(r.calls.where((c) => c.startsWith('download')), isEmpty);
      expect(r.native.calls, isEmpty);
    });

    test('a damaged download is never installed and is deleted', () async {
      final r = await rig(
        latest: release(),
        downloaded: utf8.encode('tampered'),
      );
      await r.update.check();
      await r.update.install();
      expect(r.state.phase, UpdatePhase.failed);
      expect(r.state.message, contains('damaged'));
      expect(r.native.calls.where((c) => c.startsWith('install')), isEmpty);
      expect(r.native.calls, contains('clear'));
    });

    test(
      'without install permission it asks for it first and downloads nothing',
      () async {
        final r = await rig(latest: release(), canInstall: false);
        await r.update.check();
        await r.update.install();
        expect(r.state.phase, UpdatePhase.needsPermission);
        expect(r.calls.where((c) => c.startsWith('download')), isEmpty);
        // Allowed in system Settings, then back in the app.
        r.native.canInstall = true;
        await r.update.onResume();
        expect(r.state.phase, UpdatePhase.available);
      },
    );

    test('a download failure keeps the update offered and cleans up', () async {
      final r = await rig(
        latest: release(),
        downloadError: DioException(requestOptions: RequestOptions()),
      );
      await r.update.check();
      await r.update.install();
      expect(r.state.phase, UpdatePhase.failed);
      expect(r.state.release, isNotNull);
      expect(r.native.calls, contains('clear'));
      expect(r.native.calls.where((c) => c.startsWith('install')), isEmpty);
    });

    test(
      'a failed install reported by Android is shown after returning',
      () async {
        final r = await rig(latest: release());
        await r.update.check();
        await r.update.install();
        r.native.error =
            'Android could not install this update over the current app.';
        await r.update.onResume();
        expect(r.state.phase, UpdatePhase.failed);
        expect(r.state.message, contains('could not install'));
      },
    );

    test('closing the install prompt returns to the offer', () async {
      final r = await rig(latest: release());
      await r.update.check();
      await r.update.install();
      await r.update.onResume();
      expect(r.state.phase, UpdatePhase.available);
    });
  });

  group('banner', () {
    test(
      'shows for a new build, hides after Not now, returns for a newer build',
      () async {
        final r = await rig(latest: release(build: 11));
        await r.update.check();
        expect(r.container.read(updateBannerProvider), isTrue);
        r.update.dismiss();
        expect(r.container.read(updateBannerProvider), isFalse);
        final r2 = await rig(
          latest: release(build: 12),
          prefValues: {'update.dismissedBuild.v1': 11},
        );
        await r2.update.check();
        expect(r2.container.read(updateBannerProvider), isTrue);
      },
    );
  });

  group('cleanup after an update', () {
    test('a new build removes leftovers and leaves a one-time note', () async {
      final p = await prefs({
        'update.lastRunBuild.v1': 9,
        'update.lastCheck.v1': 1,
        'update.dismissedBuild.v1': 10,
      });
      final native = FakeUpdateNative();
      await runUpdateCleanup(
        prefs: p,
        native: native,
        currentBuild: 10,
        currentVersion: '1.0.0',
      );
      expect(native.calls, ['clear']);
      expect(p.getInt('update.lastRunBuild.v1'), 10);
      expect(p.getString('update.justUpdated.v1'), '1.0.0');
      expect(p.getInt('update.lastCheck.v1'), isNull);
      expect(
        p.getInt('update.dismissedBuild.v1'),
        isNull,
        reason: 'the dismissed build is now the current one',
      );
    });

    test('the very first launch records the build without a note', () async {
      final p = await prefs();
      final native = FakeUpdateNative();
      await runUpdateCleanup(
        prefs: p,
        native: native,
        currentBuild: 10,
        currentVersion: '1.0.0',
      );
      expect(p.getString('update.justUpdated.v1'), isNull);
      expect(p.getInt('update.lastRunBuild.v1'), 10);
    });

    test('the same build does nothing', () async {
      final p = await prefs({'update.lastRunBuild.v1': 10});
      final native = FakeUpdateNative();
      await runUpdateCleanup(
        prefs: p,
        native: native,
        currentBuild: 10,
        currentVersion: '1.0.0',
      );
      expect(native.calls, isEmpty);
    });

    test('a failing platform call never stops the app opening', () async {
      final p = await prefs({'update.lastRunBuild.v1': 9});
      await runUpdateCleanup(
        prefs: p,
        native: _Throws(),
        currentBuild: 10,
        currentVersion: '1.0.0',
      );
    });
  });

  group('the sheet fits at large text in every phase', () {
    final long = AppRelease(
      version: '1.12.0',
      build: 20,
      url: 'https://github.com/TVRCloud/trace/releases/download/v1.12.0/trace-1.12.0-20.apk',
      sizeBytes: 31 * 1024 * 1024,
      notes: List.generate(
        8,
        (i) =>
            'Line ${i + 1}: a longer note about what changed in this version of the app.',
      ).join('\n'),
    );
    for (final phase in [
      UpdatePhase.available,
      UpdatePhase.downloading,
      UpdatePhase.needsPermission,
      UpdatePhase.installing,
      UpdatePhase.failed,
    ]) {
      for (final (b, scale) in variants) {
        testWidgets('${phase.name} · ${b.name} · text x$scale', (tester) async {
          usePhone(tester);
          await tester.pumpWidget(
            harness(
              screen: const Scaffold(body: SafeArea(child: UpdateSheet())),
              brightness: b,
              textScale: scale,
              extra: [
                appUpdateProvider.overrideWith(
                  () => _Fixed(
                    UpdateState(
                      phase: phase,
                      release: long,
                      progress: 0.4,
                      message: 'The download was damaged, so it was not installed. Try again.',
                    ),
                  ),
                ),
              ],
            ),
          );
          await tester.pump(const Duration(milliseconds: 400));
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('what is new in the sheet', () {
    Future<void> pump(WidgetTester tester, AppRelease r, {double scale = 1}) async {
      usePhone(tester);
      await tester.pumpWidget(
        harness(
          screen: const Scaffold(body: SafeArea(child: UpdateSheet())),
          brightness: Brightness.light,
          textScale: scale,
          extra: [
            appUpdateProvider.overrideWith(
              () => _Fixed(UpdateState(phase: UpdatePhase.available, release: r)),
            ),
          ],
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
    }

    final rich = AppRelease(
      version: '0.27.0',
      build: 27,
      url: 'https://github.com/TVRCloud/trace/releases/download/v0.27.0/trace-0.27.0-27.apk',
      notes:
          '## [0.27.0](https://github.com/TVRCloud/trace/compare/v0.26.0...v0.27.0) (2026-12-15)\n\n### Features\n\n'
          '${List.generate(40, (i) => '* **mobile:** change number $i of the release ([abc12$i](https://github.com/x/commit/abc12$i))').join('\n')}',
      headline: 'Admin console redesign',
      highlights: ['Tinted Home and Plan top cards', 'Remove Send a test'],
      moreCount: 3,
    );

    testWidgets('headline and highlights show; the full notes wait behind See all changes', (tester) async {
      await pump(tester, rich);
      expect(find.text('Admin console redesign'), findsOneWidget);
      expect(find.text('Tinted Home and Plan top cards'), findsOneWidget);
      expect(find.text('and 3 more changes'), findsOneWidget);
      expect(find.textContaining('hange number 0'), findsNothing);
      await tester.tap(find.text('See all changes'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.textContaining('hange number 39'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('Change number 39'), findsOneWidget);
      expect(find.textContaining('](https://'), findsNothing);
      expect(find.textContaining('compare/'), findsNothing);
      expect(find.text('Hide all changes'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('highlights fit at 200% text', (tester) async {
      await pump(tester, rich, scale: 2);
      await tester.ensureVisible(find.text('See all changes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('See all changes'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('no highlights: the notes show capped, with Show more', (tester) async {
      final plain = AppRelease(
        version: '0.1.0',
        build: 1,
        url: rich.url,
        notes: List.generate(30, (i) => 'Old note line $i').join('\n'),
      );
      await pump(tester, plain);
      expect(find.text("What's new"), findsOneWidget);
      expect(find.text('Old note line 0'), findsOneWidget);
      expect(find.text('Old note line 29'), findsNothing);
      await tester.ensureVisible(find.text('Show more'));
      await tester.tap(find.text('Show more'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Old note line 29'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('Old note line 29'), findsOneWidget);
      expect(find.text('Show less'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  test('a release reads headline, highlights and moreCount, with older servers giving empty ones', () {
    final r = AppRelease.fromJson({
      'version': '0.27.0',
      'build': 27,
      'notes': 'body',
      'headline': ' Big one ',
      'highlights': ['A', '', 7, 'B'],
      'moreCount': 4,
      'url': 'https://github.com/x',
      'size': 10,
      'sha256': null,
      'publishedAt': '2026-12-13',
    });
    expect(r.headline, 'Big one');
    expect(r.highlights, ['A', 'B']);
    expect(r.moreCount, 4);
    final old = AppRelease.fromJson({'version': '0.1.0', 'build': 1, 'notes': 'x'});
    expect(old.headline, '');
    expect(old.highlights, isEmpty);
    expect(old.moreCount, 0);
  });

  group('screens', () {
    Future<ProviderContainer> open(
      WidgetTester tester,
      Widget screen, {
      AppRelease? latest,
    }) async {
      usePhone(tester, logical: const Size(400, 2000));
      final dir = Directory.systemTemp.createTempSync('update_ui');
      addTearDown(() => dir.deleteSync(recursive: true));
      final native = FakeUpdateNative()..path = '${dir.path}/update.apk';
      await tester.pumpWidget(
        harness(
          screen: screen,
          brightness: Brightness.light,
          defaultUpdate: false,
          extra: [
            sessionProvider.overrideWith(() => Session(true)),
            currentBuildProvider.overrideWithValue(10),
            releaseSourceProvider.overrideWithValue(() async => latest),
            updateNativeProvider.overrideWithValue(native),
            downloaderProvider.overrideWithValue(
              (u, path, onProgress, c) async =>
                  File(path).writeAsBytesSync(apkBytes),
            ),
            fileHasherProvider.overrideWithValue((_) async => apkSha),
          ],
        ),
      );
      await tester.pumpAndSettle();
      return ProviderScope.containerOf(
        tester.element(find.byType(Scaffold).first),
      );
    }

    testWidgets('Home shows the banner, and the sheet runs the whole flow', (
      tester,
    ) async {
      final c = await open(tester, const HomeScreen(), latest: release());
      expect(find.text('Update available'), findsNothing);
      await c.read(appUpdateProvider.notifier).check();
      await tester.pumpAndSettle();
      expect(find.text('Update available'), findsOneWidget);
      expect(find.text('Version 1.1.0 · 25.0 MB'), findsOneWidget);
      await tester.tap(find.text('Update available'));
      await tester.pumpAndSettle();
      expect(find.text("What's new"), findsOneWidget);
      expect(find.text('Faster Home.'), findsOneWidget);
      await tester.tap(find.text('Download and install'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Waiting for Android to confirm'),
        findsOneWidget,
      );
    });

    testWidgets('Not now hides the banner', (tester) async {
      final c = await open(tester, const HomeScreen(), latest: release());
      await c.read(appUpdateProvider.notifier).check();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Update available'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(find.text('Update available'), findsNothing);
    });

    testWidgets('Not now on the permission step dismisses the offer like the available step does', (tester) async {
      usePhone(tester);
      final fixed = _Fixed(UpdateState(phase: UpdatePhase.needsPermission, release: release()));
      await tester.pumpWidget(
        harness(
          screen: const Scaffold(body: SafeArea(child: UpdateSheet())),
          brightness: Brightness.light,
          extra: [appUpdateProvider.overrideWith(() => fixed)],
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Not now'));
      await tester.pump();
      expect(fixed.dismissed, 1);
    });

    testWidgets('Settings: Check for updates says up to date', (tester) async {
      await open(tester, const SettingsScreen(), latest: release(build: 10));
      await tester.scrollUntilVisible(
        find.text('Check for updates'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      // The row sits at the very bottom now that Settings has more sections: lift it clear of the floating tab bar.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Check for updates'));
      await tester.pumpAndSettle();
      expect(find.text("You're up to date"), findsOneWidget);
    });

    testWidgets('Settings: an available update is flagged in the row', (
      tester,
    ) async {
      final c = await open(tester, const SettingsScreen(), latest: release());
      await c.read(appUpdateProvider.notifier).check();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Update available'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Version 1.1.0'), findsOneWidget);
    });
  });
}

class _Fixed extends AppUpdate {
  _Fixed(this.initial);
  final UpdateState initial;
  int dismissed = 0;

  @override
  void dismiss() => dismissed++;

  @override
  UpdateState build() => initial;
}

class _Throws extends FakeUpdateNative {
  @override
  Future<int> clearUpdateFiles() async => throw Exception('boom');
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/shared/async_view.dart';
import 'package:trace_money/shared/offline_banner.dart';
import 'package:trace_money/shared/reserved_slot.dart';
import 'package:trace_money/shared/skeleton.dart';
import 'package:trace_money/core/offline/connectivity.dart';
import 'package:trace_money/theme/app_theme.dart';

import 'helpers/no_shift.dart';

/// The shared loading pieces keep a screen steady, and the helper catches a screen that does not.

class _Gate {
  final first = Completer<String>();
  final second = Completer<String>();
}

const _footer = Key('footer');

/// A header, a region fed by one provider, a section fed by a second one, and a footer that must stay put.
Widget _demo(_Gate g, {required bool reserve}) {
  final a = FutureProvider<String>((ref) => g.first.future);
  final b = FutureProvider<String>((ref) => g.second.future);
  return ProviderScope(
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      home: Scaffold(
        body: SingleChildScrollView(
          child: Consumer(
            builder: (context, ref, _) {
              final second = ref.watch(b).value;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 40, child: Text('Header')),
                  AsyncView<String>(
                    value: ref.watch(a),
                    onRetry: () {},
                    loading: const SkeletonRegion(child: SkeletonBox(height: 80)),
                    data: (s) => SizedBox(height: 80, child: Text(s)),
                  ),
                  if (reserve)
                    ReservedSlot(
                      placeholder: const SizedBox(height: 60),
                      child: second == null ? null : SizedBox(height: 60, child: Text(second)),
                    )
                  else if (second != null)
                    SizedBox(height: 60, child: Text(second)),
                  const SizedBox(key: _footer, height: 20),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('AsyncView plus ReservedSlot keep the footer still at ${scale}x text', (t) async {
      final g = _Gate();
      await expectNoShift(
        t,
        build: () => _demo(g, reserve: true),
        keys: const [_footer],
        textScale: scale,
        resolve: () async {
          g.first.complete('one');
          await t.pump();
          // The second provider answers later, one at a time.
          await t.pump(const Duration(milliseconds: 200));
          g.second.complete('two');
        },
      );
    });
  }

  testWidgets('the slow-connection line never moves the skeleton (0 ms, 350 ms, 5.5 s)', (t) async {
    final never = Completer<String>();
    final p = FutureProvider<String>((ref) => never.future);
    const skeleton = Key('skeleton');
    await t.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Consumer(
                builder: (context, ref, _) => Column(
                  children: [
                    const SizedBox(height: 40),
                    AsyncView<String>(
                      value: ref.watch(p),
                      onRetry: () {},
                      loading: const SkeletonRegion(child: SkeletonBox(key: skeleton, height: 80)),
                      data: (s) => Text(s),
                    ),
                    const SizedBox(key: _footer, height: 20),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final probe = ShiftProbe(t, const [skeleton, _footer])..record('0 ms');
    await t.pump(const Duration(milliseconds: 350));
    probe.record('350 ms');
    await t.pump(const Duration(seconds: 5, milliseconds: 150));
    expect(find.byKey(const Key('asyncViewSlow')), findsOneWidget);
    probe.record('5.5 s');
    probe.expectStable();
  });

  testWidgets('the helper fails on a section that is nothing until its data arrives', (t) async {
    final g = _Gate();
    TestFailure? failure;
    try {
      await expectNoShift(
        t,
        build: () => _demo(g, reserve: false),
        keys: const [_footer],
        resolve: () async {
          g.first.complete('one');
          await t.pump();
          g.second.complete('two');
        },
      );
    } on TestFailure catch (e) {
      failure = e;
    }
    expect(failure, isNotNull, reason: 'the shrink-to-nothing pattern must be reported');
    expect(failure!.message, contains('moved from y='));
  });

  test('shiftProblems reports a move, a missing widget and nothing for a steady one', () {
    const k = Key('k');
    expect(shiftProblems({k: [('a', 100.0), ('b', 100.3)]}), isEmpty);
    expect(shiftProblems({k: [('a', 100.0), ('b', 101.0)]}), hasLength(1));
    expect(shiftProblems({k: [('a', null), ('b', 100.0)]}), hasLength(1));
  });

  group('OfflineBanner start-up', () {
    Widget app(ProviderContainer c) => UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(body: Column(children: [OfflineBanner(onFix: (_) {}), const Text('page')])),
      ),
    );

    testWidgets('a first failed request does not push the page during the grace, a later change does', (t) async {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      await t.pumpWidget(app(c));
      final top = t.getTopLeft(find.text('page')).dy;
      c.read(connectivityProvider.notifier).failed();
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const Key('offlineBanner')), findsNothing);
      expect(t.getTopLeft(find.text('page')).dy, top);
      // Start-up over and still offline: it is a real state now.
      await t.pump(bannerStartupGrace);
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const Key('offlineBanner')), findsOneWidget);
      expect(t.getTopLeft(find.text('page')).dy, greaterThan(top));
      // Back online pushes and releases too.
      c.read(connectivityProvider.notifier).reached();
      await t.pump();
      expect(find.byKey(const Key('backOnline')), findsOneWidget);
      await t.pump(const Duration(seconds: 4));
      await t.pump(const Duration(seconds: 1));
      expect(t.getTopLeft(find.text('page')).dy, top);
    });

    testWidgets('going offline after start-up shows at once', (t) async {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      await t.pumpWidget(app(c));
      await t.pump(bannerStartupGrace + const Duration(milliseconds: 10));
      c.read(connectivityProvider.notifier).failed();
      await t.pump();
      expect(find.byKey(const Key('offlineBanner')), findsOneWidget);
    });
  });
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/recurring_api.dart' show RecurringSeries;
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/recurring.dart';
import 'package:trace_money/features/activity/activity_screen.dart';
import 'package:trace_money/features/activity/activity_widgets.dart';
import 'package:trace_money/features/home/home_screen.dart';
import 'package:trace_money/features/home/needs_you.dart';
import 'package:trace_money/shared/async_view.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';
import 'helpers/no_shift.dart';

/// Home and Transactions load without the page moving (`docs/guidelines/states.md`, section 2).

class _GatedHome extends HomeNotifier {
  _GatedHome(this.gate);
  final Future<HomeData> gate;

  @override
  Future<HomeData> build() => gate;
}

/// A cached start: the data is there at the first frame, the refresh answers later.
class _CachedHome extends HomeNotifier {
  @override
  FutureOr<HomeData> build() => HomeData.fromJson(homeJson());
}

/// A person whose Needs you showed [kinds] last time (remembered on the phone, so the slot under the hero holds that
/// room while its inputs load).
class _NeedsRows extends NeedsYouRows {
  _NeedsRows(this.kinds);
  final List<NeedKind> kinds;

  @override
  List<NeedKind> build() => kinds;
}

// The status line is the foot: it moves with the content above it by design, so it is not a key here.
const _homeKeys = [Key('homeHero'), homeAccountsKey, Key('homeLatest')];

Widget _home(double scale, {List<Override> extra = const [], List<NeedKind> needs = const [NeedKind.review, NeedKind.setup]}) => harness(
  screen: const HomeScreen(),
  brightness: Brightness.light,
  textScale: scale,
  native: FakeNative(),
  extra: [needsYouRowsProvider.overrideWith(() => _NeedsRows(needs)), loadedSettings(), ...extra],
);

ProviderContainer _container(WidgetTester t, Type screen) => ProviderScope.containerOf(t.element(find.byType(screen)));

void main() {
  for (final scale in [1.0, 2.0]) {
    group('Home at ${scale}x text', () {
      testWidgets('cold start: hero, strip and Latest keep their place from the first frame to the data', (t) async {
        usePhone(t, logical: const Size(360, 2800));
        final home = Completer<HomeData>();
        final bills = Completer<List<RecurringSeries>>();
        try {
          await expectNoShift(
            t,
            build: () => _home(scale, 
              extra: [
                homeProvider.overrideWith(() => _GatedHome(home.future)),
                recurringProvider.overrideWith((ref) => bills.future),
              ],
            ),
            keys: _homeKeys,
            resolve: () async {
              home.complete(HomeData.fromJson(homeJson()));
              await t.pump();
              _container(t, HomeScreen).read(homeUpdatedProvider.notifier).set(DateTime.now());
              await t.pump();
              // Needs you is fed by a second provider and sits under Latest: it must push nothing.
              bills.complete(<RecurringSeries>[]);
            },
            textScale: scale,
          );
        } finally {
          if (!home.isCompleted) home.complete(HomeData.fromJson(homeJson()));
        }
      });

      testWidgets('cached start: the Updated line at the foot moves nothing above it', (t) async {
        usePhone(t, logical: const Size(360, 2800));
        await expectNoShift(
          t,
          build: () => _home(scale, extra: [homeProvider.overrideWith(_CachedHome.new)]),
          keys: _homeKeys,
          resolve: () async {
            // The background refresh lands: "Updated just now" appears, then a later failure swaps the text.
            _container(t, HomeScreen).read(homeUpdatedProvider.notifier).set(DateTime.now());
            await t.pump();
          },
          textScale: scale,
        );
      });

      testWidgets('refresh: the Updated line fills the foot and nothing above moves', (t) async {
        usePhone(t, logical: const Size(360, 2800));
        await expectNoShift(
          t,
          build: () => _home(scale, extra: [homeProvider.overrideWith(_CachedHome.new)]),
          keys: _homeKeys,
          resolve: () async {
            final c = _container(t, HomeScreen);
            c.read(homeUpdatedProvider.notifier).set(DateTime.now());
            await t.pump();
            // The foot keeps the height of its tallest normal state, so this step moves nothing; a stale text that
            // needs more lines (200% text) only grows the foot below the content (`test/load_fixes_test.dart`).
            expect(c.read(homeStaleProvider), isFalse);
          },
          textScale: scale,
        );
      });
    });
  }

  test('the old rows stay while a filter change loads (state)', () async {
    final first = Completer<TransactionPage>();
    final second = Completer<TransactionPage>();
    var calls = 0;
    final c = ProviderContainer(
      overrides: [
        transactionFetcherProvider.overrideWithValue(({
          cursor,
          required limit,
          type,
          accountId,
          search,
          categoryId,
          dateFrom,
          dateTo,
        }) => (calls++ == 0 ? first : second).future),
      ],
    );
    addTearDown(c.dispose);
    c.read(activityFeedProvider);
    await Future<void>.delayed(Duration.zero);
    first.complete(TransactionPage.fromJson({'items': ledgerJson().take(3).toList(), 'nextCursor': null}));
    await Future<void>.delayed(Duration.zero);
    expect(c.read(activityFeedProvider).items, hasLength(3));
    final pending = c.read(activityFeedProvider.notifier).setFilter(const ActivityFilter(accountId: 'acc1'));
    final during = c.read(activityFeedProvider);
    expect(during.items, hasLength(3));
    expect(during.switching, isTrue);
    expect(during.loading, isTrue);
    second.complete(TransactionPage.fromJson({'items': ledgerJson().take(1).toList(), 'nextCursor': null}));
    await pending;
    final after = c.read(activityFeedProvider);
    expect(after.items, hasLength(1));
    expect(after.switching, isFalse);
  });

  for (final scale in [1.0, 2.0]) {
    group('Transactions at ${scale}x text', () {
      Widget screen(Completer<TransactionPage> page, {Completer<TransactionPage>? next}) {
        var calls = 0;
        return harness(
          screen: const ActivityScreen(),
          brightness: Brightness.light,
          textScale: scale,
          native: FakeNative(),
          // Home has answered by the time Transactions is opened, so the review card is there from the first frame.
          extra: [homeProvider.overrideWith(_CachedHome.new)],
          fetcher: ({cursor, required limit, type, accountId, search, categoryId, dateFrom, dateTo}) =>
              (calls++ == 0 || next == null ? page : next).future,
        );
      }

      TransactionPage rows(int n) => TransactionPage.fromJson({'items': ledgerJson().take(n).toList(), 'nextCursor': null});

      testWidgets('first load: the header and the first day keep their place', (t) async {
        usePhone(t, logical: const Size(360, 1600));
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        final page = Completer<TransactionPage>();
        await t.pumpWidget(screen(page));
        const keys = [Key('filtersButton'), activityFirstDayKey];
        final probe = ShiftProbe(t, keys)..record('first frame');
        await t.pump(const Duration(milliseconds: 350));
        probe.record('350 ms (skeleton shown)');
        page.complete(rows(6));
        // The rows lift in over 320 ms (Entrance, a transform, not layout): the check is where the day sits once it has.
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        probe.record('settled');
        probe.expectStable();
      });

      testWidgets('a filter change keeps the old rows, dimmed and not tappable, with no jump', (t) async {
        usePhone(t, logical: const Size(360, 1600));
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        final first = Completer<TransactionPage>();
        final second = Completer<TransactionPage>();
        await t.pumpWidget(screen(first, next: second));
        first.complete(rows(6));
        await t.pump();
        await t.pump(const Duration(seconds: 2));
        const keys = [Key('filtersButton'), activityFirstDayKey];
        final probe = ShiftProbe(t, keys)..record('loaded');
        final c = _container(t, ActivityScreen);
        unawaited(c.read(activityFeedProvider.notifier).setFilter(const ActivityFilter(accountId: 'acc1')));
        await t.pump();
        await t.pump(const Duration(milliseconds: 350));
        probe.record('new filter loading');
        final dimmed = t.widgetList<DimWhile>(find.byType(DimWhile));
        expect(dimmed, isNotEmpty);
        expect(dimmed.every((d) => d.dim), isTrue);
        expect(find.byType(ActivityRowsSkeleton), findsNothing);
        expect(
          t.widgetList<Opacity>(find.descendant(of: find.byType(DimWhile), matching: find.byType(Opacity))).first.opacity,
          AsyncView.dimmedOpacity,
        );
        second.complete(rows(2));
        await t.pump();
        await t.pump(const Duration(seconds: 2));
        probe.record('new rows');
        probe.expectStable();
        expect(t.widgetList<DimWhile>(find.byType(DimWhile)).every((d) => !d.dim), isTrue);
      });
    });
  }
}

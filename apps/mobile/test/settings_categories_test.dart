import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/categories_api.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/plan_api.dart' show Bucket;
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/settings_api.dart';
import 'package:trace_money/core/categories.dart';
import 'package:trace_money/core/category_style.dart';
import 'package:trace_money/core/currencies.dart';
import 'package:trace_money/core/money.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/settings/categories_screen.dart';
import 'package:trace_money/features/settings/preference_rows.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:trace_money/shared/widgets/rows.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.handler);
  final ({int status, Object? body}) Function(RequestOptions) handler;
  final seen = <({RequestOptions options, Object? body})>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    Object? body;
    if (requestStream != null) {
      final bytes = await requestStream.expand((b) => b).toList();
      body = bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));
    }
    seen.add((options: options, body: body));
    final r = handler(options);
    return ResponseBody.fromString(
      jsonEncode(r.body),
      r.status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

ReviewApi _review(_Adapter a) => ReviewApi(
  auth: FixedAuth('https://trace.example.com', 'session=abc'),
  dio: Dio()..httpClientAdapter = a,
);

const _settings = {
  'baseCurrency': 'INR',
  'timezone': 'Asia/Kolkata',
  'weekStartsOn': 1,
  'currencyLocked': false,
};

class _FakeCategories extends CategoriesApi {
  _FakeCategories(this.items)
    : super(ReviewApi(auth: FixedAuth('https://x', 'c')));
  List<Category> items;
  final calls = <String>[];
  Object? lastBody;

  Bucket? lastBucket;

  @override
  Future<List<Category>> list() async => items;

  @override
  Future<Category> create({
    required String kind,
    required String name,
    String icon = 'tag',
    String color = 'graphite',
    Bucket? bucket,
    String? id,
  }) async {
    calls.add('create:$kind:$name:$icon:$color');
    lastBucket = bucket;
    lastBody = id;
    final made = Category(
      id: 'new',
      kind: kind,
      name: name,
      icon: icon,
      color: color,
    );
    items = [...items, made];
    return made;
  }

  @override
  Future<Category> update(String id, Map<String, Object?> changes, {int? baseUpdatedAt}) async {
    calls.add(
      'update:$id:${changes.entries.map((e) => '${e.key}=${e.value}').join(',')}',
    );
    return items.firstWhere((c) => c.id == id);
  }
}

class _Rows extends ConsumerWidget {
  const _Rows();
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: ListView(
      children: [
        ...preferenceRows(context, ref),
        if (ref.watch(settingsProvider).value case final s?) ...[
          spendLimitRow(
            context,
            ref,
            icon: Icons.today_rounded,
            title: 'Daily limit',
            hint: 'What you aim to spend in a day',
            key: 'dailyLimit',
            current: s.dailyLimit,
            done: 'Daily limit',
          ),
          spendLimitRow(
            context,
            ref,
            icon: Icons.date_range_rounded,
            title: 'Weekly limit',
            hint: 'What you aim to spend in a week',
            key: 'weeklyLimit',
            current: s.weeklyLimit,
            done: 'Weekly limit',
          ),
        ],
      ],
    ),
  );
}

void main() {
  group('categories', () {
    test('list reads {categories}', () async {
      final a = _Adapter((o) => (status: 200, body: categoriesJson()));
      final all = await CategoriesApi(_review(a)).list();
      expect(a.seen.single.options.uri.path, '/api/categories');
      expect(all.map((c) => c.name), ['Food', 'Groceries', 'Rent', 'Salary']);
    });

    test('create sends an app-made id, kind, name, icon and colour; update only what changed', () async {
      final a = _Adapter(
        (o) => (
          status: 201,
          body: (categoriesJson()['categories'] as List).first as Object,
        ),
      );
      final api = CategoriesApi(_review(a));
      await api.create(
        kind: 'expense',
        name: ' Pets ',
        icon: 'paw',
        color: 'teal',
        id: '0195f3a0-0000-7000-8000-000000000000',
      );
      expect(a.seen.last.options.method, 'POST');
      expect(a.seen.last.body, {
        'id': '0195f3a0-0000-7000-8000-000000000000',
        'kind': 'expense',
        'name': 'Pets',
        'icon': 'paw',
        'color': 'teal',
      });
      await api.update('cat-food', {'archived': true});
      expect(a.seen.last.options.method, 'PATCH');
      expect(a.seen.last.options.uri.path, '/api/categories/cat-food');
      expect(a.seen.last.body, {'archived': true});
    });

    test('pickable keeps live categories of a kind in order; byId resolves archived ones too', () {
      const all = [
        Category(id: 'b', kind: 'expense', name: 'B', sortOrder: 1),
        Category(id: 'a', kind: 'expense', name: 'A', sortOrder: 0),
        Category(id: 'x', kind: 'expense', name: 'X', archivedAt: 5),
        Category(id: 'i', kind: 'income', name: 'I'),
      ];
      expect(pickableCategories(all, 'expense').map((c) => c.id), ['a', 'b']);
      expect(pickableCategories(all, 'income').map((c) => c.id), ['i']);
      expect(categoryById(all, 'x')!.isArchived, isTrue);
      expect(categoryById(all, null), isNull);
    });

    test('icon and colour keys draw as glyphs and row colours; unknown ones fall back', () {
      expect(categoryIconOf('utensils'), LucideIcons.utensilsCrossed);
      expect(categoryIconOf('nope'), LucideIcons.tag);
      expect(rowColorOf('green'), isNot(rowColorOf('red')));
      expect(categoryStyleOf(null).icon, LucideIcons.receiptText);
      expect(
        categoryStyleOf(
          const Category(
            id: 'c',
            kind: 'expense',
            name: 'Fuel',
            icon: 'fuel',
            color: 'blue',
          ),
        ).icon,
        LucideIcons.fuel,
      );
    });
  });

  group('settings', () {
    test('get and patch use /api/settings', () async {
      final a = _Adapter(
        (o) => (status: 200, body: {..._settings, 'baseCurrency': 'USD'}),
      );
      final api = SettingsApi(_review(a));
      final s = await api.get();
      expect(a.seen.last.options.uri.path, '/api/settings');
      expect(s.baseCurrency, 'USD');
      await api.update({'weekStartsOn': 0});
      expect(a.seen.last.options.method, 'PATCH');
      expect(a.seen.last.body, {'weekStartsOn': 0});
    });

    test('a refused currency change is a 409 ApiException', () async {
      final a = _Adapter(
        (o) => (
          status: 409,
          body: {
            'code': 'CONFLICT',
            'message': 'Your currency is fixed once you have money in the app.',
          },
        ),
      );
      await expectLater(
        SettingsApi(_review(a)).update({'baseCurrency': 'USD'}),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 409)),
      );
      expect(
        isCurrencyLocked(
          const ApiException(code: 'CONFLICT', message: '', status: 409),
        ),
        isTrue,
      );
    });

    test('the loaded base currency makes the whole app count in it', () async {
      addTearDown(() => useBaseCurrency('INR'));
      final a = _Adapter(
        (o) => (status: 200, body: {..._settings, 'baseCurrency': 'USD'}),
      );
      final c = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(() => Session(true)),
          reviewApiProvider.overrideWithValue(_review(a)),
        ],
      );
      addTearDown(c.dispose);
      final s = await c.read(settingsProvider.future);
      expect(s!.baseCurrency, 'USD');
      expect(baseCurrencyCode, 'USD');
      expect(formatPaise(125050), r'$1,250.50');
      expect(c.read(baseCurrencyProvider), 'USD');
    });

    test('signed out nothing is asked', () async {
      final a = _Adapter((o) => (status: 200, body: _settings));
      final c = ProviderContainer(
        overrides: [reviewApiProvider.overrideWithValue(_review(a))],
      );
      addTearDown(c.dispose);
      expect(await c.read(settingsProvider.future), isNull);
      expect(a.seen, isEmpty);
    });

    Future<_Adapter> pumpRows(
      WidgetTester tester, {
      bool locked = false,
    }) async {
      usePhone(tester, logical: const Size(400, 1200));
      final a = _Adapter((o) {
        if (o.method == 'PATCH') {
          return (
            status: 200,
            body: {
              ..._settings,
              ...?(o.data is Map
                  ? Map<String, Object?>.from(o.data as Map)
                  : jsonDecode(o.data is String ? o.data as String : '{}')
                        as Map<String, Object?>?),
              'currencyLocked': locked,
            },
          );
        }
        return (status: 200, body: {..._settings, 'currencyLocked': locked});
      });
      await tester.pumpWidget(
        harness(
          screen: const _Rows(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [
            sessionProvider.overrideWith(() => Session(true)),
            reviewApiProvider.overrideWithValue(_review(a)),
          ],
        ),
      );
      await tester.pumpAndSettle();
      return a;
    }

    testWidgets('the rows show currency, time zone and week start from Trace', (
      tester,
    ) async {
      await pumpRows(tester);
      expect(find.text('Currency'), findsOneWidget);
      expect(find.text('INR'), findsOneWidget);
      expect(find.text('Kolkata (Asia)'), findsOneWidget);
      expect(find.text('Monday'), findsOneWidget);
    });

    testWidgets('week start is picked from a sheet and saved with PATCH', (
      tester,
    ) async {
      final a = await pumpRows(tester);
      await tester.tap(find.text('Week starts on'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sunday'));
      await tester.pumpAndSettle();
      final patch = a.seen.where((r) => r.options.method == 'PATCH').single;
      expect(patch.options.uri.path, '/api/settings');
      expect(patch.body, {'weekStartsOn': 0});
      expect(find.text('Week starts on Sunday'), findsOneWidget);
    });

    testWidgets('daily limit shows Not set, saves an amount and clears with an empty field', (tester) async {
      final a = await pumpRows(tester);
      expect(find.text('Daily limit'), findsOneWidget);
      expect(find.text('Not set'), findsNWidgets(2));
      await tester.tap(find.text('Daily limit'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('limit-amount')), '1,250');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final patch = a.seen.where((r) => r.options.method == 'PATCH').single;
      expect(patch.body, {'dailyLimit': 125000});

      await tester.tap(find.text('Daily limit'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('limit-amount')), '');
      await tester.pump();
      await tester.tap(find.text('Remove limit'));
      await tester.pumpAndSettle();
      final patches = a.seen.where((r) => r.options.method == 'PATCH').toList();
      expect(patches.last.body, {'dailyLimit': null});
    });

    testWidgets('a limit of zero cannot be saved', (tester) async {
      final a = await pumpRows(tester);
      await tester.tap(find.text('Weekly limit'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('limit-amount')), '0');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(a.seen.where((r) => r.options.method == 'PATCH'), isEmpty);
    });

    testWidgets('a locked currency is not tappable and says why', (
      tester,
    ) async {
      final a = await pumpRows(tester, locked: true);
      expect(find.text('Fixed once you have money in the app'), findsOneWidget);
      await tester.tap(find.text('Currency'));
      await tester.pumpAndSettle();
      expect(a.seen.where((r) => r.options.method == 'PATCH'), isEmpty);
    });

    testWidgets('an unlocked currency can be changed', (tester) async {
      final a = await pumpRows(tester);
      await tester.tap(find.text('Currency'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('USD'));
      await tester.pumpAndSettle();
      expect(a.seen.where((r) => r.options.method == 'PATCH').single.body, {
        'baseCurrency': 'USD',
      });
      addTearDown(() => useBaseCurrency('INR'));
    });

    test('week starts and time zone labels', () {
      expect(weekStarts.map((w) => w.value), [1, 0, 6]);
      expect(timeZoneLabel('Asia/Kolkata'), 'Kolkata (Asia)');
      expect(timeZoneLabel('America/New_York'), 'New York (America)');
      expect(timeZoneLabel('UTC'), 'UTC');
      expect(currencyNames.keys, [
        'INR',
        'USD',
        'EUR',
        'GBP',
        'JPY',
        'CAD',
        'AUD',
      ]);
    });
  });

  group('Categories screen', () {
    Future<_FakeCategories> open(
      WidgetTester tester, {
      Brightness b = Brightness.light,
      double scale = 1,
      double width = 400,
    }) async {
      usePhone(tester, logical: Size(width, 1400));
      final fake = _FakeCategories([
        ...categoriesFixture,
        const Category(
          id: 'old',
          kind: 'expense',
          name: 'Old one',
          archivedAt: 5,
        ),
      ]);
      await tester.pumpWidget(
        harness(
          screen: const CategoriesScreen(),
          brightness: b,
          textScale: scale,
          native: FakeNative(),
          extra: [
            categoriesApiProvider.overrideWithValue(fake),
            categoriesProvider.overrideWith(
              (ref) => ref.watch(categoriesApiProvider).list(),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      return fake;
    }

    testWidgets('lists spending and income apart, archived ones folded away', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Spending'), findsOneWidget);
      expect(find.text('Income'), findsOneWidget);
      expect(find.text('Food'), findsOneWidget);
      expect(find.text('Salary'), findsOneWidget);
      expect(find.text('Old one'), findsNothing);
      await tester.tap(find.text('Archived categories'));
      await tester.pumpAndSettle();
      expect(find.text('Old one'), findsOneWidget);
    });

    testWidgets(
      'add: a name, icon and colour create a category with an app-made id',
      (tester) async {
        final fake = await open(tester);
        await tester.tap(find.byTooltip('Add category'));
        await tester.pumpAndSettle();
        final add = find.widgetWithText(FilledButton, 'Add category');
        expect(
          tester.widget<FilledButton>(add).onPressed,
          isNull,
          reason: 'a name first',
        );
        await tester.enterText(find.byKey(const Key('categoryName')), 'Pets');
        await tester.tap(find.bySemanticsLabel('paw'));
        await tester.tap(find.bySemanticsLabel('Teal'));
        await tester.pump();
        await tester.tap(add);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(fake.calls, ['create:expense:Pets:paw:teal']);
        expect(fake.lastBody, isA<String>());
      },
    );

    testWidgets('a spending category picks its bucket on add and on edit (ADR 0036)', (tester) async {
      final fake = await open(tester);
      await tester.tap(find.byTooltip('Add category'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Not sorted'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('categoryName')), 'Pets');
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Pets, Want'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Add category'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(fake.lastBucket, Bucket.want);

      await tester.tap(find.text('Food'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Food, Need'));
      await tester.pump();
      await tester.tap(find.text('Save changes'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(fake.calls.last, 'update:cat-food:bucket=need');
    });

    testWidgets(
      'edit sends only what changed; archive and restore patch archived',
      (tester) async {
        final fake = await open(tester);
        await tester.tap(find.text('Food'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('categoryName')),
          'Eating out',
        );
        await tester.pump();
        await tester.tap(find.text('Save changes'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(fake.calls, ['update:cat-food:name=Eating out']);

        await tester.tap(find.text('Food'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Archive category'),
          200,
          scrollable: find
              .descendant(
                of: find.byType(CategoryForm),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        // Reversible, so not red (red is money out and permanent deletes).
        expect(tester.widget<ListRow>(find.widgetWithText(ListRow, 'Archive category')).destructive, isFalse);
        await tester.tap(find.text('Archive category'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(fake.calls.last, 'update:cat-food:archived=true');

        await tester.tap(find.text('Archived categories'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Old one'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Restore category'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(fake.calls.last, 'update:old:archived=false');
      },
    );

    testWidgets('the eight colour swatches sit 4 x 2 on 48 dp targets, none alone on a row', (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('Add category'));
      await tester.pumpAndSettle();
      final names = ['Blue', 'Green', 'Indigo', 'Teal', 'Orange', 'Red', 'Purple', 'Pink'];
      await tester.ensureVisible(find.bySemanticsLabel('Pink'));
      await tester.pumpAndSettle();
      final rects = [
        for (final n in names)
          tester.getRect(find.descendant(of: find.bySemanticsLabel(n), matching: find.byType(SizedBox)).first),
      ];
      for (final r in rects) {
        expect(r.width, greaterThanOrEqualTo(48));
        expect(r.height, greaterThanOrEqualTo(48));
      }
      for (var i = 1; i < 4; i++) {
        expect(rects[i].top, closeTo(rects[0].top, 0.5), reason: 'first row');
        expect(rects[i + 4].top, closeTo(rects[4].top, 0.5), reason: 'second row');
      }
      expect(rects[4].top - rects[0].bottom, greaterThanOrEqualTo(8), reason: 'row gap');
      expect(rects[1].left - rects[0].right, greaterThanOrEqualTo(8), reason: 'column gap');
      final view = tester.view.physicalSize / tester.view.devicePixelRatio;
      expect(rects.last.bottom, lessThanOrEqualTo(view.height), reason: 'both rows on screen');
    });

    for (final width in [320.0, 360.0, 390.0, 600.0]) {
      testWidgets('the icon grid has no lone item on a row at $width dp, and the swatches sit under its first columns', (tester) async {
        await open(tester, width: width);
        await tester.tap(find.byTooltip('Add category'));
        await tester.pumpAndSettle();
        // Rows by y; ensureVisible scrolls, so group by the offset from the first item seen at the same scroll.
        await tester.ensureVisible(find.bySemanticsLabel(categoryIconKeys.first).first);
        await tester.pumpAndSettle();
        final first = find.descendant(of: find.bySemanticsLabel(categoryIconKeys.first).first, matching: find.byType(Container)).first;
        final firstTop = tester.getRect(first).top;
        final rows = <double, List<double>>{};
        for (final key in categoryIconKeys) {
          final f = find.descendant(of: find.bySemanticsLabel(key).first, matching: find.byType(Container)).first;
          final r = tester.getRect(f);
          // Same scroll offset for all rows: the sheet scrolls only by what ensureVisible needs, so compare relative y.
          rows.putIfAbsent(((r.top - firstTop) / 56).round() * 56.0, () => []).add(r.left);
        }
        for (final e in rows.entries) {
          expect(e.value.length, greaterThan(1), reason: 'row ${e.key} has a lone icon at $width dp');
        }
        expect(rows.values.map((r) => r.length).toSet().length, lessThanOrEqualTo(2));
        if (width == 360 || width == 390) {
          expect(rows.length, 5, reason: '5 x 5');
          expect(rows.values.first.length, 5);
        }
        // Swatches: the first four columns of the icon grid.
        final cols = (rows.values.first..sort());
        await tester.ensureVisible(find.bySemanticsLabel('Pink'));
        await tester.pumpAndSettle();
        final swatch = tester.getRect(find.descendant(of: find.bySemanticsLabel('Blue'), matching: find.byType(SizedBox)).first).left;
        final icon0 = tester.getRect(find.descendant(of: find.bySemanticsLabel(categoryIconKeys.first).first, matching: find.byType(Container)).first).left;
        expect(swatch, closeTo(icon0, 0.5), reason: 'first swatch under the first icon column');
        expect(cols.length, greaterThanOrEqualTo(4));
      });
    }

    for (final (b, scale) in variants) {
      testWidgets('fits at ${scale}x text in ${b.name}', (tester) async {
        await open(tester, b: b, scale: scale);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip('Add category'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}

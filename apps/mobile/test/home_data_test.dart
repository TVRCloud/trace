import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/providers.dart';

import 'helpers/fixtures.dart';

/// Answers the Trace endpoints Home reads, and records the paths.
class _Trace implements HttpClientAdapter {
  _Trace({this.accounts});
  final List<Map<String, dynamic>>? accounts;
  final paths = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    paths.add(options.uri.toString());
    final Object body = switch (options.uri.path) {
      '/api/overview' => overviewJson(),
      '/api/accounts' =>
        accounts == null ? accountsApiJson() : {'accounts': accounts},
      '/api/categories' => categoriesJson(),
      '/api/transactions' => {
        'items': List.generate(
          8,
          (i) => {
            ...(overviewJson()['recent'] as List).first as Map,
            'id': 'r$i',
          },
        ),
        'nextCursor': null,
      },
      _ => throw StateError('unexpected ${options.uri}'),
    };
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Auth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async =>
      (baseUrl: 'https://x.test', authorization: 'session=k');
}

Future<(HomeData, _Trace)> _fetchHome({
  _Trace? trace,
  int latest = homeLatestCount,
}) async {
  final adapter = trace ?? _Trace();
  final dio = Dio()..httpClientAdapter = adapter;
  final c = ProviderContainer(
    overrides: [
      reviewApiProvider.overrideWithValue(ReviewApi(auth: _Auth(), dio: dio)),
    ],
  );
  addTearDown(c.dispose);
  c.read(homeLatestWantedProvider.notifier).set(latest);
  return (await c.read(homeFetcherProvider)(), adapter);
}

void main() {
  test('Home is one overview, the accounts and the categories', () async {
    final (home, trace) = await _fetchHome(latest: 3);
    expect(trace.paths.toSet(), {
      'https://x.test/api/overview',
      'https://x.test/api/accounts',
      'https://x.test/api/categories',
    });
    expect(home.toReview, 5);
    expect(home.summary.stats.expense, 2345050);
    expect(home.summary.stats.income, 8000000);
    expect(
      home.latest,
      hasLength(3),
      reason: 'the overview carries the newest 3',
    );
    expect(home.overview.budgets.limit, 5000000);
  });

  test(
    'a widget that wants more rows makes Home read the transaction list too',
    () async {
      final (home, trace) = await _fetchHome();
      expect(trace.paths, contains('https://x.test/api/transactions?limit=8'));
      expect(home.latest, hasLength(8));
      expect(home.asked, 8);
    },
  );

  test(
    'archived accounts are not on Home and the balance adds the live ones',
    () async {
      final (home, _) = await _fetchHome(
        trace: _Trace(
          accounts: [
            ...(accountsApiJson()['accounts'] as List)
                .cast<Map<String, dynamic>>(),
            {
              'id': 'old',
              'name': 'Closed',
              'type': 'bank',
              'balance': 999,
              'archivedAt': 1700000000000,
            },
          ],
        ),
      );
      expect(home.accounts.map((a) => a.id), ['acc1', 'acc2']);
      expect(home.summary.totalBalance, 12345600 - 450000);
    },
  );

  test('spending is named by category, biggest first, and an unknown id reads Other', () async {
    final (home, _) = await _fetchHome(latest: 3);
    expect(home.byCategory.map((e) => (e.category, e.total)), [
      ('Rent', 1500000),
      ('Food', 845050),
    ]);
    final raw = {...home.raw, 'categories': <Object>[]};
    expect(HomeData.fromJson(raw).byCategory.map((e) => e.category), [
      'Other',
      'Other',
    ]);
  });

  test(
    'a fresher review count replaces the old one and keeps the rest',
    () async {
      final (home, _) = await _fetchHome(latest: 3);
      final next = home.withReviewCount(1);
      expect(next.toReview, 1);
      expect(next.summary.stats.expense, home.summary.stats.expense);
      expect(next.accounts, hasLength(2));
    },
  );
}

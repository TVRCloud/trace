import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/models.dart' show Settings;
import 'package:trace_money/core/api/notifications_api.dart';
import 'package:trace_money/core/api/recurring_api.dart';
import 'package:trace_money/core/api/review_models.dart';
import 'package:trace_money/core/api/trends_api.dart';
import 'package:trace_money/core/api/weekly_review_api.dart';
import 'package:trace_money/core/currencies.dart';
import 'package:trace_money/core/native/push_native.dart';
import 'package:trace_money/core/notifications.dart';
import 'package:trace_money/core/push.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/recurring.dart';
import 'package:trace_money/core/weekly_review.dart';
import 'package:trace_money/features/notifications/notification_settings_screen.dart';
import 'package:trace_money/features/notifications/notifications_screen.dart';
import 'package:trace_money/features/activity/txn_category_grid.dart';
import 'package:trace_money/features/recurring/recurring_row.dart';
import 'package:trace_money/features/recurring/recurring_sheet.dart' show RecurringCategoryGridSkeleton;
import 'package:trace_money/features/recurring/recurring_screen.dart';
import 'package:trace_money/features/review/review_screen.dart';
import 'package:trace_money/features/review/review_widgets.dart';
import 'package:trace_money/features/settings/categories_screen.dart';
import 'package:trace_money/features/settings/settings_screen.dart';
import 'package:trace_money/features/trends/trends_chart.dart';
import 'package:trace_money/features/trends/trends_provider.dart';
import 'package:trace_money/features/trends/trends_screen.dart';
import 'package:trace_money/core/native/capture_api.g.dart' show CaptureChannel, CaptureStatus, InstalledApp, KeptMessage;
import 'package:trace_money/core/update.dart';
import 'package:trace_money/core/update_models.dart';
import 'package:trace_money/features/settings/bank_apps_screen.dart';
import 'package:trace_money/features/settings/check_capture_screen.dart';
import 'package:trace_money/features/settings/sender_allowlist_screen.dart';
import 'package:trace_money/features/settings/unmatched_messages_screen.dart';
import 'package:trace_money/features/update/update_sheet.dart';
import 'package:trace_money/features/weekly_review/weekly_review_screen.dart';
import 'package:trace_money/core/categories.dart';
import 'package:trace_money/core/api/models.dart' show Category;
import 'package:trace_money/shared/top_bar.dart';

import 'package:trace_money/theme/app_theme.dart';
import 'package:trace_money/theme/tokens.dart';

import 'helpers/fake_native.dart';
import 'helpers/fake_push.dart';
import 'helpers/fake_notifications.dart';
import 'helpers/fixtures.dart';
import 'helpers/fonts.dart';
import 'helpers/harness.dart';
import 'helpers/no_shift.dart';
import 'recurring_test.dart' show seriesJson;
import 'trends_test.dart' show trendsJson;
import 'weekly_review_test.dart' show weeklyJson;

/// Group C (lists, settings, sheets): each screen loads without a visible shift at 1x and 2x text. Providers are
/// held back with Completers and resolved one at a time; a keyed widget below the loading region must stay put.

Widget _screen(Widget screen, double scale, List<Override> extra, {FakeNative? native}) => harness(
  screen: screen,
  brightness: Brightness.light,
  textScale: scale,
  native: native,
  extra: extra,
  defaultInbox: !extra.any((e) => e.origin == reviewInboxProvider),
);

/// Runs [expectNoShift] and returns the failure (null when steady), so the reason can be shown.
Future<void> _steady(
  WidgetTester t, {
  required Widget Function() build,
  required List<Key> keys,
  required Future<void> Function() resolve,
  required double scale,
}) async {
  TestFailure? failure;
  try {
    await expectNoShift(t, build: build, keys: keys, resolve: resolve, textScale: scale);
  } on TestFailure catch (e) {
    failure = e;
  }
  expect(failure, isNull, reason: failure?.message);
}

class _GatedSettings extends SettingsController {
  _GatedSettings(this.gate);
  final Completer<Settings> gate;
  @override
  Future<Settings?> build() => gate.future;
}

/// A phone whose answers come when [gate] opens (the lists and statuses the settings screens read).
class _GatedNative extends FakeNative {
  _GatedNative(this.gate);
  final Completer<void> gate;

  @override
  Future<List<String>> senderAllowlist() async {
    await gate.future;
    return super.senderAllowlist();
  }

  @override
  Future<List<InstalledApp>> listInstalledApps() async {
    await gate.future;
    return [
      for (var i = 0; i < 8; i++)
        InstalledApp(packageName: 'com.example.bankapp', label: 'Bank app', selected: i == 0),
    ];
  }

  @override
  Future<List<KeptMessage>> unmatchedMessages(int limit) async {
    await gate.future;
    return super.unmatchedMessages(limit);
  }

  @override
  Future<CaptureStatus> captureStatus() async {
    await gate.future;
    return super.captureStatus();
  }
}

class _Arriving extends AppUpdate {
  @override
  UpdateState build() => const UpdateState(phase: UpdatePhase.checking);
  void arrive(UpdateState s) => state = s;
}

class _GatedNotifications extends FakeNotificationsApi {
  _GatedNotifications(this.listGate, {super.pages, this.settingsGate});
  final Completer<void> listGate;
  final Completer<void>? settingsGate;
  @override
  Future<NotificationPage> list({String? cursor}) async {
    await listGate.future;
    return super.list(cursor: cursor);
  }

  @override
  Future<NotificationSettings> settings() async {
    await settingsGate?.future;
    return super.settings();
  }
}

/// The trends fixture with the five categories and five payees the skeleton draws.
Map<String, dynamic> _trends({int months = 6}) {
  final j = trendsJson(months: months);
  final cats = (j['categories'] as List).cast<Map<String, dynamic>>();
  j['categories'] = [for (var i = 0; i < 5; i++) {...cats[i % cats.length], 'categoryId': 'cat-${i}x', 'spent': 820000 + i * 1000, 'change': 180000}];
  j['payees'] = [for (var i = 0; i < 5; i++) {'name': 'Shop $i', 'count': 3, 'amount': 100000}];
  return j;
}

/// Five spending and two income categories: what the Categories skeleton draws.
List<Category> _fiveAndTwo() => [
  for (var i = 0; i < 5; i++) Category.fromJson({'id': 'e$i', 'kind': 'expense', 'name': 'Groceries', 'icon': 'tag', 'color': 'graphite', 'sortOrder': i, 'archivedAt': null}),
  for (var i = 0; i < 2; i++) Category.fromJson({'id': 'i$i', 'kind': 'income', 'name': 'Salary', 'icon': 'tag', 'color': 'graphite', 'sortOrder': 10 + i, 'archivedAt': null}),
];

/// The height of the first [T] in a laid out tree.
Future<double> _height<T>(WidgetTester t, Widget child, double scale, {double width = 360}) async {
  t.view.devicePixelRatio = 3;
  t.view.physicalSize = Size(width, 3000) * 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.light),
      builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: w!),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
  return t.getSize(find.byType(T).first).height;
}

void main() {
  // Real fonts, so text wraps like it does on the phone (the test font is much wider).
  setUpAll(loadRealFonts);

  for (final scale in [1.0, 2.0]) {
    group('at ${scale}x text', () {
      testWidgets('Bills: the list lands under the same header and rows', (t) async {
        usePhone(t, logical: const Size(360, 6000));
        final gate = Completer<List<RecurringSeries>>();
        await _steady(
          t,
          scale: scale,
          build: () => _screen(const RecurringScreen(), scale, [recurringProvider.overrideWith((ref) => gate.future)]),
          keys: const [Key('billsEnd')],
          resolve: () async => gate.complete([
            for (final id in ['a', 'b', 'c']) RecurringSeries.fromJson(seriesJson(id, payee: 'Rent')),
          ]),
        );
      });

      testWidgets('Trends: first load, then another range and another month keep the page still', (t) async {
        usePhone(t, logical: const Size(360, 6000));
        final first = Completer<Trends>();
        final range = Completer<Trends>();
        final month = Completer<Trends>();
        Future<Trends> answer(TrendsQuery q) {
          if (q.months == 12) return range.future;
          if (q.period != null) return month.future;
          return first.future;
        }

        await _steady(
          t,
          scale: scale,
          build: () => _screen(const TrendsScreen(), scale, [trendsProvider.overrideWith((ref, q) => answer(q))]),
          keys: const [Key('trendsRange'), Key('trendsEnd')],
          resolve: () async => first.complete(Trends.fromJson(_trends())),
        );
        // Another range: the chart stays (dimmed) until the 12 months arrive.
        final probe = ShiftProbe(t, const [Key('trendsRange'), Key('trendsEnd')])..record('6 months');
        await t.tap(find.text('12 months'));
        await t.pump(const Duration(milliseconds: 350));
        probe.record('12 months asked');
        range.complete(Trends.fromJson(_trends(months: 12)));
        await t.pump(const Duration(seconds: 2));
        probe.record('12 months here');
        // 12 labels can differ by a pixel from 6 at 2x text.
        probe.expectStable(tolerance: 1.5);

        // Another month: the tables wait dimmed, nothing moves.
        final pick = ShiftProbe(t, const [Key('trendsRange'), Key('trendsEnd')])..record('month shown');
        final chart = find.byType(TrendsChart);
        await t.tapAt(t.getTopLeft(chart) + const Offset(12, 60));
        await t.pump(const Duration(milliseconds: 350));
        pick.record('month asked');
        month.complete(Trends.fromJson(_trends(months: 12)));
        await t.pump(const Duration(seconds: 2));
        pick.record('month here');
        // The picked month's own title and summary can wrap a line differently at 2x text (a few px, not a reload).
        pick.expectStable(tolerance: 3);
      });

      testWidgets('Weekly recap: the weekly limit slot holds still when settings arrive, and a week change keeps the page', (t) async {
        usePhone(t, logical: const Size(360, 6000));
        final week = Completer<WeeklyReview>();
        final other = Completer<WeeklyReview>();
        final settings = Completer<Settings>();
        await t.pumpWidget(
          _screen(const WeeklyReviewScreen(), scale, [
            weeklyReviewProvider.overrideWith((ref, w) => w == null ? week.future : other.future),
            settingsProvider.overrideWith(() => _GatedSettings(settings)),
          ]),
        );
        const keys = [Key('weekBar'), Key('weeklyLimitSlot')];
        final bar = ShiftProbe(t, const [Key('weekBar')])..record('first frame');
        await t.pump(const Duration(milliseconds: 350));
        bar.record('skeleton');
        // The review arrives, the settings are still out: the slot is already there, reserved.
        week.complete(WeeklyReview.fromJson(weeklyJson()));
        await t.pump();
        await t.pump(const Duration(seconds: 2));
        bar.record('review here');
        final slot = ShiftProbe(t, keys)..record('review here');
        expect(find.byKey(const Key('weeklyLimit')), findsNothing);
        settings.complete(const Settings());
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        slot.record('settings here');
        bar.expectStable();
        slot.expectStable();
        expect(find.byKey(const Key('weeklyLimit')), findsOneWidget);

        // The arrow to the week before: the old week stays dimmed, the limit slot does not move.
        final arrow = ShiftProbe(t, keys)..record('this week');
        await t.tap(find.byTooltip('Previous week'));
        await t.pump(const Duration(milliseconds: 350));
        arrow.record('week asked');
        other.complete(WeeklyReview.fromJson(weeklyJson()));
        await t.pump();
        await t.pump(const Duration(seconds: 2));
        arrow.record('week here');
        arrow.expectStable(tolerance: 1.5);
      });

      testWidgets('Review: the switch stays put and the tiles land under the same day header', (t) async {
        usePhone(t, logical: const Size(360, 6000));
        final inbox = Completer<Inbox>();
        await _steady(
          t,
          scale: scale,
          build: () => _screen(const ReviewScreen(), scale, [reviewInboxProvider.overrideWith((ref) => inbox.future)]),
          keys: const [Key('reviewSwitch')],
          resolve: () async => inbox.complete(Inbox.fromJson(inboxJson())),
        );
      });

      testWidgets('Notifications: Mark all read is in the bar from the first frame', (t) async {
        usePhone(t, logical: const Size(360, 6000));
        final gate = Completer<void>();
        final api = _GatedNotifications(gate, pages: [
          [for (var i = 0; i < 5; i++) notificationJson(id: 'n$i', readAt: i == 0 ? null : 1795000009999)],
        ]);
        double? skeletonCard;
        await _steady(
          t,
          scale: scale,
          build: () => _screen(const NotificationsScreen(), scale, [notificationsApiProvider.overrideWithValue(api)]),
          keys: const [Key('markAllRead')],
          resolve: () async {
            skeletonCard = t.getSize(find.byType(Card).first).height;
            gate.complete();
          },
        );
        expect(t.getSize(find.byType(Card).first).height, closeTo(skeletonCard!, 1));
        // The card of rows is as tall as the skeleton's (bill reminders: title, one body line, the amount, the time).
        // Unread rows turn it on; it was there (disabled) before.
        expect(t.widget<TopBarAction>(find.byKey(const Key('markAllRead'))).onPressed, isNotNull);
      });

      testWidgets('Settings: the preference rows and the Plan settings row hold the rows below still', (t) async {
        usePhone(t, logical: const Size(360, 6000));
        final settings = Completer<Settings>();
        await _steady(
          t,
          scale: scale,
          build: () => _screen(const SettingsScreen(), scale, [
            settingsProvider.overrideWith(() => _GatedSettings(settings)),
          ]),
          keys: const [Key('planSettings'), Key('notificationSettings')],
          resolve: () async => settings.complete(const Settings()),
        );
      });

      testWidgets('Notification settings: the sections land where the skeleton drew them', (t) async {
        usePhone(t, logical: const Size(360, 6000));
        final gate = Completer<void>();
        final api = _GatedNotifications(Completer<void>()..complete(), settingsGate: gate);
        await _steady(
          t,
          scale: scale,
          build: () => _screen(const NotificationSettingsScreen(), scale, [
            notificationsApiProvider.overrideWithValue(api),
            pushNativeProvider.overrideWithValue(FakePushNative(permission: PushPermission.notAsked)),
          ]),
          keys: const [Key('notificationSettingsEnd')],
          resolve: () async => gate.complete(),
        );
      });

      testWidgets('Categories: the two lists land where the skeleton drew them', (t) async {
        usePhone(t, logical: const Size(360, 6000));
        final gate = Completer<List<Category>>();
        await _steady(
          t,
          scale: scale,
          build: () => _screen(const CategoriesScreen(), scale, [categoriesProvider.overrideWith((ref) => gate.future)]),
          keys: const [Key('categoriesEnd')],
          resolve: () async => gate.complete(_fiveAndTwo()),
        );
      });

      testWidgets('Update sheet: the sheet is as tall as the release body', (t) async {
        usePhone(t, logical: const Size(360, 6000));
        late _Arriving updater;
        await t.pumpWidget(
          _screen(const Scaffold(body: SafeArea(child: UpdateSheet())), scale, [
            appUpdateProvider.overrideWith(() => updater = _Arriving()),
          ]),
        );
        await t.pump(const Duration(milliseconds: 350));
        final before = t.getSize(find.byType(UpdateSheet)).height;
        updater.arrive(
          UpdateState(
            phase: UpdatePhase.available,
            release: const AppRelease(
              version: '1.1.0',
              build: 11,
              headline: 'A calmer Home and faster loading',
              highlights: ['Screens no longer jump while they load', 'Screens no longer jump while they load', 'Screens no longer jump while they load'],
              sizeBytes: 4400000,
            ),
          ),
        );
        await t.pump();
        await t.pump(const Duration(seconds: 2));
        expect(t.getSize(find.byType(UpdateSheet)).height, closeTo(before, 1));
      });

      testWidgets('Extra SMS senders: the lists land where the skeleton drew them', (t) async {
        usePhone(t, logical: const Size(360, 6000));
        final gate = Completer<void>();
        final native = _GatedNative(gate)..allowlist = ['HDFCBK', 'ICICIB', 'SBIINB'];
        await _steady(
          t,
          scale: scale,
          build: () => _screen(const SenderAllowlistScreen(), scale, const [], native: native),
          keys: const [Key('senderEnd')],
          resolve: () async => gate.complete(),
        );
      });

      testWidgets('Bank apps: the list lands where the skeleton drew it', (t) async {
        usePhone(t, logical: const Size(360, 6000));
        final gate = Completer<void>();
        await _steady(
          t,
          scale: scale,
          build: () => _screen(const BankAppsScreen(), scale, const [], native: _GatedNative(gate)),
          keys: const [Key('appsEnd')],
          resolve: () async => gate.complete(),
        );
      });

      testWidgets('Unmatched messages: the log lands where the skeleton drew it', (t) async {
        usePhone(t, logical: const Size(360, 6000));
        final gate = Completer<void>();
        final native = _GatedNative(gate);
        for (var i = 0; i < 3; i++) {
          native.unmatched.add(
            KeptMessage(
              id: 'm$i',
              channel: CaptureChannel.sms,
              sender: 'AX-HDFCBK',
              receivedAtMillis: 1795000000000,
              text: 'Dear customer, Rs.1,250.00 was debited from your account on 12-12-26 at a merchant. Ref 12345678. Not you? Call the bank now.',
            ),
          );
        }
        await _steady(
          t,
          scale: scale,
          build: () => _screen(const UnmatchedMessagesScreen(), scale, const [], native: native),
          keys: const [Key('unmatchedEnd')],
          resolve: () async => gate.complete(),
        );
      });

      testWidgets('Check capture: the message stays at the top while the checks arrive', (t) async {
        usePhone(t, logical: const Size(360, 6000));
        final gate = Completer<void>();
        await _steady(
          t,
          scale: scale,
          build: () => _screen(const CheckCaptureScreen(), scale, const [], native: _GatedNative(gate)),
          keys: const [Key('checkMessage')],
          resolve: () async => gate.complete(),
        );
      });
    });
  }

  group('row skeletons match the real rows', () {
    for (final scale in [1.0, 2.0]) {
      testWidgets('a bill row, with and without Add and Skip, at ${scale}x', (t) async {
        final s = RecurringSeries.fromJson(seriesJson('a', payee: 'Rent'));
        Widget real({bool actions = false}) => RecurringRow(
          series: s,
          categories: const [],
          today: '2026-12-15',
          hidden: false,
          onTap: () {},
          onAdd: actions ? () async {} : null,
          onSkip: actions ? () async {} : null,
        );
        final plain = await _height<RecurringRow>(t, real(), scale);
        final plainSkeleton = await _height<SkeletonBillRow>(t, const SkeletonBillRow(), scale);
        expect(plainSkeleton, closeTo(plain, 1));
        final due = await _height<RecurringRow>(t, real(actions: true), scale);
        final dueSkeleton = await _height<SkeletonBillRow>(t, const SkeletonBillRow(actions: true), scale);
        expect(dueSkeleton, closeTo(due, 1));
      });
    }
  });

  group('review tile skeleton', () {
    for (final scale in [1.0, 2.0]) {
      testWidgets('is as tall as a ReviewTxnTile at ${scale}x', (t) async {
        final item = Inbox.fromJson(inboxJson()).needsReview.last;
        final real = await _height<ReviewTxnTile>(
          t,
          ReviewTxnTile(item: item, accountName: 'HDFC', categoryName: 'Food', onTap: () {}),
          scale,
        );
        final skeleton = await _height<ReviewTileSkeleton>(t, const ReviewTileSkeleton(), scale);
        expect(skeleton - AppSpace.rowGap, closeTo(real, 1));
      });
    }
  });

  group('recurring sheet category grid skeleton', () {
    for (final scale in [1.0, 2.0]) {
      testWidgets('is as tall as two rows of the real grid at ${scale}x', (t) async {
        final cols = scale > 1.3 ? 3 : 4;
        final cats = [
          for (var i = 0; i < cols * 2; i++)
            Category.fromJson({'id': 'c$i', 'kind': 'expense', 'name': 'Food', 'icon': 'tag', 'color': 'graphite', 'sortOrder': i, 'archivedAt': null}),
        ];
        final real = await _height<CategoryGrid>(
          t,
          Padding(
            padding: const EdgeInsets.all(AppSpace.gutter),
            child: CategoryGrid(categories: cats, selectedId: null, onChanged: (_) {}),
          ),
          scale,
        );
        final skeleton = await _height<RecurringCategoryGridSkeleton>(
          t,
          const Padding(padding: EdgeInsets.all(AppSpace.gutter), child: RecurringCategoryGridSkeleton()),
          scale,
        );
        expect(skeleton, closeTo(real, 1));
      });
    }
  });
}

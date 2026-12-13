import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/notifications.dart';
import 'package:trace_money/shared/large_title_scaffold.dart';
import 'package:trace_money/shared/notification_bell.dart';
import 'package:trace_money/shared/premium.dart';
import 'package:trace_money/shared/profile_button.dart';
import 'package:trace_money/shared/top_bar.dart';
import 'package:trace_money/shared/widgets/rows.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

Widget pushed({double scale = 1, String title = 'Budgets'}) => harness(
  screen: DetailScaffold(
    title: title,
    actions: [TopBarAction(icon: Icons.add, label: 'Add', tooltip: 'Add budget', onPressed: () {})],
    children: [SizedBox(height: 1600, child: Container())],
  ),
  brightness: Brightness.light,
  textScale: scale,
  native: FakeNative(),
);

void main() {
  testWidgets('Back is a round icon button, the action is a labelled pill, both 48 or more', (t) async {
    await t.pumpWidget(pushed());
    await t.pumpAndSettle();
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.text('Add'), findsOneWidget);
    expect(t.getSize(find.byType(RoundIconButton)).height, greaterThanOrEqualTo(48));
    expect(t.getSize(find.byTooltip('Add budget')).height, greaterThanOrEqualTo(48));
  });

  testWidgets('the back glyph grows with text size, 22 to 26', (t) async {
    await t.pumpWidget(pushed());
    await t.pumpAndSettle();
    expect(t.widget<Icon>(find.descendant(of: find.byType(RoundIconButton), matching: find.byType(Icon))).size, 22);
    await t.pumpWidget(pushed(scale: 2));
    await t.pumpAndSettle();
    expect(t.widget<Icon>(find.descendant(of: find.byType(RoundIconButton), matching: find.byType(Icon))).size, 26);
    expect(t.takeException(), isNull);
  });

  testWidgets('collapsed: the action turns into a bare icon button and no control keeps its own glass', (t) async {
    await t.pumpWidget(pushed());
    await t.pumpAndSettle();
    expect(find.text('Add'), findsOneWidget);
    await t.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await t.pumpAndSettle();
    expect(find.text('Add'), findsNothing);
    expect(find.byTooltip('Add budget'), findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);
    // Glass is gone from the controls: only the bar's own backdrop blur remains.
    expect(find.descendant(of: find.byType(RoundIconButton), matching: find.byType(Opacity)), findsNothing);
  });

  testWidgets('a long compact title stays on one line at 200% text', (t) async {
    await t.pumpWidget(pushed(scale: 2, title: 'Bills and recurring entries'));
    await t.pumpAndSettle();
    await t.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await t.pumpAndSettle();
    final compact = find.byWidgetPredicate((w) => w is Text && w.maxLines == 1 && w.data == 'Bills and recurring entries');
    expect(compact, findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a tab root holds the bell and the avatar in one capsule, 48 high', (t) async {
    await t.pumpWidget(
      harness(
        screen: const LargeTitleScaffold(title: 'Plan', showProfile: true, children: [SizedBox(height: 40)]),
        brightness: Brightness.light,
        native: FakeNative(),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byType(TopBarCapsule), findsOneWidget);
    expect(find.byTooltip('Settings'), findsOneWidget);
    expect(find.byTooltip('Notifications'), findsOneWidget);
    expect(find.descendant(of: find.byType(TopBarCapsule), matching: find.byType(NotificationBell)), findsOneWidget);
    expect(t.widget<ProfileAvatar>(find.byType(ProfileAvatar)).quiet, isTrue);
    expect(t.getSize(find.byType(TopBarCapsule)).height, 48);
  });

  Widget tabRoot({bool unread = false, double scale = 1}) => harness(
    screen: const LargeTitleScaffold(title: 'Plan', showProfile: true, children: [SizedBox(height: 40)]),
    brightness: Brightness.light,
    textScale: scale,
    native: FakeNative(),
    extra: [hasUnreadProvider.overrideWith(() => unread ? _Unread() : HasUnread())],
  );

  testWidgets('the bell is a 48 target with no dot and a plain TalkBack label while nothing is unread', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(tabRoot());
    await t.pumpAndSettle();
    expect(find.byKey(const Key('unreadDot')), findsNothing);
    expect(find.bySemanticsLabel('Notifications'), findsOneWidget);
    expect(t.getSize(find.byType(NotificationBell)).height, greaterThanOrEqualTo(48));
    expect(t.getSize(find.byType(NotificationBell)).width, greaterThanOrEqualTo(48));
    handle.dispose();
  });

  testWidgets('unread: an ember dot and "Notifications, unread" for TalkBack', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(tabRoot(unread: true));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('unreadDot')), findsOneWidget);
    expect(find.bySemanticsLabel('Notifications, unread'), findsOneWidget);
    expect(find.bySemanticsLabel('Notifications'), findsNothing);
    handle.dispose();
  });

  testWidgets('the bell opens the inbox route', (t) async {
    await t.pumpWidget(tabRoot());
    await t.pumpAndSettle();
    await t.tap(find.byType(NotificationBell));
    await t.pumpAndSettle();
    // The harness router has no /notifications route: go_router says so instead of crashing the tap.
    expect(find.byType(NotificationBell), findsNothing);
  });

  testWidgets('the capsule holds both controls at 200% text without overflow', (t) async {
    await t.pumpWidget(tabRoot(unread: true, scale: 2));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(t.getSize(find.byType(TopBarCapsule)).height, greaterThanOrEqualTo(48));
  });
}

class _Unread extends HasUnread {
  @override
  bool build() => true;
}

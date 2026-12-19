import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/notifications.dart';
import 'package:trace_money/shared/large_title_scaffold.dart';
import 'package:trace_money/shared/notification_bell.dart';
import 'package:trace_money/shared/premium.dart';
import 'package:trace_money/shared/profile_button.dart';
import 'package:trace_money/shared/top_bar.dart';
import 'package:trace_money/shared/widgets/rows.dart';
import 'package:trace_money/theme/tokens.dart';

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

  testWidgets('a tab root has no bar row of its own: the capsule is centred on the title row', (t) async {
    await t.pumpWidget(
      harness(
        screen: const LargeTitleScaffold(title: 'Plan', showProfile: true, children: [SizedBox(height: 40)]),
        brightness: Brightness.light,
        native: FakeNative(),
      ),
    );
    await t.pumpAndSettle();
    final title = t.getRect(find.byKey(largeTitleKey));
    final capsule = t.getRect(find.byType(TopBarCapsule));
    // The title starts inside what used to be the empty 52 band, level with the capsule.
    expect(title.top, lessThan(LargeTitleScaffold.barHeight));
    expect(capsule.center.dy, closeTo(title.center.dy, 1));
    expect(capsule.top, LargeTitleScaffold.capsuleInset);
    expect(capsule.right, 800 - 16);
    expect(capsule.width, TopBarCapsule.width);
  });

  testWidgets('a tab root title gives way to the capsule and wraps at 200% text without overflow', (t) async {
    await t.pumpWidget(
      harness(
        screen: const LargeTitleScaffold(title: 'Transactions', showProfile: true, children: [SizedBox(height: 40)]),
        brightness: Brightness.light,
        textScale: 2,
        native: FakeNative(),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(t.getRect(find.byKey(largeTitleKey)).right, lessThanOrEqualTo(t.getRect(find.byType(TopBarCapsule)).left));
  });

  /// The labels of the semantics tree in the order TalkBack walks it.
  List<String> readingOrder(WidgetTester t) {
    final out = <String>[];
    void walk(SemanticsNode n) {
      final d = n.getSemanticsData();
      // A tooltip is the name of an icon button that has no label of its own (Back).
      final label = d.label.isNotEmpty ? d.label : d.tooltip;
      if (label.isNotEmpty) out.add(label);
      for (final c in n.debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder)) {
        walk(c);
      }
    }

    var root = t.getSemantics(find.byKey(largeTitleKey));
    while (root.parent != null) {
      root = root.parent!;
    }
    walk(root);
    return out;
  }

  testWidgets('TalkBack reads a tab root title first, then the bell, then the avatar', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(
      harness(
        screen: const LargeTitleScaffold(title: 'Plan', showProfile: true, children: [SizedBox(height: 40)]),
        brightness: Brightness.light,
        native: FakeNative(),
      ),
    );
    await t.pumpAndSettle();
    final order = readingOrder(t).where(const {'Plan', 'Notifications', 'Settings'}.contains).toList();
    expect(order, ['Plan', 'Notifications', 'Settings']);
    handle.dispose();
  });

  testWidgets('TalkBack reads a pushed page Back first, then the title', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(pushed());
    await t.pumpAndSettle();
    final order = readingOrder(t).where(const {'Back', 'Budgets', 'Add budget'}.contains).toList();
    expect(order.first, 'Back');
    expect(order.indexOf('Back'), lessThan(order.indexOf('Budgets')));
    handle.dispose();
  });

  testWidgets('a wide window: the title keeps the whole column, and a list column beside a pane clears the capsule', (t) async {
    t.view.physicalSize = const Size(1376, 1032);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      harness(
        screen: const LargeTitleScaffold(title: 'Plan', showProfile: true, children: [SizedBox(height: 40)]),
        brightness: Brightness.light,
        native: FakeNative(),
      ),
    );
    await t.pumpAndSettle();
    // The column is centred and narrower than the window: it stops well short of the capsule, so nothing is reserved.
    final pad = t.widget<Padding>(find.ancestor(of: find.byKey(largeTitleKey), matching: find.byType(Padding)).first);
    final inset = pad.padding.resolve(TextDirection.ltr);
    expect(inset.right, inset.left);
    expect(inset.right, greaterThan(TopBarCapsule.width + 16));
    expect(t.takeException(), isNull);
  });

  testWidgets('a pushed page at 1.3x text: the gap under the back button scales with the title', (t) async {
    await t.pumpWidget(pushed(scale: 1.3));
    await t.pumpAndSettle();
    final back = t.getRect(find.descendant(of: find.byType(RoundIconButton), matching: find.byType(IconButton)));
    final title = t.getRect(find.byKey(largeTitleKey));
    expect(title.top - back.bottom, closeTo(AppSpace.gutter - 5 * 1.3, 0.01));
  });

  testWidgets('a pushed page: its title glyphs sit 16 under the back button', (t) async {
    await t.pumpWidget(pushed());
    await t.pumpAndSettle();
    final back = t.getRect(find.descendant(of: find.byType(RoundIconButton), matching: find.byType(IconButton)));
    expect(back.height, 48);
    final title = t.getRect(find.byKey(largeTitleKey));
    // The line box holds the capitals 5 under its top edge: 11 under the glass + 5 to the capitals = 16 (the button is centred in the bar, so its glass is its rect).
    expect(title.top - back.bottom, closeTo(AppSpace.gutter - 5, 0.01));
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

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/features/settings/skeleton_group.dart';
import 'package:trace_money/shared/inline_link.dart';
import 'package:trace_money/shared/large_title_scaffold.dart';
import 'package:trace_money/shared/sheet_surface.dart';
import 'package:trace_money/shared/top_bar.dart';
import 'package:trace_money/shared/widgets/rows.dart';
import 'package:trace_money/theme/tokens.dart';

import 'helpers/fake_native.dart';
import 'helpers/fonts.dart';
import 'helpers/harness.dart';

void main() {
  // Real fonts: the title's width decides whether it fits beside the controls (the test font is much wider).
  setUpAll(loadRealFonts);

  test('page top numbers: 24 under a tab root row, 16 glass to capitals on a pushed page', () {
    expect(LargeTitleScaffold.tabRootTitleBelow(1), AppSpace.l);
    // 16 - 2 (glass slack) - 5 (cap inset) at 1x; shrinks with the title's scale, never below 0.
    expect(LargeTitleScaffold.pushedTitleGap(1), 9);
    expect(LargeTitleScaffold.pushedTitleGap(1.3), closeTo(7.5, 0.001));
  });

  testWidgets('a first group with headerTop 0 puts its label at the top; the default keeps 24', (t) async {
    Widget g(double? top) => harness(
      screen: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: top == null
              ? const GroupedSection(header: 'Label', children: [ListRow(title: 'Row')])
              : GroupedSection(header: 'Label', headerTop: top, children: const [ListRow(title: 'Row')]),
        ),
      ),
      brightness: Brightness.light,
    );
    await t.pumpWidget(g(null));
    final base = t.getTopLeft(find.text('Label')).dy;
    await t.pumpWidget(g(0));
    expect(base - t.getTopLeft(find.text('Label')).dy, AppSpace.l);
  });

  testWidgets('a switch row with a subtitle is 64 high, a plain one 52', (t) async {
    Widget row({String? sub}) => harness(
      screen: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: ListRow(title: 'Bills due', subtitle: sub, trailing: Switch(value: true, onChanged: (_) {})),
        ),
      ),
      brightness: Brightness.light,
    );
    await t.pumpWidget(row());
    expect(t.getSize(find.byType(ListRow)).height, 52);
    await t.pumpWidget(row(sub: 'Before they are due'));
    expect(t.getSize(find.byType(ListRow)).height, 64);
  });

  testWidgets('a TopBarAction measures wider than a round button and grows with text', (t) async {
    late double w1;
    await t.pumpWidget(
      harness(
        screen: Builder(
          builder: (context) {
            w1 = TopBarAction(icon: Icons.add, label: 'Add', tooltip: 'Add', onPressed: () {}).restWidthOf(context);
            return const SizedBox();
          },
        ),
        brightness: Brightness.light,
      ),
    );
    expect(w1, greaterThan(kMinInteractiveDimension));
  });

  testWidgets('an inline link has no padding on its aligned edge and a 48 high target', (t) async {
    await t.pumpWidget(
      harness(
        screen: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: Builder(
              builder: (context) => TextButton(
                style: inlineLinkStyle(context),
                onPressed: () {},
                child: const Text('Change split'),
              ),
            ),
          ),
        ),
        brightness: Brightness.light,
      ),
    );
    expect(t.getTopLeft(find.text('Change split')).dx, 0);
    expect(t.getSize(find.byType(TextButton)).height, greaterThanOrEqualTo(48));
  });

  group('tab-root Accounts title', () {
    for (final width in [320.0, 360.0, 390.0]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        testWidgets('one line, no broken word, clear of the actions at ${width.toInt()} dp, ${scale}x', (t) async {
          t.view.devicePixelRatio = 1;
          t.view.physicalSize = Size(width, 800);
          addTearDown(t.view.reset);
          await t.pumpWidget(
            harness(
              screen: LargeTitleScaffold(
                title: 'Accounts',
                showProfile: true,
                actions: [TopBarAction(icon: Icons.add, label: 'Add', tooltip: 'Add account', onPressed: () {})],
                children: const [SizedBox(height: 40)],
              ),
              brightness: Brightness.light,
              textScale: scale,
              native: FakeNative(),
            ),
          );
          await t.pumpAndSettle();
          final title = t.renderObject<RenderParagraph>(find.byKey(largeTitleKey));
          // One line: every box of the selection has the same top (a word split in two would make a second line).
          final boxes = title.getBoxesForSelection(const TextSelection(baseOffset: 0, extentOffset: 8));
          expect(boxes.map((b) => b.top.round()).toSet().length, 1, reason: 'title wrapped');
          expect(title.didExceedMaxLines, isFalse);
          final text = t.getRect(find.byKey(largeTitleKey));
          final add = t.getRect(find.byTooltip('Add account'));
          expect(add.width, inInclusiveRange(44, 48), reason: 'a tab root shows the round add button, not the pill');
          expect(add.width, add.height);
          expect(text.right, lessThanOrEqualTo(add.left), reason: 'title runs under the add button');
          expect(t.takeException(), isNull);
        });
      }
    }
  });

  testWidgets('restWidthOf matches the rendered pill at 1x and 2x text', (t) async {
    for (final scale in [1.0, 2.0]) {
      late double predicted;
      await t.pumpWidget(
        harness(
          screen: Builder(
            builder: (context) {
              final action = TopBarAction(icon: Icons.add, label: 'Add', tooltip: 'Add budget', onPressed: () {});
              predicted = action.restWidthOf(context);
              return Scaffold(body: Align(alignment: Alignment.topLeft, child: action));
            },
          ),
          brightness: Brightness.light,
          textScale: scale,
          native: FakeNative(),
        ),
      );
      await t.pumpAndSettle();
      // The pill's glass is the widest box inside the 48 target: the row of icon, gap and label plus the padding.
      final row = t.getRect(find.descendant(of: find.byTooltip('Add budget'), matching: find.byType(Row)));
      expect(row.width + 28, closeTo(predicted, 0.5), reason: 'at ${scale}x');
    }
  });

  testWidgets('a row token on a plain sheet card keeps its card2 disc; in a group on a sheet it steps off', (t) async {
    Color discOf(WidgetTester t) {
      final box = t.widget<Container>(find.descendant(of: find.byType(RowIcon), matching: find.byType(Container)).first);
      return (box.decoration! as BoxDecoration).color!;
    }

    await t.pumpWidget(
      harness(
        screen: const SheetSurfaceScope(
          child: Scaffold(body: Card(child: ListRow(title: 'Row', leading: RowIcon(Icons.add)))),
        ),
        brightness: Brightness.light,
      ),
    );
    final plain = discOf(t);
    await t.pumpWidget(
      harness(
        screen: const SheetSurfaceScope(
          child: Scaffold(
            body: GroupedSection(children: [ListRow(title: 'Row', leading: RowIcon(Icons.add))]),
          ),
        ),
        brightness: Brightness.light,
      ),
    );
    final grouped = discOf(t);
    final c = t.element(find.byType(RowIcon)).colors;
    expect(plain, c.card2);
    expect(grouped, c.card);
  });

  testWidgets('ModalCloseButton: the first content sits 16 under the X glass in a real AppBar', (t) async {
    late double top;
    await t.pumpWidget(
      harness(
        screen: Builder(
          builder: (context) {
            top = ModalCloseButton.contentTopOf(context);
            return Scaffold(
              appBar: AppBar(
                leadingWidth: ModalCloseButton.leadingWidth,
                leading: ModalCloseButton(onPressed: () {}),
                title: const Text('Bank apps'),
              ),
              body: Padding(padding: EdgeInsets.only(top: top), child: const Text('First content', key: Key('first'))),
            );
          },
        ),
        brightness: Brightness.light,
      ),
    );
    await t.pumpAndSettle();
    final x = t.getRect(find.descendant(of: find.byType(ModalCloseButton), matching: find.byType(IconButton)));
    expect(x.left, AppSpace.gutter);
    expect(x.height, 48);
    expect(t.getRect(find.byKey(const Key('first'))).top - x.bottom, AppSpace.gutter);
  });

  testWidgets('a switch row with a subtitle at 2x text matches its skeleton', (t) async {
    Future<double> height(Widget w) async {
      await t.pumpWidget(harness(screen: Scaffold(body: Align(alignment: Alignment.topLeft, child: w)), brightness: Brightness.light, textScale: 2));
      await t.pumpAndSettle();
      return t.getSize(find.byType(w.runtimeType)).height;
    }

    final real = await height(
      ListRow(title: 'Bills due', subtitle: 'Before they are due', trailing: Switch(value: true, onChanged: (_) {})),
    );
    final skeleton = await height(
      const SkeletonSettingsRow(
        SkeletonRowSpec('Bills due', subtitle: 'Before they are due', trailingWidth: SkeletonRowSpec.switchWidth),
      ),
    );
    expect(skeleton, real);
  });
}

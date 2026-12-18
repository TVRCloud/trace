import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/shared/skeleton.dart';
import 'package:trace_money/shared/widgets/section_widgets.dart';
import 'package:trace_money/theme/app_theme.dart';

import 'helpers/fonts.dart';

/// A section header never breaks a word of its title, and its skeleton is as tall as it, at 1x and 2x text.

Future<void> _pump(WidgetTester t, Widget w, double scale) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(360, 1600);
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.light),
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale), disableAnimations: true),
        child: Scaffold(
          body: SingleChildScrollView(child: SizedBox(width: 360, child: KeyedSubtree(key: const Key('subject'), child: w))),
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(loadRealFonts);

  testWidgets('"Accounts" with "See all" stays on one line at 200% text', (t) async {
    await _pump(t, SectionHeader('Accounts', actionLabel: 'See all', onAction: () {}), 2.0);
    final style = Theme.of(t.element(find.byKey(const Key('subject')))).textTheme.titleLarge!;
    final oneLine = TextPainter(
      text: TextSpan(text: 'Accounts', style: style),
      textDirection: TextDirection.ltr,
      textScaler: const TextScaler.linear(kSectionTitleCap),
    )..layout();
    final rendered = t.getSize(find.text('Accounts'));
    expect(rendered.height, closeTo(oneLine.height, 1), reason: 'title wrapped: ${rendered.height} vs ${oneLine.height}');
    // The action sits under the title, still a 48 dp target.
    final title = t.getRect(find.text('Accounts'));
    final action = t.getRect(find.byType(TextButton));
    expect(t.getRect(find.text('See all')).top, greaterThanOrEqualTo(title.bottom - 1));
    // The link line is under the title; its box is still a full 48 dp target.
    expect(action.height, greaterThanOrEqualTo(48));
  });

  testWidgets('stacked under the title at 200%, "See all" starts at the title\'s left edge and stays a 48 dp target', (t) async {
    await _pump(t, SectionHeader('Accounts', actionLabel: 'See all', onAction: () {}), 2.0);
    expect(t.getRect(find.text('See all')).left, closeTo(t.getRect(find.text('Accounts')).left, 0.5));
    expect(t.getRect(find.byType(TextButton)).height, greaterThanOrEqualTo(48));
    expect(t.getRect(find.byType(TextButton)).width, greaterThanOrEqualTo(48));
  });

  testWidgets('the "See all" link keeps a 48 dp touch area without making the row taller', (t) async {
    var taps = 0;
    await _pump(t, SectionHeader('Accounts', actionLabel: 'See all', onAction: () => taps++), 1.0);
    final withLink = t.getSize(find.byKey(const Key('subject'))).height;
    await _pump(t, const SectionHeader('Accounts'), 1.0);
    expect(withLink, closeTo(t.getSize(find.byKey(const Key('subject'))).height, 0.5));
    await _pump(t, SectionHeader('Accounts', actionLabel: 'See all', onAction: () => taps++), 1.0);
    final r = t.getRect(find.byType(TextButton));
    expect(r.height, closeTo(48, 0.5));
    // Above and below the title line, inside the 48 dp box, outside the row's own height.
    await t.tapAt(Offset(r.center.dx, r.top + 2));
    expect(taps, 1, reason: 'top edge');
    await t.tapAt(Offset(r.center.dx, r.bottom - 6));
    expect(taps, 2, reason: 'bottom edge');
  });

  testWidgets('the "See all" link is at least 48 dp tall to TalkBack, beside and under the title', (t) async {
    final handle = t.ensureSemantics();
    for (final scale in [1.0, 2.0]) {
      // Content under the header: a scroll view clips semantics to what it holds.
      await _pump(
        t,
        Column(children: [SectionHeader('Accounts', actionLabel: 'See all', onAction: () {}), const SizedBox(height: 100)]),
        scale,
      );
      final node = t.getSemantics(find.bySemanticsLabel('See all'));
      expect(node.rect.height, greaterThanOrEqualTo(48), reason: 'at ${scale}x');
    }
    handle.dispose();
  });

  for (final scale in [1.0, 2.0]) {
    for (final action in [false, true]) {
      testWidgets('skeleton header matches the real one, action $action, ${scale}x', (t) async {
        await _pump(t, SectionHeader('Accounts', actionLabel: action ? 'See all' : null, onAction: () {}), scale);
        final real = t.getSize(find.byKey(const Key('subject'))).height;
        await _pump(t, SkeletonSectionHeader(action: action), scale);
        final sk = t.getSize(find.byKey(const Key('subject'))).height;
        expect(sk, closeTo(real, 1), reason: 'real $real, skeleton $sk');
      });
    }
  }
}

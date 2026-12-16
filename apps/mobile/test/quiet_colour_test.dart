import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:trace_money/shared/premium.dart';
import 'package:trace_money/shared/widgets/rows.dart';
import 'package:trace_money/shared/widgets/section_widgets.dart';
import 'package:trace_money/shared/widgets/tiles.dart';
import 'package:trace_money/theme/app_theme.dart';
import 'package:trace_money/theme/tokens.dart';

import 'helpers/fonts.dart';

/// Colour only where it means something (audit K1, K2, K3): neutral icon chips, a solid hero surface, ink links.
Future<AppColors> _pump(WidgetTester t, Widget w, {Brightness b = Brightness.light}) async {
  final theme = buildTheme(b);
  await t.pumpWidget(MaterialApp(theme: theme, home: Scaffold(body: Center(child: w))));
  return theme.extension<AppColors>()!;
}

BoxDecoration _disc(WidgetTester t, Finder inside) =>
    t.widget<Container>(find.descendant(of: inside, matching: find.byType(Container)).first).decoration! as BoxDecoration;

void main() {
  setUpAll(loadRealFonts);

  for (final b in Brightness.values) {
    testWidgets('RowIcon is neutral whatever colour it is given (${b.name})', (t) async {
      final c = await _pump(t, const RowIcon(LucideIcons.bell, color: RowColors.purple), b: b);
      expect(_disc(t, find.byType(RowIcon)).color, c.card2);
      expect(t.widget<Icon>(find.byType(Icon)).color, c.ink2);
    });

    testWidgets('RowIcon.tinted and meaningful draw the colour (${b.name})', (t) async {
      await _pump(t, const RowIcon.tinted(LucideIcons.bell, color: RowColors.red), b: b);
      expect(_disc(t, find.byType(RowIcon)).color, isNot(const Color(0x00000000)));
      expect(_disc(t, find.byType(RowIcon)).color, RowColors.red.withValues(alpha: b == Brightness.light ? 0.16 : 0.2));
      await _pump(t, const RowIcon(LucideIcons.bell, color: RowColors.green, meaningful: true), b: b);
      expect(_disc(t, find.byType(RowIcon)).color, RowColors.green.withValues(alpha: b == Brightness.light ? 0.16 : 0.2));
    });
  }

  testWidgets('TileIcon ignores tint and brand unless meaningful', (t) async {
    final c = await _pump(t, const TileIcon(LucideIcons.landmark, tint: RowColors.blue, brand: true));
    final d = _disc(t, find.byType(TileIcon));
    expect(d.color, c.card2);
    expect(d.gradient, isNull);
    expect(t.widget<Icon>(find.byType(Icon)).color, c.ink2);
    await _pump(t, const TileIcon(LucideIcons.landmark, tint: RowColors.blue, meaningful: true));
    expect(_disc(t, find.byType(TileIcon)).color, RowColors.blue.withValues(alpha: 0.14));
  });

  testWidgets('SectionHeader action is ink at 500 with a trailing chevron, not the ember', (t) async {
    final c = await _pump(t, SectionHeader('Recent', actionLabel: 'See all', onAction: () {}));
    final s = t.widget<Text>(find.text('See all')).style!;
    expect(s.color, c.ink);
    expect(s.color, isNot(c.link));
    expect(s.fontWeight, FontWeight.w500);
    final chevron = t.widget<Icon>(find.byKey(const ValueKey('sectionActionChevron')));
    expect(chevron.icon, LucideIcons.chevronRight);
    expect(chevron.color, c.ink);
  });

  testWidgets('SectionHeader chevron grows with the text size', (t) async {
    final theme = buildTheme(Brightness.light);
    await t.pumpWidget(MaterialApp(
      theme: theme,
      builder: (ctx, child) => MediaQuery(data: MediaQuery.of(ctx).copyWith(textScaler: const TextScaler.linear(1.5)), child: child!),
      home: Scaffold(body: SectionHeader('Recent', actionLabel: 'See all', onAction: () {})),
    ));
    expect(t.widget<Icon>(find.byKey(const ValueKey('sectionActionChevron'))).size, 24);
  });

  for (final b in Brightness.values) {
    testWidgets('HeroCard is one solid surface, no gradient, even with a tint (${b.name})', (t) async {
      // ignore: avoid_redundant_argument_values
      final c = await _pump(t, const HeroCard(tint: HeroTint.home, child: SizedBox(width: 100, height: 60)), b: b);
      final deco = t.widgetList<DecoratedBox>(find.descendant(of: find.byType(HeroCard), matching: find.byType(DecoratedBox))).first.decoration as ShapeDecoration;
      expect(deco.gradient, isNull);
      expect(deco.color, c.heroSurface);
      expect(c.heroHomeStart, c.heroHomeEnd);
      expect(c.heroPlanStart, c.heroPlanEnd);
      expect(c.heroSurface2, c.heroSurface);
    });
  }

  testWidgets('Slab draws no corner glow unless glow is true', (t) async {
    int washes() => t.widgetList<DecoratedBox>(find.descendant(of: find.byType(Slab), matching: find.byType(DecoratedBox))).where((d) {
          final x = d.decoration;
          return x is BoxDecoration && x.gradient is RadialGradient;
        }).length;
    await _pump(t, const Slab(tint: RowColors.red, child: SizedBox(width: 80, height: 40)));
    expect(washes(), 0);
    await _pump(t, const Slab(tint: RowColors.red, glow: true, child: SizedBox(width: 80, height: 40)));
    expect(washes(), 1);
  });
}

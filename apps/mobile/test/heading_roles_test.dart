import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/shared/widgets/rows.dart';
import 'package:trace_money/shared/widgets/section_widgets.dart';
import 'package:trace_money/shared/widgets/time_labels.dart';
import 'package:trace_money/theme/app_theme.dart';
import 'package:trace_money/theme/tokens.dart';

import 'helpers/fonts.dart';

/// Two heading roles only: the section title (`titleLarge`, 20/500 ink) and the group label (`labelMedium`, 13/500
/// ink2, above an inset grouped list; day headers use it too).
Future<ThemeData> _pump(WidgetTester t, Widget w) async {
  final theme = buildTheme(Brightness.light);
  await t.pumpWidget(MaterialApp(theme: theme, home: Scaffold(body: SingleChildScrollView(child: w))));
  return theme;
}

TextStyle _styleOf(WidgetTester t, String text) => t.widget<Text>(find.text(text)).style!;

void main() {
  setUpAll(loadRealFonts);

  testWidgets('SectionHeader is titleLarge, w500', (t) async {
    final theme = await _pump(t, const SectionHeader('Top categories'));
    final s = _styleOf(t, 'Top categories');
    expect(s.fontSize, theme.textTheme.titleLarge!.fontSize);
    expect(s.fontWeight, FontWeight.w500);
    expect(s.color, theme.textTheme.titleLarge!.color);
  });

  testWidgets('GroupedSection header is labelMedium (13/500) in ink2', (t) async {
    final theme = await _pump(t, const GroupedSection(header: 'Security', children: [SizedBox(height: 48)]));
    final s = _styleOf(t, 'Security');
    expect(s.fontSize, 13);
    expect(s.fontWeight, FontWeight.w500);
    expect(s.color, theme.extension<AppColors>()!.ink2);
  });

  testWidgets('DayHeader and its total use the group label style', (t) async {
    final theme = await _pump(t, const DayHeader('Today', trailing: '−₹420'));
    for (final text in ['Today', '−₹420']) {
      final s = _styleOf(t, text);
      expect(s.fontSize, 13, reason: text);
      expect(s.fontWeight, FontWeight.w500, reason: text);
      expect(s.color, theme.extension<AppColors>()!.ink2, reason: text);
    }
  });
}

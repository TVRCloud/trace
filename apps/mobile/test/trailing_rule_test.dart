import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/recurring_api.dart';
import 'package:trace_money/features/recurring/recurring_row.dart';
import 'package:trace_money/shared/widgets/rows.dart';
import 'package:trace_money/theme/app_theme.dart';

import 'helpers/fonts.dart';

/// The one trailing rule (spacing group 5): a trailing part takes at most 40% of the row, never squeezes the text into
/// split words, and the row still answers intrinsic sizes.

RecurringSeries _bill(int amount) => RecurringSeries.fromJson({
  'id': 'b',
  'type': 'expense',
  'amount': amount,
  'accountId': 'acc1',
  'toAccountId': null,
  'categoryId': null,
  'payee': 'Netflix',
  'note': null,
  'every': 1,
  'unit': 'month',
  'startDate': '2026-01-01',
  'endDate': null,
  'nextDue': '2026-12-23',
  'autoPost': false,
  'paused': false,
});

Widget _app(Widget child, {required double width, double scale = 1}) => MaterialApp(
  theme: buildTheme(Brightness.light),
  home: MediaQuery(
    data: MediaQueryData(size: Size(width, 800), textScaler: TextScaler.linear(scale), disableAnimations: true),
    child: Scaffold(body: Align(alignment: Alignment.topLeft, child: SizedBox(width: width, child: child))),
  ),
);

void main() {
  setUpAll(loadRealFonts);

  group('wrapAtDots', () {
    test('breaks a host after its dots only', () {
      expect(wrapAtDots('money.example.com.'), 'money.\u200Bexample.\u200Bcom.');
    });
    test('leaves numbers and versions alone', () {
      expect(wrapAtDots('Version 2.5'), 'Version 2.5');
      expect(wrapAtDots('v1.2.3'), 'v1.2.3');
      expect(wrapAtDots('Add 3.50 to 1.2'), 'Add 3.50 to 1.2');
    });
    test('leaves a sentence end alone', () {
      expect(wrapAtDots('Done. Next step'), 'Done. Next step');
    });
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('a long Bills amount at 1x on $width wide keeps the name and overflows nothing', (t) async {
      await t.pumpWidget(
        _app(
          RecurringRow(
            series: _bill(12345678900),
            categories: const [],
            today: '2026-12-18',
            hidden: false,
            onTap: () {},
          ),
          width: width,
        ),
      );
      expect(t.takeException(), isNull);
      expect(find.text('Netflix'), findsOneWidget);
      expect(find.textContaining('56,789.00'), findsOneWidget);
      // The name is not cut: its whole word is on one line.
      expect(t.getSize(find.text('Netflix')).height, lessThan(30));
    });

    testWidgets('a short Bills amount sits beside the name on $width wide', (t) async {
      await t.pumpWidget(
        _app(
          RecurringRow(series: _bill(99900), categories: const [], today: '2026-12-18', hidden: false, onTap: () {}),
          width: width,
        ),
      );
      expect(t.takeException(), isNull);
      final name = t.getTopLeft(find.text('Netflix'));
      final amount = t.getTopLeft(find.textContaining('999.00'));
      expect(amount.dy, name.dy);
      expect(amount.dx, greaterThan(name.dx));
    });
  }

  testWidgets('ListRow with a value and a chevron works inside IntrinsicHeight', (t) async {
    await t.pumpWidget(
      _app(
        const IntrinsicHeight(
          child: ListRow(title: 'Email', value: 'someone.long@example.com', chevron: true),
        ),
        width: 320,
      ),
    );
    expect(t.takeException(), isNull);
  });

  for (final width in [360.0, 390.0]) {
    testWidgets('a short value is not cut while the row has room on $width wide', (t) async {
      await t.pumpWidget(_app(const ListRow(title: 'Theme', value: 'Match system', chevron: true), width: width));
      expect(t.takeException(), isNull);
      final box = t.renderObject<RenderParagraph>(find.text('Match system'));
      expect(box.didExceedMaxLines, isFalse);
      // Full natural width: laid out with no limit it is no wider than it is.
      final natural = (TextPainter(text: box.text, textDirection: TextDirection.ltr)..layout()).width;
      expect(box.size.width, closeTo(natural, 0.5));
    });
  }

  testWidgets('a long email is still cut at 40% of the row', (t) async {
    await t.pumpWidget(
      _app(const ListRow(title: 'Email', value: 'someone.long.address@example.com', chevron: true), width: 360),
    );
    final box = t.renderObject<RenderParagraph>(find.text('someone.long.address@example.com'));
    expect(box.didExceedMaxLines, isTrue);
    expect(box.size.width, lessThanOrEqualTo(360 * ListRow.trailingShare));
  });

  testWidgets('ListRow value never takes over 40% of the row', (t) async {
    await t.pumpWidget(
      _app(const ListRow(title: 'Time zone', value: 'A very long place name (Asia)', chevron: true), width: 320),
    );
    expect(t.takeException(), isNull);
    expect(t.getSize(find.text('A very long place name (Asia)')).width, lessThanOrEqualTo(320 * ListRow.trailingShare));
  });
}

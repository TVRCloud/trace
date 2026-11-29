import 'dart:io';

import 'package:trace_money/features/design_system/design_system_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/harness.dart';

/// Keeps the design system the single source of truth: colours are defined
/// in `lib/theme/tokens.dart` only. A raw `Color(0x...)` anywhere else means
/// a value that the design-system screen and a token change would miss.
void main() {
  test('no raw colour literals outside theme/tokens.dart', () {
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      final path = f.path.replaceAll('\\', '/');
      if (!path.endsWith('.dart') || path.endsWith('.g.dart') || path.endsWith('.freezed.dart')) continue;
      if (path == 'lib/theme/tokens.dart') continue;
      final lines = f.readAsLinesSync();
      for (final (i, line) in lines.indexed) {
        if (line.contains('Color(0x')) offenders.add('$path:${i + 1}: ${line.trim()}');
      }
    }
    expect(offenders, isEmpty, reason: 'Move these into theme/tokens.dart:\n${offenders.join('\n')}');
  });

  // The gallery shows a looping skeleton, so it never "settles": pump a fixed time.
  for (final b in Brightness.values) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('design system screen renders without overflow · ${b.name} · text x$scale', (tester) async {
        usePhone(tester);
        await tester.pumpWidget(harness(screen: const DesignSystemScreen(), brightness: b, textScale: scale));
        await tester.pump(const Duration(milliseconds: 600));
        expect(tester.takeException(), isNull);
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -6000));
        await tester.pump(const Duration(milliseconds: 600));
        expect(tester.takeException(), isNull);
      });
    }
  }
}

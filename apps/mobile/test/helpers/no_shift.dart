import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Layout-shift checks for loading screens (`docs/guidelines/states.md`, Layout never shifts).
///
/// A screen is steady when the things that sit below its loading regions (a later section, a footer, a key
/// widget) stay at the same y from the first frame, through the 300 ms invisible skeleton and the shown skeleton,
/// to the loaded data. Give those widgets a `Key`, then:
///
/// ```dart
/// testWidgets('plan does not shift', (t) async {
///   final month = Completer<MonthData>();
///   final extra = Completer<Extra>();
///   await expectNoShift(
///     t,
///     build: () => ProviderScope(overrides: [...], child: const MaterialApp(home: PlanScreen())),
///     keys: const [Key('planSplit'), Key('planFooter')],
///     resolve: () async {
///       month.complete(fixtureMonth);
///       await t.pump();
///       extra.complete(fixtureExtra);
///     },
///     textScale: 2,
///   );
/// });
/// ```
///
/// A key that is missing at any checkpoint fails too (a section that is not there yet will pop in and push the rest).
/// For finer control (a check after each provider resolves) use [ShiftProbe] directly.
Future<void> expectNoShift(
  WidgetTester t, {
  required Widget Function() build,
  required List<Key> keys,
  required Future<void> Function() resolve,
  double textScale = 1,
  double tolerance = 0.5,
}) async {
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.pumpWidget(build());
  final probe = ShiftProbe(t, keys)..record('first frame');
  await t.pump(const Duration(milliseconds: 350));
  probe.record('350 ms (skeleton shown)');
  await resolve();
  await t.pump();
  probe.record('resolved');
  // Past the 500 ms the skeleton is held, and any fades.
  await t.pump(const Duration(seconds: 1));
  await t.pump(const Duration(seconds: 1));
  probe.record('settled');
  probe.expectStable(tolerance: tolerance);
}

/// Records the top of keyed widgets at named moments and compares them.
class ShiftProbe {
  ShiftProbe(this.tester, this.keys);
  final WidgetTester tester;
  final List<Key> keys;

  /// Per key, the recorded `(moment, dy)`; dy is null when the widget was not on screen.
  final Map<Key, List<(String, double?)>> samples = {};

  void record(String moment) {
    for (final k in keys) {
      final f = find.byKey(k);
      final dy = f.evaluate().length == 1 ? tester.getTopLeft(f).dy : null;
      (samples[k] ??= []).add((moment, dy));
    }
  }

  /// What moved: one line per key that is missing or differs from its first sample by more than [tolerance].
  List<String> problems({double tolerance = 0.5}) => shiftProblems(samples, tolerance: tolerance);

  void expectStable({double tolerance = 0.5}) {
    final p = problems(tolerance: tolerance);
    if (p.isNotEmpty) fail('Layout shifted while loading:\n${p.join('\n')}');
  }
}

/// The compare behind [ShiftProbe.problems]: every sample of a key must exist and equal its first, within [tolerance].
List<String> shiftProblems(Map<Key, List<(String, double?)>> samples, {double tolerance = 0.5}) {
  final out = <String>[];
  samples.forEach((key, list) {
    final first = list.first.$2;
    for (final (moment, dy) in list) {
      if (dy == null) {
        out.add('$key is not on screen at "$moment" (a section that pops in pushes what is below it)');
      } else if (first != null && (dy - first).abs() > tolerance) {
        out.add('$key moved from y=${first.toStringAsFixed(1)} to y=${dy.toStringAsFixed(1)} at "$moment"');
      }
    }
  });
  return out;
}

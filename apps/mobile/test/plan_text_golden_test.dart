// The plan's sentences must read the same on the phone and the web. `packages/shared/src/plan-text-golden.json` holds
// the expected output of the web's functions (checked there by plan-text-golden.test.ts); each case is run here
// through `lib/core/plan_text.dart`. A new `fn` in the file fails until it is mapped below.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/models.dart' show SplitPercent;
import 'package:trace_money/core/api/plan_api.dart';
import 'package:trace_money/core/money.dart';
import 'package:trace_money/core/plan_text.dart';

/// A JSON value as it comes from the golden: ints stay ints, numbers in sentences are whole paise.
int _i(Object? v) => (v as num).toInt();
int? _in(Object? v) => v == null ? null : _i(v);

SplitPercent _split(Object? v) {
  final m = v as Map;
  return SplitPercent(needs: _i(m['needs']), wants: _i(m['wants']), savings: _i(m['savings']));
}

Object? _confidenceLine(List a) {
  final r = confidenceLine(PlanConfidence.fromJson(a[0]), partialFrom: a.length > 1 ? a[1] as String? : null);
  if (r == null) return null;
  return {
    'text': r.text,
    'to': switch (r.to) {
      ConfidenceTarget.review => '/review',
      ConfidenceTarget.categories => '/categories',
      ConfidenceTarget.none => null,
    },
  };
}

/// Each web function name to the Dart one, taking the golden's positional `args`.
final Map<String, Object? Function(List a)> _fns = {
  'dayMonth': (a) => dayMonth(a[0] as String),
  'leftCaption': (a) => leftCaption(_i(a[0]), a[1] as String?),
  'perDayText': (a) => perDayText(_in(a[0]), _i(a[1])),
  'nextMonthText': (a) => nextMonthText(_i(a[0])),
  'basisText': (a) => basisText(PlanBasis.parse(a[0])),
  'confidenceLine': _confidenceLine,
  'wantsLine': (a) => wantsLine(target: _i((a[0] as Map)['target']), spent: _i((a[0] as Map)['spent'])),
  'wantsPaceText': (a) => wantsPaceText(ahead: _in((a[0] as Map)['ahead'])),
  'savingsText': (a) {
    final m = a[0] as Map;
    return savingsText(target: _i(m['target']), saved: _i(m['saved']), reached: m['reached'] == true);
  },
  'overTargetText': (a) => overTargetText(a[0] as String, inBudgets: _i(a[1]), target: _i(a[2]), percent: _i(a[3])),
  'weeklySplitText': (a) {
    final m = a[0] as Map;
    return weeklySplitText(
      needs: _i(m['needs']),
      wants: _i(m['wants']),
      wantsShare: _in(m['wantsShare']),
      wantsPlan: _in(m['planWants']),
    );
  },
  'monthEndText': (a) => monthEndText(a[0] as String, _i(a[1])),
  'monthEndToAsk': (a) => monthEndToAsk(a[0] as String, a[1] as String?),
  'splitLabel': (a) => splitLabel(_split(a[0])),
  'splitChoiceOf': (a) => splitChoiceOf(a[0] == null ? null : _split(a[0])),
  'splitAmounts': (a) {
    final r = splitAmounts(_i(a[0]), _split(a[1]));
    return {'needs': r.needs, 'wants': r.wants, 'savings': r.savings};
  },
  'shortList': (a) => shortList((a[0] as List).cast<String>(), a.length > 1 ? _i(a[1]) : 2),
  'cardDueLines': (a) => cardDueLines([
    for (final c in (a[0] as List).cast<Map>())
      PlanCardDue(name: c['name'] as String, owed: _i(c['owed']), dueDate: c['dueDate'] as String?),
  ]),
  'leftInBudgets': (a) => MoneyPlan.fromJson(a[0]).leftInBudgets,
  'breakdownLines': (a) {
    final names = (a[1] as Map).cast<String, String>();
    final lines = breakdownLines(MoneyPlan.fromJson(a[0]), (id) => names[id] ?? 'Category');
    return [
      for (final l in lines) {'key': l.key, 'label': l.label, 'amount': l.amount, 'minus': l.minus, 'detail': l.detail},
    ];
  },
  // No Dart function of their own: the screens inline these, so the same expression is checked here.
  'leftFigure': (a) => {'amount': formatRupees(_i(a[0]).abs()), 'over': _i(a[0]) < 0},
  'barPercent': (a) => (barFill(_i(a[0]), _i(a[1])) * 100).round(),
};

void main() {
  final golden = jsonDecode(File('../../packages/shared/src/plan-text-golden.json').readAsStringSync()) as Map;
  final cases = (golden['cases'] as List).cast<Map>();

  test('every function in the golden is mapped to Dart', () {
    final unmapped = {for (final c in cases) c['fn'] as String}.difference(_fns.keys.toSet());
    expect(unmapped, isEmpty, reason: 'map these web functions in plan_text_golden_test.dart');
  });

  for (final (i, c) in cases.indexed) {
    final fn = c['fn'] as String;
    final shown = jsonEncode(c['args']);
    test('$fn #$i ${shown.length > 70 ? shown.substring(0, 70) : shown}', () {
      final run = _fns[fn];
      if (run == null) fail('$fn is not mapped');
      final got = run((c['args'] as List).cast<Object?>());
      // Round trip through JSON so records, ints and nulls compare like the golden's.
      expect(jsonDecode(jsonEncode(got)), c['expected']);
    });
  }
}

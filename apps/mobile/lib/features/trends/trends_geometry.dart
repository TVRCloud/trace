import 'dart:math' as math;
import 'dart:ui';

import '../../core/api/trends_api.dart';

/// Where one period's bar and its parts sit. Pure numbers: the painter draws them and the tests check them.
class TrendBar {
  const TrendBar({
    required this.index,
    required this.slot,
    required this.bar,
    required this.needs,
    required this.wants,
    required this.unsorted,
    required this.saved,
    required this.incomeY,
  });

  final int index;

  /// The whole column this period owns (full chart height): what a tap lands on.
  final Rect slot;

  /// The stack's outline (zero height when the period has nothing).
  final Rect bar;

  /// Bottom to top: needs, not sorted, wants, saved (not sorted never touches saved when split). Zero-height rects for a part with no money.
  final Rect needs;
  final Rect wants;
  final Rect unsorted;
  final Rect saved;

  /// Height of the income tick.
  final double incomeY;
}

/// The chart's geometry for [size].
class TrendLayout {
  const TrendLayout({required this.bars, required this.baseline, required this.top, required this.tickHalfWidth});
  final List<TrendBar> bars;

  /// The flat line the bars stand on.
  final double baseline;

  /// The highest a bar or tick may reach.
  final double top;

  /// Half the income tick's width (a little wider than the bar).
  final double tickHalfWidth;

  /// The bar whose column holds [dx] (clamped to the ends), or null with no bars.
  int? hit(double dx) {
    if (bars.isEmpty) return null;
    for (final b in bars) {
      if (dx < b.slot.right) return b.index;
    }
    return bars.last.index;
  }
}

double _floor0(int v) => v < 0 ? 0 : v.toDouble();

/// The biggest stack or income among [periods] in paise, never below 1 (a chart of nothing divides by it).
int trendMax(List<TrendsPeriod> periods) {
  var m = 1;
  for (final p in periods) {
    final stack = _floor0(p.needs) + _floor0(p.wants) + _floor0(p.unsorted) + _floor0(p.saved);
    m = math.max(m, math.max(stack.toInt(), p.income));
  }
  return m;
}

/// Lays out one stacked bar per period, oldest on the left, in equal columns. Stacked from the baseline up: needs,
/// not sorted, wants, saved. A part with no money (or negative, refunds bigger than the spend) has no height.
/// [progress] (0 to 1) grows the bars from the baseline. With [split] false the whole spend is one part.
TrendLayout layoutTrendBars({
  required Size size,
  required List<TrendsPeriod> periods,
  bool split = true,
  double progress = 1,
  double topPad = 6,
  double maxBarWidth = 48,
  double minBarWidth = 3,
}) {
  final n = periods.length;
  final baseline = size.height;
  final top = math.min(topPad, size.height);
  final room = math.max(0.0, baseline - top);
  final max = trendMax(periods);
  final slotW = n == 0 ? 0.0 : size.width / n;
  // About two thirds of the column, with a bigger gap when there are few bars.
  final barW = math.max(math.min(slotW * 0.62, maxBarWidth), math.min(minBarWidth, slotW));
  final p = progress.clamp(0.0, 1.0);

  double h(int v) => room * _floor0(v) / max * p;

  final bars = <TrendBar>[];
  for (var i = 0; i < n; i++) {
    final period = periods[i];
    final left = slotW * i + (slotW - barW) / 2;
    var y = baseline;
    Rect part(int v) {
      final height = h(v);
      final r = Rect.fromLTRB(left, y - height, left + barW, y);
      y -= height;
      return r;
    }

    final needs = split ? part(period.needs) : part(0);
    final unsorted = split ? part(period.unsorted) : part(period.spent);
    final wants = split ? part(period.wants) : part(0);
    final saved = part(period.saved);
    bars.add(
      TrendBar(
        index: i,
        slot: Rect.fromLTRB(slotW * i, 0, slotW * (i + 1), baseline),
        bar: Rect.fromLTRB(left, y, left + barW, baseline),
        needs: needs,
        wants: wants,
        unsorted: unsorted,
        saved: saved,
        incomeY: baseline - h(period.income),
      ),
    );
  }
  return TrendLayout(bars: bars, baseline: baseline, top: top, tickHalfWidth: math.min(barW / 2 + 3, slotW / 2));
}

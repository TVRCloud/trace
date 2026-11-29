import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/accounts_api.dart';
import '../../core/api/net_worth_api.dart';
import '../../core/money.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../net_worth/net_worth_chart.dart' show chartBounds, chartXs;
import '../net_worth/net_worth_screen.dart' show changeText;

/// The kinds the split bar under the net worth figure is made of. Fixed
/// order, so a part keeps its place and colour when the numbers move.
enum SplitKind {
  cash('Cash and bank'),
  savings('Savings'),
  investments('Investments'),
  other('Other assets'),
  owed('Owed');

  const SplitKind(this.label);
  final String label;
}

/// One part of the split, in paise (always zero or more; "owed" is what is owed).
class SplitPart {
  const SplitPart(this.kind, this.amount);
  final SplitKind kind;
  final int amount;
}

List<SplitPart> _parts(Map<SplitKind, int> sums) => [
  for (final k in SplitKind.values)
    if ((sums[k] ?? 0) > 0) SplitPart(k, sums[k]!),
];

/// The split from the server's net worth breakdown: bank, cash and wallets are
/// cash and bank; savings; investment accounts and holdings are investments;
/// everything else owned (things added by hand, money lent) is "other"; the
/// liabilities total is owed.
List<SplitPart> splitFromWorth(NetWorth w) {
  final sums = <SplitKind, int>{};
  for (final r in w.assetRows) {
    final k = switch (r.key) {
      'bank' || 'cash' || 'wallet' => SplitKind.cash,
      'savings' => SplitKind.savings,
      'investment' || 'holdings' => SplitKind.investments,
      _ => SplitKind.other,
    };
    sums[k] = (sums[k] ?? 0) + math.max(0, r.amount);
  }
  sums[SplitKind.owed] = math.max(0, w.liabilities);
  return _parts(sums);
}

/// The split from the accounts alone (an older server with no net worth
/// route, or while it loads). Anything below zero is owed.
List<SplitPart> splitFromAccounts(List<ManagedAccount> active) {
  final sums = <SplitKind, int>{};
  for (final a in active) {
    final k = a.balance < 0
        ? SplitKind.owed
        : switch (a.type) {
            'savings' => SplitKind.savings,
            'investment' => SplitKind.investments,
            _ => SplitKind.cash,
          };
    sums[k] = (sums[k] ?? 0) + a.balance.abs();
  }
  return _parts(sums);
}

/// The Accounts hero, on the ledger page: what you own minus what you owe,
/// counting up; the change over the picked range in words; a small trend line;
/// the range switch; and a thin bar of what the figure is made of, with a
/// legend that carries every amount in text. Tapping it opens Net worth.
///
/// [worth] is null when the server has no net worth (an older server) or it
/// is still loading: the figure and split then come from the accounts and the
/// trend, change and range switch are left out.
class AccountsHero extends StatelessWidget {
  const AccountsHero({
    super.key,
    required this.net,
    required this.parts,
    required this.hidden,
    required this.range,
    required this.onRange,
    required this.onTap,
    this.worth,
    this.reloading = false,
  });

  final int net;
  final List<SplitPart> parts;
  final bool hidden;
  final NetWorth? worth;
  final NetWorthRange range;
  final ValueChanged<NetWorthRange> onRange;
  final VoidCallback onTap;

  /// A new range is loading: the old figures stay, dimmed.
  final bool reloading;

  @override
  Widget build(BuildContext context) {
    final w = worth;
    final label = hidden ? 'Net worth hidden' : 'Net worth ${spokenPaise(net)}';
    final change = w == null ? null : speakBaseSign(changeText(w.change, range, hidden: hidden));
    return HeroCard(
      onTap: onTap,
      semanticLabel: [label, ?change, 'Opens net worth'].join('. '),
      child: _Body(
        net: net,
        parts: parts,
        hidden: hidden,
        worth: w,
        range: range,
        onRange: onRange,
        reloading: reloading,
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.net,
    required this.parts,
    required this.hidden,
    required this.worth,
    required this.range,
    required this.onRange,
    required this.reloading,
  });
  final int net;
  final List<SplitPart> parts;
  final bool hidden;
  final NetWorth? worth;
  final NetWorthRange range;
  final ValueChanged<NetWorthRange> onRange;
  final bool reloading;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final big = displayMoney(context, size: 48, color: net < 0 ? c.expense : c.ink);
    final w = worth;
    final mask = hiddenMoney();

    final figure = ExcludeSemantics(
      child: SizedBox(
        height: big.fontSize! * 1.12 * scale.clamp(1.0, 1.5),
        child: HeroFigure(text: mask, paise: hidden ? null : net, format: formatRupees, style: big),
      ),
    );

    return AnimatedOpacity(
      opacity: reloading ? 0.6 : 1,
      duration: Motion.of(context, Motion.fast),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: ExcludeSemantics(
                  child: Text('Net worth', style: t.titleSmall?.copyWith(color: c.ink2)),
                ),
              ),
              // Says the page opens somewhere; the label stays plain.
              Icon(LucideIcons.chevronRight, size: 18, color: c.ink3),
            ],
          ),
          const SizedBox(height: AppSpace.s),
          figure,
          const SizedBox(height: AppSpace.xs),
          ExcludeSemantics(child: _Change(worth: w, range: range, hidden: hidden)),
          if (w != null && w.history.length > 1) ...[
            const SizedBox(height: AppSpace.m),
            ExcludeSemantics(
              child: SizedBox(
                height: 56,
                child: _Sparkline(points: w.history, range: range, color: c.hero, glow: c.hero),
              ),
            ),
          ],
          if (w != null) ...[
            const SizedBox(height: AppSpace.m),
            SegmentedPills<NetWorthRange>(
              values: NetWorthRange.values,
              labelOf: rangeLabel,
              selected: range,
              onChanged: onRange,
            ),
          ],
          if (parts.isNotEmpty) ...[
            const SizedBox(height: AppSpace.l),
            ExcludeSemantics(child: _SplitBar(parts: parts)),
            const SizedBox(height: AppSpace.m),
            _Legend(parts: parts, hidden: hidden),
          ],
        ],
      ),
    );
  }
}

/// "Up ₹12,300 (4.2%) in 90 days" with its direction as an icon too; "From
/// your accounts" when there is no trend to tell.
class _Change extends StatelessWidget {
  const _Change({required this.worth, required this.range, required this.hidden});
  final NetWorth? worth;
  final NetWorthRange range;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final w = worth;
    if (w == null) {
      return Text('From your accounts', style: t.bodyMedium?.copyWith(color: c.ink2));
    }
    final flat = w.change.since == null || w.change.amount == 0;
    final up = w.change.amount > 0;
    final color = flat ? c.ink2 : (up ? c.income : c.expense);
    final icon = flat ? LucideIcons.minus : (up ? LucideIcons.trendingUp : LucideIcons.trendingDown);
    return AnimatedSwitcher(
      duration: Motion.of(context, Motion.fast),
      child: Row(
        key: ValueKey('${range.query}-${w.change.amount}-$hidden'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: AppSpace.xs + 2),
          Expanded(
            child: Text(
              changeText(w.change, range, hidden: hidden),
              style: t.bodyMedium?.copyWith(color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// The trend as a thin line over a soft wash, drawn in once from the left
/// whenever the range or figures change. No axes: the full chart lives on
/// Net worth.
class _Sparkline extends StatelessWidget {
  const _Sparkline({required this.points, required this.range, required this.color, required this.glow});
  final List<NetWorthPoint> points;
  final NetWorthRange range;
  final Color color;
  final Color glow;

  @override
  Widget build(BuildContext context) {
    final values = [for (final p in points) p.netWorth];
    return TweenAnimationBuilder<double>(
      key: ValueKey('${range.query}-${values.length}-${values.last}'),
      tween: Tween(begin: 0, end: 1),
      duration: Motion.of(context, const Duration(milliseconds: 900)),
      curve: Curves.easeOutCubic,
      builder: (_, reveal, _) => CustomPaint(
        size: Size.infinite,
        painter: _SparkPainter(
          values: values,
          xs: chartXs([for (final p in points) p.date]),
          reveal: reveal,
          color: color,
        ),
      ),
    );
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter({required this.values, required this.xs, required this.reveal, required this.color});
  final List<int> values;
  final List<double> xs;
  final double reveal;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final b = chartBounds(values);
    final span = math.max(1, b.max - b.min);
    // Room for the end dot's halo on the right and top.
    final w = size.width - 6;
    final h = size.height - 6;
    final pts = [
      for (var i = 0; i < values.length; i++) Offset(xs[i] * w, 3 + h - (values[i] - b.min) / span * h),
    ];
    final line = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      final p0 = pts[i - 1];
      final p1 = pts[i];
      final mx = (p0.dx + p1.dx) / 2;
      line.cubicTo(mx, p0.dy, mx, p1.dy, p1.dx, p1.dy);
    }
    final area = Path.from(line)
      ..lineTo(pts.last.dx, size.height)
      ..lineTo(pts.first.dx, size.height)
      ..close();

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * reveal, size.height));
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.24), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
    if (reveal >= 0.98) {
      final end = pts.last;
      canvas.drawCircle(end, 6, Paint()..color = color.withValues(alpha: 0.25));
      canvas.drawCircle(end, 3, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_SparkPainter old) => old.reveal != reveal || old.values != values || old.color != color;
}

/// The short label of a range on the hero's switch, so four fit on one line.
String rangeLabel(NetWorthRange r) => switch (r) {
  NetWorthRange.d30 => '1M',
  NetWorthRange.d90 => '3M',
  NetWorthRange.y1 => '1Y',
  NetWorthRange.all => 'All',
};

/// The colour of a part on the ledger page (drawn with the dark theme). The
/// legend names every part with its amount, so colour is never the only key.
Color splitColor(BuildContext context, SplitKind k) {
  final c = context.colors;
  return switch (k) {
    SplitKind.cash => c.hero,
    SplitKind.savings => RowColors.teal,
    SplitKind.investments => c.income,
    SplitKind.other => c.ink3,
    SplitKind.owed => c.expense,
  };
}

/// A thin bar of the parts, each in proportion to its amount, that grows in
/// from the left one part after another.
class _SplitBar extends StatelessWidget {
  const _SplitBar({required this.parts});
  final List<SplitPart> parts;

  static const _gap = 3.0;

  @override
  Widget build(BuildContext context) {
    final total = parts.fold<int>(0, (s, p) => s + p.amount);
    if (total <= 0) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, box) {
        final room = box.maxWidth - _gap * (parts.length - 1);
        // Every part at least a sliver wide, so a small one still shows.
        final widths = [for (final p in parts) math.max(6.0, room * p.amount / total)];
        final over = widths.fold<double>(0, (s, w) => s + w) - room;
        final biggest = widths.indexOf(widths.reduce(math.max));
        widths[biggest] -= math.max(0, over);
        return TweenAnimationBuilder<double>(
          key: ValueKey(parts.map((p) => '${p.kind.name}${p.amount}').join()),
          tween: Tween(begin: 0, end: 1),
          duration: Motion.of(context, const Duration(milliseconds: 820)),
          curve: Curves.linear,
          builder: (context, t, _) => SizedBox(
            height: 8,
            child: Row(
              children: [
                for (final (i, p) in parts.indexed) ...[
                  if (i > 0) const SizedBox(width: _gap),
                  Builder(
                    builder: (context) {
                      // Each part starts a beat after the one before it.
                      final start = i * 0.12;
                      final local = ((t - start) / (1 - start * 1.0)).clamp(0.0, 1.0);
                      final grow = Motion.settle.transform(local);
                      return Container(
                        width: widths[i] * grow,
                        decoration: BoxDecoration(
                          color: splitColor(context, p.kind),
                          borderRadius: BorderRadius.circular(AppRadii.pill),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The parts in words: a dot, the name and the amount. Two to a line on a
/// phone; one to a line at large text.
class _Legend extends StatelessWidget {
  const _Legend({required this.parts, required this.hidden});
  final List<SplitPart> parts;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return LayoutBuilder(
      builder: (context, box) {
        final cols = large || box.maxWidth < 260 ? 1 : 2;
        final cell = (box.maxWidth - AppSpace.m * (cols - 1)) / cols;
        return Wrap(
          spacing: AppSpace.m,
          runSpacing: AppSpace.s,
          children: [
            for (final p in parts)
              Semantics(
                label: '${p.kind.label}, ${hidden ? 'amount hidden' : spokenPaise(p.amount)}',
                excludeSemantics: true,
                child: SizedBox(
                  width: cell,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: EdgeInsets.only(top: 5 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6)),
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(color: splitColor(context, p.kind), shape: BoxShape.circle),
                        ),
                      ),
                      const SizedBox(width: AppSpace.s),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.kind.label, style: t.bodySmall?.copyWith(color: c.ink2)),
                            Text(
                              hidden ? '••••' : formatRupees(p.amount),
                              style: moneyStyle(context, size: 15, weight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

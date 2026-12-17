import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/models.dart';
import '../../core/accounts_trend.dart';
import '../../core/credit_lines.dart';
import '../../core/money.dart';
import '../../core/money_display.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets/pills.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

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

/// The split from the live accounts, by type only: a card's debt is owed (a line in credit counts as other money, as the web's `netWorthOf`), a bank
/// account below zero lowers its own part, so the parts still add up to the sum of every balance. The owed part is
/// the sum of what the card rows owe. Every account (a credit line counts once) is rounded first with [wholeOrSmall],
/// the figure its row shows, and each part is the sum of those shown values, so the legend adds up to [netWorthShown].
List<SplitPart> splitFromAccounts(List<Account> active) {
  final sums = <SplitKind, int>{};
  void add(SplitKind k, int v) => sums[k] = (sums[k] ?? 0) + v;
  // Cards on one credit line net their balances (ADR 0028): the line owes, or is in credit, once.
  for (final b in lineBalances(active).values) {
    add(b < 0 ? SplitKind.owed : SplitKind.other, wholeOrSmall(b.abs()));
  }
  for (final a in active) {
    if (a.isCredit) continue;
    add(switch (a.type) {
      'savings' => SplitKind.savings,
      'investment' => SplitKind.investments,
      _ => SplitKind.cash,
    }, wholeOrSmall(a.balance));
  }
  return _parts(sums);
}

/// Net worth as the rows show it: the sum of every account's shown figure ([wholeOrSmall]; a credit line once, signed),
/// not one rounding of the raw total, so the hero equals what the rows and the legend add up to.
int netWorthShown(List<Account> active) {
  var net = 0;
  for (final b in lineBalances(active).values) {
    net += b < 0 ? -wholeOrSmall(-b) : wholeOrSmall(b);
  }
  for (final a in active) {
    if (!a.isCredit) net += wholeOrSmall(a.balance);
  }
  return net;
}

/// The Accounts hero, on the ledger page: what you own minus what you owe,
/// counting up; the change over the picked range in words; a small trend line;
/// the range switch; and a thin bar of what the figure is made of, with a
/// legend that carries every amount in text.
///
/// [trend] is null while the trend loads or when it could not: the figure and split still come from the accounts
/// and the trend, change and range switch are left out.
class AccountsHero extends StatelessWidget {
  const AccountsHero({
    super.key,
    required this.net,
    required this.parts,
    required this.hidden,
    required this.range,
    required this.onRange,
    this.onTap,
    this.trend,
    this.reloading = false,
    this.trendLoading = false,
  });

  final int net;
  final List<SplitPart> parts;
  final bool hidden;
  final NetWorthTrend? trend;
  final TrendRange range;
  final ValueChanged<TrendRange> onRange;
  final VoidCallback? onTap;

  /// A new range is loading: the old figures stay, dimmed.
  final bool reloading;

  /// The first trend has not arrived: the line and the range switch hold their room (blank) so they do not push
  /// the split bar down when they land.
  final bool trendLoading;

  @override
  Widget build(BuildContext context) {
    final w = trend;
    final label = hidden ? 'Net worth hidden' : 'Net worth ${spokenShown(net)}';
    final change = w == null ? null : speakBaseSign(changeText(w, range, hidden: hidden));
    return HeroCard(
      onTap: onTap,
      semanticLabel: [label, ?change].join('. '),
      child: _Body(
        net: net,
        parts: parts,
        hidden: hidden,
        trend: w,
        range: range,
        onRange: onRange,
        reloading: reloading,
        trendLoading: trendLoading,
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.net,
    required this.parts,
    required this.hidden,
    required this.trend,
    required this.range,
    required this.onRange,
    required this.reloading,
    required this.trendLoading,
  });
  final int net;
  final List<SplitPart> parts;
  final bool hidden;
  final NetWorthTrend? trend;
  final TrendRange range;
  final ValueChanged<TrendRange> onRange;
  final bool reloading;
  final bool trendLoading;

  /// The sparkline's height.
  static const _lineHeight = 56.0;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final big = moneyFor(context, MoneySize.hero, color: net < 0 ? c.expense : c.ink);
    final w = trend;
    final mask = hiddenMoney();

    final figure = ExcludeSemantics(
      child: SizedBox(
        height: big.fontSize! * 1.12 * scale.clamp(1.0, 1.5),
        child: HeroFigure(text: mask, paise: hidden ? null : net, format: (v) => v == net ? formatLimit(net) : formatWhole(v), style: big),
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
            ],
          ),
          const SizedBox(height: AppSpace.s),
          figure,
          const SizedBox(height: AppSpace.xs),
          ExcludeSemantics(child: _Change(trend: w, range: range, hidden: hidden, trendLoading: trendLoading)),
          if (w != null && w.hasLine) ...[
            const SizedBox(height: AppSpace.m),
            ExcludeSemantics(
              child: SizedBox(
                height: _lineHeight,
                child: _Sparkline(trend: w, range: range, color: c.ink, accent: c.hero),
              ),
            ),
          ] else if (w == null && trendLoading) ...[
            // Blank room for the line until the trend lands.
            const SizedBox(height: AppSpace.m),
            const SizedBox(height: _lineHeight),
          ],
          if (w != null || trendLoading) ...[
            const SizedBox(height: AppSpace.m),
            if (w != null)
              SegmentedPills<TrendRange>(
                values: TrendRange.values,
                labelOf: (r) => r.label,
                selected: range,
                onChanged: onRange,
              )
            else
              // The switch, laid out but not drawn or touchable, so its height is there from the first frame.
              ExcludeSemantics(
                child: Visibility(
                  visible: false,
                  maintainSize: true,
                  maintainAnimation: true,
                  maintainState: true,
                  child: SegmentedPills<TrendRange>(
                    values: TrendRange.values,
                    labelOf: (r) => r.label,
                    selected: range,
                    onChanged: (_) {},
                  ),
                ),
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
  const _Change({required this.trend, required this.range, required this.hidden, this.trendLoading = false});
  final NetWorthTrend? trend;
  final TrendRange range;
  final bool hidden;

  /// The trend is on its way: the line is "From your accounts" for now, with the room a usual change sentence takes
  /// (at large text it wraps to a second line), so it does not grow when the sentence lands.
  final bool trendLoading;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final w = trend;
    if (w == null) {
      final plain = Text('From your accounts', style: t.bodyMedium?.copyWith(color: c.ink2));
      if (!trendLoading) return plain;
      return Stack(
        fit: StackFit.passthrough,
        children: [
          Visibility(
            visible: false,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(padding: EdgeInsets.only(top: 2), child: Icon(LucideIcons.trendingUp, size: 16)),
                const SizedBox(width: AppSpace.xs + 2),
                Expanded(
                  child: Text(
                    'Up ₹12,300 (4.2%) in 3 months',
                    style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),
          plain,
        ],
      );
    }
    final flat = w.since == null || w.change == 0;
    final up = w.change > 0;
    final color = flat ? c.ink2 : (up ? c.income : c.expense);
    final icon = flat ? LucideIcons.minus : (up ? LucideIcons.trendingUp : LucideIcons.trendingDown);
    return AnimatedSwitcher(
      duration: Motion.of(context, Motion.fast),
      child: Row(
        key: ValueKey('${range.name}-${w.change}-$hidden'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: AppSpace.xs + 2),
          Expanded(
            child: Text(
              changeText(w, range, hidden: hidden),
              style: t.bodyMedium?.copyWith(color: color, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}

/// The trend as a thin line over a soft wash, drawn in once from the left
/// whenever the range or figures change. No axes: the full chart lives on
/// Net worth: the line in the hero ink, only today's end dot in the ember accent.
class _Sparkline extends StatelessWidget {
  const _Sparkline({required this.trend, required this.range, required this.color, required this.accent});
  final NetWorthTrend trend;
  final TrendRange range;
  final Color color;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final values = trend.values;
    return TweenAnimationBuilder<double>(
      key: ValueKey('${range.name}-${values.length}-${values.last}'),
      tween: Tween(begin: 0, end: 1),
      duration: Motion.of(context, const Duration(milliseconds: 900)),
      curve: Curves.easeOutCubic,
      builder: (_, reveal, _) => CustomPaint(
        size: Size.infinite,
        painter: _SparkPainter(
          values: values,
          xs: trendXs(trend.dates),
          reveal: reveal,
          color: color,
          accent: accent,
        ),
      ),
    );
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter({
    required this.values,
    required this.xs,
    required this.reveal,
    required this.color,
    required this.accent,
  });
  final List<int> values;
  final List<double> xs;
  final double reveal;
  final Color color;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final b = trendBounds(values);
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
          colors: [color.withValues(alpha: 0.08), color.withValues(alpha: 0)],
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
      canvas.drawCircle(end, 6, Paint()..color = accent.withValues(alpha: 0.25));
      canvas.drawCircle(end, 3, Paint()..color = accent);
    }
  }

  @override
  bool shouldRepaint(_SparkPainter old) =>
      old.reveal != reveal || old.values != values || old.color != color || old.accent != accent;
}

/// What the change says in words: "Up ₹12,300 (4.2%) in 3 months". Direction is a word and an icon, never only a colour.
String changeText(NetWorthTrend t, TrendRange range, {required bool hidden}) {
  if (t.since == null) return 'Your trend starts with your first transaction.';
  // Under a rupee reads as no change: "Up ₹0 (0.0%)" said nothing.
  if (roundHalfAway(t.change, 100) == 0) return 'No change ${range.since}';
  final dir = t.change > 0 ? 'Up' : 'Down';
  final amount = hidden ? '••••' : formatRupees(t.change.abs());
  final p = t.percent?.abs();
  final pct = p == null ? '' : (p < 0.05 ? ' (<0.1%)' : ' (${p.toStringAsFixed(1)}%)');
  return '$dir $amount$pct ${range.since}';
}

/// The colour of a part on the ledger page. The
/// legend names every part with its amount, so colour is never the only key.
Color splitColor(BuildContext context, SplitKind k) {
  final c = context.colors;
  return switch (k) {
    // What you have is ink in four steps, each 3:1 or better on the card (the legend names each part); what you owe is a quieter expense tint.
    SplitKind.cash => c.ink,
    SplitKind.savings => c.ink.withValues(alpha: 0.78),
    SplitKind.investments => c.ink.withValues(alpha: 0.62),
    SplitKind.other => c.ink.withValues(alpha: 0.5),
    SplitKind.owed => c.expense.withValues(alpha: 0.7),
  };
}

/// A thin bar of the parts, each in proportion to its amount, that grows in
/// from the left one part after another.
class _SplitBar extends StatelessWidget {
  const _SplitBar({required this.parts});
  final List<SplitPart> parts;

  static const _gap = 2.0;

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
                label: '${p.kind.label}, ${hidden ? 'amount hidden' : spokenShown(p.amount)}',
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
                              hidden ? '••••' : formatLimit(p.amount),
                              style: moneyFor(context, MoneySize.row),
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

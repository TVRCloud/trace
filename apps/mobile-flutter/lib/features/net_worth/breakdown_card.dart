import 'package:flutter/material.dart';

import '../../core/api/net_worth_api.dart';
import '../../core/money.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// The noun a row's count is of: "2 accounts", "1 loan", "3 assets".
String countNoun(String key, int count) {
  final one = switch (key) {
    'cardCredit' || 'cards' => 'card',
    'loansGiven' || 'loansReceived' => 'loan',
    'manual' => 'asset',
    'holdings' => 'investment',
    'bank' ||
    'savings' ||
    'cash' ||
    'wallet' ||
    'investment' ||
    'overdrafts' => 'account',
    _ => 'item',
  };
  return '$count ${count == 1 ? one : '${one}s'}';
}

/// One row with its share of the total, 0 to 1.
class ShareRow {
  const ShareRow(this.row, this.fraction);
  final BreakdownRow row;
  final double fraction;

  int get percent => (fraction * 100).round();

  /// "42%", or "<1%" for a sliver that would round to nothing.
  String get percentLabel => percent == 0 ? '<1%' : '$percent%';
}

/// The rows with their share of the rows' total. Rows with nothing in them
/// are dropped: they would draw as a sliver and say 0%.
List<ShareRow> shares(List<BreakdownRow> rows) {
  final live = rows.where((r) => r.amount > 0).toList();
  final total = live.fold<int>(0, (s, r) => s + r.amount);
  if (total <= 0) return const [];
  return [for (final r in live) ShareRow(r, r.amount / total)];
}

/// The segment colour for the [index]th of [count] rows: one hue, from full
/// strength for the biggest down to a light step for the smallest. The rows
/// beside the bar carry the names, so colour is never what tells them apart.
Color shade(Color base, int index, int count) {
  if (count <= 1) return base;
  final t = index / (count - 1);
  return base.withValues(alpha: 1 - 0.62 * t);
}

/// A total split into a stacked bar and one row per kind: what you own, or
/// what you owe. The bar fills in once from the left.
class BreakdownCard extends StatelessWidget {
  const BreakdownCard({
    super.key,
    required this.title,
    required this.total,
    required this.rows,
    required this.color,
    required this.hidden,
  });
  final String title;
  final int total;
  final List<BreakdownRow> rows;

  /// The one hue of this card (green for owned, red for owed).
  final Color color;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final parts = shares(rows);
    String money(int p) => hidden ? '••••' : formatRupees(p);
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final spoken = parts.isEmpty
        ? '$title: nothing'
        : '$title ${hidden ? 'amount hidden' : spokenPaise(total)}. ${[for (final p in parts) '${p.row.label} ${p.percent == 0 ? 'under 1' : p.percent} percent${hidden ? '' : ', ${spokenPaise(p.row.amount)}'}'].join('. ')}';
    return Semantics(
      container: true,
      label: spoken,
      child: ExcludeSemantics(
        child: Slab(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(child: Text(title, style: t.titleSmall)),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerEnd,
                      child: Text(
                        money(total),
                        style: moneyStyle(context, size: 20),
                      ),
                    ),
                  ),
                ],
              ),
              if (parts.isEmpty) ...[
                const SizedBox(height: AppSpace.s),
                Text('Nothing here yet', style: t.bodySmall),
              ] else ...[
                const SizedBox(height: AppSpace.m),
                _StackedBar(parts: parts, color: color),
                const SizedBox(height: AppSpace.s),
                for (final (i, p) in parts.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpace.s),
                    child: stacked
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _label(context, p, shade(color, i, parts.length)),
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: AppSpace.l,
                                ),
                                child: Text(
                                  money(p.row.amount),
                                  style: moneyStyle(context, size: 15),
                                ),
                              ),
                            ],
                          )
                        : Row(
                            children: [
                              Expanded(
                                child: _label(
                                  context,
                                  p,
                                  shade(color, i, parts.length),
                                ),
                              ),
                              const SizedBox(width: AppSpace.s),
                              Text(
                                money(p.row.amount),
                                style: moneyStyle(
                                  context,
                                  size: 15,
                                  color: c.ink,
                                ),
                              ),
                            ],
                          ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(BuildContext context, ShareRow p, Color swatch) {
    final t = Theme.of(context).textTheme;
    return Row(
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: swatch,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: AppSpace.m),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: p.row.label,
                  style: t.bodyMedium?.copyWith(color: context.colors.ink),
                ),
                TextSpan(text: '  ${p.percentLabel}', style: t.bodySmall),
                if (p.row.count > 0)
                  TextSpan(
                    text: '\n${countNoun(p.row.key, p.row.count)}',
                    style: t.bodySmall,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The segments side by side with a 2px gap, revealed from the left.
class _StackedBar extends StatelessWidget {
  const _StackedBar({required this.parts, required this.color});
  final List<ShareRow> parts;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 12,
        child: ColoredBox(
          color: c.ink.withValues(alpha: 0.08),
          child: LayoutBuilder(
            builder: (context, box) => TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: Motion.of(context, const Duration(milliseconds: 800)),
              curve: Motion.settle,
              builder: (_, grow, _) => ClipRect(
                child: Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: grow,
                  child: SizedBox(
                    width: box.maxWidth,
                    height: 12,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, p) in parts.indexed) ...[
                          if (i > 0) const SizedBox(width: 2),
                          Expanded(
                            flex: (p.fraction * 1000).round().clamp(1, 1000),
                            child: ColoredBox(
                              color: shade(color, i, parts.length),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

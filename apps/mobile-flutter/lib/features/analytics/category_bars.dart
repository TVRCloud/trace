import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/stats_api.dart';
import '../../core/category_style.dart';
import '../../core/money.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// One row of the breakdown. [category] is null for "Other".
class CategoryRow {
  const CategoryRow({required this.category, required this.total, required this.share});
  final String? category;
  final int total;

  /// Whole percent of all spending.
  final int share;
}

/// The biggest [take] categories and everything else folded into one row, so
/// the list ends at a number that adds up to the total. Pure.
List<CategoryRow> categoryRows(List<CategoryTotal> categories, int spent, {int take = 6}) {
  if (spent <= 0) return const [];
  final top = categories.where((c) => c.total > 0).take(take).toList();
  final rows = [
    for (final c in top) CategoryRow(category: c.category, total: c.total, share: (c.total * 100 / spent).round()),
  ];
  final rest = spent - top.fold<int>(0, (s, c) => s + c.total);
  if (rest > 0) {
    rows.add(CategoryRow(category: null, total: rest, share: (rest * 100 / spent).round()));
  }
  return rows;
}

/// Where the money went, biggest first, as ranked bars. A bar is as long as
/// the row's spend measured against the biggest row; the figure and the share
/// are always written out beside it. Tap a row to light it and dim the rest
/// (tap again to let go).
class CategoryBars extends StatefulWidget {
  const CategoryBars({super.key, required this.rows, required this.hidden});
  final List<CategoryRow> rows;
  final bool hidden;

  @override
  State<CategoryBars> createState() => _CategoryBarsState();
}

class _CategoryBarsState extends State<CategoryBars> {
  int? _lit;

  @override
  void didUpdateWidget(CategoryBars old) {
    super.didUpdateWidget(old);
    if (old.rows != widget.rows) _lit = null;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final rows = widget.rows;
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final biggest = rows.fold<int>(1, (m, r) => r.total > m ? r.total : m);
    String money(int p) => widget.hidden ? '••••' : formatRupees(p);
    return Column(
      children: [
        for (final (i, r) in rows.indexed)
          AnimatedOpacity(
            duration: Motion.of(context, Motion.base),
            opacity: _lit == null || _lit == i ? 1 : 0.4,
            child: Semantics(
              button: true,
              selected: _lit == i,
              label:
                  '${r.category == null ? 'Other spending' : categoryLabel(r.category!)}, ${r.share} percent, ${widget.hidden ? 'hidden' : spokenPaise(r.total)}',
              excludeSemantics: true,
              onTap: () => setState(() => _lit = _lit == i ? null : i),
              child: Pressable(
                scale: 0.98,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    Haptics.select();
                    setState(() => _lit = _lit == i ? null : i);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpace.s),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            CategoryTile(
                              category: r.category ?? 'other',
                              size: 36,
                              icon: r.category == null ? LucideIcons.ellipsis : null,
                              color: r.category == null ? RowColors.graphite : null,
                            ),
                            const SizedBox(width: AppSpace.m),
                            Expanded(
                              child: Text(
                                r.category == null ? 'Other' : categoryLabel(r.category!),
                                style: t.titleSmall,
                                maxLines: big ? 2 : 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (!big) ...[
                              const SizedBox(width: AppSpace.s),
                              Text('${r.share}%', style: t.bodySmall),
                              const SizedBox(width: AppSpace.m),
                              Flexible(child: _amount(context, money(r.total))),
                            ],
                          ],
                        ),
                        // At large text the share and the figure move under the name, so the name is not cut.
                        if (big)
                          Padding(
                            padding: const EdgeInsets.only(top: AppSpace.xs, left: 36 + AppSpace.m),
                            child: Row(
                              children: [
                                Text('${r.share}%', style: t.bodySmall),
                                const SizedBox(width: AppSpace.m),
                                Flexible(child: _amount(context, money(r.total))),
                              ],
                            ),
                          ),
                        const SizedBox(height: AppSpace.s),
                        GlowBar(
                          value: r.total / biggest,
                          color: r.category == null ? c.ink3 : categoryStyle(r.category!).color,
                          height: 6,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _amount(BuildContext context, String text) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerEnd,
    child: Text(text, style: moneyStyle(context, size: 15, weight: FontWeight.w600)),
  );
}

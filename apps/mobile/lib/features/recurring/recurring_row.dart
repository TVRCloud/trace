import 'package:flutter/material.dart';

import '../../core/api/models.dart' show Category;
import '../../core/api/recurring_api.dart';
import '../../core/categories.dart';
import '../../core/money.dart';
import '../../shared/skeleton.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/section_widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../activity/ledger_row.dart' show LedgerToken;

/// Text under a series' title that says whether it adds itself.
String autoPostLabel(RecurringSeries s) =>
    s.autoPost ? 'Adds itself' : 'Waits for you';

/// The name a series goes by: payee, else note, else the category's name ("Transfer" for a move).
String seriesName(RecurringSeries s, List<Category> categories) {
  final own = s.label;
  if (own != null) return own;
  if (s.isTransfer) return 'Transfer';
  return categoryById(categories, s.categoryId)?.name ?? 'Recurring';
}

/// One series inside a [GroupedSection]: category token (a swap icon for a move), name, "Every month · next 1 Jan",
/// whether it adds itself, the amount. A due row also has Add and Skip under it ([onAdd] and [onSkip] set).
/// [hidden] masks the amount (Hide balance).
class RecurringRow extends StatefulWidget {
  const RecurringRow({
    super.key,
    required this.series,
    required this.categories,
    required this.today,
    required this.hidden,
    required this.onTap,
    this.onAdd,
    this.onSkip,
    this.compact = false,
  });
  final RecurringSeries series;
  final List<Category> categories;
  final String today;
  final bool hidden;
  final VoidCallback onTap;
  final Future<void> Function()? onAdd;
  final Future<void> Function()? onSkip;

  /// Smaller token and no mode line (the Home card).
  final bool compact;

  /// Row text starts after the token: 16 + 44 + 12.
  static const dividerIndent = AppSpace.gutter + LedgerToken.size + AppSpace.m;

  @override
  State<RecurringRow> createState() => _RecurringRowState();
}

class _RecurringRowState extends State<RecurringRow> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() job) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await job();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.series;
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final category = categoryById(widget.categories, s.categoryId);
    final name = seriesName(s, widget.categories);
    final credit = s.type == 'income';
    final schedule = scheduleLine(s, today: widget.today);
    final mode = autoPostLabel(s);
    // The server stopped adding it (its account or category went, or a post failed): say so, with the reason.
    final blocked = blockedLine(s.blocked);
    final amount = widget.hidden
        ? Text(
            hiddenMoney(),
            style: moneyFor(context, MoneySize.row),
          )
        : AmountText(
            paise: s.amount,
            isCredit: credit,
            counterparty: name,
            showSign: !s.isTransfer,
            neutral: s.isTransfer,
          );
    final spoken =
        '$name, ${widget.hidden ? 'amount hidden' : spokenPaise(s.amount)}, $schedule${widget.compact ? '' : ', $mode'}${blocked == null ? '' : ', $blocked'}';
    final actions = widget.onAdd == null && widget.onSkip == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(
              left: RecurringRow.dividerIndent,
              top: AppSpace.s,
            ),
            child: Wrap(
              spacing: AppSpace.s,
              runSpacing: AppSpace.xs,
              children: [
                if (widget.onAdd != null)
                  FilledButton(
                    key: ValueKey('add-${s.id}'),
                    onPressed: _busy ? null : () => _run(widget.onAdd!),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 40),
                    ),
                    child: const Text('Add'),
                  ),
                if (widget.onSkip != null)
                  OutlinedButton(
                    key: ValueKey('skip-${s.id}'),
                    onPressed: _busy ? null : () => _run(widget.onSkip!),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                    ),
                    child: const Text('Skip'),
                  ),
              ],
            ),
          );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            label: spoken,
            excludeSemantics: true,
            onTap: widget.onTap,
            child: InkWell(
              onTap: widget.onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.gutter,
                  vertical: AppSpace.s,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    s.isTransfer
                        ? const LedgerToken(icon: Icons.swap_horiz_rounded)
                        : LedgerToken(
                            category: category,
                            icon: credit && category == null
                                ? Icons.arrow_downward_rounded
                                : null,
                            color: credit && category == null ? c.income : null,
                          ),
                    const SizedBox(width: AppSpace.m),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: rowTitleStyle(context),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            schedule,
                            style: t.bodySmall?.copyWith(color: c.ink2),
                          ),
                          if (!widget.compact)
                            Text(
                              mode,
                              style: t.bodySmall?.copyWith(color: c.ink3),
                            ),
                          if (blocked != null)
                            Padding(
                              key: ValueKey('blocked-${s.id}'),
                              padding: const EdgeInsets.only(top: 2),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(top: 1, right: AppSpace.xs),
                                    child: Icon(Icons.error_outline_rounded, size: 14, color: c.expense),
                                  ),
                                  Expanded(
                                    child: Text(blocked, style: t.bodySmall?.copyWith(color: c.expense)),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpace.s),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 120),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: amount,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (actions != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                0,
                0,
                AppSpace.gutter,
                AppSpace.s,
              ),
              child: actions,
            ),
        ],
      ),
    );
  }
}

/// The skeleton of a [RecurringRow]: token, name, schedule and mode lines, amount, and with [actions] the Add and
/// Skip bar, with the row's own padding so the loaded rows land where these were. The text column is as wide as the
/// real one (the amount takes up to 120), and its lines are counted by laying out a sample of each at that width, so
/// the lines a real row wraps to at the person's text size are the lines drawn here.
class SkeletonBillRow extends StatelessWidget {
  const SkeletonBillRow({super.key, this.actions = false});
  final bool actions;

  static int _lines(BuildContext context, String text, TextStyle? style, double width) {
    final p = TextPainter(
      text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: width < 1 ? 1 : width);
    final n = p.computeLineMetrics().length;
    p.dispose();
    return n < 1 ? 1 : n;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final money = moneyFor(context, MoneySize.row);
    final scaler = MediaQuery.textScalerOf(context);
    final sample = TextPainter(
      text: TextSpan(text: '\u2212\u20B9999.00', style: money),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    final amountWidth = sample.width < 120 ? sample.width : 120.0;
    sample.dispose();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.s),
            child: LayoutBuilder(
              builder: (context, box) {
                final textWidth =
                    box.maxWidth - LedgerToken.size - AppSpace.m - AppSpace.s - amountWidth;
                Widget lines(String sampleText, TextStyle? style, double fraction) => SkeletonText(
                  style: style,
                  widths: List.filled(_lines(context, sampleText, style, textWidth), fraction),
                );
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SkeletonBox(height: LedgerToken.size, circle: true),
                    const SizedBox(width: AppSpace.m),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          lines('Netflix', rowTitleStyle(context), 0.55),
                          const SizedBox(height: 2),
                          lines('Every month \u00B7 next 25 Dec', t.bodySmall, 0.7),
                          lines('Waits for you', t.bodySmall, 0.4),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpace.s),
                    SizedBox(width: amountWidth, child: SkeletonText(style: money, widths: const [1])),
                  ],
                );
              },
            ),
          ),
          if (actions)
            const Padding(
              padding: EdgeInsets.fromLTRB(RecurringRow.dividerIndent, AppSpace.s, AppSpace.gutter, AppSpace.s),
              child: Align(alignment: Alignment.centerLeft, child: SkeletonBox(width: 120, height: kMinInteractiveDimension)),
            ),
        ],
      ),
    );
  }
}

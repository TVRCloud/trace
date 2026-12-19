import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/models.dart' show Category;
import '../../core/api/recurring_api.dart';
import '../../core/categories.dart';
import '../../core/money.dart';
import '../../shared/skeleton.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/section_widgets.dart';
import '../../shared/widgets/trailing_share_row.dart';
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
  return categoryById(categories, s.categoryId)?.name ?? 'Bill';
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

  /// [ListRow.trailingShare] of the whole row, said for the text column beside the 44 chip (about 80% of the row).
  static const amountShare = 0.5;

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
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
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
                        ? const LedgerToken(icon: LucideIcons.arrowLeftRight)
                        : LedgerToken(
                            category: category,
                            icon: credit && category == null
                                ? LucideIcons.arrowDown
                                : null,
                            color: credit && category == null ? c.income : null,
                          ),
                    const SizedBox(width: AppSpace.m),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // The one trailing rule (as TxnRow): beside the name up to 1.3x text, under it past that. The other
                          // lines run the full text width, and amounts are never scaled down.
                          if (stacked) ...[
                            Text(name, style: rowTitleStyle(context)),
                            const SizedBox(height: 2),
                            amount,
                          ] else
                            // Up to 40% of the row; an amount wider than that drops under the name at its own size.
                            TrailingShareRow(
                              share: RecurringRow.amountShare,
                              gap: AppSpace.s,
                              stackGap: 2,
                              stackIfOver: true,
                              topAligned: true,
                              main: Text(
                                name,
                                style: rowTitleStyle(context),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: amount,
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
                                    child: Icon(LucideIcons.circleAlert, size: 14, color: c.expense),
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
/// Skip bar, with the row's own padding so the loaded rows land where these were. The name shares its line with the
/// amount up to 1.3x text and the amount sits under it past that (as the real row does), and the lines of each are counted by laying out a sample at its width, so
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
    final amountWidth = sample.width;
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
                final stacked = scaler.scale(1) > 1.3;
                final textWidth = box.maxWidth - LedgerToken.size - AppSpace.m;
                // The name shares its line with the amount up to 1.3x text; the other lines run the full width.
                final nameWidth = stacked ? textWidth : textWidth - AppSpace.s - amountWidth;
                Widget lines(String sampleText, TextStyle? style, double fraction, double width) => SkeletonText(
                  style: style,
                  widths: List.filled(_lines(context, sampleText, style, width), fraction),
                );
                final amountBar = SizedBox(width: amountWidth, child: SkeletonText(style: money, widths: const [1]));
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SkeletonBox(height: LedgerToken.size, circle: true),
                    const SizedBox(width: AppSpace.m),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (stacked) ...[
                            lines('Netflix', rowTitleStyle(context), 0.55, nameWidth),
                            const SizedBox(height: 2),
                            amountBar,
                          ] else
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: lines('Netflix', rowTitleStyle(context), 0.55, nameWidth)),
                                const SizedBox(width: AppSpace.s),
                                amountBar,
                              ],
                            ),
                          const SizedBox(height: 2),
                          lines('Every month \u00B7 next 25 Dec', t.bodySmall, 0.7, textWidth),
                          lines('Waits for you', t.bodySmall, 0.4, textWidth),
                        ],
                      ),
                    ),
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

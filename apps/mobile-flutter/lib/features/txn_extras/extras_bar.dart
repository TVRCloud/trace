import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/txn_extras_api.dart';
import '../../core/category_style.dart';
import '../../core/money.dart';
import '../../core/txn_extras.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../activity/txn_sheet_parts.dart';
import 'receipt_widgets.dart';
import 'tag_widgets.dart';

/// The three optional extras of a new transaction as quiet chips under the
/// merchant field: tags, split across categories, receipt photos. What is
/// chosen shows right below (tag pills, the split lines, photo thumbnails).
/// Photos are held in memory and uploaded after the transaction is saved.
class ExtrasBar extends StatelessWidget {
  const ExtrasBar({
    super.key,
    required this.tags,
    required this.split,
    required this.splitValid,
    required this.canSplit,
    required this.receipts,
    required this.hidden,
    required this.enabled,
    required this.onTags,
    required this.onSplit,
    required this.onAddReceipt,
    required this.onRemoveReceipt,
    required this.onOpenReceipt,
  });
  final List<String> tags;
  final List<SplitLine>? split;
  final bool splitValid;
  final bool canSplit;
  final List<PendingReceipt> receipts;
  final bool hidden;
  final bool enabled;
  final VoidCallback onTags;
  final VoidCallback onSplit;
  final VoidCallback onAddReceipt;
  final ValueChanged<int> onRemoveReceipt;
  final ValueChanged<int> onOpenReceipt;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final lines = split;
    final hasSplit = lines != null;
    final splitLabel = !hasSplit
        ? 'Split'
        : splitValid
        ? 'Split in ${lines.length}'
        : 'Fix the split';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpace.s,
          runSpacing: AppSpace.s,
          children: [
            InfoChip(
              icon: LucideIcons.tag,
              label: tags.isEmpty ? 'Add tags' : (tags.length == 1 ? '1 tag' : '${tags.length} tags'),
              semanticLabel: tags.isEmpty ? 'Add tags' : 'Tags, ${tags.join(', ')}. Change',
              onTap: enabled ? onTags : null,
            ),
            if (canSplit)
              InfoChip(
                icon: LucideIcons.split,
                label: splitLabel,
                semanticLabel: !hasSplit
                    ? 'Split across categories'
                    : splitValid
                    ? 'Split into ${lines.length} categories. Change'
                    : 'The split no longer adds up to the amount. Fix it',
                onTap: enabled ? onSplit : null,
              ),
            InfoChip(
              icon: LucideIcons.camera,
              label: receipts.isEmpty ? 'Add receipt' : (receipts.length == 1 ? '1 receipt' : '${receipts.length} receipts'),
              onTap: enabled && receipts.length < maxReceiptsPerTransaction ? onAddReceipt : null,
            ),
          ],
        ),
        if (tags.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: enabled ? onTags : null,
            child: TagRow(tags: tags),
          ),
        ],
        if (hasSplit) ...[
          const SizedBox(height: AppSpace.s),
          for (final l in lines)
            if (l.category.trim().isNotEmpty || l.amount > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l.category.trim().isEmpty ? 'No category yet' : categoryLabel(l.category),
                        style: t.bodyMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(hidden ? '••••' : formatPaise(l.amount), style: moneyStyle(context, size: 14)),
                  ],
                ),
              ),
          if (!splitValid)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.xs),
              child: Text(
                "The lines don't add up to the amount. Fix the split or remove it.",
                style: t.bodySmall?.copyWith(color: c.expense),
              ),
            ),
        ],
        if (receipts.isNotEmpty) ...[
          const SizedBox(height: AppSpace.m),
          Wrap(
            spacing: AppSpace.m,
            runSpacing: AppSpace.m,
            children: [
              for (final (i, r) in receipts.indexed)
                ReceiptThumb(
                  key: ObjectKey(r),
                  semanticLabel: 'Receipt ${i + 1} of ${receipts.length}. Open',
                  state: r.state == UploadState.waiting ? null : r.state,
                  onTap: () => onOpenReceipt(i),
                  onRemove: enabled ? () => onRemoveReceipt(i) : null,
                  child: MemoryThumb(bytes: r.bytes),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

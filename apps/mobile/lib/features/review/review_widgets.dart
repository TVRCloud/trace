import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/dates.dart' show shortDay;
import '../../core/api/review_models.dart';
import '../../core/labels.dart';
import '../../shared/skeleton.dart';
import '../../theme/app_theme.dart' show MoneySize, moneyFor, rowTitleStyle;
import '../../shared/widgets/pills.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/section_widgets.dart';
import '../../shared/widgets/tiles.dart';
import '../../theme/tokens.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Where a captured payment was read from: a bank SMS, or a bank-app notification (read less reliably, so asks for a
/// check). Icon + text, not colour alone.
class SourceBanner extends StatelessWidget {
  const SourceBanner({super.key, required this.source});
  final String source;

  @override
  Widget build(BuildContext context) {
    final b = _banner(source);
    final c = context.colors;
    final bg = b.primary ? Color.alphaBlend(c.card2, c.bg) : c.warningSurface;
    final fg = b.primary ? c.ink : c.onWarningSurface;
    return Semantics(
      container: true,
      label: b.text,
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpace.m),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadii.md),
          border: Border.all(color: b.primary ? c.line2 : c.onWarningSurface.withValues(alpha: 0.4)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(b.icon, color: fg, size: 20),
            const SizedBox(width: AppSpace.m),
            Expanded(
              child: Text(
                b.text,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: fg, fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

({String text, IconData icon, bool primary}) _banner(String source) => source == 'notification'
    ? (
        text: 'Read from a bank app notification. Please check the details.',
        icon: LucideIcons.triangleAlert,
        primary: false,
      )
    : (text: 'Read from a bank SMS', icon: LucideIcons.badgeCheck, primary: true);

/// Small source chip on list rows.
class SourceChip extends StatelessWidget {
  const SourceChip({super.key, required this.source});
  final String source;
  @override
  Widget build(BuildContext context) {
    final lowPriority = source == 'notification';
    return StatusPill(
      icon: channelIcon(source),
      label: lowPriority ? 'From a notification' : channelShort(source),
      tone: lowPriority ? PillTone.warn : PillTone.neutral,
    );
  }
}

String formatWhen(DateTime d, {DateTime? now}) =>
    '${shortDay(d.toLocal(), now: now)}, ${DateFormat('HH:mm').format(d.toLocal())}';

/// One captured payment waiting for a look, as a standalone row tile. Swipe right to confirm (handled by the
/// screen), tap to check and fix.
class ReviewTxnTile extends StatelessWidget {
  const ReviewTxnTile({
    super.key,
    required this.item,
    required this.accountName,
    required this.categoryName,
    required this.onTap,
    this.onLongPress,
  });
  final InboxItem item;
  final String? accountName;
  final String categoryName;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// What the row is called: the merchant, else the category, else "Payment".
  static String titleOf(InboxItem i, String categoryName) =>
      i.title.isNotEmpty ? i.title : (categoryName.isNotEmpty ? categoryName : 'Payment');

  @override
  Widget build(BuildContext context) {
    final title = titleOf(item, categoryName);
    final credit = item.type == 'income';
    return AppTile(
      onTap: onTap,
      onLongPress: onLongPress,
      child: TxnRow(
        leading: InitialsAvatar(name: title, tint: context.colors.ink2),
        title: title,
        subtitle: [accountName ?? 'Unknown account', DateFormat('HH:mm').format(item.occurredAt.toLocal())].join(' · '),
        trailing: AmountText(paise: item.amount, isCredit: credit, counterparty: title),
        extra: [
          const SizedBox(height: AppSpace.s),
          SourceChip(source: item.source),
        ],
      ),
    );
  }
}

/// One "Needs an account" message as a row tile.
class CaptureTile extends StatelessWidget {
  const CaptureTile({super.key, required this.capture, required this.onTap});
  final InboxCapture capture;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final who = capture.merchant ?? capture.sender ?? channelShort(capture.channel);
    final credit = capture.type == 'income';
    return AppTile(
      onTap: onTap,
      child: TxnRow(
        leading: TileIcon(LucideIcons.circleQuestionMark, tint: c.onWarningSurface, meaningful: true),
        title: who,
        subtitle: DateFormat('HH:mm').format(capture.receivedAt.toLocal()),
        trailing: capture.amount == null
            ? null
            : AmountText(paise: capture.amount!, isCredit: credit, counterparty: who),
        extra: [
          const SizedBox(height: AppSpace.xs),
          Text(captureReasonCopy(capture.reason), style: t.bodyMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: AppSpace.s),
          SourceChip(source: capture.channel),
        ],
      ),
    );
  }
}

/// The skeleton of a [ReviewTxnTile]: an `AppTile` (16 padding) with a 44 avatar, title, status line, the amount (under
/// the status line at large text) and the source chip line, so the loaded tiles land where these were. [count] tiles
/// with the screen's row gap after each.
class ReviewTileSkeleton extends StatelessWidget {
  const ReviewTileSkeleton({super.key, this.count = 1});
  final int count;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final amount = SizedBox(
      width: 56,
      child: SkeletonText(style: moneyFor(context, MoneySize.row), widths: const [1]),
    );
    final pill = skeletonLineHeight(context, t.labelMedium?.copyWith(fontWeight: FontWeight.w600)) + 8;
    Widget tile(int i) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.rowGap),
      child: DecoratedBox(
        decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(AppRadii.row)),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.gutter),
          child: Row(
            crossAxisAlignment: stacked ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            children: [
              const SkeletonBox(height: AppSizes.tile, circle: true),
              const SizedBox(width: AppSpace.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonText(style: rowTitleStyle(context), widths: [i.isEven ? 0.55 : 0.42]),
                    const SizedBox(height: 2),
                    SkeletonText(style: t.bodySmall, widths: const [0.6]),
                    if (stacked) ...[const SizedBox(height: 4), amount],
                    const SizedBox(height: AppSpace.s),
                    SkeletonBox(width: 88, height: pill, radius: 99),
                  ],
                ),
              ),
              if (!stacked) ...[const SizedBox(width: 10), amount],
            ],
          ),
        ),
      ),
    );
    return Column(children: [for (var i = 0; i < count; i++) tile(i)]);
  }
}

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/api/models.dart';
import '../../core/labels.dart';
import '../../core/money.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';

/// "Values from SMS (source of truth)" vs "Values from app notification —
/// SMS not received yet, please verify". Icon + text, not colour alone.
class SourceBanner extends StatelessWidget {
  const SourceBanner({super.key, required this.source});
  final String source;

  @override
  Widget build(BuildContext context) {
    final b = sourceBanner(source);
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
              child: Text(b.text, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: fg, fontWeight: FontWeight.w500)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small source chip on list rows.
class SourceChip extends StatelessWidget {
  const SourceChip({super.key, required this.source});
  final String source;
  @override
  Widget build(BuildContext context) {
    final lowPriority = source == 'notification';
    return StatusPill(
      icon: channelIcon(source),
      label: lowPriority ? 'Notification · verify' : channelShort(source),
      tone: lowPriority ? PillTone.warn : PillTone.neutral,
    );
  }
}

String formatWhen(DateTime d) => DateFormat('d MMM, HH:mm').format(d.toLocal());

/// One unreviewed transaction as a standalone row tile. Swipe right to
/// confirm (handled by the screen), tap to check and fix.
class ReviewTxnTile extends StatelessWidget {
  const ReviewTxnTile({super.key, required this.txn, required this.onTap, this.onLongPress});
  final ReviewTransaction txn;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final title = txn.description.isNotEmpty ? txn.description : txn.category;
    final credit = txn.type == 'income';
    return AppTile(
      onTap: onTap,
      onLongPress: onLongPress,
      child: TxnRow(
        leading: InitialsAvatar(name: title, size: 40),
        title: title,
        subtitle: [txn.accountName ?? 'Unknown account', DateFormat('HH:mm').format(txn.date.toLocal())].join(' · '),
        trailing: AmountText(paise: txn.amount, isCredit: credit, counterparty: title, size: 15),
        extra: [
          const SizedBox(height: AppSpace.s),
          SourceChip(source: txn.source),
        ],
      ),
    );
  }
}

/// One queued ("Couldn't match") capture as a row tile.
class CaptureTile extends StatelessWidget {
  const CaptureTile({super.key, required this.capture, required this.onTap});
  final Capture capture;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final p = capture.parsed;
    final who = p.merchant ?? capture.sender ?? channelShort(capture.channel);
    final credit = p.type == 'income';
    return AppTile(
      onTap: onTap,
      child: TxnRow(
        leading: TileIcon(Icons.help_outline, tint: c.onWarningSurface, size: 40),
        title: who,
        subtitle: DateFormat('HH:mm').format(capture.receivedAt.toLocal()),
        trailing: p.amount == null ? null : AmountText(paise: p.amount!, isCredit: credit, counterparty: who, size: 15),
        extra: [
          const SizedBox(height: AppSpace.xs),
          Text(queueReasonCopy(capture.reason), style: t.bodyMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: AppSpace.s),
          SourceChip(source: capture.channel),
        ],
      ),
    );
  }
}

/// One field that another capture read differently.
class FieldDiff {
  const FieldDiff(this.field, this.theirs, this.ours);
  final String field;
  final String theirs;
  final String ours;
}

List<FieldDiff> diffCapture(Capture c, ReviewTransaction t) {
  final p = c.parsed;
  final out = <FieldDiff>[];
  if (p.amount != null && p.amount != t.amount) out.add(FieldDiff('Amount', formatPaise(p.amount!), formatPaise(t.amount)));
  if (p.type != null && p.type != t.type) {
    String name(String x) => x == 'income' ? 'Credit' : 'Debit';
    out.add(FieldDiff('Type', name(p.type!), name(t.type)));
  }
  final m = p.merchant?.trim();
  if (m != null && m.isNotEmpty && !t.description.toLowerCase().contains(m.toLowerCase())) {
    out.add(FieldDiff('Merchant', m, t.description.isEmpty ? '—' : t.description));
  }
  return out;
}

class AlsoSeenIn extends StatelessWidget {
  const AlsoSeenIn({super.key, required this.captures, required this.txn});
  final List<Capture> captures;
  final ReviewTransaction txn;

  @override
  Widget build(BuildContext context) {
    if (captures.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Card(
      child: ExpansionTile(
        shape: const RoundedRectangleBorder(side: BorderSide.none),
        title: Text('Also seen in (${captures.length})', style: t.titleSmall),
        subtitle: Text(captures.map((x) => channelShort(x.channel)).join(', '), style: t.bodySmall),
        childrenPadding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.gutter),
        children: [
          for (final cap in captures) ...[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 6),
                child: Text('${cap.source.label} · ${formatWhen(cap.receivedAt)}', style: t.labelLarge),
              ),
            ),
            RawTextBlock(text: cap.text),
            for (final d in diffCapture(cap, txn))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpace.m),
                  decoration: BoxDecoration(color: c.warningSurface, borderRadius: BorderRadius.circular(AppRadii.sm)),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.compare_arrows, size: 18, color: c.onWarningSurface),
                      const SizedBox(width: AppSpace.s),
                      Expanded(
                        child: Text(
                          'Differs · ${d.field}: this says ${d.theirs}, in use ${d.ours}',
                          style: t.bodyMedium?.copyWith(color: c.onWarningSurface, fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

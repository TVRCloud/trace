import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/labels.dart';
import '../../core/money.dart';
import '../../core/native/capture_native.dart';
import '../../shared/widgets/messages.dart';
import '../../shared/widgets/pills.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/states.dart';
import '../../shared/widgets/tiles.dart';
import '../../shared/widgets/time_labels.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// Recent captures. Signature element: a row "lands" (slides up, fades in,
/// brief highlight) only at the moment the server acknowledges it, never on
/// first paint and never under the system "remove animations" setting.
class CaptureLog extends StatefulWidget {
  const CaptureLog({super.key, required this.entries});
  final List<OutboxEntry> entries;

  @override
  State<CaptureLog> createState() => _CaptureLogState();
}

class _CaptureLogState extends State<CaptureLog> {
  Set<String>? _ackedBefore;
  final Set<String> _landing = {};

  static Set<String> _acked(List<OutboxEntry> e) => e.where((x) => x.localStatus == 'acked').map((x) => x.id).toSet();

  @override
  void initState() {
    super.initState();
    _ackedBefore = _acked(widget.entries);
  }

  @override
  void didUpdateWidget(CaptureLog old) {
    super.didUpdateWidget(old);
    final now = _acked(widget.entries);
    final fresh = now.difference(_ackedBefore ?? now);
    _landing.addAll(fresh);
    _ackedBefore = now;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.entries.isEmpty) {
      return const EmptyState(
        icon: LucideIcons.inbox,
        title: 'Nothing captured yet',
        message: 'Bank messages that pass the on-device filter show up here.',
      );
    }
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final days = groupByDay(widget.entries, (e) => DateTime.fromMillisecondsSinceEpoch(e.receivedAtMillis));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final d in days) ...[
          DayHeader(d.label),
          GroupedSection(
            dividerIndent: CaptureLogRow.dividerIndent,
            children: [
              for (final e in d.items)
                _LandingRow(
                  key: ValueKey(e.id),
                  animate: !reduceMotion && _landing.contains(e.id),
                  onLanded: () => _landing.remove(e.id),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: TxnRow.verticalPadding),
                    child: CaptureLogRow(entry: e),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _LandingRow extends StatefulWidget {
  const _LandingRow({super.key, required this.animate, required this.onLanded, required this.child});
  final bool animate;
  final VoidCallback onLanded;
  final Widget child;

  @override
  State<_LandingRow> createState() => _LandingRowState();
}

class _LandingRowState extends State<_LandingRow> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      _run();
    } else {
      _c.value = 1;
    }
  }

  @override
  void didUpdateWidget(_LandingRow old) {
    super.didUpdateWidget(old);
    if (widget.animate && !old.animate) _run();
  }

  void _run() {
    _c.forward(from: 0).whenComplete(widget.onLanded);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // No overshoot on financial rows: ease-out only.
    final enter = CurvedAnimation(
      parent: _c,
      curve: const Interval(0, 0.3, curve: Curves.easeOutCubic),
    );
    final glow = CurvedAnimation(
      parent: _c,
      curve: const Interval(0.2, 1, curve: Curves.easeOut),
    );
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) => Opacity(
        opacity: enter.value,
        child: Transform.translate(
          offset: Offset(0, 10 * (1 - enter.value)),
          child: DecoratedBox(
            decoration: BoxDecoration(color: Color.lerp(c.amber.withValues(alpha: 0.18), Colors.transparent, glow.value)),
            position: DecorationPosition.foreground,
            child: child,
          ),
        ),
      ),
      child: widget.child,
    );
  }
}

/// One capture: channel icon, sender, "Sent · SMS · 4 min ago" with the
/// outcome glyph, amount on the right. Fixed height whatever the outcome.
class CaptureLogRow extends StatelessWidget {
  const CaptureLogRow({super.key, required this.entry});
  final OutboxEntry entry;

  /// Row text starts at 16 + 44 + 12 (a money row, like `LedgerRow`).
  static const dividerIndent = TxnRow.dividerIndent;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final o = outcomeFor(entry);
    final isCredit = entry.direction == 'credit';
    final channel = entry.channel == CaptureChannel.sms ? 'sms' : 'notification';
    final when = relativeTime(DateTime.fromMillisecondsSinceEpoch(entry.receivedAtMillis));
    final amount = entry.amountPaise;
    final summary = [
      channelShort(channel),
      entry.sender,
      if (amount != null) amountSemantics(paise: amount, isCredit: isCredit),
      o.label,
      when,
    ].join(', ');
    final toneColor = switch (o.tone) {
      PillTone.good => c.income,
      PillTone.bad => c.expense,
      PillTone.warn => c.onWarningSurface,
      PillTone.neutral => c.ink3,
    };
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final amountText = amount == null
        ? null
        : Text(
            formatSignedPaise(amount, isCredit: isCredit),
            style: moneyFor(context, MoneySize.row, color: isCredit ? c.income : c.expense),
          );

    return Semantics(
      label: summary,
      excludeSemantics: true,
      child: Row(
        children: [
          TileIcon(channelIcon(channel), tint: amount == null ? null : (isCredit ? c.income : c.expense), meaningful: amount != null),
          const SizedBox(width: AppSpace.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.sender, style: rowTitleStyle(context), maxLines: stacked ? null : 1, overflow: stacked ? null : TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(
                    children: [
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(end: AppSpace.xs),
                          child: Icon(o.icon, size: 13, color: toneColor),
                        ),
                      ),
                      TextSpan(
                        text: o.label,
                        style: TextStyle(color: toneColor, fontWeight: FontWeight.w500),
                      ),
                      TextSpan(text: ' · ${channelShort(channel)} · $when'),
                    ],
                  ),
                  style: t.bodySmall,
                  maxLines: stacked ? null : 1,
                  overflow: stacked ? null : TextOverflow.ellipsis,
                ),
                if (stacked && amountText != null) ...[const SizedBox(height: AppSpace.xs), amountText],
              ],
            ),
          ),
          if (!stacked && amountText != null) ...[const SizedBox(width: AppSpace.m), amountText],
        ],
      ),
    );
  }
}

/// What the on-device filter left out, as counts only. Explains a quiet log
/// without ever keeping the text of a skipped message.
class SkippedSummary extends StatelessWidget {
  const SkippedSummary({super.key, required this.status});
  final CaptureStatus status;

  @override
  Widget build(BuildContext context) {
    final parts = [
      if (status.skippedNotPayment > 0) '${status.skippedNotPayment} not payments',
      if (status.skippedOtp > 0) '${status.skippedOtp} OTPs',
      if (status.skippedSender > 0) '${status.skippedSender} from other senders',
    ];
    if (parts.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.m),
      child: InlineMessage(
        icon: LucideIcons.shield,
        message: 'Skipped on this phone: ${parts.join(', ')}. Their text is never saved or sent.',
      ),
    );
  }
}

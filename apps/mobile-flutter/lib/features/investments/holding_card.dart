import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/holdings_api.dart';
import '../../core/money.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'holdings_look.dart';

/// The colour a gain is drawn in: green up, red down, plain ink flat. Always next to an icon and a word.
Color gainColor(BuildContext context, GainDirection d) {
  final c = context.colors;
  return switch (d) {
    GainDirection.up => c.income,
    GainDirection.down => c.expense,
    GainDirection.flat => c.ink2,
  };
}

/// "+₹1,200 (12.4%)" with its direction icon, in the gain's colour.
class GainText extends StatelessWidget {
  const GainText({super.key, required this.gain, required this.percent, required this.hidden, this.size = 14});
  final int gain;
  final double? percent;
  final bool hidden;
  final double size;

  @override
  Widget build(BuildContext context) {
    final d = gainDirection(gain);
    final color = gainColor(context, d);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(gainIcon(d), size: size + 2, color: color),
        const SizedBox(width: AppSpace.xs),
        Flexible(
          child: Text(
            gainLine(gain, percent, hidden: hidden),
            style: moneyStyle(context, size: size, weight: FontWeight.w600, color: color),
          ),
        ),
      ],
    );
  }
}

/// One holding on a slab: its kind icon, name, what it is worth now, the gain, and the line that matters for it (a
/// deposit's maturity, a SIP's next date). Tapping opens it.
class HoldingCard extends StatelessWidget {
  const HoldingCard({
    super.key,
    required this.holding,
    required this.hidden,
    required this.onOpen,
    required this.onUpdateValue,
    required this.onEdit,
    required this.onArchive,
    this.now,
  });
  final Holding holding;
  final bool hidden;
  final VoidCallback onOpen;
  final VoidCallback onUpdateValue;
  final VoidCallback onEdit;
  final VoidCallback onArchive;

  /// For tests.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final h = holding;
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final fd = h.fd;
    final sip = h.sip;
    final updated = h.valueUpdatedAt;
    final lines = <({IconData icon, String text})>[
      if (fd != null) (icon: LucideIcons.hourglass, text: maturityLine(fd, now: now)),
      if (sip != null) (icon: LucideIcons.repeat, text: sipLine(sip, hidden: hidden, now: now)),
      if (!h.isDeposit && updated != null)
        (icon: LucideIcons.clock, text: 'Value set ${relativeTime(updated, now: now)}'),
    ];
    final value = Text(
      shownMoney(h.value, hidden),
      style: moneyStyle(context, size: 20),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    final gain = GainText(gain: h.gain, percent: h.gainPercent, hidden: hidden, size: 13);
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(h.name, style: t.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 2),
        Text(holdingSubtitle(h, hidden: hidden), style: t.bodySmall),
      ],
    );
    final facts = [
      for (final l in lines)
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.xs),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(l.icon, size: 14, color: c.ink2),
              ),
              const SizedBox(width: AppSpace.s),
              Expanded(child: Text(l.text, style: t.bodySmall)),
            ],
          ),
        ),
    ];
    final spoken =
        '${h.name}, ${h.kind.label}, ${hidden ? 'amount hidden' : '${spokenPaise(h.value)} now'}, gain ${gainSpoken(h.gain, h.gainPercent, hidden: hidden)}'
        '${[for (final l in lines) ', ${l.text}'].join()}';
    return Semantics(
      container: true,
      button: true,
      onTap: onOpen,
      label: spoken,
      customSemanticsActions: {
        const CustomSemanticsAction(label: 'Update value'): onUpdateValue,
        const CustomSemanticsAction(label: 'Edit'): onEdit,
        const CustomSemanticsAction(label: 'Archive'): onArchive,
      },
      child: ExcludeSemantics(
        child: Slab(
          onTap: onOpen,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              big
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TileIcon(holdingIcon(h.kind), tint: c.hero, square: true),
                        const SizedBox(height: AppSpace.s),
                        title,
                        const SizedBox(height: AppSpace.s),
                        value,
                        const SizedBox(height: 2),
                        gain,
                      ],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TileIcon(holdingIcon(h.kind), tint: c.hero, square: true),
                        const SizedBox(width: AppSpace.m),
                        Expanded(child: title),
                        const SizedBox(width: AppSpace.s),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: value),
                              const SizedBox(height: 2),
                              gain,
                            ],
                          ),
                        ),
                      ],
                    ),
              ...facts,
            ],
          ),
        ),
      ),
    );
  }
}

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../shared/glide_pill.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/segmented_look.dart';
import '../../theme/tokens.dart';

/// The four kinds of row the ledger can show.
enum ActivitySeg { all, spending, income, transfers }

extension ActivitySegX on ActivitySeg {
  /// Short words: four segments share a 360 wide phone without wrapping. They match New entry's kinds.
  String get label => switch (this) {
    ActivitySeg.all => 'All',
    ActivitySeg.spending => 'Spent',
    ActivitySeg.income => 'Received',
    ActivitySeg.transfers => 'Moved',
  };
}

/// Above this text scale the info line takes two lines and shows its figure first. The four-segment switch gives way to
/// the kind picker on its own when four equal 48 dp segments no longer hold the labels.
const double activityLargeText = 1.3;

bool activityLargeTextOf(BuildContext context) => MediaQuery.textScalerOf(context).scale(1) > activityLargeText;

/// Height of the control row: 54 at normal text (a 48 dp segment plus the track's 3 dp either side), growing with the
/// text size. The same in every state.
double activityControlHeight(BuildContext context) {
  final label = Theme.of(context).textTheme.labelLarge;
  final line = (label?.fontSize ?? 16) * (label?.height ?? 1.25);
  return math.max(AppSizes.tapTarget + 2 * _trackPad, MediaQuery.textScalerOf(context).scale(line) + 24);
}

/// Height of the info line row: fixed, grows only with the text size. The same in every state. The line is `bodyMedium`.
double activityInfoHeight(BuildContext context) {
  final body = Theme.of(context).textTheme.bodyMedium;
  final line = (body?.fontSize ?? 15) * (body?.height ?? 1.45);
  // Past 1.3x the text may take two lines (the Search and Filters buttons share the row), so the room grows with it.
  final lines = activityLargeTextOf(context) ? 2 : 1;
  return math.max(AppSizes.infoLine, MediaQuery.textScalerOf(context).scale(line) * lines + 18);
}

const double _trackPad = 3.0;

Color _track(AppColors c) => Color.alphaBlend(c.card2, c.bg);

/// All / Spent / Received / Moved on a soft track; the selected one is a raised card that glides ([GlideSegments], draggable).
class ActivityKindSwitch extends StatelessWidget {
  const ActivityKindSwitch({super.key, required this.selected, required this.onChanged, this.enabled = true});
  final ActivitySeg selected;
  final ValueChanged<ActivitySeg> onChanged;
  final bool enabled;

  /// The width each label needs at the current text size (one line, the selected weight so the bold one still fits).
  static List<double> labelWidths(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge!.copyWith(fontWeight: FontWeight.w600);
    final scaler = MediaQuery.textScalerOf(context);
    return [
      for (final v in ActivitySeg.values)
        (TextPainter(
          text: TextSpan(text: v.label, style: style),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
          maxLines: 1,
        )..layout()).width,
    ];
  }

  /// Least room kept either side of a label inside its segment.
  static const minLabelPad = 2.0;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    const n = 4;
    final index = ActivitySeg.values.indexOf(selected);
    final widest = labelWidths(context).reduce(math.max);
    return LayoutBuilder(
      builder: (context, box) {
        const trackPad = _trackPad;
        // Four equal segments across the full width: each must hold its widest label on one line and stay a 48 dp target.
        final segment = (box.maxWidth - 2 * trackPad) / n;
        if (segment.isFinite && (segment < AppSizes.tapTarget || widest + 2 * minLabelPad > segment)) {
          // Very large text or a very narrow phone: the "All ▾" pill takes over (never an ellipsis, never a short target).
          return Align(
            alignment: Alignment.centerLeft,
            child: ActivityKindPill(selected: selected, onChanged: onChanged, enabled: enabled),
          );
        }
        final weights = List<double>.filled(n, 1);
        return Opacity(
          opacity: enabled ? 1 : 0.55,
          child: Container(
            key: const Key('kindSwitch'),
            padding: const EdgeInsets.all(trackPad),
            decoration: SegmentedLook.trackDecoration(context),
            child: GlideSegments(
              count: n,
              index: index,
              weights: weights,
              scrub: enabled,
              onSelect: (i) => onChanged(ActivitySeg.values[i]),
              pill: SegmentedLook.thumbPill(context),
              builder: (context, shown) => Row(
                children: [
                  for (final v in ActivitySeg.values)
                    Expanded(
                      flex: 1,
                      child: Semantics(
                        button: true,
                        selected: v == selected,
                        enabled: enabled,
                        label: v.label,
                        excludeSemantics: true,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: !enabled || v == selected
                              ? null
                              : () {
                                  Haptics.select();
                                  onChanged(v);
                                },
                          child: Center(
                            child: AnimatedDefaultTextStyle(
                              duration: Motion.of(context, Motion.fast),
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.visible,
                              style: t.labelLarge!.copyWith(
                                color: v.index == shown ? c.ink : c.ink2,
                                fontWeight: v.index == shown ? FontWeight.w600 : FontWeight.w500,
                              ),
                              child: Text(v.label),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// "All ▾": the kind as a small pill with a menu, for search mode and for large text.
class ActivityKindPill extends StatelessWidget {
  const ActivityKindPill({super.key, required this.selected, required this.onChanged, this.enabled = true, this.filled = true});
  final ActivitySeg selected;
  final ValueChanged<ActivitySeg> onChanged;
  final bool enabled;

  /// Drawn on its own soft track (large text) rather than inside the search field.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final pill = Container(
      padding: const EdgeInsets.fromLTRB(AppSpace.m, 6, AppSpace.s, 6),
      decoration: BoxDecoration(
        color: filled ? _track(c) : c.card,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: filled ? null : Border.all(color: c.fieldBorder.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(selected.label, style: t.labelLarge?.copyWith(color: c.ink)),
          const SizedBox(width: 2),
          Icon(LucideIcons.chevronDown, size: 16, color: c.ink2),
        ],
      ),
    );
    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: 'Kind: ${selected.label}',
        excludeSemantics: true,
        child: PopupMenuButton<ActivitySeg>(
          key: const Key('kindPicker'),
          enabled: enabled,
          tooltip: 'Kind',
          initialValue: selected,
          onOpened: Haptics.select,
          onSelected: onChanged,
          position: PopupMenuPosition.under,
          popUpAnimationStyle: AnimationStyle(
            duration: Motion.of(context, Motion.base),
            reverseDuration: Motion.of(context, Motion.fast),
            curve: Motion.enter,
            reverseCurve: Motion.exit,
          ),
          itemBuilder: (_) => [
            for (final v in ActivitySeg.values) PopupMenuItem(value: v, child: Text(v.label)),
          ],
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: filled ? activityControlHeight(context) : AppSizes.controlRow - 8),
            child: Center(widthFactor: 1, child: pill),
          ),
        ),
      ),
    );
  }
}

/// A round soft button of the control row (Search, Filters). [on] fills it with ink and shows [badge].
class ActivityRoundButton extends StatelessWidget {
  const ActivityRoundButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    required this.size,
    this.on = false,
    this.badge = 0,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final double size;
  final bool on;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: label,
        excludeSemantics: true,
        child: Tooltip(
          message: label,
          excludeFromSemantics: true,
          child: Pressable(
            scale: 0.92,
            enabled: enabled,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap == null
                  ? null
                  : () {
                      Haptics.select();
                      onTap!();
                    },
              child: SizedBox.square(
                dimension: size,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: AnimatedContainer(
                        duration: Motion.of(context, Motion.base),
                        curve: Motion.settle,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: on ? c.ink : _track(c)),
                        child: Icon(icon, size: size * 0.43, color: on ? c.bg : c.ink),
                      ),
                    ),
                    if (badge > 0)
                      Positioned(
                        top: -2,
                        right: -2,
                        child: Container(
                          key: const Key('filterBadge'),
                          // A min-size pill: it grows with the text size instead of clipping the count.
                          constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(AppRadii.pill),
                            color: c.bg,
                            border: Border.all(color: c.ink, width: 1.5),
                          ),
                          child: Text(
                            '$badge',
                            style: t.labelSmall?.copyWith(height: 1.1, color: c.ink, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/money.dart';
import '../../core/providers.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../theme/tokens.dart';
import 'activity_controls.dart';

/// One removable filter in the info line: an ink chip with a close mark.
class ActivityInfoChip {
  const ActivityInfoChip({required this.label, required this.removeLabel, required this.onRemove, this.icon});
  final String label;
  final String removeLabel;
  final VoidCallback onRemove;
  final IconData? icon;
}

/// What the info line says in search mode, from the feed. Pure, so it is easy to test.
String searchSummary(ActivityState feed, {required bool hidden, int filters = 0}) {
  final n = feed.items.length;
  final String head;
  if (n == 0 && feed.error != null) {
    head = "Couldn't search, pull to retry";
  } else if (n == 0) {
    head = 'No results';
  } else if (feed.hasMore) {
    head = 'More than $n results';
  } else {
    var spent = 0;
    for (final t in feed.items) {
      if (t.type == 'expense') spent += t.amount;
    }
    final count = n == 1 ? '1 result' : '$n results';
    head = spent > 0 ? '$count · ${hidden ? hiddenMoney() : formatRupees(spent)} spent' : count;
  }
  return filters > 0 ? '$head · $filters ${filters == 1 ? 'filter' : 'filters'}' : head;
}

/// The single line under the control row. Its height never changes; only what it says does (a fade, no resize).
/// Priority: Captures on, search, filter chips, then the month so far.
class ActivityInfoLine extends StatefulWidget {
  const ActivityInfoLine({
    super.key,
    required this.capturesOn,
    required this.searching,
    required this.query,
    required this.feed,
    required this.history,
    required this.chips,
    required this.filterCount,
    required this.hidden,
    required this.restingText,
    required this.onCapturesOff,
    required this.onUseHistory,
    required this.onClearHistory,
    required this.onClearFilters,
  });

  final bool capturesOn;
  final bool searching;

  /// What the search box holds right now.
  final String query;
  final ActivityState feed;
  final List<String> history;
  final List<ActivityInfoChip> chips;
  final int filterCount;
  final bool hidden;
  final String restingText;
  final VoidCallback onCapturesOff;
  final ValueChanged<String> onUseHistory;
  final VoidCallback onClearHistory;
  final VoidCallback onClearFilters;

  @override
  State<ActivityInfoLine> createState() => _ActivityInfoLineState();
}

class _ActivityInfoLineState extends State<ActivityInfoLine> {
  /// The last finished answer, kept while a new one loads so the line does not flicker.
  String? _lastSummary;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final h = activityInfoHeight(context);
    final style = t.bodyMedium!.copyWith(fontSize: infoFontSize, height: 1.3, color: c.ink2);
    final w = widget;

    Widget text(String s, {Key? key}) => Align(
      key: key ?? ValueKey(s),
      alignment: Alignment.centerLeft,
      child: Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
    );
    // The chips scroll sideways; a trailing action stays pinned at the right so it is always in reach.
    Widget scroller(String id, List<Widget> kids, {Widget? trailing}) => Row(
      key: ValueKey(id),
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [for (final k in kids) ...[k, const SizedBox(width: AppSpace.s)]]),
          ),
        ),
        ?trailing,
      ],
    );
    Widget clear(VoidCallback onTap, {String label = 'Clear'}) => TextButton(
      onPressed: () {
        Haptics.select();
        onTap();
      },
      style: TextButton.styleFrom(
        // The whole line is the tap area.
        minimumSize: Size(AppSizes.controlRow, h),
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.s),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        foregroundColor: c.link,
        textStyle: style.copyWith(fontWeight: FontWeight.w600),
      ),
      child: Text(label),
    );

    final Widget body;
    if (w.capturesOn) {
      body = scroller('captures', [
        _Chip(
          ActivityInfoChip(
            label: 'Capture log on this phone',
            removeLabel: 'Turn off capture log',
            onRemove: w.onCapturesOff,
          ),
        ),
      ]);
    } else if (w.searching && w.query.trim().isEmpty) {
      _lastSummary = null; // A new query must not show the previous query's answer while it loads.
      body = w.history.isEmpty
          ? text('Try a payee, a note or an amount like 499', key: const ValueKey('hint'))
          : scroller('history', [
              Text('Recent', style: style),
              for (final q in w.history) _HistoryChip(q, onTap: () => w.onUseHistory(q)),
            ], trailing: clear(w.onClearHistory));
    } else if (w.searching) {
      // Waiting for the answer (typing, or loading): the last answer stays so the line does not flicker.
      final pending = w.feed.loading || w.feed.filter.search != w.query;
      if (!pending) _lastSummary = searchSummary(w.feed, hidden: w.hidden, filters: w.filterCount);
      body = text(_lastSummary ?? 'Searching', key: const ValueKey('results'));
    } else if (w.chips.isNotEmpty) {
      _lastSummary = null;
      body = scroller('filters', [for (final ch in w.chips) _Chip(ch)], trailing: clear(w.onClearFilters));
    } else {
      _lastSummary = null;
      body = text(w.restingText, key: const ValueKey('resting'));
    }

    return SizedBox(
      height: h,
      child: ClipRect(
        child: AnimatedSwitcher(
          duration: Motion.of(context, Motion.fast),
          transitionBuilder: (child, anim) => FadeTransition(opacity: anim, child: child),
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.centerLeft,
            children: [...previous, ?current].map((x) => SizedBox(height: h, width: double.infinity, child: x)).toList(),
          ),
          child: Semantics(key: body.key, container: true, child: body),
        ),
      ),
    );
  }
}

/// Ink chip with a close mark; the whole chip removes the filter.
class _Chip extends StatelessWidget {
  const _Chip(this.chip);
  final ActivityInfoChip chip;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final style = t.labelLarge!.copyWith(fontSize: infoFontSize, height: 1.3, color: c.bg, fontWeight: FontWeight.w600);
    return Semantics(
      button: true,
      label: chip.removeLabel,
      excludeSemantics: true,
      child: Tooltip(
        message: chip.removeLabel,
        excludeFromSemantics: true,
        child: Pressable(
          scale: 0.96,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              Haptics.select();
              chip.onRemove();
            },
            child: _Target(
              child: Container(
              constraints: const BoxConstraints(minHeight: 34),
              padding: const EdgeInsets.fromLTRB(AppSpace.m, 0, AppSpace.s, 0),
              decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(AppRadii.pill)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (chip.icon != null) ...[Icon(chip.icon, size: 15, color: c.bg), const SizedBox(width: 6)],
                  Text(chip.label, maxLines: 1, style: style),
                  const SizedBox(width: 6),
                  Icon(LucideIcons.x, size: 15, color: c.bg),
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

class _HistoryChip extends StatelessWidget {
  const _HistoryChip(this.label, {required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: 'Search $label',
      excludeSemantics: true,
      child: Pressable(
        scale: 0.96,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: _Target(
            child: Container(
              // No `alignment` here: it would make the chip fill the whole 48 tap area (a tall circle).
              constraints: const BoxConstraints(minHeight: 34),
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.m),
              decoration: BoxDecoration(
                color: Color.alphaBlend(c.card2, c.bg),
                borderRadius: BorderRadius.circular(AppRadii.pill),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    style: t.labelLarge!.copyWith(fontSize: infoFontSize, height: 1.3, color: c.ink, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Gives a chip the whole line's height as its tap area, with the chip centred in it.
class _Target extends StatelessWidget {
  const _Target({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(height: activityInfoHeight(context), child: Center(child: child));
}

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../theme/tokens.dart';
import 'activity_controls.dart';

/// The control row on top of Transactions: the full-width kind switch (four equal segments, each at least 48 dp; the
/// "All ▾" pill where four do not fit). In search mode the same row cross-fades into the search field. Its height is the
/// same in both (and in every other state), so nothing below moves. Search and Filters sit in [ActivityInfoRow].
class ActivityControlRow extends StatelessWidget {
  const ActivityControlRow({
    super.key,
    required this.searching,
    required this.seg,
    required this.onSeg,
    required this.capturesOn,
    required this.controller,
    required this.focusNode,
    required this.onQueryChanged,
    required this.onSubmitted,
    required this.onClear,
    required this.onClose,
  });

  final bool searching;
  final ActivitySeg seg;
  final ValueChanged<ActivitySeg> onSeg;
  final bool capturesOn;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final h = activityControlHeight(context);
    final resting = SizedBox(
      key: const ValueKey('resting'),
      width: double.infinity,
      child: ActivityKindSwitch(selected: seg, onChanged: onSeg, enabled: !capturesOn),
    );
    final field = _SearchField(
      key: const ValueKey('searching'),
      height: h,
      seg: seg,
      onSeg: onSeg,
      controller: controller,
      focusNode: focusNode,
      onChanged: onQueryChanged,
      onSubmitted: onSubmitted,
      onClear: onClear,
      onClose: onClose,
    );
    return SizedBox(
      height: h,
      child: AnimatedSwitcher(
        duration: Motion.of(context, Motion.fast),
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, anim) => FadeTransition(opacity: anim, child: child),
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.center,
          children: [...previous, ?current].map((w) => SizedBox(height: h, width: double.infinity, child: w)).toList(),
        ),
        child: searching ? field : resting,
      ),
    );
  }
}

/// The info line with Search and Filters as two 48 dp round buttons at its right end. The text (or the chips) takes the
/// room left and ellipsizes before the buttons. In search mode Search is dimmed (the field above is the search) and
/// Filters keeps working, so the row never changes size.
class ActivityInfoRow extends StatelessWidget {
  const ActivityInfoRow({
    super.key,
    required this.info,
    required this.searching,
    required this.capturesOn,
    required this.filterCount,
    required this.onSearch,
    required this.onFilters,
  });

  /// The [ActivityInfoLine].
  final Widget info;
  final bool searching;
  final bool capturesOn;
  final int filterCount;
  final VoidCallback onSearch;
  final VoidCallback onFilters;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: info),
        const SizedBox(width: AppSpace.s),
        ActivityRoundButton(
          key: const Key('searchButton'),
          icon: LucideIcons.search,
          label: 'Search',
          size: AppSizes.tapTarget,
          onTap: capturesOn || searching ? null : onSearch,
        ),
        const SizedBox(width: AppSpace.s),
        ActivityRoundButton(
          key: const Key('filtersButton'),
          icon: LucideIcons.slidersHorizontal,
          label: filterCount == 0 ? 'Filters' : 'Filters, $filterCount on',
          size: AppSizes.tapTarget,
          on: filterCount > 0,
          badge: filterCount,
          onTap: onFilters,
        ),
      ],
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    super.key,
    required this.height,
    required this.seg,
    required this.onSeg,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
    required this.onClose,
  });
  final double height;
  final ActivitySeg seg;
  final ValueChanged<ActivitySeg> onSeg;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: focusNode,
      builder: (context, _) => DecoratedBox(
        decoration: BoxDecoration(
          color: Color.alphaBlend(c.card2, c.bg),
          borderRadius: BorderRadius.circular(AppRadii.pill),
          // Always drawn, so focus shows without changing the size.
          border: Border.all(color: focusNode.hasFocus ? c.ink : Colors.transparent, width: 1.5),
        ),
        child: Row(
          children: [
            Semantics(
              button: true,
              label: 'Close search',
              excludeSemantics: true,
              child: Tooltip(
                message: 'Close search',
                excludeFromSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    Haptics.select();
                    onClose();
                  },
                  child: SizedBox(width: height, height: height, child: Icon(LucideIcons.arrowLeft, size: 20, color: c.ink)),
                ),
              ),
            ),
            Expanded(
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                autofocus: controller.text.isEmpty,
                textInputAction: TextInputAction.search,
                onSubmitted: onSubmitted,
                onChanged: onChanged,
                maxLines: 1,
                style: t.bodyLarge,
                // Every border off by hand: the theme's field outline and fill would draw a second pill inside the row.
                decoration: InputDecoration(
                  hintText: 'Payee, note or amount',
                  hintStyle: t.bodyLarge?.copyWith(color: c.ink2),
                  filled: false,
                  isCollapsed: true,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ),
            ListenableBuilder(
              listenable: controller,
              builder: (context, _) => controller.text.isEmpty
                  ? const SizedBox.shrink()
                  : Semantics(
                      button: true,
                      label: 'Clear search',
                      excludeSemantics: true,
                      child: Tooltip(
                        message: 'Clear search',
                        excludeFromSemantics: true,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: onClear,
                          child: SizedBox(width: height, height: height, child: Icon(LucideIcons.circleX, size: 20, color: c.ink2)),
                        ),
                      ),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: AppSpace.xs),
              child: ActivityKindPill(selected: seg, onChanged: onSeg, filled: false),
            ),
          ],
        ),
      ),
    );
  }
}

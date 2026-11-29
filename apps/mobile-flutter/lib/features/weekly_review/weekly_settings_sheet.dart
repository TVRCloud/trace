import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/idempotency.dart';
import '../../core/api/weekly_review_api.dart';
import '../../core/weekly_review.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';

/// Weekly nudge settings. Returns the saved settings, or null if closed.
Future<WeeklySettings?> showWeeklySettingsSheet(
  BuildContext context,
  WeeklySettings current,
) => showAppSheet<WeeklySettings>(
  context,
  detents: false,
  guardDiscard: true,
  discardMessage: 'Your weekly nudge settings have not been saved.',
  builder: (_) => WeeklySettingsSheet(current: current),
);

/// A switch and the weekday the review arrives on. Saves only what changed.
class WeeklySettingsSheet extends ConsumerStatefulWidget {
  const WeeklySettingsSheet({super.key, required this.current});
  final WeeklySettings current;

  @override
  ConsumerState<WeeklySettingsSheet> createState() =>
      _WeeklySettingsSheetState();
}

class _WeeklySettingsSheetState extends ConsumerState<WeeklySettingsSheet> {
  late bool _enabled = widget.current.enabled;
  late int _day = widget.current.day;
  SavePhase _phase = SavePhase.idle;
  String? _error;
  final Map<String, String> _keys = {};

  bool get _busy => _phase != SavePhase.idle;
  bool get _changed =>
      _enabled != widget.current.enabled || _day != widget.current.day;

  void _toggle(bool v) {
    Haptics.select();
    setState(() {
      _enabled = v;
      _error = null;
    });
  }

  void _pick(int day) {
    if (day == _day || _busy) return;
    Haptics.select();
    setState(() {
      _day = day;
      _error = null;
    });
  }

  Future<void> _save() async {
    if (!_changed || _busy) return;
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    try {
      final key = _keys.putIfAbsent('$_enabled:$_day', newIdempotencyKey);
      final saved = await ref
          .read(weeklyReviewApiProvider)
          .saveSettings(
            enabled: _enabled != widget.current.enabled ? _enabled : null,
            day: _day != widget.current.day ? _day : null,
            idempotencyKey: key,
          );
      Haptics.success();
      ref.invalidate(weeklyReviewProvider);
      if (!mounted) return;
      setState(() => _phase = SavePhase.done);
      await Future<void>.delayed(
        Motion.of(context, const Duration(milliseconds: 420)),
      );
      if (mounted) Navigator.of(context).pop(saved);
    } on ApiException catch (e) {
      if (!mounted) return;
      Haptics.warn();
      setState(() {
        _phase = SavePhase.idle;
        _error = isOldServer(e)
            ? "This server can't save the weekly nudge from the app yet. Update the server."
            : e.plainMessage;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final bell = _enabled ? LucideIcons.bellRing : LucideIcons.bellOff;
    final tint = _enabled ? c.amber : c.ink3;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: 'Weekly nudge',
            leading: SheetAction(
              'Cancel',
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
            ),
          ),
          Flexible(
            child: ScrollFade(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.gutter,
                  AppSpace.s,
                  AppSpace.gutter,
                  AppSpace.s,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: AnimatedContainer(
                        duration: Motion.of(context, Motion.base),
                        curve: Motion.settle,
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: tint.withValues(alpha: 0.16),
                        ),
                        child: Pop(
                          value: _enabled,
                          child: Icon(bell, size: 32, color: tint),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.m),
                    Slab(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.m + 2,
                        vertical: AppSpace.xs,
                      ),
                      child: Semantics(
                        container: true,
                        toggled: _enabled,
                        label: 'Send me the review each week',
                        onTap: _busy ? null : () => _toggle(!_enabled),
                        excludeSemantics: true,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _busy ? null : () => _toggle(!_enabled),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSpace.s,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Send me the review each week',
                                    style: t.bodyLarge?.copyWith(
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: AppSpace.m),
                                Switch.adaptive(
                                  key: const ValueKey('weekly-switch'),
                                  value: _enabled,
                                  onChanged: _busy ? null : _toggle,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.m),
                    AnimatedOpacity(
                      duration: Motion.of(context, Motion.base),
                      opacity: _enabled ? 1 : 0.45,
                      child: IgnorePointer(
                        ignoring: !_enabled,
                        child: Slab(
                          padding: const EdgeInsets.all(AppSpace.m + 2),
                          child: SizedBox(
                            width: double.infinity,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Send it on', style: t.bodySmall),
                                const SizedBox(height: AppSpace.s),
                                Wrap(
                                  spacing: AppSpace.s,
                                  runSpacing: AppSpace.s,
                                  children: [
                                    for (final d in reviewDays)
                                      _DayChip(
                                        label: d.label,
                                        spoken: d.full,
                                        selected: d.value == _day,
                                        onTap: () => _pick(d.value),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.m),
                    AnimatedSwitcher(
                      duration: Motion.of(context, Motion.base),
                      child: Padding(
                        key: ValueKey('$_enabled:$_day'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.xs,
                        ),
                        child: Text(
                          _enabled
                              ? 'You get the review of the week before on ${reviewDayName(_day)}s, from 9 am. It shows up in Alerts.'
                              : 'The nudge is off. You can still open the review here any time.',
                          style: t.bodySmall,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: AppSpace.m),
                      InlineMessage(
                        warn: true,
                        icon: Icons.error_outline_rounded,
                        message: _error!,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.gutter,
              AppSpace.s,
              AppSpace.gutter,
              AppSpace.m,
            ),
            child: ProgressButton(
              label: 'Save',
              phase: _phase,
              onPressed: _changed ? _save : null,
            ),
          ),
        ],
      ),
    );
  }
}

/// One weekday as a pill: the short name on screen, the full name for
/// TalkBack, the chosen one filled.
class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.label,
    required this.spoken,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final String spoken;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      label: spoken,
      excludeSemantics: true,
      onTap: onTap,
      child: Pressable(
        scale: 0.94,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.fast),
            curve: Motion.settle,
            constraints: const BoxConstraints(
              minWidth: AppSizes.tapTarget,
              minHeight: AppSizes.tapTarget,
            ),
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.m),
            decoration: BoxDecoration(
              color: selected ? c.primary : c.card2,
              borderRadius: BorderRadius.circular(AppRadii.pill),
            ),
            // A Container with an alignment grows to fill a Wrap's row; this
            // centres the label and keeps the pill as wide as its text.
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                label,
                style: t.titleSmall?.copyWith(
                  color: selected ? c.onPrimary : c.ink,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

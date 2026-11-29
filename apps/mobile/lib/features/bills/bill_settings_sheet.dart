import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/bills_api.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/idempotency.dart';
import '../../core/bills.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'bills_look.dart';

/// Reminder settings. Returns the saved settings, or null if closed.
Future<BillSettings?> showBillSettingsSheet(
  BuildContext context,
  BillSettings current,
) => showAppSheet<BillSettings>(
  context,
  detents: false,
  guardDiscard: true,
  discardMessage: 'Your reminder settings have not been saved.',
  builder: (_) => BillSettingsSheet(current: current),
);

/// Switch reminders on or off and choose how many days ahead they arrive.
/// The days stepper dims while reminders are off; the sentence under it says
/// exactly what will happen.
class BillSettingsSheet extends ConsumerStatefulWidget {
  const BillSettingsSheet({super.key, required this.current});
  final BillSettings current;

  @override
  ConsumerState<BillSettingsSheet> createState() => _BillSettingsSheetState();
}

class _BillSettingsSheetState extends ConsumerState<BillSettingsSheet> {
  late bool _enabled = widget.current.enabled;
  late int _lead = widget.current.leadDays;
  SavePhase _phase = SavePhase.idle;
  String? _error;
  final Map<String, String> _keys = {};

  bool get _busy => _phase != SavePhase.idle;
  bool get _changed =>
      _enabled != widget.current.enabled || _lead != widget.current.leadDays;

  void _toggle(bool v) {
    Haptics.select();
    setState(() {
      _enabled = v;
      _error = null;
    });
  }

  void _step(int by) {
    final next = (_lead + by).clamp(BillSettings.minLead, BillSettings.maxLead);
    if (next == _lead || _busy) return;
    Haptics.select();
    setState(() {
      _lead = next;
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
      final key = _keys.putIfAbsent('$_enabled:$_lead', newIdempotencyKey);
      final saved = await ref
          .read(billsApiProvider)
          .saveSettings(
            enabled: _enabled != widget.current.enabled ? _enabled : null,
            leadDays: _lead != widget.current.leadDays ? _lead : null,
            idempotencyKey: key,
          );
      Haptics.success();
      ref.invalidate(billsProvider);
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
            ? "This server can't save reminders from the app yet. Update the server."
            : e.userMessage;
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
            title: 'Bill reminders',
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
                        label: 'Remind me before due dates',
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
                                    'Remind me before due dates',
                                    style: t.bodyLarge?.copyWith(
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: AppSpace.m),
                                Switch.adaptive(
                                  key: const ValueKey('reminders-switch'),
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
                          child: Row(
                            children: [
                              Expanded(
                                child: Semantics(
                                  label: 'Reminder lead time',
                                  value: leadText(_lead),
                                  liveRegion: true,
                                  excludeSemantics: true,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('Send it', style: t.bodySmall),
                                      Pop(
                                        value: _lead,
                                        child: Text(
                                          leadText(_lead),
                                          key: const ValueKey('lead-text'),
                                          style: t.titleMedium,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              _StepButton(
                                tooltip: 'One day later',
                                icon: LucideIcons.minus,
                                onPressed: _lead > BillSettings.minLead
                                    ? () => _step(-1)
                                    : null,
                              ),
                              const SizedBox(width: AppSpace.s),
                              _StepButton(
                                tooltip: 'One day earlier',
                                icon: LucideIcons.plus,
                                onPressed: _lead < BillSettings.maxLead
                                    ? () => _step(1)
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.m),
                    AnimatedSwitcher(
                      duration: Motion.of(context, Motion.base),
                      child: Padding(
                        key: ValueKey('$_enabled:$_lead'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.xs,
                        ),
                        child: Text(
                          _enabled
                              ? 'You get a reminder ${leadText(_lead)} each due date, from 9 am. It shows up in Alerts.'
                              : 'Reminders are off. Bills still show here, nothing is sent.',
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

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });
  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      scale: 0.9,
      child: IconButton.filledTonal(
        tooltip: tooltip,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          backgroundColor: c.card2,
          foregroundColor: c.ink,
          fixedSize: const Size(AppSizes.tapTarget, AppSizes.tapTarget),
        ),
        icon: Icon(icon, size: 20),
      ),
    );
  }
}

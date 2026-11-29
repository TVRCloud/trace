import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/anomalies.dart';
import '../../core/api/anomalies_api.dart';
import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/idempotency.dart';
import '../../core/category_style.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';

Future<void> showAnomalySettingsSheet(BuildContext context) =>
    showAppSheet<void>(
      context,
      detents: false,
      guardDiscard: true,
      discardMessage: 'Your alert settings have not been saved.',
      builder: (_) => const AnomalySettingsSheet(),
    );

/// A switch with a plain explainer, and the categories to stay quiet about. It loads the saved settings, then saves
/// only what moved.
class AnomalySettingsSheet extends ConsumerWidget {
  const AnomalySettingsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(anomalySettingsProvider);
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: 'Alert settings',
            leading: SheetAction(
              'Cancel',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          // The form stays while settings reload under it (pull to refresh on the inbox); only a first load shows skeletons.
          switch (async.value) {
            final value? => Flexible(child: _Form(current: value)),
            null when async.hasError => Padding(
              padding: const EdgeInsets.all(AppSpace.gutter),
              child: isOldServer(async.error!)
                  ? const InlineMessage(
                      warn: true,
                      icon: Icons.system_update_alt_rounded,
                      message: "This server can't save alert settings from the app yet. Update the server.",
                    )
                  : ErrorState(
                      message: async.error is ApiException
                          ? (async.error! as ApiException).plainMessage
                          : "Couldn't load your settings.",
                      onRetry: () => ref.invalidate(anomalySettingsProvider),
                    ),
            ),
            null => const Padding(
              padding: EdgeInsets.all(AppSpace.gutter),
              child: SkeletonRows(count: 2, standalone: true),
            ),
          },
        ],
      ),
    );
  }
}

class _Form extends ConsumerStatefulWidget {
  const _Form({required this.current});
  final AnomalySettings current;

  @override
  ConsumerState<_Form> createState() => _FormState();
}

class _FormState extends ConsumerState<_Form> {
  // What the form started from: the diff is against this, even if the settings reload under an open sheet.
  late final bool _wasEnabled = widget.current.enabled;
  late final Set<String> _was = {...widget.current.mutedCategories};
  late bool _enabled = _wasEnabled;
  late final Set<String> _muted = {..._was};
  final _name = TextEditingController();
  SavePhase _phase = SavePhase.idle;
  String? _error;
  String? _hint;
  final Map<String, String> _keys = {};

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _busy => _phase != SavePhase.idle;
  Set<String> get _added => _muted.difference(_was);
  Set<String> get _removed => _was.difference(_muted);
  bool get _changed =>
      _enabled != _wasEnabled || _added.isNotEmpty || _removed.isNotEmpty;

  void _toggle(bool v) {
    if (_busy) return;
    Haptics.select();
    setState(() {
      _enabled = v;
      _error = null;
    });
  }

  void _mute(String raw) {
    final n = muteName(raw);
    if (n == null) {
      setState(
        () => _hint = raw.trim().isEmpty
            ? null
            : 'Use 1 to ${AnomalySettings.maxName} characters.',
      );
      return;
    }
    if (_muted.contains(n)) {
      setState(() {
        _hint = '${categoryLabel(n)} is already quiet.';
        _name.clear();
      });
      return;
    }
    if (_muted.length >= AnomalySettings.maxMuted) {
      setState(
        () => _hint =
            'You can mute up to ${AnomalySettings.maxMuted} categories.',
      );
      return;
    }
    Haptics.select();
    setState(() {
      _muted.add(n);
      _name.clear();
      _hint = null;
      _error = null;
    });
  }

  void _unmute(String n) {
    if (_busy) return;
    Haptics.select();
    setState(() {
      _muted.remove(n);
      _hint = null;
      _error = null;
    });
  }

  Future<void> _save() async {
    if (!_changed || _busy) return;
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    final add = _added.toList()..sort();
    final remove = _removed.toList()..sort();
    final on = _enabled != _wasEnabled ? _enabled : null;
    try {
      final key = _keys.putIfAbsent(
        '$on|${add.join(',')}|${remove.join(',')}',
        newIdempotencyKey,
      );
      await ref
          .read(anomalySettingsProvider.notifier)
          .save(enabled: on, add: add, remove: remove, key: key);
      Haptics.success();
      if (!mounted) return;
      setState(() => _phase = SavePhase.done);
      await Future<void>.delayed(
        Motion.of(context, const Duration(milliseconds: 420)),
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      Haptics.warn();
      setState(() {
        _phase = SavePhase.idle;
        _error = e is! ApiException
            ? "Couldn't save. Check your connection and try again."
            : isOldServer(e)
            ? "This server can't save alert settings from the app yet. Update the server."
            : e.plainMessage;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final bell = _enabled ? LucideIcons.shieldAlert : LucideIcons.bellOff;
    final tint = _enabled ? c.amber : c.ink3;
    final muted = _muted.toList()..sort();
    // Categories from the alerts on screen that are not muted yet: one tap to quiet them.
    final seen = <String>{
      for (final a
          in ref.watch(anomaliesProvider).value?.items ?? const <Anomaly>[])
        if (muteName(a.category) != null) muteName(a.category)!,
    }..removeAll(_muted);
    final suggestions = (seen.toList()..sort()).take(8);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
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
                      label: 'Flag unusual spending',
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
                                  'Flag unusual spending',
                                  style: t.bodyLarge?.copyWith(
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpace.m),
                              Switch.adaptive(
                                key: const ValueKey('anomaly-switch'),
                                value: _enabled,
                                onChanged: _busy ? null : _toggle,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpace.s),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.xs,
                    ),
                    child: Text(
                      _enabled
                          ? 'You get an alert when an expense is far above your usual for its category, the same amount is charged twice within minutes, or a category runs well above its usual month. It uses only your own history.'
                          : 'Alerts are off. Unusual spending is not flagged, and no new alerts come in. Your old ones stay here.',
                      style: t.bodySmall,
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
                              Text('Stay quiet about', style: t.titleSmall),
                              const SizedBox(height: 2),
                              Text(
                                'No alerts for these categories, like rent or a monthly bill that is always big.',
                                style: t.bodySmall,
                              ),
                              const SizedBox(height: AppSpace.s),
                              if (muted.isEmpty)
                                Text(
                                  'No categories muted.',
                                  style: t.bodySmall?.copyWith(color: c.ink3),
                                )
                              else
                                Wrap(
                                  spacing: AppSpace.s,
                                  runSpacing: AppSpace.s,
                                  children: [
                                    for (final n in muted)
                                      _NameChip(
                                        key: ValueKey('muted-$n'),
                                        label: categoryLabel(n),
                                        on: true,
                                        onTap: () => _unmute(n),
                                      ),
                                  ],
                                ),
                              if (suggestions.isNotEmpty) ...[
                                const SizedBox(height: AppSpace.m),
                                Text('From your alerts', style: t.bodySmall),
                                const SizedBox(height: AppSpace.s),
                                Wrap(
                                  spacing: AppSpace.s,
                                  runSpacing: AppSpace.s,
                                  children: [
                                    for (final n in suggestions)
                                      _NameChip(
                                        key: ValueKey('suggest-$n'),
                                        label: categoryLabel(n),
                                        on: false,
                                        onTap: () => _mute(n),
                                      ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: AppSpace.m),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: TextField(
                                      key: const ValueKey('anomaly-name'),
                                      controller: _name,
                                      enabled: !_busy,
                                      maxLength: AnomalySettings.maxName,
                                      textInputAction: TextInputAction.done,
                                      onSubmitted: _mute,
                                      decoration: InputDecoration(
                                        labelText: 'Another category',
                                        hintText: 'rent',
                                        counterText: '',
                                        fillColor: c.bg,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: AppSpace.s),
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: IconButton.filledTonal(
                                      key: const ValueKey('anomaly-add'),
                                      tooltip: 'Mute this category',
                                      onPressed: _busy
                                          ? null
                                          : () => _mute(_name.text),
                                      icon: const Icon(
                                        LucideIcons.plus,
                                        size: 20,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (_hint != null)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: AppSpace.xs,
                                  ),
                                  child: Text(
                                    _hint!,
                                    style: t.bodySmall?.copyWith(color: c.ink2),
                                  ),
                                ),
                            ],
                          ),
                        ),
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
    );
  }
}

/// A category as a pill: filled with a cross when muted (tap to unmute), plain with a plus when offered (tap to mute).
class _NameChip extends StatelessWidget {
  const _NameChip({
    super.key,
    required this.label,
    required this.on,
    required this.onTap,
  });
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final fg = on ? c.onPrimary : c.ink;
    return Semantics(
      button: true,
      label: on ? 'Unmute $label' : 'Mute $label',
      excludeSemantics: true,
      onTap: onTap,
      child: Pressable(
        scale: 0.94,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: AppSizes.tapTarget),
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.m),
            decoration: BoxDecoration(
              color: on ? c.primary : c.card2,
              borderRadius: BorderRadius.circular(AppRadii.pill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    label,
                    style: t.titleSmall?.copyWith(
                      color: fg,
                      fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  on ? LucideIcons.x : LucideIcons.plus,
                  size: 14,
                  color: fg,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../shared/motion.dart';
import '../../theme/tokens.dart';
import 'txn_sheet_parts.dart';

enum SubmitPhase { idle, busy, done }

/// The primary action of a sheet. Idle shows the label; busy a spinner and
/// the busy label; done a check that scales in, so a save reads as
/// finished before the sheet closes. [tint] recolours it (a debit, a
/// credit); null keeps the theme's colour.
class SheetPrimaryButton extends StatelessWidget {
  const SheetPrimaryButton({
    super.key,
    required this.label,
    required this.busyLabel,
    required this.onPressed,
    this.phase = SubmitPhase.idle,
    this.tint,
  });
  final String label;
  final String busyLabel;
  final VoidCallback? onPressed;
  final SubmitPhase phase;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final working = phase != SubmitPhase.idle;
    final fill = tint ?? c.primary;
    final on = tint == null ? c.onPrimary : onTxnTint(context);
    return Semantics(
      liveRegion: true,
      child: SizedBox(
        height: AppSizes.button,
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.base),
          curve: Motion.settle,
          child: FilledButton(
            onPressed: phase == SubmitPhase.idle ? onPressed : null,
            style: FilledButton.styleFrom(
              backgroundColor: fill,
              foregroundColor: on,
              disabledBackgroundColor: working ? fill : c.ink.withValues(alpha: 0.08),
              disabledForegroundColor: working ? on : c.ink3,
              minimumSize: const Size.fromHeight(AppSizes.button),
            ),
            child: AnimatedSwitcher(
              duration: Motion.of(context, Motion.fast),
              switchInCurve: Motion.settle,
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: ScaleTransition(scale: Tween(begin: 0.8, end: 1.0).animate(a), child: child),
              ),
              child: switch (phase) {
                SubmitPhase.idle => Text(label, key: const ValueKey('idle')),
                SubmitPhase.busy => Row(
                  key: const ValueKey('busy'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: on)),
                    const SizedBox(width: 10),
                    // "Weak connection, still saving…" wraps at large text instead of overflowing.
                    Flexible(child: Text(busyLabel, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis)),
                  ],
                ),
                SubmitPhase.done => Icon(
                  LucideIcons.check,
                  key: const ValueKey('done'),
                  size: 26,
                  semanticLabel: 'Done',
                  color: on,
                ),
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// How long the check shows before a sheet closes (none with animations off).
Duration doneHold(BuildContext context) => Motion.of(context, const Duration(milliseconds: 520));

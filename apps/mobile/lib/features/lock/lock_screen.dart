import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_lock.dart';
import '../../shared/brand_mark.dart';
import '../../shared/haptics.dart';
import '../../theme/tokens.dart';

/// Covers the whole app while it is locked. Asks for the screen lock on its
/// own as soon as it appears; the button asks again if that was dismissed.
/// Nothing behind it can be reached: it absorbs every touch and is opaque.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> with WidgetsBindingObserver {
  bool _asking = false;
  String? _note;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _ask());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back to a locked app asks again.
    if (state == AppLifecycleState.resumed && !_asking) _ask();
  }

  Future<void> _ask() async {
    if (_asking || !mounted) return;
    setState(() {
      _asking = true;
      _note = null;
    });
    final outcome = await ref.read(appAuthProvider).authenticate('Unlock Trace');
    if (!mounted) return;
    switch (outcome) {
      case AuthOutcome.success:
        Haptics.success();
        ref.read(appLockedProvider.notifier).unlock();
        return;
      case AuthOutcome.notSet:
        // The screen lock was removed since the app lock was turned on: do
        // not lock the person out of their own data.
        ref.read(appLockedProvider.notifier).unlock();
        return;
      case AuthOutcome.cancelled:
        setState(() => _note = null);
      case AuthOutcome.failed:
        setState(() => _note = "Couldn't check your screen lock. Try again.");
    }
    if (mounted) setState(() => _asking = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      label: 'Trace is locked',
      child: ColoredBox(
        color: c.bg,
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.l),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const BrandMark(size: 88),
                    const SizedBox(height: AppSpace.l),
                    Text('Locked', style: t.headlineSmall),
                    const SizedBox(height: AppSpace.s),
                    Text(
                      'Use your fingerprint, face or screen lock to open your balances.',
                      textAlign: TextAlign.center,
                      style: t.bodyMedium,
                    ),
                    if (_note != null) ...[
                      const SizedBox(height: AppSpace.m),
                      Text(_note!, textAlign: TextAlign.center, style: t.bodySmall?.copyWith(color: c.expense)),
                    ],
                    const SizedBox(height: AppSpace.l),
                    FilledButton.icon(
                      onPressed: _asking ? null : _ask,
                      icon: const Icon(LucideIcons.fingerprint),
                      label: const Text('Unlock'),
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

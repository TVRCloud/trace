import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/offline/connectivity.dart';
import '../core/offline/pending_writes.dart';
import '../features/accounts/account_sheet.dart' show reopenAccountDraft;
import '../features/activity/add_transaction_flow.dart';
import '../features/budgets/budget_sheet.dart' show reopenBudgetDraft;
import '../features/recurring/recurring_sheet.dart' show reopenRecurringDraft;
import '../theme/tokens.dart';
import 'dialogs.dart';
import 'motion.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// The words of the offline banner (states.md section 4).
const offlineText = "You're offline. Showing saved data.";
const backOnlineText = 'Back online';

/// How long after launch the banner holds back.
const bannerStartupGrace = Duration(milliseconds: 2000);

/// False for [bannerStartupGrace] after the banner first mounts (the app's first frames), then true. The banner and
/// the shell's top padding both wait for it. The banner owns the timer (cancelled with it), so a tree that is never
/// mounted never starts one. A test that expects the banner at once pumps past the grace.
class BannerStarted extends Notifier<bool> {
  @override
  bool build() => false;

  void markStarted() {
    if (!state) state = true;
  }
}

final bannerStartedProvider = NotifierProvider<BannerStarted, bool>(BannerStarted.new);

/// Whether the banner has anything to say now (offline, saves waiting or failed), once start-up is over. The shell
/// uses it to hand the status-bar room to the banner.
final bannerShowingProvider = Provider<bool>(
  (ref) =>
      ref.watch(bannerStartedProvider) && (ref.watch(connectivityProvider) || ref.watch(pendingWritesProvider).isNotEmpty),
);

/// The persistent, non-blocking banner at the top of the tabs (states.md section 4) and the saves waiting on this
/// phone (ticket 56):
/// - offline: "You're offline. Showing saved data." for as long as it lasts, then "Back online" for 3 seconds;
/// - saves waiting: "Sending N…" with what they are;
/// - a save the server refused: "Couldn't save, tap to fix" ([onFix] reopens it).
///
/// It never pushes content during start-up: for [bannerStartupGrace] after launch ([bannerStartedProvider]) nothing
/// shows, so the first frames and the first loads are not shifted by a restored pending save or a first failed
/// request. After that, a real change of connection (offline, back online) or of the saves list still appears and
/// pushes content, animated. The shell reads the same provider so it keeps the status-bar room in step.
/// A polite live region: TalkBack reads a change without moving focus. Shows nothing when there is nothing to say.
class OfflineBanner extends ConsumerStatefulWidget {
  const OfflineBanner({super.key, required this.onFix});

  /// A failed save was tapped.
  final void Function(PendingWrite item) onFix;

  @override
  ConsumerState<OfflineBanner> createState() => _OfflineBannerState();
}

class _OfflineBannerState extends ConsumerState<OfflineBanner> {
  bool _backOnline = false;
  Timer? _hide;
  Timer? _grace;

  @override
  void initState() {
    super.initState();
    if (!ref.read(bannerStartedProvider)) {
      _grace = Timer(bannerStartupGrace, () => ref.read(bannerStartedProvider.notifier).markStarted());
    }
  }

  @override
  void dispose() {
    _hide?.cancel();
    _grace?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(connectivityProvider, (was, offline) {
      if (was == true && !offline) {
        setState(() => _backOnline = true);
        _hide?.cancel();
        _hide = Timer(const Duration(seconds: 3), () {
          if (mounted) setState(() => _backOnline = false);
        });
      } else if (offline && _backOnline) {
        _hide?.cancel();
        setState(() => _backOnline = false);
      }
    });
    final started = ref.watch(bannerStartedProvider);
    final offline = started && ref.watch(connectivityProvider);
    final pending = started ? ref.watch(pendingWritesProvider) : const <PendingWrite>[];
    final waiting = [
      for (final p in pending)
        if (!p.failed) p,
    ];
    final failed = [
      for (final p in pending)
        if (p.failed) p,
    ];

    final lines = <Widget>[
      if (offline)
        const _Line(
          key: Key('offlineBanner'),
          icon: LucideIcons.cloudOff,
          text: offlineText,
        )
      else if (started && _backOnline)
        const _Line(
          key: Key('backOnline'),
          icon: LucideIcons.cloudCheck,
          text: backOnlineText,
        ),
      if (waiting.isNotEmpty)
        _Line(
          key: const Key('pendingSending'),
          icon: LucideIcons.cloudUpload,
          text: waiting.length == 1
              ? 'Sending… ${waiting.first.label}'
              : 'Sending ${waiting.length} entries…',
        ),
      for (final f in failed)
        _Line(
          key: ValueKey('pendingFailed-${f.id}'),
          icon: LucideIcons.circleAlert,
          warn: true,
          text: "Couldn't save, tap to fix: ${f.label}",
          detail: f.error,
          onTap: () => widget.onFix(f),
        ),
    ];

    return AnimatedSize(
      duration: Motion.of(context, Motion.base),
      curve: Motion.settle,
      alignment: Alignment.topCenter,
      child: lines.isEmpty
          ? const SizedBox(width: double.infinity)
          : Semantics(
              container: true,
              liveRegion: true,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpace.gutter,
                    AppSpace.xs,
                    AppSpace.gutter,
                    0,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: lines,
                  ),
                ),
              ),
            ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({
    super.key,
    required this.icon,
    required this.text,
    this.detail,
    this.warn = false,
    this.onTap,
  });
  final IconData icon;
  final String text;
  final String? detail;
  final bool warn;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tt = Theme.of(context).textTheme;
    final ink = warn ? c.onWarningSurface : c.ink;
    final body = Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: AppSpace.xs),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.m,
        vertical: AppSpace.s,
      ),
      decoration: BoxDecoration(
        color: warn ? c.warningSurface : c.card2,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border.all(color: c.line),
      ),
      child: Row(
        children: [
          ExcludeSemantics(child: Icon(icon, size: 18, color: ink)),
          const SizedBox(width: AppSpace.s),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  text,
                  style: tt.bodySmall?.copyWith(
                    color: ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (detail != null)
                  Text(detail!, style: tt.bodySmall?.copyWith(color: ink)),
              ],
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return body;
    return Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.sm),
        onTap: onTap,
        child: body,
      ),
    );
  }
}

/// "Couldn't save, tap to fix": a refused transaction, account, recurring bill or budget reopens its own sheet with the
/// values it had (on top of the latest row after "Changed on another device") and leaves the list once saved there.
/// Anything else (settings, categories, a plan) says what happened and offers Try again or Discard.
Future<void> fixPendingWrite(BuildContext context, PendingWrite item) async {
  final pending = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(pendingWritesProvider.notifier);
  final draft = item.draft;
  if (item.kind == 'transaction' && draft != null) {
    if (await reopenTransactionDraft(context, draft, current: item.current)) {
      await pending.remove(item.id);
    }
    return;
  }
  if (draft != null && context.mounted) {
    final reopen = switch (item.kind) {
      'account' => reopenAccountDraft,
      'recurring' => reopenRecurringDraft,
      'budget' => reopenBudgetDraft,
      _ => null,
    };
    if (reopen != null && await reopen(context, item)) return;
  }
  if (!context.mounted) return;
  final choice = await showAppDialog<String>(
    context: context,
    builder: (ctx) => AppAlertDialog(
      title: const Text("Couldn't save"),
      content: Text(
        [item.label, if (item.error != null) item.error!].join('\n'),
      ),
      actions: [
        TextButton(
          style: dialogActionStyle(ctx, DialogAction.destructive),
          onPressed: () => Navigator.of(ctx).pop('discard'),
          child: const Text('Discard'),
        ),
        TextButton(
          style: dialogActionStyle(ctx, DialogAction.primary),
          onPressed: () => Navigator.of(ctx).pop('retry'),
          child: const Text('Try again'),
        ),
      ],
    ),
  );
  if (choice == 'discard') await pending.remove(item.id);
  if (choice == 'retry') await pending.retry(item.id);
}

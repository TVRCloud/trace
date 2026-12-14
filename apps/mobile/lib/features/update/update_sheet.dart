import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/update.dart';
import '../../core/update_models.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets/messages.dart';
import '../../shared/widgets/states.dart';
import '../../shared/widgets/tiles.dart';
import '../../theme/tokens.dart';
import 'update_notes.dart';

Future<void> showUpdateSheet(BuildContext context) =>
    showAppSheet<void>(context, detents: false, builder: (_) => const UpdateSheet());

/// The update flow in one sheet: what is new, then download, verify and
/// install, with the reasons and the one-time permission step in plain words.
class UpdateSheet extends ConsumerStatefulWidget {
  const UpdateSheet({super.key});

  @override
  ConsumerState<UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends ConsumerState<UpdateSheet> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from system Settings or the install prompt.
    if (state == AppLifecycleState.resumed) ref.read(appUpdateProvider.notifier).onResume();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appUpdateProvider);
    final n = ref.read(appUpdateProvider.notifier);
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final r = s.release;

    Widget body;
    switch (s.phase) {
      case UpdatePhase.checking:
        body = const Padding(padding: EdgeInsets.all(AppSpace.l), child: Center(child: CircularProgressIndicator()));
      case UpdatePhase.idle:
      case UpdatePhase.upToDate:
        body = const EmptyState(
          icon: Icons.verified_rounded,
          title: "You're up to date",
          message: 'This is the newest version.',
        );
      case UpdatePhase.failed when r == null:
        body = ErrorState(message: s.message ?? "Couldn't check for updates.", onRetry: () => n.check(force: true));
      default:
        body = _release(context, s, r!, n);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(
          title: 'Update',
          trailing: SheetAction('Done', strong: true, onPressed: () => Navigator.of(context).pop()),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.fromLTRB(
              AppSpace.gutter,
              AppSpace.s,
              AppSpace.gutter,
              AppSpace.l + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              body,
              if (s.phase == UpdatePhase.upToDate || s.phase == UpdatePhase.idle)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.m),
                  child: Text('Version ${ref.read(currentBuildProvider)}', textAlign: TextAlign.center, style: t.bodySmall?.copyWith(color: c.ink3)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _release(BuildContext context, UpdateState s, AppRelease r, AppUpdate n) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final size = r.sizeBytes == null ? null : formatBytes(r.sizeBytes!);
    final downloading = s.phase == UpdatePhase.downloading;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const TileIcon(Icons.system_update_rounded, size: 52, square: true, brand: true),
            const SizedBox(width: AppSpace.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Version ${r.version}', style: t.titleLarge),
                  Text(size == null ? 'New version available' : '$size · new version available', style: t.bodySmall),
                ],
              ),
            ),
          ],
        ),
        if (r.highlights.isNotEmpty || r.headline.isNotEmpty || r.notes.isNotEmpty) ...[
          const SizedBox(height: AppSpace.l),
          UpdateNotes(release: r),
        ],
        const SizedBox(height: AppSpace.l),
        if (s.phase == UpdatePhase.failed && s.message != null) ...[
          InlineMessage(message: s.message!, icon: Icons.error_outline_rounded, warn: true),
          const SizedBox(height: AppSpace.m),
        ],
        if (s.phase == UpdatePhase.needsPermission) ...[
          const InlineMessage(
            icon: Icons.shield_outlined,
            message:
                'Android needs your OK once before this app can install updates. Open settings, switch on '
                '"Allow from this source", then come back.',
          ),
          const SizedBox(height: AppSpace.m),
          FilledButton(
            onPressed: () {
              Haptics.select();
              n.openInstallSettings();
            },
            child: const Text('Open settings'),
          ),
        ] else if (downloading) ...[
          Semantics(
            label: 'Downloading, ${(s.progress * 100).round()} percent',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.pill),
              child: LinearProgressIndicator(value: s.progress == 0 ? null : s.progress, minHeight: 8, backgroundColor: c.line2),
            ),
          ),
          const SizedBox(height: AppSpace.s),
          Text('Downloading… ${(s.progress * 100).round()}%', textAlign: TextAlign.center, style: t.bodySmall),
          const SizedBox(height: AppSpace.m),
          OutlinedButton(onPressed: n.cancelDownload, child: const Text('Cancel')),
        ] else if (s.phase == UpdatePhase.installing) ...[
          const InlineMessage(
            icon: Icons.hourglass_top_rounded,
            message: 'Waiting for Android to confirm the install. Your captures and settings are kept.',
          ),
        ] else ...[
          if (s.phase != UpdatePhase.failed) ...[
            Text(
              'This app is installed outside Google Play, so Android asks you to allow it to install updates once. '
              'It checks the file against a fingerprint from your server before installing.',
              style: t.bodySmall?.copyWith(color: c.ink2),
            ),
            const SizedBox(height: AppSpace.m),
          ],
          FilledButton(
            onPressed: () {
              Haptics.select();
              n.install();
            },
            child: Text(s.phase == UpdatePhase.failed ? 'Try again' : 'Download and install'),
          ),
          const SizedBox(height: AppSpace.s),
          TextButton(
            onPressed: () {
              n.dismiss();
              Navigator.of(context).pop();
            },
            child: const Text('Not now'),
          ),
        ],
      ],
    );
  }
}

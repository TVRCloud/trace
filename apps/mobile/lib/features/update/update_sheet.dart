import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/update.dart';
import '../../core/update_models.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../shared/skeleton.dart';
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
        body = const _ReleaseSkeleton();
      case UpdatePhase.idle:
      case UpdatePhase.upToDate:
        body = const EmptyState(
          icon: LucideIcons.badgeCheck,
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
        const SheetHeader(title: 'Update'),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.fromLTRB(
              AppSpace.gutter,
              0,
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
              // One way out per state, never a header Done: the header has no action so it cannot change height
              // between states at large text. Here nothing else leaves the sheet, so a Close button does.
              if (s.phase == UpdatePhase.upToDate || s.phase == UpdatePhase.idle || (s.phase == UpdatePhase.failed && r == null))
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.s),
                  child: TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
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
            const TileIcon(LucideIcons.download, size: 52, square: true, brand: true),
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
          InlineMessage(message: s.message!, icon: LucideIcons.circleAlert, warn: true),
          const SizedBox(height: AppSpace.m),
        ],
        if (s.phase == UpdatePhase.needsPermission) ...[
          const InlineMessage(
            icon: LucideIcons.shield,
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
          const SizedBox(height: AppSpace.s),
          TextButton(
            onPressed: () {
              n.dismiss();
              Navigator.of(context).pop();
            },
            child: const Text('Not now'),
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
          OutlinedButton(onPressed: n.cancelDownload, child: const Text('Cancel download')),
        ] else if (s.phase == UpdatePhase.installing) ...[
          const InlineMessage(
            icon: LucideIcons.hourglass,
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

/// The sheet while it asks for the newest version: the shape of the release body (icon row, "What's new" with a
/// headline and three highlights, the install note, the two buttons), so the shrink-wrapped sheet does not grow when
/// the release arrives. The lines of each text are counted from a sample of it at the width the real one has, so the
/// lines drawn are the lines a real release wraps to at the person's text size.
class _ReleaseSkeleton extends StatelessWidget {
  const _ReleaseSkeleton();

  static int _lines(BuildContext context, String text, TextStyle? style, double width) {
    final p = TextPainter(
      text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: width < 1 ? 1 : width);
    final n = p.computeLineMetrics().length;
    p.dispose();
    return n < 1 ? 1 : n;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SkeletonRegion(
      label: 'Checking for updates',
      child: LayoutBuilder(
        builder: (context, box) {
          final full = box.maxWidth;
          final beside = full - 52 - AppSpace.m;
          final dot = TextPainter(
            text: TextSpan(text: '\u2022', style: DefaultTextStyle.of(context).style.merge(t.bodyMedium)),
            textDirection: TextDirection.ltr,
            textScaler: MediaQuery.textScalerOf(context),
          )..layout();
          final bullet = full - dot.width - AppSpace.s;
          dot.dispose();
          // The install button: 56 high, taller when its label wraps at large text (16 sp side padding).
          final label = TextPainter(
            text: TextSpan(
              text: 'Download and install',
              style: DefaultTextStyle.of(context).style.merge(t.labelLarge),
            ),
            textDirection: TextDirection.ltr,
            textScaler: MediaQuery.textScalerOf(context),
          )..layout(maxWidth: full - 32);
          final installHeight = label.height < AppSizes.button ? AppSizes.button : label.height;
          label.dispose();
          Widget bars(String sample, TextStyle? style, double width, double fraction) =>
              SkeletonText(style: style, widths: List.filled(_lines(context, sample, style, width), fraction));
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const SkeletonBox(width: 52, height: 52, radius: AppRadii.md),
                  const SizedBox(width: AppSpace.m),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        bars('Version 1.1.0', t.titleLarge, beside, 0.5),
                        bars('4.2 MB \u00B7 new version available', t.bodySmall, beside, 0.7),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.l),
              SkeletonText(style: t.labelMedium, widths: const [0.25]),
              const SizedBox(height: AppSpace.xs),
              bars('A calmer Home and faster loading', t.titleMedium, full, 0.6),
              const SizedBox(height: AppSpace.s),
              for (var i = 0; i < 3; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.xs),
                  child: bars('Screens no longer jump while they load', t.bodyMedium, bullet, i == 1 ? 0.8 : 0.95),
                ),
              const SizedBox(height: AppSpace.l),
              bars(
                'This app is installed outside Google Play, so Android asks you to allow it to install updates once. '
                'It checks the file against a fingerprint from your server before installing.',
                t.bodySmall,
                full,
                0.95,
              ),
              const SizedBox(height: AppSpace.m),
              SkeletonBox(height: installHeight, radius: AppRadii.pill),
              const SizedBox(height: AppSpace.s),
              const SkeletonBox(height: kMinInteractiveDimension, radius: AppRadii.pill),
            ],
          );
        },
      ),
    );
  }
}

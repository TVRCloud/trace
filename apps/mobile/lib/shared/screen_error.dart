import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/telemetry/reporter.dart';
import '../theme/tokens.dart';
import 'widgets/states.dart';
import 'widgets/tiles.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Makes a widget that throws while it builds show [ScreenError] instead of Flutter's red (debug) or grey (release)
/// box. Called once from `main`. The error itself is reported by the error handler `initTelemetry` installs (it runs
/// before this builder); the reference shown on screen is attached to that report as its `reference` tag.
void installCrashBoundary() {
  ErrorWidget.builder = (details) => ScreenError(reference: crashReference(details.exception));
}

/// The crash boundary (`docs/guidelines/states.md`, Errors, Crash): "This page didn't load. Something went wrong on
/// our side, not yours. Your data is safe." with Retry (builds the broken part again), Go home and the reference.
/// Where the broken part is small (a row in a list) a compact line takes its place instead of a whole page, so one
/// broken row never pushes the rest of the screen away.
class ScreenError extends StatelessWidget {
  const ScreenError({super.key, required this.reference});
  final String reference;

  static const title = "This page didn't load";
  static const message = 'Something went wrong on our side, not yours. Your data is safe.';

  /// Builds the part that failed again: the element right above this one is the widget whose build threw.
  void _retry(BuildContext context) {
    context.visitAncestorElements((e) {
      e.markNeedsBuild();
      return false;
    });
  }

  @override
  Widget build(BuildContext context) {
    // Above MaterialApp (no direction, no app theme) only plain words can be drawn.
    final colors = Theme.of(context).extension<AppColors>();
    if (Directionality.maybeOf(context) == null || colors == null) {
      return Directionality(
        textDirection: TextDirection.ltr,
        child: ColoredBox(
          color: AppColors.dark.bg,
          child: Center(
            child: Text(
              '$title. $message\nReference $reference',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: AppColors.dark.ink),
            ),
          ),
        ),
      );
    }
    // Retry works from this element (whose parent is the broken widget), not from the layout builder's context below.
    final self = context;
    return LayoutBuilder(
      builder: (context, box) {
        final roomy = box.maxHeight.isFinite && box.maxHeight >= 320 && box.maxWidth >= 280;
        return roomy ? _page(context, colors, () => _retry(self)) : _compact(context, colors, () => _retry(self));
      },
    );
  }

  Widget _page(BuildContext context, AppColors c, VoidCallback retry) {
    final t = Theme.of(context).textTheme;
    final router = GoRouter.maybeOf(context);
    return Material(
      color: c.bg,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpace.l),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: AppLayout.sheetMaxWidth),
              child: Semantics(
                liveRegion: true,
                container: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const TileIcon(LucideIcons.circleAlert, size: 56),
                    const SizedBox(height: AppSpace.m),
                    Semantics(
                      header: true,
                      child: Text(title, style: t.titleLarge, textAlign: TextAlign.center),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(message, style: t.bodyMedium, textAlign: TextAlign.center),
                    const SizedBox(height: AppSpace.l),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: AppSpace.s,
                      runSpacing: AppSpace.s,
                      children: [
                        FilledButton(onPressed: retry, child: const Text('Retry')),
                        if (router != null)
                          OutlinedButton(onPressed: () => router.go('/home'), child: const Text('Go home')),
                      ],
                    ),
                    const SizedBox(height: AppSpace.s),
                    ErrorReference(reference),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _compact(BuildContext context, AppColors c, VoidCallback retry) {
    final t = Theme.of(context).textTheme;
    return Material(
      type: MaterialType.transparency,
      child: Semantics(
        liveRegion: true,
        container: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.s),
          child: Row(
            children: [
              Icon(LucideIcons.circleAlert, size: 20, color: c.ink2),
              const SizedBox(width: AppSpace.s),
              Expanded(
                child: Text(
                  "This part didn't load. Reference $reference",
                  style: t.bodySmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton(onPressed: retry, child: const Text('Retry')),
            ],
          ),
        ),
      ),
    );
  }
}

/// A link to a page the app does not have (`GoRouter.errorBuilder`): "This page doesn't exist. It may have moved or
/// been deleted." with Go home.
class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpace.l),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: AppLayout.sheetMaxWidth),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const TileIcon(LucideIcons.searchX, size: 56),
                  const SizedBox(height: AppSpace.m),
                  Semantics(
                    header: true,
                    child: Text("This page doesn't exist", style: t.titleLarge, textAlign: TextAlign.center),
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Text('It may have moved or been deleted.', style: t.bodyMedium, textAlign: TextAlign.center),
                  const SizedBox(height: AppSpace.l),
                  FilledButton(onPressed: () => context.go('/home'), child: const Text('Go home')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

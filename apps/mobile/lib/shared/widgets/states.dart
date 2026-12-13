import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import '../../core/api/api_error.dart' show ApiException;
import '../../theme/tokens.dart';
import '../error_text.dart';
import '../skeleton.dart';
import 'tiles.dart';

/// Loading placeholder block, its own "Loading" node. Inside a [SkeletonRegion] use [SkeletonBox] instead.
class Skeleton extends StatelessWidget {
  const Skeleton({super.key, required this.height, this.radius = AppRadii.row});
  final double height;
  final double radius;
  @override
  Widget build(BuildContext context) => SkeletonRegion(child: SkeletonBox(height: height, radius: radius));
}

/// Loading placeholder shaped like a list of transaction rows (avatar,
/// two text lines, an amount), so the real rows land where the placeholder
/// was and nothing jumps. [standalone] draws one tile per row (Review),
/// otherwise one grouped card with dividers (Home, Activity).
class SkeletonRows extends StatelessWidget {
  const SkeletonRows({super.key, this.count = 3, this.standalone = false});
  final int count;
  final bool standalone;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fill = Color.alphaBlend(c.card2, c.bg);
    Widget bar(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(h / 2)),
    );
    Widget row() => Padding(
      padding: EdgeInsets.symmetric(
        horizontal: standalone ? AppSpace.m + 2 : AppSpace.gutter,
        vertical: standalone ? 14 : AppSpace.m,
      ),
      child: Row(
        children: [
          Container(width: AppSizes.tile, height: AppSizes.tile, decoration: BoxDecoration(color: fill, shape: BoxShape.circle)),
          const SizedBox(width: AppSpace.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [bar(120, 14), const SizedBox(height: AppSpace.s), bar(80, 11)],
            ),
          ),
          bar(56, 14),
        ],
      ),
    );
    Widget tile(Widget child) => DecoratedBox(
      decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(AppRadii.row)),
      child: child,
    );
    return SkeletonRegion(
        child: standalone
            ? Column(
                children: [
                  for (var i = 0; i < count; i++) ...[
                    if (i > 0) const SizedBox(height: AppSpace.rowGap),
                    tile(row()),
                  ],
                ],
              )
            : tile(
                Column(
                  children: [
                    for (var i = 0; i < count; i++) ...[
                      if (i > 0) Divider(indent: AppSpace.gutter + AppSizes.tile + AppSpace.m, height: 1),
                      row(),
                    ],
                  ],
                ),
              ),
    );
  }
}

/// Friendly empty state: icon, title, one line, optional action.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action});
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xl, horizontal: AppSpace.l),
      child: Column(
        children: [
          TileIcon(icon, size: 56),
          const SizedBox(height: AppSpace.m),
          Text(title, style: t.titleMedium, textAlign: TextAlign.center),
          if (message != null) ...[
            const SizedBox(height: 4),
            Text(message!, style: t.bodyMedium, textAlign: TextAlign.center),
          ],
          if (action != null) ...[const SizedBox(height: AppSpace.gutter), action!],
        ],
      ),
    );
  }
}

/// The words for a failed load, by cause (`docs/guidelines/states.md`, Errors): what happened and what to do.
({String title, String message}) errorCopy(Object? error, {String? subject, String? message}) {
  final couldnt = subject == null ? "Couldn't load" : "Couldn't load $subject";
  return switch (errorCauseOf(error)) {
    ErrorCause.offline => (title: couldnt, message: 'Check your connection and try again.'),
    ErrorCause.server => (
      title: 'Something went wrong on our side',
      message: 'Your data is safe. Try again in a minute.',
    ),
    ErrorCause.notFound => (title: "This isn't here any more", message: 'It may have moved or been deleted.'),
    ErrorCause.other => (title: couldnt, message: message ?? errorText(error)),
  };
}

/// "Reference 8f3a2c1d" in small secondary text with a copy button, so support can find the log line.
class ErrorReference extends StatelessWidget {
  const ErrorReference(this.reference, {super.key, this.center = true});
  final String reference;
  final bool center;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: center ? MainAxisAlignment.center : MainAxisAlignment.start,
      children: [
        Flexible(child: SelectableText('Reference $reference', style: t.bodySmall)),
        IconButton(
          tooltip: 'Copy reference',
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          icon: Icon(Icons.copy_rounded, color: context.colors.ink2),
          onPressed: () async {
            final messenger = ScaffoldMessenger.maybeOf(context);
            await Clipboard.setData(ClipboardData(text: reference));
            messenger
              ?..hideCurrentSnackBar()
              ..showSnackBar(const SnackBar(content: Text('Reference copied')));
          },
        ),
      ],
    );
  }
}

/// A page region that failed to load: an icon, a title and a line per cause (offline, server, not found, other),
/// Retry, and the reference when there is one. Pass [error] for the copy by cause; [message] alone keeps the old
/// single-line form. Shows nothing when there is simply no session (after Sign out). Announced when it appears.
class ErrorState extends StatelessWidget {
  const ErrorState({
    super.key,
    this.message,
    this.error,
    required this.onRetry,
    this.subject,
    this.reference,
    this.action,
  });

  /// Overrides the line under the title for an error the copy by cause does not know.
  final String? message;
  final Object? error;
  final VoidCallback? onRetry;

  /// What failed to load, for the title: "your accounts" reads "Couldn't load your accounts".
  final String? subject;

  /// Shown under the button; [error]'s request id when null.
  final String? reference;

  /// A way out instead of Retry (a not-found page: "Back to cards").
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    if (message == ApiException.notConnectedMessage || isNotConnected(error)) {
      return const SizedBox.shrink(); // no key (after Disconnect): nothing to retry, nothing to flash
    }
    final t = Theme.of(context).textTheme;
    final copy = errorCopy(error, subject: subject, message: message);
    final cause = errorCauseOf(error);
    final ref = reference ?? errorReference(error);
    final retry = onRetry == null || (cause == ErrorCause.notFound && action != null)
        ? null
        : OutlinedButton(onPressed: onRetry, child: const Text('Retry'));
    return Semantics(
      liveRegion: true,
      container: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.xl, horizontal: AppSpace.l),
        child: Column(
          children: [
            TileIcon(
              switch (cause) {
                ErrorCause.offline => Icons.cloud_off_outlined,
                ErrorCause.notFound => Icons.search_off_rounded,
                _ => Icons.error_outline_rounded,
              },
              size: 56,
            ),
            const SizedBox(height: AppSpace.m),
            Semantics(header: true, child: Text(copy.title, style: t.titleMedium, textAlign: TextAlign.center)),
            const SizedBox(height: AppSpace.xs),
            Text(copy.message, style: t.bodyMedium, textAlign: TextAlign.center),
            if (retry != null || action != null) ...[
              const SizedBox(height: AppSpace.gutter),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: AppSpace.s,
                runSpacing: AppSpace.s,
                children: [?action, ?retry],
              ),
            ],
            if (ref != null) ...[const SizedBox(height: AppSpace.s), ErrorReference(ref)],
          ],
        ),
      ),
    );
  }
}

/// The card-sized form of [ErrorState], for one part of a page that failed while the rest stands (a hero, a group of
/// rows): an icon, a title and a line by cause, and Retry, in a quiet warning card.
class InlineError extends StatelessWidget {
  const InlineError({super.key, required this.error, required this.onRetry, this.subject, this.message});
  final Object? error;
  final VoidCallback? onRetry;
  final String? subject;
  final String? message;

  @override
  Widget build(BuildContext context) {
    if (isNotConnected(error)) return const SizedBox.shrink();
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final copy = errorCopy(error, subject: subject, message: message);
    final ref = errorReference(error);
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.gutter, AppSpace.gutter, AppSpace.s),
        decoration: BoxDecoration(color: c.warningSurface, borderRadius: BorderRadius.circular(AppRadii.md)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  errorCauseOf(error) == ErrorCause.offline ? Icons.cloud_off_outlined : Icons.error_outline_rounded,
                  size: 20,
                  color: c.onWarningSurface,
                ),
                const SizedBox(width: AppSpace.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(copy.title, style: t.titleSmall?.copyWith(color: c.onWarningSurface)),
                      const SizedBox(height: 2),
                      Text(copy.message, style: t.bodyMedium?.copyWith(color: c.onWarningSurface)),
                      if (ref != null) ErrorReference(ref, center: false),
                    ],
                  ),
                ),
              ],
            ),
            if (onRetry != null)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: onRetry,
                  style: TextButton.styleFrom(foregroundColor: c.onWarningSurface),
                  child: const Text('Retry'),
                ),
              )
            else
              const SizedBox(height: AppSpace.s),
          ],
        ),
      ),
    );
  }
}

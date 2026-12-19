import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/notifications_api.dart';
import '../../core/dates.dart' show clockProvider;
import '../../core/money.dart';
import '../../core/notifications.dart';
import '../../core/offline/connectivity.dart';
import '../../core/providers.dart' show balanceHiddenProvider;
import '../../shared/async_view.dart';
import '../../shared/error_text.dart';
import '../../shared/haptics.dart';
import '../../shared/menu.dart';
import '../../shared/premium.dart';
import '../../shared/skeleton.dart';
import '../../shared/top_bar.dart';
import '../../shared/widgets/messages.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/states.dart';
import '../../shared/widgets/time_labels.dart';
import '../../theme/tokens.dart';

/// The inbox (`/notifications`, ADR 0038), pushed over the tabs from the bell: what Trace noticed, newest first. A tap
/// marks a row read and opens what it is about; the ••• menu deletes it; "Mark all read" clears the dots. Amounts are
/// in the detail line only, so Hide balance masks them (text and TalkBack).
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inbox = ref.watch(notificationsProvider);
    final anyUnread = inbox.value?.items.any((i) => i.unread) ?? false;
    return DetailScaffold(
      title: 'Notifications',
      onRefresh: () => ref.read(notificationsProvider.notifier).refresh(),
      actions: [
        // Always in the bar (disabled until there is something unread), so it never appears after the load.
        TopBarAction(
          key: const Key('markAllRead'),
          icon: LucideIcons.checkCheck,
          label: 'Mark all read',
          tooltip: 'Mark all as read',
          onPressed: anyUnread ? () => _markAll(context, ref) : null,
        ),
      ],
      children: [
        AsyncView<InboxState>(
          value: inbox,
          subject: 'your notifications',
          loading: const _InboxSkeleton(),
          onRetry: () => ref.invalidate(notificationsProvider),
          data: (state) => state.items.isEmpty && !state.hasMore
              ? const EmptyState(
                  key: Key('inboxEmpty'),
                  icon: LucideIcons.bell,
                  title: 'Nothing new',
                  message: 'Bill reminders, budget warnings and your weekly recap show up here.',
                )
              : _List(state: state),
        ),
      ],
    );
  }
}

/// The inbox while it loads: a grouped card of rows shaped like [NotificationRow] (token, title, body, the amount
/// line, the time, and the ••• column). The lines of each text are counted by laying out a sample of it at the width
/// the real row gives it, so the loaded rows land where these were at every text size.
class _InboxSkeleton extends StatelessWidget {
  const _InboxSkeleton();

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
    final title = t.bodyLarge?.copyWith(fontWeight: FontWeight.w500);
    Widget row(int i, double textWidth) {
      Widget bars(String sample, TextStyle? style, double fraction) =>
          SkeletonText(style: style, widths: List.filled(_lines(context, sample, style, textWidth), fraction));
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.m, 0, AppSpace.m),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(height: RowIcon.sizeOf(context), circle: true),
                    const SizedBox(width: AppSpace.m),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          bars('Rent is due tomorrow', title, i.isEven ? 0.55 : 0.45),
                          bars('Tap to add it or skip it.', t.bodyMedium, 0.9),
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: bars('\u20B915,000', t.bodyMedium, 0.25),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: bars('3 hours ago', t.bodySmall, 0.25),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 48),
        ],
      );
    }

    return SkeletonRegion(
      label: 'Loading notifications',
      child: LayoutBuilder(
        builder: (context, box) {
          // The card, minus the left padding, the token, its gap and the ••• column.
          final textWidth = box.maxWidth - AppSpace.gutter - RowIcon.sizeOf(context) - 14 - 48;
          return GroupedSection(
            children: [for (var i = 0; i < 5; i++) row(i, textWidth)],
          );
        },
      ),
    );
  }
}

void _say(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));

Future<void> _markAll(BuildContext context, WidgetRef ref) async {
  Haptics.select();
  try {
    await ref.read(notificationsProvider.notifier).markAllRead();
  } catch (e) {
    if (context.mounted) _say(context, "Couldn't mark them all as read. ${errorText(e)}");
  }
}

class _List extends ConsumerWidget {
  const _List({required this.state});
  final InboxState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(balanceHiddenProvider);
    final now = ref.read(clockProvider)();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupedSection(
          children: [
            for (final n in state.items)
              NotificationRow(
                key: ValueKey(n.id),
                notification: n,
                hidden: hidden,
                now: now,
                onOpen: () => _open(context, ref, n),
                onDelete: () => _delete(context, ref, n),
                onMarkRead: n.unread ? () => _markRead(context, ref, n) : null,
              ),
          ],
        ),
        if (state.hasMore)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.m),
            child: state.moreError != null
                ? InlineMessage(
                    key: const Key('loadMoreError'),
                    icon: errorCauseOf(state.moreError) == ErrorCause.offline
                        ? LucideIcons.cloudOff
                        : LucideIcons.refreshCwOff,
                    message: "Couldn't load more. ${errorText(state.moreError)}",
                    action: TextButton(
                      onPressed: () => ref.read(notificationsProvider.notifier).loadMore(),
                      child: const Text('Retry'),
                    ),
                  )
                : state.loadingMore
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: AppSpace.s),
                    child: Center(
                      child: SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: 'Loading more'),
                      ),
                    ),
                  )
                : Center(
                    child: OutlinedButton(
                      key: const Key('loadMore'),
                      onPressed: () => ref.read(notificationsProvider.notifier).loadMore(),
                      child: const Text('Load more'),
                    ),
                  ),
          ),
      ],
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref, AppNotification n) async {
    Haptics.select();
    final route = notificationRoute(n.link, kind: n.kind, data: n.data);
    // Reading it is best effort: the row goes back to unread and a short line says so when the server refuses; the tap
    // still opens it. Offline there is nothing to ask, so it only opens.
    if (!ref.read(connectivityProvider)) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      unawaited(
        ref.read(notificationsProvider.notifier).markRead(n.id).catchError((_) {
          messenger
            ?..hideCurrentSnackBar()
            ..showSnackBar(const SnackBar(content: Text("Couldn't mark it as read")));
        }),
      );
    }
    // The tabs (Home, Activity, Plan, Accounts): go there (the inbox is left); the rest are pushed over the tabs.
    if (notificationTabRoutes.contains(route)) {
      context.go(route);
    } else {
      await context.push(route);
    }
  }

  Future<void> _markRead(BuildContext context, WidgetRef ref, AppNotification n) async {
    try {
      await ref.read(notificationsProvider.notifier).markRead(n.id);
    } catch (e) {
      if (context.mounted) _say(context, "Couldn't mark it as read. ${errorText(e)}");
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, AppNotification n) async {
    try {
      await ref.read(notificationsProvider.notifier).delete(n.id);
    } catch (e) {
      if (context.mounted) _say(context, "Couldn't delete it. ${errorText(e)}");
    }
  }
}

/// The glyph and colour of each kind.
(IconData, Color) _look(String kind) => switch (kind) {
  'bill_due' => (LucideIcons.calendarClock, RowColors.blue),
  'budget_near' => (LucideIcons.chartPie, RowColors.amber),
  'budget_over' => (LucideIcons.triangleAlert, RowColors.red),
  'review_digest' => (LucideIcons.circleCheck, RowColors.green),
  'weekly_recap' => (LucideIcons.chartColumn, RowColors.indigo),
  'announcement' => (LucideIcons.megaphone, RowColors.purple),
  _ => (LucideIcons.bell, RowColors.graphite),
};

/// One inbox row: the kind's token (an ember dot on it while unread), title, body, the detail line with amounts
/// ([hidden] masks them, and TalkBack says "amount hidden"), the time, and the ••• menu (Mark as read while unread, Delete).
class NotificationRow extends StatelessWidget {
  const NotificationRow({
    super.key,
    required this.notification,
    required this.hidden,
    required this.now,
    required this.onOpen,
    required this.onDelete,
    this.onMarkRead,
  });
  final AppNotification notification;
  final bool hidden;
  final DateTime now;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  /// Set only while the row is unread: puts "Mark as read" in the menu so it holds more than Delete.
  final VoidCallback? onMarkRead;

  @override
  Widget build(BuildContext context) {
    final n = notification;
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final (icon, color) = _look(n.kind);
    final detail = notificationDetail(n.kind, n.data, (p) => hidden ? hiddenMoney() : formatRupees(p));
    final spokenDetail = notificationDetail(n.kind, n.data, (p) => hidden ? 'amount hidden' : spokenPaise(p));
    final time = relativeTime(DateTime.fromMillisecondsSinceEpoch(n.createdAt), now: now);
    final label = [
      if (n.unread) 'Unread',
      n.title,
      if (n.body.isNotEmpty) n.body,
      ?spokenDetail,
      time,
    ].join('. ');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Semantics(
            button: true,
            label: label,
            excludeSemantics: true,
            onTap: onOpen,
            child: InkWell(
              onTap: onOpen,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.m, 0, AppSpace.m),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          RowIcon(icon, color: color),
                          if (n.unread)
                            Positioned(
                              top: -1,
                              right: -1,
                              child: DecoratedBox(
                                key: const Key('rowUnreadDot'),
                                decoration: BoxDecoration(
                                  color: c.hero,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: c.card, width: 1.5),
                                ),
                                child: const SizedBox.square(dimension: 10),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(width: AppSpace.m),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              n.title,
                              style: t.bodyLarge?.copyWith(
                                fontWeight: n.unread ? FontWeight.w600 : FontWeight.w500,
                                color: n.unread ? c.ink : c.ink2,
                              ),
                            ),
                            if (n.body.isNotEmpty) Text(n.body, style: t.bodyMedium?.copyWith(color: c.ink2)),
                            if (detail != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  detail,
                                  style: t.bodyMedium?.copyWith(
                                    color: c.ink,
                                    fontWeight: FontWeight.w500,
                                    fontFeatures: const [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ),
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(time, style: t.bodySmall?.copyWith(color: c.ink2)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.xs),
          child: AppMenuButton(
            tooltip: 'More',
            semanticLabel: 'Notification actions',
            items: [
              if (onMarkRead != null) AppMenuItem(icon: LucideIcons.check, label: 'Mark as read', onTap: onMarkRead!),
              AppMenuItem(icon: LucideIcons.trash2, label: 'Delete', destructive: true, onTap: onDelete),
            ],
          ),
        ),
      ],
    );
  }
}

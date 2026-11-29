import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/notifications_api.dart';
import '../../core/notifications.dart';
import '../../core/providers.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'notification_style.dart';

final _time = DateFormat.jm();
final _day = DateFormat('d MMM yyyy');

/// Alerts from the server (budget limits, goals reached, dues) in one inbox.
/// New ones are raised slabs with a glow in their colour; once read they sit
/// flat, so what still needs a look is what has depth. Reached from the bell
/// on the Plan tab.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  bool _loadingMore = false;

  void _said(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _toggle(AppNotification n) async {
    Haptics.select();
    try {
      await ref.read(notificationsProvider.notifier).setRead(n, !n.isRead);
    } on ApiException catch (e) {
      _said(e.userMessage);
    } catch (_) {
      _said("Couldn't update that notification.");
    }
  }

  /// An unusual-spending alert opens the alerts inbox, and counts as read.
  Future<void> _openAnomalies(AppNotification n) async {
    Haptics.select();
    final go = context.push<void>('/plan/anomalies');
    if (!n.isRead) await _toggle(n);
    await go;
  }

  Future<void> _markAll() async {
    Haptics.success();
    try {
      await ref.read(notificationsProvider.notifier).markAllRead();
    } on ApiException catch (e) {
      _said(e.userMessage);
    } catch (_) {
      _said("Couldn't mark them as read.");
    }
  }

  Future<void> _more() async {
    setState(() => _loadingMore = true);
    try {
      await ref.read(notificationsProvider.notifier).loadMore();
    } on ApiException catch (e) {
      _said(e.userMessage);
    } catch (_) {
      _said("Couldn't load earlier notifications.");
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(notificationsProvider);
    final unread = async.value?.unreadCount ?? 0;
    return DetailScaffold(
      showAlertsBell: false,
      title: 'Alerts',
      actions: [
        RoundIconButton(
          tooltip: 'Mark all as read',
          icon: LucideIcons.checkCheck,
          onPressed: unread > 0 ? _markAll : null,
        ),
      ],
      onRefresh: () => ref.read(notificationsProvider.notifier).refresh(),
      children: [
        ...switch (async) {
          AsyncData(:final value) when value.items.isEmpty => const [_Empty()],
          AsyncData(:final value) => _list(value),
          AsyncError(:final error) when async.value == null => [
            _errorView(error),
          ],
          _ => const [SkeletonRows(count: 4, standalone: true)],
        },
        const SizedBox(height: AppSpace.l),
      ],
    );
  }

  List<Widget> _list(NotificationsPage page) {
    final hidden = ref.watch(balanceHiddenProvider);
    final t = Theme.of(context).textTheme;
    final groups = <String, List<AppNotification>>{};
    for (final n in page.items) {
      groups.putIfAbsent(_dayLabel(n.createdAt), () => []).add(n);
    }
    var i = 0;
    return [
      staggered(0, _Summary(unread: page.unreadCount)),
      const SizedBox(height: AppSpace.m),
      for (final g in groups.entries) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.xs,
            AppSpace.s,
            0,
            AppSpace.s,
          ),
          child: Text(g.key, style: t.titleSmall),
        ),
        for (final n in g.value)
          staggered(
            ++i,
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.s),
              child: NotificationTile(
                notification: n,
                // An unusual-spending alert's body carries the amount: not shown while balances are hidden.
                hideBody: hidden && n.kind == NotificationKind.anomaly,
                onToggle: () => _toggle(n),
                onOpen: n.kind == NotificationKind.anomaly
                    ? () => _openAnomalies(n)
                    : null,
              ),
            ),
          ),
      ],
      if (page.hasMore)
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.s),
          child: Center(
            child: TextButton(
              onPressed: _loadingMore ? null : _more,
              child: Text(_loadingMore ? 'Loading' : 'Show earlier'),
            ),
          ),
        ),
    ];
  }

  Widget _errorView(Object error) {
    if (isOldServer(error)) {
      return InlineMessage(
        warn: true,
        icon: Icons.system_update_alt_rounded,
        message: "This server can't send notifications to the app yet. Update the server, then pull down to try again.",
        action: TextButton(
          onPressed: () => ref.invalidate(notificationsProvider),
          child: const Text('Try again'),
        ),
      );
    }
    return ErrorState(
      message: error is ApiException
          ? error.userMessage
          : "Couldn't load your notifications.",
      onRetry: () => ref.invalidate(notificationsProvider),
    );
  }
}

String _dayLabel(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final that = DateTime(d.year, d.month, d.day);
  final days = today.difference(that).inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Yesterday';
  return _day.format(d);
}

/// The one figure at the top: how many are waiting, counting up.
class _Summary extends StatelessWidget {
  const _Summary({required this.unread});
  final int unread;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    if (unread == 0) {
      return Row(
        children: [
          Icon(LucideIcons.circleCheck, size: 20, color: c.ink2),
          const SizedBox(width: AppSpace.s),
          Expanded(child: Text("You're all caught up", style: t.titleMedium)),
        ],
      );
    }
    return Semantics(
      label: '$unread unread',
      excludeSemantics: true,
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: AppSpace.s,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(end: unread.toDouble()),
            duration: Motion.of(context, Motion.slow),
            curve: Motion.settle,
            builder: (_, v, _) =>
                Text('${v.round()}', style: displayMoney(context, size: 40)),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text('unread', style: t.bodyMedium),
          ),
        ],
      ),
    );
  }
}

/// One notification. Unread: a slab with a glow in the kind's colour and a
/// dot on the icon. Read: flat, quieter. Tap to mark read; press and hold
/// to flip it either way.
class NotificationTile extends StatelessWidget {
  const NotificationTile({
    super.key,
    required this.notification,
    required this.onToggle,
    this.onOpen,
    this.hideBody = false,
  });
  final AppNotification notification;
  final VoidCallback onToggle;

  /// Set for an alert that has somewhere to go (unusual spending): a tap opens it instead of only marking it read.
  final VoidCallback? onOpen;

  /// Leave the body out (it holds an amount and balances are hidden).
  final bool hideBody;

  /// Slab to flat (and back) as one soft change: the height eases and the two
  /// looks cross-fade. Instant when animations are removed.
  Widget _swap(BuildContext context, Widget body) {
    if (Motion.reduced(context)) return body;
    return AnimatedSize(
      duration: Motion.base,
      curve: Motion.settle,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: Motion.base,
        switchInCurve: Motion.out,
        switchOutCurve: Curves.easeIn,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          children: [
            for (final w in previous)
              Positioned(left: 0, right: 0, top: 0, child: w),
            ?current,
          ],
        ),
        child: body,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final n = notification;
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final s = styleOf(n.kind);
    final read = n.isRead;
    final time = _time.format(n.createdAt);
    final icon = Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: AppSizes.tile,
          height: AppSizes.tile,
          decoration: BoxDecoration(
            color: s.color.withValues(alpha: read ? 0.12 : 0.2),
            borderRadius: BorderRadius.circular(AppRadii.sm),
          ),
          child: Icon(s.icon, size: 20, color: read ? c.ink2 : s.color),
        ),
        if (!read)
          Positioned(
            top: -3,
            right: -3,
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: c.expense,
                shape: BoxShape.circle,
                border: Border.all(color: c.card, width: 2),
              ),
            ),
          ),
      ],
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          n.title,
          style: t.titleSmall?.copyWith(
            fontWeight: read ? FontWeight.w500 : FontWeight.w700,
          ),
        ),
        if (n.body.isNotEmpty && !hideBody) ...[
          const SizedBox(height: 2),
          Text(
            n.body,
            style: t.bodySmall?.copyWith(color: read ? c.ink3 : c.ink2),
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
          ),
        ],
        if (n.kind == NotificationKind.weekly) ...[
          const SizedBox(height: AppSpace.xs),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(AppSizes.tapTarget, AppSizes.tapTarget),
                foregroundColor: c.link,
              ),
              onPressed: () {
                Haptics.select();
                context.push('/plan/weekly-review');
              },
              icon: const Icon(LucideIcons.calendarRange, size: 16),
              label: const Text('Open the weekly review'),
            ),
          ),
        ],
        if (n.kind == NotificationKind.anomaly && onOpen != null) ...[
          const SizedBox(height: AppSpace.xs),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(AppSizes.tapTarget, AppSizes.tapTarget),
                foregroundColor: c.link,
              ),
              onPressed: onOpen,
              icon: const Icon(LucideIcons.shieldAlert, size: 16),
              label: const Text('See unusual spending'),
            ),
          ),
        ],
        const SizedBox(height: 4),
        Text(time, style: t.bodySmall?.copyWith(fontSize: 12, color: c.ink3)),
      ],
    );
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        icon,
        const SizedBox(width: AppSpace.m),
        Expanded(child: text),
      ],
    );
    final body = read
        ? Padding(
            key: const ValueKey('read'),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.gutter,
              vertical: AppSpace.m,
            ),
            child: row,
          )
        : Slab(
            key: const ValueKey('unread'),
            tint: s.color,
            onTap: onOpen ?? onToggle,
            child: row,
          );
    return Semantics(
      container: true,
      button: !read || onOpen != null,
      onTap: read ? onOpen : (onOpen ?? onToggle),
      customSemanticsActions: {
        CustomSemanticsAction(label: read ? 'Mark as unread' : 'Mark as read'):
            onToggle,
      },
      label:
          '${n.title}. ${hideBody ? '' : n.body} $time. ${read ? 'Read' : 'Unread'}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // A read alert that has somewhere to go (unusual spending) still opens it; the unread one's Slab does.
        onTap: read ? onOpen : null,
        onLongPress: () {
          Haptics.select();
          onToggle();
        },
        child: _swap(context, body),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: AppSpace.xl,
        horizontal: AppSpace.l,
      ),
      child: Column(
        children: [
          ProgressRing(
            value: 1,
            color: c.income,
            size: 96,
            stroke: 7,
            semanticLabel: 'Nothing new',
            child: Icon(LucideIcons.bellRing, size: 30, color: c.income),
          ),
          const SizedBox(height: AppSpace.l),
          Text(
            "You're all caught up",
            style: t.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            'Budget limits, goals reached and due dates show up here.',
            style: t.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

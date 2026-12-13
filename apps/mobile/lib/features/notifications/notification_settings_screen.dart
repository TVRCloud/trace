import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/notifications_api.dart';
import '../../core/notifications.dart';
import '../../core/offline/pending_writes.dart';
import '../../core/offline/save_runner.dart';
import '../../shared/async_view.dart';
import '../../shared/haptics.dart';
import '../../shared/premium.dart';
import '../../shared/skeleton.dart';
import '../../shared/widgets/rows.dart';
import '../../theme/tokens.dart';
import '../settings/settings_conflict.dart';

/// What each switch says: the title, the line under it, the glyph and colour.
const _kinds = <({String kind, String title, String subtitle, IconData icon, Color color})>[
  (
    kind: 'bill_due',
    title: 'Bills due',
    subtitle: 'The day before and on the day, for bills you add yourself',
    icon: LucideIcons.calendarClock,
    color: RowColors.blue,
  ),
  (
    kind: 'budget_near',
    title: 'Budget near its limit',
    subtitle: 'When a budget reaches the percent you chose to be warned at',
    icon: LucideIcons.chartPie,
    color: RowColors.amber,
  ),
  (
    kind: 'budget_over',
    title: 'Budget over',
    subtitle: 'When a budget is used up',
    icon: LucideIcons.triangleAlert,
    color: RowColors.red,
  ),
  (
    kind: 'review_digest',
    title: 'Payments to review (8 pm)',
    subtitle: 'Once an evening, when captured payments are waiting',
    icon: LucideIcons.circleCheck,
    color: RowColors.green,
  ),
  (
    kind: 'weekly_recap',
    title: 'Weekly recap',
    subtitle: 'The first morning of your week, about the week just ended',
    icon: LucideIcons.chartColumn,
    color: RowColors.indigo,
  ),
];

/// Settings > Notifications (`/settings/notifications`): one switch per kind, saved through [SaveRunner] with
/// `X-Base-Updated-At`. A switched-off kind is not made at all, so the inbox stays quiet about it. Quiet hours and
/// amounts in push arrive with push (release 2).
class NotificationSettingsScreen extends ConsumerStatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  ConsumerState<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends ConsumerState<NotificationSettingsScreen> {
  /// The answer to this screen's own last save: its `updatedAt` is the base of the next one.
  NotificationSettings? _saved;

  /// The value just asked for, shown while the save runs.
  final Map<String, bool> _asked = {};
  bool _busy = false;

  Future<void> _set(NotificationSettings current, String kind, String title, bool value) async {
    if (_busy) return;
    Haptics.select();
    final messenger = ScaffoldMessenger.of(context);
    final pending = ref.read(pendingWritesProvider.notifier);
    final api = ref.read(notificationsApiProvider);
    setState(() {
      _busy = true;
      _asked[kind] = value;
    });
    final result = await ref
        .read(saveRunnerProvider)
        .run<NotificationSettings>(() => api.updateSettings({kind: value}, baseUpdatedAt: current.updatedAt));
    String? text;
    SnackBarAction? action;
    switch (result) {
      case Saved<NotificationSettings>(:final value):
        if (value != null) {
          _saved = value;
        } else {
          _saved = null;
          ref.invalidate(notificationSettingsProvider);
        }
      case SaveOffline<NotificationSettings>(:final writes):
        text = "You're offline. Your change isn't saved yet.";
        action = SnackBarAction(
          label: 'Save when back',
          onPressed: () => unawaited(pending.add(kind: 'settings', label: title, writes: writes)),
        );
      case SaveConflict<NotificationSettings>(:final current):
        // Another device changed them first: say so and show the latest.
        text = settingsConflictText(const {}, current);
        _saved = null;
        ref.invalidate(notificationSettingsProvider);
      case SaveFailed<NotificationSettings>():
        text = result.message;
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _asked.remove(kind);
      });
    }
    if (text != null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text), action: action));
    }
  }

  @override
  Widget build(BuildContext context) {
    final loaded = ref.watch(notificationSettingsProvider);
    return DetailScaffold(
      title: 'Notifications',
      onRefresh: () async {
        _saved = null;
        ref.invalidate(notificationSettingsProvider);
        try {
          await ref.read(notificationSettingsProvider.future);
        } catch (_) {
          // The error state shows it.
        }
      },
      children: [
        AsyncView<NotificationSettings>(
          value: loaded,
          subject: 'your notification settings',
          loading: const SkeletonRegion(
            label: 'Loading notification settings',
            child: SkeletonListRow(count: 5, trailing: false),
          ),
          onRetry: () => ref.invalidate(notificationSettingsProvider),
          data: (fromServer) {
            final s = _saved != null && _saved!.updatedAt >= fromServer.updatedAt ? _saved! : fromServer;
            return GroupedSection(
              header: 'Tell me about',
              footer: 'They show up in the bell at the top of each tab. A kind you switch off is not made at all.',
              children: [
                for (final k in _kinds)
                  ListRow(
                    key: Key('switch-${k.kind}'),
                    leading: RowIcon(k.icon, color: k.color),
                    title: k.title,
                    subtitle: k.subtitle,
                    trailing: Switch(
                      value: _asked[k.kind] ?? s.on(k.kind),
                      onChanged: _busy ? null : (v) => _set(s, k.kind, k.title, v),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

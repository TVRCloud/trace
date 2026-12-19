import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/notifications_api.dart';
import '../../core/native/push_native.dart' show PushPermission;
import '../../core/notifications.dart';
import '../../core/offline/connectivity.dart';
import '../../core/offline/pending_writes.dart';
import '../../core/offline/save_runner.dart';
import '../../core/push.dart';
import '../../shared/async_view.dart';
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/premium.dart';
import '../../shared/skeleton.dart';
import '../../shared/widgets/rows.dart';
import '../../theme/tokens.dart';
import '../settings/skeleton_group.dart';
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
    subtitle: 'When a budget reaches your warning level',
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
  (
    kind: 'announcement',
    title: 'Messages from Trace',
    subtitle: 'Now and then, a note from the Trace team',
    icon: LucideIcons.megaphone,
    color: RowColors.purple,
  ),
];

/// Settings > Notifications (`/settings/notifications`): phone notifications (push) on top, then one switch per kind,
/// quiet hours and "Show amounts", each saved through [SaveRunner] with `X-Base-Updated-At`. A switched-off kind is not
/// made at all, so the inbox stays quiet about it. The push rows show only when this build and phone can do push.
class NotificationSettingsScreen extends ConsumerStatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  ConsumerState<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends ConsumerState<NotificationSettingsScreen> with WidgetsBindingObserver {
  /// The answer to this screen's own last save: its `updatedAt` is the base of the next one.
  NotificationSettings? _saved;

  /// The value just asked for, shown while the save runs.
  final Map<String, bool> _asked = {};
  bool _busy = false;
  bool _pushBusy = false;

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

  /// Back from Android's settings: the permission may have changed there.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) ref.invalidate(pushStatusProvider);
  }

  void _say(String text, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), action: action));
  }

  Future<void> _openAndroidSettings() async {
    try {
      await ref.read(pushNativeProvider).openSystemSettings();
    } on Object {
      if (mounted) _say("Couldn't open Android settings. Open them from your phone's Settings app.");
    }
  }

  /// A short explanation first; the system prompt follows only from "Continue" (never at launch).
  Future<bool> _explain() async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AppAlertDialog(
        title: const Text('Turn on phone notifications?'),
        content: const Text(
          'Trace will tell you about bills due, budgets and payments to review, even when the app is closed. '
          'Android asks you to allow notifications next. Amounts stay out of them unless you turn on Show amounts.',
        ),
        actions: [
          TextButton(
            style: dialogActionStyle(ctx, DialogAction.quiet),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Not now'),
          ),
          TextButton(
            style: dialogActionStyle(ctx, DialogAction.primary),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _togglePush(PushStatus status, bool value) async {
    if (_pushBusy) return;
    Haptics.select();
    final service = ref.read(pushServiceProvider);
    if (!value) {
      setState(() => _pushBusy = true);
      await service.turnOff();
      if (!mounted) return;
      ref.invalidate(pushStatusProvider);
      setState(() => _pushBusy = false);
      return;
    }
    if (!status.canShow && !await _explain()) return;
    if (!mounted) return;
    setState(() => _pushBusy = true);
    final result = await service.turnOn();
    if (!mounted) return;
    ref.invalidate(pushStatusProvider);
    setState(() => _pushBusy = false);
    switch (result) {
      case PushTurnOn.on:
        break;
      case PushTurnOn.blocked:
        _say(
          'Notifications are blocked for Trace in Android settings.',
          action: SnackBarAction(label: 'Open settings', onPressed: _openAndroidSettings),
        );
      case PushTurnOn.unavailable:
        _say("Phone notifications aren't available on this phone.");
      case PushTurnOn.failed:
        _say(
          ref.read(connectivityProvider)
              ? "You're offline. Connect to turn on phone notifications."
              : "Couldn't turn on phone notifications. Try again.",
        );
    }
  }

  Future<void> _pickQuiet(NotificationSettings current, {required bool start}) async {
    final minutes = start ? current.quietStart : current.quietEnd;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
      helpText: start ? 'Quiet from' : 'Quiet until',
    );
    if (picked == null || !mounted) return;
    final value = picked.hour * 60 + picked.minute;
    if (value == minutes) return;
    await _save(
      current,
      start ? 'quietStart' : 'quietEnd',
      'Quiet hours',
      (api) => api.updateSettings(null, quietStart: start ? value : null, quietEnd: start ? null : value, baseUpdatedAt: current.updatedAt),
      optimistic: false,
    );
  }

  Future<void> _set(NotificationSettings current, String kind, String title, bool value) => _save(
    current,
    kind,
    title,
    (api) => kind == 'showAmounts'
        ? api.updateSettings(null, showAmounts: value, baseUpdatedAt: current.updatedAt)
        : api.updateSettings({kind: value}, baseUpdatedAt: current.updatedAt),
    asked: value,
  );

  Future<void> _save(
    NotificationSettings current,
    String kind,
    String title,
    Future<NotificationSettings> Function(NotificationsApi api) call, {
    bool? asked,
    bool optimistic = true,
  }) async {
    if (_busy) return;
    Haptics.select();
    final messenger = ScaffoldMessenger.of(context);
    final pending = ref.read(pendingWritesProvider.notifier);
    final api = ref.read(notificationsApiProvider);
    setState(() {
      _busy = true;
      if (optimistic && asked != null) _asked[kind] = asked;
    });
    final result = await ref.read(saveRunnerProvider).run<NotificationSettings>(() => call(api));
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
    final settings = ref.watch(notificationSettingsProvider);
    final pushLoaded = ref.watch(pushStatusProvider);
    // Both are needed to lay the screen out once, so the push rows never pop in above rows already drawn.
    final loaded = settings.hasValue && !pushLoaded.hasValue && pushLoaded.isLoading
        ? const AsyncLoading<NotificationSettings>()
        : settings;
    final push = pushLoaded.value ?? const PushStatus(available: false, permission: PushPermission.denied, enabled: false);
    return DetailScaffold(
      title: 'Notifications',
      onRefresh: () async {
        _saved = null;
        ref.invalidate(notificationSettingsProvider);
        ref.invalidate(pushStatusProvider);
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
          loading: SkeletonRegion(
            label: 'Loading notification settings',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The same sections as the loaded screen, with its own words (rows, switches, footers).
                const SkeletonGroupedSection(
                  headerTop: 0,
                  headerText: 'On this phone',
                  rows: [
                    SkeletonRowSpec(
                      'Phone notifications',
                      subtitle: 'Off. Get alerts even when Trace is closed.',
                      trailingWidth: SkeletonRowSpec.switchWidth,
                    ),
                    SkeletonRowSpec('Android notification settings', chevron: true),
                  ],
                  footer: 'Sound, lock screen and each kind of alert can also be changed in Android settings.',
                ),
                SkeletonGroupedSection(
                  headerText: 'Tell me about',
                  rows: [
                    for (final k in _kinds)
                      SkeletonRowSpec(k.title, subtitle: k.subtitle, trailingWidth: SkeletonRowSpec.switchWidth),
                  ],
                  footer: 'They show up in the bell at the top of each tab. A kind you switch off is not made at all.',
                ),
                const SkeletonGroupedSection(
                  headerText: 'Quiet hours',
                  rows: [
                    SkeletonRowSpec('Quiet from', value: '10:00 PM', chevron: true),
                    SkeletonRowSpec('Quiet until', value: '7:00 AM', chevron: true),
                  ],
                  footer: 'Phone notifications wait until quiet hours end. They still show up in the bell.',
                ),
                const SkeletonGroupedSection(
                  header: false,
                  rows: [
                    SkeletonRowSpec(
                      'Show amounts',
                      subtitle: 'In phone notifications',
                      trailingWidth: SkeletonRowSpec.switchWidth,
                    ),
                  ],
                  footer:
                      'Off by default. With it on, amounts pass through Google\u2019s servers to reach this phone. Hide balance on this phone still hides them.',
                ),
              ],
            ),
          ),
          onRetry: () => ref.invalidate(notificationSettingsProvider),
          data: (fromServer) {
            final s = _saved != null && _saved!.updatedAt >= fromServer.updatedAt ? _saved! : fromServer;
            final available = push.row != PushRowState.unavailable;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _pushSection(push),
                GroupedSection(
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
                ),
                if (available) ...[
                  GroupedSection(
                    header: 'Quiet hours',
                    footer: 'Phone notifications wait until quiet hours end. They still show up in the bell.',
                    children: [
                      ListRow(
                        key: const Key('quiet-start'),
                        leading: const RowIcon(LucideIcons.moon, color: RowColors.indigo),
                        title: 'Quiet from',
                        value: _timeText(context, s.quietStart),
                        chevron: true,
                        onTap: _busy ? null : () => _pickQuiet(s, start: true),
                      ),
                      ListRow(
                        key: const Key('quiet-end'),
                        leading: const RowIcon(LucideIcons.sunrise, color: RowColors.amber),
                        title: 'Quiet until',
                        value: _timeText(context, s.quietEnd),
                        chevron: true,
                        onTap: _busy ? null : () => _pickQuiet(s, start: false),
                      ),
                    ],
                  ),
                  GroupedSection(
                    footer: 'Off by default. With it on, amounts pass through Google\u2019s servers to reach this phone. Hide balance on this phone still hides them.',
                    children: [
                      ListRow(
                        key: const Key('switch-showAmounts'),
                        leading: const RowIcon(LucideIcons.eye, color: RowColors.teal),
                        title: 'Show amounts',
                        subtitle: 'In phone notifications',
                        trailing: Switch(
                          value: _asked['showAmounts'] ?? s.showAmounts,
                          onChanged: _busy ? null : (v) => _set(s, 'showAmounts', 'Show amounts', v),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            );
          },
        ),
        const SizedBox(key: Key('notificationSettingsEnd'), height: 0),
      ],
    );
  }

  String _timeText(BuildContext context, int minutes) =>
      TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60).format(context);

  /// Phone notifications: the master row (Off, On, Blocked in Android settings) and Android's own
  /// settings. Not set up in this build, or no Google Play services: one plain row that says so.
  Widget _pushSection(PushStatus status) {
    final row = status.row;
    final master = switch (row) {
      PushRowState.unavailable => const ListRow(
        key: Key('push-master'),
        leading: RowIcon(LucideIcons.bellOff, color: RowColors.indigo),
        title: 'Phone notifications',
        subtitle: 'Not available in this build or on this phone',
      ),
      PushRowState.blocked => ListRow(
        key: const Key('push-master'),
        leading: const RowIcon.tinted(LucideIcons.bellOff, color: RowColors.red),
        title: 'Phone notifications',
        subtitle: 'Blocked in Android settings. Tap to open them.',
        warn: true,
        chevron: true,
        onTap: _openAndroidSettings,
      ),
      PushRowState.off || PushRowState.on => ListRow(
        key: const Key('push-master'),
        leading: const RowIcon(LucideIcons.bellRing, color: RowColors.indigo),
        title: 'Phone notifications',
        subtitle: row == PushRowState.on ? 'On for this phone' : 'Off. Get alerts even when Trace is closed.',
        trailing: Switch(
          value: row == PushRowState.on,
          onChanged: _pushBusy ? null : (v) => _togglePush(status, v),
        ),
      ),
    };
    return GroupedSection(
      headerTop: 0,
      header: 'On this phone',
      footer: row == PushRowState.unavailable
          ? 'Alerts still show up in the bell at the top of each tab.'
          : 'Sound, lock screen and each kind of alert can also be changed in Android settings.',
      children: [
        master,
        if (row != PushRowState.unavailable)
          ListRow(
            key: const Key('push-android-settings'),
            leading: const RowIcon(LucideIcons.settings, color: RowColors.teal),
            title: 'Android notification settings',
            chevron: true,
            onTap: _openAndroidSettings,
          ),
      ],
    );
  }
}


import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/native/capture_native.dart';
import '../../core/platform_capabilities.dart';
import '../../core/prefs.dart';
import '../../core/providers.dart';
import '../../core/realtime/realtime_dispatcher.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/time_labels.dart';
import '../../theme/tokens.dart';
import 'settings_screen.dart' show bankAppsCountProvider, senderCountProvider;

/// The status line and its dot colour for capture. The wording is read by tests and the QA matrix.
/// [captures] is false where the phone has no automatic capture.
(String, Color) captureStatusLine({required CaptureStatus? status, required CredentialStatus? creds, required bool captures}) {
  final s = status;
  final reconnect = creds?.reconnectNeeded ?? false;
  final broken =
      s != null &&
      ((s.sms.enabled && !s.sms.permissionGranted) || (s.notification.enabled && !s.notification.permissionGranted));
  final off = s != null && !s.sms.enabled && !s.notification.enabled;
  return switch (s) {
    _ when reconnect => ('Uploads paused', RowColors.amber),
    _ when !captures && creds == null => ('Checking…', RowColors.graphite),
    _ when !captures => ('Connected', RowColors.green),
    _ when broken => ('Capture needs permission', RowColors.amber),
    _ when off => ('Not reading bank messages', RowColors.graphite),
    null => ('Checking…', RowColors.graphite),
    final s when s.pendingCount > 0 => ('Capture on · ${s.pendingCount} waiting to send', RowColors.green),
    _ => ('Capture on · all sent', RowColors.green),
  };
}

/// The channel switches with a change on its way: [bool] is what was asked (a switch turned off shows off at once;
/// the native call and the permission screen then settle it). A channel in here ignores another tap (audit D24).
class _ChannelAsk extends Notifier<Map<CaptureChannel, bool>> {
  @override
  Map<CaptureChannel, bool> build() => const {};
  void ask(CaptureChannel ch, bool on) => state = {...state, ch: on};
  void done(CaptureChannel ch) => state = {...state}..remove(ch);
}

final _channelAskProvider = NotifierProvider.autoDispose<_ChannelAsk, Map<CaptureChannel, bool>>(_ChannelAsk.new);

/// Settings > Bank messages (`/settings/bank-messages`): everything about capture in one place: whether it is healthy,
/// the two switches, bank apps, sending now, the capture log, and the advanced items (extra SMS senders, unmatched
/// messages, the self-test, keeping capture running). Rows show only where the phone has them.
class BankMessagesScreen extends ConsumerWidget {
  const BankMessagesScreen({super.key});

  Future<void> _toggle(BuildContext context, WidgetRef ref, CaptureChannel ch, bool on) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final asking = ref.read(_channelAskProvider.notifier);
    if (ref.read(_channelAskProvider).containsKey(ch)) return;
    Haptics.select();
    final native = ref.read(captureNativeProvider);
    asking.ask(ch, on);
    try {
      if (on) {
        // Rationale first, OS prompt only from there.
        await context.push('/settings/rationale/${ch == CaptureChannel.sms ? 'sms' : 'notification'}');
      } else {
        await native.toggleChannel(ch, false);
      }
    } finally {
      container.read(outboxTickProvider.notifier).bump();
      // The status the tick reads next replaces the asked value.
      await container.read(captureStatusProvider.future).then<void>((_) {}).catchError((_) {});
      try {
        asking.done(ch);
      } on Object {
        // The screen was left meanwhile: nothing shows the asked value any more.
      }
    }
  }

  Future<void> _open(BuildContext context, WidgetRef ref, String path) async {
    await context.push(path);
    ref.invalidate(bankAppsCountProvider);
    ref.invalidate(senderCountProvider);
    ref.read(outboxTickProvider.notifier).bump();
  }

  Future<void> _sync(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final syncing = ref.read(syncingProvider.notifier);
    if (ref.read(syncingProvider)) return;
    final native = ref.read(captureNativeProvider);
    Haptics.select();
    syncing.set(true);
    String message;
    try {
      // Hold the spinner a beat so the action reads as done, not skipped.
      await Future.wait([native.syncNow(), Future<void>.delayed(const Duration(milliseconds: 700))]);
      final left = (await native.captureStatus()).pendingCount;
      Haptics.success();
      message = left == 0 ? 'Everything is sent' : '$left still waiting to send';
    } catch (_) {
      Haptics.warn();
      message = "Couldn't sync. Captures are kept and sent later.";
    } finally {
      syncing.set(false);
    }
    ref.read(outboxTickProvider.notifier).bump();
    // What this sent shows in Review, Activity, accounts and Home: one refresh of all of them.
    unawaited(ref.read(realtimeDispatcherProvider).afterWrite(const [Resource.captures]));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String? _count(AsyncValue<int> v) => switch (v) {
    AsyncData(:final value) => value == 0 ? 'None' : '$value',
    _ => null,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(captureStatusProvider).value;
    final creds = ref.watch(credentialStatusProvider).value;
    final caps = ref.watch(platformCapabilitiesProvider);
    final syncing = ref.watch(syncingProvider);
    final asked = ref.watch(_channelAskProvider);
    final apps = caps.notificationCapture ? ref.watch(bankAppsCountProvider) : null;
    final senders = caps.smsCapture ? ref.watch(senderCountProvider) : null;
    final (line, dot) = captureStatusLine(status: status, creds: creds, captures: caps.autoCapture);

    Widget channel(
      CaptureChannel ch,
      ChannelStatus? s, {
      required String title,
      required IconData icon,
      required Color color,
    }) {
      final needsFix = s != null && s.enabled && !s.permissionGranted;
      final route = '/settings/rationale/${ch == CaptureChannel.sms ? 'sms' : 'notification'}';
      return ListRow(
        leading: RowIcon(icon, color: color),
        title: title,
        subtitle: needsFix ? 'Needs permission' : null,
        warn: needsFix,
        onTap: needsFix ? () => _open(context, ref, route) : null,
        trailing: Switch(
          // Off shows at once; an On waits for the permission screen's answer.
          value: asked[ch] == false ? false : (s?.enabled ?? false),
          onChanged: s == null || asked.containsKey(ch) ? null : (v) => _toggle(context, ref, ch, v),
        ),
      );
    }

    final pending = status?.pendingCount ?? 0;
    final last = status?.lastSyncMillis;
    return DetailScaffold(
      title: 'Bank messages',
      children: [
        Padding(
          // 16 under the title (the page's own) and 24 to the Capture label (the group's top), no extra here.
          padding: EdgeInsets.zero,
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
              ),
              const SizedBox(width: AppSpace.s),
              Flexible(child: Text(line, style: Theme.of(context).textTheme.bodyLarge)),
            ],
          ),
        ),
        GroupedSection(
          header: 'Capture',
          footer: 'Only bank messages with an amount leave this phone. OTPs never do.',
          children: [
            if (caps.smsCapture)
              channel(
                CaptureChannel.sms,
                status?.sms,
                title: 'Bank SMS',
                icon: LucideIcons.messageSquare,
                color: RowColors.green,
              ),
            if (caps.notificationCapture)
              channel(
                CaptureChannel.notification,
                status?.notification,
                title: 'Bank-app notifications',
                icon: LucideIcons.bell,
                color: RowColors.indigo,
              ),
            if (apps != null)
              ListRow(
                leading: const RowIcon(LucideIcons.landmark, color: RowColors.blue),
                title: 'Bank apps',
                value: _count(apps),
                chevron: true,
                onTap: () => _open(context, ref, '/settings/bank-apps'),
              ),
          ],
        ),
        GroupedSection(
          header: 'Status',
          children: [
            ListRow(
              leading: RowIcon(pending == 0 ? LucideIcons.cloudCheck : LucideIcons.cloudUpload, color: RowColors.blue),
              title: syncing ? 'Sending…' : (pending == 0 ? 'All sent' : '$pending waiting to send'),
              subtitle: last == null
                  ? 'Not synced yet · tap to send now'
                  : 'Last sync ${relativeTime(DateTime.fromMillisecondsSinceEpoch(last))} · tap to send now',
              trailing: Spinning(active: syncing, child: const Icon(LucideIcons.refreshCw, size: 20)),
              onTap: syncing ? null : () => _sync(context, ref),
            ),
            ListRow(
              leading: const RowIcon(LucideIcons.history, color: RowColors.teal),
              title: 'Capture log',
              chevron: true,
              onTap: () {
                ref.read(activityTabProvider.notifier).set(ActivityTab.captures);
                context.go('/activity');
              },
            ),
          ],
        ),
        GroupedSection(
          header: 'Advanced',
          children: [
            if (senders != null)
              ListRow(
                leading: const RowIcon(LucideIcons.listChecks, color: RowColors.teal),
                title: 'Other senders to read',
                value: _count(senders),
                chevron: true,
                onTap: () => _open(context, ref, '/settings/senders'),
              ),
            if (caps.smsCapture || caps.notificationCapture)
              ListRow(
                leading: const RowIcon(LucideIcons.mailWarning, color: RowColors.purple),
                title: "Messages Trace couldn't read",
                chevron: true,
                onTap: () => _open(context, ref, '/settings/unmatched'),
              ),
            ListRow(
              leading: const RowIcon(LucideIcons.heartPulse, color: RowColors.green),
              title: 'Check capture',
              value: ref.watch(captureCheckedProvider) ? null : 'Not checked',
              chevron: true,
              onTap: () => _open(context, ref, '/settings/check'),
            ),
            if (caps.batteryHelp)
              ListRow(
                leading: const RowIcon(LucideIcons.batteryCharging),
                title: 'Keep capture running',
                value: status == null ? null : (status.batteryOptimizationIgnored ? 'On' : 'Set up'),
                warn: false,
                chevron: true,
                onTap: () => _open(context, ref, '/settings/battery'),
              ),
          ],
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/alerts.dart';
import '../../core/native/capture_native.dart';
import '../../core/providers.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';

enum RationaleChannel { sms, notification, alerts }

/// Pre-permission screen. One button, and it is the one that opens the
/// system prompt / system screen (it is not labelled "Allow").
class RationaleScreen extends ConsumerStatefulWidget {
  const RationaleScreen({super.key, required this.channel});
  final RationaleChannel channel;

  @override
  ConsumerState<RationaleScreen> createState() => _RationaleScreenState();
}

class _RationaleScreenState extends ConsumerState<RationaleScreen> with WidgetsBindingObserver {
  bool _busy = false;
  String? _status;
  bool _waitingForSettings = false;

  bool get _sms => widget.channel == RationaleChannel.sms;
  bool get _alerts => widget.channel == RationaleChannel.alerts;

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
    if (state == AppLifecycleState.resumed && _waitingForSettings) _checkListener();
  }

  Future<void> _checkListener() async {
    final s = await ref.read(captureNativeProvider).captureStatus();
    ref.read(outboxTickProvider.notifier).bump();
    if (!mounted) return;
    if (s.notification.permissionGranted) {
      context.pop();
    } else {
      setState(() => _status = 'Notification access is still off. Turn on "Expense Companion" in the list to finish.');
    }
  }

  Future<void> _continue() async {
    final native = ref.read(captureNativeProvider);
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      if (_alerts) {
        // Android 13 and later shows its own prompt here; earlier versions just switch it on.
        final on = await ref.read(alertsProvider.notifier).turnOn();
        if (on) {
          if (mounted) context.pop();
        } else {
          setState(
            () => _status =
                'Notifications are off for this app in Android settings, so alerts stay off. You can allow them in '
                'system Settings > Apps > Expense Companion > Notifications.',
          );
        }
      } else if (_sms) {
        final granted = await native.requestSmsPermission();
        if (granted) {
          await native.toggleChannel(CaptureChannel.sms, true);
          ref.read(outboxTickProvider.notifier).bump();
          if (mounted) context.pop();
        } else {
          setState(
            () => _status =
                'SMS access was not allowed, so SMS capture stays off. You can allow it later in '
                'system Settings > Apps > Expense Companion > Permissions.',
          );
        }
      } else {
        await native.toggleChannel(CaptureChannel.notification, true);
        _waitingForSettings = true;
        await native.openNotificationListenerSettings();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final points = _alerts
        ? const [
            (Icons.notifications_active_outlined, 'These are the same alerts you already see in the app, nothing more.'),
            (Icons.lock_outline, 'On the lock screen a notification only says "New alert". The details show once you unlock.'),
            (Icons.schedule_rounded, 'The phone checks your server every 15 minutes or so, only on a network.'),
            (Icons.toggle_off_outlined, 'Switch it off here any time. Signing out turns it off too.'),
          ]
        : _sms
        ? const [
            (Icons.filter_alt_outlined, 'Only bank senders (like VM-HDFCBK) that mention an amount are kept.'),
            (Icons.no_encryption_gmailerrorred_outlined, 'OTPs and verification codes are always dropped.'),
            (Icons.person_off_outlined, 'Messages from people never leave the phone.'),
            (Icons.lock_outline, 'Kept messages stay encrypted until your server has them, then are erased.'),
          ]
        : const [
            (Icons.apps_outlined, 'Only notifications from the bank apps you pick are read.'),
            (Icons.hourglass_top, 'Each waits 5 minutes for the bank SMS; if it arrives, only the SMS is sent.'),
            (Icons.no_encryption_gmailerrorred_outlined, 'OTPs are always dropped. Other apps are never read.'),
            (Icons.warning_amber_rounded, 'Notification values are marked for you to check.'),
          ];

    final c = context.colors;
    return Scaffold(
      appBar: AppBar(
        leadingWidth: 68,
        leading: Center(
          child: RoundIconButton(tooltip: 'Close', icon: Icons.close_rounded, onPressed: () => context.pop()),
        ),
        title: Text(_alerts ? 'Alerts on this phone' : (_sms ? 'Bank SMS capture' : 'Notification capture')),
      ),
      body: PinnedActions(
        actions: [
          Text(
            _alerts
                ? 'Next, Android may ask whether to allow notifications.'
                : _sms
                ? 'Next, Android asks whether to allow SMS access.'
                : 'Next, Android opens Notification access. Turn on Expense Companion there, then come back.',
            style: t.bodySmall,
            textAlign: TextAlign.center,
          ),
          FilledButton(onPressed: _busy ? null : _continue, child: const Text('Continue')),
        ],
        body: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, AppSpace.l),
          children: [
            Center(
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: _alerts ? RowColors.amber : (_sms ? RowColors.green : RowColors.indigo),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(_alerts ? Icons.notifications_active_rounded : (_sms ? Icons.sms_rounded : Icons.notifications_rounded), size: 38, color: Colors.white),
              ),
            ),
            const SizedBox(height: AppSpace.l),
            Text(
              textAlign: TextAlign.center,
              _alerts
                  ? 'Expense Companion shows your budget, bill and weekly review alerts as phone notifications.'
                  : _sms
                  ? 'Expense Companion reads incoming bank SMS to add your payments automatically.'
                  : 'Expense Companion reads notifications from your bank apps as a backup when an SMS doesn’t arrive.',
              style: t.titleLarge,
            ),
            const SizedBox(height: AppSpace.l),
            GroupedSection(
              dividerIndent: AppSpace.gutter + 24 + 14,
              children: [
                for (final (icon, text) in points)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.m),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(icon, size: 24, color: c.ink2),
                        const SizedBox(width: 14),
                        Expanded(child: Text(text, style: t.bodyLarge)),
                      ],
                    ),
                  ),
              ],
            ),
            if (_status != null) ...[const SizedBox(height: AppSpace.gutter), InlineMessage(message: _status!, warn: true)],
          ],
        ),
      ),
    );
  }
}

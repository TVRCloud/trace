import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/native/capture_native.dart';
import '../../core/providers.dart';
import '../../shared/sheets.dart';
import '../../shared/top_bar.dart' show ModalCloseButton;
import '../../shared/widgets/messages.dart';
import '../../shared/widgets/rows.dart';
import '../../theme/tokens.dart';

enum RationaleChannel { sms, notification }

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
      setState(() => _status = 'Notification access is still off. Turn on "Trace" in the list to finish.');
    }
  }

  Future<void> _continue() async {
    final native = ref.read(captureNativeProvider);
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      if (_sms) {
        final granted = await native.requestSmsPermission();
        if (granted) {
          await native.toggleChannel(CaptureChannel.sms, true);
          ref.read(outboxTickProvider.notifier).bump();
          if (mounted) context.pop();
        } else {
          setState(
            () => _status =
                'SMS access was not allowed, so SMS capture stays off. You can allow it later in '
                'system Settings > Apps > Trace > Permissions.',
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
    final points = _sms
        ? const [
            (LucideIcons.funnel, 'Only bank senders (like VM-HDFCBK) that mention an amount are kept.'),
            (LucideIcons.shieldOff, 'OTPs and verification codes are always dropped.'),
            (LucideIcons.userX, 'Messages from people never leave the phone.'),
            (LucideIcons.lock, 'Kept messages stay encrypted until your server has them, then are erased.'),
          ]
        : const [
            (LucideIcons.layoutGrid, 'Only notifications from the bank apps you pick are read.'),
            (LucideIcons.hourglass, 'Each waits 5 minutes for the bank SMS; if it arrives, only the SMS is sent.'),
            (LucideIcons.shieldOff, 'OTPs are always dropped. Other apps are never read.'),
            (LucideIcons.triangleAlert, 'Notification values are marked for you to check.'),
          ];

    final c = context.colors;
    return Scaffold(
      appBar: AppBar(
        leadingWidth: ModalCloseButton.leadingWidth,
        leading: ModalCloseButton(tooltip: 'Close', onPressed: () => context.pop()),
        title: Text(_sms ? 'Bank SMS capture' : 'Notification capture'),
      ),
      body: PinnedActions(
        actions: [
          Text(
            _sms
                ? 'Next, Android asks whether to allow SMS access.'
                : 'Next, Android opens Notification access. Turn on Trace there, then come back.',
            style: t.bodySmall,
            textAlign: TextAlign.center,
          ),
          FilledButton(onPressed: _busy ? null : _continue, child: const Text('Continue')),
        ],
        body: ListView(
          padding: EdgeInsets.fromLTRB(AppSpace.gutter, ModalCloseButton.contentTopOf(context), AppSpace.gutter, AppSpace.l),
          children: [
            Center(
              // A neutral disc with an ink glyph: no saturated system hue in the chrome.
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(color: c.card2, shape: BoxShape.circle),
                child: Icon(_sms ? LucideIcons.messageSquare : LucideIcons.bell, size: 34, color: c.ink),
              ),
            ),
            const SizedBox(height: AppSpace.l),
            Text(
              textAlign: TextAlign.center,
              _sms
                  ? 'Trace reads incoming bank SMS to add your payments automatically.'
                  : 'Trace reads notifications from your bank apps as a backup when an SMS doesn’t arrive.',
              style: t.titleLarge,
            ),
            const SizedBox(height: AppSpace.l),
            GroupedSection(
              dividerIndent: AppSpace.gutter + 24 + AppSpace.m,
              children: [
                for (final (icon, text) in points)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.m),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(icon, size: 24, color: c.ink2),
                        const SizedBox(width: AppSpace.m),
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

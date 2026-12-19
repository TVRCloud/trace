import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/native/capture_native.dart';
import '../../core/prefs.dart';
import '../../core/providers.dart';
import '../../shared/haptics.dart';
import '../../shared/premium.dart';
import '../../shared/sheets.dart';
import '../../shared/skeleton.dart';
import '../../shared/widgets/messages.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/states.dart';
import '../../theme/tokens.dart';
import 'settings_screen.dart' show bankAppsCountProvider;

/// The next action a failed check offers. What the screen does for it is decided by this, never by its label.
enum CaptureFix {
  none(null),
  signIn('Sign in again'),
  openSettings('Open Settings'),
  pickApps('Pick apps'),
  battery('See how'),
  sendNow('Send now');

  const CaptureFix(this.label);

  /// The words on the row; null when there is nothing to do.
  final String? label;
}

/// One line of the capture check.
class CaptureCheck {
  const CaptureCheck({required this.title, required this.ok, required this.detail, this.fix = CaptureFix.none, this.route, this.required = true});
  final String title;
  final bool ok;

  /// What was found, in plain words.
  final String detail;

  /// The next action when it is not ok.
  final CaptureFix fix;
  String? get fixLabel => fix.label;
  final String? route;

  /// A failed required check means capture will not work; a failed optional
  /// one only makes it less reliable.
  final bool required;
}

/// Whether the server answered with this phone's key. Reads only; no
/// transaction data is fetched.
final serverReachableProvider = FutureProvider.autoDispose<bool>((ref) async {
  try {
    await ref.watch(reviewApiProvider).reviewCounts();
    return true;
  } catch (_) {
    return false;
  }
});

/// Everything that has to be true for a bank message to reach the server,
/// worked out from what the phone already knows. Nothing is sent or read to
/// answer it.
List<CaptureCheck> computeCaptureChecks({
  required CaptureStatus status,
  required CredentialStatus creds,
  required bool? serverReachable,
  required int bankApps,
}) {
  final smsOn = status.sms.enabled && status.sms.permissionGranted;
  final notifOn = status.notification.enabled && status.notification.permissionGranted;
  final needsPermission = (status.sms.enabled && !status.sms.permissionGranted) || (status.notification.enabled && !status.notification.permissionGranted);
  final anyEnabled = status.sms.enabled || status.notification.enabled;
  return [
    CaptureCheck(
      title: creds.reconnectNeeded ? 'Session ended' : (creds.connected ? 'Signed in' : 'Not signed in'),
      ok: creds.connected && !creds.reconnectNeeded,
      detail: creds.reconnectNeeded ? 'Your session ended.' : (creds.connected ? 'Signed in on ${creds.host ?? 'this phone'}.' : 'Not signed in.'),
      fix: CaptureFix.signIn,
      route: '/sign-in?again=1',
    ),
    CaptureCheck(
      title: serverReachable == false ? "Can't reach the server" : 'Server reachable',
      ok: serverReachable ?? true,
      detail: serverReachable == false ? "Couldn't reach ${creds.host ?? 'the server'}. Captures wait on the phone and send later." : (creds.host ?? 'Server'),
      // The bar at the foot has the one "Check again"; the row only says what is wrong.
    ),
    CaptureCheck(
      title: needsPermission ? 'Capture needs permission' : (!anyEnabled ? 'Capture is off' : 'Capture is on and allowed'),
      ok: (smsOn || notifOn) && !needsPermission,
      detail: needsPermission
          ? 'A switch is on but Android permission is missing.'
          : (!anyEnabled ? 'Bank SMS and app notifications are both off.' : (smsOn && notifOn ? 'SMS and app notifications.' : (smsOn ? 'Bank SMS.' : 'App notifications.'))),
      fix: CaptureFix.openSettings,
      route: '/settings',
    ),
    CaptureCheck(
      title: status.notification.enabled && bankApps == 0 ? 'No bank apps picked' : 'Bank apps picked',
      ok: !status.notification.enabled || bankApps > 0,
      detail: !status.notification.enabled ? 'Not needed for SMS.' : (bankApps > 0 ? '$bankApps app${bankApps == 1 ? '' : 's'}.' : 'Notifications are read only from apps you pick.'),
      fix: CaptureFix.pickApps,
      route: '/settings/bank-apps',
    ),
    CaptureCheck(
      title: status.batteryOptimizationIgnored ? 'Android lets it run in the background' : 'Android may pause capture',
      ok: status.batteryOptimizationIgnored,
      detail: status.batteryOptimizationIgnored ? 'Battery optimisation is off for this app.' : 'Android may pause capture to save battery, which delays uploads.',
      fix: CaptureFix.battery,
      route: '/settings/battery',
      required: false,
    ),
    CaptureCheck(
      title: status.pendingCount == 0 ? 'Nothing stuck waiting' : 'Captures are waiting to send',
      ok: status.pendingCount == 0,
      detail: status.pendingCount == 0 ? 'Everything captured has been sent.' : '${status.pendingCount} waiting to send.',
      fix: CaptureFix.sendNow,
      required: false,
    ),
  ];
}

/// "Check capture": a self-test of the whole path, with a fix one tap away
/// for anything that is wrong. Passing it once ticks the Home checklist.
class CheckCaptureScreen extends ConsumerStatefulWidget {
  const CheckCaptureScreen({super.key});

  @override
  ConsumerState<CheckCaptureScreen> createState() => _CheckCaptureScreenState();
}

class _CheckCaptureScreenState extends ConsumerState<CheckCaptureScreen> {
  bool _sending = false;

  void _recheck() {
    ref.invalidate(serverReachableProvider);
    ref.read(outboxTickProvider.notifier).bump();
    ref.invalidate(bankAppsCountProvider);
  }

  Future<void> _fix(CaptureCheck c) async {
    Haptics.select();
    if (c.fix == CaptureFix.sendNow) {
      setState(() => _sending = true);
      try {
        await ref.read(captureNativeProvider).syncNow();
      } catch (_) {}
      if (mounted) setState(() => _sending = false);
      _recheck();
    } else if (c.route != null) {
      await context.push(c.route!);
      if (mounted) _recheck();
    } else {
      _recheck();
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(captureStatusProvider);
    final creds = ref.watch(credentialStatusProvider);
    final reachable = ref.watch(serverReachableProvider);
    final apps = ref.watch(bankAppsCountProvider);

    final List<Widget> body;
    if (status.hasValue && creds.hasValue) {
      final checks = computeCaptureChecks(
        status: status.value!,
        creds: creds.value!,
        serverReachable: reachable.hasValue ? reachable.value : null,
        bankApps: apps.value ?? 0,
      );
      final failedRequired = checks.where((c) => !c.ok && c.required).length;
      final failedOptional = checks.where((c) => !c.ok && !c.required).length;
      // Remember a clean pass so the Home checklist can tick it.
      if (failedRequired == 0 && reachable.hasValue) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !ref.read(captureCheckedProvider)) ref.read(captureCheckedProvider.notifier).set(true);
        });
      }
      final headline = failedRequired > 0
          ? (failedRequired == 1 ? '1 thing stops capture' : '$failedRequired things stop capture')
          : (failedOptional > 0 ? 'Works, but could be more reliable' : 'Capture is working');
      body = [
          InlineMessage(
            key: const Key('checkMessage'),
            // Only a required problem keeps the warning look; "could be better" is a plain note.
            warn: failedRequired > 0,
            icon: failedRequired > 0 ? LucideIcons.circleAlert : (failedOptional > 0 ? LucideIcons.info : LucideIcons.circleCheck),
            message: '$headline. This checks the phone and the server; it reads no messages.',
          ),
          const SizedBox(height: AppSpace.m),
          GroupedSection(
            children: [
              for (final c in checks)
                ListRow(
                  // Passed: green. Required and failing: the warning look. Optional and failing: neutral.
                  leading: c.ok
                      ? RowIcon.tinted(LucideIcons.check, color: RowColors.green)
                      : (c.required
                            ? RowIcon.tinted(LucideIcons.circleAlert, color: context.colors.amberText)
                            : const RowIcon(LucideIcons.info)),
                  title: c.title,
                  subtitle: wrapAtDots(!c.ok && !c.required ? 'Could be better. ${c.detail}' : c.detail),
                  // One action look for every fix: the link colour with a chevron, never the warning amber or a grey value.
                  trailing: !c.ok && c.fixLabel != null
                      ? Flexible(child: Text(c.fixLabel!, style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: context.colors.link)))
                      : null,
                  // Pass or fail is in the icon and the words, not colour alone.
                  semanticsLabel: '${c.title}, ${c.ok ? 'OK' : (c.required ? 'needs attention' : 'could be better')}. ${c.detail}${!c.ok && c.fixLabel != null ? ' ${c.fixLabel}.' : ''}',
                  chevron: !c.ok && c.fixLabel != null,
                  onTap: !c.ok && c.fixLabel != null && !_sending ? () => _fix(c) : null,
                ),
            ],
          ),
      ];
    } else if (status.hasError || creds.hasError) {
      body = [ErrorState(message: "Couldn't read capture status on this phone.", onRetry: _recheck)];
    } else {
      // The result's shape: the headline message, then one row per check (a title and a detail line).
      body = [
          SkeletonRegion(
            label: 'Checking',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DecoratedBox(
                  key: const Key('checkMessage'),
                  decoration: BoxDecoration(
                    color: context.colors.card2,
                    borderRadius: BorderRadius.circular(AppRadii.md),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.gutter),
                    child: SkeletonText(style: Theme.of(context).textTheme.bodyMedium, widths: const [1, 1, 0.5]),
                  ),
                ),
                const SizedBox(height: AppSpace.m),
                const Card(child: SkeletonListRow(count: 6, card: false, trailing: false)),
              ],
            ),
          ),
      ];
    }

    // Reached by push from Bank messages, so it is a pushed page: round back and a large title.
    return DetailScaffold(
      title: 'Check capture',
      bottomBar: PinnedActionBar(actions: [OutlinedButton(onPressed: _recheck, child: const Text('Check again'))]),
      children: body,
    );
  }
}

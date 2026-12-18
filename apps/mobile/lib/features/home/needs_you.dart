import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/recurring_api.dart';
import '../../core/currencies.dart';
import '../../core/dates.dart';
import '../../core/home.dart';
import '../../core/money.dart';
import '../../core/native/capture_native.dart';
import '../../core/platform_capabilities.dart';
import '../../core/prefs.dart';
import '../../core/providers.dart';
import '../../core/recurring.dart';
import '../../core/update.dart';
import '../../theme/tokens.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/section_widgets.dart';
import '../../shared/widgets/tiles.dart';
import '../../core/update_models.dart' show formatBytes;
import '../update/update_sheet.dart';
import 'finish_setup_sheet.dart';
import '../settings/settings_screen.dart' show bankAppsCountProvider;

/// What a "Needs you" row is about; decides where a tap goes.
enum NeedKind { session, capture, review, bills, setup, recap, update }

/// What is wrong with capture once setup is over: a permission was taken away, both channels are off, or Android may
/// pause the app. One row for all three.
enum CaptureIssue { permission, off, battery }

/// One row of Home's "Needs you" list.
class NeedItem {
  const NeedItem({
    required this.kind,
    required this.title,
    required this.icon,
    required this.color,
    this.subtitle,
    this.warn = false,
    this.route,
  });
  final NeedKind kind;
  final String title;
  final String? subtitle;
  final IconData icon;
  final Color color;
  final bool warn;

  /// Pushed on tap; null for the rows that open a sheet.
  final String? route;
}

/// What stopped capture after setup, or null. [caps] and [status] are what the phone reports.
CaptureIssue? captureIssue(CaptureStatus status, PlatformCapabilities caps) {
  if (!caps.autoCapture) return null;
  final broken =
      (status.sms.enabled && !status.sms.permissionGranted) ||
      (status.notification.enabled && !status.notification.permissionGranted);
  if (broken) return CaptureIssue.permission;
  if (!status.sms.enabled && !status.notification.enabled) return CaptureIssue.off;
  if (caps.batteryHelp && !status.batteryOptimizationIgnored) return CaptureIssue.battery;
  return null;
}

/// True on the first day of the person's week ([weekStartsOn]: 0 Sunday to 6 Saturday) for [today] (YYYY-MM-DD).
bool isRecapDay(String today, int weekStartsOn) => DateTime.parse(today).weekday % 7 == weekStartsOn;

/// "Rent is due tomorrow", "2 bills are due in the next 3 days".
({String title, String? subtitle}) billsLine(List<RecurringSeries> due, String today, {required bool hidden}) {
  String when(RecurringSeries s) {
    final days = DateTime.parse(s.nextDue!).difference(DateTime.parse(today)).inDays;
    return days < 0
        ? 'overdue'
        : days == 0
        ? 'due today'
        : days == 1
        ? 'due tomorrow'
        : 'due in $days days';
  }

  String name(RecurringSeries s) => s.label ?? 'A bill';
  if (due.length == 1) {
    final s = due.first;
    return (
      title: '${name(s)} is ${when(s)}',
      subtitle: hidden ? null : formatPaise(s.amount),
    );
  }
  final names = due.take(2).map(name).join(', ');
  final more = due.length - 2;
  return (title: '${due.length} bills due in the next 3 days', subtitle: more > 0 ? '$names and $more more' : names);
}

/// The rows, in the order they are shown (what blocks the app first). Pure.
List<NeedItem> needsYouItems({
  required bool reconnect,
  CaptureIssue? capture,
  required int toReview,
  required List<RecurringSeries> billsSoon,
  required String today,
  required bool hidden,
  int? setupDone,
  int setupTotal = 5,
  required bool recap,
  String? updateText,
}) {
  final bills = billsSoon.isEmpty ? null : billsLine(billsSoon, today, hidden: hidden);
  return [
    if (reconnect)
      const NeedItem(
        kind: NeedKind.session,
        title: 'Sign in again',
        subtitle: 'Uploads are paused until you do. Captures are kept safely.',
        icon: Icons.link_off,
        color: RowColors.amber,
        warn: true,
        route: '/sign-in?again=1',
      ),
    if (capture != null)
      NeedItem(
        kind: NeedKind.capture,
        title: switch (capture) {
          CaptureIssue.permission => 'Capture needs permission',
          CaptureIssue.off => 'Capture is off',
          CaptureIssue.battery => 'Capture may pause',
        },
        subtitle: switch (capture) {
          CaptureIssue.permission => 'Tap to fix it',
          CaptureIssue.off => 'Turn it on to add bank payments by themselves',
          CaptureIssue.battery => 'Android may pause it to save battery. Tap to fix it',
        },
        icon: Icons.error_rounded,
        color: RowColors.amber,
        warn: true,
        route: capture == CaptureIssue.battery ? '/settings/battery' : '/settings/bank-messages',
      ),
    if (toReview > 0)
      NeedItem(
        kind: NeedKind.review,
        title: toReview == 1 ? '1 payment to review' : '$toReview payments to review',
        subtitle: 'Check what came in from your bank',
        icon: Icons.fact_check_rounded,
        color: RowColors.blue,
        route: '/review',
      ),
    if (bills != null)
      NeedItem(
        kind: NeedKind.bills,
        title: bills.title,
        subtitle: bills.subtitle,
        icon: Icons.event_repeat_rounded,
        color: RowColors.indigo,
        route: '/plan/recurring',
      ),
    if (setupDone != null)
      NeedItem(
        kind: NeedKind.setup,
        title: 'Finish setup, $setupDone of $setupTotal',
        subtitle: 'A few steps so bank messages add themselves',
        icon: Icons.checklist_rounded,
        color: RowColors.green,
      ),
    if (recap)
      const NeedItem(
        kind: NeedKind.recap,
        title: 'Your weekly recap is ready',
        subtitle: 'How last week went',
        icon: Icons.insights_rounded,
        color: RowColors.purple,
        route: '/weekly-review',
      ),
    if (updateText != null)
      NeedItem(
        kind: NeedKind.update,
        title: 'Update available',
        subtitle: updateText,
        icon: Icons.system_update_rounded,
        color: RowColors.blue,
      ),
  ];
}

/// Home's "Needs you": only what asks for the person, hidden when nothing does. Setup and capture rows exist only
/// where the phone can capture.
class NeedsYou extends ConsumerStatefulWidget {
  const NeedsYou({super.key});

  /// The longest the list waits for its inputs. The requests have their own timeouts (8 s to connect, 15 s to
  /// read), but a re-auth sheet can hold one longer, and the rows already known should not wait for that.
  static const maxWait = Duration(seconds: 4);

  @override
  ConsumerState<NeedsYou> createState() => _NeedsYouState();
}

class _NeedsYouState extends ConsumerState<NeedsYou> {
  bool _gaveUp = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(NeedsYou.maxWait, () {
      if (mounted) setState(() => _gaveUp = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final caps = ref.watch(platformCapabilitiesProvider);
    final status = ref.watch(captureStatusProvider).value;
    // "Sign in again" reads the stored credentials, as Settings does, so it shows even when capture status fails.
    final creds = ref.watch(credentialStatusProvider);
    final setupHidden = ref.watch(checklistDoneProvider);
    final today = ref.watch(todayProvider);
    final hidden = ref.watch(balanceHiddenProvider);
    final series = ref.watch(recurringProvider).value;
    final update = ref.watch(appUpdateProvider);
    final weekStart = ref.watch(settingsProvider).value?.weekStartsOn;
    // Nothing shows until what the rows depend on has answered (capture status, bills, settings), so the rows never
    // arrive one by one. An input that failed counts as answered (its row is simply absent), and after
    // [NeedsYou.maxWait] the rows that are known show whatever is still loading.
    bool waiting(AsyncValue<Object?> v) => v.isLoading && !v.hasValue && !v.hasError;
    if (!_gaveUp &&
        (waiting(ref.watch(settingsProvider)) ||
            waiting(ref.watch(recurringProvider)) ||
            waiting(creds) ||
            (caps.autoCapture && waiting(ref.watch(captureStatusProvider))))) {
      return const SizedBox.shrink();
    }

    int? setupDone;
    CaptureIssue? issue;
    if (caps.autoCapture && status != null) {
      if (!setupHidden) {
        final steps = setupSteps(
          status: status,
          bankApps: ref.watch(bankAppsCountProvider).value ?? 0,
          checked: ref.watch(captureCheckedProvider),
        );
        final done = steps.where((s) => s.done).length;
        if (done == steps.length) {
          // Finished: remember it so the row never comes back.
          WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(checklistDoneProvider.notifier).set(true));
        } else {
          setupDone = done;
        }
      } else {
        issue = captureIssue(status, caps);
      }
    }

    final items = needsYouItems(
      reconnect: creds.value?.reconnectNeeded ?? false,
      capture: issue,
      toReview: ref.watch(homeProvider).value?.toReview ?? 0,
      billsSoon: series == null ? const [] : dueThisWeek(series, today, days: 3, limit: 99),
      today: today,
      hidden: hidden,
      setupDone: setupDone,
      recap: weekStart != null && isRecapDay(today, weekStart),
      updateText: caps.apkUpdate && ref.watch(updateBannerProvider) && update.release != null
          ? [
              'Version ${update.release!.version}',
              if (update.release!.sizeBytes case final b?) formatBytes(b),
            ].join(' · ')
          : null,
    );
    if (items.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader('Needs you'),
        GroupedSection(
          // Money-row style, as Latest transactions below: 44 chip, text at card edge + 72.
          dividerIndent: TxnRow.dividerIndent,
          children: [
            for (final n in items)
              ListRow(
                key: ValueKey('need-${n.kind.name}'),
                // Neutral chip, except where something is wrong or due (session, capture, bills): the warning ink on its own tint.
                leading: ExcludeSemantics(
                  child: n.warn || n.kind == NeedKind.bills
                      ? TileIcon(n.icon, tint: context.colors.onWarningSurface, meaningful: true)
                      : TileIcon(n.icon),
                ),
                title: n.title,
                subtitle: n.subtitle,
                warn: n.warn,
                chevron: true,
                onTap: () => switch (n.kind) {
                  NeedKind.setup => showFinishSetup(context),
                  NeedKind.update => showUpdateSheet(context),
                  _ => context.push(n.route!),
                },
              ),
          ],
        ),
      ],
    );
  }
}

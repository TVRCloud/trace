import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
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
import '../../shared/reserved_slot.dart';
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
  int setupTotal = 7,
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
        icon: LucideIcons.unlink,
        color: RowColors.amber,
        warn: true,
        route: '/sign-in?again=1',
      ),
    if (capture != null)
      NeedItem(
        kind: NeedKind.capture,
        title: switch (capture) {
          CaptureIssue.permission => 'Capture needs permission',
          CaptureIssue.off => 'Not reading bank messages',
          CaptureIssue.battery => 'Capture may pause',
        },
        subtitle: switch (capture) {
          CaptureIssue.permission => 'Tap to fix it',
          CaptureIssue.off => 'Turn it on to add bank payments by themselves',
          CaptureIssue.battery => 'Android may pause it to save battery. Tap to fix it',
        },
        icon: LucideIcons.circleAlert,
        color: RowColors.amber,
        warn: true,
        route: capture == CaptureIssue.battery ? '/settings/battery' : '/settings/bank-messages',
      ),
    if (toReview > 0)
      NeedItem(
        kind: NeedKind.review,
        title: toReview == 1 ? '1 payment to review' : '$toReview payments to review',
        subtitle: 'Check what came in from your bank',
        icon: LucideIcons.clipboardCheck,
        color: RowColors.blue,
        route: '/review',
      ),
    if (bills != null)
      NeedItem(
        kind: NeedKind.bills,
        title: bills.title,
        subtitle: bills.subtitle,
        icon: LucideIcons.calendarClock,
        color: RowColors.indigo,
        route: '/plan/recurring',
      ),
    if (setupDone != null)
      NeedItem(
        kind: NeedKind.setup,
        title: 'Finish setup, $setupDone of $setupTotal',
        subtitle: 'Your money, your pay, then bank messages',
        icon: LucideIcons.listChecks,
        color: RowColors.green,
      ),
    if (recap)
      const NeedItem(
        kind: NeedKind.recap,
        title: 'Your weekly recap is ready',
        subtitle: 'How last week went',
        icon: LucideIcons.chartLine,
        color: RowColors.purple,
        route: '/weekly-review',
      ),
    if (updateText != null)
      NeedItem(
        kind: NeedKind.update,
        title: 'Update available',
        subtitle: updateText,
        icon: LucideIcons.download,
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
    final anyWaiting =
        waiting(ref.watch(settingsProvider)) ||
        waiting(ref.watch(recurringProvider)) ||
        waiting(creds) ||
        (caps.autoCapture && waiting(ref.watch(captureStatusProvider))) ||
        waiting(ref.watch(homeProvider));
    if (!_gaveUp && anyWaiting) {
      // The list sits right under the hero, so while its inputs load the slot already holds the room the list had
      // last time (its row count is remembered on the phone): the Accounts strip and Latest below are placed from
      // the first frame. A different answer than last time (a new row, or nothing) moves them once, as content does.
      final kinds = ref.watch(needsYouRowsProvider);
      return kinds.isEmpty
          ? const SizedBox.shrink()
          : ReservedSlot(key: const Key('needsYouSlot'), placeholder: _NeedsFrame(kinds: kinds));
    }

    int? setupDone;
    CaptureIssue? issue;
    if (caps.autoCapture && status != null) {
      if (setupHidden) issue = captureIssue(status, caps);
      // A finished or hidden list stays away, except for a person with no account: nothing can be counted without one.
      // No row until the account and the pay are known, so it never claims a step is missing when it only failed to load.
      final home = ref.watch(homeProvider).value;
      final settings = ref.watch(settingsProvider).value;
      if (home != null && settings != null && (!setupHidden || home.accounts.isEmpty)) {
        final steps = setupSteps(
          status: status,
          bankApps: ref.watch(bankAppsCountProvider).value ?? 0,
          checked: ref.watch(captureCheckedProvider),
          hasAccount: home.accounts.isNotEmpty,
          hasPay: settings.monthlyIncome != null,
        );
        final done = steps.where((s) => s.done).length;
        if (done == steps.length) {
          // Finished: remember it so the row never comes back.
          WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(checklistDoneProvider.notifier).set(true));
        } else {
          setupDone = done;
        }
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
    // After the wait ran out with an input still loading, the list is partial: remembering it would shrink the
    // reserved room for the next launch, so only a complete answer is kept.
    if (!anyWaiting) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(needsYouRowsProvider.notifier).remember([for (final n in items) n.kind]);
      });
    }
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

/// Which rows "Needs you" showed last time, kept on the phone so the slot under the hero holds that room while its
/// inputs load (each kind's typical wording gives the placeholder row its height). A first launch assumes one review row.
final needsYouRowsProvider = NotifierProvider<NeedsYouRows, List<NeedKind>>(NeedsYouRows.new);

class NeedsYouRows extends Notifier<List<NeedKind>> {
  static const _key = 'home.needsYouKinds.v1';

  @override
  List<NeedKind> build() {
    final saved = ref.read(prefsProvider)?.getStringList(_key);
    if (saved == null) return const [NeedKind.review];
    return [
      for (final name in saved)
        for (final k in NeedKind.values)
          if (k.name == name) k,
    ];
  }

  /// Forgets what was shown (Disconnect or a different account): the next launch assumes one review row again.
  void forget() {
    ref.read(prefsProvider)?.remove(_key);
    state = const [NeedKind.review];
  }

  void remember(List<NeedKind> kinds) {
    if (kinds.length == state.length && [for (var i = 0; i < kinds.length; i++) kinds[i] == state[i]].every((e) => e)) {
      return;
    }
    state = kinds;
    ref.read(prefsProvider)?.setStringList(_key, [for (final k in kinds) k.name]);
  }
}

/// The wording a row of each kind usually has, for [_NeedsFrame]'s height.
(String, String) _sample(NeedKind k) => switch (k) {
  NeedKind.session => ('Sign in again', 'Uploads are paused until you do. Captures are kept safely.'),
  NeedKind.capture => ('Not reading bank messages', 'Turn it on to add bank payments by themselves'),
  NeedKind.review => ('5 payments to review', 'Check what came in from your bank'),
  NeedKind.bills => ('2 bills due in the next 3 days', 'Rent and Netflix'),
  NeedKind.setup => ('Finish setup, 2 of 7', 'Your money, your pay, then bank messages'),
  NeedKind.recap => ('Your weekly recap is ready', 'How last week went'),
  NeedKind.update => ('Update available', 'Version 1.2.3 · 12 MB'),
};

/// "Needs you" with a row per remembered [kinds], drawn invisibly by [ReservedSlot] while the list's inputs load. The
/// same widgets as the loaded rows, so it is as tall as they are at every text size.
class _NeedsFrame extends StatelessWidget {
  const _NeedsFrame({required this.kinds});
  final List<NeedKind> kinds;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SectionHeader('Needs you'),
      GroupedSection(
        dividerIndent: TxnRow.dividerIndent,
        children: [
          for (final k in kinds)
            ListRow(
              leading: const TileIcon(LucideIcons.circle),
              title: _sample(k).$1,
              subtitle: _sample(k).$2,
              chevron: true,
            ),
        ],
      ),
    ],
  );
}

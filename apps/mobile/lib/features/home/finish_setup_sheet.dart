import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/native/capture_native.dart';
import '../../core/prefs.dart';
import '../../core/providers.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets/rows.dart';
import '../../theme/tokens.dart';
import '../settings/settings_screen.dart' show bankAppsCountProvider;

/// One step of the capture setup.
typedef SetupStep = ({String title, String hint, bool done, String? route});

/// The five capture setup steps and which are done, from what the phone reports. Pure: the Home row counts them and
/// the sheet lists them.
List<SetupStep> setupSteps({required CaptureStatus status, required int bankApps, required bool checked}) {
  final capture =
      (status.sms.enabled && status.sms.permissionGranted) ||
      (status.notification.enabled && status.notification.permissionGranted);
  return [
    (title: 'Connect this phone', hint: 'Done', done: true, route: null),
    (title: 'Turn on capture', hint: 'Bank SMS or app notifications', done: capture, route: '/settings/bank-messages'),
    (
      title: 'Pick your bank apps',
      hint: 'Notifications are read only from apps you pick',
      done: bankApps > 0 || (status.sms.enabled && !status.notification.enabled),
      route: '/settings/bank-apps',
    ),
    (
      title: 'Keep capture running',
      hint: 'Stops Android from pausing the app',
      done: status.batteryOptimizationIgnored,
      route: '/settings/battery',
    ),
    (
      title: 'Check that capture works',
      hint: 'A quick self-test of the phone and server',
      done: checked,
      route: '/settings/check',
    ),
  ];
}

/// "Finish setup, N of 5": the steps with a tick each, a step opens its page, Hide removes the row from Home.
Future<void> showFinishSetup(BuildContext context) =>
    showAppSheet<void>(context, detents: false, builder: (_) => const FinishSetupSheet());

class FinishSetupSheet extends ConsumerWidget {
  const FinishSetupSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(captureStatusProvider).value;
    final apps = ref.watch(bankAppsCountProvider).value ?? 0;
    final steps = status == null
        ? const <SetupStep>[]
        : setupSteps(status: status, bankApps: apps, checked: ref.watch(captureCheckedProvider));
    final done = steps.where((s) => s.done).length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(
          title: 'Finish setup',
          leading: SheetAction('Close', onPressed: () => Navigator.of(context).pop()),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.l),
            children: [
              if (steps.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.s),
                  child: Text(
                    '$done of ${steps.length} done',
                    key: const Key('finishSetupCount'),
                    style: GroupedSection.headerStyle(context),
                  ),
                ),
              GroupedSection(
                children: [
                  for (final s in steps)
                    ListRow(
                      leading: RowIcon(
                        s.done ? LucideIcons.check : LucideIcons.circle,
                        color: s.done ? RowColors.green : RowColors.graphite,
                      ),
                      title: s.title,
                      subtitle: s.done ? null : s.hint,
                      chevron: !s.done,
                      semanticsLabel: '${s.title}, ${s.done ? 'done' : 'to do'}',
                      onTap: s.done || s.route == null
                          ? null
                          : () {
                              final router = GoRouter.of(context);
                              Navigator.of(context).pop();
                              router.push(s.route!);
                            },
                    ),
                ],
              ),
              // "Close" only leaves for now; hiding for good is a row at the end of the list, in words (audit H15). Gone
              // when there is nothing to hide (no steps) or the list is already hidden.
              if (steps.isNotEmpty && !ref.watch(checklistDoneProvider)) ...[
                const SizedBox(height: AppSpace.m),
                GroupedSection(
                  children: [
                    ListRow(
                      key: const Key('finishSetupHide'),
                      leading: const RowIcon(LucideIcons.eyeOff),
                      title: "Don't show this again",
                      subtitle: 'Removes Finish setup from Home',
                      onTap: () {
                        ref.read(checklistDoneProvider.notifier).set(true);
                        Navigator.of(context).pop();
                      },
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

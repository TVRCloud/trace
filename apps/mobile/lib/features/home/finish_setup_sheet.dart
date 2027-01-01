import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/currencies.dart';
import '../../core/home.dart';
import '../../core/native/capture_native.dart';
import '../../core/prefs.dart';
import '../../core/providers.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets/rows.dart';
import '../../theme/tokens.dart';
import '../accounts/account_sheet.dart' show showAccountSheet;
import '../plan/plan_setup_sheet.dart' show showPlanSetup;
import '../settings/settings_screen.dart' show bankAppsCountProvider;

/// A form a step opens over the page it was started from (the other steps push a route).
enum SetupForm { account, pay }

/// One step of the setup.
typedef SetupStep = ({String title, String hint, bool done, String? route, SetupForm? form});

/// True while a capture channel is on and allowed: bank messages can reach Trace.
bool captureOn(CaptureStatus status) =>
    (status.sms.enabled && status.sms.permissionGranted) ||
    (status.notification.enabled && status.notification.permissionGranted);

/// The setup steps and which are done: where the money is and the monthly pay from the person's data, then the capture
/// steps from what the phone reports. Pure: the Home row counts them and the sheet lists them.
List<SetupStep> setupSteps({
  required CaptureStatus status,
  required int bankApps,
  required bool checked,
  required bool hasAccount,
  required bool hasPay,
}) {
  return [
    (
      title: 'Add where your money is',
      hint: 'A bank account, cash or a card',
      done: hasAccount,
      route: null,
      form: SetupForm.account,
    ),
    (
      title: 'Tell Trace your monthly pay',
      hint: 'The amount that reaches your bank each month',
      done: hasPay,
      route: null,
      form: SetupForm.pay,
    ),
    (title: 'Connect this phone', hint: 'Done', done: true, route: null, form: null),
    (
      title: 'Turn on capture',
      hint: 'Bank SMS or app notifications',
      done: captureOn(status),
      route: '/settings/bank-messages',
      form: null,
    ),
    (
      title: 'Pick your bank apps',
      hint: 'Notifications are read only from apps you pick',
      done: bankApps > 0 || (status.sms.enabled && !status.notification.enabled),
      route: '/settings/bank-apps',
      form: null,
    ),
    (
      title: 'Keep capture running',
      hint: 'Stops Android from pausing the app',
      done: status.batteryOptimizationIgnored,
      route: '/settings/battery',
      form: null,
    ),
    (
      title: 'Check that capture works',
      hint: 'A quick self-test of the phone and server',
      done: checked,
      route: '/settings/check',
      form: null,
    ),
  ];
}

/// "Finish setup, N of 7": the steps with a tick each, a step opens its page or form, Hide removes the row from Home.
Future<void> showFinishSetup(BuildContext context) async {
  final form = await showAppSheet<SetupForm>(context, detents: false, builder: (_) => const FinishSetupSheet());
  if (form == null || !context.mounted) return;
  switch (form) {
    case SetupForm.account:
      await showAccountSheet(context);
    case SetupForm.pay:
      await showPlanSetup(context);
  }
}

class FinishSetupSheet extends ConsumerWidget {
  const FinishSetupSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(captureStatusProvider).value;
    final apps = ref.watch(bankAppsCountProvider).value ?? 0;
    // The two money steps are only claimed once their data has loaded.
    final home = ref.watch(homeProvider).value;
    final settings = ref.watch(settingsProvider).value;
    final hasAccount = home != null && home.accounts.isNotEmpty;
    final steps = status == null || home == null || settings == null
        ? const <SetupStep>[]
        : setupSteps(
            status: status,
            bankApps: apps,
            checked: ref.watch(captureCheckedProvider),
            hasAccount: hasAccount,
            hasPay: settings.monthlyIncome != null,
          );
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
              GroupedSection(
                key: const Key('finishSetupCount'),
                header: steps.isEmpty ? null : '$done of ${steps.length} done',
                headerTop: 0,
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
                      onTap: s.done || (s.route == null && s.form == null)
                          ? null
                          : () {
                              if (s.form != null) {
                                Navigator.of(context).pop(s.form);
                                return;
                              }
                              final router = GoRouter.of(context);
                              Navigator.of(context).pop();
                              router.push(s.route!);
                            },
                    ),
                ],
              ),
              // "Close" only leaves for now; hiding for good is a row at the end of the list, in words (audit H15). Gone
              // when there is nothing to hide (no steps), the list is already hidden, or there is no account yet (Home
              // keeps the list until there is one, so hiding it would do nothing).
              if (steps.isNotEmpty && hasAccount && !ref.watch(checklistDoneProvider)) ...[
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

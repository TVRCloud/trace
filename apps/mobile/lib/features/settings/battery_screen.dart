import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';

/// OEM-specific steps. Android's own exemption is not enough on MIUI/HyperOS
/// and One UI, which kill background receivers on their own schedule.
List<String> oemSteps(String manufacturer) {
  final m = manufacturer.toLowerCase();
  if (m.contains('xiaomi') || m.contains('redmi') || m.contains('poco')) {
    return const [
      'Settings > Apps > Manage apps > Expense Companion > Autostart: turn on.',
      'Same screen > Battery saver: choose "No restrictions".',
      'In Recents, pull down on Expense Companion to lock it.',
    ];
  }
  if (m.contains('samsung')) {
    return const [
      'Settings > Battery > Background usage limits: remove Expense Companion from "Sleeping apps" and "Deep sleeping apps".',
      'Add it to "Never sleeping apps".',
      'Settings > Apps > Expense Companion > Battery: choose "Unrestricted".',
    ];
  }
  if (m.contains('oneplus') || m.contains('oppo') || m.contains('realme')) {
    return const [
      'Settings > Apps > Expense Companion > Battery usage: allow background activity.',
      'Turn off "Optimise battery use" for Expense Companion.',
    ];
  }
  if (m.contains('vivo') || m.contains('iqoo')) {
    return const ['Settings > Battery > Background power consumption: allow Expense Companion high background power use.'];
  }
  return const ['Settings > Apps > Expense Companion > Battery: choose "Unrestricted".'];
}

class BatteryScreen extends ConsumerWidget {
  const BatteryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(captureStatusProvider).value;
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    const stepInset = AppSpace.gutter + 26 + 14;
    return Scaffold(
      appBar: AppBar(
        leadingWidth: 68,
        leading: Center(
          child: RoundIconButton(tooltip: 'Close', icon: Icons.close_rounded, onPressed: () => context.pop()),
        ),
        title: const Text('Keep capture running'),
      ),
      body: PinnedActions(
        actions: [
          FilledButton(
            onPressed: () => ref.read(captureNativeProvider).openBatteryOptimizationSettings(),
            child: const Text('Open battery settings'),
          ),
        ],
        body: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, AppSpace.l),
          children: [
            if (status != null)
              GroupedSection(
                footer:
                    'SMS are picked up even when the app is closed. Some phones stop background work to save battery, '
                    'which can delay uploads until you open the app.',
                children: [
                  ListRow(
                    leading: const RowIcon(Icons.battery_charging_full_rounded, color: RowColors.amber),
                    title: 'Battery optimisation',
                    value: status.batteryOptimizationIgnored ? 'Off for this app' : 'On',
                    warn: !status.batteryOptimizationIgnored,
                  ),
                ],
              ),
            if (status != null)
              GroupedSection(
                header: 'On this phone',
                dividerIndent: stepInset,
                children: [
                  for (final (i, step) in oemSteps(status.manufacturer).indexed)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.m),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: c.primary, shape: BoxShape.circle),
                            child: Text(
                              '${i + 1}',
                              style: t.labelMedium?.copyWith(color: c.onPrimary, fontWeight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(child: Text(step, style: t.bodyLarge)),
                        ],
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

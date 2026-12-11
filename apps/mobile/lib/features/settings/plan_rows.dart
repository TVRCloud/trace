import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/accounts.dart';
import '../../core/api/models.dart';
import '../../core/currencies.dart';
import '../../core/money.dart';
import '../../core/plan_text.dart';
import '../../core/providers.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import '../plan/plan_setup_sheet.dart';

/// Settings → Plan (ADR 0036): take-home pay, the split and the accounts that count as savings, each opening the
/// "Plan your month" sheet. Nothing while the settings have not loaded (the Preferences rows say why).
List<Widget> planRows(BuildContext context, WidgetRef ref) {
  final s = ref.watch(settingsProvider).value;
  if (s == null) return const [];
  final hidden = ref.watch(balanceHiddenProvider);
  final saving = ref.watch(managedAccountsProvider).value?.where((a) => !a.isArchived && a.countsAsSavings).length;
  return [
    ListRow(
      key: const Key('planTakeHome'),
      leading: const RowIcon(LucideIcons.banknote, color: RowColors.green),
      title: 'Take-home pay',
      subtitle: s.monthlyIncome == null ? 'Uses your average income until you set it' : null,
      value: s.monthlyIncome == null ? 'Not set' : (hidden ? hiddenMoney() : formatRupees(s.monthlyIncome!)),
      semanticsLabel: s.monthlyIncome == null
          ? null
          : 'Take-home pay, ${hidden ? 'hidden' : spokenPaise(roundHalfAway(s.monthlyIncome!, 100) * 100)}',
      chevron: true,
      onTap: () => showPlanSetup(context),
    ),
    ListRow(
      key: const Key('planSplit'),
      leading: const RowIcon(LucideIcons.chartPie, color: RowColors.indigo),
      title: 'Needs, wants, savings',
      value: s.split == null ? 'Off' : splitLabel(s.split!),
      chevron: true,
      onTap: () => showPlanSetup(context),
    ),
    ListRow(
      key: const Key('planSavingsAccounts'),
      leading: const RowIcon(LucideIcons.piggyBank, color: RowColors.teal),
      title: 'Accounts that count as savings',
      value: saving == null ? null : '$saving',
      chevron: true,
      onTap: () => showPlanSetup(context),
    ),
  ];
}

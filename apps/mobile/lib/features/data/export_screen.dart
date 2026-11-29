import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/data.dart';
import '../../shared/haptics.dart';
import '../../shared/premium.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'data_widgets.dart';

/// Settings > Your data > Export: which account, which dates, then the file goes to the share sheet.
class ExportScreen extends ConsumerWidget {
  const ExportScreen({super.key});

  Future<void> _pickDate(
    BuildContext context,
    WidgetRef ref, {
    required bool from,
  }) async {
    final s = ref.read(exportProvider);
    final now = DateTime.now();
    final initial = (from ? s.from : s.to) ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isAfter(now) ? now : initial,
      firstDate: DateTime(2000),
      lastDate: now,
      helpText: from ? 'From' : 'To',
    );
    if (picked == null) return;
    final n = ref.read(exportProvider.notifier);
    from ? n.setFrom(picked) : n.setTo(picked);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(exportProvider);
    final n = ref.read(exportProvider.notifier);
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final day = DateFormat('d MMM y');

    Widget check(bool on) => on
        ? Icon(Icons.check_rounded, color: c.primary)
        : const SizedBox.shrink();

    final phase = switch (s.phase) {
      ExportPhase.idle => SavePhase.idle,
      ExportPhase.busy => SavePhase.busy,
      ExportPhase.done => SavePhase.done,
    };
    final empty = s.phase == ExportPhase.idle && s.rows == 0;
    final error = s.error;

    return DetailScaffold(
      showAlertsBell: false,
      title: 'Export',
      children: [
        staggered(
          0,
          const DataHero(
            icon: LucideIcons.fileDown,
            color: RowColors.green,
            title: 'Export your transactions',
            message: 'A CSV file that opens in any spreadsheet. Voided and deleted entries, transfers, and planned payments that have not happened yet are left out.',
          ),
        ),
        staggered(
          1,
          AccountChoice(
            selected: s.accountId,
            allLabel: 'All accounts',
            onChanged: n.setAccount,
          ),
        ),
        staggered(
          2,
          GroupedSection(
            header: 'Period',
            footer:
                s.period == ExportPeriod.custom &&
                    !s.rangeValid &&
                    s.from != null &&
                    s.to != null
                ? 'The end date is before the start date.'
                : 'Up to 20,000 rows come in one file.',
            children: [
              for (final p in ExportPeriod.values)
                ListRow(
                  title: p.label,
                  trailing: check(s.period == p),
                  semanticsLabel: s.period == p
                      ? '${p.label}, selected'
                      : p.label,
                  onTap: () {
                    Haptics.select();
                    n.setPeriod(p);
                  },
                ),
              if (s.period == ExportPeriod.custom) ...[
                ListRow(
                  title: 'From',
                  value: s.from == null ? 'Choose' : day.format(s.from!),
                  chevron: true,
                  onTap: () => _pickDate(context, ref, from: true),
                ),
                ListRow(
                  title: 'To',
                  value: s.to == null ? 'Choose' : day.format(s.to!),
                  chevron: true,
                  onTap: () => _pickDate(context, ref, from: false),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpace.l),
        if (error != null) ...[
          DataError(
            error: error,
            action: TextButton(
              onPressed: s.rangeValid ? n.run : null,
              child: const Text('Try again'),
            ),
          ),
          const SizedBox(height: AppSpace.m),
        ],
        if (empty) ...[
          const InlineMessage(
            message: 'No transactions in this account and period. Try another period.',
            icon: Icons.inbox_outlined,
          ),
          const SizedBox(height: AppSpace.m),
        ],
        if (s.phase == ExportPhase.done && (s.rows ?? 0) > 0) ...[
          Slab(
            tint: c.income,
            child: Row(
              children: [
                Icon(LucideIcons.circleCheck, color: c.income),
                const SizedBox(width: AppSpace.m),
                Expanded(
                  child: Text(
                    '${NumberFormat.decimalPattern().format(s.rows)} ${s.rows == 1 ? 'transaction' : 'transactions'} exported',
                    style: t.titleSmall,
                  ),
                ),
              ],
            ),
          ),
          if (s.truncated) ...[
            const SizedBox(height: AppSpace.s),
            const InlineMessage(
              message: 'The file stops at 20,000 rows, the most one export holds. Pick a shorter period to get the rest.',
              warn: true,
            ),
          ],
          const SizedBox(height: AppSpace.m),
        ],
        SizedBox(
          width: double.infinity,
          child: ProgressButton(
            label: 'Export CSV',
            doneLabel: 'Exported',
            phase: phase,
            onPressed: s.rangeValid ? () => n.run() : null,
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/bills_api.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/idempotency.dart';
import '../../core/api/recurring_api.dart';
import '../../core/bills.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/recurring.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'bill_settings_sheet.dart';
import 'bill_sheet.dart';
import 'bills_look.dart';

String _money(int paise, bool hidden) => hidden ? '••••' : formatRupees(paise);

/// Plan > Bills: what is coming due. Leads with the total due in the next
/// two weeks, then the bills as calendar chits grouped by how close they are,
/// with the reminder setting one tap away.
class BillsScreen extends ConsumerWidget {
  const BillsScreen({super.key});

  Future<void> _open(BuildContext context, WidgetRef ref, Bill bill) async {
    final paid = await showBillSheet(context, bill);
    if (paid != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    // A recurring payment can be put back; a loan repayment cannot.
    final undo = bill.recurringId != null && bill.installmentId != null
        ? SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              try {
                await ref
                    .read(recurringApiProvider)
                    .setStatus(
                      bill.recurringId!,
                      bill.installmentId!,
                      InstallmentStatus.upcoming,
                      idempotencyKey: newIdempotencyKey(),
                    );
                Haptics.success();
              } on ApiException catch (e) {
                messenger.showSnackBar(SnackBar(content: Text(e.userMessage)));
              }
              refreshAfterBillWrite(ref);
            },
          )
        : null;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('${bill.title} marked as paid'), action: undo),
      );
  }

  Future<void> _settings(
    BuildContext context,
    WidgetRef ref,
    BillSettings current,
  ) async {
    final saved = await showBillSettingsSheet(context, current);
    if (saved == null || !context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            saved.enabled
                ? 'Reminders on, ${leadText(saved.leadDays)}'
                : 'Reminders off',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(billsProvider);
    final hidden = ref.watch(balanceHiddenProvider);
    return DetailScaffold(
      title: 'Bills',
      actions: [
        RoundIconButton(
          tooltip: 'Reminder settings',
          icon: async.value?.settings.enabled == true
              ? LucideIcons.bellRing
              : LucideIcons.bell,
          onPressed: async.hasValue
              ? () => _settings(context, ref, async.requireValue.settings)
              : null,
        ),
      ],
      onRefresh: () async {
        ref.invalidate(billsProvider);
        await ref
            .read(billsProvider.future)
            .then<void>((_) {})
            .catchError((_) {});
      },
      children: [
        ...switch (async) {
          AsyncData(:final value) when value.bills.isEmpty => [
            BillsEmpty(
              days: value.days,
              onReminders: () => _settings(context, ref, value.settings),
            ),
          ],
          AsyncData(:final value) => _body(context, ref, value, hidden),
          AsyncError(:final error) when isOldServer(error) => [
            InlineMessage(
              warn: true,
              icon: Icons.system_update_alt_rounded,
              message: "This server can't list bills for the app yet. Update the server, then pull down to try again.",
              action: TextButton(
                onPressed: () => ref.invalidate(billsProvider),
                child: const Text('Try again'),
              ),
            ),
          ],
          AsyncError(:final error) => [
            ErrorState(
              message: error is ApiException
                  ? error.userMessage
                  : "Couldn't load your bills.",
              onRetry: () => ref.invalidate(billsProvider),
            ),
          ],
          _ => const [BillsSkeleton()],
        },
        const SizedBox(height: AppSpace.l),
      ],
    );
  }

  List<Widget> _body(
    BuildContext context,
    WidgetRef ref,
    BillsResult result,
    bool hidden,
  ) {
    final now = DateTime.now();
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final by = {for (final b in BillBucket.values) b: <Bill>[]};
    for (final b in result.bills) {
      by[billBucket(b)]!.add(b);
    }
    var at = 2;
    Widget section(BillBucket bucket) {
      final items = by[bucket]!;
      if (items.isEmpty) return const SizedBox.shrink();
      final start = at;
      at += items.length + 1;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          staggered(
            start,
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.xs,
                AppSpace.l,
                AppSpace.xs,
                AppSpace.s,
              ),
              child: Semantics(
                header: true,
                child: Text(
                  billSection(bucket),
                  style: t.titleMedium?.copyWith(
                    color: bucket == BillBucket.overdue ? c.expense : c.ink2,
                  ),
                ),
              ),
            ),
          ),
          for (final (i, b) in items.indexed)
            staggered(
              start + 1 + i,
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.m),
                child: BillCard(
                  bill: b,
                  now: now,
                  hidden: hidden,
                  onTap: () => _open(context, ref, b),
                ),
              ),
            ),
        ],
      );
    }

    return [
      staggered(
        0,
        BillsHero(
          totals: BillTotals.of(result.bills),
          days: result.days,
          hidden: hidden,
        ),
      ),
      staggered(
        1,
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.m),
          child: RemindersStrip(
            settings: result.settings,
            onTap: () => _settings(context, ref, result.settings),
          ),
        ),
      ),
      for (final b in BillBucket.values) section(b),
    ];
  }
}

/// The one loud thing on the screen: what is due in the next two weeks.
class BillsHero extends StatelessWidget {
  const BillsHero({
    super.key,
    required this.totals,
    required this.days,
    required this.hidden,
  });
  final BillTotals totals;
  final int days;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final late = totals.overdue;
    final tone = late > 0
        ? c.expense
        : (totals.soon > 0 ? c.amber : RowColors.teal);
    final label = late > 0
        ? 'Due now, $late overdue'
        : 'Due in the next $days days';
    final n = totals.count;
    final detail = [
      '$n ${n == 1 ? 'bill' : 'bills'}',
      if (late > 0)
        '${_money(totals.overdueAmount, hidden)} overdue'
      else if (totals.soon > 0)
        '${totals.soon} in the next 3 days',
    ].join(', ');
    return Slab(
      tint: tone,
      radius: AppRadii.xl,
      padding: const EdgeInsets.all(AppSpace.l - 4),
      semanticLabel:
          '$label, ${hidden ? 'hidden' : spokenPaise(totals.total)}, $detail',
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: t.bodyMedium),
            const SizedBox(height: AppSpace.xs),
            HeroFigure(
              text: _money(totals.total, hidden),
              paise: hidden ? null : totals.total,
              format: formatRupees,
              style: displayMoney(context, size: 40),
            ),
            const SizedBox(height: AppSpace.s),
            Text(detail, style: t.bodySmall),
          ],
        ),
      ),
    );
  }
}

/// A quiet row that says whether reminders are on and opens their settings.
class RemindersStrip extends StatelessWidget {
  const RemindersStrip({
    super.key,
    required this.settings,
    required this.onTap,
  });
  final BillSettings settings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final on = settings.enabled;
    final title = on ? 'Reminders on' : 'Reminders off';
    final sub = on
        ? 'Sent ${leadText(settings.leadDays)} each due date'
        : 'Turn on to get a nudge before a bill is due';
    return Slab(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.m + 2,
        vertical: AppSpace.m,
      ),
      onTap: onTap,
      semanticLabel: '$title. $sub. Opens reminder settings',
      child: Row(
        children: [
          Icon(
            on ? LucideIcons.bellRing : LucideIcons.bellOff,
            size: 22,
            color: on ? c.amber : c.ink3,
          ),
          const SizedBox(width: AppSpace.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.titleSmall),
                Text(sub, style: t.bodySmall),
              ],
            ),
          ),
          Icon(LucideIcons.chevronRight, size: 18, color: c.ink3),
        ],
      ),
    );
  }
}

/// One bill as a calendar chit: the due day on the left in the urgency
/// colour, what it is and when in the middle, the amount on the right.
class BillCard extends StatelessWidget {
  const BillCard({
    super.key,
    required this.bill,
    required this.now,
    required this.hidden,
    required this.onTap,
  });
  final Bill bill;
  final DateTime now;
  final bool hidden;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final b = bill;
    final bucket = billBucket(b);
    final tone = bucketColor(context, bucket);
    final late = bucket == BillBucket.overdue;
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final amount = Text(
      _money(b.amount, hidden),
      style: moneyStyle(context, size: 17),
    );
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          b.title,
          style: t.titleSmall,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Text(
          dueText(b.daysUntil),
          style: t.bodySmall?.copyWith(
            color: late ? c.expense : null,
            fontWeight: late ? FontWeight.w600 : null,
          ),
        ),
        const SizedBox(height: 2),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(kindIcon(b.kind), size: 13, color: c.ink3),
            const SizedBox(width: AppSpace.xs),
            Flexible(
              child: Text(
                kindLabel(b.kind),
                style: t.bodySmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ],
    );
    return Slab(
      padding: const EdgeInsets.all(AppSpace.m + 2),
      onTap: onTap,
      semanticLabel:
          '${b.title}, ${kindLabel(b.kind)}, ${dueText(b.daysUntil)} on ${fullDate(b.dueDate, now)}, ${hidden ? 'hidden' : spokenPaise(b.amount)}. Opens the bill',
      child: big
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DateChit(date: b.dueDate, tone: tone),
                    const SizedBox(width: AppSpace.m),
                    Expanded(child: info),
                  ],
                ),
                const SizedBox(height: AppSpace.s),
                Align(alignment: Alignment.centerRight, child: amount),
              ],
            )
          : Row(
              children: [
                DateChit(date: b.dueDate, tone: tone),
                const SizedBox(width: AppSpace.m),
                Expanded(child: info),
                const SizedBox(width: AppSpace.s),
                // Not Flexible: the name takes what is left and the amount
                // stays on the right edge, shrinking only for a huge figure.
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 130),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: amount,
                  ),
                ),
              ],
            ),
    );
  }
}

/// The due day as a small calendar tile: the day number over the month, on a
/// wash of the urgency colour. The words next to it carry the meaning.
class DateChit extends StatelessWidget {
  const DateChit({super.key, required this.date, required this.tone});
  final DateTime date;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return ExcludeSemantics(
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: Container(
          width: 48,
          height: 54,
          decoration: BoxDecoration(
            color: tone.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(AppRadii.sm),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                dayNumber(date),
                style: moneyStyle(context, size: 20, color: c.ink),
              ),
              Text(
                monthShort(date),
                style: t.labelSmall?.copyWith(
                  color: c.ink2,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Nothing due: say what shows here and offer the reminder setting.
class BillsEmpty extends StatelessWidget {
  const BillsEmpty({super.key, required this.days, required this.onReminders});
  final int days;
  final VoidCallback onReminders;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: LucideIcons.calendarCheck,
      title: 'No bills coming up',
      message:
          'Nothing is due in the next $days days. Recurring payments, card statements and loans you owe show here as they come due.',
      action: FilledButton(
        onPressed: onReminders,
        child: const Text('Set up reminders'),
      ),
    );
  }
}

/// Loading placeholder shaped like the hero, the reminder row and a few bills.
class BillsSkeleton extends StatelessWidget {
  const BillsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Slab(
          radius: AppRadii.xl,
          padding: EdgeInsets.all(AppSpace.l - 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 150, child: Skeleton(height: 14, radius: 7)),
              SizedBox(height: AppSpace.m),
              SizedBox(width: 200, child: Skeleton(height: 36, radius: 10)),
              SizedBox(height: AppSpace.m),
              SizedBox(width: 120, child: Skeleton(height: 12, radius: 6)),
            ],
          ),
        ),
        SizedBox(height: AppSpace.m),
        Skeleton(height: 56, radius: AppRadii.lg),
        SizedBox(height: AppSpace.l),
        Skeleton(height: 78, radius: AppRadii.lg),
        SizedBox(height: AppSpace.m),
        Skeleton(height: 78, radius: AppRadii.lg),
        SizedBox(height: AppSpace.m),
        Skeleton(height: 78, radius: AppRadii.lg),
      ],
    );
  }
}

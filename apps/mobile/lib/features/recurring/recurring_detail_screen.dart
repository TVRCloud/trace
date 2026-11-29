import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/idempotency.dart';
import '../../core/api/recurring_api.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/recurring.dart';
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'recurring_look.dart';

String _money(int paise, bool hidden) => hidden ? '••••' : formatRupees(paise);

/// One series: what it is, how far along, every payment on a list, and a way
/// to stop it. Tapping a payment marks it paid, skips it, or puts it back.
class RecurringDetailScreen extends ConsumerStatefulWidget {
  const RecurringDetailScreen({super.key, required this.id});
  final String id;

  @override
  ConsumerState<RecurringDetailScreen> createState() =>
      _RecurringDetailScreenState();
}

class _RecurringDetailScreenState extends ConsumerState<RecurringDetailScreen> {
  bool _busy = false;

  void _said(String text, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), action: action));
  }

  Future<void> _set(
    Installment i,
    InstallmentStatus to, {
    required String done,
    bool undoable = true,
  }) async {
    if (_busy) return;
    final api = ref.read(recurringApiProvider);
    final before = i.status;
    setState(() => _busy = true);
    try {
      await api.setStatus(
        widget.id,
        i.id,
        to,
        idempotencyKey: newIdempotencyKey(),
      );
    } on ApiException catch (e) {
      Haptics.warn();
      if (mounted) setState(() => _busy = false);
      _said(e.userMessage);
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    Haptics.success();
    refreshAfterRecurringWrite(ref);
    _said(
      done,
      action: undoable
          ? SnackBarAction(
              label: 'Undo',
              onPressed: () async {
                try {
                  await api.setStatus(
                    widget.id,
                    i.id,
                    before == InstallmentStatus.overdue
                        ? InstallmentStatus.upcoming
                        : before,
                    idempotencyKey: newIdempotencyKey(),
                  );
                  Haptics.success();
                } on ApiException catch (e) {
                  _said(e.userMessage);
                }
                if (mounted) refreshAfterRecurringWrite(ref);
              },
            )
          : null,
    );
  }

  Future<void> _actions(Installment i, bool hidden) async {
    Haptics.select();
    final now = DateTime.now();
    final choice = await showAppSheet<InstallmentStatus>(
      context,
      detents: false,
      builder: (ctx) {
        Widget row(
          IconData icon,
          Color color,
          String title,
          String? subtitle,
          InstallmentStatus to,
        ) => ListRow(
          leading: RowIcon(icon, color: color),
          title: title,
          subtitle: subtitle,
          onTap: () {
            Haptics.select();
            Navigator.of(ctx).pop(to);
          },
        );
        final open = i.status.open;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetHeader(
              title:
                  '${installmentDate(i.date, now)}, ${_money(i.amount, hidden)}',
              leading: SheetAction(
                'Cancel',
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.gutter,
                0,
                AppSpace.gutter,
                AppSpace.l,
              ),
              child: GroupedSection(
                children: [
                  if (open) ...[
                    row(
                      LucideIcons.check,
                      RowColors.green,
                      'Mark as paid',
                      'Moves the money in your account',
                      InstallmentStatus.paid,
                    ),
                    row(
                      LucideIcons.skipForward,
                      RowColors.amber,
                      'Skip this one',
                      'Nothing moves, the next one stays',
                      InstallmentStatus.skipped,
                    ),
                  ] else
                    row(
                      LucideIcons.undo2,
                      RowColors.blue,
                      'Put back to upcoming',
                      i.status == InstallmentStatus.paid
                          ? 'Gives the money back to your account'
                          : null,
                      InstallmentStatus.upcoming,
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
    if (choice == null || !mounted) return;
    await _set(
      i,
      choice,
      done: switch (choice) {
        InstallmentStatus.paid => 'Marked as paid',
        InstallmentStatus.skipped => 'Skipped',
        _ => 'Put back to upcoming',
      },
    );
  }

  Future<void> _stop(RecurringSeries s) async {
    final ok = await confirmDestructive(
      context,
      title: 'Stop "${s.name}"?',
      body: 'The payments not yet paid are removed and no new ones are made. Paid ones stay in your history. This cannot be undone.',
      action: 'Stop it',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(recurringApiProvider)
          .cancel(widget.id, idempotencyKey: newIdempotencyKey());
    } on ApiException catch (e) {
      if (mounted) setState(() => _busy = false);
      _said(e.userMessage);
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    refreshAfterRecurringWrite(ref);
    final messenger = ScaffoldMessenger.of(context);
    if (context.canPop()) context.pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Stopped ${s.name}')));
  }

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(recurringDetailProvider(widget.id));
    final hidden = ref.watch(balanceHiddenProvider);
    return DetailScaffold(
      title: detail.value?.series.name ?? 'Recurring',
      onRefresh: () async {
        ref.invalidate(recurringDetailProvider(widget.id));
        await ref
            .read(recurringDetailProvider(widget.id).future)
            .then<void>((_) {})
            .catchError((_) {});
      },
      children: [
        ...switch (detail) {
          AsyncData(:final value) => _body(value, hidden),
          AsyncError(:final error)
              when error is ApiException && error.code == 'NOT_FOUND' =>
            [
              const EmptyState(
                icon: LucideIcons.repeat,
                title: 'This payment is gone',
                message:
                    'It was stopped or removed. Go back to see what is left.',
              ),
            ],
          AsyncError(:final error) when isOldServer(error) => [
            const InlineMessage(
              warn: true,
              icon: Icons.system_update_alt_rounded,
              message: "This server can't show recurring payments to the app yet. Update the server and try again.",
            ),
          ],
          AsyncError(:final error) => [
            ErrorState(
              message: error is ApiException
                  ? error.userMessage
                  : "Couldn't load this payment.",
              onRetry: () => ref.invalidate(recurringDetailProvider(widget.id)),
            ),
          ],
          _ => const [_DetailSkeleton()],
        },
        const SizedBox(height: AppSpace.l),
      ],
    );
  }

  List<Widget> _body(RecurringDetail d, bool hidden) {
    final now = DateTime.now();
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final s = d.series;
    final open = [...d.installments.where((i) => i.status.open)]
      ..sort((a, b) => a.date.compareTo(b.date));
    final history = [...d.installments.where((i) => !i.status.open)]
      ..sort((a, b) => b.date.compareTo(a.date));
    final next = open.isEmpty ? null : open.first;
    final overdue = next != null && daysUntil(next.date, now) < 0;
    final tone = overdue ? c.expense : (s.isIncome ? c.income : RowColors.teal);
    final cadence = cadenceText(s.frequency, s.interval);
    final total = d.installments.length;
    final paid = d.paid;
    final sub = next == null ? 'Ended' : dueText(next.date, now);

    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.xs,
        AppSpace.l,
        AppSpace.xs,
        AppSpace.s,
      ),
      child: Semantics(
        header: true,
        child: Text(text, style: t.titleMedium?.copyWith(color: c.ink2)),
      ),
    );

    Widget row(Installment i, int index) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s),
      child: staggered(
        index,
        _InstallmentRow(
          installment: i,
          now: now,
          hidden: hidden,
          onTap: _busy ? null : () => _actions(i, hidden),
        ),
      ),
    );

    return [
      staggered(
        0,
        Slab(
          tint: tone,
          radius: AppRadii.xl,
          padding: const EdgeInsets.all(AppSpace.l - 4),
          semanticLabel:
              '${s.name}, ${hidden ? 'hidden' : spokenPaise(s.amount)} ${s.isIncome ? 'coming in' : 'going out'}, $cadence, $sub, $paid of $total paid',
          child: SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$cadence, $sub',
                  style: t.bodyMedium?.copyWith(
                    color: overdue ? c.expense : null,
                  ),
                ),
                const SizedBox(height: AppSpace.xs),
                HeroFigure(
                  text: _money(s.amount, hidden),
                  paise: hidden ? null : s.amount,
                  format: formatRupees,
                  style: displayMoney(
                    context,
                    size: 40,
                    color: s.isIncome ? c.income : c.ink,
                  ),
                ),
                const SizedBox(height: AppSpace.m),
                GlowBar(
                  value: total == 0 ? 0 : paid / total,
                  color: tone,
                  semanticLabel: '$paid of $total paid',
                ),
                const SizedBox(height: AppSpace.s),
                Text(
                  d.remainingAmount > 0
                      ? '$paid of $total paid, ${_money(d.remainingAmount, hidden)} still to ${s.isIncome ? 'come in' : 'pay'}'
                      : '$paid of $total paid',
                  style: t.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
      if (open.isNotEmpty) ...[
        staggered(1, header('Coming up')),
        for (final (i, x) in open.indexed) row(x, 2 + i),
      ],
      if (history.isNotEmpty) ...[
        staggered(2 + open.length, header('History')),
        for (final (i, x) in history.indexed) row(x, 3 + open.length + i),
      ],
      if (open.isNotEmpty) ...[
        const SizedBox(height: AppSpace.l),
        Center(
          child: TextButton.icon(
            onPressed: _busy ? null : () => _stop(s),
            style: TextButton.styleFrom(foregroundColor: c.expense),
            icon: const Icon(LucideIcons.circleStop, size: 18),
            label: const Text('Stop this payment'),
          ),
        ),
      ],
    ];
  }
}

/// One payment on the list: its date, what state it is in (words and icon,
/// never colour alone) and the amount.
class _InstallmentRow extends StatelessWidget {
  const _InstallmentRow({
    required this.installment,
    required this.now,
    required this.hidden,
    required this.onTap,
  });
  final Installment installment;
  final DateTime now;
  final bool hidden;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final i = installment;
    final late = i.status.open && daysUntil(i.date, now) < 0;
    final pill = switch (i.status) {
      InstallmentStatus.paid => const StatusPill(
        icon: LucideIcons.check,
        label: 'Paid',
        tone: PillTone.good,
      ),
      InstallmentStatus.skipped => const StatusPill(
        icon: LucideIcons.skipForward,
        label: 'Skipped',
      ),
      _ when late => const StatusPill(
        icon: LucideIcons.triangleAlert,
        label: 'Overdue',
        tone: PillTone.bad,
      ),
      _ => const StatusPill(icon: LucideIcons.clock, label: 'Upcoming'),
    };
    final status = switch (i.status) {
      InstallmentStatus.paid => 'paid',
      InstallmentStatus.skipped => 'skipped',
      _ => late ? 'overdue' : 'upcoming',
    };
    return Slab(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.m + 2,
        vertical: AppSpace.m,
      ),
      onTap: onTap,
      semanticLabel:
          '${installmentDate(i.date, now)}, ${hidden ? 'hidden' : spokenPaise(i.amount)}, $status. Opens actions',
      child: Row(
        children: [
          Flexible(
            flex: 2,
            child: Text(
              installmentDate(i.date, now),
              style: t.titleSmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: AppSpace.s),
          // State and amount on one line; they wrap under each other at big text.
          Flexible(
            flex: 3,
            child: Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpace.s,
              runSpacing: AppSpace.xs,
              children: [
                pill,
                Text(
                  _money(i.amount, hidden),
                  style: moneyStyle(
                    context,
                    size: 16,
                    color: i.status == InstallmentStatus.skipped
                        ? c.ink3
                        : c.ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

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
              SizedBox(width: 140, child: Skeleton(height: 14, radius: 7)),
              SizedBox(height: AppSpace.m),
              SizedBox(width: 190, child: Skeleton(height: 36, radius: 10)),
              SizedBox(height: AppSpace.m),
              Skeleton(height: 8, radius: 4),
            ],
          ),
        ),
        SizedBox(height: AppSpace.l),
        Skeleton(height: 64, radius: AppRadii.lg),
        SizedBox(height: AppSpace.s),
        Skeleton(height: 64, radius: AppRadii.lg),
        SizedBox(height: AppSpace.s),
        Skeleton(height: 64, radius: AppRadii.lg),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/sinking_funds_api.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/sinking_funds.dart';
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'fund_look.dart';
import 'fund_sheets.dart';
import 'savings_rate_card.dart';

/// Plan > Sinking funds: money set aside month by month for a cost with a
/// date, and the share of income being kept. Leads with what to set aside
/// each month, then one card per fund; the savings rate sits underneath and
/// loads on its own.
class SinkingFundsScreen extends ConsumerStatefulWidget {
  const SinkingFundsScreen({super.key});

  @override
  ConsumerState<SinkingFundsScreen> createState() => _SinkingFundsScreenState();
}

class _SinkingFundsScreenState extends ConsumerState<SinkingFundsScreen> {
  /// Per fund, how many times it has just been filled; a change plays the
  /// confetti once on that card.
  final _bursts = <String, int>{};

  Future<void> _add() async {
    Haptics.select();
    final fund = await showFundForm(context);
    if (fund != null) _said('Fund added');
  }

  Future<void> _money(SinkingFund fund, {bool takeOut = false}) async {
    Haptics.select();
    final after = await showFundMoneySheet(context, fund, takeOut: takeOut);
    if (after == null || !mounted) return;
    Haptics.success();
    if (after.done && !fund.done) {
      setState(() => _bursts[after.id] = (_bursts[after.id] ?? 0) + 1);
      _said('Fund filled: ${after.name}');
    } else {
      _said(takeOut ? 'Taken out of ${after.name}' : 'Added to ${after.name}');
    }
  }

  Future<void> _edit(SinkingFund fund) async {
    final saved = await showFundForm(context, fund: fund);
    if (saved != null) _said('Fund updated');
  }

  Future<void> _delete(SinkingFund fund) async {
    final ok = await confirmDestructive(
      context,
      title: 'Delete "${fund.name}"?',
      body: 'The fund and what you saved in it are removed from the app. Money you already put aside is not touched.',
      action: 'Delete',
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(sinkingFundsProvider.notifier).delete(fund.id);
      _said('Fund deleted');
    } catch (e) {
      _said(
        e is! ApiException
            ? 'Something went wrong. Try again.'
            : isOldServer(e)
            ? "This server can't save funds from the app yet. Update the server."
            : e.plainMessage,
      );
    }
  }

  void _said(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _refresh() async {
    ref.invalidate(savingsRateProvider);
    await Future.wait([
      ref.read(sinkingFundsProvider.notifier).refresh().catchError((_) {}),
      ref
          .read(savingsRateProvider.future)
          .then<void>((_) {})
          .catchError((_) {}),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final funds = ref.watch(sinkingFundsProvider);
    final hidden = ref.watch(balanceHiddenProvider);
    final tooOld = funds.hasError && isOldServer(funds.error!);
    return DetailScaffold(
      title: 'Sinking funds',
      actions: [
        RoundIconButton(
          tooltip: 'Add a fund',
          icon: LucideIcons.plus,
          onPressed: tooOld ? null : _add,
        ),
      ],
      onRefresh: _refresh,
      children: [
        ...switch (funds) {
          AsyncData(:final value) when value.funds.isEmpty => [
            FundsEmpty(onAdd: _add),
          ],
          AsyncData(:final value) => _list(value, hidden),
          AsyncError(:final error) => [_errorView(error)],
          _ => const [FundsSkeleton()],
        },
        // The rate shares the server with the funds: when the funds screen
        // says the server is too old, it would only say it a second time.
        if (!tooOld) ...[
          const SizedBox(height: AppSpace.l),
          Entrance(index: 6, child: const SavingsRateSection()),
        ],
        const SizedBox(height: AppSpace.l),
      ],
    );
  }

  List<Widget> _list(FundsResult result, bool hidden) {
    final t = Theme.of(context).textTheme;
    final open = [
      for (final f in result.funds)
        if (!f.done) f,
    ];
    final done = [
      for (final f in result.funds)
        if (f.done) f,
    ];
    Widget card(int i, SinkingFund f) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.m),
      child: Entrance(
        index: i + 1,
        child: FundCard(
          fund: f,
          burst: _bursts[f.id] ?? 0,
          hidden: hidden,
          onAdd: () => _money(f),
          onTakeOut: () => _money(f, takeOut: true),
          onEdit: () => _edit(f),
          onDelete: () => _delete(f),
        ),
      ),
    );
    return [
      Entrance(
        child: FundsHero(totals: result.totals, hidden: hidden),
      ),
      const SizedBox(height: AppSpace.l),
      for (final (i, f) in open.indexed) card(i, f),
      if (open.isNotEmpty && done.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.xs,
            AppSpace.s,
            0,
            AppSpace.s,
          ),
          child: Text('Filled', style: t.titleSmall),
        ),
      for (final (i, f) in done.indexed) card(open.length + i, f),
    ];
  }

  Widget _errorView(Object error) {
    if (isOldServer(error)) {
      return InlineMessage(
        warn: true,
        icon: Icons.system_update_alt_rounded,
        message: "This server can't manage sinking funds from the app yet. Update the server, then pull down to try again.",
        action: TextButton(
          onPressed: () => ref.invalidate(sinkingFundsProvider),
          child: const Text('Try again'),
        ),
      );
    }
    return ErrorState(
      message: error is ApiException
          ? error.plainMessage
          : "Couldn't load your funds.",
      onRetry: () => ref.invalidate(sinkingFundsProvider),
    );
  }
}

/// The one bold moment: what to set aside each month, counting to its value,
/// with a ring for how full every fund is together.
class FundsHero extends StatelessWidget {
  const FundsHero({super.key, required this.totals, required this.hidden});
  final FundTotals totals;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    String money(int p) => hidden ? '••••' : fundMoney(p);
    final allFull = totals.count > 0 && totals.remaining <= 0;
    final percent = (totals.progress * 100).floor();
    final label = allFull ? 'Saved across your funds' : 'Set aside each month';
    final shown = allFull ? totals.savedAmount : totals.monthlyNeeded;
    final detail = allFull
        ? 'Every fund is full'
        : '${money(totals.savedAmount)} of ${money(totals.targetAmount)} saved';
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final ring = ProgressRing(
      value: totals.progress,
      color: allFull ? RowColors.yellow : c.hero,
      size: 84,
      stroke: 7,
      child: Text(
        '$percent%',
        textScaler: TextScaler.noScaling,
        style: moneyStyle(context, size: 18),
      ),
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: t.bodyMedium),
        const SizedBox(height: AppSpace.xs),
        HeroFigure(
          text: money(shown),
          paise: hidden ? null : shown,
          format: fundMoney,
          style: displayMoney(context, size: 40),
        ),
        const SizedBox(height: AppSpace.xs),
        Text(detail, style: t.bodySmall),
        Text(
          '${totals.count} ${totals.count == 1 ? 'fund' : 'funds'}',
          style: t.bodySmall,
        ),
      ],
    );
    return Semantics(
      container: true,
      label:
          '$label ${hidden ? 'hidden' : spokenPaise(shown)}, $percent percent saved across ${totals.count} ${totals.count == 1 ? 'fund' : 'funds'}',
      child: ExcludeSemantics(
        child: Slab(
          tint: allFull ? RowColors.yellow : c.hero,
          padding: const EdgeInsets.all(AppSpace.l),
          child: big
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ring,
                    const SizedBox(height: AppSpace.m),
                    text,
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: text),
                    const SizedBox(width: AppSpace.m),
                    ring,
                  ],
                ),
        ),
      ),
    );
  }
}

/// One fund: its icon in a ring that sweeps to how full it is, the name,
/// what is saved, whether it is on track, when it is due, and what to set
/// aside each month. Tapping adds money; the menu takes money out, edits or
/// deletes. A full fund turns gold and plays confetti the moment it fills.
class FundCard extends StatelessWidget {
  const FundCard({
    super.key,
    required this.fund,
    required this.onAdd,
    required this.onTakeOut,
    required this.onEdit,
    required this.onDelete,
    this.burst = 0,
    this.hidden = false,
  });
  final SinkingFund fund;
  final VoidCallback onAdd;
  final VoidCallback onTakeOut;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  /// Changes when the fund has just been filled, to play the confetti once.
  final int burst;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final look = fundStatusLook(fund.status);
    String money(int p) => hidden ? '••••' : fundMoney(p);
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final ring = ProgressRing(
      value: fund.done ? 1 : fund.progress,
      color: fundRingColor(context, fund.done),
      size: 60,
      stroke: 5,
      child: Text(
        fund.icon ?? '🎯',
        textScaler: TextScaler.noScaling,
        style: const TextStyle(fontSize: 24),
      ),
    );
    final monthLine = fund.done
        ? null
        : fund.monthlyAmount != null
        ? 'Your plan: ${money(fund.monthlyAmount!)} a month'
        : (fund.suggestedMonthly > 0
              ? 'Suggested: ${money(fund.suggestedMonthly)} a month'
              : null);
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(fund.name, style: t.titleMedium),
        const SizedBox(height: 2),
        Text.rich(
          TextSpan(
            style: moneyStyle(
              context,
              size: 14,
              weight: FontWeight.w500,
              color: c.ink2,
            ),
            children: [
              TextSpan(
                text: money(fund.savedAmount),
                style: moneyStyle(context, size: 14, weight: FontWeight.w700),
              ),
              TextSpan(text: ' of ${money(fund.targetAmount)}'),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.xs),
        StatusPill(icon: look.icon, label: look.label, tone: look.tone),
        const SizedBox(height: AppSpace.xs),
        Text(fundDueLine(fund), style: t.bodySmall?.copyWith(fontSize: 12)),
        if (monthLine != null)
          Text(monthLine, style: t.bodySmall?.copyWith(fontSize: 12)),
      ],
    );
    final menu = PopupMenuButton<String>(
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(
        minWidth: AppSizes.tapTarget,
        minHeight: AppSizes.tapTarget,
      ),
      tooltip: 'Options for ${fund.name}',
      icon: Icon(LucideIcons.ellipsis, color: c.ink2),
      onSelected: (v) => switch (v) {
        'out' => onTakeOut(),
        'edit' => onEdit(),
        _ => onDelete(),
      },
      itemBuilder: (_) => [
        if (fund.savedAmount > 0)
          const PopupMenuItem(value: 'out', child: Text('Take out')),
        const PopupMenuItem(value: 'edit', child: Text('Edit')),
        const PopupMenuItem(value: 'delete', child: Text('Delete')),
      ],
    );
    return Semantics(
      container: true,
      onTap: onAdd,
      customSemanticsActions: {
        const CustomSemanticsAction(label: 'Add money'): onAdd,
        if (fund.savedAmount > 0)
          const CustomSemanticsAction(label: 'Take out'): onTakeOut,
        const CustomSemanticsAction(label: 'Edit'): onEdit,
        const CustomSemanticsAction(label: 'Delete'): onDelete,
      },
      label:
          '${fund.name}, ${hidden ? 'amount hidden' : '${spokenPaise(fund.savedAmount)} saved of ${spokenPaise(fund.targetAmount)}'}, '
          '${look.label}, ${fundDueLine(fund)}${monthLine == null ? '' : ', $monthLine'}',
      child: ExcludeSemantics(
        child: ConfettiBurst(
          trigger: burst,
          child: Slab(
            onTap: onAdd,
            tint: fund.done ? RowColors.yellow : null,
            padding: const EdgeInsets.fromLTRB(
              AppSpace.gutter,
              AppSpace.gutter,
              AppSpace.xs,
              AppSpace.gutter,
            ),
            child: big
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [ring, const Spacer(), menu]),
                      const SizedBox(height: AppSpace.s),
                      Padding(
                        padding: const EdgeInsets.only(right: AppSpace.gutter),
                        child: details,
                      ),
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ring,
                      const SizedBox(width: AppSpace.m),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: details,
                        ),
                      ),
                      menu,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// The empty screen: an unfilled ring with a piggy bank in it, and the one
/// action.
class FundsEmpty extends StatelessWidget {
  const FundsEmpty({super.key, required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: AppSpace.xl,
        horizontal: AppSpace.l,
      ),
      child: Column(
        children: [
          ExcludeSemantics(
            child: ProgressRing(
              value: 0.0,
              color: c.hero,
              size: 112,
              stroke: 8,
              child: Icon(LucideIcons.piggyBank, size: 36, color: c.ink2),
            ),
          ),
          const SizedBox(height: AppSpace.l),
          Text(
            'No funds yet',
            style: t.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpace.xs),
          Text(
            'Set money aside each month for a cost you know is coming: insurance, tax, a trip.',
            style: t.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpace.l),
          FilledButton(onPressed: onAdd, child: const Text('Add a fund')),
        ],
      ),
    );
  }
}

/// Loading: the hero and two funds as shapes, so the real content lands
/// where they were.
class FundsSkeleton extends StatelessWidget {
  const FundsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Skeleton(height: 148, radius: AppRadii.lg),
        SizedBox(height: AppSpace.l),
        Skeleton(height: 124, radius: AppRadii.lg),
        SizedBox(height: AppSpace.m),
        Skeleton(height: 124, radius: AppRadii.lg),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';

import '../../core/api/api_error.dart';
import '../../core/api/goals_api.dart';
import '../../core/goals.dart';
import '../../core/money.dart';
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../core/providers.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'goal_hero.dart';
import 'goal_sheets.dart';

final _dateFormat = DateFormat('d MMM yyyy');

/// Savings goals: progress for each, add money, edit, delete. Reached from
/// the Plan tab.
class GoalsScreen extends ConsumerStatefulWidget {
  const GoalsScreen({super.key});

  @override
  ConsumerState<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends ConsumerState<GoalsScreen> {
  /// Per goal, how many times it has just been reached; a change plays the
  /// confetti once on that card.
  final _bursts = <String, int>{};

  Future<void> _add() async {
    Haptics.select();
    final goal = await showGoalForm(context);
    if (goal != null) _said('Goal added');
  }

  Future<void> _addMoney(SavingsGoal goal) async {
    Haptics.select();
    final after = await showContributeSheet(context, goal);
    if (after == null || !mounted) return;
    Haptics.success();
    if (after.reached && !goal.reached) {
      setState(() => _bursts[after.id] = (_bursts[after.id] ?? 0) + 1);
      _said('Goal reached: ${after.name}');
    } else {
      _said('Added to ${after.name}');
    }
  }

  Future<void> _edit(SavingsGoal goal) async {
    final saved = await showGoalForm(context, goal: goal);
    if (saved != null) _said('Goal updated');
  }

  Future<void> _delete(SavingsGoal goal) async {
    final ok = await confirmDestructive(
      context,
      title: 'Delete "${goal.name}"?',
      body: 'The goal and its progress are removed. Money you already put aside is not touched.',
      action: 'Delete',
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(goalsProvider.notifier).delete(goal.id);
      _said('Goal deleted');
    } on ApiException catch (e) {
      _said(e.userMessage);
    }
  }

  void _said(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final goals = ref.watch(goalsProvider);
    final hidden = ref.watch(balanceHiddenProvider);
    return DetailScaffold(
      title: 'Goals',
      actions: [
        RoundIconButton(
          tooltip: 'Add a goal',
          icon: LucideIcons.plus,
          onPressed: _add,
        ),
      ],
      onRefresh: () => ref.read(goalsProvider.notifier).refresh(),
      children: [
        ...switch (goals) {
          AsyncData(:final value) when value.isEmpty => [
            GoalsEmpty(onAdd: _add),
          ],
          AsyncData(:final value) => _list(value, hidden),
          AsyncError(:final error) => [_errorView(error)],
          _ => const [GoalsSkeleton()],
        },
        const SizedBox(height: AppSpace.l),
      ],
    );
  }

  List<Widget> _list(List<SavingsGoal> goals, bool hidden) {
    final t = Theme.of(context).textTheme;
    // Still-open goals first; reached ones settle underneath.
    final open = [
      for (final g in goals)
        if (!g.reached) g,
    ];
    final done = [
      for (final g in goals)
        if (g.reached) g,
    ];
    Widget card(int i, SavingsGoal g) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.m),
      child: Entrance(
        index: i + 1,
        child: GoalCard(
          goal: g,
          burst: _bursts[g.id] ?? 0,
          hidden: hidden,
          onAddMoney: () => _addMoney(g),
          onEdit: () => _edit(g),
          onDelete: () => _delete(g),
        ),
      ),
    );
    return [
      Entrance(
        child: GoalHero(goals: goals, hidden: hidden),
      ),
      const SizedBox(height: AppSpace.l),
      for (final (i, g) in open.indexed) card(i, g),
      if (open.isNotEmpty && done.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.xs,
            AppSpace.s,
            0,
            AppSpace.s,
          ),
          child: Text('Reached', style: t.titleSmall),
        ),
      for (final (i, g) in done.indexed) card(open.length + i, g),
    ];
  }

  Widget _errorView(Object error) {
    final tooOld = error is ApiException && error.status == 404;
    if (tooOld) {
      return InlineMessage(
        warn: true,
        icon: Icons.system_update_alt_rounded,
        message: "This server can't manage goals from the app yet. Update the server, then pull down to try again.",
        action: TextButton(
          onPressed: () => ref.invalidate(goalsProvider),
          child: const Text('Try again'),
        ),
      );
    }
    return ErrorState(
      message: error is ApiException
          ? error.userMessage
          : "Couldn't load your goals.",
      onRetry: () => ref.invalidate(goalsProvider),
    );
  }
}

/// One goal: its emoji in a progress ring, the name, what is saved and what
/// is left. Tapping adds money; the menu edits or deletes. Reached goals turn
/// gold and play a burst of confetti the moment they are reached.
class GoalCard extends StatelessWidget {
  const GoalCard({
    super.key,
    required this.goal,
    required this.onAddMoney,
    required this.onEdit,
    required this.onDelete,
    this.burst = 0,
    this.hidden = false,
  });
  final SavingsGoal goal;
  final VoidCallback onAddMoney;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  /// Changes when the goal has just been reached, to play the confetti once.
  final int burst;
  final bool hidden;

  String? _due() {
    final d = goal.targetDate;
    if (d == null) return null;
    if (goal.reached) return 'Target date ${_dateFormat.format(d)}';
    final days = DateTime(
      d.year,
      d.month,
      d.day,
    ).difference(DateTime.now()).inDays;
    if (days < 0) return 'Past due, was ${_dateFormat.format(d)}';
    final left = days == 0
        ? 'today'
        : '$days ${days == 1 ? 'day' : 'days'} left';
    return 'Due ${_dateFormat.format(d)} · $left';
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final percent = (goal.progress * 100).floor();
    final due = _due();
    String money(int p) => hidden ? '••••' : formatPaise(p);
    // Past about 130% text the ring, text and menu do not fit side by side:
    // the text gets the full width under the ring.
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final ring = GoalRing(goal: goal, size: 60);
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(goal.name, style: t.titleMedium),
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
                text: money(goal.savedAmount),
                style: moneyStyle(context, size: 14, weight: FontWeight.w700),
              ),
              TextSpan(text: ' of ${money(goal.targetAmount)}'),
            ],
          ),
        ),
        const SizedBox(height: 2),
        if (goal.reached)
          Row(
            children: [
              Icon(LucideIcons.badgeCheck, size: 16, color: c.ink2),
              const SizedBox(width: AppSpace.xs),
              Flexible(
                child: Text(
                  'Goal reached',
                  style: t.bodySmall?.copyWith(color: c.ink2),
                ),
              ),
            ],
          )
        else
          Text('${money(goal.left)} to go · $percent%', style: t.bodySmall),
        if (due != null) Text(due, style: t.bodySmall?.copyWith(fontSize: 12)),
      ],
    );
    final menu = PopupMenuButton<String>(
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(
        minWidth: AppSizes.tapTarget,
        minHeight: AppSizes.tapTarget,
      ),
      tooltip: 'Options for ${goal.name}',
      icon: Icon(LucideIcons.ellipsis, color: c.ink2),
      onSelected: (v) => v == 'edit' ? onEdit() : onDelete(),
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'edit', child: Text('Edit')),
        PopupMenuItem(value: 'delete', child: Text('Delete')),
      ],
    );
    return Semantics(
      container: true,
      onTap: onAddMoney,
      customSemanticsActions: {
        const CustomSemanticsAction(label: 'Edit'): onEdit,
        const CustomSemanticsAction(label: 'Delete'): onDelete,
      },
      label:
          '${goal.name}, ${hidden ? 'amount hidden' : '${spokenPaise(goal.savedAmount)} saved of ${spokenPaise(goal.targetAmount)}'}, '
          '${goal.reached ? 'goal reached' : '$percent percent'}${due == null ? '' : ', $due'}',
      child: ExcludeSemantics(
        child: ConfettiBurst(
          trigger: burst,
          child: Slab(
            onTap: onAddMoney,
            tint: goal.reached ? RowColors.yellow : null,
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

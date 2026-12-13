import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/models.dart' show Category;
import '../../core/api/recurring_api.dart';
import '../../core/categories.dart';
import '../../core/providers.dart';
import '../../core/recurring.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/top_bar.dart';
import '../../shared/async_view.dart';
import '../../shared/skeleton.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/section_widgets.dart';
import '../../shared/widgets/states.dart';
import '../../theme/tokens.dart';
import 'recurring_actions.dart';
import 'recurring_row.dart';
import 'recurring_sheet.dart';
import '../../core/dates.dart';

/// Bills and recurring (`/api/recurring`, issue #41): what repeats, grouped into Due now (Add or Skip), Coming up,
/// Paused and Ended. The + in the top bar adds a series; opening a row edits it. Pushed from Plan and Overview.
class RecurringScreen extends ConsumerWidget {
  const RecurringScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(recurringProvider);
    try {
      await ref.read(recurringProvider.future);
    } catch (_) {
      // The error state shows it.
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(recurringProvider);
    final hidden = ref.watch(balanceHiddenProvider);
    final categories =
        ref.watch(categoriesProvider).value ?? const <Category>[];
    final today = ref.watch(todayProvider);
    void add() {
      Haptics.select();
      showRecurringSheet(context);
    }

    return DetailScaffold(
      title: 'Bills',
      onRefresh: () => _refresh(ref),
      actions: [
        TopBarAction(
          icon: LucideIcons.plus,
          label: 'Add',
          tooltip: 'Add a bill or recurring entry',
          onPressed: add,
        ),
      ],
      children: [
        AsyncView<List<RecurringSeries>>(
          value: async,
          subject: 'your bills',
          loading: const _Loading(),
          onRetry: () => ref.invalidate(recurringProvider),
          data: (value) => value.isEmpty
              ? Card(
                  child: EmptyState(
                    icon: Icons.event_repeat_rounded,
                    title: 'Nothing repeats yet',
                    message: 'Add rent, a subscription or a salary, and Trace reminds you or adds it for you.',
                    action: FilledButton(
                      onPressed: add,
                      child: const Text('Add one'),
                    ),
                  ),
                )
              : _Groups(
                  groups: RecurringGroups.of(value, today),
                  categories: categories,
                  today: today,
                  hidden: hidden,
                ),
        ),
      ],
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => SkeletonRegion(
    label: 'Loading bills',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The group header ("Due now"), then its rows.
        SkeletonText(style: Theme.of(context).textTheme.titleMedium, widths: const [0.3]),
        const SizedBox(height: AppSpace.m),
        const SkeletonListRow(count: 4),
      ],
    ),
  );
}

class _Groups extends StatelessWidget {
  const _Groups({
    required this.groups,
    required this.categories,
    required this.today,
    required this.hidden,
  });
  final RecurringGroups groups;
  final List<Category> categories;
  final String today;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    var index = 0;
    Widget section(
      String title,
      List<RecurringSeries> items, {
      bool actions = false,
    }) {
      if (items.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(title),
          Entrance(
            index: index++,
            child: GroupedSection(
              dividerIndent: RecurringRow.dividerIndent,
              children: [
                for (final s in items)
                  Builder(
                    builder: (ctx) {
                      final name = seriesName(s, categories);
                      return RecurringRow(
                        key: ValueKey(s.id),
                        series: s,
                        categories: categories,
                        today: today,
                        hidden: hidden,
                        onTap: () => showRecurringSheet(ctx, series: s),
                        onAdd: actions
                            ? () => addSeriesNow(ctx, s, title: name)
                            : null,
                        onSkip: actions
                            ? () => skipSeriesOnce(ctx, s, title: name)
                            : null,
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        section('Due now', groups.due, actions: true),
        section('Coming up', groups.upcoming),
        section('Paused', groups.paused),
        section('Ended', groups.ended),
        const SizedBox(height: AppSpace.l),
      ],
    );
  }
}

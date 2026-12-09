import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/models.dart' show Category;
import '../../core/api/recurring_api.dart';
import '../../shared/widgets.dart';
import '../recurring/recurring_actions.dart';
import '../recurring/recurring_row.dart';
import '../recurring/recurring_sheet.dart';

/// Bills and recurring entries due today or overdue, or falling due in the next 7 days: at most five, soonest first.
/// A due one has Add and Skip; "See all" opens Bills and recurring. [items] is already picked by [dueThisWeek]; the
/// caller shows nothing at all when it is empty. [hidden] masks the amounts (Hide balance).
class DueThisWeekCard extends StatelessWidget {
  const DueThisWeekCard({
    super.key,
    required this.items,
    required this.categories,
    required this.today,
    required this.hidden,
  });
  final List<RecurringSeries> items;
  final List<Category> categories;
  final String today;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          'Due this week',
          actionLabel: 'See all',
          onAction: () => context.push('/plan/recurring'),
        ),
        GroupedSection(
          dividerIndent: RecurringRow.dividerIndent,
          children: [
            for (final s in items)
              Builder(
                builder: (ctx) {
                  final due = s.stateOn(today) == RecurringState.due;
                  final name = seriesName(s, categories);
                  return RecurringRow(
                    key: ValueKey('due-${s.id}'),
                    series: s,
                    categories: categories,
                    today: today,
                    hidden: hidden,
                    compact: true,
                    onTap: () => showRecurringSheet(ctx, series: s),
                    onAdd: due ? () => addSeriesNow(ctx, s, title: name) : null,
                    onSkip: due
                        ? () => skipSeriesOnce(ctx, s, title: name)
                        : null,
                  );
                },
              ),
          ],
        ),
      ],
    );
  }
}

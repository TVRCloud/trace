import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/tax_api.dart';
import '../../core/category_style.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/tax.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';

/// "What counts as deductible": every spending category of the year with a switch. [fy] is the year whose spending is
/// listed (null for the current one).
Future<void> showDeductibleSheet(BuildContext context, {required int? fy}) =>
    showAppSheet<void>(context, builder: (_) => DeductibleSheet(fy: fy));

/// The categories on the sheet: what the person marked plus what they spent on that year, marked first, then the
/// biggest spending. Names are compared lower case, as the server keeps them.
List<({String key, String label, int spent, bool on})> deductibleChoices(TaxSummary s) {
  final spent = <String, int>{};
  for (final c in s.expenseByCategory) {
    final k = TaxCategoriesNotifier.keyOf(c.category);
    spent[k] = (spent[k] ?? 0) + c.total;
  }
  final marked = {for (final c in s.deductibleCategories) TaxCategoriesNotifier.keyOf(c)};
  final keys = {...marked, ...spent.keys}..remove('');
  final rows = [
    for (final k in keys) (key: k, label: categoryLabel(k), spent: spent[k] ?? 0, on: marked.contains(k)),
  ];
  rows.sort((a, b) {
    if (a.on != b.on) return a.on ? -1 : 1;
    if (a.spent != b.spent) return b.spent.compareTo(a.spent);
    return a.key.compareTo(b.key);
  });
  return rows;
}

class DeductibleSheet extends ConsumerWidget {
  const DeductibleSheet({super.key, required this.fy});
  final int? fy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final hidden = ref.watch(balanceHiddenProvider);
    final async = ref.watch(taxSummaryProvider(fy));
    final summary = async.value;
    final st = ref.watch(taxCategoriesProvider);
    final choices = summary == null ? const <({String key, String label, int spent, bool on})>[] : deductibleChoices(summary);
    final error = st.error;
    return Column(
      children: [
        SheetHeader(
          title: 'Deductible categories',
          trailing: SheetAction('Done', strong: true, onPressed: () => Navigator.of(context).maybePop()),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, AppSpace.xl),
            children: [
              Text(
                'Spending in a category you switch on counts as deductible, in every year. You can still flag a single '
                'expense yourself from its details.',
                style: t.bodyMedium,
              ),
              const SizedBox(height: AppSpace.m),
              if (error != null) ...[
                InlineMessage(warn: true, message: taxErrorMessage(error)),
                const SizedBox(height: AppSpace.m),
              ],
              if (summary == null && async.hasError)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpace.m),
                  child: Column(
                    children: [
                      InlineMessage(warn: true, message: taxErrorMessage(async.error!)),
                      const SizedBox(height: AppSpace.m),
                      OutlinedButton(
                        onPressed: () => ref.invalidate(taxSummaryProvider(fy)),
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                )
              else if (summary == null)
                const Padding(
                  padding: EdgeInsets.only(top: AppSpace.s),
                  child: Column(
                    children: [
                      Skeleton(height: 52),
                      SizedBox(height: AppSpace.s),
                      Skeleton(height: 52),
                      SizedBox(height: AppSpace.s),
                      Skeleton(height: 52),
                    ],
                  ),
                )
              else if (choices.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpace.l),
                  child: Text('Categories you spend on show up here.', style: t.bodyMedium, textAlign: TextAlign.center),
                )
              else
                for (final c in choices)
                  _ChoiceRow(
                    label: c.label,
                    category: c.key,
                    subtitle: c.spent > 0
                        ? '${hidden ? '••••' : formatRupees(c.spent)} spent in ${summary.label}'
                        : 'Nothing spent in ${summary.label}',
                    on: st.pending[c.key] ?? c.on,
                    busy: st.pending.containsKey(c.key),
                    onChanged: (v) {
                      Haptics.select();
                      ref.read(taxCategoriesProvider.notifier).toggle(c.key, v);
                    },
                  ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    required this.label,
    required this.category,
    required this.subtitle,
    required this.on,
    required this.busy,
    required this.onChanged,
  });
  final String label;
  final String category;
  final String subtitle;
  final bool on;
  final bool busy;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: ListRow(
      title: label,
      subtitle: subtitle,
      leading: CategoryTile(category: category, size: AppSizes.tileSm),
      trailing: Switch(value: on, onChanged: busy ? null : onChanged),
      onTap: busy ? null : () => onChanged(!on),
    ),
  );
}

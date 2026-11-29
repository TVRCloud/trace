import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/category_style.dart';
import '../../core/providers.dart';
import '../../core/txn_extras.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../theme/tokens.dart';

/// Categories offered in the filter, in the order people think of them.
const filterCategories = [
  'food',
  'groceries',
  'shopping',
  'transport',
  'fuel',
  'travel',
  'entertainment',
  'subscriptions',
  'bills',
  'utilities',
  'rent',
  'health',
  'education',
  'salary',
  'transfer',
  'other',
];

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Quick date ranges. `to` is today for all of them.
enum DatePreset { any, week, month, thirty }

extension DatePresetX on DatePreset {
  String get label => switch (this) {
    DatePreset.any => 'Any time',
    DatePreset.week => 'This week',
    DatePreset.month => 'This month',
    DatePreset.thirty => 'Last 30 days',
  };

  (DateTime?, DateTime?) range([DateTime? now]) {
    final today = _day(now ?? DateTime.now());
    return switch (this) {
      DatePreset.any => (null, null),
      DatePreset.week => (today.subtract(Duration(days: today.weekday - 1)), today),
      DatePreset.month => (DateTime(today.year, today.month), today),
      DatePreset.thirty => (today.subtract(const Duration(days: 29)), today),
    };
  }
}

/// "5 Oct - 12 Oct", or a single day.
String describeRange(DateTime from, DateTime to) {
  final f = DateFormat('d MMM');
  return _day(from) == _day(to) ? f.format(from) : '${f.format(from)} – ${f.format(to)}';
}

/// Which preset the range equals, if any.
DatePreset? presetOf(DateTime? from, DateTime? to, [DateTime? now]) {
  for (final p in DatePreset.values) {
    final (f, t) = p.range(now);
    if (f == null && t == null && from == null && to == null) return p;
    if (f != null && from != null && t != null && to != null && _day(f) == _day(from) && _day(t) == _day(to)) return p;
  }
  return null;
}

/// Which part of the filter a sheet offers: everything, only the dates (the round date button on Transactions) or
/// only category and tag (the category pill).
enum FilterSection { all, dates, categories }

/// Opens the filter sheet; null if dismissed, else the chosen filter. [section] limits it to the dates or to category
/// and tag; the other values are carried through unchanged.
Future<ActivityFilter?> showActivityFilterSheet(
  BuildContext context,
  ActivityFilter current, {
  FilterSection section = FilterSection.all,
}) => showAppSheet<ActivityFilter>(
  context,
  detents: false,
  builder: (_) => ActivityFilterSheet(current: current, section: section),
);

class ActivityFilterSheet extends ConsumerStatefulWidget {
  const ActivityFilterSheet({super.key, required this.current, this.section = FilterSection.all});
  final ActivityFilter current;
  final FilterSection section;

  @override
  ConsumerState<ActivityFilterSheet> createState() => _ActivityFilterSheetState();
}

class _ActivityFilterSheetState extends ConsumerState<ActivityFilterSheet> {
  late String? _tag = widget.current.tag;
  late String? _category = widget.current.category;
  late DateTime? _from = widget.current.dateFrom;
  late DateTime? _to = widget.current.dateTo;

  Future<void> _custom() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
      initialDateRange: _from != null && _to != null ? DateTimeRange(start: _from!, end: _to!) : null,
    );
    if (r == null || !mounted) return;
    setState(() {
      _from = _day(r.start);
      _to = _day(r.end);
    });
  }

  ActivityFilter get _result =>
      widget.current.copyWith(category: () => _category, tag: () => _tag, dateFrom: () => _from, dateTo: () => _to);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final preset = presetOf(_from, _to);
    final custom = _from != null && _to != null && preset == null;
    final dates = widget.section != FilterSection.categories;
    final cats = widget.section != FilterSection.dates;
    final empty = (!cats || (_category == null && _tag == null)) && (!dates || (_from == null && _to == null));
    final tags = ref.watch(tagSuggestionsProvider).value ?? const <String>[];

    Widget chips(List<Widget> items) => Wrap(spacing: AppSpace.s, runSpacing: AppSpace.s, children: items);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(
          title: switch (widget.section) {
            FilterSection.all => 'Filters',
            FilterSection.dates => 'Dates',
            FilterSection.categories => 'Category and tag',
          },
          leading: SheetAction(
            'Reset',
            onPressed: empty
                ? null
                : () => setState(() {
                    if (cats) {
                      _category = null;
                      _tag = null;
                    }
                    if (dates) {
                      _from = null;
                      _to = null;
                    }
                  }),
          ),
          trailing: SheetAction(
            'Apply',
            strong: true,
            onPressed: () {
              Haptics.success();
              Navigator.of(context).pop(_result);
            },
          ),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.fromLTRB(
              AppSpace.gutter,
              AppSpace.s,
              AppSpace.gutter,
              AppSpace.l + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              if (dates) ...[
                Text('Date', style: t.titleSmall),
                const SizedBox(height: AppSpace.s),
                chips([
                  for (final p in DatePreset.values)
                    ChoiceChip(
                      label: Text(p.label),
                      selected: preset == p,
                      onSelected: (_) {
                        final r = p.range();
                        setState(() {
                          _from = r.$1;
                          _to = r.$2;
                        });
                      },
                    ),
                  ChoiceChip(
                    avatar: const Icon(Icons.calendar_month_rounded, size: 18),
                    label: Text(custom ? describeRange(_from!, _to!) : 'Pick dates'),
                    selected: custom,
                    onSelected: (_) => _custom(),
                  ),
                ]),
              ],
              if (dates && cats) const SizedBox(height: AppSpace.l),
              if (cats) ...[
                Text('Category', style: t.titleSmall),
                const SizedBox(height: AppSpace.s),
                chips([
                  ChoiceChip(
                    label: const Text('All'),
                    selected: _category == null,
                    onSelected: (_) => setState(() => _category = null),
                  ),
                  for (final c in filterCategories)
                    ChoiceChip(
                      avatar: Icon(categoryStyle(c).icon, size: 18, color: categoryStyle(c).color),
                      label: Text(categoryLabel(c)),
                      selected: _category == c,
                      onSelected: (_) => setState(() => _category = _category == c ? null : c),
                    ),
                ]),
                if (tags.isNotEmpty || _tag != null) ...[
                  const SizedBox(height: AppSpace.l),
                  Text('Tag', style: t.titleSmall),
                  const SizedBox(height: AppSpace.s),
                  chips([
                    ChoiceChip(
                      label: const Text('All'),
                      selected: _tag == null,
                      onSelected: (_) => setState(() => _tag = null),
                    ),
                    for (final tag in {?_tag, ...tags})
                      ChoiceChip(
                        avatar: const Icon(Icons.sell_outlined, size: 18),
                        label: Text(tag),
                        selected: _tag == tag,
                        onSelected: (_) => setState(() => _tag = _tag == tag ? null : tag),
                      ),
                  ]),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

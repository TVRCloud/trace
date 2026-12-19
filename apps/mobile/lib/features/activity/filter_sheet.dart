import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/account_identity.dart';
import '../../core/category_style.dart';
import '../../core/labels.dart' show accountIcon;
import '../../core/platform_capabilities.dart';
import '../../shared/account_picker.dart';
import '../../shared/widgets/pills.dart';
import '../../core/providers.dart';
import '../../core/api/models.dart';
import '../../core/categories.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/section_widgets.dart';
import '../../theme/tokens.dart';
import '../../core/dates.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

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

/// "5 Oct \u2013 12 Oct", or a single day.
String describeRange(DateTime from, DateTime to, {DateTime? now}) => dayRangeText(from, to, now: now);

/// Which preset the range equals, if any.
DatePreset? presetOf(DateTime? from, DateTime? to, [DateTime? now]) {
  for (final p in DatePreset.values) {
    final (f, t) = p.range(now);
    if (f == null && t == null && from == null && to == null) return p;
    if (f != null && from != null && t != null && to != null && _day(f) == _day(from) && _day(t) == _day(to)) return p;
  }
  return null;
}

/// Which part of the filter a sheet offers: everything (the Filters button: account, category, dates and the capture
/// log), only the dates or only category.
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
  late String? _account = widget.current.accountId;
  late String? _category = widget.current.categoryId;
  late DateTime? _from = widget.current.dateFrom;
  late DateTime? _to = widget.current.dateTo;

  Future<void> _custom() async {
    final now = ref.read(zonedNowProvider);
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year, now.month, now.day),
      initialDateRange: _from != null && _to != null ? DateTimeRange(start: _from!, end: _to!) : null,
    );
    if (r == null || !mounted) return;
    setState(() {
      _from = _day(r.start);
      _to = _day(r.end);
    });
  }

  ActivityFilter get _result => widget.current.copyWith(
    accountId: () => _account,
    categoryId: () => _category,
    dateFrom: () => _from,
    dateTo: () => _to,
  );

  Future<void> _pickAccount(List<Account> accounts) async {
    final choice = await showAccountPicker(context, accounts: accounts, selectedId: _account, allowAll: true);
    if (choice == null || !mounted) return;
    setState(() => _account = choice.id);
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(zonedNowProvider);
    final preset = presetOf(_from, _to, now);
    final custom = _from != null && _to != null && preset == null;
    final dates = widget.section != FilterSection.categories;
    final cats = widget.section != FilterSection.dates;
    final every = widget.section == FilterSection.all;
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final account = accounts.where((a) => a.id == _account).firstOrNull;
    final canCapture = every && ref.watch(platformCapabilitiesProvider).autoCapture;
    final empty = (!every || _account == null) && (!cats || _category == null) && (!dates || (_from == null && _to == null));
    final categories = (ref.watch(categoriesProvider).value ?? const <Category>[])
        .where((c) => !c.isArchived || c.id == _category)
        .toList()
      ..sort((a, b) => a.kind == b.kind ? a.sortOrder.compareTo(b.sortOrder) : a.kind.compareTo(b.kind));

    // A chip is 36 high inside a 48 dp touch target, so rows already sit 12 apart with no run spacing (8 on top of it
    // read as 20); the 48 dp target stays.
    // Past 1.3x text a chip outgrows its 48 dp target, so rows would touch: 8 between them then.
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    Widget chips(List<Widget> items) => Wrap(spacing: AppSpace.s, runSpacing: large ? AppSpace.s : 0, children: items);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(
          title: switch (widget.section) {
            FilterSection.all => 'Filters',
            FilterSection.dates => 'Dates',
            FilterSection.categories => 'Category',
          },
          leading: SheetAction('Cancel', onPressed: () => Navigator.of(context).pop()),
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
              0,
              AppSpace.gutter,
              AppSpace.l + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              if (every) ...[
                const FieldHeading('Account'),
                Align(
                  alignment: Alignment.centerLeft,
                  child: AccountPill(
                    key: const Key('accountFilter'),
                    icon: account == null ? LucideIcons.wallet : accountIcon(account.type),
                    label: _account == null ? 'All accounts' : (account?.name ?? 'Account'),
                    // Which account it is, as the picker shows it: "HDFC · •• 4321".
                    detail: account == null ? null : accountIdentityLine(account),
                    semanticsLabel: account == null ? null : [account.name, ?accountIdentitySpoken(account)].join(', '),
                    semanticsHint: 'Choose which account to show',
                    onTap: accounts.isEmpty ? null : () => _pickAccount(accounts),
                  ),
                ),
                const SizedBox(height: AppSpace.l),
              ],
              if (dates) ...[
                const FieldHeading('Date'),
                chips([
                  for (final p in DatePreset.values)
                    ChoiceChip(
                      label: Text(p.label),
                      selected: preset == p,
                      onSelected: (_) {
                        final r = p.range(now);
                        setState(() {
                          _from = r.$1;
                          _to = r.$2;
                        });
                      },
                    ),
                  ChoiceChip(
                    avatar: const Icon(LucideIcons.calendarDays, size: 18),
                    label: Text(custom ? describeRange(_from!, _to!, now: zonedNowOf(context)) : 'Pick dates'),
                    selected: custom,
                    onSelected: (_) => _custom(),
                  ),
                ]),
              ],
              if (dates && cats) const SizedBox(height: AppSpace.l),
              if (cats) ...[
                // On the Category sheet the title already says it.
                if (every) const FieldHeading('Category'),
                chips([
                  ChoiceChip(
                    label: const Text('All'),
                    selected: _category == null,
                    onSelected: (_) => setState(() => _category = null),
                  ),
                  for (final c in categories)
                    ChoiceChip(
                      avatar: Icon(categoryStyleOf(c).icon, size: 18, color: categoryStyleOf(c).color),
                      label: Text(c.name),
                      selected: _category == c.id,
                      onSelected: (_) => setState(() => _category = _category == c.id ? null : c.id),
                    ),
                ]),
              ],
              if (canCapture) ...[
                // The heading is a FieldHeading like Account, Date and Category, so they share one left edge.
                if (every || dates || cats) const SizedBox(height: AppSpace.l),
                const FieldHeading('Capture log'),
                GroupedSection(
                  children: [
                    ListRow(
                      key: const Key('capturesRow'),
                      title: 'Show the capture log',
                      subtitle: 'Bank messages this phone captured, not your transactions',
                      chevron: true,
                      onTap: () {
                        Haptics.select();
                        ref.read(activityTabProvider.notifier).set(ActivityTab.captures);
                        Navigator.of(context).pop(_result);
                      },
                    ),
                  ],
                ),
              ],
              // Reset is not a way out, so it lives with the filters it clears, not in the header's dismiss slot.
              const SizedBox(height: AppSpace.l),
              Center(
                child: TextButton(
                  key: const Key('filterReset'),
                  onPressed: empty
                      ? null
                      : () => setState(() {
                          if (every) _account = null;
                          if (cats) _category = null;
                          if (dates) {
                            _from = null;
                            _to = null;
                          }
                        }),
                  child: const Text('Reset filters'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

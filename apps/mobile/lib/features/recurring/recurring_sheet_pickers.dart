// ignore_for_file: invalid_use_of_protected_member
// Part of _RecurringSheetState: methods on the State, split out to keep files short.
part of 'recurring_sheet.dart';

extension _RecurringSheetPickers on _RecurringSheetState {
  Future<void> _pickAccount(List<Account> accounts, {required bool to}) async {
    final choice = await showAccountPicker(
      context,
      accounts: accounts,
      selectedId: to ? _toId : _accountId,
      title: to
          ? 'Move money to'
          : (_transfer ? 'Move money from' : 'Choose account'),
    );
    final id = choice?.id;
    if (id == null || !mounted) return;
    setState(() {
      if (to) {
        _toId = id;
      } else {
        _accountId = id;
      }
    });
    _touch(to ? 'toAccountId' : 'accountId');
  }

  /// "Add an account" from inside the sheet: the account sheet opens over it, and once saved this one goes on with
  /// the new account picked and everything typed still there.
  Future<void> _addAccount() async {
    FocusScope.of(context).unfocus();
    final before = {for (final a in ref.read(accountsProvider).value ?? const <Account>[]) a.id};
    if (await showAccountSheet(context) != true || !mounted) return;
    final List<Account> now;
    try {
      now = await ref.refresh(accountsProvider.future);
    } on Object {
      return; // The list reads again on its own; what was typed stays.
    }
    final added = now.where((a) => !before.contains(a.id)).firstOrNull;
    if (added == null || !mounted) return;
    setState(() {
      final ends = placeNewAccount(added.id, transfer: _transfer, accountId: _accountId, toId: _toId);
      _accountId = ends.accountId;
      _toId = ends.toId;
    });
    _touch('accountId');
    _touch('toAccountId');
  }

  Future<void> _pickStart() async {
    final r = await pickRecurringDate(
      context,
      initial: _start,
      min: DateTime(2000),
      title: 'Starts',
    );
    final d = r?.date;
    if (d == null || !mounted) return;
    setState(() => _start = DateTime(d.year, d.month, d.day));
    _touch('startDate');
    _touch('endDate');
  }

  Future<void> _pickEnd() async {
    final r = await pickRecurringDate(
      context,
      initial: _end ?? _start,
      min: _start,
      allowClear: _end != null,
      title: 'Ends',
    );
    if (r == null || !mounted) return;
    final d = r.date;
    setState(() => _end = d == null ? null : DateTime(d.year, d.month, d.day));
    _touch('endDate');
  }

  void _setKind(String kind) {
    if (kind == _kind) return;
    setState(() {
      // A category of one kind is not one for the other.
      _categoryId = null;
      _kind = kind;
      _error = null;
      _issues = const {};
    });
  }

  Widget _fieldError(String key) {
    final m = _issues[key];
    if (m == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.xs,
        AppSpace.xs,
        AppSpace.xs,
        0,
      ),
      child: Semantics(
        liveRegion: true,
        child: Text(
          m,
          key: ValueKey('issue-$key'),
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: context.colors.expense),
        ),
      ),
    );
  }

  Widget _categories(AsyncValue<List<Category>> async) {
    return switch (async) {
      AsyncData(:final value) => () {
        final kind = _kind == 'income' ? 'income' : 'expense';
        final options = pickableCategories(value, kind);
        final current = categoryById(value, _categoryId);
        if (current != null && current.isArchived && current.kind == kind) {
          options.add(current);
        }
        if (options.isEmpty) {
          return Text(
            'No categories yet. Add one in Settings.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          );
        }
        return CategoryGrid(
          categories: options,
          selectedId: _categoryId,
          enabled: !_busy,
          onChanged: (cat) {
            setState(() => _categoryId = cat.id);
            _touch('categoryId');
          },
        );
      }(),
      AsyncError() => InlineMessage(
        icon: LucideIcons.cloudOff,
        message: "Couldn't load categories.",
        action: TextButton(
          onPressed: () => ref.invalidate(categoriesProvider),
          child: const Text('Try again'),
        ),
      ),
      _ => const RecurringCategoryGridSkeleton(),
    };
  }
}

/// The category grid while categories load: the same columns, 52 dp tiles, 6 gap and label line as `CategoryGrid`, in
/// two rows, so the sheet does not jump when the real grid lands.
class RecurringCategoryGridSkeleton extends StatelessWidget {
  const RecurringCategoryGridSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final cols = large ? 3 : 4;
    const gap = AppSpace.s;
    return SkeletonRegion(
      label: 'Loading categories',
      child: LayoutBuilder(
        builder: (_, box) {
          final w = (box.maxWidth - gap * (cols - 1)) / cols;
          return Wrap(
            spacing: gap,
            runSpacing: AppSpace.m,
            children: [
              for (var i = 0; i < cols * 2; i++)
                SizedBox(
                  width: w,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SkeletonBox(height: 52, circle: true),
                      const SizedBox(height: 6),
                      SkeletonText(style: Theme.of(context).textTheme.labelSmall, widths: const [1]),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

// ignore_for_file: invalid_use_of_protected_member
// Part of _AddTransactionSheetState: methods on the State, split out to keep files short.
part of 'add_transaction_sheet.dart';

extension _AddTransactionChips on _AddTransactionSheetState {
  /// Chips on the entry panel: white on the light panel, the card tone on the dark one.
  Color get _panelChip => context.colors.card;

  /// Account and date side by side; stacked at large text sizes.
  Widget _chips(List<Account> accounts, Account? current) {
    final account = InfoChip(
      icon: current == null ? LucideIcons.wallet : accountIcon(current.type),
      label: current == null ? 'Choose account' : current.name,
      detail: current == null ? null : accountIdentityLine(current),
      semanticLabel: current == null
          ? 'Choose account'
          : 'Account, ${current.name}${accountIdentitySpoken(current) == null ? '' : ', ${accountIdentitySpoken(current)}'}, '
                '${ref.watch(balanceHiddenProvider) ? 'balance hidden' : balanceText(current.balance, credit: current.isCredit)}. Change account',
      onTap: _busy || accounts.isEmpty ? null : () => _pickAccount(accounts),
      fill: _panelChip,
    );
    final date = InfoChip(
      icon: LucideIcons.calendar,
      label: _dateLabel(),
      semanticLabel: 'Date, ${DateFormat.yMMMMd().format(_date)}',
      onTap: _busy ? null : _pickDate,
      fill: _panelChip,
    );
    if (MediaQuery.textScalerOf(context).scale(1) > 1.3) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [account, const SizedBox(height: AppSpace.s), date],
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [Flexible(child: account), const SizedBox(width: AppSpace.s), date],
    );
  }

  Widget _categories(AsyncValue<List<Category>> async) {
    return switch (async) {
      AsyncData(:final value) => () {
        final options = pickableCategories(value, _income ? 'income' : 'expense');
        // An archived category the row already has stays selectable in an edit.
        final current = categoryById(value, _categoryId);
        if (current != null && current.isArchived && current.kind == (_income ? 'income' : 'expense')) {
          options.add(current);
        }
        if (options.isEmpty) {
          return Text('No categories yet. Add one in Settings.', textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall);
        }
        return CategoryGrid(
          categories: options,
          selectedId: _categoryId,
          enabled: !_busy,
          onChanged: (cat) => setState(() => _categoryId = cat.id),
        );
      }(),
      AsyncError() => InlineMessage(
        icon: Icons.cloud_off_outlined,
        message: "Couldn't load categories.",
        action: TextButton(onPressed: () => ref.invalidate(categoriesProvider), child: const Text('Try again')),
      ),
      _ => const CategoryGridSkeleton(),
    };
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/data_api.dart';
import '../../core/labels.dart';
import '../../core/providers.dart';
import '../../shared/haptics.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';

/// The picture at the top of an export or import screen: a tinted glyph, one line of what it does, one of how.
class DataHero extends StatelessWidget {
  const DataHero({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
  });
  final IconData icon;
  final Color color;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Slab(
      tint: color,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.16),
            ),
            child: SizedBox(
              width: AppSizes.tile,
              height: AppSizes.tile,
              child: Icon(icon, size: 20, color: color),
            ),
          ),
          const SizedBox(width: AppSpace.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(title, style: t.titleMedium),
                ),
                const SizedBox(height: AppSpace.xs),
                Text(message, style: t.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The account rows of an export or import: one row per active account, a check on the chosen one. With
/// [allLabel] there is a first row for every account (export), chosen when [selected] is null.
class AccountChoice extends ConsumerWidget {
  const AccountChoice({
    super.key,
    required this.selected,
    required this.onChanged,
    this.allLabel,
    this.header = 'Account',
    this.footer,
    this.enabled = true,
  });
  final String? selected;
  final ValueChanged<String?> onChanged;
  final String? allLabel;
  final String header;
  final String? footer;

  /// False while something that depends on the choice is in flight: the rows stay but do nothing.
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final accounts = ref.watch(accountsProvider);

    Widget check(bool on) => on
        ? Icon(Icons.check_rounded, color: c.primary)
        : const SizedBox.shrink();

    return accounts.when(
      loading: () => GroupedSection(
        header: header,
        children: const [SkeletonRows(count: 2)],
      ),
      error: (e, _) => GroupedSection(
        header: header,
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpace.gutter),
            child: ErrorState(
              message: dataErrorMessage(e),
              onRetry: () => ref.invalidate(accountsProvider),
            ),
          ),
        ],
      ),
      data: (list) => GroupedSection(
        header: header,
        footer: footer,
        children: [
          if (allLabel != null)
            ListRow(
              leading: const RowIcon(
                Icons.account_balance_wallet_rounded,
                color: RowColors.graphite,
              ),
              title: allLabel!,
              trailing: check(selected == null),
              semanticsLabel: selected == null
                  ? '$allLabel, selected'
                  : allLabel,
              onTap: enabled
                  ? () {
                      Haptics.select();
                      onChanged(null);
                    }
                  : null,
            ),
          for (final a in list)
            ListRow(
              leading: RowIcon(accountIcon(a.type), color: _tone(a.type)),
              title: a.name,
              trailing: check(selected == a.id),
              semanticsLabel: selected == a.id ? '${a.name}, selected' : a.name,
              onTap: enabled
                  ? () {
                      Haptics.select();
                      onChanged(a.id);
                    }
                  : null,
            ),
        ],
      ),
    );
  }

  static Color _tone(String type) => switch (type) {
    'credit_card' || 'credit' => RowColors.indigo,
    'cash' => RowColors.green,
    'wallet' => RowColors.amber,
    'savings' => RowColors.teal,
    'investment' => RowColors.yellow,
    'loan' => RowColors.pink,
    _ => RowColors.graphite,
  };
}

/// Shown for an error on these screens: fixed words, never the server's own text or anything from a file.
class DataError extends StatelessWidget {
  const DataError({super.key, required this.error, this.action});
  final Object error;
  final Widget? action;

  @override
  Widget build(BuildContext context) => InlineMessage(
    message: dataErrorMessage(error),
    icon: Icons.error_outline_rounded,
    warn: true,
    action: action,
  );
}

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/accounts.dart';
import '../../core/home.dart';
import '../../core/api/accounts_api.dart';
import '../../core/api/api_error.dart';
import '../../core/money.dart';
import '../../core/net_worth.dart';
import '../../core/providers.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../activity/add_transaction_sheet.dart' show addTransactionFlow;
import '../../shared/large_title_scaffold.dart';
import '../../shared/widgets.dart';
import '../../shared/window_class.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'accounts_hero.dart';
import 'account_sheet.dart';
import 'account_style.dart';
import 'wallet.dart';

/// The Accounts tab: net worth on the ledger page (tap for the full Net worth
/// page), then what you own and what you owe as plain rows with a way to add
/// each, lent and borrowed, the cards as a wallet you swipe through with what
/// is behind the card in front, and archived accounts in a folded row. Long
/// press a row or a card to archive it (Undo brings it back).
class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key, this.asTab = false});

  /// True on the Accounts tab: no back button, the profile button in the bar.
  /// False when pushed (a leftover link), with a back button.
  final bool asTab;

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(managedAccountsProvider);
    ref.invalidate(netWorthProvider);
    await ref
        .read(managedAccountsProvider.future)
        .catchError((_) => <ManagedAccount>[]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(managedAccountsProvider);
    final hidden = ref.watch(balanceHiddenProvider);
    final actions = [
      RoundIconButton(
        tooltip: 'Add account',
        icon: LucideIcons.plus,
        onPressed: () {
          Haptics.select();
          showAccountSheet(context);
        },
      ),
    ];
    final children = [
      switch (accounts) {
        AsyncData(:final value) => _Wallet(accounts: value, hidden: hidden),
        AsyncError(:final error) => _Failure(
          error: error,
          onRetry: () => ref.invalidate(managedAccountsProvider),
        ),
        _ => const _Loading(),
      },
    ];
    if (!asTab) {
      return DetailScaffold(
        title: 'Accounts',
        onRefresh: () => _refresh(ref),
        actions: actions,
        children: children,
      );
    }
    return LargeTitleScaffold(
      title: 'Accounts',
      showProfile: true,
      onRefresh: () => _refresh(ref),
      actions: actions,
      // An expanded window has room for the hero beside the lists.
      maxContentWidth: windowClassOf(context) == WindowClass.expanded
          ? AppLayout.contentTwoColumn
          : null,
      children: children,
    );
  }
}

class _Wallet extends ConsumerStatefulWidget {
  const _Wallet({required this.accounts, required this.hidden});
  final List<ManagedAccount> accounts;
  final bool hidden;

  @override
  ConsumerState<_Wallet> createState() => _WalletState();
}

class _WalletState extends ConsumerState<_Wallet> {
  int _selected = 0;
  bool _showArchived = false;

  /// From this content width the hero sits beside the lists.
  static const _twoColumns = 840.0;
  static const _heroWidth = 400.0;

  Future<void> _archive(ManagedAccount a) async {
    final messenger = ScaffoldMessenger.of(context);
    final api = ref.read(accountsApiProvider);
    void refresh() {
      ref.invalidate(managedAccountsProvider);
      ref.invalidate(accountsProvider);
      ref.read(homeProvider.notifier).refresh().ignore();
    }

    try {
      await api.archive(
        a.id,
        idempotencyKey:
            'archive-${a.id}-${DateTime.now().microsecondsSinceEpoch}',
      );
    } on ApiException catch (e) {
      Haptics.warn();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.userMessage)));
      return;
    }
    Haptics.success();
    refresh();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Archived ${a.name}'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              try {
                await api.restore(
                  a.id,
                  idempotencyKey:
                      'restore-${a.id}-${DateTime.now().microsecondsSinceEpoch}',
                );
                Haptics.success();
              } on ApiException catch (e) {
                messenger.showSnackBar(SnackBar(content: Text(e.userMessage)));
              }
              refresh();
            },
          ),
        ),
      );
  }

  void _open(ManagedAccount a) {
    Haptics.select();
    showAccountSheet(context, account: a);
  }

  void _add({String? type}) {
    Haptics.select();
    showAccountSheet(context, type: type);
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.accounts.where((a) => !a.isArchived).toList();
    final archived = widget.accounts.where((a) => a.isArchived).toList();
    final hidden = widget.hidden;
    if (active.isEmpty) {
      return _Empty(
        onAdd: () => showAccountSheet(context),
        archived: archived.isEmpty
            ? null
            : _archivedSection(context, archived, forceOpen: true),
      );
    }
    final assets = active
        .where((a) => a.balance > 0)
        .fold<int>(0, (s, a) => s + a.balance);
    final own = active.where((a) => !accountOwes(a)).toList();
    final owe = active.where(accountOwes).toList();
    final shown = active[_selected.clamp(0, active.length - 1)];

    final hero = staggered(0, _hero(active));
    final wallet = <Widget>[
      staggered(4, const _Header('Wallet')),
      staggered(
        4,
        WalletPager(
          accounts: active,
          hidden: hidden,
          onSelected: (i) => setState(() => _selected = i),
          onOpen: _open,
          onArchive: _archive,
        ),
      ),
      const SizedBox(height: AppSpace.s),
      staggered(
        5,
        AnimatedSize(
          duration: Motion.of(context, Motion.base),
          curve: Motion.settle,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: Motion.of(context, Motion.base),
            switchInCurve: Motion.out,
            switchOutCurve: Curves.easeIn,
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0, 0.04),
                  end: Offset.zero,
                ).animate(a),
                child: child,
              ),
            ),
            child: WalletDetail(
              key: ValueKey(shown.id),
              account: shown,
              hidden: hidden,
              share: assets > 0 && shown.balance > 0
                  ? shown.balance / assets
                  : null,
              onEdit: () => _open(shown),
              onArchive: () => _archive(shown),
              onTransfer: active.length > 1
                  ? () => addTransactionFlow(
                      context,
                      kind: 'transfer',
                      fromAccountId: shown.id,
                    )
                  : null,
            ),
          ),
        ),
      ),
    ];
    final archivedCount = archived.isEmpty ? 0 : 2;
    final lists = <Widget>[
      staggered(
        1,
        GroupedSection(
          header: 'What you own',
          children: [
            for (final a in own)
              _AccountRow(
                account: a,
                hidden: hidden,
                onTap: () => _open(a),
                onArchive: () => _archive(a),
              ),
            _AddRow(label: 'Add an account', onTap: _add),
          ],
        ),
      ),
      staggered(
        2,
        GroupedSection(
          header: 'What you owe',
          children: [
            for (final a in owe)
              _AccountRow(
                account: a,
                hidden: hidden,
                owed: true,
                onTap: () => _open(a),
                onArchive: () => _archive(a),
              ),
            _AddRow(
              label: 'Add a card or loan',
              onTap: () => _add(type: 'credit_card'),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpace.l),
      staggered(
        3,
        GroupedSection(
          children: [
            ListRow(
              leading: const RowIcon(
                LucideIcons.handCoins,
                color: RowColors.indigo,
              ),
              title: 'Lent and borrowed',
              subtitle: 'Money you lent or borrowed',
              chevron: true,
              onTap: () {
                Haptics.select();
                context.push('/plan/loans');
              },
            ),
          ],
        ),
      ),
      if (archived.isNotEmpty) ...[
        const SizedBox(height: AppSpace.l),
        staggered(6, _archivedSection(context, archived)),
      ],
    ];

    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth >= _twoColumns) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // The hero and the wallet on the left, the lists on the right.
              SizedBox(
                width: _heroWidth,
                child: Padding(
                  padding: const EdgeInsets.only(top: AppSpace.l),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      hero,
                      // The wallet's neighbour cards peek past the column on a
                      // phone; here they would run under the lists.
                      ClipRect(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: wallet,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.l),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: lists,
                ),
              ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [hero, ...lists.take(lists.length - archivedCount), ...wallet, ...lists.skip(lists.length - archivedCount)],
        );
      },
    );
  }

  /// Net worth from the server when it has it; otherwise (an older server,
  /// still loading, a failure) what the accounts add up to.
  Widget _hero(List<ManagedAccount> active) {
    final nw = ref.watch(netWorthProvider);
    final range = ref.watch(netWorthRangeProvider);
    final worth = nw.value;
    final net = worth?.netWorth ?? active.fold<int>(0, (s, a) => s + a.balance);
    return AccountsHero(
      net: net,
      parts: worth != null ? splitFromWorth(worth) : splitFromAccounts(active),
      hidden: widget.hidden,
      worth: worth,
      range: range,
      reloading: worth != null && nw.isLoading,
      onRange: (r) => ref.read(netWorthRangeProvider.notifier).pick(r),
      onTap: () => context.push('/plan/net-worth'),
    );
  }

  Widget _archivedSection(
    BuildContext context,
    List<ManagedAccount> archived, {
    bool forceOpen = false,
  }) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final open = forceOpen || _showArchived;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!forceOpen)
          Semantics(
            button: true,
            expanded: open,
            label: 'Archived accounts, ${archived.length}',
            excludeSemantics: true,
            onTap: () => setState(() => _showArchived = !_showArchived),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadii.sm),
              onTap: () {
                Haptics.select();
                setState(() => _showArchived = !_showArchived);
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: AppSpace.xl + AppSpace.m,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Archived accounts',
                          style: t.titleSmall?.copyWith(color: c.ink2),
                        ),
                      ),
                      Text(
                        '${archived.length}',
                        style: t.titleSmall?.copyWith(color: c.ink3),
                      ),
                      const SizedBox(width: AppSpace.xs),
                      AnimatedRotation(
                        turns: open ? 0.25 : 0,
                        duration: Motion.of(context, Motion.base),
                        curve: Motion.settle,
                        child: Icon(
                          LucideIcons.chevronRight,
                          size: 18,
                          color: c.ink2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        AnimatedSize(
          duration: Motion.of(context, Motion.base),
          curve: Motion.settle,
          alignment: Alignment.topCenter,
          child: open
              ? GroupedSection(
                  footer: 'Archived accounts keep their history and do not show on Home. Open one to bring it back.',
                  children: [
                    for (final a in archived)
                      ListRow(
                        leading: RowIcon(
                          accountRowIcon(a),
                          color: RowColors.graphite,
                        ),
                        title: a.name,
                        subtitle: accountSubtitle(a),
                        value: 'Archived',
                        chevron: true,
                        semanticsLabel:
                            '${a.name}, ${accountTypeLabel(a.type)}, archived',
                        onTap: () => _open(a),
                      ),
                  ],
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

/// A section title in the grouped-list style, for content that is not a list.
class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.gutter,
        AppSpace.l,
        AppSpace.gutter,
        AppSpace.s,
      ),
      child: Semantics(
        header: true,
        child: Text(text, style: t.titleSmall?.copyWith(color: context.colors.ink2)),
      ),
    );
  }
}

/// One account in "What you own" or "What you owe": a round token tinted by
/// its kind, the name, the kind in words, and the balance on the right (what
/// is owed reads as a plain amount: the group says it is owed). At large text
/// the balance drops under the kind. Tap edits it, long press archives it.
class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.account,
    required this.hidden,
    required this.onTap,
    required this.onArchive,
    this.owed = false,
  });
  final ManagedAccount account;
  final bool hidden;
  final bool owed;
  final VoidCallback onTap;
  final VoidCallback onArchive;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final a = account;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    // A card or loan paid past zero is money the bank owes back: shown as credit, never as owed.
    final inCredit = owed && a.balance > 0;
    final amount = owed && !inCredit ? a.balance.abs() : a.balance;
    final money = Text(
      hidden ? '••••' : formatPaise(amount),
      style: moneyStyle(
        context,
        size: 16,
        weight: FontWeight.w600,
        color: inCredit ? c.income : (!owed && a.balance < 0 ? c.expense : c.ink),
      ),
    );
    final spoken = hidden ? 'balance hidden' : spokenPaise(amount);
    return Semantics(
      button: true,
      label: '${a.name}, ${accountSubtitle(a)}, ${owed && !inCredit ? 'owed ' : ''}$spoken${inCredit ? ', in credit' : ''}',
      excludeSemantics: true,
      customSemanticsActions: {
        const CustomSemanticsAction(label: 'Archive'): onArchive,
      },
      child: InkWell(
        onTap: onTap,
        onLongPress: () {
          Haptics.warn();
          onArchive();
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.gutter,
              vertical: AppSpace.s + 2,
            ),
            child: Row(
              children: [
                RowIcon(accountRowIcon(a), color: accountRowColor(a)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        a.name,
                        style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
                        maxLines: large ? null : 1,
                        overflow: large ? null : TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        accountSubtitle(a),
                        style: t.bodySmall,
                        maxLines: large ? null : 2,
                        overflow: large ? null : TextOverflow.ellipsis,
                      ),
                      if (large) ...[const SizedBox(height: 2), money],
                    ],
                  ),
                ),
                if (!large) ...[
                  const SizedBox(width: AppSpace.m),
                  BlurSwitcher(
                    child: KeyedSubtree(key: ValueKey(hidden), child: money),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The last row of a group: a quiet way to add one more.
class _AddRow extends StatelessWidget {
  const _AddRow({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: ListRow.minHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.gutter,
              vertical: AppSpace.s,
            ),
            child: Row(
              children: [
                Container(
                  width: RowIcon.size,
                  height: RowIcon.size,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: c.link.withValues(alpha: 0.5)),
                  ),
                  child: Icon(LucideIcons.plus, size: 16, color: c.link),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    style: t.bodyLarge?.copyWith(
                      color: c.link,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Loading shaped like the screen (the hero, then the groups) so the real content
/// lands where it was.
class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading accounts',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: const [
            Skeleton(height: 280, radius: AppRadii.xl),
            SizedBox(height: AppSpace.xl),
            Skeleton(height: 180, radius: AppRadii.lg),
            SizedBox(height: AppSpace.l),
            Skeleton(height: 120, radius: AppRadii.lg),
          ],
        ),
      ),
    );
  }
}

/// Nothing yet: a ghost card inviting the first account.
class _Empty extends StatelessWidget {
  const _Empty({required this.onAdd, this.archived});
  final VoidCallback onAdd;
  final Widget? archived;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        staggered(
          0,
          Slab(
            tint: c.hero,
            onTap: onAdd,
            semanticLabel: 'Add account. No accounts yet.',
            padding: const EdgeInsets.symmetric(
              vertical: AppSpace.xl,
              horizontal: AppSpace.l,
            ),
            child: Column(
              children: [
                Icon(LucideIcons.wallet, size: 36, color: c.link),
                const SizedBox(height: AppSpace.m),
                Text('Your wallet is empty', style: t.titleMedium),
                const SizedBox(height: 4),
                Text(
                  'No accounts yet. Add a bank account, cash or a card to see where your money is.',
                  style: t.bodyMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpace.gutter),
                FilledButton(
                  onPressed: onAdd,
                  child: const Text('Add account'),
                ),
              ],
            ),
          ),
        ),
        if (archived != null) ...[
          const SizedBox(height: AppSpace.l),
          archived!,
        ],
      ],
    );
  }
}

class _Failure extends StatelessWidget {
  const _Failure({required this.error, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final e = error;
    final old = e is ApiException && (e.status == 404 || e.code == 'NOT_FOUND');
    final text = old
        ? "This server can't manage accounts from the phone yet. Update the server, then try again."
        : (e is ApiException ? e.userMessage : "Couldn't load your accounts.");
    return InlineMessage(
      warn: true,
      message: text,
      action: TextButton(onPressed: onRetry, child: const Text('Try again')),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/account_identity.dart';
import '../../core/accounts.dart';
import '../../core/credit_cards.dart' show CardSummary, creditCardSummaries;
import '../../core/api/accounts_api.dart';
import '../../core/api/models.dart';
import '../../core/credit_lines.dart';
import '../../core/dates.dart' show zonedNowProvider;
import '../../core/money.dart';
import '../../core/money_display.dart';
import '../../core/accounts_trend.dart';
import '../../core/providers.dart';
import '../../core/realtime/realtime_dispatcher.dart';
import '../../core/offline/save_runner.dart';
import '../../shared/error_text.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/scale.dart';
import '../activity/add_transaction_flow.dart';
import '../../shared/large_title_scaffold.dart';
import '../../shared/async_view.dart';
import '../../shared/skeleton.dart';
import '../../shared/top_bar.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/section_widgets.dart';
import '../../shared/window_class.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'accounts_hero.dart';
import 'account_order_sheet.dart';
import 'account_sheet.dart';
import 'account_style.dart';
import '../../shared/sized_skeleton.dart';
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
    // One refresh of everything that shows accounts (the loader's kept answer included), held until it is new.
    await ref.read(realtimeDispatcherProvider).afterWrite(const [Resource.accounts]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(managedAccountsProvider);
    final hidden = ref.watch(balanceHiddenProvider);
    final actions = [
      TopBarAction(
        tooltip: 'Add account',
        label: 'Add',
        icon: LucideIcons.plus,
        onPressed: () {
          Haptics.select();
          showAccountSheet(context);
        },
      ),
    ];
    final children = [
      // Value first: a refresh that fails keeps the accounts on screen with a line above them.
      AsyncView<List<Account>>(
        value: accounts,
        subject: 'your accounts',
        loading: const _Loading(),
        onRetry: () => ref.invalidate(managedAccountsProvider),
        data: (value) => _Wallet(accounts: value, hidden: hidden),
      ),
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
  final List<Account> accounts;
  final bool hidden;

  @override
  ConsumerState<_Wallet> createState() => _WalletState();
}

class _WalletState extends ConsumerState<_Wallet> {
  int _selected = 0;
  bool _showArchived = false;

  /// Ids being archived or restored right now: a second long press or tap on the same one does nothing (audit D23).
  final Set<String> _busy = {};

  Future<void> _archive(Account a) async {
    if (!_busy.add(a.id)) return;
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final api = ref.read(accountsApiProvider);
    final runner = ref.read(saveRunnerProvider);
    void refresh() => unawaited(container.read(realtimeDispatcherProvider).afterWrite(const [Resource.accounts]));

    try {
      // Retried on a weak connection with the same request; offline it says so (an archive is never queued).
      await runner.orThrow(() => api.archive(a.id));
    } catch (e) {
      Haptics.warn();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(errorText(e))));
      _busy.remove(a.id);
      return;
    }
    _busy.remove(a.id);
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
              if (!_busy.add(a.id)) return;
              try {
                await runner.orThrow(() => api.restore(a.id));
                Haptics.success();
              } catch (e) {
                messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
              } finally {
                _busy.remove(a.id);
              }
              refresh();
            },
          ),
        ),
      );
  }

  void _open(Account a) {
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
    // Owed follows the line (ADR 0028): a card on a shared limit shows the line's figure.
    // Rows use every account, archived included, for the line figure (as the web's accounts page); the totals and the
    // hero use the live ones. That mixed rule is the web's.
    final lines = CreditLines.of(widget.accounts);
    final liveCards = widget.accounts.where((a) => a.isCredit && !a.isArchived).toList();
    List<String> sharesWith(Account a) => [
      for (final o in liveCards)
        if (o.id != a.id && creditLineKey(o) == creditLineKey(a)) o.name,
    ];
    // The card as the Credit cards screen sees it (`creditSummaryProvider` builds the same from the same accounts), worked
    // out here so the detail under the wallet and the "Credit cards" row need no second provider and never grow later.
    final now = ref.watch(zonedNowProvider);
    final today = DateTime(now.year, now.month, now.day);
    final summaries = {for (final c in creditCardSummaries(widget.accounts, today)) c.account.id: c};
    CardSummary? summaryOf(Account a) => summaries[a.id];

    final hero = staggered(0, _hero(active));
    final wallet = <Widget>[
      staggered(4, const SectionHeader('Wallet', key: accountsWalletHeaderKey)),
      staggered(
        4,
        WalletPager(
          accounts: active,
          lines: lines,
          hidden: hidden,
          onSelected: (i) => setState(() => _selected = i),
          onOpen: _open,
          onArchive: _archive,
        ),
      ),
      // The dots (two or more accounts) already leave 8 under themselves; a lone card gets the 8 here.
      SizedBox(key: accountsDetailGapKey, height: active.length > 1 ? 0 : AppSpace.s),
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
              // The card as the Credit cards screen sees it, so a shared limit reads the same in both places.
              card: summaryOf(shown),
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
          key: accountsOwnKey,
          header: 'Money you have',
          children: [
            for (final a in own)
              _AccountRow(
                account: a,
                balance: a.balance,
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
          key: accountsCardsKey,
          header: 'Cards',
          children: [
            for (final a in owe)
              _AccountRow(
                account: a,
                balance: balanceAtLine(a, lines),
                sharedWith: lines.isShared(a) ? sharesWith(a) : const [],
                hidden: hidden,
                onTap: () => _open(a),
                onArchive: () => _archive(a),
              ),
            if (liveCards.isNotEmpty)
              ListRow(
                leading: const RowIcon(LucideIcons.creditCard, color: RowColors.indigo),
                title: 'Credit cards',
                // The sum of what the card rows above show as owed (a card in credit counts 0), not the summary's raw total.
                subtitle: cardsOwedTotal(active) > 0
                    ? '${hidden ? hiddenMoney() : formatLimit(cardsOwedTotal(active))} owed, due dates and limits'
                    : 'Nothing owed',
                chevron: true,
                onTap: () {
                  Haptics.select();
                  context.push('/accounts/cards');
                },
              ),
            _AddRow(
              label: 'Add a card',
              onTap: () => _add(type: 'credit_card'),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpace.l),
      staggered(
        3,
        active.length > 1
            ? GroupedSection(
                children: [
                  ListRow(
                    leading: const RowIcon(LucideIcons.arrowUpDown, color: RowColors.indigo),
                    title: 'Change the order',
                    subtitle: 'Choose which account comes first',
                    chevron: true,
                    onTap: () {
                      Haptics.select();
                      showAccountOrderSheet(context, active);
                    },
                  ),
                ],
              )
            : const SizedBox.shrink(),
      ),
      if (archived.isNotEmpty) ...[
        const SizedBox(height: AppSpace.l),
        staggered(6, _archivedSection(context, archived)),
      ],
    ];

    return _layout(hero: hero, lists: lists, wallet: wallet, archivedCount: archivedCount);
  }

  /// Net worth from the live accounts; the trend line and range switch join once the trend has loaded.
  Widget _hero(List<Account> active) {
    final nw = ref.watch(accountsTrendProvider);
    final range = ref.watch(trendRangeProvider);
    final trend = nw.value;
    final net = netWorthShown(active);
    return AccountsHero(
      net: net,
      parts: splitFromAccounts(active),
      hidden: widget.hidden,
      trend: trend,
      range: range,
      reloading: trend != null && nw.isLoading,
      trendLoading: trend == null && nw.isLoading,
      onRange: (r) => ref.read(trendRangeProvider.notifier).pick(r),
    );
  }

  Widget _archivedSection(
    BuildContext context,
    List<Account> archived, {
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
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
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
                        subtitle: accountListSubtitle(a),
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

/// Keys of the slots below the loading regions, the same on the skeleton and on the loaded screen
/// (`test/no_shift_money_test.dart` checks they do not move).
const accountsOwnKey = Key('accountsOwn');
const accountsCardsKey = Key('accountsCards');
const accountsWalletHeaderKey = Key('accountsWalletHeader');
const accountsDetailGapKey = Key('accountsDetailGap');

/// From this content width the hero sits beside the lists.
const _twoColumns = 840.0;
const _heroWidth = 400.0;

/// Where the pieces go: on a phone the hero, the lists, then the wallet (the last [archivedCount] list entries come
/// after it); on a wide window the hero and wallet on the left, the lists on the right. The loading skeleton uses the
/// same function with its own pieces, so both stand in the same places.
Widget _layout({
  required Widget hero,
  required List<Widget> lists,
  required List<Widget> wallet,
  required int archivedCount,
}) {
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

/// One account in "Money you have" or "Cards": a round token tinted by its kind, the name, what the name
/// does not say (kind and last four), and the figure on the right. A card or loan says what its figure is ("₹262 owed",
/// "₹12,190 in credit", "Nothing owed"); a bank account below zero shows its minus in the expense colour with a small
/// "Below zero". At large text the figure drops under the subtitle. Tap edits it, long press archives it.
class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.account,
    required this.balance,
    this.sharedWith = const [],
    required this.hidden,
    required this.onTap,
    required this.onArchive,
  });
  final Account account;

  /// The figure to show: the account's balance, or on a shared credit line the line's.
  final int balance;

  /// The other live cards on this card's shared limit (empty when it is not shared).
  final List<String> sharedWith;
  final bool hidden;
  final VoidCallback onTap;
  final VoidCallback onArchive;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final a = account;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final card = a.isCredit ? cardBalance(balance) : null;
    final settled = card?.state == CardFigureState.settled;
    final below = accountBelowZero(a);
    // What the figure is made of: the amount (masked by Hide balance) and the small word under it.
    final amountText = hidden
        ? '••••'
        : card != null
        ? card.amount
        : balanceAmount(balance);
    final note = card != null ? (settled ? (hidden ? null : 'Nothing owed') : card.note) : (below ? 'Below zero' : null);
    // A settled card is the words alone ("Nothing owed"), unless the balance is hidden.
    final showAmount = !(settled && !hidden);
    final tone = card?.state == CardFigureState.inCredit ? c.income : (below ? c.expense : c.ink);
    final spoken = hidden
        ? 'balance hidden'
        : card != null
        ? (settled ? 'nothing owed' : spokenCardBalance(balance))
        : '${below ? '' : 'balance '}${spokenWhole(balance)}${below ? ', below zero, check its opening balance' : ''}';
    final align = large ? CrossAxisAlignment.start : CrossAxisAlignment.end;
    final money = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: align,
      children: [
        if (showAmount)
          Text(
            amountText,
            style: moneyFor(context, MoneySize.row, color: tone),
          ),
        if (note != null) Text(note, style: t.bodySmall),
      ],
    );
    return Semantics(
      button: true,
      label: '${a.name}, ${accountListSubtitle(a)}, $spoken',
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
                RowIcon(accountRowIcon(a), color: accountRowColor(a), meaningful: true),
                const SizedBox(width: AppSpace.m),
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
                        accountListSubtitle(a),
                        style: t.bodySmall,
                        maxLines: large ? null : 2,
                        overflow: large ? null : TextOverflow.ellipsis,
                      ),
                      if (sharedWith.isNotEmpty)
                        Text(
                          'Shares its limit and what is owed with ${sharedWith.join(', ')}',
                          style: t.bodySmall,
                          maxLines: large ? null : 1,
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
                  width: RowIcon.sizeOf(context),
                  height: RowIcon.sizeOf(context),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: c.line),
                  ),
                  child: Icon(LucideIcons.plus, size: scaledIconSize(context, 16), color: c.ink2),
                ),
                const SizedBox(width: AppSpace.m),
                Expanded(
                  child: Text(
                    label,
                    style: t.bodyLarge?.copyWith(
                      color: c.ink,
                      fontWeight: FontWeight.w500,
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

/// Loading shaped like the screen: the same hero (the real one, laid out but not drawn, under a skeleton), the same
/// two groups with their headers and add rows, the order row, the wallet header, a card-sized pager and the detail
/// slab, placed by the same [_layout], so the real content lands where this was at every text size.
class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    // Static rows are the real ones (not touchable here); only what comes from the accounts is a bar.
    Widget still(Widget w) => IgnorePointer(child: w);
    return SkeletonRegion(
      label: 'Loading accounts',
      child: _layout(
        hero: const _HeroSkeleton(),
        archivedCount: 0,
        lists: [
          GroupedSection(
            key: accountsOwnKey,
            header: 'Money you have',
            children: [
              for (var i = 0; i < 2; i++) _SkeletonAccountRow(odd: i.isOdd),
              still(_AddRow(label: 'Add an account', onTap: () {})),
            ],
          ),
          GroupedSection(
            key: accountsCardsKey,
            header: 'Cards',
            children: [
              const _SkeletonAccountRow(odd: false, card: true),
              const _SkeletonCardsRow(),
              still(_AddRow(label: 'Add a card', onTap: () {})),
            ],
          ),
          const SizedBox(height: AppSpace.l),
          GroupedSection(
            children: [
              // The real row: its words are fixed.
              IgnorePointer(
                child: ListRow(
                  leading: const RowIcon(LucideIcons.arrowUpDown, color: RowColors.indigo),
                  title: 'Change the order',
                  subtitle: 'Choose which account comes first',
                  chevron: true,
                  onTap: () {},
                ),
              ),
            ],
          ),
        ],
        wallet: const [
          SectionHeader('Wallet', key: accountsWalletHeaderKey),
          WalletPagerSkeleton(),
          SizedBox(key: accountsDetailGapKey, height: 0),
          WalletDetailSkeleton(),
        ],
      ),
    );
  }
}

/// The hero while loading: the real [AccountsHero] with sample figures and the trend's room, laid out but not drawn,
/// sets the height (the label, the 48 pt figure at the text size, the change line, the line and the range switch,
/// the split bar and a legend of three parts); a plain skeleton card is drawn over it.
class _HeroSkeleton extends StatelessWidget {
  const _HeroSkeleton();

  @override
  Widget build(BuildContext context) => SizedSkeleton(
    sample: AccountsHero(
      net: 0,
      parts: const [
        SplitPart(SplitKind.cash, 1),
        SplitPart(SplitKind.savings, 1),
        SplitPart(SplitKind.owed, 1),
      ],
      hidden: false,
      range: TrendRange.values.first,
      onRange: (_) {},
      trendLoading: true,
    ),
    skeleton: const SkeletonHero(height: 0),
  );
}

/// The "Credit cards" row as bars, sized by the real row with a typical figure.
class _SkeletonCardsRow extends StatelessWidget {
  const _SkeletonCardsRow();

  @override
  Widget build(BuildContext context) => SizedSkeleton(
    sample: ListRow(
      leading: const RowIcon(LucideIcons.creditCard, color: RowColors.indigo),
      title: 'Credit cards',
      subtitle: '₹4,500 owed, due dates and limits',
      chevron: true,
      onTap: () {},
    ),
    skeleton: const SkeletonListRow(count: 1, card: false, trailing: false),
  );
}

/// An [_AccountRow] as bars: the real row laid out from a typical account sets the height (its subtitle and figure wrap
/// as they will at the text size), the round token, the name, the subtitle and the figure are drawn over it.
class _SkeletonAccountRow extends StatelessWidget {
  const _SkeletonAccountRow({required this.odd, this.card = false});
  final bool odd;

  /// The row of a credit card (a figure with its note).
  final bool card;

  static const _bank = Account(id: 'sample-bank', name: 'HDFC Savings', type: 'bank', balance: 12345600);
  static const _card = Account(id: 'sample-card', name: 'ICICI Credit Card', type: 'credit_card', balance: -450000);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final money = moneyFor(context, MoneySize.row);
    final a = card ? _card : _bank;
    return SizedSkeleton(
      sample: _AccountRow(account: a, balance: a.balance, hidden: false, onTap: () {}, onArchive: () {}),
      skeleton: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.s + 2),
        child: Row(
          children: [
            SkeletonBox(height: RowIcon.sizeOf(context), circle: true),
            const SizedBox(width: AppSpace.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SkeletonText(style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w500), widths: [odd ? 0.48 : 0.62]),
                  const SizedBox(height: 2),
                  SkeletonText(style: t.bodySmall, widths: [odd ? 0.44 : 0.38]),
                  if (large) ...[const SizedBox(height: 2), SkeletonText(style: money, widths: const [0.3])],
                ],
              ),
            ),
            if (!large) ...[
              const SizedBox(width: AppSpace.m),
              SizedBox(width: 64, child: SkeletonText(style: money, widths: const [1])),
            ],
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


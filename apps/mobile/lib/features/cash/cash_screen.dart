import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/cash_api.dart';
import '../../core/cash.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'cash_sheets.dart';

final _day = DateFormat('d MMM');

/// Cash in hand: the cash account's balance against a low-cash line, what
/// came out of banks at ATMs and what was spent in cash over the last 30
/// days. With no cash account yet it offers to set one up. Reached from the
/// Plan tab and from the cash card on Accounts.
class CashScreen extends ConsumerStatefulWidget {
  const CashScreen({super.key});

  @override
  ConsumerState<CashScreen> createState() => _CashScreenState();
}

class _CashScreenState extends ConsumerState<CashScreen> {
  void _said(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _setUp() async {
    Haptics.select();
    final saved = await showCashSetup(context);
    if (saved != null) _said('Cash set up');
  }

  Future<void> _edit(CashSummary s) async {
    Haptics.select();
    final saved = await showCashSettings(context, s);
    if (saved != null) _said('Cash updated');
  }

  @override
  Widget build(BuildContext context) {
    final cash = ref.watch(cashProvider);
    final hidden = ref.watch(balanceHiddenProvider);
    // The balance dropping under the line while the screen is open is worth a buzz.
    ref.listen(cashProvider, (prev, next) {
      final was = prev?.value?.isLow ?? false;
      if (next.value?.isLow == true && !was && prev?.hasValue == true) {
        Haptics.warn();
      }
    });
    final summary = cash.value;
    return DetailScaffold(
      title: 'Cash',
      actions: [
        if (summary != null && summary.hasAccount)
          RoundIconButton(
            tooltip: 'Cash settings',
            icon: LucideIcons.settings2,
            onPressed: () => _edit(summary),
          ),
      ],
      onRefresh: () => ref.read(cashProvider.notifier).refresh(),
      children: [
        ...switch (cash) {
          AsyncData(:final value) when !value.hasAccount => [
            CashEmpty(onSetUp: _setUp),
          ],
          AsyncData(:final value) => _content(value, hidden),
          AsyncError(:final error) when !cash.hasValue => [_errorView(error)],
          _ => const [CashSkeleton()],
        },
        const SizedBox(height: AppSpace.l),
      ],
    );
  }

  List<Widget> _content(CashSummary s, bool hidden) {
    final accounts = ref.watch(accountsProvider).value ?? const [];
    final names = {for (final a in accounts) a.id: a.name};
    final t = Theme.of(context).textTheme;
    return [
      Entrance(
        child: CashHero(summary: s, hidden: hidden, onEditLine: () => _edit(s)),
      ),
      const SizedBox(height: AppSpace.m),
      Entrance(
        index: 1,
        child: CashMonth(summary: s, hidden: hidden),
      ),
      const SizedBox(height: AppSpace.l),
      Padding(
        padding: const EdgeInsets.fromLTRB(AppSpace.xs, 0, 0, AppSpace.s),
        child: Semantics(
          header: true,
          child: Text('ATM withdrawals', style: t.titleSmall),
        ),
      ),
      Entrance(
        index: 2,
        child: s.recent.isEmpty
            ? const CashNoWithdrawals()
            : WithdrawalList(
                withdrawals: s.recent,
                accountNames: names,
                hidden: hidden,
              ),
      ),
    ];
  }

  Widget _errorView(Object error) {
    if (isOldServer(error)) {
      return InlineMessage(
        warn: true,
        icon: Icons.system_update_alt_rounded,
        message: "This server can't track cash from the app yet. Update the server, then pull down to try again.",
        action: TextButton(
          onPressed: () => ref.invalidate(cashProvider),
          child: const Text('Try again'),
        ),
      );
    }
    return ErrorState(
      message: error is ApiException
          ? error.userMessage
          : "Couldn't load your cash.",
      onRetry: () => ref.invalidate(cashProvider),
    );
  }
}

/// The one bold moment: what is in the wallet, as a figure that counts to
/// its value, over a bar with the low-cash line marked on it. The glow goes
/// amber and a plain sentence says so when the balance is at or under the
/// line.
class CashHero extends StatelessWidget {
  const CashHero({
    super.key,
    required this.summary,
    required this.hidden,
    required this.onEditLine,
  });
  final CashSummary summary;
  final bool hidden;
  final VoidCallback onEditLine;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final a = summary.account!;
    String money(int p) => hidden ? '••••' : formatPaise(p);
    final low = summary.isLow;
    final gap = (a.balance - summary.lowBalanceAt).abs();
    final line = summary.lowBalanceIsDefault
        ? '${money(summary.lowBalanceAt)} (default)'
        : money(summary.lowBalanceAt);
    final sentence = low
        ? (a.balance < 0
              ? 'Cash is overdrawn. Top up soon.'
              : '${money(gap)} under the line. Top up soon.')
        : '${money(gap)} above the line.';
    final tone = low ? RowColors.amber : RowColors.green;
    return Semantics(
      container: true,
      label:
          '${a.name}, ${hidden ? 'amount hidden' : spokenPaise(a.balance)} in hand. '
          '${low ? 'Running low. ' : ''}Low-cash line ${hidden ? 'hidden' : spokenPaise(summary.lowBalanceAt)}.',
      child: ExcludeSemantics(
        child: Slab(
          tint: tone,
          radius: AppRadii.xl,
          padding: const EdgeInsets.fromLTRB(
            AppSpace.l,
            AppSpace.l,
            AppSpace.l,
            AppSpace.s,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                low ? 'Running low' : 'In hand',
                style: t.bodyMedium?.copyWith(color: c.ink),
              ),
              const SizedBox(height: AppSpace.xs),
              HeroFigure(
                text: money(a.balance),
                paise: hidden ? null : a.balance,
                format: formatPaise,
                style: displayMoney(
                  context,
                  size: 44,
                  color: a.balance < 0 ? c.expense : c.ink,
                ),
              ),
              const SizedBox(height: AppSpace.m),
              GlowBar(
                value: summary.level,
                color: low ? c.amber : c.income,
                marks: const [0.5],
                semanticLabel: 'Cash against the low-cash line',
              ),
              const SizedBox(height: AppSpace.s),
              Text(sentence, style: t.bodySmall),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('Low-cash line $line', style: t.bodySmall),
                  TextButton(
                    onPressed: onEditLine,
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(
                        AppSizes.tapTarget,
                        AppSizes.tapTarget,
                      ),
                    ),
                    child: const Text('Change'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The last 30 days: how much went from banks into cash, how much was
/// spent from it, and how many trips to the ATM.
class CashMonth extends StatelessWidget {
  const CashMonth({super.key, required this.summary, required this.hidden});
  final CashSummary summary;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    String money(int p) => hidden ? '••••' : formatPaise(p);
    final n = summary.withdrawals;
    Widget stat(String label, String value, String note) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: t.bodySmall),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: moneyStyle(context, size: 22, color: c.ink),
          ),
        ),
        const SizedBox(height: 2),
        Text(note, style: t.bodySmall),
      ],
    );
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final withdrawn = stat(
      'Withdrawn',
      money(summary.withdrawn),
      n == 0 ? 'No ATM trips' : '$n ${n == 1 ? 'trip' : 'trips'} to the ATM',
    );
    final spent = stat(
      'Spent in cash',
      money(summary.spent),
      'Out of your wallet',
    );
    return Semantics(
      container: true,
      label:
          'Last 30 days. ${hidden ? 'Amounts hidden' : 'Withdrawn ${spokenPaise(summary.withdrawn)}, spent in cash ${spokenPaise(summary.spent)}'}. '
          '$n ATM ${n == 1 ? 'withdrawal' : 'withdrawals'}.',
      child: ExcludeSemantics(
        child: Slab(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Last 30 days', style: t.titleSmall),
              const SizedBox(height: AppSpace.m),
              if (stacked) ...[
                withdrawn,
                const SizedBox(height: AppSpace.m),
                spent,
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: withdrawn),
                    const SizedBox(width: AppSpace.m),
                    Expanded(child: spent),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The recent ATM withdrawals as one list: where the cash came from, when,
/// and how much. Neither green nor red: money only changed pockets.
class WithdrawalList extends StatelessWidget {
  const WithdrawalList({
    super.key,
    required this.withdrawals,
    required this.accountNames,
    required this.hidden,
  });
  final List<CashWithdrawal> withdrawals;
  final Map<String, String> accountNames;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Slab(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Column(
        children: [
          for (final (i, w) in withdrawals.indexed) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: AppSpace.gutter,
                endIndent: AppSpace.gutter,
                color: c.line2,
              ),
            _WithdrawalRow(
              withdrawal: w,
              from: accountNames[w.fromAccountId],
              hidden: hidden,
              t: t,
            ),
          ],
        ],
      ),
    );
  }
}

class _WithdrawalRow extends StatelessWidget {
  const _WithdrawalRow({
    required this.withdrawal,
    required this.from,
    required this.hidden,
    required this.t,
  });
  final CashWithdrawal withdrawal;
  final String? from;
  final bool hidden;
  final TextTheme t;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final w = withdrawal;
    final amount = hidden ? '••••' : formatPaise(w.amount);
    final title = w.description ?? 'ATM withdrawal';
    final sub = [
      if (from != null) 'From $from',
      _day.format(w.date),
    ].join(', ');
    return Semantics(
      container: true,
      label:
          '$title, ${hidden ? 'amount hidden' : spokenPaise(w.amount)}, $sub',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.gutter,
            vertical: AppSpace.m,
          ),
          child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.ink.withValues(alpha: 0.07),
                ),
                child: const SizedBox(
                  width: AppSizes.tileSm,
                  height: AppSizes.tileSm,
                  child: Icon(LucideIcons.landmark, size: 18),
                ),
              ),
              const SizedBox(width: AppSpace.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: t.titleSmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      sub,
                      style: t.bodySmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.s),
              Text(amount, style: moneyStyle(context, size: 15, color: c.ink)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Nothing taken out in 30 days: one quiet sentence that says how it happens.
class CashNoWithdrawals extends StatelessWidget {
  const CashNoWithdrawals({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
      child: Text(
        'No ATM withdrawals in the last 30 days. When a bank message says you took cash out, it lands here on its own.',
        style: t.bodyMedium,
      ),
    );
  }
}

/// No cash account yet: an empty ring around a note, and the one action.
class CashEmpty extends StatelessWidget {
  const CashEmpty({super.key, required this.onSetUp});
  final VoidCallback onSetUp;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: AppSpace.xl,
        horizontal: AppSpace.l,
      ),
      child: Column(
        children: [
          ExcludeSemantics(
            child: ProgressRing(
              value: 0,
              color: RowColors.green,
              size: 112,
              stroke: 8,
              child: Icon(LucideIcons.banknote, size: 36, color: c.ink2),
            ),
          ),
          const SizedBox(height: AppSpace.l),
          Text(
            'No cash account yet',
            style: t.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpace.xs),
          Text(
            'Set one up and ATM withdrawals move money from your bank into it, instead of counting as spending.',
            style: t.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpace.l),
          FilledButton(onPressed: onSetUp, child: const Text('Set up cash')),
        ],
      ),
    );
  }
}

/// Loading: the hero, the month and a list as shapes, so the real content lands where they were.
class CashSkeleton extends StatelessWidget {
  const CashSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Skeleton(height: 188, radius: AppRadii.xl),
        SizedBox(height: AppSpace.m),
        Skeleton(height: 112, radius: AppRadii.lg),
        SizedBox(height: AppSpace.l),
        Skeleton(height: 168, radius: AppRadii.lg),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/accounts_api.dart';
import '../../core/api/models.dart';
import '../../core/money.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../theme/tokens.dart';
import '../home/account_card.dart';
import 'account_style.dart';

/// The card model the Home card art draws, built from a managed account.
Account cardOf(ManagedAccount a) => Account(
  id: a.id,
  name: a.name,
  type: a.type,
  balance: a.balance,
  currency: a.currency,
  creditMeta: a.isCredit
      ? CreditMeta(
          network: a.card?.network,
          lastFourDigits: a.card?.lastFourDigits,
          cardholderName: a.card?.cardholderName,
        )
      : null,
  smsLastFour: a.smsLastFour,
);

/// A strip of full-width cards you swipe through, like a wallet. The card in
/// the middle is full size, its neighbours sit back (smaller, dimmer) and
/// follow the finger 1:1; a flick settles on the nearest card with the
/// pager's own physics. Tap opens it, long press archives it (with Undo).
class WalletPager extends StatefulWidget {
  const WalletPager({
    super.key,
    required this.accounts,
    required this.hidden,
    required this.onSelected,
    required this.onOpen,
    required this.onArchive,
  });
  final List<ManagedAccount> accounts;
  final bool hidden;
  final ValueChanged<int> onSelected;
  final ValueChanged<ManagedAccount> onOpen;
  final ValueChanged<ManagedAccount> onArchive;

  @override
  State<WalletPager> createState() => _WalletPagerState();
}

class _WalletPagerState extends State<WalletPager> {
  static const _fraction = 0.82;
  late final PageController _page = PageController(viewportFraction: _fraction);
  int _index = 0;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  void _go(int i) {
    if (Motion.reduced(context)) {
      _page.jumpToPage(i);
    } else {
      _page.animateToPage(i, duration: Motion.base, curve: Motion.settle);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.accounts;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4);
    return LayoutBuilder(
      builder: (context, box) {
        final pageW = box.maxWidth * _fraction;
        final cardW = pageW - AppSpace.m;
        final cardH = cardW * (AccountCard.height * scale) / AccountCard.width;
        return Column(
          children: [
            SizedBox(
              height: cardH + AppSpace.m,
              child: PageView.builder(
                controller: _page,
                padEnds: false,
                clipBehavior: Clip.none,
                itemCount: list.length,
                onPageChanged: (i) {
                  Haptics.select();
                  setState(() => _index = i);
                  widget.onSelected(i);
                },
                itemBuilder: (context, i) {
                  final a = list[i];
                  return AnimatedBuilder(
                    animation: _page,
                    builder: (context, child) {
                      final page =
                          _page.hasClients && _page.position.haveDimensions
                          ? (_page.page ?? 0)
                          : _index.toDouble();
                      final d = (page - i).abs().clamp(0.0, 1.0);
                      return Opacity(
                        opacity: 1 - 0.45 * d,
                        child: Transform.scale(
                          alignment: Alignment.centerLeft,
                          scale: 1 - 0.1 * d,
                          child: child,
                        ),
                      );
                    },
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Semantics(
                        customSemanticsActions: {
                          const CustomSemanticsAction(label: 'Archive'): () =>
                              widget.onArchive(a),
                        },
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onLongPress: () {
                            Haptics.warn();
                            widget.onArchive(a);
                          },
                          child: SizedBox(
                            width: cardW,
                            height: cardH,
                            child: FittedBox(
                              child: SizedBox(
                                width: AccountCard.width,
                                height: AccountCard.heightOf(context),
                                child: AccountCard(
                                  account: cardOf(a),
                                  hidden: widget.hidden,
                                  onTap: () => widget.onOpen(a),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (list.length > 1) ...[
              const SizedBox(height: AppSpace.s),
              Semantics(
                label: 'Account ${_index + 1} of ${list.length}',
                excludeSemantics: true,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < list.length; i++)
                      _Dot(active: i == _index, onTap: () => _go(i)),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.active, required this.onTap});
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 3,
          vertical: AppSpace.s,
        ),
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.base),
          curve: Motion.settle,
          width: active ? 18 : 6,
          height: 6,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(3),
            color: active ? c.ink : c.ink.withValues(alpha: 0.22),
          ),
        ),
      ),
    );
  }
}

/// What sits under the card for the account in front: for a credit card how
/// much of the limit is used, otherwise its share of the money held.
class WalletDetail extends StatelessWidget {
  const WalletDetail({
    super.key,
    required this.account,
    required this.hidden,
    required this.onEdit,
    required this.onArchive,
    this.onTransfer,
    this.share,
  });
  final ManagedAccount account;

  /// This account's part of everything held in positive balances (0 to 1).
  final double? share;
  final bool hidden;
  final VoidCallback onEdit;
  final VoidCallback onArchive;

  /// Opens a transfer out of this account; the button is left out when null.
  final VoidCallback? onTransfer;

  static String _ordinal(int d) {
    if (d % 100 >= 11 && d % 100 <= 13) return '${d}th';
    return '$d${switch (d % 10) {
      1 => 'st',
      2 => 'nd',
      3 => 'rd',
      _ => 'th',
    }}';
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final a = account;
    final limit = a.card?.creditLimit;
    final used = a.balance < 0 ? -a.balance : 0;
    final fraction = limit == null || limit <= 0 ? 0.0 : used / limit;
    final barColor = fraction >= 0.7
        ? c.expense
        : (fraction >= 0.3 ? c.amber : c.income);
    String money(int p) => hidden ? '••••' : formatPaise(p);
    final due = a.card?.paymentDueDay;
    return Slab(
      tint: accountRowColor(a),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            a.name,
            style: t.titleMedium,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(accountSubtitle(a), style: t.bodySmall),
          if (limit != null && limit > 0) ...[
            const SizedBox(height: AppSpace.gutter),
            GlowBar(
              value: fraction,
              color: barColor,
              marks: const [0.3],
              semanticLabel:
                  '${(fraction * 100).round()} percent of the limit used',
            ),
            const SizedBox(height: AppSpace.s),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: AppSpace.m,
              runSpacing: 2,
              children: [
                Text(
                  '${money(used)} of ${money(limit)} used',
                  style: t.bodySmall,
                ),
                Text(
                  fraction >= 1
                      ? 'Over the limit'
                      : '${money(limit - used)} available',
                  style: t.bodySmall?.copyWith(
                    color: fraction >= 1 ? c.expense : c.ink2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
          if ((limit == null || limit <= 0) && share != null) ...[
            const SizedBox(height: AppSpace.gutter),
            GlowBar(
              value: share!,
              color: accountRowColor(a),
              semanticLabel:
                  '${(share! * 100).round()} percent of the money you hold',
            ),
            const SizedBox(height: AppSpace.s),
            Text(
              '${(share! * 100).round()}% of the money you hold',
              style: t.bodySmall,
            ),
          ],
          if (due != null && due >= 1 && due <= 31) ...[
            const SizedBox(height: 2),
            Text('Bill due on the ${_ordinal(due)}', style: t.bodySmall),
          ],
          const SizedBox(height: AppSpace.s),
          Wrap(
            spacing: AppSpace.s,
            children: [
              if (onTransfer != null)
                TextButton.icon(
                  onPressed: onTransfer,
                  icon: const Icon(LucideIcons.arrowLeftRight, size: 16),
                  label: const Text('Transfer'),
                ),
              if (a.type == 'cash')
                TextButton.icon(
                  onPressed: () {
                    Haptics.select();
                    context.push('/plan/cash');
                  },
                  icon: const Icon(LucideIcons.banknote, size: 16),
                  label: const Text('Cash details'),
                ),
              TextButton.icon(
                onPressed: onEdit,
                icon: const Icon(LucideIcons.pencil, size: 16),
                label: const Text('Edit'),
              ),
              TextButton.icon(
                onPressed: onArchive,
                icon: const Icon(LucideIcons.archive, size: 16),
                label: const Text('Archive'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

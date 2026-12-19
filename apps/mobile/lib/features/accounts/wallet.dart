import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/account_identity.dart';
import '../../core/api/models.dart';
import '../../core/credit_cards.dart';
import '../../core/credit_lines.dart';
import '../../core/money.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/skeleton.dart';
import '../../theme/tokens.dart';
import '../home/account_card.dart';
import 'account_style.dart';
import '../../shared/sized_skeleton.dart';
import '../../core/dates.dart';

/// The card model the Home card art draws: the account itself (it carries the card details).
Account cardOf(Account a) => a;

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
    this.lines,
  });
  final List<Account> accounts;

  /// The credit lines, so a card on a shared limit shows the line's figure.
  final CreditLines? lines;
  final bool hidden;
  final ValueChanged<int> onSelected;
  final ValueChanged<Account> onOpen;
  final ValueChanged<Account> onArchive;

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
    final scale = AccountCard.scaleOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final pageW = box.maxWidth * _fraction;
        final cardW = pageW - AppSpace.m;
        final cardH = cardW * (AccountCard.height * scale) / AccountCard.width;
        return Column(
          children: [
            SizedBox(
              height: cardH,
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
                                  balance: widget.lines == null ? null : balanceAtLine(a, widget.lines!),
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
              // The dots carry 8 above and 8 below themselves (the card above and the detail under are flush).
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
    this.card,
  });
  final Account account;

  /// The card's summary from `creditSummaryProvider` (what every card on a shared limit owes, what is left), so the
  /// figures match the Credit cards screen. Null until it loads: then worked out from this account alone.
  final CardSummary? card;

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
    final summary = card ?? (a.isCredit ? CardSummary(account: a, today: zonedNowOf(context)) : null);
    final limit = summary?.creditLimit;
    final fraction = summary == null ? 0.0 : summary.utilization / 100;
    final barColor = fraction >= 0.7
        ? c.expense
        : (fraction >= 0.3 ? c.amber : c.income);
    // The band in words as well as in the bar's colour (the same bands as the Credit cards screen's `utilWords`).
    final band = fraction >= 0.7 ? 'high' : (fraction >= 0.3 ? 'worth a look' : 'fine');
    String money(int p) => hidden ? '••••' : formatRupees(p);
    final due = a.card?.dueDay;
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
          if (summary != null && limit != null && limit > 0) ...[
            const SizedBox(height: AppSpace.gutter),
            GlowBar(
              value: summary.barFill,
              color: barColor,
              marks: const [0.3],
              semanticLabel: '${summary.usedSpoken} of the limit used, $band',
            ),
            const SizedBox(height: AppSpace.s),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: AppSpace.m,
              runSpacing: 2,
              children: [
                Text(
                  '${summary.usedLabel} of ${money(limit)} used${summary.shared ? ' across ${summary.sharedWith.length + 1} cards' : ''} · $band',
                  style: t.bodySmall,
                ),
                Text(
                  summary.lineOwed > limit
                      ? 'Over the limit'
                      : '${money(summary.available)} available',
                  style: t.bodySmall?.copyWith(
                    color: summary.lineOwed > limit ? c.expense : c.ink2,
                    fontWeight: FontWeight.w500,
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
          _actions(context),
        ],
      ),
    );
  }

  /// Move money, Edit and Archive on one row of three equal buttons when every label (with its icon and padding) fits
  /// in a third of the row at its real size; otherwise each takes a full-width row of its own (an even stack, never one
  /// button alone on a second row, never a shrunk or cut label).
  Widget _actions(BuildContext context) {
    final c = context.colors;
    final style = Theme.of(context).textTheme.labelLarge;
    final scaler = MediaQuery.textScalerOf(context);
    const pad = AppSpace.xs;
    const iconSize = 16.0;
    const iconGap = AppSpace.s;
    final specs = [
      if (onTransfer != null) (c.ink, onTransfer, LucideIcons.arrowLeftRight, 'Move money'),
      (c.ink, onEdit, LucideIcons.pencil, 'Edit'),
      (c.ink2, onArchive, LucideIcons.archive, 'Archive'),
    ];
    double need(String label) =>
        (TextPainter(
              text: TextSpan(text: label, style: style),
              textDirection: TextDirection.ltr,
              textScaler: scaler,
              maxLines: 1,
            )..layout())
            .width +
        iconSize +
        iconGap +
        2 * pad;
    final widest = specs.map((s) => need(s.$4)).reduce((a, b) => a > b ? a : b);
    Widget button((Color, VoidCallback?, IconData, String) s) => TextButton.icon(
      style: TextButton.styleFrom(
        foregroundColor: s.$1,
        padding: const EdgeInsets.symmetric(horizontal: pad),
        minimumSize: const Size(0, AppSizes.tapTarget),
      ),
      onPressed: s.$2,
      icon: Icon(s.$3, size: iconSize),
      label: Text(s.$4, maxLines: 1),
    );
    // No LayoutBuilder: this sits inside an AnimatedSize, which must not be re-dirtied by a build during its layout. The
    // row is the window (a page column is capped at [AppLayout.contentMedium]) less the page gutters and the card's
    // padding; where the cap applies, three buttons always fit.
    final room = math.min(MediaQuery.sizeOf(context).width, AppLayout.contentMedium) - 4 * AppSpace.gutter;
    final buttons = [for (final s in specs) button(s)];
    if (widest * specs.length > room) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: buttons);
    }
    return Row(children: [for (final b in buttons) Expanded(child: b)]);
  }
}

/// The pager while the accounts load: one card-sized block with the same width, height and dot row as
/// [WalletPager], so the detail under it lands where it was. [dots] draws the room of the dot row (two or more
/// accounts).
class WalletPagerSkeleton extends StatelessWidget {
  const WalletPagerSkeleton({super.key, this.dots = true});
  final bool dots;

  @override
  Widget build(BuildContext context) {
    final scale = AccountCard.scaleOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final cardW = box.maxWidth * _WalletPagerState._fraction - AppSpace.m;
        final cardH = cardW * (AccountCard.height * scale) / AccountCard.width;
        return Column(
          children: [
            SizedBox(
              height: cardH,
              child: Align(
                alignment: Alignment.centerLeft,
                child: SkeletonBox(width: cardW, height: cardH, radius: AppRadii.xl),
              ),
            ),
            // The dot row: a dot 6 high with 8 above and below.
            if (dots) const SizedBox(height: 6 + 2 * AppSpace.s),
          ],
        );
      },
    );
  }
}

/// The detail under the card while the accounts load: the real [WalletDetail] for a typical account (name, the line
/// under it, the share bar and its caption, the action buttons) sets the height at the text size, a [Slab] of bars is
/// drawn over it.
class WalletDetailSkeleton extends StatelessWidget {
  const WalletDetailSkeleton({super.key});

  static const _sample = Account(id: 'sample', name: 'HDFC Savings', type: 'bank', balance: 12345600);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SizedSkeleton(
      sample: WalletDetail(account: _sample, hidden: false, share: 0.6, onEdit: () {}, onArchive: () {}, onTransfer: () {}),
      skeleton: Slab(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SkeletonText(style: t.titleMedium, widths: const [0.5]),
            const SizedBox(height: 2),
            SkeletonText(style: t.bodySmall, widths: const [0.4]),
            const SizedBox(height: AppSpace.gutter),
            const SkeletonBox(height: 8, radius: 4),
            const SizedBox(height: AppSpace.s),
            SkeletonText(style: t.bodySmall, widths: const [0.55]),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/idempotency.dart';
import '../../core/api/subscriptions_api.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/subscriptions.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'subscription_sheet.dart';
import 'subscriptions_look.dart';

String _money(int paise, bool hidden) => hidden ? '••••' : formatRupees(paise);

bool _bigText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.3;

/// Plan > Subscriptions: the charges that repeat, found from the expense
/// history. Leads with what they cost a year and where it goes, then the ones
/// still to look at (confirm or dismiss, with Undo), the confirmed ones, the
/// ones that seem to have stopped and the ones that were dismissed.
class SubscriptionsScreen extends ConsumerStatefulWidget {
  const SubscriptionsScreen({super.key});

  @override
  ConsumerState<SubscriptionsScreen> createState() =>
      _SubscriptionsScreenState();
}

class _SubscriptionsScreenState extends ConsumerState<SubscriptionsScreen> {
  /// What the person just chose, shown at once while the server catches up.
  final _local = <String, SubscriptionStatus>{};
  bool _showDismissed = false;

  Future<void> _set(
    Subscription s,
    SubscriptionStatus to, {
    bool undo = true,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final api = ref.read(subscriptionsApiProvider);
    final before = _local[s.id] ?? s.status;
    setState(() => _local[s.id] = to);
    if (to == SubscriptionStatus.confirmed) {
      Haptics.success();
    } else {
      Haptics.select();
    }
    try {
      await api.setStatus(s.id, to, idempotencyKey: newIdempotencyKey());
    } on ApiException catch (e) {
      Haptics.warn();
      if (mounted) setState(() => _local.remove(s.id));
      final gone = e.code == 'NOT_FOUND';
      if (gone) ref.invalidate(subscriptionsProvider);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              gone
                  ? 'That one changed. The list is up to date now.'
                  : e.userMessage,
            ),
          ),
        );
      return;
    }
    ref.invalidate(subscriptionsProvider);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(switch (to) {
            SubscriptionStatus.confirmed => 'Confirmed ${s.merchant}',
            SubscriptionStatus.dismissed => 'Dismissed ${s.merchant}',
            SubscriptionStatus.detected => 'Moved ${s.merchant} back to review',
          }),
          action: undo
              ? SnackBarAction(
                  label: 'Undo',
                  onPressed: () => _set(s, before, undo: false),
                )
              : null,
        ),
      );
    // The list reloads with the new status; drop the local copy once it has.
    await ref
        .read(subscriptionsProvider.future)
        .then<void>((_) {})
        .catchError((_) {});
    if (mounted) setState(() => _local.remove(s.id));
  }

  void _open(Subscription s) {
    Haptics.select();
    showSubscriptionSheet(context, subscription: s, onSet: (to) => _set(s, to));
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(subscriptionsProvider);
    final hidden = ref.watch(balanceHiddenProvider);
    return DetailScaffold(
      title: 'Subscriptions',
      onRefresh: () async {
        ref.invalidate(subscriptionsProvider);
        await ref
            .read(subscriptionsProvider.future)
            .then<void>((_) {})
            .catchError((_) {});
      },
      children: [
        if (async.hasValue)
          ..._body(context, async.requireValue, hidden)
        else if (async.hasError && isOldServer(async.error!))
          InlineMessage(
            warn: true,
            icon: Icons.system_update_alt_rounded,
            message: "This server can't find subscriptions for the app yet. Update the server, then pull down to try again.",
            action: TextButton(
              onPressed: () => ref.invalidate(subscriptionsProvider),
              child: const Text('Try again'),
            ),
          )
        else if (async.hasError)
          ErrorState(
            message: async.error is ApiException
                ? (async.error! as ApiException).userMessage
                : "Couldn't load your subscriptions.",
            onRetry: () => ref.invalidate(subscriptionsProvider),
          )
        else
          const SubscriptionsSkeleton(),
        const SizedBox(height: AppSpace.l),
      ],
    );
  }

  List<Widget> _body(
    BuildContext context,
    List<Subscription> all,
    bool hidden,
  ) {
    final shown = [
      for (final s in all)
        _local.containsKey(s.id) ? s.copyWith(status: _local[s.id]) : s,
    ];
    final g = SubscriptionGroups.of(shown);
    if (g.isEmpty) return [const SubscriptionsEmpty()];
    final now = DateTime.now();
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    var at = 1;
    Widget header(String text, {String? note}) => Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.xs,
        AppSpace.l,
        AppSpace.xs,
        AppSpace.s,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(text, style: t.titleMedium?.copyWith(color: c.ink2)),
          ),
          if (note != null) Text(note, style: t.bodySmall),
        ],
      ),
    );

    List<Widget> section(
      String title,
      List<Subscription> items, {
      String? note,
      bool review = false,
      bool quiet = false,
    }) {
      if (items.isEmpty) return const [];
      final start = at;
      at += items.length + 1;
      return [
        staggered(start, header(title, note: note)),
        for (final (i, s) in items.indexed)
          staggered(
            start + 1 + i,
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.m),
              child: Opacity(
                opacity: quiet ? 0.72 : 1,
                child: SubscriptionCard(
                  subscription: s,
                  now: now,
                  hidden: hidden,
                  onOpen: () => _open(s),
                  onConfirm: review
                      ? () => _set(s, SubscriptionStatus.confirmed)
                      : null,
                  onDismiss: review
                      ? () => _set(s, SubscriptionStatus.dismissed)
                      : null,
                ),
              ),
            ),
          ),
      ];
    }

    return [
      staggered(0, SubscriptionsHero(groups: g, now: now, hidden: hidden)),
      ...section(
        'To review',
        g.review,
        note: 'These repeat like a subscription. Confirm the ones that are, dismiss the rest.',
        review: true,
      ),
      ...section('Confirmed', g.confirmed),
      ...section(
        'Stopped charging',
        g.stopped,
        note: 'No charge for a while, so these are not counted.',
        quiet: true,
      ),
      if (g.dismissed.isNotEmpty) ...[
        staggered(
          at,
          _DismissedToggle(
            count: g.dismissed.length,
            open: _showDismissed,
            onTap: () => setState(() => _showDismissed = !_showDismissed),
          ),
        ),
        AnimatedSize(
          duration: Motion.of(context, Motion.base),
          curve: Motion.settle,
          alignment: Alignment.topCenter,
          child: _showDismissed
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final s in g.dismissed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpace.m),
                        child: Opacity(
                          opacity: 0.72,
                          child: SubscriptionCard(
                            subscription: s,
                            now: now,
                            hidden: hidden,
                            onOpen: () => _open(s),
                            restoreLabel: 'Put back',
                            onRestore: () =>
                                _set(s, SubscriptionStatus.detected),
                          ),
                        ),
                      ),
                  ],
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    ];
  }
}

/// The one loud thing on the page: what the subscriptions cost a year, with a
/// bar showing where it goes and what charges next.
class SubscriptionsHero extends StatelessWidget {
  const SubscriptionsHero({
    super.key,
    required this.groups,
    required this.now,
    required this.hidden,
  });
  final SubscriptionGroups groups;
  final DateTime now;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final n = groups.counted.length;
    final slices = costSlices(groups.counted);
    final next = groups.nextUp;
    final per = hidden ? 'hidden' : '${spokenPaise(groups.monthly)} a month';
    final nextLine = next == null
        ? null
        : '${next.merchant}: ${nextText(next, now).toLowerCase()}';
    return Slab(
      tint: RowColors.purple,
      radius: AppRadii.xl,
      padding: const EdgeInsets.all(AppSpace.l - 4),
      semanticLabel:
          'Subscriptions cost ${hidden ? 'hidden' : spokenPaise(groups.yearly)} a year, $per, $n ${n == 1 ? 'subscription' : 'subscriptions'}${nextLine == null ? '' : ', next: $nextLine'}',
      haptic: false,
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('You pay a year', style: t.bodyMedium),
            const SizedBox(height: AppSpace.xs),
            HeroFigure(
              text: _money(groups.yearly, hidden),
              paise: hidden ? null : groups.yearly,
              format: formatRupees,
              style: displayMoney(context, size: 40),
            ),
            const SizedBox(height: AppSpace.xs),
            Text(
              n == 0
                  ? 'Nothing is counted yet'
                  : '${_money(groups.monthly, hidden)} a month across $n ${n == 1 ? 'subscription' : 'subscriptions'}',
              style: t.bodySmall,
            ),
            if (slices.length > 1) ...[
              const SizedBox(height: AppSpace.m),
              CostBar(slices: slices),
            ],
            if (nextLine != null) ...[
              const SizedBox(height: AppSpace.m),
              Text(
                nextLine,
                style: t.bodySmall?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Where the monthly cost goes: one segment per big subscription, growing in
/// from the left, with a key under it.
class CostBar extends StatelessWidget {
  const CostBar({super.key, required this.slices});
  final List<CostSlice> slices;

  /// One colour per position, none of them the red or green that mean over and
  /// fine elsewhere; "Others" is grey.
  static const _palette = [
    RowColors.purple,
    RowColors.teal,
    RowColors.amber,
    RowColors.indigo,
  ];

  Color _tone(BuildContext context, CostSlice s) => s.category.isEmpty
      ? context.colors.ink3
      : _palette[slices.indexOf(s) % _palette.length];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final big = slices.first;
    return Semantics(
      label:
          '${big.label} is ${sharePercent(big, slices)} percent of the monthly cost',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: Motion.of(context, const Duration(milliseconds: 900)),
            curve: Motion.settle,
            builder: (_, v, _) => LayoutBuilder(
              builder: (_, box) => ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  height: 10,
                  width: box.maxWidth,
                  child: ClipRect(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      widthFactor: v,
                      child: SizedBox(
                        width: box.maxWidth,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final (i, s) in slices.indexed) ...[
                              if (i > 0)
                                SizedBox(
                                  width: 2,
                                  child: ColoredBox(color: c.card),
                                ),
                              Expanded(
                                flex: s.monthly,
                                child: ColoredBox(color: _tone(context, s)),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpace.s),
          Wrap(
            spacing: AppSpace.m,
            runSpacing: 2,
            children: [
              for (final s in slices)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _tone(context, s),
                      ),
                      child: const SizedBox(width: 8, height: 8),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '${s.label} ${sharePercent(s, slices)}%',
                        style: t.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One subscription: its glyph, name, when it charges next and the usual
/// amount. A subscription to review carries Confirm and Dismiss under it; a
/// dismissed one carries Put back.
class SubscriptionCard extends StatelessWidget {
  const SubscriptionCard({
    super.key,
    required this.subscription,
    required this.now,
    required this.hidden,
    required this.onOpen,
    this.onConfirm,
    this.onDismiss,
    this.onRestore,
    this.restoreLabel = 'Put back',
  });
  final Subscription subscription;
  final DateTime now;
  final bool hidden;
  final VoidCallback onOpen;
  final VoidCallback? onConfirm;
  final VoidCallback? onDismiss;
  final VoidCallback? onRestore;
  final String restoreLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final s = subscription;
    final cadence = cadenceLabel(s.cadence);
    final when = nextText(s, now);
    final amount = Text(
      _money(s.amount, hidden),
      style: moneyStyle(context, size: 17),
    );
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          s.merchant,
          style: t.titleSmall,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Text(when, style: t.bodySmall),
      ],
    );
    final head = _bigText(context)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CategoryTile(category: s.category, size: 40),
                  const SizedBox(width: AppSpace.m),
                  Expanded(child: info),
                ],
              ),
              const SizedBox(height: AppSpace.s),
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpace.s,
                  children: [
                    amount,
                    Text(cadence, style: t.bodySmall),
                  ],
                ),
              ),
            ],
          )
        : Row(
            children: [
              CategoryTile(category: s.category, size: 40),
              const SizedBox(width: AppSpace.m),
              Expanded(child: info),
              const SizedBox(width: AppSpace.s),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 132),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: amount,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      cadence,
                      style: t.bodySmall,
                      maxLines: 2,
                      textAlign: TextAlign.end,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          );
    final label =
        '${s.merchant}, $cadence, ${hidden ? 'hidden' : spokenPaise(s.amount)} each time, $when. Opens details';
    final hasActions = onConfirm != null || onRestore != null;
    return Slab(
      padding: const EdgeInsets.all(AppSpace.m + 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The info area opens the details; the buttons below are their own
          // targets, so the card itself is not one big button.
          Semantics(
            button: true,
            label: label,
            excludeSemantics: true,
            onTap: onOpen,
            child: Pressable(
              scale: 0.985,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onOpen,
                child: head,
              ),
            ),
          ),
          if (hasActions) ...[
            const SizedBox(height: AppSpace.m),
            Divider(height: 1, color: c.line2),
            const SizedBox(height: AppSpace.s),
            Wrap(
              spacing: AppSpace.s,
              runSpacing: AppSpace.xs,
              alignment: WrapAlignment.end,
              children: [
                if (onConfirm != null) ...[
                  TextButton(
                    onPressed: onDismiss,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(
                        AppSizes.tapTarget,
                        AppSizes.tapTarget,
                      ),
                    ),
                    child: const Text('Dismiss'),
                  ),
                  FilledButton.icon(
                    onPressed: onConfirm,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, AppSizes.tapTarget),
                    ),
                    icon: const Icon(LucideIcons.check, size: 18),
                    label: const Text('Confirm'),
                  ),
                ],
                if (onRestore != null)
                  TextButton.icon(
                    onPressed: onRestore,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(
                        AppSizes.tapTarget,
                        AppSizes.tapTarget,
                      ),
                    ),
                    icon: const Icon(LucideIcons.undo2, size: 18),
                    label: Text(restoreLabel),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _DismissedToggle extends StatelessWidget {
  const _DismissedToggle({
    required this.count,
    required this.open,
    required this.onTap,
  });
  final int count;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      expanded: open,
      label: 'Dismissed, $count. ${open ? 'Hide' : 'Show'}',
      excludeSemantics: true,
      onTap: onTap,
      child: Pressable(
        scale: 0.985,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            Haptics.select();
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.xs,
              AppSpace.l,
              AppSpace.xs,
              AppSpace.s,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: AppSpace.xl),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Dismissed ($count)',
                      style: t.titleMedium?.copyWith(color: c.ink2),
                    ),
                  ),
                  AnimatedRotation(
                    turns: open ? 0.25 : 0,
                    duration: Motion.of(context, Motion.base),
                    curve: Motion.settle,
                    child: Icon(
                      LucideIcons.chevronRight,
                      size: 20,
                      color: c.ink3,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Nothing found yet: say what finds them, no action to take.
class SubscriptionsEmpty extends StatelessWidget {
  const SubscriptionsEmpty({super.key});

  @override
  Widget build(BuildContext context) {
    return const EmptyState(
      icon: LucideIcons.repeat,
      title: 'No subscriptions found',
      message: 'When a merchant charges you on a regular schedule, it shows up here with what it costs a year. Keep adding transactions and check back.',
    );
  }
}

/// Loading placeholder shaped like the hero and a few cards.
class SubscriptionsSkeleton extends StatelessWidget {
  const SubscriptionsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Slab(
          radius: AppRadii.xl,
          padding: EdgeInsets.all(AppSpace.l - 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 120, child: Skeleton(height: 14, radius: 7)),
              SizedBox(height: AppSpace.m),
              SizedBox(width: 200, child: Skeleton(height: 36, radius: 10)),
              SizedBox(height: AppSpace.m),
              Skeleton(height: 10, radius: 5),
            ],
          ),
        ),
        SizedBox(height: AppSpace.l),
        Skeleton(height: 72, radius: AppRadii.lg),
        SizedBox(height: AppSpace.m),
        Skeleton(height: 72, radius: AppRadii.lg),
        SizedBox(height: AppSpace.m),
        Skeleton(height: 72, radius: AppRadii.lg),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/idempotency.dart';
import '../../core/api/net_worth_api.dart';
import '../../core/money.dart';
import '../../core/net_worth.dart';
import '../../core/providers.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'asset_sheet.dart';
import 'breakdown_card.dart';
import 'net_worth_chart.dart';

Widget _fill(Widget child) => SizedBox(width: double.infinity, child: child);

/// "12.5" and "4": one decimal, no trailing zero.
String percentText(double p) {
  final s = p.abs().toStringAsFixed(1);
  return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
}

/// The colour of the trend: green when net worth rose over the range, red
/// when it fell, gold when it did not move or there is nothing to compare.
Color trendTone(BuildContext context, NetWorthChange change) {
  final c = context.colors;
  if (change.since == null || change.amount == 0) return c.amber;
  return change.amount > 0 ? c.income : c.expense;
}

/// What the change says in words: "Up ₹12,300 (4.2%) in 90 days". Direction
/// is a word and an icon, never only a colour.
String changeText(
  NetWorthChange change,
  NetWorthRange range, {
  required bool hidden,
}) {
  if (change.since == null) {
    return 'Your trend starts today. It fills in as days pass.';
  }
  if (change.amount == 0) return 'No change ${range.since}';
  final dir = change.amount > 0 ? 'Up' : 'Down';
  final amount = hidden ? '••••' : formatRupees(change.amount.abs());
  final pct = change.percent == null
      ? ''
      : ' (${percentText(change.percent!)}%)';
  return '$dir $amount$pct ${range.since}';
}

/// One spoken sentence for the chart.
String netWorthSummary(
  NetWorth w,
  NetWorthRange range, {
  required bool hidden,
}) {
  String say(int p) => hidden ? 'hidden' : spokenPaise(p);
  final day = DateFormat('d MMMM');
  final parts = <String>[
    'Net worth ${hidden ? 'amount hidden' : spokenPaise(w.netWorth)}',
    speakBaseSign(changeText(w.change, range, hidden: hidden)),
  ];
  if (w.history.length > 1) {
    final hi = w.history.reduce((a, b) => b.netWorth > a.netWorth ? b : a);
    final lo = w.history.reduce((a, b) => b.netWorth < a.netWorth ? b : a);
    parts.add('Highest ${say(hi.netWorth)} on ${day.format(hi.date)}');
    parts.add('Lowest ${say(lo.netWorth)} on ${day.format(lo.date)}');
  }
  return parts.join('. ');
}

/// Net worth: what you own minus what you owe, as one figure with a trend
/// you can read with a finger, what it is made of, and a place for the
/// things no account tracks (a flat, a car, gold). Reached from Plan.
class NetWorthScreen extends ConsumerStatefulWidget {
  const NetWorthScreen({super.key});

  @override
  ConsumerState<NetWorthScreen> createState() => _NetWorthScreenState();
}

class _NetWorthScreenState extends ConsumerState<NetWorthScreen> {
  void _said(String text, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), action: action));
  }

  Future<void> _editAsset([ManualAsset? asset]) async {
    Haptics.select();
    final result = await showAssetSheet(context, asset: asset);
    if (!mounted) return;
    final removed = result?.removed;
    if (removed != null) {
      // One key for this removal's Undo: pressing it again, or retrying after a lost answer, never adds a second copy.
      final undoKey = newIdempotencyKey();
      // Taken now, not when Undo is pressed: the snack bar outlives this screen, and Undo has to work (or say why
      // not) even after the person has gone elsewhere.
      final container = ProviderScope.containerOf(context);
      final messenger = ScaffoldMessenger.of(context);
      _said(
        'Removed ${removed.name}',
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            messenger.hideCurrentSnackBar();
            _undoRemove(container, messenger, removed, undoKey);
          },
        ),
      );
    } else if (result?.saved != null) {
      _said(
        asset == null
            ? 'Added ${result!.saved!.name}'
            : 'Saved ${result!.saved!.name}',
      );
    }
  }

  /// There is no restore route: Undo adds the asset again with the same details. It goes straight to the API and
  /// then refreshes what is open, so it does not depend on this screen or its providers still being alive.
  static Future<void> _undoRemove(
    ProviderContainer container,
    ScaffoldMessengerState messenger,
    ManualAsset a,
    String key,
  ) async {
    try {
      await container
          .read(netWorthApiProvider)
          .create(
            name: a.name,
            kind: a.kind,
            value: a.value,
            note: a.note,
            idempotencyKey: key,
          );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            e is ApiException
                ? (isOldServer(e)
                      ? "This server can't track assets from the app yet."
                      : e.plainMessage)
                : "Couldn't bring it back. Add it again.",
          ),
        ),
      );
      return;
    }
    Haptics.success();
    // The write reached the server: whatever is showing assets or net worth loads again.
    container.invalidate(manualAssetsProvider);
    container.invalidate(netWorthProvider);
  }

  Future<void> _refresh() async {
    await Future.wait([
      ref.read(netWorthProvider.notifier).refresh(),
      ref.read(manualAssetsProvider.notifier).refresh().catchError((_) {}),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final nw = ref.watch(netWorthProvider);
    final range = ref.watch(netWorthRangeProvider);
    final hidden = ref.watch(balanceHiddenProvider);
    final w = nw.value;
    return DetailScaffold(
      title: 'Net worth',
      actions: [
        if (w != null)
          RoundIconButton(
            tooltip: 'Add an asset',
            icon: LucideIcons.plus,
            onPressed: _editAsset,
          ),
      ],
      onRefresh: _refresh,
      children: [
        if (w != null)
          ..._content(w, range, hidden, reloading: nw.isLoading)
        else if (nw.hasError)
          _errorView(nw.error!)
        else
          const NetWorthSkeleton(),
        const SizedBox(height: AppSpace.l),
      ],
    );
  }

  List<Widget> _content(
    NetWorth w,
    NetWorthRange range,
    bool hidden, {
    required bool reloading,
  }) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    if (w.isEmpty && w.history.every((p) => p.netWorth == 0)) {
      return [
        Entrance(
          child: EmptyState(
            icon: LucideIcons.landmark,
            title: 'No net worth yet',
            message: 'Add an account, a loan or something you own, and what you are worth shows up here with its trend.',
            action: FilledButton(
              onPressed: _editAsset,
              child: const Text('Add an asset'),
            ),
          ),
        ),
      ];
    }
    return [
      Entrance(
        child: SegmentedPills<NetWorthRange>(
          values: NetWorthRange.values,
          labelOf: (r) => r.label,
          selected: range,
          onChanged: ref.read(netWorthRangeProvider.notifier).pick,
        ),
      ),
      const SizedBox(height: AppSpace.m),
      Entrance(
        index: 1,
        child: AnimatedOpacity(
          duration: Motion.of(context, Motion.fast),
          opacity: reloading ? 0.55 : 1,
          child: NetWorthHero(worth: w, range: range, hidden: hidden),
        ),
      ),
      const SizedBox(height: AppSpace.m),
      Entrance(
        index: 2,
        child: BreakdownCard(
          title: 'What you own',
          total: w.assets,
          rows: w.assetRows,
          color: c.income,
          hidden: hidden,
        ),
      ),
      if (w.liabilities > 0) ...[
        const SizedBox(height: AppSpace.m),
        Entrance(
          index: 3,
          child: BreakdownCard(
            title: 'What you owe',
            total: w.liabilities,
            rows: w.liabilityRows,
            color: c.expense,
            hidden: hidden,
          ),
        ),
      ],
      const SizedBox(height: AppSpace.l),
      Entrance(
        index: 4,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.xs, 0, 0, AppSpace.s),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text('Added by you', style: t.titleSmall),
                ),
              ),
              TextButton.icon(
                key: const ValueKey('add-asset'),
                onPressed: _editAsset,
                icon: const Icon(LucideIcons.plus, size: 18),
                label: const Text('Add'),
                style: TextButton.styleFrom(
                  minimumSize: const Size(
                    AppSizes.tapTarget,
                    AppSizes.tapTarget,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      Entrance(
        index: 5,
        child: ManualAssetsSection(
          hidden: hidden,
          onTapAsset: _editAsset,
          onAdd: _editAsset,
        ),
      ),
    ];
  }

  Widget _errorView(Object error) {
    if (isOldServer(error)) {
      return InlineMessage(
        warn: true,
        icon: Icons.system_update_alt_rounded,
        message: "This server can't show net worth in the app yet. Update the server, then pull down to try again.",
        action: TextButton(
          onPressed: () => ref.invalidate(netWorthProvider),
          child: const Text('Try again'),
        ),
      );
    }
    return ErrorState(
      message: error is ApiException
          ? error.plainMessage
          : "Couldn't load your net worth.",
      onRetry: () => ref.invalidate(netWorthProvider),
    );
  }
}

/// The one bold moment: what you are worth as a figure that counts to its
/// value, how it moved over the range, and the trend line under it. The glow
/// follows the direction: green up, red down, gold flat.
class NetWorthHero extends StatefulWidget {
  const NetWorthHero({
    super.key,
    required this.worth,
    required this.range,
    required this.hidden,
  });
  final NetWorth worth;
  final NetWorthRange range;
  final bool hidden;

  @override
  State<NetWorthHero> createState() => _NetWorthHeroState();
}

class _NetWorthHeroState extends State<NetWorthHero> {
  bool _values = false;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final w = widget.worth;
    final hidden = widget.hidden;
    final tone = trendTone(context, w.change);
    final up = w.change.amount > 0;
    final flat = w.change.since == null || w.change.amount == 0;
    final icon = flat
        ? LucideIcons.minus
        : (up ? LucideIcons.trendingUp : LucideIcons.trendingDown);
    final deltaColor = flat ? c.ink2 : (up ? c.income : c.expense);
    final line = changeText(w.change, widget.range, hidden: hidden);
    final points = sampled(w.history);
    final day = DateFormat('d MMM yyyy');
    return Slab(
      tint: tone,
      radius: AppRadii.xl,
      padding: const EdgeInsets.fromLTRB(
        AppSpace.l,
        AppSpace.l,
        AppSpace.l,
        AppSpace.m,
      ),
      child: _fill(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              container: true,
              label:
                  'Net worth ${hidden ? 'amount hidden' : spokenPaise(w.netWorth)}. ${speakBaseSign(line)}',
              child: ExcludeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    HeroFigure(
                      text: hidden ? '••••' : formatRupees(w.netWorth),
                      paise: hidden ? null : w.netWorth,
                      format: formatRupees,
                      style: displayMoney(
                        context,
                        size: 44,
                        color: w.netWorth < 0 ? c.expense : c.ink,
                      ),
                    ),
                    const SizedBox(height: AppSpace.s),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Icon(icon, size: 16, color: deltaColor),
                        ),
                        const SizedBox(width: AppSpace.s),
                        Expanded(
                          child: Text(
                            line,
                            style: t.bodyMedium?.copyWith(
                              color: deltaColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (w.history.isNotEmpty) ...[
              const SizedBox(height: AppSpace.l),
              NetWorthChart(
                points: w.history,
                range: widget.range,
                tone: tone,
                hidden: hidden,
                summary: netWorthSummary(w, widget.range, hidden: hidden),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: const ValueKey('show-values'),
                  onPressed: () {
                    Haptics.select();
                    setState(() => _values = !_values);
                  },
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(
                      AppSizes.tapTarget,
                      AppSizes.tapTarget,
                    ),
                  ),
                  child: Text(_values ? 'Hide values' : 'Show values'),
                ),
              ),
              AnimatedSize(
                duration: Motion.of(context, Motion.base),
                curve: Motion.settle,
                alignment: Alignment.topCenter,
                child: _values
                    ? Column(
                        children: [
                          for (final p in points)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      day.format(p.date),
                                      style: t.bodySmall,
                                    ),
                                  ),
                                  Text(
                                    hidden ? '••••' : formatRupees(p.netWorth),
                                    style: moneyStyle(context, size: 14),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      )
                    : const SizedBox(width: double.infinity),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The manual assets as one list, newest first, or a short invitation when
/// there are none.
class ManualAssetsSection extends ConsumerWidget {
  const ManualAssetsSection({
    super.key,
    required this.hidden,
    required this.onTapAsset,
    required this.onAdd,
  });
  final bool hidden;
  final void Function(ManualAsset) onTapAsset;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final assets = ref.watch(manualAssetsProvider);
    final list = assets.value;
    if (list == null) {
      if (assets.hasError) {
        final old = isOldServer(assets.error!);
        return InlineMessage(
          warn: true,
          message: old
              ? "This server can't track assets from the app yet. Update the server."
              : "Couldn't load your assets.",
          action: TextButton(
            onPressed: () => ref.invalidate(manualAssetsProvider),
            child: const Text('Try again'),
          ),
        );
      }
      return const Skeleton(height: 72, radius: AppRadii.lg);
    }
    if (list.isEmpty) {
      return _fill(
        Slab(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Add what accounts can't track: a flat, a car, gold. It counts toward your net worth.",
                style: t.bodyMedium?.copyWith(color: c.ink2),
              ),
            ],
          ),
        ),
      );
    }
    String money(int p) => hidden ? '••••' : formatRupees(p);
    return Slab(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.m + 2,
        vertical: AppSpace.xs,
      ),
      child: _fill(
        Column(
          children: [
            for (final (i, a) in list.indexed) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  indent: AppSpace.xl + AppSpace.m,
                  color: c.line2,
                ),
              Semantics(
                button: true,
                label:
                    '${a.name}, ${a.kind.label}, ${hidden ? 'amount hidden' : spokenPaise(a.value)}. Opens details',
                excludeSemantics: true,
                onTap: () => onTapAsset(a),
                child: Pressable(
                  scale: 0.985,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onTapAsset(a),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: AppSpace.m),
                      child: Row(
                        children: [
                          RowIcon(assetIcon(a.kind), color: RowColors.graphite),
                          const SizedBox(width: AppSpace.m),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  a.name,
                                  style: t.titleSmall,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  a.note ?? a.kind.label,
                                  style: t.bodySmall,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpace.s),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerEnd,
                              child: Text(
                                money(a.value),
                                style: moneyStyle(context, size: 16),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Placeholder shaped like the screen while the first answer loads.
class NetWorthSkeleton extends StatelessWidget {
  const NetWorthSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Skeleton(height: 44, radius: AppRadii.pill),
      SizedBox(height: AppSpace.m),
      Skeleton(height: 330, radius: AppRadii.xl),
      SizedBox(height: AppSpace.m),
      Skeleton(height: 150, radius: AppRadii.lg),
    ],
  );
}

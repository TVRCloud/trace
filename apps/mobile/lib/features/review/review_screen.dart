import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/realtime/realtime_dispatcher.dart';
import '../../core/review_pending.dart';
import '../../core/api/models.dart';
import '../../core/api/review_models.dart';
import '../../core/home.dart';
import '../../core/providers.dart';
import '../../core/categories.dart';
import '../../core/review.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/sheets.dart';
import '../../shared/error_text.dart';
import '../../shared/skeleton.dart';
import '../../shared/widgets/pills.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/states.dart';
import '../../shared/widgets/time_labels.dart';
import '../../shared/inline_link.dart';
import '../../theme/tokens.dart';
import 'capture_resolve_sheet.dart';
import 'review_widgets.dart';
import 'txn_review_sheet.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({super.key});

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

enum _Section { needsReview, couldntMatch }

/// How long Undo stays up after a confirm or remove. The change is only sent
/// when it closes, so this is the whole window to catch an accidental swipe. With accessible navigation on (TalkBack)
/// there is no window: Undo stays until it is used or dismissed (audit H10).
const reviewUndoWindow = Duration(seconds: 15);

/// How far a row must be dragged (fraction of its width) before release
/// commits. Past half-way, so a scroll that drifts sideways doesn't count.
const reviewSwipeThreshold = 0.5;

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  _Section _section = _Section.needsReview;

  /// Rows resolved from a sheet, hidden until the refreshed inbox arrives. Swipes, the check button and Confirm all
  /// are tracked app-wide by [reviewPendingProvider], so they survive leaving Review.
  final Set<String> _gone = {};

  ReviewPending? _pending;

  @override
  void initState() {
    super.initState();
    // Open reads the inbox again while the cached list stays on screen (no skeleton). Not when nothing has loaded yet:
    // the first build fetches it.
    if (ref.read(reviewInboxProvider.exists)) {
      Future.microtask(() {
        if (mounted) ref.invalidate(reviewInboxProvider);
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _pending = ref.read(reviewPendingProvider.notifier);
  }

  @override
  void dispose() {
    // Leaving Review sends what still waits on an Undo, at once; the notifier owns the sending, so it is not lost.
    final pending = _pending;
    if (pending != null) Future.microtask(pending.flushWaiting);
    super.dispose();
  }

  Future<void> _reload() => ref.read(realtimeDispatcherProvider).afterWrite(const [Resource.transactions]);

  void _say(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Confirms or removes optimistically: the rows leave at once and the
  /// server calls wait until the Undo snackbar closes, so Undo needs no
  /// server undo.
  void _confirm(InboxItem t, {bool swiped = false}) => _commit([t], ReviewAct.confirm, swiped: swiped);

  void _confirmMany(List<InboxItem> items) => _commit(items, ReviewAct.confirm);

  void _remove(InboxItem t, {bool swiped = false}) => _commit([t], ReviewAct.remove, swiped: swiped);

  void _commit(List<InboxItem> items, ReviewAct act, {bool swiped = false}) {
    final pending = ref.read(reviewPendingProvider.notifier);
    // An id already waiting or sending is ignored: a second request would 404 or undo the first.
    final fresh = pending.claim(items, act, swiped: swiped);
    if (fresh.isEmpty) return;
    act == ReviewAct.confirm ? Haptics.success() : Haptics.warn();
    final messenger = ScaffoldMessenger.of(context);
    final accessible = MediaQuery.accessibleNavigationOf(context);
    messenger.hideCurrentSnackBar();
    final verb = act == ReviewAct.confirm ? 'Confirmed' : 'Removed';
    final label = fresh.length == 1
        ? '$verb ${fresh.first.title.isNotEmpty ? fresh.first.title : 'payment'}'
        : '$verb ${fresh.length} payments';
    final bar = messenger.showSnackBar(
      SnackBar(
        // An action normally keeps the snackbar up; this one times out (closing it is what sends the change),
        // except under TalkBack or switch access, where a timed Undo is hard to reach. Leaving Review sends it anyway.
        persist: accessible,
        duration: reviewUndoWindow,
        content: Text(label),
        action: SnackBarAction(label: 'Undo', onPressed: () => Haptics.select()),
      ),
    );
    pending.hold(fresh, act, messenger, bar);
  }

  Future<void> _openTxn(InboxItem t) async {
    final r = await showAppSheet<ReviewSheetResult>(
      context,
      guardDiscard: true,
      builder: (_) => TxnReviewSheet(item: t),
    );
    if (!mounted || r == null) return;
    setState(() => _gone.add(t.id));
    final dispatcher = ref.read(realtimeDispatcherProvider);
    if (r == ReviewSheetResult.voided) {
      // The sheet already deleted it; Undo brings it back (POST /api/transactions/{id}/restore).
      final api = ref.read(reviewApiProvider);
      final messenger = ScaffoldMessenger.of(context);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text('Removed'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () async {
                try {
                  await api.restoreCaptured(t.id);
                  Haptics.select();
                  if (mounted) setState(() => _gone.remove(t.id));
                  unawaited(dispatcher.afterWrite(const [Resource.transactions]));
                } catch (e) {
                  messenger.showSnackBar(
                    SnackBar(content: Text(errorText(e, fallback: "Couldn't undo. Try again."))),
                  );
                }
              },
            ),
          ),
        );
    } else {
      _say(r == ReviewSheetResult.confirmed ? 'Confirmed' : 'Correction saved');
    }
    unawaited(_reload());
  }

  Future<void> _openCapture(InboxCapture c) async {
    final r = await showAppSheet<ResolveSheetResult>(context, builder: (_) => CaptureResolveSheet(capture: c));
    if (!mounted || r == null) return;
    if (r != ResolveSheetResult.moved) setState(() => _gone.add(c.id));
    _say(switch (r) {
      ResolveSheetResult.created => 'Added as a transaction',
      ResolveSheetResult.discarded => 'Discarded',
      ResolveSheetResult.moved => 'This message is already matched to another transfer. Showing the latest.',
    });
    unawaited(_reload());
  }

  /// Long-press: the same actions as swipe and tap.
  Future<void> _menu(InboxItem t) async {
    Haptics.select();
    final action = await showAppSheet<String>(
      context,
      detents: false,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.gutter),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GroupedSection(
                  children: [
                    ListRow(
                      leading: const RowIcon(LucideIcons.check, color: RowColors.green),
                      title: 'Confirm',
                      onTap: () => Navigator.of(ctx).pop('confirm'),
                    ),
                    ListRow(
                      leading: const RowIcon(LucideIcons.pencil, color: RowColors.blue),
                      title: 'Check and fix',
                      onTap: () => Navigator.of(ctx).pop('open'),
                    ),
                    ListRow(
                      leading: const RowIcon(LucideIcons.ban, color: RowColors.red),
                      title: 'Not a transaction',
                      onTap: () => Navigator.of(ctx).pop('remove'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'confirm') _confirm(t);
    if (action == 'remove') _remove(t);
    if (action == 'open') await _openTxn(t);
  }

  @override
  Widget build(BuildContext context) {
    final inbox = ref.watch(reviewInboxProvider);
    final tracked = ref.watch(reviewPendingProvider);
    ref.listen(reviewInboxProvider, (_, next) {
      if (next is AsyncData<Inbox> && !next.isLoading) {
        // Forget a hidden row only once the server stops listing it. A reply
        // that still has it (read before the confirm landed) must not bring
        // it back.
        final listed = {...next.value.needsReview.map((t) => t.id), ...next.value.couldntMatch.map((c) => c.id)};
        _gone.removeWhere((id) => !listed.contains(id));
        ref.read(reviewPendingProvider.notifier).prune(listed);
        // The full inbox is fresher than home's counts: keep badges in step, less rows still waiting to be sent.
        final hidden = ref.read(reviewPendingProvider).keys.where(listed.contains).length;
        ref.read(homeProvider.notifier).setReviewCount((next.value.counts.total - hidden).clamp(0, 1 << 30));
      }
    });

    return DetailScaffold(
      title: 'Review',
      onRefresh: () async {
        await _reload();
        await ref.read(reviewInboxProvider.future).then((_) {}, onError: (_) {});
      },
      // While a refresh runs the previous list stays on screen (the provider
      // keeps its last value); skeletons are only for the very first load.
      children: switch (inbox) {
        _ when inbox.hasValue => _buildList(context, inbox.requireValue, tracked),
        AsyncError(:final error) => [ErrorState(error: error, subject: 'items to review', onRetry: () => unawaited(_reload()))],
        _ => [
          // The same pieces as the loaded list: the switch, the first day's header, tiles with their source line.
          SegmentedPills<_Section>(
            key: const Key('reviewSwitch'),
            values: _Section.values,
            selected: _section,
            labelOf: (s) => s == _Section.needsReview ? 'Needs review' : "Couldn't match",
            onChanged: (s) => setState(() => _section = s),
          ),
          const SkeletonRegion(
            label: 'Loading items to review',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [SkeletonDayHeader(), ReviewTileSkeleton(count: 3)],
            ),
          ),
        ],
      },
    );
  }

  /// Needs-review rows still on screen (swiped rows are gone at once; rows
  /// confirmed with the check collapse while their Undo is open).
  List<InboxItem> _visibleNeeds(Inbox inbox, Map<String, ReviewPendingEntry> tracked) => inbox.needsReview.where((t) {
    if (_gone.contains(t.id)) return false;
    final e = tracked[t.id];
    // Waiting rows collapse (or leave at once when swiped); once sending or sent they are simply not in the list.
    return e == null || (e.phase == ReviewPhase.waiting && !e.swiped);
  }).toList();

  List<Widget> _buildList(BuildContext context, Inbox inbox, Map<String, ReviewPendingEntry> tracked) {
    final needs = _visibleNeeds(inbox, tracked);
    bool waiting(String id) => tracked.containsKey(id);
    final open = needs.where((t) => !waiting(t.id)).length;
    final queued = inbox.couldntMatch.where((c) => !_gone.contains(c.id)).toList();
    final t = Theme.of(context).textTheme;
    final accountNames = {for (final a in ref.watch(accountsProvider).value ?? const <Account>[]) a.id: a.name};
    final categories = ref.watch(categoriesProvider).value ?? const <Category>[];

    return [
      SegmentedPills<_Section>(
        key: const Key('reviewSwitch'),
        values: _Section.values,
        selected: _section,
        labelOf: (s) => s == _Section.needsReview ? 'Needs review' : "Couldn't match",
        countOf: (s) => s == _Section.needsReview ? open : queued.length,
        onChanged: (s) => setState(() => _section = s),
      ),
      if (_section == _Section.needsReview) ...[
        if (needs.isEmpty)
          const EmptyState(
            icon: LucideIcons.checkCheck,
            title: 'All caught up',
            message: 'New captures that need a look show up here.',
          )
        else
          for (final (n, d) in groupByDay(needs, (x) => x.occurredAt).indexed) ...[
            // "Confirm all" sits on the first day's header, like an iOS
            // section action, only when there is more than one row.
            DayHeader(
              d.label,
              action: n == 0 && open >= 2
                  ? TextButton(
                      onPressed: () => _confirmMany(needs.where((t) => !waiting(t.id)).toList()),
                      // The last letter sits on the column the day totals end on.
                      style: inlineLinkStyle(context, edge: DayHeader.actionEdge(context), color: context.colors.link),
                      child: const Text('Confirm all'),
                    )
                  : null,
            ),
            for (final txn in d.items)
              _Collapsible(
                key: ValueKey('row-${txn.id}'),
                collapsed: waiting(txn.id),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.rowGap),
                  child: Column(
                    children: [
                      Semantics(
                        customSemanticsActions: {
                          const CustomSemanticsAction(label: 'Confirm'): () => _confirm(txn),
                          const CustomSemanticsAction(label: 'Not a transaction'): () => _remove(txn),
                        },
                        child: Entrance(
                          key: ValueKey('in-${txn.id}'),
                          index: needs.indexOf(txn),
                          child: _SwipeToConfirm(
                            id: txn.id,
                            onConfirm: () => _confirm(txn, swiped: true),
                            onRemove: () => _remove(txn, swiped: true),
                            child: ReviewTxnTile(
                              item: txn,
                              accountName: accountNames[txn.accountId],
                              categoryName: categoryNameOf(categories, txn.categoryId),
                              onTap: () => _openTxn(txn),
                              onLongPress: () => _menu(txn),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.xs, AppSpace.gutter, 0),
              child: Text(
                'Swipe right to confirm, left if it is not a payment, or tap to check and fix.',
                style: t.bodySmall,
              ),
            ),
          ],
      ] else ...[
        if (queued.isEmpty)
          const EmptyState(
            icon: LucideIcons.inbox,
            title: 'Nothing waiting',
            message: "Messages that couldn't be matched to an account show up here.",
          )
        else
          for (final d in groupByDay(queued, (x) => x.receivedAt)) ...[
            DayHeader(d.label),
            for (final cap in d.items)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.rowGap),
                child: Entrance(
                  key: ValueKey('in-${cap.id}'),
                  index: queued.indexOf(cap),
                  child: CaptureTile(capture: cap, onTap: () => _openCapture(cap)),
                ),
              ),
          ],
      ],
    ];
  }
}

/// Collapses to nothing (height and opacity together) when [collapsed], and
/// springs back if it flips again: interruptible, so Undo reverses mid-way.
class _Collapsible extends StatelessWidget {
  const _Collapsible({super.key, required this.collapsed, required this.child});
  final bool collapsed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: collapsed ? 0 : 1),
      duration: Motion.of(context, Motion.base),
      curve: Motion.settle,
      // Clip only while the row is shrinking; at rest a swiped tile must be
      // free to slide past the row's edges, not be cut square by the clip.
      builder: (_, v, child) => ClipRect(
        clipBehavior: v >= 1 ? Clip.none : Clip.hardEdge,
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: v,
          child: Opacity(opacity: v, child: child),
        ),
      ),
      child: IgnorePointer(ignoring: collapsed, child: child),
    );
  }
}

/// Swipe right to confirm. The row tracks the finger 1:1, the check grows
/// with the drag, and one haptic marks the commit point (none on the way
/// back). Releasing past it confirms at once; Undo lives in the snackbar.
class _SwipeToConfirm extends StatefulWidget {
  const _SwipeToConfirm({required this.id, required this.onConfirm, required this.onRemove, required this.child});
  final String id;
  final VoidCallback onConfirm;
  final VoidCallback onRemove;
  final Widget child;

  @override
  State<_SwipeToConfirm> createState() => _SwipeToConfirmState();
}

class _SwipeToConfirmState extends State<_SwipeToConfirm> {
  double _progress = 0;
  bool _reached = false;
  DismissDirection _dir = DismissDirection.startToEnd;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    // Dark theme's colours are light; draw dark ink on them there.
    final ink = context.brightness == Brightness.light ? AppFixed.white : AppFixed.nearBlack;
    final grow = (_progress / reviewSwipeThreshold).clamp(0.0, 1.0);

    Widget field({
      required Color color,
      required IconData icon,
      required IconData done,
      required String label,
      required bool start,
    }) {
      final iconW = AnimatedScale(
        scale: 0.6 + 0.4 * grow + (_reached ? 0.15 : 0),
        duration: Motion.of(context, Motion.fast),
        curve: Motion.settle,
        child: Icon(_reached ? done : icon, color: ink),
      );
      final text = Opacity(
        opacity: grow,
        child: Text(label, style: t.titleSmall?.copyWith(color: ink)),
      );
      return Container(
        alignment: start ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.l),
        decoration: BoxDecoration(
          color: Color.lerp(color.withValues(alpha: 0.35), color, grow),
          borderRadius: BorderRadius.circular(AppRadii.row),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: start
              ? [iconW, const SizedBox(width: AppSpace.s), text]
              : [text, const SizedBox(width: AppSpace.s), iconW],
        ),
      );
    }

    // The revealed field is drawn here, as a whole rounded rectangle under
    // the tile. Dismissible's own background is clipped to the strip the tile
    // has uncovered, which cut the field square against the tile's rounded
    // corner.
    final right = _dir == DismissDirection.startToEnd;
    return Stack(
      children: [
        if (_progress > 0)
          Positioned.fill(
            child: right
                ? field(
                    color: c.income,
                    icon: LucideIcons.check,
                    done: LucideIcons.circleCheck,
                    label: 'Confirm',
                    start: true,
                  )
                : field(
                    color: c.expense,
                    icon: LucideIcons.ban,
                    done: LucideIcons.ban,
                    label: 'Not mine',
                    start: false,
                  ),
          ),
        Dismissible(
          key: ValueKey('txn-${widget.id}'),
          dismissThresholds: const {
            DismissDirection.startToEnd: reviewSwipeThreshold,
            DismissDirection.endToStart: reviewSwipeThreshold,
          },
          onUpdate: (d) {
            if (d.reached && !_reached) Haptics.threshold();
            setState(() {
              _progress = d.progress;
              _reached = d.reached;
              if (d.direction != DismissDirection.none) _dir = d.direction;
            });
          },
          onDismissed: (d) => d == DismissDirection.startToEnd ? widget.onConfirm() : widget.onRemove(),
          child: widget.child,
        ),
      ],
    );
  }
}

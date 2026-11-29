import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_error.dart';
import '../../core/api/idempotency.dart';
import '../../core/api/models.dart';
import '../../core/home.dart';
import '../../core/category_style.dart';
import '../../core/providers.dart';
import '../../core/refunds.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'capture_resolve_sheet.dart';
import 'refund_widgets.dart';
import 'review_widgets.dart';
import 'txn_review_sheet.dart';

class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({super.key});

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

enum _Section { needsReview, couldntMatch }

enum _Act { confirm, remove }

/// How long Undo stays up after a confirm or remove. The change is only sent
/// when it closes, so this is the whole window to catch an accidental swipe.
const reviewUndoWindow = Duration(seconds: 8);

/// How far a row must be dragged (fraction of its width) before release
/// commits. Past half-way, so a scroll that drifts sideways doesn't count.
const reviewSwipeThreshold = 0.5;

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  _Section _section = _Section.needsReview;

  /// Rows swiped away, hidden until the refreshed inbox arrives.
  final Set<String> _gone = {};
  final Map<String, String> _confirmKeys = {};

  /// Confirmed rows whose server call waits on the Undo snackbar. Kept
  /// apart from [_gone] so an inbox refresh meanwhile doesn't bring them back.
  final Set<String> _pending = {};

  /// Rows removed by a swipe: a dismissed Dismissible must leave the tree at
  /// once, so these skip the collapse animation the check button uses.
  final Set<String> _swiped = {};

  /// For the Yes and No under a refund row. Holds the container, so an Undo
  /// from the snackbar still works after this screen is left.
  late final RefundActions _refunds = RefundActions(ProviderScope.containerOf(context, listen: false));

  void _reload() {
    ref.invalidate(reviewInboxProvider);
    ref.read(homeProvider.notifier).refresh();
  }

  void _say(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Confirms or removes optimistically: the rows leave at once and the
  /// server calls wait until the Undo snackbar closes, so Undo needs no
  /// server undo.
  void _confirm(ReviewTransaction t, {bool swiped = false}) => _commit([t], _Act.confirm, swiped: swiped);

  void _confirmMany(List<ReviewTransaction> items) => _commit(items, _Act.confirm);

  void _remove(ReviewTransaction t, {bool swiped = false}) => _commit([t], _Act.remove, swiped: swiped);

  void _commit(List<ReviewTransaction> items, _Act act, {bool swiped = false}) {
    final fresh = items.where((t) => !_pending.contains(t.id)).toList();
    if (fresh.isEmpty) return;
    act == _Act.confirm ? Haptics.success() : Haptics.warn();
    setState(() {
      _pending.addAll(fresh.map((t) => t.id));
      if (swiped) _swiped.addAll(fresh.map((t) => t.id));
    });
    final api = ref.read(reviewApiProvider);
    final keys = {for (final t in fresh) t.id: _confirmKeys.putIfAbsent('${act.name}:${t.id}', newIdempotencyKey)};
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    final verb = act == _Act.confirm ? 'Confirmed' : 'Removed';
    final label = fresh.length == 1
        ? '$verb ${fresh.first.description.isNotEmpty ? fresh.first.description : 'payment'}'
        : '$verb ${fresh.length} payments';
    messenger
        .showSnackBar(
          SnackBar(
            // An action normally keeps the snackbar up; this one must time
            // out, because closing it is what sends the change.
            persist: false,
            duration: reviewUndoWindow,
            content: Text(label),
            action: SnackBarAction(label: 'Undo', onPressed: () {}),
          ),
        )
        .closed
        .then((reason) async {
          if (reason == SnackBarClosedReason.action) {
            Haptics.select();
            if (mounted) {
              setState(() {
                _pending.removeAll(fresh.map((t) => t.id));
                _swiped.removeAll(fresh.map((t) => t.id));
              });
            }
            return;
          }
          var failed = 0;
          Object? lastError;
          for (final t in fresh) {
            try {
              if (act == _Act.confirm) {
                await api.confirm(t.id, idempotencyKey: keys[t.id]);
              } else {
                await api.correct(t.id, changes: const {}, reason: 'not_a_transaction', idempotencyKey: keys[t.id]);
              }
              if (mounted) {
                _gone.add(t.id);
                _pending.remove(t.id);
                _swiped.remove(t.id);
              }
            } catch (e) {
              failed++;
              lastError = e;
              // Put the row back so nothing is silently lost.
              if (mounted) {
                setState(() {
                  _pending.remove(t.id);
                  _swiped.remove(t.id);
                });
              }
            }
          }
          if (!mounted) return;
          _reload();
          if (failed > 0) {
            _say(lastError is ApiException ? lastError.userMessage : "Couldn't ${act.name} $failed. Try again.");
          }
        });
  }

  /// What a Yes or No under a row did. A yes can be undone (that is a "not a
  /// refund" on the server, which unlinks it again).
  void _refundSettled(ReviewTransaction t, RefundOutcome outcome) {
    final original = t.refundSuggestion;
    if (!mounted) return;
    if (outcome == RefundOutcome.rejected || original == null) {
      _say('Got it. This counts as income.');
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Counted against ${categoryLabel(original.category)}, not as income'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              try {
                await _refunds.reject(t.id);
                Haptics.select();
              } catch (e) {
                messenger.showSnackBar(SnackBar(content: Text(refundErrorMessage(e))));
              }
            },
          ),
        ),
      );
  }

  Future<void> _openTxn(ReviewTransaction t) async {
    final r = await showAppSheet<ReviewSheetResult>(
      context,
      guardDiscard: true,
      builder: (_) => TxnReviewSheet(txn: t),
    );
    if (!mounted || r == null) return;
    setState(() => _gone.add(t.id));
    _say(switch (r) {
      ReviewSheetResult.confirmed => 'Confirmed',
      ReviewSheetResult.corrected => 'Correction saved',
      ReviewSheetResult.voided => 'Removed',
    });
    _reload();
  }

  Future<void> _openCapture(Capture c) async {
    final r = await showAppSheet<ResolveSheetResult>(context, builder: (_) => CaptureResolveSheet(capture: c));
    if (!mounted || r == null) return;
    setState(() => _gone.add(c.id));
    _say(switch (r) {
      ResolveSheetResult.created => 'Added as a transaction',
      ResolveSheetResult.linked => 'Linked to the existing payment',
      ResolveSheetResult.keptMine => 'Kept your values',
      ResolveSheetResult.usedSms => 'Updated from SMS',
      ResolveSheetResult.discarded => 'Discarded',
    });
    _reload();
  }

  /// Long-press: peek at the original message, then the same actions as
  /// swipe and tap, plus remove.
  Future<void> _menu(ReviewTransaction t) async {
    Haptics.select();
    final original = t.sourceCapture?.text;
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
                if (original != null && original.trim().isNotEmpty) ...[
                  RawTextBlock(text: original, label: 'Original message', mask: true),
                  const SizedBox(height: AppSpace.m),
                ],
                GroupedSection(
                  children: [
                    ListRow(
                      leading: const RowIcon(Icons.check_rounded, color: RowColors.green),
                      title: 'Confirm',
                      onTap: () => Navigator.of(ctx).pop('confirm'),
                    ),
                    ListRow(
                      leading: const RowIcon(Icons.edit_rounded, color: RowColors.blue),
                      title: 'Check and fix',
                      onTap: () => Navigator.of(ctx).pop('open'),
                    ),
                    ListRow(
                      leading: const RowIcon(Icons.block_rounded, color: RowColors.red),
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
    ref.listen(reviewInboxProvider, (_, next) {
      if (next is AsyncData<ReviewInbox>) {
        // Forget a hidden row only once the server stops listing it. A reply
        // that still has it (read before the confirm landed) must not bring
        // it back.
        final listed = {...next.value.needsReview.map((t) => t.id), ...next.value.couldntMatch.map((c) => c.id)};
        _gone.removeWhere((id) => !listed.contains(id));
        // The full inbox is fresher than home's counts: keep badges in step.
        ref.read(homeProvider.notifier).setCounts(next.value.counts);
      }
    });

    return DetailScaffold(
      title: 'Review',
      onRefresh: () async {
        _reload();
        await ref.read(reviewInboxProvider.future).then((_) {}, onError: (_) {});
      },
      // While a refresh runs the previous list stays on screen (the provider
      // keeps its last value); skeletons are only for the very first load.
      children: switch (inbox) {
        _ when inbox.hasValue => _buildList(context, inbox.requireValue),
        AsyncError(:final error) => [
          ErrorState(
            message: error is ApiException ? error.userMessage : "Couldn't load items to review.",
            onRetry: _reload,
          ),
        ],
        _ => [
          const Skeleton(height: 44, radius: AppRadii.pill),
          const Padding(
            padding: EdgeInsets.only(top: AppSpace.m),
            child: SkeletonRows(count: 3, standalone: true),
          ),
        ],
      },
    );
  }

  /// Needs-review rows still on screen (swiped rows are gone at once; rows
  /// confirmed with the check collapse while their Undo is open).
  List<ReviewTransaction> _visibleNeeds(ReviewInbox inbox) =>
      inbox.needsReview.where((t) => !_gone.contains(t.id) && !_swiped.contains(t.id)).toList();

  List<Widget> _buildList(BuildContext context, ReviewInbox inbox) {
    final needs = _visibleNeeds(inbox);
    final open = needs.where((t) => !_pending.contains(t.id)).length;
    final queued = inbox.couldntMatch.where((c) => !_gone.contains(c.id)).toList();
    final t = Theme.of(context).textTheme;

    return [
      SegmentedPills<_Section>(
        values: _Section.values,
        selected: _section,
        labelOf: (s) => s == _Section.needsReview ? 'Needs review' : "Couldn't match",
        countOf: (s) => s == _Section.needsReview ? open : queued.length,
        onChanged: (s) => setState(() => _section = s),
      ),
      if (inbox.counts.waitingForSms > 0)
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.m),
          child: InlineMessage(
            icon: Icons.hourglass_top,
            message:
                '${inbox.counts.waitingForSms} app notification${inbox.counts.waitingForSms == 1 ? ' is' : 's are'} '
                'waiting for the matching SMS. They appear here if none arrives.',
          ),
        ),
      if (_section == _Section.needsReview) ...[
        _MoreRefunds(shownHere: needs.where((n) => n.refundSuggestion != null).length),
        if (needs.isEmpty)
          const EmptyState(icon: Icons.done_all_rounded, title: 'All caught up', message: 'New captures that need a look show up here.')
        else
          for (final (n, d) in groupByDay(needs, (x) => x.date).indexed) ...[
            // "Confirm all" sits on the first day's header, like an iOS
            // section action, only when there is more than one row.
            DayHeader(
              d.label,
              action: n == 0 && open >= 2
                  ? TextButton(
                      onPressed: () => _confirmMany(needs.where((t) => !_pending.contains(t.id)).toList()),
                      style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: AppSpace.s)),
                      child: Text('Confirm all', style: Theme.of(context).textTheme.labelMedium?.copyWith(color: context.colors.link, fontSize: 15)),
                    )
                  : null,
            ),
            for (final txn in d.items)
              _Collapsible(
                key: ValueKey('row-${txn.id}'),
                collapsed: _pending.contains(txn.id),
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
                            child: ReviewTxnTile(txn: txn, onTap: () => _openTxn(txn), onLongPress: () => _menu(txn)),
                          ),
                        ),
                      ),
                      if (txn.type == 'income' && txn.refundSuggestion != null)
                        RefundHint(
                          key: ValueKey('refund-${txn.id}'),
                          creditId: txn.id,
                          creditAmount: txn.amount,
                          original: txn.refundSuggestion!,
                          actions: _refunds,
                          onSettled: (o) => _refundSettled(txn, o),
                        ),
                    ],
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.xs, AppSpace.gutter, 0),
              child: Text('Swipe right to confirm, left if it is not a payment, or tap to check and fix.', style: t.bodySmall),
            ),
          ],
      ] else ...[
        if (queued.isEmpty)
          const EmptyState(
            icon: Icons.inbox_outlined,
            title: 'Nothing waiting',
            message: "Messages the server couldn't place show up here.",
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

/// A way into the Refunds list when more credits look like refunds than the
/// inbox shows (ones already confirmed as payments). Shows nothing, and costs
/// nothing, when the server is old or there are none.
class _MoreRefunds extends ConsumerWidget {
  const _MoreRefunds({required this.shownHere});
  final int shownHere;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(refundSuggestionsProvider).value?.length ?? 0;
    final more = count - shownHere;
    if (more <= 0) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final label = more == 1 ? 'One more credit may be a refund' : '$more more credits may be refunds';
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.m),
      child: Slab(
        tint: c.income,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.m),
        semanticLabel: '$label. Open refunds.',
        onTap: () => context.push('/review/refunds'),
        child: Row(
          children: [
            Icon(Icons.undo_rounded, size: 20, color: c.income),
            const SizedBox(width: AppSpace.m),
            Expanded(child: Text(label, style: t.titleSmall)),
            Icon(Icons.chevron_right_rounded, color: c.ink2),
          ],
        ),
      ),
    );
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

    Widget field({required Color color, required IconData icon, required IconData done, required String label, required bool start}) {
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
          children: start ? [iconW, const SizedBox(width: AppSpace.s), text] : [text, const SizedBox(width: AppSpace.s), iconW],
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
                ? field(color: c.income, icon: Icons.check_rounded, done: Icons.check_circle_rounded, label: 'Confirm', start: true)
                : field(color: c.expense, icon: Icons.block_rounded, done: Icons.block_rounded, label: 'Not mine', start: false),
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

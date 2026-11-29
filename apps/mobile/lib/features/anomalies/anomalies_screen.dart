import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/anomalies.dart';
import '../../core/api/anomalies_api.dart';
import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/category_style.dart';
import '../../core/providers.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import '../activity/ledger_detail_sheet.dart';
import 'anomaly_copy.dart';
import 'anomaly_settings_sheet.dart';

final _day = DateFormat('d MMM');
final _time = DateFormat.jm();

String _when(DateTime d) {
  final now = DateTime.now();
  final days = DateTime(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime(d.year, d.month, d.day)).inDays;
  if (days == 0) return 'Today, ${_time.format(d)}';
  if (days == 1) return 'Yesterday';
  return _day.format(d);
}

/// Unusual-spending alerts: a large spend, a possible double charge, a category far above its usual month. Open ones
/// come first with the three answers; answered ones sit flat underneath. Reached from the Plan tab and Settings.
class AnomaliesScreen extends ConsumerStatefulWidget {
  const AnomaliesScreen({super.key});

  @override
  ConsumerState<AnomaliesScreen> createState() => _AnomaliesScreenState();
}

class _AnomaliesScreenState extends ConsumerState<AnomaliesScreen> {
  bool _loadingMore = false;

  void _said(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _answer(Anomaly a, AnomalyAnswer answer) async {
    final notifier = ref.read(anomaliesProvider.notifier);
    Haptics.select();
    try {
      final out = await notifier.answer(a, answer);
      Haptics.success();
      // A category jump has no payment, so there is nothing to tag and nothing to say.
      if (answer == AnomalyAnswer.report &&
          out.tagged == false &&
          a.transactionId != null) {
        _said("Reported. This payment can't be tagged.");
      }
    } on AnomalyBusyException {
      _said(AnomalyBusyException.message);
    } on ApiException catch (e) {
      Haptics.warn();
      _said(e.plainMessage);
    } catch (_) {
      Haptics.warn();
      _said("Couldn't save that answer.");
    }
  }

  Future<void> _open(Anomaly a) async {
    if (a.transactionId == null) return;
    Haptics.select();
    try {
      final txn = await findAnomalyTransaction(
        () => ref.read(transactionFetcherProvider),
        a,
        isCurrent: () => mounted,
      );
      if (!mounted) return;
      if (txn == null) {
        _said(
          "Couldn't find that payment in the last $anomalyLookupDays days.",
        );
        return;
      }
      await showLedgerDetail(context, txn);
    } on ApiException catch (e) {
      _said(e.plainMessage);
    } catch (_) {
      _said("Couldn't open that payment.");
    }
  }

  Future<void> _more() async {
    setState(() => _loadingMore = true);
    try {
      await ref.read(anomaliesProvider.notifier).loadMore();
    } on ApiException catch (e) {
      _said(e.plainMessage);
    } catch (_) {
      _said("Couldn't load earlier alerts.");
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(anomaliesProvider);
    final off = ref.watch(anomalySettingsProvider).value?.enabled == false;
    return DetailScaffold(
      showAlertsBell: false,
      title: 'Unusual spending',
      actions: [
        RoundIconButton(
          tooltip: 'Alert settings',
          icon: LucideIcons.slidersHorizontal,
          onPressed: () => showAnomalySettingsSheet(context),
        ),
      ],
      onRefresh: () async {
        ref.invalidate(anomalySettingsProvider);
        try {
          await ref.read(anomaliesProvider.notifier).refresh();
        } on ApiException catch (e) {
          _said(e.plainMessage);
        } catch (_) {
          _said("Couldn't refresh your alerts.");
        }
      },
      children: [
        if (off) ...[
          InlineMessage(
            warn: true,
            icon: LucideIcons.bellOff,
            message:
                "Alerts are off, so new unusual spending won't be flagged.",
            action: TextButton(
              onPressed: () => showAnomalySettingsSheet(context),
              child: const Text('Turn on'),
            ),
          ),
          const SizedBox(height: AppSpace.m),
        ],
        // The list on screen wins over a reload in progress, so nothing flashes to skeletons under a thumb.
        ...switch (async.value) {
          final v? when v.items.isEmpty => const [_Empty()],
          final v? => _list(v),
          null when async.hasError => [_errorView(async.error!)],
          null => const [SkeletonRows(count: 3, standalone: true)],
        },
        const SizedBox(height: AppSpace.l),
      ],
    );
  }

  List<Widget> _list(AnomalyPage page) {
    final t = Theme.of(context).textTheme;
    final open = [
      for (final a in page.items)
        if (a.isOpen) a,
    ];
    final done = [
      for (final a in page.items)
        if (!a.isOpen) a,
    ];
    var i = 0;
    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.xs,
        AppSpace.s,
        0,
        AppSpace.s,
      ),
      child: Semantics(header: true, child: Text(text, style: t.titleSmall)),
    );
    Widget tile(Anomaly a) => staggered(
      ++i,
      Padding(
        key: ValueKey('anomaly-${a.id}'),
        padding: const EdgeInsets.only(bottom: AppSpace.s),
        child: AnomalyTile(
          anomaly: a,
          onAnswer: (x) => _answer(a, x),
          onOpen: a.transactionId == null ? null : () => _open(a),
        ),
      ),
    );
    return [
      staggered(0, _Summary(open: page.openCount)),
      const SizedBox(height: AppSpace.m),
      if (open.isNotEmpty) ...[
        header('To check'),
        for (final a in open) tile(a),
      ],
      if (done.isNotEmpty) ...[
        header('Answered'),
        for (final a in done) tile(a),
      ],
      if (page.hasMore)
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.s),
          child: Center(
            child: TextButton(
              onPressed: _loadingMore ? null : _more,
              child: Text(_loadingMore ? 'Loading' : 'Show earlier'),
            ),
          ),
        ),
    ];
  }

  Widget _errorView(Object error) {
    if (isOldServer(error)) {
      return InlineMessage(
        warn: true,
        icon: Icons.system_update_alt_rounded,
        message: "This server can't send unusual spending alerts to the app yet. Update the server, then pull down to try again.",
        action: TextButton(
          onPressed: () => ref.invalidate(anomaliesProvider),
          child: const Text('Try again'),
        ),
      );
    }
    return ErrorState(
      message: error is ApiException
          ? error.plainMessage
          : "Couldn't load your alerts.",
      onRetry: () => ref.invalidate(anomaliesProvider),
    );
  }
}

/// The one figure at the top: how many alerts wait, counting up.
class _Summary extends StatelessWidget {
  const _Summary({required this.open});
  final int open;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    if (open == 0) {
      return Row(
        children: [
          Icon(LucideIcons.circleCheck, size: 20, color: c.ink2),
          const SizedBox(width: AppSpace.s),
          Expanded(child: Text('Nothing to check', style: t.titleMedium)),
        ],
      );
    }
    return Semantics(
      label: '$open to check',
      excludeSemantics: true,
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: AppSpace.s,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(end: open.toDouble()),
            duration: Motion.of(context, Motion.slow),
            curve: Motion.settle,
            builder: (_, v, _) =>
                Text('${v.round()}', style: displayMoney(context, size: 40)),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text('to check', style: t.bodyMedium),
          ),
        ],
      ),
    );
  }
}

/// One alert. Open: a slab with a glow in the kind's colour and the three answers. Answered: flat, with what was said
/// and the other answers, since the last one wins.
class AnomalyTile extends ConsumerWidget {
  const AnomalyTile({
    super.key,
    required this.anomaly,
    required this.onAnswer,
    this.onOpen,
  });
  final Anomaly anomaly;
  final void Function(AnomalyAnswer) onAnswer;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = anomaly;
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final hidden = ref.watch(balanceHiddenProvider);
    final s = anomalyStyle(a.kind);
    final open = a.isOpen;
    final title = anomalyTitle(a, hidden: hidden);
    final detail = anomalyDetail(a, hidden: hidden);
    final cat = categoryLabel(a.category);
    final answers = [
      for (final x in AnomalyAnswer.values)
        if (x.status != a.status) x,
    ];

    final icon = Container(
      width: AppSizes.tile,
      height: AppSizes.tile,
      decoration: BoxDecoration(
        color: s.color.withValues(alpha: open ? 0.2 : 0.12),
        borderRadius: BorderRadius.circular(AppRadii.sm),
      ),
      child: Icon(s.icon, size: 20, color: open ? s.color : c.ink2),
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: t.titleSmall?.copyWith(
            fontWeight: open ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          detail,
          style: t.bodySmall?.copyWith(color: open ? c.ink2 : c.ink3),
        ),
        const SizedBox(height: AppSpace.xs),
        Text(
          '$cat  ${_when(a.createdAt)}',
          style: t.bodySmall?.copyWith(fontSize: 12, color: c.ink3),
        ),
        if (!open) ...[
          const SizedBox(height: AppSpace.s),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: StatusPill(
              icon: switch (a.status) {
                AnomalyStatus.confirmedMine => LucideIcons.check,
                AnomalyStatus.reported => LucideIcons.flag,
                _ => LucideIcons.x,
              },
              label: statusLabel(a.status),
              tone: a.status == AnomalyStatus.reported
                  ? PillTone.warn
                  : PillTone.neutral,
            ),
          ),
        ],
      ],
    );
    final actionRow = Wrap(
      spacing: AppSpace.s,
      runSpacing: AppSpace.s,
      children: [
        for (final x in answers)
          _AnswerChip(
            key: ValueKey('answer-${a.id}-${x.wire}'),
            label: answerLabel(x),
            strong: open && x == AnomalyAnswer.thisWasMe,
            onTap: () => onAnswer(x),
          ),
      ],
    );
    final top = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        icon,
        const SizedBox(width: AppSpace.m),
        Expanded(child: text),
        if (onOpen != null)
          Padding(
            padding: const EdgeInsets.only(left: AppSpace.xs, top: AppSpace.s),
            child: Icon(LucideIcons.chevronRight, size: 18, color: c.ink3),
          ),
      ],
    );
    final row = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        top,
        const SizedBox(height: AppSpace.m),
        actionRow,
      ],
    );
    final body = open
        ? Slab(tint: s.color, onTap: onOpen, haptic: false, child: row)
        : Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.gutter,
              vertical: AppSpace.m,
            ),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onOpen,
              child: row,
            ),
          );
    return Semantics(
      container: true,
      button: onOpen != null,
      onTap: onOpen,
      label:
          '$title. $detail $cat. ${open ? 'To check' : statusLabel(a.status)}.',
      customSemanticsActions: {
        const CustomSemanticsAction(label: 'Open the payment'): ?onOpen,
        for (final x in answers)
          CustomSemanticsAction(label: answerLabel(x)): () => onAnswer(x),
      },
      child: ExcludeSemantics(child: body),
    );
  }
}

/// One answer as a pill. 44 high; wraps to the next line at big text.
class _AnswerChip extends StatelessWidget {
  const _AnswerChip({
    super.key,
    required this.label,
    required this.strong,
    required this.onTap,
  });
  final String label;
  final bool strong;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final fg = strong ? c.onPrimary : c.ink;
    return Pressable(
      scale: 0.94,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(
            minHeight: AppSizes.tapTarget,
            minWidth: AppSizes.tapTarget,
          ),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.m),
          decoration: BoxDecoration(
            color: strong ? c.primary : c.card2,
            borderRadius: BorderRadius.circular(AppRadii.pill),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  style: t.titleSmall?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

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
          ProgressRing(
            value: 1,
            color: c.income,
            size: 96,
            stroke: 7,
            semanticLabel: 'Nothing unusual',
            child: Icon(LucideIcons.shieldCheck, size: 30, color: c.income),
          ),
          const SizedBox(height: AppSpace.l),
          Text(
            'Nothing unusual',
            style: t.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            'A very large spend, a charge repeated within minutes, or a category far above its usual month shows up here.',
            style: t.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

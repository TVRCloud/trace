import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/envelopes_api.dart';
import '../../core/api/idempotency.dart';
import '../../core/category_style.dart';
import '../../core/envelopes.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import '../budgets/budgets_screen.dart' show monthTitle;
import '../budgets/month_swipe.dart';
import 'envelope_sheets.dart';

/// Plan > Envelopes: zero-based budgeting. The hero is what is still unassigned; under it one slab per envelope.
/// Swipe sideways to change month. Off, an old server and failures each have their own state.
class EnvelopesScreen extends ConsumerStatefulWidget {
  const EnvelopesScreen({super.key});

  @override
  ConsumerState<EnvelopesScreen> createState() => _EnvelopesScreenState();
}

class _EnvelopesScreenState extends ConsumerState<EnvelopesScreen> {
  final _swipe = GlobalKey<MonthSwipeState>();
  bool _working = false;

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Runs one write for a tap with no form (copy, a suggestion, turning the mode on), then reloads the plan.
  Future<void> _run(
    Future<Object?> Function(EnvelopesApi api, String key) write, {
    String? done,
    String? copyOf,
  }) async {
    if (_working) return;
    final api = ref.read(envelopesApiProvider);
    // Copies that ended without an answer, by month, for the session: a retry that is told the month is not
    // empty may mean the first one went through.
    final uncertainCopies = ref.read(uncertainCopiesProvider);
    setState(() => _working = true);
    try {
      // A fresh key per tap: these set a value or are guarded by the server (copy answers PLAN_NOT_EMPTY the
      // second time), so repeating one is harmless and no key is kept.
      await write(api, newIdempotencyKey());
      if (!mounted) return;
      if (copyOf != null) uncertainCopies.remove(copyOf);
      Haptics.success();
      if (done != null) _snack(done);
    } catch (e) {
      if (!mounted) return;
      if (copyOf != null &&
          e is ApiException &&
          e.errorCode == 'PLAN_NOT_EMPTY' &&
          uncertainCopies.contains(copyOf) &&
          await _hasEnvelopes(api, copyOf)) {
        // This app's own earlier try did not answer, and the month now has envelopes: it was copied.
        uncertainCopies.remove(copyOf);
        if (!mounted) return;
        Haptics.success();
        if (done != null) _snack(done);
      } else {
        if (copyOf != null && isUncertainOutcome(e)) {
          uncertainCopies.add(copyOf);
        }
        Haptics.warn();
        _snack(envelopeFailure(e));
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
    ref.invalidate(envelopesProvider);
  }

  /// Whether the month has envelopes now (a month another device filled would also answer PLAN_NOT_EMPTY, but
  /// only after this app's own uncertain copy do we say "copied").
  Future<bool> _hasEnvelopes(EnvelopesApi api, String month) async {
    try {
      return (await api.plan(month)).envelopes.isNotEmpty;
    } on Object {
      return false;
    }
  }

  Future<void> _sheet(Future<bool?> Function() open) async {
    Haptics.select();
    final changed = await open();
    if (!mounted) return;
    if (changed == true) ref.invalidate(envelopesProvider);
  }

  @override
  Widget build(BuildContext context) {
    final month = ref.watch(envelopesMonthProvider);
    final key = monthKey(month);
    final async = ref.watch(envelopesProvider(key));
    final hidden = ref.watch(balanceHiddenProvider);
    final plan = async.value;
    final off = plan != null && !plan.enabled;
    final err = async.error;
    final oldServer =
        err != null &&
        isOldServer(err) &&
        !(err is ApiException && err.errorCode != null);

    return DetailScaffold(
      title: 'Envelopes',
      actions: [
        if (plan != null && plan.enabled)
          RoundIconButton(
            tooltip: plan.full
                ? 'A month can have ${EnvelopePlan.maxEnvelopes} envelopes at most'
                : 'Add envelope',
            icon: Icons.add_rounded,
            onPressed: plan.full
                ? null
                : () => _sheet(() => showEnvelopeSheet(context, plan: plan)),
          ),
        RoundIconButton(
          tooltip: 'Envelope settings',
          icon: LucideIcons.settings2,
          onPressed: plan == null
              ? null
              : () => _sheet(
                  () =>
                      showEnvelopeSettingsSheet(context, enabled: plan.enabled),
                ),
        ),
      ],
      onRefresh: () async {
        ref.invalidate(envelopesProvider);
        await ref
            .read(envelopesProvider(key).future)
            .then<void>((_) {})
            .catchError((_) {});
      },
      children: [
        if (oldServer)
          const EmptyState(
            icon: Icons.system_update_alt_rounded,
            title: 'Update the server',
            message: 'This server is too old to show envelopes here.',
          )
        else if (off)
          _Off(
            busy: _working,
            onTurnOn: () =>
                _run((api, k) => api.setEnabled(true, idempotencyKey: k)),
          )
        else ...[
          _MonthBar(month: month, onGo: (d) => _swipe.currentState?.go(d)),
          const SizedBox(height: AppSpace.m),
          MonthSwipe(
            key: _swipe,
            onShift: ref.read(envelopesMonthProvider.notifier).shift,
            child: switch (async) {
              // Figures in a currency this phone does not show in two decimals would be wrong: say so instead.
              AsyncData(:final value) when _unsupportedCurrency(value) =>
                const EmptyState(
                  icon: Icons.currency_exchange_rounded,
                  title: "Can't show envelopes",
                  message: baseCurrencyMessage,
                ),
              AsyncData(:final value) => _Plan(
                key: ValueKey(key),
                plan: value,
                hidden: hidden,
                working: _working,
                onIncome: () =>
                    _sheet(() => showIncomeSheet(context, plan: value)),
                onEdit: (e) => _sheet(
                  () => showEnvelopeSheet(context, plan: value, envelope: e),
                ),
                onAdd: () =>
                    _sheet(() => showEnvelopeSheet(context, plan: value)),
                onSuggested: (s) => _run(
                  (api, k) => api.assign(
                    month: key,
                    assign: {s.category: s.limitAmount},
                    idempotencyKey: k,
                  ),
                ),
                onMove: () => _sheet(() => showMoveSheet(context, plan: value)),
                onCopy: () => _run(
                  (api, k) => api.copy(month: key, idempotencyKey: k),
                  done: 'Copied from ${_shortMonth(value.previousMonth)}',
                  copyOf: key,
                ),
              ),
              AsyncError(:final error) => ErrorState(
                message: envelopeFailure(error),
                onRetry: () => ref.invalidate(envelopesProvider),
              ),
              _ => const _Loading(),
            },
          ),
        ],
      ],
    );
  }
}

/// True when the plan is not in two decimals or not in the currency the app shows amounts in.
bool _unsupportedCurrency(EnvelopePlan plan) =>
    plan.exponent != 2 ||
    (plan.currency.isNotEmpty && plan.currency != baseCurrencyCode);

String _shortMonth(String? month) {
  final d = month == null ? null : DateTime.tryParse('$month-01');
  return d == null ? 'last month' : DateFormat('MMMM').format(d);
}

/// A slab's content is not stretched by the slab (it sits in a loose stack), so rows that should span the card
/// are given the full width here.
Widget _fill(Widget child) => SizedBox(width: double.infinity, child: child);

class _MonthBar extends StatelessWidget {
  const _MonthBar({required this.month, required this.onGo});
  final DateTime month;
  final ValueChanged<int> onGo;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Row(
      children: [
        RoundIconButton(
          tooltip: 'Previous month',
          icon: Icons.chevron_left_rounded,
          onPressed: () => onGo(-1),
        ),
        Expanded(
          child: Semantics(
            header: true,
            liveRegion: true,
            child: AnimatedSwitcher(
              duration: Motion.of(context, Motion.base),
              switchInCurve: Motion.out,
              child: Text(
                monthTitle(month),
                key: ValueKey(month),
                textAlign: TextAlign.center,
                style: t.titleMedium,
              ),
            ),
          ),
        ),
        RoundIconButton(
          tooltip: 'Next month',
          icon: Icons.chevron_right_rounded,
          onPressed: () => onGo(1),
        ),
      ],
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading envelopes',
    child: const Column(
      children: [
        Skeleton(height: 220, radius: AppRadii.xl),
        SizedBox(height: AppSpace.m),
        Skeleton(height: 118, radius: AppRadii.lg),
        SizedBox(height: AppSpace.m),
        Skeleton(height: 118, radius: AppRadii.lg),
      ],
    ),
  );
}

/// The mode is off: say what it is in plain words and offer the switch.
class _Off extends StatelessWidget {
  const _Off({required this.busy, required this.onTurnOn});
  final bool busy;
  final VoidCallback onTurnOn;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Slab(
      tint: c.primary,
      padding: const EdgeInsets.fromLTRB(
        AppSpace.l,
        AppSpace.xl,
        AppSpace.l,
        AppSpace.l,
      ),
      child: _fill(
        Column(
          children: [
            ProgressRing(
              value: 0,
              color: c.primary,
              size: 112,
              stroke: 10,
              child: Icon(LucideIcons.mailOpen, size: 36, color: c.ink3),
            ),
            const SizedBox(height: AppSpace.l),
            Text(
              'Give every ${baseUnitWord()} a job',
              style: t.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpace.xs),
            Text(
              'Envelopes split your monthly income into categories until nothing is left unassigned. '
              'Spending comes out of the envelope for its category. Your budgets keep working either way.',
              style: t.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpace.l),
            FilledButton(
              onPressed: busy ? null : onTurnOn,
              child: busy
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        semanticsLabel: 'Turning on',
                      ),
                    )
                  : const Text('Turn on envelopes'),
            ),
          ],
        ),
      ),
    );
  }
}

/// "rupee" for INR, else the currency code: "Give every rupee a job".
String baseUnitWord() => baseCurrencyCode == 'INR' ? 'rupee' : baseCurrencyCode;

String _money(int paise, bool hidden) => hidden ? '••••' : formatPaise(paise);

class _Plan extends StatelessWidget {
  const _Plan({
    super.key,
    required this.plan,
    required this.hidden,
    required this.working,
    required this.onIncome,
    required this.onEdit,
    required this.onAdd,
    required this.onSuggested,
    required this.onMove,
    required this.onCopy,
  });
  final EnvelopePlan plan;
  final bool hidden;
  final bool working;
  final VoidCallback onIncome;
  final ValueChanged<Envelope> onEdit;
  final VoidCallback onAdd;
  final ValueChanged<SuggestedEnvelope> onSuggested;
  final VoidCallback onMove;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    var i = 0;
    final firstOver = plan.envelopes.indexWhere((e) => e.overspent);
    // Overspent first, the rest in the server's order (List.sort is not stable).
    final envelopes = [
      ...plan.envelopes.where((e) => e.overspent),
      ...plan.envelopes.where((e) => !e.overspent),
    ];
    final canCopy = plan.envelopes.isEmpty && plan.hasPrevious;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        staggered(i++, _Hero(plan: plan, hidden: hidden, onIncome: onIncome)),
        if (plan.envelopes.isEmpty) ...[
          const SizedBox(height: AppSpace.m),
          staggered(
            i++,
            _Start(
              plan: plan,
              canCopy: canCopy,
              working: working,
              onCopy: onCopy,
              onAdd: onAdd,
            ),
          ),
        ],
        for (final (n, e) in envelopes.indexed) ...[
          const SizedBox(height: AppSpace.m),
          staggered(
            i++,
            _EnvelopeTile(
              envelope: e,
              hidden: hidden,
              warn: firstOver >= 0 && n == 0 && e.overspent,
              onTap: () => onEdit(e),
            ),
          ),
        ],
        if (plan.envelopes.length >= 2) ...[
          const SizedBox(height: AppSpace.m),
          OutlinedButton.icon(
            onPressed: onMove,
            icon: const Icon(LucideIcons.arrowLeftRight, size: 18),
            label: const Text('Move money'),
          ),
        ],
        if (plan.suggested.isNotEmpty) ...[
          const SizedBox(height: AppSpace.l),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
            child: Semantics(
              header: true,
              child: Text(
                'From your budgets',
                style: t.titleMedium?.copyWith(color: c.ink2),
              ),
            ),
          ),
          const SizedBox(height: AppSpace.xs),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
            child: Text(
              plan.full
                  ? 'A month can have ${EnvelopePlan.maxEnvelopes} envelopes at most.'
                  : 'Tap one to make an envelope with that budget\'s limit.',
              style: t.bodySmall,
            ),
          ),
          const SizedBox(height: AppSpace.s),
          for (final s in plan.suggested) ...[
            _SuggestedRow(
              suggested: s,
              hidden: hidden,
              enabled: !working && !plan.full,
              onTap: () => onSuggested(s),
            ),
            const SizedBox(height: AppSpace.s),
          ],
        ],
        if (plan.moves.isNotEmpty) ...[
          const SizedBox(height: AppSpace.l),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
            child: Semantics(
              header: true,
              child: Text(
                'Recent moves',
                style: t.titleMedium?.copyWith(color: c.ink2),
              ),
            ),
          ),
          const SizedBox(height: AppSpace.s),
          for (final m in plan.moves) _MoveRow(move: m, hidden: hidden),
        ],
        const SizedBox(height: AppSpace.l),
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.plan,
    required this.hidden,
    required this.onIncome,
  });
  final EnvelopePlan plan;
  final bool hidden;
  final VoidCallback onIncome;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final over = plan.overAssigned || plan.unassigned < 0;
    final noIncome = plan.income == 0 && plan.envelopes.isEmpty;
    final figure = displayMoney(
      context,
      size: 40,
      color: over ? c.expense : c.ink,
    );
    final (IconData icon, String status, Color tone) = over
        ? (
            Icons.error_outline_rounded,
            'Take it back from an envelope, or raise your income.',
            c.expense,
          )
        : plan.settled
        ? (
            Icons.check_circle_outline_rounded,
            'Every ${baseUnitWord()} has a job.',
            c.income,
          )
        : noIncome
        ? (Icons.edit_outlined, 'Add this month\'s income to start.', c.ink2)
        : (Icons.hourglass_empty_rounded, 'Still to give a job.', c.ink2);
    // At large text two figures no longer fit side by side, so they stack.
    final stack = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final label = over ? 'Over-assigned' : 'Unassigned';
    final spoken =
        '$label, ${hidden ? 'amount hidden' : spokenPaise(plan.unassigned.abs())}. $status';
    return Slab(
      radius: AppRadii.xl,
      tint: over ? c.amber : null,
      padding: const EdgeInsets.fromLTRB(
        AppSpace.gutter,
        AppSpace.l,
        AppSpace.gutter,
        AppSpace.m,
      ),
      child: _fill(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              container: true,
              label: spoken,
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: t.bodyMedium),
                  const SizedBox(height: AppSpace.xs),
                  HeroFigure(
                    text: hidden ? '••••' : formatPaise(plan.unassigned.abs()),
                    style: figure,
                    paise: hidden ? null : plan.unassigned.abs(),
                    format: formatPaise,
                  ),
                  const SizedBox(height: AppSpace.s),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, size: 16, color: tone),
                      const SizedBox(width: AppSpace.xs + 2),
                      Expanded(
                        child: Text(
                          status,
                          style: t.bodySmall?.copyWith(
                            color: over ? c.expense : c.ink2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.m),
            Divider(height: 1, color: c.ink.withValues(alpha: 0.08)),
            const SizedBox(height: AppSpace.xs),
            Flex(
              direction: stack ? Axis.vertical : Axis.horizontal,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _cell(
                  stack,
                  Semantics(
                    button: true,
                    label:
                        'Income ${hidden ? 'amount hidden' : spokenPaise(plan.income)}. Change income',
                    excludeSemantics: true,
                    onTap: onIncome,
                    child: InkWell(
                      onTap: onIncome,
                      borderRadius: BorderRadius.circular(AppRadii.row),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: AppSpace.xs,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text('Income', style: t.bodySmall),
                                  ),
                                  const SizedBox(width: AppSpace.xs),
                                  Icon(
                                    Icons.edit_outlined,
                                    size: 13,
                                    color: c.ink3,
                                  ),
                                ],
                              ),
                              Text(
                                _money(plan.income, hidden),
                                style: _figureStyle(context),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                _cell(
                  stack,
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
                    child: MergeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Assigned', style: t.bodySmall),
                          Text(
                            _money(plan.assigned, hidden),
                            style: _figureStyle(context),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A cell of the hero's two-up row: shares the width, or takes its own row when stacked.
Widget _cell(bool stack, Widget child) =>
    stack ? child : Expanded(child: child);

TextStyle _figureStyle(BuildContext context) =>
    Theme.of(context).textTheme.bodyMedium!.copyWith(
      color: context.colors.ink,
      fontWeight: FontWeight.w700,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

/// A month with no envelopes yet: the quickest ways to begin.
class _Start extends StatelessWidget {
  const _Start({
    required this.plan,
    required this.canCopy,
    required this.working,
    required this.onCopy,
    required this.onAdd,
  });
  final EnvelopePlan plan;
  final bool canCopy;
  final bool working;
  final VoidCallback onCopy;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Slab(
      tint: c.primary,
      padding: const EdgeInsets.fromLTRB(
        AppSpace.l,
        AppSpace.l,
        AppSpace.l,
        AppSpace.l,
      ),
      child: _fill(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'No envelopes yet',
              style: t.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpace.xs),
            Text(
              'Set income, then make an envelope for each category and give it money.',
              style: t.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpace.l),
            if (canCopy) ...[
              FilledButton(
                onPressed: working ? null : onCopy,
                child: Text('Copy from ${_shortMonth(plan.previousMonth)}'),
              ),
              const SizedBox(height: AppSpace.s),
              OutlinedButton(
                onPressed: onAdd,
                child: const Text('Add an envelope'),
              ),
            ] else
              FilledButton(
                onPressed: onAdd,
                child: const Text('Add an envelope'),
              ),
          ],
        ),
      ),
    );
  }
}

class _EnvelopeTile extends StatelessWidget {
  const _EnvelopeTile({
    required this.envelope,
    required this.hidden,
    required this.warn,
    required this.onTap,
  });
  final Envelope envelope;
  final bool hidden;
  final bool warn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final e = envelope;
    final over = e.overspent;
    final name = categoryLabel(e.category);
    final color = over ? c.expense : c.primary;
    final summary =
        '$name, ${_money(e.assigned, hidden)} set aside, ${_money(e.spent, hidden)} spent, '
        '${over ? 'overspent by ${_money(-e.left, hidden)}' : '${_money(e.left, hidden)} left'}';
    return Slab(
      onTap: onTap,
      semanticLabel: summary,
      tint: over ? color : null,
      child: _fill(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CategoryTile(category: e.category, size: 40),
                const SizedBox(width: AppSpace.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: t.titleSmall,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${_money(e.assigned, hidden)} set aside',
                        style: t.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.m),
            GlowBar(value: e.used, color: color),
            const SizedBox(height: AppSpace.s + 2),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpace.m,
              runSpacing: 2,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      over
                          ? Icons.error_outline_rounded
                          : Icons.check_circle_outline_rounded,
                      size: 14,
                      color: color,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        '${_money(e.spent, hidden)} spent',
                        style: t.bodySmall,
                      ),
                    ),
                  ],
                ),
                Text(
                  over
                      ? 'Overspent by ${_money(-e.left, hidden)}'
                      : '${_money(e.left, hidden)} left',
                  style: t.bodyMedium?.copyWith(
                    color: over ? c.expense : c.ink,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SuggestedRow extends StatelessWidget {
  const _SuggestedRow({
    required this.suggested,
    required this.hidden,
    required this.enabled,
    required this.onTap,
  });
  final SuggestedEnvelope suggested;
  final bool hidden;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final name = categoryLabel(suggested.category);
    return Slab(
      onTap: enabled ? onTap : null,
      semanticLabel:
          'Make a $name envelope with ${hidden ? 'its budget amount' : spokenPaise(suggested.limitAmount)}',
      child: _fill(
        Row(
          children: [
            CategoryTile(category: suggested.category, size: 36),
            const SizedBox(width: AppSpace.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: t.titleSmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    'Budget ${_money(suggested.limitAmount, hidden)}',
                    style: t.bodySmall,
                  ),
                ],
              ),
            ),
            Icon(Icons.add_circle_outline_rounded, color: c.primary),
          ],
        ),
      ),
    );
  }
}

class _MoveRow extends StatelessWidget {
  const _MoveRow({required this.move, required this.hidden});
  final EnvelopeMove move;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final when = move.at == null ? '' : DateFormat('d MMM').format(move.at!);
    final text =
        '${_money(move.amount, hidden)} from ${categoryLabel(move.from)} to ${categoryLabel(move.to)}';
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.xs,
        vertical: AppSpace.xs,
      ),
      child: Semantics(
        label: hidden
            ? 'Moved between ${categoryLabel(move.from)} and ${categoryLabel(move.to)}, $when'
            : '$text, $when',
        excludeSemantics: true,
        child: Row(
          children: [
            Icon(LucideIcons.arrowRight, size: 14, color: c.ink3),
            const SizedBox(width: AppSpace.s),
            Expanded(
              child: Text(text, style: t.bodySmall?.copyWith(color: c.ink2)),
            ),
            if (when.isNotEmpty) ...[
              const SizedBox(width: AppSpace.s),
              Text(when, style: t.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/api/models.dart';
import '../../core/category_style.dart';
import '../../core/money.dart';
import '../../core/refunds.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';

/// What the person answered.
enum RefundOutcome { confirmed, rejected }

String _day(DateTime d) => DateFormat('d MMM').format(d.toLocal());

/// The merchant of an expense, or its category when it has no description.
String originalTitle(RefundOriginal o) => o.description.trim().isNotEmpty
    ? o.description.trim()
    : categoryLabel(o.category);

/// One plain sentence on what a yes does to the reports. Balances do not
/// move: the credit already raised the account when it arrived.
String refundEffectLine({
  required int credit,
  required RefundOriginal original,
}) {
  final what = categoryLabel(original.category);
  final part = credit < original.amount
      ? '${formatPaise(credit)} of ${formatPaise(original.amount)}'
      : formatPaise(credit);
  return '$part comes off $what instead of counting as income. Your balance does not change.';
}

/// Where a card is in its conversation with the person.
enum _Stage { open, linked, closedNo, closedUnlinked }

/// "Looks like a refund": the credit and the expense it probably refunds,
/// tied by a thread that draws itself in. A yes turns the thread solid and
/// green; an Undo unlinks it again. The single bold thing on the card is
/// that thread; the rest stays quiet.
///
/// The card makes the calls itself (through [actions]) and tells its parent
/// what was answered with [onSettled], so the sheet and the Refunds screen
/// can both use it as it is.
class RefundMatchCard extends StatefulWidget {
  const RefundMatchCard({
    super.key,
    required this.creditId,
    required this.creditAmount,
    required this.creditTitle,
    required this.original,
    required this.actions,
    this.onSettled,
  });

  final String creditId;
  final int creditAmount;
  final String creditTitle;
  final RefundOriginal original;
  final RefundActions actions;
  final ValueChanged<RefundOutcome>? onSettled;

  @override
  State<RefundMatchCard> createState() => _RefundMatchCardState();
}

class _RefundMatchCardState extends State<RefundMatchCard> {
  _Stage _stage = _Stage.open;
  RefundOutcome? _acting;
  String? _error;

  Future<void> _answer(RefundOutcome outcome) async {
    if (_acting != null) return;
    setState(() {
      _acting = outcome;
      _error = null;
    });
    try {
      if (outcome == RefundOutcome.confirmed) {
        await widget.actions.confirm(
          widget.creditId,
          originalId: widget.original.id,
        );
        Haptics.success();
      } else {
        await widget.actions.reject(widget.creditId);
        Haptics.select();
      }
      if (!mounted) return;
      setState(() {
        _acting = null;
        _stage = outcome == RefundOutcome.confirmed
            ? _Stage.linked
            : (_stage == _Stage.linked
                  ? _Stage.closedUnlinked
                  : _Stage.closedNo);
      });
      widget.onSettled?.call(outcome);
    } catch (e) {
      Haptics.warn();
      if (mounted) {
        setState(() {
          _acting = null;
          _error = refundErrorMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final o = widget.original;
    final linked = _stage == _Stage.linked;
    final closed = _stage == _Stage.closedNo || _stage == _Stage.closedUnlinked;
    final busy = _acting != null;

    return Slab(
      tint: closed ? null : c.income,
      // AnimatedSize with no duration re-dirties itself in layout, so under
      // "remove animations" the card simply changes size.
      child: _Resize(
        child: closed
            ? _Closed(unlinked: _stage == _Stage.closedUnlinked)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    linked ? 'Linked as a refund' : 'Looks like a refund',
                    style: t.titleMedium,
                  ),
                  const SizedBox(height: AppSpace.m),
                  _Thread(
                    linked: linked,
                    credit: _Entry(
                      title: widget.creditTitle,
                      subtitle: 'Came in',
                      amount: AmountText(
                        paise: widget.creditAmount,
                        isCredit: true,
                        counterparty: widget.creditTitle,
                        size: 17,
                      ),
                    ),
                    original: _Entry(
                      title: originalTitle(o),
                      subtitle: [
                        _day(o.date),
                        if (o.accountName != null) o.accountName!,
                        categoryLabel(o.category),
                      ].join(', '),
                      amount: AmountText(
                        paise: o.amount,
                        isCredit: false,
                        counterparty: originalTitle(o),
                        size: 17,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpace.m),
                  Text(
                    linked
                        ? 'Counted against ${categoryLabel(o.category)}, not as income.'
                        : refundEffectLine(
                            credit: widget.creditAmount,
                            original: o,
                          ),
                    style: t.bodyMedium,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: AppSpace.s),
                    InlineMessage(
                      message: _error!,
                      icon: Icons.error_outline,
                      warn: true,
                    ),
                  ],
                  const SizedBox(height: AppSpace.m),
                  if (linked)
                    Row(
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          size: 20,
                          color: c.income,
                        ),
                        const SizedBox(width: AppSpace.s),
                        Expanded(child: Text('Done', style: t.titleSmall)),
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => _answer(RefundOutcome.rejected),
                          child: const Text('Undo'),
                        ),
                      ],
                    )
                  else
                    Wrap(
                      spacing: AppSpace.s,
                      runSpacing: AppSpace.s,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 160),
                          child: ProgressButton(
                            label: "Yes, it's a refund",
                            doneLabel: 'Linked',
                            phase: _acting == RefundOutcome.confirmed
                                ? SavePhase.busy
                                : SavePhase.idle,
                            onPressed: busy
                                ? null
                                : () => _answer(RefundOutcome.confirmed),
                          ),
                        ),
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => _answer(RefundOutcome.rejected),
                          child: const Text('Not a refund'),
                        ),
                      ],
                    ),
                ],
              ),
      ),
    );
  }
}

/// Animates a change of height, or just takes it when animations are off.
class _Resize extends StatelessWidget {
  const _Resize({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return child;
    return AnimatedSize(duration: Motion.base, curve: Motion.settle, alignment: Alignment.topCenter, child: child);
  }
}

/// What a closed card says: the answer, in one line, so the list does not
/// jump and nothing disappears without a word.
class _Closed extends StatelessWidget {
  const _Closed({required this.unlinked});
  final bool unlinked;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: true,
      child: Row(
        children: [
          Icon(Icons.check_rounded, size: 20, color: context.colors.ink2),
          const SizedBox(width: AppSpace.s),
          Expanded(
            child: Text(
              unlinked
                  ? 'Unlinked. This counts as income again.'
                  : 'Got it. This counts as income.',
              style: t.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry({
    required this.title,
    required this.subtitle,
    required this.amount,
  });
  final String title;
  final String subtitle;
  final Widget amount;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    // At large text the amount drops under the name instead of squeezing it.
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.4;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: t.titleSmall,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: t.bodySmall,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        if (stacked) ...[const SizedBox(height: AppSpace.xs), amount],
      ],
    );
    if (stacked) return text;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: text),
        const SizedBox(width: AppSpace.m),
        amount,
      ],
    );
  }
}

/// The two entries joined by a thread. It draws from the credit down to the
/// expense when the card first shows, and turns solid green once linked.
class _Thread extends StatefulWidget {
  const _Thread({
    required this.credit,
    required this.original,
    required this.linked,
  });
  final Widget credit;
  final Widget original;
  final bool linked;

  @override
  State<_Thread> createState() => _ThreadState();
}

class _ThreadState extends State<_Thread> with SingleTickerProviderStateMixin {
  // Slow enough to read as drawing, short enough not to make anyone wait.
  late final AnimationController _draw = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (Motion.reduced(context)) {
      _draw.value = 1;
    } else {
      _draw.forward();
    }
  }

  @override
  void dispose() {
    _draw.dispose();
    super.dispose();
  }

  static const _rail = 22.0;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = widget.linked ? c.income : c.ink3;
    return ExcludeSemantics(
      excluding: false,
      child: AnimatedBuilder(
        animation: _draw,
        builder: (context, _) {
          final p = Curves.easeOutCubic.transform(_draw.value);
          return Column(
            children: [
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: _rail,
                      child: CustomPaint(
                        painter: _RailPainter(
                          color: color,
                          progress: (p / 0.7).clamp(0, 1),
                          first: true,
                          filled: true,
                          linked: widget.linked,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: AppSpace.m),
                        child: widget.credit,
                      ),
                    ),
                  ],
                ),
              ),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: _rail,
                      child: CustomPaint(
                        painter: _RailPainter(
                          color: color,
                          progress: ((p - 0.7) / 0.3).clamp(0, 1),
                          first: false,
                          filled: widget.linked,
                          linked: widget.linked,
                        ),
                      ),
                    ),
                    Expanded(child: widget.original),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// One half of the thread: a dot near the top of its row and a line that
/// runs down (first) or comes in from above (second) to meet the next dot.
class _RailPainter extends CustomPainter {
  _RailPainter({
    required this.color,
    required this.progress,
    required this.first,
    required this.filled,
    required this.linked,
  });
  final Color color;
  final double progress;
  final bool first;
  final bool filled;
  final bool linked;

  static const _dotY = 9.0;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    final line = Paint()
      ..color = color
      ..strokeWidth = linked ? 2.5 : 1.5
      ..strokeCap = StrokeCap.round;
    if (first) {
      final end = _dotY + (size.height - _dotY) * progress;
      canvas.drawLine(Offset(x, _dotY), Offset(x, end), line);
    } else {
      final start = _dotY - _dotY * progress;
      canvas.drawLine(Offset(x, start), Offset(x, _dotY), line);
    }
    final dot = Offset(x, _dotY);
    final show = first || progress > 0.9;
    if (!show) return;
    if (filled) {
      canvas.drawCircle(dot, 5, Paint()..color = color);
    } else {
      canvas.drawCircle(
        dot,
        4.5,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(_RailPainter old) =>
      old.color != color ||
      old.progress != progress ||
      old.filled != filled ||
      old.linked != linked;
}

/// The same question in one line under a row in the Review list: "Refund of
/// Amazon, ₹499?" with Yes and No. A yes or no is sent at once; the list
/// says what happened and offers Undo for a yes.
class RefundHint extends StatefulWidget {
  const RefundHint({
    super.key,
    required this.creditId,
    required this.original,
    required this.creditAmount,
    required this.actions,
    required this.onSettled,
  });
  final String creditId;
  final RefundOriginal original;
  final int creditAmount;
  final RefundActions actions;
  final ValueChanged<RefundOutcome> onSettled;

  @override
  State<RefundHint> createState() => _RefundHintState();
}

class _RefundHintState extends State<RefundHint> {
  bool _busy = false;
  String? _error;

  Future<void> _answer(RefundOutcome outcome) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (outcome == RefundOutcome.confirmed) {
        await widget.actions.confirm(
          widget.creditId,
          originalId: widget.original.id,
        );
        Haptics.success();
      } else {
        await widget.actions.reject(widget.creditId);
        Haptics.select();
      }
      widget.onSettled(outcome);
    } catch (e) {
      Haptics.warn();
      if (mounted) setState(() => _error = refundErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final o = widget.original;
    final question = 'Refund of ${originalTitle(o)}, ${formatPaise(o.amount)}?';
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.xs),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.income.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(AppRadii.md),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.m,
            AppSpace.s,
            AppSpace.s,
            AppSpace.s,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.undo_rounded, size: 18, color: c.income),
                  const SizedBox(width: AppSpace.s),
                  Expanded(
                    child: Text(
                      question,
                      style: t.bodyMedium?.copyWith(
                        color: c.ink,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: AppSpace.xs,
                children: [
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _answer(RefundOutcome.confirmed),
                    child: const Text('Yes, a refund'),
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _answer(RefundOutcome.rejected),
                    child: const Text('No'),
                  ),
                ],
              ),
              if (_error != null)
                InlineMessage(
                  message: _error!,
                  icon: Icons.error_outline,
                  warn: true,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

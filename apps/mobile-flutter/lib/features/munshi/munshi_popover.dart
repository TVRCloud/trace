import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/category_style.dart';
import '../../core/money.dart';
import '../../core/native/munshi_native.dart';
import '../../core/providers.dart';
import '../../shared/liquid_glass.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'ask_answer.dart';
import 'ask_parser.dart';
import 'munshi_controller.dart';
import 'speech_service.dart';

/// What a first-time person can say. Tapping one asks it.
const munshiSuggestions = [
  (label: 'Spent this week', say: 'what did I spend this week'),
  (label: 'Food this month', say: 'how much on food this month'),
  (label: 'Budget left', say: 'how much is left in my budget'),
  (label: 'My balance', say: "what's my balance"),
];

/// Munshi's card, floating next to the orb. Draws [MunshiState]; all choices
/// go through [MunshiController].
class MunshiPopover extends ConsumerStatefulWidget {
  const MunshiPopover({super.key, this.onOpenApp});

  /// Set in the home screen's floating window: shows "Open app" under every state.
  final VoidCallback? onOpenApp;

  @override
  ConsumerState<MunshiPopover> createState() => _MunshiPopoverState();
}

class _MunshiPopoverState extends ConsumerState<MunshiPopover> {
  final _typed = TextEditingController();
  bool _typing = false;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  void _send(String text) {
    _typing = false;
    _typed.clear();
    ref.read(munshiProvider.notifier).submit(text);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(munshiProvider);
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final ctl = ref.read(munshiProvider.notifier);

    final Widget body = switch (s.phase) {
      MunshiPhase.closed => const SizedBox.shrink(),
      MunshiPhase.rationale => _Rationale(onAllow: ctl.acceptRationale, onNotNow: ctl.close),
      MunshiPhase.preparing => const _Preparing(),
      MunshiPhase.listening => _Listening(
        transcript: s.transcript,
        typing: _typing,
        controller: _typed,
        onType: () {
          final entering = !_typing;
          setState(() => _typing = entering);
          if (entering) {
            ctl.holdForTyping();
          } else {
            ctl.listen();
          }
        },
        onSend: _send,
        onDone: () => _send(_typed.text),
      ),
      MunshiPhase.answered => _Answer(query: s.query!, heard: s.transcript, onAgain: ctl.listen, quick: widget.onOpenApp != null),
      MunshiPhase.noMatch => _Message(
        title: 'I can help with money questions',
        message: 'Try spending, income, your balance or a budget, for a day, week or month.',
        heard: s.transcript,
        onAgain: ctl.listen,
        suggestions: _chips(_send),
      ),
      MunshiPhase.failed => _failure(s.failure ?? SpeechFailure.other, ctl.listen, _send),
    };
    final open = widget.onOpenApp;

    return Semantics(
      container: true,
      liveRegion: true,
      label: switch (s.phase) {
        MunshiPhase.preparing => 'Munshi is getting ready',
        MunshiPhase.listening => 'Munshi is listening',
        MunshiPhase.answered => 'Munshi has an answer',
        _ => 'Munshi',
      },
      child: LiquidGlass(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.xl)),
        blur: 24,
        // Nearly solid: at the default weight a bright button behind the card showed through as a smear. In the
        // floating window there is nothing behind to blur, so it is fully solid there.
        tint: Color.alphaBlend(c.card, c.bg).withValues(alpha: open == null ? 0.94 : 1),
        child: Material(
          type: MaterialType.transparency,
          child: DefaultTextStyle.merge(
            style: t.bodyMedium!.copyWith(color: c.ink),
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.gutter),
              child: open == null
                  ? body
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        body,
                        const SizedBox(height: AppSpace.s),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: open,
                            icon: const Icon(LucideIcons.externalLink, size: 16),
                            label: const Text('Open app'),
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

  Widget _failure(SpeechFailure f, VoidCallback again, void Function(String) send) {
    return switch (f) {
      SpeechFailure.denied => _Message(
        title: 'Microphone is off',
        message: 'Turn on the microphone for Expense Companion in your phone settings, or tap a question below.',
        onAgain: again,
        action: FilledButton(
          onPressed: () => ref.read(munshiNativeProvider).openAppSettings(),
          child: const Text('Open settings'),
        ),
        suggestions: _chips(send),
      ),
      SpeechFailure.unavailable => _Message(
        title: 'No speech service on this phone',
        message: 'Install or enable Google speech services, or tap a suggestion.',
        onAgain: again,
        suggestions: _chips(send),
      ),
      SpeechFailure.noSpeech => _Message(
        title: "Didn't catch that",
        message: 'Tap the mic and try again.',
        onAgain: again,
        suggestions: _chips(send),
      ),
      SpeechFailure.other => _Message(
        title: 'Something went wrong',
        message: 'Tap the mic and try again.',
        onAgain: again,
        suggestions: _chips(send),
      ),
    };
  }
}

Widget _chips(void Function(String) send) => Wrap(
  spacing: AppSpace.s,
  runSpacing: AppSpace.s,
  children: [for (final s in munshiSuggestions) _Chip(label: s.label, onTap: () => send(s.say))],
);

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      child: Material(
        color: c.card2,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.tapTarget),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.m),
              child: Center(
                widthFactor: 1,
                child: Text(label, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: c.ink)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Rationale extends StatelessWidget {
  const _Rationale({required this.onAllow, required this.onNotNow});
  final VoidCallback onAllow;
  final VoidCallback onNotNow;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Ask Munshi by voice', style: t.titleLarge),
        const SizedBox(height: AppSpace.s),
        Text(
          'Munshi listens only after you tap the mic. Your phone turns your voice into words, and the answer comes from your own transactions.',
          style: t.bodyMedium?.copyWith(color: c.ink2),
        ),
        const SizedBox(height: AppSpace.l),
        Row(
          children: [
            Expanded(
              child: FilledButton(onPressed: onAllow, child: const Text('Allow microphone')),
            ),
            const SizedBox(width: AppSpace.s),
            TextButton(onPressed: onNotNow, child: const Text('Not now')),
          ],
        ),
      ],
    );
  }
}

/// The microphone is opening (Android may be asking for permission). Said out loud so nobody talks into nothing.
class _Preparing extends StatelessWidget {
  const _Preparing();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Row(
      children: [
        const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
        const SizedBox(width: AppSpace.m),
        Expanded(child: Text('Getting ready…', style: t.titleMedium?.copyWith(color: c.ink2))),
      ],
    );
  }
}

class _Listening extends StatelessWidget {
  const _Listening({
    required this.transcript,
    required this.typing,
    required this.controller,
    required this.onType,
    required this.onSend,
    required this.onDone,
  });
  final String transcript;
  final bool typing;
  final TextEditingController controller;
  final VoidCallback onType;
  final void Function(String) onSend;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(typing ? 'Type your question' : 'Munshi is listening', style: t.titleMedium)),
            IconButton(
              tooltip: typing ? 'Use voice' : 'Type instead',
              icon: Icon(typing ? LucideIcons.mic : LucideIcons.keyboard),
              onPressed: onType,
            ),
            if (typing) TextButton(onPressed: onDone, child: const Text('Done')),
          ],
        ),
        if (typing)
          TextField(
            controller: controller,
            autofocus: true,
            textInputAction: TextInputAction.send,
            onSubmitted: onSend,
            decoration: const InputDecoration(hintText: 'What did I spend this week?'),
          )
        else
          AnimatedSwitcher(
            duration: Motion.of(context, Motion.fast),
            child: Text(
              transcript.isEmpty ? 'Go ahead, ask. For example “what did I spend this week?”' : '“$transcript”',
              key: ValueKey(transcript.isEmpty),
              style: t.bodyLarge?.copyWith(color: transcript.isEmpty ? c.ink2 : c.ink),
            ),
          ),
        const SizedBox(height: AppSpace.m),
        _chips(onSend),
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.title,
    required this.message,
    required this.onAgain,
    this.heard,
    this.suggestions,
    this.action,
  });
  final Widget? action;
  final String title;
  final String message;
  final String? heard;
  final VoidCallback onAgain;
  final Widget? suggestions;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(title, style: t.titleMedium)),
            IconButton(tooltip: 'Ask again', icon: const Icon(LucideIcons.mic), onPressed: onAgain),
          ],
        ),
        if (heard != null && heard!.isNotEmpty) Text('“$heard”', style: t.bodyMedium?.copyWith(color: c.ink2)),
        Text(message, style: t.bodyMedium?.copyWith(color: c.ink2)),
        if (action != null) ...[const SizedBox(height: AppSpace.m), action!],
        if (suggestions != null) ...[const SizedBox(height: AppSpace.m), suggestions!],
      ],
    );
  }
}

class _Answer extends ConsumerWidget {
  const _Answer({required this.query, required this.heard, required this.onAgain, required this.quick});

  /// In the home screen's floating window there is no Activity screen here: the button opens the app on it.
  final bool quick;
  final AskQuery query;
  final String heard;
  final VoidCallback onAgain;

  void _show(BuildContext context, WidgetRef ref, AskAnswer a) {
    final f = a.filter;
    if (f == null) return;
    if (quick) {
      ref.read(munshiNativeProvider).openApp(action: 'activity');
      return;
    }
    ref.read(munshiProvider.notifier).close();
    ref.read(activityTabProvider.notifier).set(f.type == 'income' ? ActivityTab.income : ActivityTab.expense);
    ref.read(activityFeedProvider.notifier).setFilter(f);
    // The search box on Activity shows the merchant too, so it can be cleared.
    ref.read(activitySearchRequestProvider.notifier).set(f.search);
    GoRouter.of(context).go('/activity');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final async = ref.watch(askAnswerProvider(query));
    final hidden = ref.watch(balanceHiddenProvider);

    return async.when(
      loading: () => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('“$heard”', style: t.bodyMedium?.copyWith(color: c.ink2)),
          const SizedBox(height: AppSpace.m),
          const Skeleton(height: 44, radius: AppRadii.md),
          const SizedBox(height: AppSpace.s),
          const Skeleton(height: 18, radius: AppRadii.sm),
        ],
      ),
      error: (_, _) => _Message(
        title: "Couldn't reach your data",
        message: 'Check your connection and ask again.',
        heard: heard,
        onAgain: onAgain,
      ),
      data: (a) {
        final figureText = hidden ? '••••' : (a.isCount ? '${a.figure}' : formatPaise(a.figure));
        final sentence = hidden && !a.isCount ? 'Balances are hidden.' : a.sentence;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(a.title, style: t.titleSmall?.copyWith(color: c.ink2))),
                IconButton(tooltip: 'Ask again', icon: const Icon(LucideIcons.mic), onPressed: onAgain),
              ],
            ),
            Semantics(
              label:
                  '${a.title}: ${a.headline ?? (hidden ? 'hidden' : (a.isCount ? '${a.figure}' : spokenPaise(a.figure)))}. $sentence',
              child: ExcludeSemantics(
                child: a.headline != null
                    ? Text(a.headline!, style: displayMoney(context, size: 34))
                    : HeroFigure(
                        text: figureText,
                        style: displayMoney(context, size: 40),
                        paise: hidden || a.isCount ? null : a.figure,
                        format: formatPaise,
                      ),
              ),
            ),
            const SizedBox(height: AppSpace.xs),
            Text(a.capped ? 'At least this much. $sentence' : sentence, style: t.bodyMedium?.copyWith(color: c.ink2)),
            if (a.rows.isNotEmpty) ...[
              const SizedBox(height: AppSpace.m),
              Slab(
                padding: const EdgeInsets.all(AppSpace.m),
                child: Column(
                  children: [
                    for (final (i, r) in a.rows.indexed)
                      staggered(
                        i,
                        Padding(
                          padding: EdgeInsets.only(top: i == 0 ? 0 : AppSpace.s),
                          child: _RowLine(
                            row: r,
                            top: a.rows.first.amount.abs(),
                            hidden: hidden,
                            bar: a.bars,
                            signed: a.query.metric == AskMetric.recent,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            if (a.filter != null) ...[
              const SizedBox(height: AppSpace.m),
              OutlinedButton(onPressed: () => _show(context, ref, a), child: Text(quick ? 'See them in the app' : 'Show transactions')),
            ],
          ],
        );
      },
    );
  }
}

class _RowLine extends StatelessWidget {
  const _RowLine({required this.row, required this.top, required this.hidden, required this.bar, required this.signed});
  final AskRow row;
  final int top;
  final bool hidden;

  /// A bar under the row (category totals); a plain list has none.
  final bool bar;

  /// The amount shows a sign: money out is negative, money in positive.
  final bool signed;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final style = categoryStyle(row.label);
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: Text(row.label, style: t.bodyMedium)),
            Text(
              hidden ? '••••' : (signed ? formatSignedPaise(row.amount.abs(), isCredit: row.amount > 0) : formatPaise(row.amount)),
              style: moneyStyle(context, size: 14),
            ),
          ],
        ),
        if (bar) ...[
          const SizedBox(height: AppSpace.xs),
          GlowBar(value: top == 0 ? 0 : row.amount.abs() / top, color: style.color, height: 6),
        ],
      ],
    );
  }
}

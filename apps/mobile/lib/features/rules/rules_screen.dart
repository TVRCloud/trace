import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/rules_api.dart';
import '../../core/category_style.dart';
import '../../core/rules.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'rule_sheet.dart';
import 'rule_style.dart';

/// Categorise rules: the same merchant lands in the same category with the
/// same clean name every time. Leads with a tester (type a merchant, see which
/// rule fires), then the rules in the order they run. Reached from
/// Settings > Sources.
class RulesScreen extends ConsumerStatefulWidget {
  const RulesScreen({super.key});

  @override
  ConsumerState<RulesScreen> createState() => _RulesScreenState();
}

class _RulesScreenState extends ConsumerState<RulesScreen> {
  void _said(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _add() async {
    Haptics.select();
    final rule = await showRuleSheet(context);
    if (rule != null) _said('Rule added');
  }

  Future<void> _edit(CategoryRule rule) async {
    Haptics.select();
    await showRuleSheet(context, rule: rule);
  }

  Future<void> _toggle(CategoryRule rule, bool on) async {
    Haptics.select();
    try {
      await ref.read(rulesProvider.notifier).setActive(rule, on);
    } catch (e) {
      Haptics.warn();
      _said(
        e is ApiException
            ? e.userMessage
            : "Couldn't change that rule. Try again.",
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final rules = ref.watch(rulesProvider);
    return DetailScaffold(
      showAlertsBell: false,
      title: 'Rules',
      actions: [
        RoundIconButton(
          tooltip: 'Add a rule',
          icon: LucideIcons.plus,
          onPressed: rules.hasValue ? _add : null,
        ),
      ],
      onRefresh: () => ref.read(rulesProvider.notifier).refresh(),
      children: [
        ...switch (rules) {
          AsyncData(:final value) when value.isEmpty => [
            RulesEmpty(onAdd: _add),
          ],
          AsyncData(:final value) => _list(value),
          AsyncError(:final error) => [_errorView(error)],
          _ => const [RulesSkeleton()],
        },
        const SizedBox(height: AppSpace.l),
      ],
    );
  }

  List<Widget> _list(List<CategoryRule> rules) {
    final t = Theme.of(context).textTheme;
    return [
      Entrance(child: RuleTester(rules: rules)),
      const SizedBox(height: AppSpace.l),
      Entrance(
        index: 1,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.xs,
            0,
            AppSpace.xs,
            AppSpace.s,
          ),
          child: Semantics(
            header: true,
            child: Text(
              rules.length == 1
                  ? 'Your rule'
                  : 'Your ${rules.length} rules, in the order they run',
              style: t.titleSmall,
            ),
          ),
        ),
      ),
      for (final (i, r) in rules.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.m),
          child: Entrance(
            index: i + 2,
            child: RuleCard(
              rule: r,
              place: i + 1,
              of: rules.length,
              onTap: () => _edit(r),
              onToggle: (on) => _toggle(r, on),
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
        message: "This server can't manage rules from the app yet. Update the server, then pull down to try again.",
        action: TextButton(
          onPressed: () => ref.invalidate(rulesProvider),
          child: const Text('Try again'),
        ),
      );
    }
    return ErrorState(
      message: error is ApiException
          ? error.userMessage
          : "Couldn't load your rules.",
      onRetry: () => ref.invalidate(rulesProvider),
    );
  }
}

/// The one bold moment: type a merchant and the answer appears under your
/// finger, the way the server would apply it, with the rule that decided.
class RuleTester extends ConsumerStatefulWidget {
  const RuleTester({super.key, required this.rules});
  final List<CategoryRule> rules;

  @override
  ConsumerState<RuleTester> createState() => _RuleTesterState();
}

class _RuleTesterState extends ConsumerState<RuleTester> {
  final _text = TextEditingController();
  Timer? _wait;
  // A reply that arrives after a newer question is dropped.
  int _ask = 0;
  RuleTestResult? _result;
  Object? _error;

  @override
  void dispose() {
    _wait?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _changed(String v) {
    _wait?.cancel();
    final merchant = v.trim();
    if (merchant.isEmpty) {
      setState(() {
        _result = null;
        _error = null;
        _ask++;
      });
      return;
    }
    _wait = Timer(const Duration(milliseconds: 380), () => _run(merchant));
  }

  Future<void> _run(String merchant) async {
    final mine = ++_ask;
    try {
      final r = await ref.read(rulesApiProvider).test(merchant: merchant);
      if (!mounted || mine != _ask) return;
      if (r.matched && _result?.matched != true) Haptics.select();
      setState(() {
        _result = r;
        _error = null;
      });
    } catch (e) {
      if (!mounted || mine != _ask) return;
      setState(() {
        _error = e;
      });
    }
  }

  CategoryRule? _ruleFor(RuleTestResult r) {
    for (final rule in widget.rules) {
      if (rule.id == r.ruleId) return rule;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final result = _result;
    return Slab(
      tint: result?.matched == true ? RowColors.yellow : null,
      radius: AppRadii.xl,
      padding: const EdgeInsets.all(AppSpace.gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Try a merchant', style: t.titleMedium),
          const SizedBox(height: 2),
          Text('See which rule would fire for it.', style: t.bodySmall),
          const SizedBox(height: AppSpace.m),
          TextField(
            key: const ValueKey('rule-tester'),
            controller: _text,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Try Swiggy',
              fillColor: c.bg,
              prefixIcon: const Icon(LucideIcons.search, size: 18),
            ),
            onChanged: _changed,
          ),
          AnimatedSize(
            duration: Motion.of(context, Motion.base),
            curve: Motion.settle,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: Motion.of(context, Motion.base),
              switchInCurve: Motion.settle,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(
                  position: Tween(
                    begin: const Offset(0, 0.06),
                    end: Offset.zero,
                  ).animate(a),
                  child: child,
                ),
              ),
              child: _answer(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _answer(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final r = _result;
    if (_error != null) {
      return Padding(
        key: const ValueKey('error'),
        padding: const EdgeInsets.only(top: AppSpace.m),
        child: InlineMessage(
          warn: true,
          icon: Icons.error_outline_rounded,
          message: isOldServer(_error!)
              ? "This server can't test rules yet."
              : _error is ApiException
              ? (_error as ApiException).userMessage
              : "Couldn't test that.",
        ),
      );
    }
    if (_text.text.trim().isEmpty) {
      return const SizedBox(key: ValueKey('idle'), width: double.infinity);
    }
    if (r == null) {
      return Padding(
        key: const ValueKey('busy'),
        padding: const EdgeInsets.only(top: AppSpace.m),
        child: Text('Checking your rules', style: t.bodySmall),
      );
    }
    if (!r.matched) {
      return Padding(
        key: const ValueKey('none'),
        padding: const EdgeInsets.only(top: AppSpace.m),
        child: Semantics(
          liveRegion: true,
          child: Row(
            children: [
              Icon(LucideIcons.circleSlash, size: 18, color: c.ink2),
              const SizedBox(width: AppSpace.s),
              Expanded(
                child: Text(
                  'No rule matches. It stays as the bank sent it.',
                  style: t.bodyMedium,
                ),
              ),
            ],
          ),
        ),
      );
    }
    final rule = _ruleFor(r);
    final parts = <String>[
      if (r.category != null) categoryLabel(r.category!),
      if (r.merchantName != null) 'named ${r.merchantName}',
      if (r.tags.isNotEmpty) 'tagged ${r.tags.join(', ')}',
    ];
    return Padding(
      key: ValueKey('hit-${r.ruleId}-${r.category}-${r.merchantName}'),
      padding: const EdgeInsets.only(top: AppSpace.m),
      child: Semantics(
        liveRegion: true,
        container: true,
        label:
            'A rule matches: ${parts.isEmpty ? 'it sets the account' : parts.join(', ')}'
            '${rule == null ? '' : '. ${whenText(rule)}'}',
        child: ExcludeSemantics(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (r.category != null)
                CategoryTile(category: r.category!, size: 44)
              else
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(44 * 0.32),
                    color: c.ink.withValues(alpha: 0.07),
                  ),
                  child: Icon(LucideIcons.sparkles, size: 22, color: c.ink2),
                ),
              const SizedBox(width: AppSpace.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      parts.isEmpty ? 'Sets the account' : parts.join(', '),
                      style: t.titleSmall,
                    ),
                    if (rule != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        'From the rule: ${whenText(rule)}',
                        style: t.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One rule: when it fires, what it sets, where it sits in the order, and a
/// switch. A tap opens it to edit.
class RuleCard extends StatelessWidget {
  const RuleCard({
    super.key,
    required this.rule,
    required this.place,
    required this.of,
    required this.onTap,
    required this.onToggle,
  });
  final CategoryRule rule;
  final int place;
  final int of;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final r = rule;
    final then = <Widget>[
      if (r.category != null)
        _Chip(
          lead: CategoryTile(category: r.category!, size: 22),
          label: categoryLabel(r.category!),
        ),
      if (r.merchantName != null)
        _Chip(icon: LucideIcons.tag, label: r.merchantName!),
      for (final tag in r.tags) _Chip(icon: LucideIcons.hash, label: tag),
      if (r.accountId != null &&
          r.category == null &&
          r.merchantName == null &&
          r.tags.isEmpty)
        const _Chip(icon: LucideIcons.landmark, label: 'Account'),
    ];
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final badge = Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: c.ink.withValues(alpha: 0.08),
      ),
      child: Text(
        '$place',
        style: t.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: c.ink2,
        ),
      ),
    );
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          whenText(r),
          style: t.titleSmall,
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: AppSpace.s),
        Wrap(spacing: AppSpace.s, runSpacing: AppSpace.s, children: then),
      ],
    );
    final toggle = Semantics(
      label: 'Rule on',
      toggled: r.isActive,
      child: Switch(value: r.isActive, onChanged: onToggle),
    );
    return Semantics(
      container: true,
      button: true,
      onTap: onTap,
      label: ruleSpoken(r, place: place, of: of),
      child: ExcludeSemantics(
        child: Opacity(
          opacity: r.isActive ? 1 : 0.62,
          child: Slab(
            onTap: onTap,
            child: big
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          badge,
                          const SizedBox(width: AppSpace.m),
                          Expanded(child: body),
                        ],
                      ),
                      Align(alignment: Alignment.centerRight, child: toggle),
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      badge,
                      const SizedBox(width: AppSpace.m),
                      Expanded(child: body),
                      const SizedBox(width: AppSpace.s),
                      toggle,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({this.icon, this.lead, required this.label});
  final IconData? icon;
  final Widget? lead;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.pill),
        color: c.ink.withValues(alpha: 0.07),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpace.s, 3, AppSpace.m, 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            lead ?? Icon(icon, size: 14, color: c.ink2),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                style: t.bodySmall?.copyWith(color: c.ink),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The empty screen: an unfilled ring with sparkles in it, and the one action.
class RulesEmpty extends StatelessWidget {
  const RulesEmpty({super.key, required this.onAdd});
  final VoidCallback onAdd;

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
          ExcludeSemantics(
            child: ProgressRing(
              value: 0,
              color: RowColors.yellow,
              size: 112,
              stroke: 8,
              child: Icon(LucideIcons.sparkles, size: 36, color: c.ink2),
            ),
          ),
          const SizedBox(height: AppSpace.l),
          Text(
            'No rules yet',
            style: t.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpace.xs),
          Text(
            'A rule files a merchant under the same category with the same clean name, every time. Make one here, or from a payment you fix in Review.',
            style: t.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpace.l),
          FilledButton(onPressed: onAdd, child: const Text('Add a rule')),
        ],
      ),
    );
  }
}

/// Loading: the tester and two rules as shapes, so the real content lands
/// where they were.
class RulesSkeleton extends StatelessWidget {
  const RulesSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Skeleton(height: 148, radius: AppRadii.xl),
        SizedBox(height: AppSpace.l),
        Skeleton(height: 96, radius: AppRadii.lg),
        SizedBox(height: AppSpace.m),
        Skeleton(height: 96, radius: AppRadii.lg),
      ],
    );
  }
}

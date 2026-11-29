import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/idempotency.dart';
import '../../core/api/rules_api.dart';
import '../../core/category_style.dart';
import '../../core/rules.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import '../budgets/budget_sheet.dart' show budgetCategories;
import 'rule_style.dart';

/// Add a rule (when [rule] is null) or edit one. Returns the saved rule, or
/// null when the sheet was closed without saving (a deleted rule also gives
/// null).
Future<CategoryRule?> showRuleSheet(
  BuildContext context, {
  CategoryRule? rule,
}) => showAppSheet<CategoryRule>(
  context,
  detents: false,
  guardDiscard: true,
  discardMessage: 'Discard this rule?',
  builder: (_) => RuleSheet(rule: rule),
);

class RuleSheet extends ConsumerStatefulWidget {
  const RuleSheet({super.key, this.rule});
  final CategoryRule? rule;

  @override
  ConsumerState<RuleSheet> createState() => _RuleSheetState();
}

class _RuleSheetState extends ConsumerState<RuleSheet> {
  late final TextEditingController _value = TextEditingController(
    text: widget.rule?.value ?? '',
  );
  late final TextEditingController _category = TextEditingController(
    text: widget.rule?.category ?? '',
  );
  late final TextEditingController _name = TextEditingController(
    text: widget.rule?.merchantName ?? '',
  );
  late final TextEditingController _tags = TextEditingController(
    text: widget.rule?.tags.join(', ') ?? '',
  );
  final _sample = TextEditingController();
  late RuleField _field = widget.rule?.field ?? RuleField.merchant;
  late RuleOp _op = widget.rule?.op ?? RuleOp.contains;
  late bool _active = widget.rule?.isActive ?? true;
  String? _error;
  int _shake = 0;
  SavePhase _phase = SavePhase.idle;

  /// One key per action: a retry of the same save reuses it so it is applied
  /// once; a changed form gets a new one (the server rejects a key reused
  /// with a different body).
  String _key = newIdempotencyKey();
  String? _keyFor;

  bool get _editing => widget.rule != null;
  bool get _busy => _phase != SavePhase.idle;

  @override
  void initState() {
    super.initState();
    for (final c in [_value, _category, _name, _tags, _sample]) {
      c.addListener(_changed);
    }
  }

  @override
  void dispose() {
    for (final c in [_value, _category, _name, _tags, _sample]) {
      c.dispose();
    }
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    SheetDiscardGuard.setDirty(context, _dirty);
    setState(() => _error = null);
  }

  bool get _dirty {
    final r = widget.rule;
    if (r == null) {
      return _value.text.trim().isNotEmpty ||
          _category.text.trim().isNotEmpty ||
          _name.text.trim().isNotEmpty ||
          _tags.text.trim().isNotEmpty;
    }
    return _changes(r).isNotEmpty;
  }

  List<String> get _tagList {
    final seen = <String>{};
    return [
      for (final s in _tags.text.split(','))
        if (s.trim().isNotEmpty && seen.add(s.trim().toLowerCase())) s.trim(),
    ];
  }

  String? get _categoryOrNull {
    final c = _category.text.trim().toLowerCase();
    return c.isEmpty ? null : c;
  }

  String? get _nameOrNull {
    final n = _name.text.trim();
    return n.isEmpty ? null : n;
  }

  /// What differs from the saved rule, as the PATCH body (null clears).
  Map<String, Object?> _changes(CategoryRule r) => {
    if (_field != r.field) 'field': _field.wire,
    if (_op != r.op) 'op': _op.wire,
    if (_value.text.trim() != r.value) 'value': _value.text.trim(),
    if (_categoryOrNull != r.category) 'category': _categoryOrNull,
    if (_nameOrNull != r.merchantName) 'merchantName': _nameOrNull,
    if (_tagList.join('\u0000') != r.tags.join('\u0000')) 'tags': _tagList,
    if (_active != r.isActive) 'isActive': _active,
  };

  String? _validate() {
    final value = _value.text.trim();
    if (value.length < 2) return 'Type at least 2 letters to match on';
    if (value.length > 120) {
      return 'Keep the text to match under 120 characters';
    }
    final category = _categoryOrNull;
    final name = _nameOrNull;
    final tags = _tagList;
    final keepsAccount = widget.rule?.accountId != null;
    if (category == null && name == null && tags.isEmpty && !keepsAccount) {
      return 'Pick a category, give a clean name or add a tag';
    }
    if (category != null && category.length > 50) {
      return 'Keep the category under 50 characters';
    }
    if (name != null && name.length > 80) {
      return 'Keep the clean name under 80 characters';
    }
    if (tags.length > 10) return 'Use 10 tags at most';
    if (tags.any((t) => t.length > 40)) {
      return 'Keep each tag under 40 characters';
    }
    return null;
  }

  void _fail(String message) {
    Haptics.warn();
    setState(() {
      _phase = SavePhase.idle;
      _error = message;
      _shake++;
    });
  }

  String _messageFor(Object e) {
    if (isOldServer(e)) {
      return 'This server is too old to change rules. Update the server first.';
    }
    if (e is ApiException) {
      if (e.code == 'CONFLICT' && e.message.isEmpty) {
        return 'You already have a rule like this.';
      }
      return e.userMessage;
    }
    return 'Something went wrong. Try again.';
  }

  /// Show the check on the button for a beat, then close.
  Future<void> _finish(CategoryRule? saved) async {
    Haptics.success();
    SheetDiscardGuard.setDirty(context, false);
    setState(() => _phase = SavePhase.done);
    await Future<void>.delayed(
      Motion.of(context, const Duration(milliseconds: 420)),
    );
    if (mounted) Navigator.of(context).pop(saved);
  }

  Future<void> _save() async {
    final problem = _validate();
    if (problem != null) {
      _fail(problem);
      return;
    }
    final existing = widget.rule;
    if (existing != null && _changes(existing).isEmpty) {
      await _finish(existing);
      return;
    }
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    final notifier = ref.read(rulesProvider.notifier);
    final signature =
        '${_field.wire}|${_op.wire}|${_value.text.trim()}|$_categoryOrNull|$_nameOrNull|${_tagList.join(',')}|$_active';
    if (_keyFor != null && _keyFor != signature) _key = newIdempotencyKey();
    _keyFor = signature;
    try {
      final saved = existing == null
          ? await notifier.create(
              field: _field,
              value: _value.text.trim(),
              op: _op,
              category: _categoryOrNull,
              merchantName: _nameOrNull,
              tags: _tagList,
              key: _key,
            )
          : await notifier.edit(existing.id, _changes(existing), key: _key);
      if (mounted) await _finish(saved);
    } catch (e) {
      if (mounted) _fail(_messageFor(e));
    }
  }

  /// Deleting is undoable: the snackbar brings the rule back with the same
  /// settings, so there is no "are you sure" step.
  Future<void> _delete() async {
    final r = widget.rule!;
    final api = ref.read(rulesApiProvider);
    final container = ProviderScope.containerOf(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    try {
      await ref.read(rulesProvider.notifier).delete(r.id);
    } catch (e) {
      if (mounted) _fail(_messageFor(e));
      return;
    }
    Haptics.success();
    if (mounted) SheetDiscardGuard.setDirty(context, false);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text('Rule for "${r.value}" deleted'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => _undoDelete(r, api, container, messenger),
        ),
      ),
    );
    if (mounted) Navigator.of(context).pop();
  }

  static Future<void> _undoDelete(
    CategoryRule r,
    RulesApi api,
    ProviderContainer container,
    ScaffoldMessengerState messenger,
  ) async {
    try {
      await api.create(
        field: r.field,
        value: r.value,
        op: r.op,
        category: r.category,
        merchantName: r.merchantName,
        accountId: r.accountId,
        tags: r.tags,
        priority: r.priority,
        isActive: r.isActive,
        idempotencyKey: newIdempotencyKey(),
      );
      Haptics.success();
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text("Couldn't bring the rule back. Add it again."),
        ),
      );
    }
    container.invalidate(rulesProvider);
  }

  Future<void> _move(int delta) async {
    Haptics.select();
    try {
      await ref.read(rulesProvider.notifier).move(widget.rule!.id, delta);
    } catch (e) {
      if (mounted) _fail(_messageFor(e));
    }
  }

  void _pick(String category) {
    Haptics.select();
    setState(() {
      // Tapping the chosen one again takes the category off the rule.
      _category.text = _category.text.trim().toLowerCase() == category
          ? ''
          : category;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final typed = _category.text.trim().toLowerCase();
    final grid = [
      ...budgetCategories,
      if (typed.isNotEmpty && !budgetCategories.contains(typed)) typed,
    ];
    // Watched in both modes: the list is autoDispose, and a save writes through it.
    final list = ref.watch(rulesProvider).value;
    final at = _editing
        ? (list?.indexWhere((r) => r.id == widget.rule!.id) ?? -1)
        : -1;
    final probe = CategoryRule(
      id: '',
      field: _field,
      op: _op,
      value: _value.text.trim(),
    );

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: _editing ? 'Edit rule' : 'New rule',
            leading: SheetAction(
              'Cancel',
              onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
            ),
          ),
          Flexible(
            child: ScrollFade(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.gutter,
                  AppSpace.s,
                  AppSpace.gutter,
                  AppSpace.m,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpace.s),
                      child: Text('When a payment has', style: t.titleSmall),
                    ),
                    SegmentedPills<RuleField>(
                      values: RuleField.values,
                      labelOf: fieldLabel,
                      selected: _field,
                      onChanged: (f) {
                        if (_busy) return;
                        Haptics.select();
                        setState(() => _field = f);
                        _changed();
                      },
                    ),
                    const SizedBox(height: AppSpace.s),
                    SegmentedPills<RuleOp>(
                      values: RuleOp.values,
                      labelOf: (o) =>
                          o == RuleOp.contains ? 'Contains' : 'Is exactly',
                      selected: _op,
                      onChanged: (o) {
                        if (_busy) return;
                        Haptics.select();
                        setState(() => _op = o);
                        _changed();
                      },
                    ),
                    const SizedBox(height: AppSpace.m),
                    TextField(
                      key: const ValueKey('rule-value'),
                      controller: _value,
                      enabled: !_busy,
                      maxLength: 120,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: switch (_field) {
                          RuleField.merchant => 'Merchant text',
                          RuleField.upi => 'UPI id',
                          RuleField.text => 'Words in the message',
                        },
                        hintText: switch (_field) {
                          RuleField.merchant => 'swiggy',
                          RuleField.upi => 'shopname@okbank',
                          RuleField.text => 'electricity bill',
                        },
                        counterText: '',
                        fillColor: c.bg,
                      ),
                    ),
                    const SizedBox(height: AppSpace.s),
                    TextField(
                      key: const ValueKey('rule-sample'),
                      controller: _sample,
                      enabled: !_busy,
                      decoration: InputDecoration(
                        labelText: 'Try it on a sample',
                        hintText: 'SWIGGY ORDER 4821',
                        fillColor: c.bg,
                      ),
                    ),
                    AnimatedSize(
                      duration: Motion.of(context, Motion.base),
                      curve: Motion.settle,
                      alignment: Alignment.topCenter,
                      child: _sample.text.trim().isEmpty || probe.value.isEmpty
                          ? const SizedBox(width: double.infinity)
                          : _Probe(hit: probe.matches(_sample.text)),
                    ),
                    const SizedBox(height: AppSpace.l),
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpace.m),
                      child: Text('Then set', style: t.titleSmall),
                    ),
                    _CategoryGrid(
                      categories: grid,
                      selected: typed,
                      enabled: !_busy,
                      onPick: _pick,
                    ),
                    const SizedBox(height: AppSpace.m),
                    TextField(
                      key: const ValueKey('rule-category'),
                      controller: _category,
                      enabled: !_busy,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: 'Category',
                        hintText: 'Or type your own',
                        fillColor: c.bg,
                      ),
                    ),
                    const SizedBox(height: AppSpace.s),
                    TextField(
                      key: const ValueKey('rule-name'),
                      controller: _name,
                      enabled: !_busy,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: 'Clean name',
                        hintText: 'Swiggy',
                        fillColor: c.bg,
                      ),
                    ),
                    const SizedBox(height: AppSpace.s),
                    TextField(
                      key: const ValueKey('rule-tags'),
                      controller: _tags,
                      enabled: !_busy,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        labelText: 'Tags',
                        hintText: 'Separate with commas',
                        fillColor: c.bg,
                      ),
                    ),
                    if (_editing) ...[
                      const SizedBox(height: AppSpace.l),
                      GroupedSection(
                        children: [
                          ListRow(
                            title: 'Rule is on',
                            subtitle: 'Off keeps it but stops it running',
                            trailing: Switch(
                              value: _active,
                              onChanged: _busy
                                  ? null
                                  : (v) {
                                      setState(() => _active = v);
                                      _changed();
                                    },
                            ),
                          ),
                          if (at >= 0 && list!.length > 1)
                            ListRow(
                              title:
                                  'Runs ${ordinal(at + 1)} of ${list.length}',
                              subtitle: 'The first rule that matches wins',
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Run earlier',
                                    onPressed: _busy || at == 0
                                        ? null
                                        : () => _move(-1),
                                    icon: const Icon(
                                      LucideIcons.arrowUp,
                                      size: 20,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Run later',
                                    onPressed: _busy || at == list.length - 1
                                        ? null
                                        : () => _move(1),
                                    icon: const Icon(
                                      LucideIcons.arrowDown,
                                      size: 20,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                    AnimatedSize(
                      duration: Motion.of(context, Motion.base),
                      curve: Motion.settle,
                      alignment: Alignment.topCenter,
                      child: _error == null
                          ? const SizedBox(width: double.infinity)
                          : Padding(
                              padding: const EdgeInsets.only(top: AppSpace.m),
                              child: Shake(
                                trigger: _shake,
                                child: InlineMessage(
                                  message: _error!,
                                  icon: Icons.error_outline_rounded,
                                  warn: true,
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.gutter,
              AppSpace.s,
              AppSpace.gutter,
              AppSpace.s,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                ProgressButton(
                  label: _editing ? 'Save rule' : 'Add rule',
                  doneLabel: 'Saved',
                  phase: _phase,
                  onPressed: _save,
                ),
                if (_editing) ...[
                  const SizedBox(height: AppSpace.xs),
                  TextButton(
                    onPressed: _busy ? null : _delete,
                    style: TextButton.styleFrom(foregroundColor: c.expense),
                    child: const Text('Delete rule'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The answer to "try it on a sample": said in words with an icon, never
/// colour alone.
class _Probe extends StatelessWidget {
  const _Probe({required this.hit});
  final bool hit;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s),
      child: Semantics(
        liveRegion: true,
        container: true,
        child: Row(
          children: [
            Icon(
              hit ? LucideIcons.circleCheck : LucideIcons.circleSlash,
              size: 18,
              color: hit ? c.income : c.ink2,
            ),
            const SizedBox(width: AppSpace.s),
            Expanded(
              child: Text(
                hit
                    ? 'This rule would match that.'
                    : 'This rule would not match that.',
                style: t.bodyMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Four-across grid of category tiles. The chosen one lifts and gets a ring;
/// the press answers on touch-down. Tapping the chosen one clears it.
class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid({
    required this.categories,
    required this.selected,
    required this.enabled,
    required this.onPick,
  });
  final List<String> categories;
  final String selected;
  final bool enabled;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return LayoutBuilder(
      builder: (context, box) {
        const gap = AppSpace.s;
        final w = (box.maxWidth - gap * 3) / 4;
        return Wrap(
          spacing: gap,
          runSpacing: AppSpace.m,
          children: [
            for (final s in categories)
              SizedBox(
                key: ValueKey('cat-$s'),
                width: w,
                child: Semantics(
                  button: true,
                  selected: s == selected,
                  label: categoryLabel(s),
                  excludeSemantics: true,
                  onTap: enabled ? () => onPick(s) : null,
                  child: Pressable(
                    scale: 0.92,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: enabled ? () => onPick(s) : null,
                      child: Column(
                        children: [
                          AnimatedScale(
                            scale: s == selected ? 1.08 : 1,
                            duration: Motion.of(context, Motion.base),
                            curve: Motion.settle,
                            child: AnimatedContainer(
                              duration: Motion.of(context, Motion.base),
                              curve: Motion.settle,
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(
                                  52 * 0.32 + 3,
                                ),
                                border: Border.all(
                                  color: s == selected
                                      ? c.ink
                                      : Colors.transparent,
                                  width: 2,
                                ),
                              ),
                              child: CategoryTile(category: s, size: 46),
                            ),
                          ),
                          const SizedBox(height: AppSpace.xs),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              categoryLabel(s),
                              style: t.bodySmall?.copyWith(
                                color: s == selected ? c.ink : c.ink2,
                                fontWeight: s == selected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                              maxLines: 1,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

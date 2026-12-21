import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/categories_api.dart';
import '../../core/api/models.dart';
import '../../core/api/plan_api.dart' show Bucket;
import '../../core/api/uuid.dart';
import '../../core/categories.dart';
import '../../core/category_style.dart';
import '../../core/offline/pending_writes.dart';
import '../../core/offline/save_runner.dart';
import '../../core/realtime/realtime_dispatcher.dart';
import '../../core/offline/write_recorder.dart';
import '../../shared/haptics.dart';
import '../../shared/premium.dart';
import '../../shared/sheets.dart';
import '../../shared/async_view.dart';
import '../../shared/skeleton.dart';
import 'skeleton_group.dart';
import '../../shared/widgets/messages.dart';
import '../../shared/widgets/pills.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/section_widgets.dart' show FieldHeading;
import '../../shared/widgets/states.dart';
import '../../shared/widgets/tiles.dart';
import '../../theme/tokens.dart';
import '../accounts/account_style.dart' show accountSwatches;
import '../plan/plan_setup_widgets.dart' show BucketPicker;
import '../activity/txn_submit_button.dart';

/// Settings > Categories: the categories transactions are filed under (spending and income), add one, rename it,
/// change its icon and colour, archive it and bring it back. There is no delete: transactions keep pointing at a
/// category, so an unwanted one is archived (it leaves the pickers, its rows keep the name).
class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

/// [n] category rows: a 36 token, a name, the chevron.
List<SkeletonRowSpec> _rows(int n) => [
  for (var i = 0; i < n; i++) const SkeletonRowSpec('Groceries', chevron: true, iconSize: 36),
];

class _CategoriesScreenState extends ConsumerState<CategoriesScreen> {
  bool _showArchived = false;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(categoriesProvider);
    return DetailScaffold(
      title: 'Categories',
      onRefresh: () async {
        ref.invalidate(categoriesProvider);
        await ref.read(categoriesProvider.future).then<void>((_) {}).catchError((_) {});
      },
      actions: [
        RoundIconButton(
          tooltip: 'Add category',
          icon: LucideIcons.plus,
          onPressed: () {
            Haptics.select();
            showCategorySheet(context);
          },
        ),
      ],
      children: [
        AsyncView<List<Category>>(
          value: async,
          subject: 'your categories',
          onRetry: () => ref.invalidate(categoriesProvider),
          // Spending and Income, each a header and a card of rows, with the loaded list's gap between them.
          loading: SkeletonRegion(
            label: 'Loading categories',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SkeletonGroupedSection(headerTop: 0, headerText: 'Spending', rows: _rows(5)),
                SkeletonGroupedSection(headerText: 'Income', rows: _rows(2)),
              ],
            ),
          ),
          data: (value) => _Lists(
            categories: value,
            showArchived: _showArchived,
            onToggleArchived: () => setState(() => _showArchived = !_showArchived),
          ),
        ),
        const SizedBox(key: Key('categoriesEnd'), height: AppSpace.l),
      ],
    );
  }
}

class _Lists extends StatelessWidget {
  const _Lists({required this.categories, required this.showArchived, required this.onToggleArchived});
  final List<Category> categories;
  final bool showArchived;
  final VoidCallback onToggleArchived;

  Widget _row(BuildContext context, Category c) => ListRow(
    leading: CategoryTile.of(c, size: 36),
    title: c.name,
    subtitle: c.isArchived ? 'Archived' : null,
    chevron: true,
    onTap: () => showCategorySheet(context, category: c),
  );

  @override
  Widget build(BuildContext context) {
    final spending = pickableCategories(categories, 'expense');
    final income = pickableCategories(categories, 'income');
    final archived = categories.where((c) => c.isArchived).toList()..sort((a, b) => a.name.compareTo(b.name));
    if (categories.isEmpty) {
      return const EmptyState(icon: LucideIcons.shapes, title: 'No categories yet', message: 'Add one with the plus button.');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupedSection(headerTop: 0, header: 'Spending', children: [for (final c in spending) _row(context, c)]),
        GroupedSection(header: 'Income', children: [for (final c in income) _row(context, c)]),
        if (archived.isNotEmpty) ...[
          const SizedBox(height: AppSpace.l),
          GroupedSection(
            children: [
              ListRow(
                title: 'Archived categories',
                value: '${archived.length}',
                chevron: true,
                onTap: onToggleArchived,
              ),
              if (showArchived) for (final c in archived) _row(context, c),
            ],
          ),
        ],
      ],
    );
  }
}

/// Add a category, or edit one. True when something changed.
Future<bool?> showCategorySheet(BuildContext context, {Category? category}) => showAppSheet<bool>(
  context,
  guardDiscard: true,
  // Sized to its content (the pinned button right under the last field), scrolling only when it would not fit.
  detents: false,
  discardMessage: 'Your edits to this category will be lost.',
  builder: (_) => CategoryForm(category: category),
);

class CategoryForm extends ConsumerStatefulWidget {
  const CategoryForm({super.key, this.category});
  final Category? category;

  @override
  ConsumerState<CategoryForm> createState() => _CategoryFormState();
}

class _CategoryFormState extends ConsumerState<CategoryForm> {
  late final Category? c = widget.category;
  late final _name = TextEditingController(text: c?.name ?? '');
  late String _kind = c?.kind ?? 'expense';
  late String _icon = c?.icon ?? 'tag';
  late String _color = c?.color ?? 'graphite';
  // ADR 0036: need, want, savings, or null for not sorted. Spending categories only.
  late Bucket? _bucket = Bucket.parse(c?.bucket);
  SubmitPhase _phase = SubmitPhase.idle;
  String? _error;
  String _createId = newUuidV7();

  /// The id (and kind) of a create that timed out after it was sent: it may have landed, so the id is kept (audit D9).
  String? _unknownId;
  String? _unknownKind;
  String? _lastFingerprint;
  bool _slow = false;
  SaveOffline<Object?>? _offline;

  bool get _busy => _phase != SubmitPhase.idle;
  bool get _editing => c != null;
  bool get _archived => c?.isArchived ?? false;

  @override
  void initState() {
    super.initState();
    _name.addListener(_touched);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Map<String, Object?> _changes() {
    final out = <String, Object?>{};
    if (_name.text.trim() != c!.name) out['name'] = _name.text.trim();
    if (_icon != c!.icon) out['icon'] = _icon;
    if (_color != c!.color) out['color'] = _color;
    if (c!.kind == 'expense' && _bucket != Bucket.parse(c!.bucket)) out['bucket'] = _bucket?.wire;
    return out;
  }

  bool get _dirty => _editing ? _changes().isNotEmpty : _name.text.trim().isNotEmpty;

  void _touched() {
    if (!mounted) return;
    SheetDiscardGuard.setDirty(context, _dirty);
    setState(() => _error = null);
  }

  /// One write through the shared save helper (ticket 56): retries a weak connection with the same id, says "Weak
  /// connection, still saving…", catches every error and always resets the button. A create or rename that cannot
  /// reach the server can be kept for later ([queueable]).
  Future<void> _run(Future<void> Function() action, {bool queueable = false}) async {
    setState(() {
      _phase = SubmitPhase.busy;
      _error = null;
      _offline = null;
      _slow = false;
    });
    try {
      final result = await ref.read(saveRunnerProvider).run<Object?>(
        () async {
          await action();
          return null;
        },
        onSlow: () {
          if (mounted) setState(() => _slow = true);
        },
      );
      if (!mounted) return;
      switch (result) {
        case Saved<Object?>():
          Haptics.success();
          _unknownId = null;
          // Names show on Home, Budgets, Plan, Trends and Activity too.
          unawaited(ref.read(realtimeDispatcherProvider).afterWrite(const [Resource.categories]));
          SheetDiscardGuard.setDirty(context, false);
          setState(() => _phase = SubmitPhase.done);
          await Future<void>.delayed(doneHold(context));
          if (mounted) Navigator.of(context).pop(true);
        case SaveOffline<Object?>():
          Haptics.warn();
          if (!_editing && result.unknown) {
            _unknownId = _createId;
            _unknownKind = _kind;
          }
          setState(() {
            if (queueable) {
              _offline = result;
            } else {
              _error = "Couldn't reach the server. Check your connection and try again.";
            }
          });
        case SaveConflict<Object?>():
          Haptics.warn();
          unawaited(ref.read(realtimeDispatcherProvider).afterWrite(const [Resource.categories]));
          setState(() => _error = 'Changed on another device. Close this and open it again to see the latest values.');
        case SaveFailed<Object?>(:final error):
          Haptics.warn();
          setState(() {
            final e = error is ApiException ? error : null;
            // The API's own sentence for a name already used or the 200 category limit.
            _error = e != null && e.status == 409 && e.message.isNotEmpty ? e.message : result.message;
          });
      }
    } finally {
      if (mounted && _phase == SubmitPhase.busy) {
        setState(() {
          _phase = SubmitPhase.idle;
          _slow = false;
        });
      }
    }
  }

  Future<void> _queue() async {
    final offline = _offline;
    if (offline == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final name = _name.text.trim();
    await ref.read(pendingWritesProvider.notifier).add(
      kind: 'category',
      label: _editing ? 'Changes to $name' : 'New category $name',
      writes: [
        ...offline.writes,
        // After a try that may have landed with older values the create only answers that row: an edit with every
        // field follows it in the same entry (audit D9).
        if (!_editing && _unknownId == _createId)
          RecordedWrite(
            method: 'PATCH',
            path: '/api/categories/$_createId',
            body: {
              'name': name,
              'icon': _icon,
              'color': _color,
              if (_kind == 'expense') 'bucket': _bucket?.wire,
            },
          ),
      ],
    );
    if (!mounted) return;
    SheetDiscardGuard.setDirty(context, false);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text("Saved on this phone. It's sent when the connection is back.")));
    Navigator.of(context).pop(false);
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Give the category a name.');
      return;
    }
    final api = ref.read(categoriesApiProvider);
    if (_editing) {
      final changes = _changes();
      if (changes.isEmpty) {
        Navigator.of(context).pop(false);
        return;
      }
      await _run(() => api.update(c!.id, changes, baseUpdatedAt: c!.updatedAt), queueable: true);
      return;
    }
    final bucket = _kind == 'expense' ? _bucket : null;
    final f = '$_kind|$name|$_icon|$_color|${bucket?.wire}';
    if (f != _lastFingerprint) {
      _lastFingerprint = f;
      // After a try that may have landed the id stays (a new one could add the category twice); the kind cannot be
      // edited afterwards, so a changed kind starts over.
      if (_unknownId != _createId || _unknownKind != _kind) _createId = newUuidV7();
    }
    final amend = _unknownId == _createId;
    await _run(
      () async {
        final row = await api.create(id: _createId, kind: _kind, name: name, icon: _icon, color: _color, bucket: bucket);
        if (!amend) return;
        // The first try may have landed with the old values: the create answered that row, so put the new ones on it.
        final fix = <String, Object?>{
          if (row.name != name) 'name': name,
          if (row.icon != _icon) 'icon': _icon,
          if (row.color != _color) 'color': _color,
          if (_kind == 'expense' && Bucket.parse(row.bucket) != bucket) 'bucket': bucket?.wire,
        };
        if (fix.isNotEmpty) await api.update(row.id, fix, baseUpdatedAt: row.updatedAt);
      },
      queueable: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cc = context.colors;
    final t = Theme.of(context).textTheme;
    final tone = rowColorOf(_color);
    final canSave = !_busy && !_archived && (_editing ? _changes().isNotEmpty : _name.text.trim().isNotEmpty);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(
          title: _editing ? 'Edit category' : 'New category',
          leading: SheetAction('Cancel', onPressed: _busy ? null : () => Navigator.of(context).maybePop()),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, AppSpace.l),
            children: [
              Center(child: CategoryTile(category: _name.text, size: 64, icon: categoryIconOf(_icon), color: tone)),
              const SizedBox(height: AppSpace.m),
              if (_archived)
                const InlineMessage(message: 'This category is archived. Rows that use it keep its name. Restore it to pick it again.')
              else ...[
                TextField(
                  key: const Key('categoryName'),
                  controller: _name,
                  enabled: !_busy,
                  textCapitalization: TextCapitalization.sentences,
                  maxLength: categoryNameMax,
                  decoration: const InputDecoration(labelText: 'Name', counterText: ''),
                ),
                if (!_editing) ...[
                  const SizedBox(height: AppSpace.l),
                  const FieldHeading('Kind'),
                  SegmentedPills<String>(
                    values: const ['expense', 'income'],
                    labelOf: (k) => k == 'expense' ? 'Spending' : 'Income',
                    selected: _kind,
                    onChanged: (k) => setState(() => _kind = k),
                  ),
                ],
                if (_kind == 'expense') ...[
                  const SizedBox(height: AppSpace.l),
                  const FieldHeading('Counts as'),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: BucketPicker(
                      expand: true,
                      name: _name.text.trim().isEmpty ? 'Category' : _name.text.trim(),
                      bucket: _bucket,
                      enabled: !_busy,
                      onChanged: (b) {
                        setState(() => _bucket = b);
                        _touched();
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.s),
                    child: Text(
                      _bucket == null
                          ? 'Not sorted: counted as spent, left out of needs, wants and savings.'
                          : 'Its spending counts toward ${_bucket!.plural.toLowerCase()} in your plan.',
                      style: t.bodySmall?.copyWith(color: cc.ink2),
                    ),
                  ),
                ],
                const SizedBox(height: AppSpace.l),
                const FieldHeading('Icon'),
                _SpreadGrid(
                  children: [
                    for (final key in categoryIconKeys)
                      Semantics(
                        button: true,
                        selected: _icon == key,
                        label: key,
                        child: InkResponse(
                          radius: 24,
                          onTap: _busy
                              ? null
                              : () {
                                  Haptics.select();
                                  setState(() => _icon = key);
                                  _touched();
                                },
                          child: Container(
                            width: AppSizes.tapTarget,
                            height: AppSizes.tapTarget,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _icon == key ? tone.withValues(alpha: 0.2) : cc.card2,
                              border: Border.all(color: _icon == key ? tone : Colors.transparent, width: 2),
                            ),
                            child: Icon(categoryIconOf(key), size: 22, color: _icon == key ? tone : cc.ink2),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpace.l),
                const FieldHeading('Colour'),
                // Eight swatches as 4 x 2 on 48 dp targets, on the icon grid's columns (under icons 1 to 4).
                _SpreadGrid(
                  gridCount: categoryIconKeys.length,
                  rowLength: 4,
                  children: [
                    for (final w in accountSwatches)
                      Semantics(
                        button: true,
                        selected: _color == w.key,
                        label: w.name,
                        excludeSemantics: true,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _busy
                              ? null
                              : () {
                                  Haptics.select();
                                  setState(() => _color = w.key);
                                  _touched();
                                },
                          child: SizedBox(
                            width: AppSizes.tapTarget,
                            height: AppSizes.tapTarget,
                            child: Center(
                              child: Container(
                                width: _color == w.key ? 36 : 28,
                                height: _color == w.key ? 36 : 28,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: w.color,
                                  border: Border.all(color: _color == w.key ? cc.ink : Colors.transparent, width: 2.5),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                if (_editing) ...[
                  const SizedBox(height: AppSpace.l),
                  GroupedSection(
                    children: [
                      ListRow(
                        title: 'Archive category',
                        onTap: _busy
                            ? null
                            : () => _run(() => ref.read(categoriesApiProvider).update(c!.id, {'archived': true})),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.s),
                    child: Text(
                      'A category cannot be deleted: its transactions keep it. Archiving hides it from the pickers.',
                      style: t.bodySmall?.copyWith(color: cc.ink3),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
        PinnedActionBar(
          inSheet: true,
          actions: [
            if (_error != null) InlineMessage(warn: true, message: _error!),
            if (_offline != null)
              InlineMessage(
                key: const Key('saveOffline'),
                icon: LucideIcons.cloudOff,
                message: "You're offline. What you typed is still here.",
                action: TextButton(onPressed: _queue, child: const Text('Save when connection is back')),
              ),
            if (_archived)
              SheetPrimaryButton(
                label: 'Restore category',
                busyLabel: 'Restoring…',
                phase: _phase,
                onPressed: () => _run(() => ref.read(categoriesApiProvider).update(c!.id, {'archived': false})),
              )
            else
              SheetPrimaryButton(
                label: _offline != null ? 'Try again' : (_editing ? 'Save changes' : 'Add category'),
                busyLabel: _slow ? 'Weak connection, still saving…' : 'Saving…',
                phase: _phase,
                onPressed: canSave ? _save : null,
              ),
          ],
        ),
      ],
    );
  }
}


/// 48 dp targets in rows that run edge to edge: [columnsFor] columns with the leftover width spread between them, so
/// no row ends ragged and the last row is never a lone item (spacing re-audit R16). Rows are [AppSpace.s] apart.
/// A grid with [rowLength] set (the colour swatches) lays [children] out on the column grid of [gridCount] items (the
/// icons) but wraps after [rowLength] columns, so its columns line up under the icons' first columns.
class _SpreadGrid extends StatelessWidget {
  const _SpreadGrid({required this.children, this.gridCount, this.rowLength});
  final List<Widget> children;
  final int? gridCount;
  final int? rowLength;

  /// The column count for [count] 48 dp items in [width]: the most that fit (at least 4 while they fit), but a count
  /// that leaves a lone item on the last row, or a last row under half full, gives way to the next smaller one. 25
  /// icons: 5 x 5 at 360 and 390 dp.
  @visibleForTesting
  static int columnsFor(double width, int count) {
    const cell = AppSizes.tapTarget;
    final fit = ((width + AppSpace.s) / (cell + AppSpace.s)).floor().clamp(1, count);
    for (var c = fit; c >= 4; c--) {
      final rest = count % c;
      if (rest == 0 || rest * 2 >= c) return c;
    }
    return fit;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const cell = AppSizes.tapTarget;
      final n = columnsFor(box.maxWidth, gridCount ?? children.length);
      final gap = n > 1 ? math.max(AppSpace.s, (box.maxWidth - n * cell) / (n - 1) - 0.01) : 0.0;
      final per = math.min(rowLength ?? n, n);
      return Align(
        alignment: Alignment.centerLeft,
        child: SizedBox(
          width: per * cell + (per - 1) * gap + 0.02,
          child: Wrap(spacing: gap, runSpacing: AppSpace.s, children: children),
        ),
      );
    },
  );
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MaxLengthEnforcement;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/txn_extras.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheets.dart';
import '../../theme/tokens.dart';

/// One tag as a small pill. With [onRemove] it carries a cross (44 dp to hit).
class TagPill extends StatelessWidget {
  const TagPill({super.key, required this.tag, this.onRemove, this.onTap, this.selected = false});
  final String tag;
  final VoidCallback? onRemove;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final removable = onRemove != null;
    final fill = selected ? c.ink : c.card2;
    final ink = selected ? c.bg : c.ink;
    return Semantics(
      button: removable || onTap != null,
      label: removable ? 'Tag $tag. Remove' : (selected ? 'Tag $tag, selected' : 'Tag $tag'),
      excludeSemantics: true,
      onTap: removable ? onRemove : onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: removable
            ? () {
                Haptics.select();
                onRemove!();
              }
            : onTap == null
            ? null
            : () {
                Haptics.select();
                onTap!();
              },
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: removable || onTap != null ? AppSizes.tapTarget : 30),
          child: Center(
            widthFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(AppRadii.pill)),
              child: Padding(
                padding: EdgeInsets.fromLTRB(12, 6, removable ? 8 : 12, 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        tag,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodyMedium?.copyWith(color: ink, fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (removable) ...[
                      const SizedBox(width: 4),
                      Icon(LucideIcons.x, size: 14, color: ink),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A read-only run of tag pills.
class TagRow extends StatelessWidget {
  const TagRow({super.key, required this.tags});
  final List<String> tags;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: AppSpace.s,
    runSpacing: AppSpace.s,
    children: [for (final t in tags) TagPill(tag: t)],
  );
}

/// Add and remove a transaction's tags: the chosen ones as removable pills,
/// a text field (Enter or comma adds), and the person's most used tags to tap.
/// Limits (10 tags, 40 characters, no : or ;) are said in place, before any
/// request. Calls [onChanged] with the new list after every change.
class TagEditor extends ConsumerStatefulWidget {
  const TagEditor({super.key, required this.tags, required this.onChanged, this.enabled = true, this.autofocus = false});
  final List<String> tags;
  final ValueChanged<List<String>> onChanged;
  final bool enabled;
  final bool autofocus;

  @override
  ConsumerState<TagEditor> createState() => _TagEditorState();
}

class _TagEditorState extends ConsumerState<TagEditor> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  String? _problem;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(() {
      if (!mounted) return;
      // A comma ends a tag (also for several pasted at once).
      final v = _ctrl.text;
      if (v.contains(',')) {
        final parts = v.split(',');
        _addAll(parts.take(parts.length - 1));
        _ctrl.value = TextEditingValue(
          text: parts.last,
          selection: TextSelection.collapsed(offset: parts.last.length),
        );
      }
      setState(() => _problem = null);
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Adds each of [raws] that is allowed, in order, and reports once. The
  /// first one refused sets the message.
  void _addAll(Iterable<String> raws) {
    var next = widget.tags;
    String? problem;
    for (final raw in raws) {
      final tag = normaliseTag(raw);
      if (tag.isEmpty) continue;
      final p = tagProblem(tag, next);
      if (p != null) {
        problem ??= p;
        continue;
      }
      next = [...next, tag];
    }
    if (problem != null) {
      Haptics.warn();
      _problem = problem;
    }
    if (next.length != widget.tags.length) widget.onChanged(next);
  }

  void _add(String raw) {
    _addAll([raw]);
    if (mounted) setState(() {});
  }

  void _submit(String raw) {
    _add(raw);
    if (_problem == null) _ctrl.clear();
    if (widget.enabled) _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final typed = normaliseTag(_ctrl.text);
    final suggestions = [
      for (final s in ref.watch(tagSuggestionsProvider).value ?? const <String>[])
        if (!widget.tags.contains(s) && (typed.isEmpty || s.startsWith(typed))) s,
    ].take(8).toList();
    final full = widget.tags.length >= maxTags;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.tags.isNotEmpty) ...[
          AnimatedSize(
            duration: Motion.of(context, Motion.base),
            curve: Motion.settle,
            alignment: Alignment.topLeft,
            child: Wrap(
              spacing: AppSpace.s,
              children: [
                for (final tag in widget.tags)
                  TagPill(
                    key: ValueKey('tag-$tag'),
                    tag: tag,
                    onRemove: widget.enabled ? () => widget.onChanged([...widget.tags]..remove(tag)) : null,
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.xs),
        ],
        TextField(
          controller: _ctrl,
          focusNode: _focus,
          enabled: widget.enabled && !full,
          autofocus: widget.autofocus,
          maxLength: maxTagLength + 1,
          maxLengthEnforcement: MaxLengthEnforcement.none,
          textInputAction: TextInputAction.done,
          autocorrect: false,
          enableSuggestions: false,
          onSubmitted: _submit,
          decoration: InputDecoration(
            hintText: full ? 'Up to $maxTags tags' : 'Add a tag, like trip or work',
            prefixIcon: const Icon(LucideIcons.tag, size: 18),
            counterText: '',
            suffixIcon: typed.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Add tag',
                    icon: const Icon(LucideIcons.plus, size: 20),
                    onPressed: widget.enabled ? () => _submit(_ctrl.text) : null,
                  ),
          ),
        ),
        if (_problem != null || typed.length > maxTagLength)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.xs),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _problem ?? 'Tags can be up to $maxTagLength characters.',
                style: t.bodySmall?.copyWith(color: c.expense),
              ),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.xs),
            child: Text('${widget.tags.length} of $maxTags', style: t.bodySmall?.copyWith(color: c.ink3)),
          ),
        if (suggestions.isNotEmpty && widget.enabled && !full) ...[
          const SizedBox(height: AppSpace.s),
          Wrap(
            spacing: AppSpace.s,
            children: [for (final s in suggestions) TagPill(tag: s, onTap: () => _add(s))],
          ),
        ],
      ],
    );
  }
}

/// A sheet with the [TagEditor] and a Done button; returns the tags (null
/// when dismissed). Used from the add flow and the transaction detail.
Future<List<String>?> showTagsSheet(BuildContext context, List<String> initial, {Future<String?> Function(List<String>)? save}) {
  return showAppSheet<List<String>>(
    context,
    guardDiscard: true,
    builder: (_) => _TagsSheet(initial: initial, save: save),
  );
}

class _TagsSheet extends StatefulWidget {
  const _TagsSheet({required this.initial, this.save});
  final List<String> initial;

  /// When given, Done runs it (the request) and stays open showing the
  /// returned error text; null means saved.
  final Future<String?> Function(List<String>)? save;

  @override
  State<_TagsSheet> createState() => _TagsSheetState();
}

class _TagsSheetState extends State<_TagsSheet> {
  late List<String> _tags = [...widget.initial];
  bool _busy = false;
  String? _error;

  bool get _changed => _tags.join('\u0000') != widget.initial.join('\u0000');

  Future<void> _done() async {
    final save = widget.save;
    if (save == null || !_changed) {
      SheetDiscardGuard.setDirty(context, false);
      Navigator.of(context).pop(_tags);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await save(_tags);
    if (!mounted) return;
    if (err == null) {
      SheetDiscardGuard.setDirty(context, false);
      Navigator.of(context).pop(_tags);
    } else {
      setState(() {
        _busy = false;
        _error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(
          title: 'Tags',
          leading: SheetAction('Cancel', onPressed: _busy ? null : () => Navigator.of(context).maybePop()),
          trailing: SheetAction(_busy ? 'Saving…' : 'Done', strong: true, onPressed: _busy ? null : _done),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.fromLTRB(
              AppSpace.gutter,
              AppSpace.s,
              AppSpace.gutter,
              AppSpace.l + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              TagEditor(
                tags: _tags,
                enabled: !_busy,
                autofocus: true,
                onChanged: (v) {
                  setState(() => _tags = v);
                  SheetDiscardGuard.setDirty(context, _changed);
                },
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpace.m),
                Text(_error!, style: t.bodyMedium?.copyWith(color: c.expense)),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

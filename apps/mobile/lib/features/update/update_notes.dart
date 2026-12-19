import 'package:flutter/material.dart';

import '../../core/update_models.dart';
import '../../shared/haptics.dart';
import '../../shared/inline_link.dart';
import '../../theme/tokens.dart';
import 'change_notes.dart';

/// "What's new" in the update sheet: the headline and a few plain highlights, with the full notes behind "See all
/// changes". A server with no highlights gets a short preview of the notes with "Show more". The notes show in full,
/// inline, so the sheet's own list scrolls them.
const _previewLines = 4;

class UpdateNotes extends StatefulWidget {
  const UpdateNotes({super.key, required this.release});
  final AppRelease release;

  @override
  State<UpdateNotes> createState() => _UpdateNotesState();
}

class _UpdateNotesState extends State<UpdateNotes> {
  bool _open = false;

  void _toggle() {
    Haptics.select();
    setState(() => _open = !_open);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.release;
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final sections = parseChangeNotes(r.notes);
    final total = sections.fold<int>(0, (n, s) => n + s.items.length);
    final hasHighlights = r.highlights.isNotEmpty;
    final hasNotes = total > 0;
    final longNotes = total > _previewLines;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text("What's new", style: t.labelMedium?.copyWith(color: c.ink2))),
        if (r.headline.isNotEmpty) ...[
          const SizedBox(height: AppSpace.xs),
          Text(r.headline, style: t.titleMedium),
        ],
        if (hasHighlights) ...[
          const SizedBox(height: AppSpace.s),
          for (final h in r.highlights)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(child: Text('•', style: t.bodyMedium?.copyWith(color: c.ink2))),
                  const SizedBox(width: AppSpace.s),
                  Expanded(child: Text(h, style: t.bodyMedium)),
                ],
              ),
            ),
          if (r.moreCount > 0)
            Text(
              r.moreCount == 1 ? 'and 1 more change' : 'and ${r.moreCount} more changes',
              style: t.bodySmall?.copyWith(color: c.ink3),
            ),
        ],
        if (hasNotes && hasHighlights) ...[
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              style: inlineLinkStyle(context),
              onPressed: _toggle,
              child: Text(_open ? 'Hide all changes' : 'See all changes'),
            ),
          ),
          if (_open) _Notes(sections: sections),
        ] else if (hasNotes) ...[
          const SizedBox(height: AppSpace.s),
          _Notes(sections: sections, limit: _open ? null : _previewLines),
          if (longNotes)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(style: inlineLinkStyle(context), onPressed: _toggle, child: Text(_open ? 'Show less' : 'Show more')),
            ),
        ],
      ],
    );
  }
}

/// The parsed notes as titles and bullet rows. [limit] shows only that many lines (a preview); null shows all.
class _Notes extends StatelessWidget {
  const _Notes({required this.sections, this.limit});
  final List<ChangeSection> sections;
  final int? limit;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    var left = limit ?? 1 << 30;
    final children = <Widget>[];
    for (final s in sections) {
      if (left <= 0) break;
      final items = s.items.take(left).toList();
      left -= items.length;
      if (s.title.isNotEmpty) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s, bottom: AppSpace.xs),
            child: Semantics(header: true, child: Text(s.title, style: t.labelLarge)),
          ),
        );
      }
      for (final i in items) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (i.bullet) ...[
                  ExcludeSemantics(child: Text('•', style: t.bodyMedium?.copyWith(color: c.ink2))),
                  const SizedBox(width: AppSpace.s),
                ],
                Expanded(
                  child: Text(
                    i.text,
                    style: t.bodyMedium,
                    maxLines: limit == null ? null : 2,
                    overflow: limit == null ? null : TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        );
      }
    }
    return Semantics(
      container: true,
      label: 'All changes',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}

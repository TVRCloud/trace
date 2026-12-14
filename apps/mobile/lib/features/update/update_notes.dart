import 'package:flutter/material.dart';

import '../../core/update_models.dart';
import '../../shared/haptics.dart';
import '../../shared/widgets/messages.dart';
import '../../theme/tokens.dart';

/// "What's new" in the update sheet: the headline and a few plain highlights, with the full notes behind "See all
/// changes" in a height-capped scroll. A server with no highlights gets the notes themselves, capped, with "Show more".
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
    final scaler = MediaQuery.textScalerOf(context);
    final hasHighlights = r.highlights.isNotEmpty;
    final hasNotes = r.notes.isNotEmpty;
    final longNotes = r.notes.length > 140 || '\n'.allMatches(r.notes).length >= 3;
    // Heights follow the text size so a scaled-up sheet shows as much text as a normal one.
    final capped = scaler.scale(hasHighlights ? 220 : 120);
    final expanded = scaler.scale(hasHighlights ? 220 : 280);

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
              onPressed: _toggle,
              child: Text(_open ? 'Hide all changes' : 'See all changes'),
            ),
          ),
          if (_open)
            Semantics(
              label: 'All changes, scrollable',
              container: true,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: expanded),
                child: SingleChildScrollView(child: RawTextBlock(text: r.notes)),
              ),
            ),
        ] else if (hasNotes) ...[
          const SizedBox(height: AppSpace.s),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: _open ? expanded : capped),
            child: SingleChildScrollView(
              physics: _open ? null : const NeverScrollableScrollPhysics(),
              child: RawTextBlock(text: r.notes),
            ),
          ),
          if (longNotes)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(onPressed: _toggle, child: Text(_open ? 'Show less' : 'Show more')),
            ),
        ],
      ],
    );
  }
}

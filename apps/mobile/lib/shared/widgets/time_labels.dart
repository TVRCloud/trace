import 'package:flutter/material.dart';
import '../../core/dates.dart' show shortDay;
import '../../theme/tokens.dart';
import '../inline_link.dart';
import 'rows.dart';
import 'section_widgets.dart';

String relativeTime(DateTime t, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final d = n.difference(t);
  if (d.inSeconds < 45) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  if (d.inDays < 7) return '${d.inDays} d ago';
  return shortDay(t.toLocal(), now: n);
}

/// "Today" / "Yesterday" / "19 Nov" (year added when not this year): the app's one day format, see `shortDay`.
String dayLabel(DateTime t, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final local = t.toLocal();
  final day = DateTime(local.year, local.month, local.day);
  final today = DateTime(n.year, n.month, n.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  return shortDay(local, now: n);
}

/// Groups [items] (already newest first) into consecutive day buckets.
List<({String label, List<T> items})> groupByDay<T>(Iterable<T> items, DateTime Function(T) dateOf, {DateTime? now}) {
  final out = <({String label, List<T> items})>[];
  for (final it in items) {
    final label = dayLabel(dateOf(it), now: now);
    if (out.isNotEmpty && out.last.label == label) {
      out.last.items.add(it);
    } else {
      out.add((label: label, items: [it]));
    }
  }
  return out;
}

/// Day header above a group of rows, aligned with the group's text inset.
class DayHeader extends StatelessWidget {
  const DayHeader(this.label, {super.key, this.trailing, this.action, this.topPad = AppSpace.l});
  final String label;

  /// Space above the label (less for the first day, under Transactions' info line).
  final double topPad;

  /// A text action on the right (e.g. "Confirm all" on the first day), a `TextButton` styled with
  /// `inlineLinkStyle(context, edge: DayHeader.actionEdge(context))`: its last letter on the day totals' column beside
  /// the date, its first letter on the date's start when it drops under it at large text.
  final Widget? action;

  /// The [InlineLinkEdge] an [action] should use at the current text size.
  static InlineLinkEdge actionEdge(BuildContext context) =>
      stackSectionAction(context) ? InlineLinkEdge.start : InlineLinkEdge.end;

  /// Right-aligned note, e.g. the day's net amount.
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final style = GroupedSection.headerStyle(context);
    final title = Semantics(header: true, child: Text(label, style: style));
    final note = trailing == null
        ? null
        : Text(trailing!, style: style?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]));
    final padding = EdgeInsets.fromLTRB(AppSpace.gutter, topPad, AppSpace.gutter, AppSpace.s);
    if (action == null) {
      return Padding(
        padding: padding,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [Flexible(child: title), ?note],
        ),
      );
    }
    // [TapTargetLink]: the action is laid out at the date's height and keeps a 48 dp box for touch and TalkBack.
    final link = TapTargetLink(layoutHeight: stackSectionAction(context) ? SectionHeader.linkLineHeight(context) : 0, child: action!);
    return TouchSlop(
      child: Padding(
        padding: padding,
        child: stackSectionAction(context)
            // Large text: the action goes under the date, at its start, so neither word is split.
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [Flexible(child: title), ?note],
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    // The action's own style decides where its text starts: [actionEdge] gives the start edge here
                    // (no padding before the label), so the label lines up with the date for any inline link.
                    child: link,
                  ),
                ],
              )
            : Row(
                // Both ends may wrap at large text instead of overflowing the row.
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [Flexible(child: title), ?note, Flexible(child: link)],
              ),
      ),
    );
  }
}

/// [text] with every case-insensitive match of [query] set bold.
TextSpan highlightMatches(String text, String query, {TextStyle? style}) {
  final q = query.trim();
  if (q.isEmpty) return TextSpan(text: text, style: style);
  final lower = text.toLowerCase();
  final needle = q.toLowerCase();
  final spans = <TextSpan>[];
  var i = 0;
  while (true) {
    final at = lower.indexOf(needle, i);
    if (at < 0) {
      spans.add(TextSpan(text: text.substring(i)));
      break;
    }
    if (at > i) spans.add(TextSpan(text: text.substring(i, at)));
    spans.add(TextSpan(text: text.substring(at, at + needle.length), style: const TextStyle(fontWeight: FontWeight.w600)));
    i = at + needle.length;
  }
  return TextSpan(style: style, children: spans);
}

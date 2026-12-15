/// One line of release notes: a bullet or a plain paragraph.
class ChangeItem {
  const ChangeItem(this.text, {this.bullet = true});
  final String text;
  final bool bullet;
}

/// A titled group of lines ("Features"). [title] is empty for lines before the first heading.
class ChangeSection {
  const ChangeSection(this.title, this.items);
  final String title;
  final List<ChangeItem> items;
}

const _titles = {
  'features': 'Features',
  'bug fixes': 'Fixes',
  'performance improvements': 'Speed',
};

final _commitLink = RegExp(r'\s*\(\[(?:[0-9a-fA-F]{5,40}|#\d+)\]\([^)]*\)\)');
final _link = RegExp(r'\[([^\]]*)\]\([^)]*\)');
final _scope = RegExp(r'^\*\*[^*]*\*\*\s*');

String _clean(String raw) {
  var s = raw.replaceAll(_commitLink, '').replaceAllMapped(_link, (m) => m[1] ?? '').replaceFirst(_scope, '');
  s = s.replaceAll('**', '').trim();
  return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

/// Turns conventional-changelog markdown into plain sections: drops the `## [x.y.z](url) (date)` line, renames the
/// `###` headings, and strips commit links, other links, the `**scope:**` prefix and bold from bullets. Never throws;
/// empty input gives an empty list.
List<ChangeSection> parseChangeNotes(String notes) {
  final sections = <ChangeSection>[];
  var title = '';
  var items = <ChangeItem>[];
  void flush() {
    if (items.isNotEmpty) sections.add(ChangeSection(title, items));
    items = <ChangeItem>[];
  }

  for (final raw in notes.split(RegExp(r'\r?\n'))) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    if (line.startsWith('###')) {
      flush();
      final h = line.replaceFirst(RegExp(r'^#+\s*'), '').trim();
      title = _titles[h.toLowerCase()] ?? h;
    } else if (line.startsWith('#')) {
      continue;
    } else if (line.startsWith('* ') || line.startsWith('- ')) {
      final text = _clean(line.substring(2));
      if (text.isNotEmpty) items.add(ChangeItem(text));
    } else {
      final text = _clean(line);
      if (text.isNotEmpty) items.add(ChangeItem(text, bullet: false));
    }
  }
  flush();
  return sections;
}

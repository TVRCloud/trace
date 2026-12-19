import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// [line] with a trailing `//` comment dropped, ignoring `//` inside quotes ("https://...").
String codeOf(String line) {
  String? quote;
  for (var i = 0; i < line.length; i++) {
    final ch = line[i];
    if (quote != null) {
      if (ch == r'\') {
        i++;
      } else if (ch == quote) {
        quote = null;
      }
    } else if (ch == "'" || ch == '"') {
      quote = ch;
    } else if (ch == '/' && i + 1 < line.length && line[i + 1] == '/') {
      return line.substring(0, i);
    }
  }
  return line;
}

/// One icon family: Lucide. A Material `Icons.*` in `lib/` (comments dropped first) fails here.
void main() {
  test('codeOf keeps // inside a string and drops a real comment', () {
    expect(codeOf("final u = 'https://x.dev'; // Icons.add"), "final u = 'https://x.dev'; ");
    expect(codeOf("final s = 'Icons.add'; // note"), "final s = 'Icons.add'; ");
  });

  test('no Material Icons.* in lib', () {
    final material = RegExp(r'(?<![A-Za-z0-9_])Icons\.[A-Za-z_]');
    final hits = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart') || f.path.endsWith('.g.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (material.hasMatch(codeOf(lines[i]))) hits.add('${f.path}:${i + 1}: ${lines[i].trim()}');
      }
    }
    expect(hits, isEmpty, reason: 'Use LucideIcons.* (docs/design-system.md, one icon family):\n${hits.join('\n')}');
  });
}

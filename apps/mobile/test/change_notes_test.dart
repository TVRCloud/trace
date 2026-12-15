import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/features/update/change_notes.dart';

void main() {
  test('reads a real changelog entry', () {
    const raw = '''
## [0.31.0](https://github.com/TVRCloud/trace/compare/v0.30.0...v0.31.0) (2026-12-15)

### Features

* **mobile:** glass dock that shrinks while you scroll ([571ecea](https://github.com/TVRCloud/trace/commit/571ecea0f1))
''';
    final s = parseChangeNotes(raw);
    expect(s, hasLength(1));
    expect(s.single.title, 'Features');
    expect(s.single.items.single.text, 'Glass dock that shrinks while you scroll');
    expect(s.single.items.single.bullet, isTrue);
  });

  test('several sections get plain titles; unknown headings stay', () {
    final s = parseChangeNotes(
      '### Features\n* a one\n### Bug Fixes\n* b two\n### Performance Improvements\n- c\n### Reverts\n* d',
    );
    expect([for (final x in s) x.title], ['Features', 'Fixes', 'Speed', 'Reverts']);
    expect(s[2].items.single.text, 'C');
  });

  test('a bullet without a scope and a link in the middle of text', () {
    final s = parseChangeNotes('* see [the guide](https://x.dev/a) now ([#12](https://x.dev/pr/12))');
    expect(s.single.title, '');
    expect(s.single.items.single.text, 'See the guide now');
  });

  test('plain lines stay paragraphs', () {
    final s = parseChangeNotes('Faster Home.');
    expect(s.single.items.single.bullet, isFalse);
    expect(s.single.items.single.text, 'Faster Home.');
  });

  test('empty and garbage input never throw', () {
    expect(parseChangeNotes(''), isEmpty);
    expect(parseChangeNotes('\n  \n'), isEmpty);
    expect(parseChangeNotes('## [1.0.0](x)\n'), isEmpty);
    expect(() => parseChangeNotes('***\n* \n**:**\n[](\n###\n]((('), returnsNormally);
  });
}

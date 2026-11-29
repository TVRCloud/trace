import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Runs scripts/release_bump.sh, the rule the Release workflow uses to turn a
/// merged PR's title and labels into a version name.
Future<String> bump(String title, String current, {String labels = '', int count = 0}) async {
  final r = await Process.run('bash', ['scripts/release_bump.sh', title, labels, current, '$count']);
  expect(r.exitCode, 0, reason: '${r.stderr}');
  return (r.stdout as String).trim();
}

void main() {
  group('the title never picks major or minor', () {
    final cases = <(String, String)>[
      ('feat: app lock', 'build 1.3.0'),
      ('feat(update): in-app update', 'build 1.3.0'),
      ('feat!: redesign', 'build 1.3.0'),
      ('feat(api)!: needs a newer server', 'build 1.3.0'),
      ('fix: back button', 'build 1.3.0'),
      ('perf: faster home', 'build 1.3.0'),
      ('refactor: split providers', 'build 1.3.0'),
      ('FEAT: shouting still counts', 'build 1.3.0'),
      ('Update things', 'build 1.3.0'),
      ('wip: thing', 'build 1.3.0'),
    ];
    for (final (title, expected) in cases) {
      test('"$title" gives $expected', () async {
        expect(await bump(title, '1.3.0'), expected);
      });
    }
  });

  group('titles that skip the release', () {
    for (final title in [
      'docs: update readme',
      'chore: tidy',
      'ci: cache flutter',
      'test: more cases',
      'style: format',
      'build: bump gradle',
      'Docs(readme): case',
    ]) {
      test('"$title" gives none', () async {
        expect(await bump(title, '1.3.0'), 'none 1.3.0');
      });
    }
  });

  group('nine builds, then the patch number', () {
    test('under nine releases at this name it is a build', () async {
      expect(await bump('fix: x', '1.8.0', count: 0), 'build 1.8.0');
      expect(await bump('fix: x', '1.8.0', count: 8), 'build 1.8.0');
    });
    test('at nine or more it raises the patch number', () async {
      expect(await bump('fix: x', '1.8.0', count: 9), 'patch 1.8.1');
      expect(await bump('feat: x', '1.8.4', count: 12), 'patch 1.8.5');
    });
    test('skipped releases never count and never roll over', () async {
      expect(await bump('docs: x', '1.8.0', count: 9), 'none 1.8.0');
    });
    test('build-only also rolls over at nine', () async {
      expect(await bump('fix: x', '1.8.0', labels: 'build-only', count: 9), 'patch 1.8.1');
    });
  });

  group('labels', () {
    test('no-release beats everything', () async {
      expect(await bump('feat: x', '1.3.0', labels: 'no-release'), 'none 1.3.0');
      expect(await bump('feat: x', '1.3.0', labels: 'major, no-release'), 'none 1.3.0');
    });
    test('minor and major reset the lower numbers and ignore the count', () async {
      expect(await bump('feat: x', '1.3.7', labels: 'minor', count: 4), 'minor 1.4.0');
      expect(await bump('feat: x', '1.3.7', labels: 'major', count: 9), 'major 2.0.0');
    });
    test('a patch label forces a patch bump, also on a docs title', () async {
      expect(await bump('docs: x', '1.3.0', labels: 'patch'), 'patch 1.3.1');
    });
    test('build-only keeps the version name', () async {
      expect(await bump('fix: x', '1.3.0', labels: 'build-only'), 'build 1.3.0');
    });
    test('the highest wins when several are set, case does not matter', () async {
      expect(await bump('fix: x', '1.3.0', labels: 'patch,Minor'), 'minor 1.4.0');
      expect(await bump('fix: x', '1.3.0', labels: 'major,minor'), 'major 2.0.0');
    });
    test('other labels are ignored', () async {
      expect(await bump('feat: x', '1.3.0', labels: 'bug,enhancement'), 'build 1.3.0');
    });
  });

  group('bad input fails', () {
    test('a bad current version name', () async {
      final r = await Process.run('bash', ['scripts/release_bump.sh', 'feat: x', '', '1.3']);
      expect(r.exitCode, 2);
    });
    test('a bad release count', () async {
      final r = await Process.run('bash', ['scripts/release_bump.sh', 'feat: x', '', '1.3.0', 'many']);
      expect(r.exitCode, 2);
    });
  });
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/theme/app_theme.dart';

/// The folders the hand-set-type scan covers: all of `lib` (generated `*.g.dart` skipped, the theme excepted below).
const _scanned = ['lib'];

/// Where sizes, tracking and heavy weights live: the theme.
const _themeDir = 'lib/theme/';

/// Real sized pictures, not text roles. Path -> why.
const _allowedFontSize = {
  'lib/shared/widgets/tiles.dart': 'avatar initials sized to the circle',
  'lib/shared/profile_button.dart': 'avatar initial sized to the circle',
  'lib/features/home/account_card_art.dart': 'card network wordmark drawn as a picture (VISA, RuPay) at its own size',
};

/// Every `copyWith(` or `TextStyle(` whose own argument list (nested calls ignored) sets `color:` to `amber`, as
/// (line, call text). Spans lines; `//` comments are dropped first.
List<(int, String)> amberTextUses(String source) {
  final src = source.replaceAllMapped(RegExp(r'//[^\n]*'), (m) => ' ' * m.group(0)!.length);
  final out = <(int, String)>[];
  final color = RegExp(r'\bcolor:\s*[\w.]*\bamber\b');
  for (final open in RegExp(r'(copyWith|TextStyle)\(').allMatches(src)) {
    var depth = 1;
    var i = open.end;
    final own = StringBuffer();
    while (i < src.length && depth > 0) {
      final ch = src[i];
      if (ch == '(') depth++;
      if (ch == ')') depth--;
      if (depth == 1 && ch != ')') own.write(ch);
      i++;
    }
    if (color.hasMatch(own.toString())) {
      out.add((src.substring(0, open.start).split('\n').length, src.substring(open.start, i).replaceAll(RegExp(r'\s+'), ' ')));
    }
  }
  return out;
}

/// The type scale (docs/guidelines/design.md section 4, mobile). One scale: tracking 0 at 17 and below, a 12 floor,
/// weights 400, 500, 600; 600 is rationed (page title, page figures).
void main() {
  group('hand-set type outside the theme', () {
    final files = [
      for (final dir in _scanned)
        for (final f in Directory(dir).listSync(recursive: true).whereType<File>())
          if (f.path.endsWith('.dart') && !f.path.endsWith('.g.dart') && !f.path.startsWith(_themeDir)) f,
    ];

    List<String> find(bool Function(String line, String path) bad) {
      final out = <String>[];
      for (final f in files) {
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i];
          if (line.trimLeft().startsWith('//')) continue;
          if (bad(line, f.path)) out.add('${f.path}:${i + 1}: ${line.trim()}');
        }
      }
      return out;
    }

    test('scans something', () => expect(files, isNotEmpty));

    test('no fontSize: except the allowlisted pictures', () {
      expect(find((l, p) => l.contains('fontSize:') && !_allowedFontSize.containsKey(p)), isEmpty);
    });

    test('no letterSpacing:', () {
      expect(find((l, p) => l.contains('letterSpacing:')), isEmpty);
    });

    // `amber` is 3.99:1 on white: icons, dots and bars only. Words use `amberText` (test/contrast_test.dart).
    test('no amber as a text colour (use amberText)', () {
      final out = <String>[];
      for (final f in files) {
        for (final hit in amberTextUses(f.readAsStringSync())) {
          out.add('${f.path}:${hit.$1}: ${hit.$2}');
        }
      }
      expect(out, isEmpty);
    });

    test('the amber scan sees multi-line uses and lets amberText pass', () {
      expect(amberTextUses('final a = base.copyWith(\n  color: c.amber,\n);'), hasLength(1));
      expect(amberTextUses('const b = TextStyle(height: f(1), color: c.amber);'), hasLength(1));
      expect(amberTextUses('final c = t.copyWith(\n  fontWeight: FontWeight.w600,\n  color: colors.amber);'), hasLength(1));
      expect(amberTextUses('final d = t.copyWith(color: c.amberText);'), isEmpty);
      expect(amberTextUses('final e = Icon(Icons.add, color: c.amber);'), isEmpty);
      expect(amberTextUses('// t.copyWith(color: c.amber)'), isEmpty);
    });

    test('no FontWeight.w700 or w800', () {
      expect(find((l, p) => l.contains('FontWeight.w700') || l.contains('FontWeight.w800')), isEmpty);
    });
  });

  group('text theme', () {
    // role: (size, height, weight, tracking)
    const table = <String, (double, double, FontWeight, double)>{
      'displaySmall': (34, 1.1, FontWeight.w600, -0.4),
      'headlineSmall': (24, 1.2, FontWeight.w600, -0.3),
      'titleLarge': (20, 1.25, FontWeight.w500, -0.2),
      'titleMedium': (17, 1.3, FontWeight.w500, 0),
      'titleSmall': (15, 1.3, FontWeight.w500, 0),
      'bodyLarge': (16, 1.45, FontWeight.w400, 0),
      'bodyMedium': (15, 1.45, FontWeight.w400, 0),
      'labelLarge': (16, 1.25, FontWeight.w500, 0),
      'labelMedium': (13, 1.3, FontWeight.w500, 0),
      'bodySmall': (13, 1.4, FontWeight.w400, 0),
      'labelSmall': (12, 1.3, FontWeight.w500, 0),
    };

    Map<String, TextStyle?> roles(TextTheme t) => {
      'displayLarge': t.displayLarge,
      'displayMedium': t.displayMedium,
      'displaySmall': t.displaySmall,
      'headlineLarge': t.headlineLarge,
      'headlineMedium': t.headlineMedium,
      'headlineSmall': t.headlineSmall,
      'titleLarge': t.titleLarge,
      'titleMedium': t.titleMedium,
      'titleSmall': t.titleSmall,
      'bodyLarge': t.bodyLarge,
      'bodyMedium': t.bodyMedium,
      'bodySmall': t.bodySmall,
      'labelLarge': t.labelLarge,
      'labelMedium': t.labelMedium,
      'labelSmall': t.labelSmall,
    };

    for (final b in Brightness.values) {
      final t = buildTheme(b).textTheme;
      final all = roles(t);

      test('${b.name}: every role matches the table', () {
        for (final e in table.entries) {
          final s = all[e.key]!;
          final (size, height, weight, tracking) = e.value;
          expect(s.fontSize, size, reason: '${e.key} size');
          expect(s.height, height, reason: '${e.key} height');
          expect(s.fontWeight, weight, reason: '${e.key} weight');
          expect(s.letterSpacing, tracking, reason: '${e.key} tracking');
        }
      });

      test('${b.name}: all 15 roles are set; the unused four copy displaySmall', () {
        expect(all.length, 15);
        for (final e in all.entries) {
          expect(e.value?.fontSize, isNotNull, reason: e.key);
        }
        for (final k in ['displayLarge', 'displayMedium', 'headlineLarge', 'headlineMedium']) {
          expect(all[k]!.fontSize, t.displaySmall!.fontSize, reason: k);
          expect(all[k]!.fontWeight, t.displaySmall!.fontWeight, reason: k);
          expect(all[k]!.letterSpacing, t.displaySmall!.letterSpacing, reason: k);
        }
      });

      test('${b.name}: 12 floor, tracking 0 at 17 and below, Bricolage only from 24', () {
        for (final e in all.entries) {
          final s = e.value!;
          expect(s.fontSize!, greaterThanOrEqualTo(12), reason: '${e.key} floor');
          if (s.fontSize! <= 17) expect(s.letterSpacing ?? 0, 0, reason: '${e.key} tracking');
          if (s.fontSize! < 24) expect(s.fontFamily, kTextFamily, reason: '${e.key} family');
        }
      });

      test('${b.name}: no role is at 700 (Bricolage Bold is no longer bundled)', () {
        for (final e in all.entries) {
          expect(e.value!.fontWeight!.value, lessThan(700), reason: e.key);
        }
      });

      // Weight is hierarchy: 600 only on the page title (and its three unused copies) and headlineSmall, which is
      // Bricolage and ships no Medium file, so a 500 would fall back to 600 anyway.
      test('${b.name}: w600 only on the page title and headlineSmall', () {
        const allowed = {
          'displayLarge', 'displayMedium', 'displaySmall', 'headlineLarge', 'headlineMedium', 'headlineSmall',
        };
        for (final e in all.entries) {
          if (e.value!.fontWeight == FontWeight.w600) expect(allowed, contains(e.key), reason: e.key);
        }
      });
    }
  });

  group('MoneySize', () {
    const sizes = {
      MoneySize.home: (56.0, FontWeight.w600, -0.5),
      MoneySize.hero: (48.0, FontWeight.w600, -0.4),
      MoneySize.display: (40.0, FontWeight.w600, -0.2),
      MoneySize.large: (28.0, FontWeight.w600, -0.2),
      MoneySize.medium: (20.0, FontWeight.w500, 0.0),
      MoneySize.row: (16.0, FontWeight.w500, 0.0),
      MoneySize.small: (13.0, FontWeight.w500, 0.0),
    };

    test('covers every size and matches the table', () {
      expect(sizes.keys.toSet(), MoneySize.values.toSet());
      for (final e in sizes.entries) {
        final (size, weight, tracking) = e.value;
        expect(e.key.size, size, reason: e.key.name);
        expect(e.key.weight, weight, reason: e.key.name);
        expect(e.key.tracking, tracking, reason: e.key.name);
      }
    });

    test('w600 only on home, hero, display (and large: Bricolage, no Medium file)', () {
      const heavy = {MoneySize.home, MoneySize.hero, MoneySize.display, MoneySize.large};
      for (final m in MoneySize.values) {
        expect(m.weight == FontWeight.w600, heavy.contains(m), reason: m.name);
      }
    });

    test('every one is tabular, never above w600, at or above the 12 floor', () {
      for (final m in MoneySize.values) {
        final s = m.style(Colors.black);
        expect(s.fontFeatures, contains(const FontFeature.tabularFigures()), reason: m.name);
        expect(s.fontWeight!.value, lessThanOrEqualTo(600), reason: m.name);
        expect(s.fontSize!, greaterThanOrEqualTo(12), reason: m.name);
        if (m.size <= 17) expect(s.letterSpacing, 0, reason: m.name);
      }
    });

    test('a MoneySize at w700 would use Bricolage (Inter has no Bold file)', () {
      for (final m in MoneySize.values) {
        final s = m.style(Colors.black, weight: FontWeight.w700);
        if (m.size >= 28) expect(s.fontFamily, anyOf(kDisplayFamily, kHeroFamily), reason: m.name);
        // Below 24 a w700 figure would fall back to Inter Bold: none may be declared that heavy.
        expect(m.weight.value, lessThanOrEqualTo(600), reason: m.name);
      }
    });

    test('page figures are never smaller than the page title', () {
      final title = buildTheme(Brightness.light).textTheme.displaySmall!.fontSize!;
      expect(MoneySize.display.size, greaterThanOrEqualTo(title));
    });

    test('a row amount is the size and weight of a row title (audit T7)', () {
      final theme = buildTheme(Brightness.light).textTheme;
      expect(MoneySize.row.size, theme.bodyLarge!.fontSize);
      expect(MoneySize.row.size, 16);
    });
  });
}

import 'package:trace_money/theme/app_theme.dart';
import 'package:trace_money/theme/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'contrast_test.dart' show contrast;
import 'helpers/harness.dart';

/// The theme guard. A colour is only safe if the pair it is drawn as has been
/// checked in BOTH themes, so this file checks what actually reaches the
/// screen, not just the tokens:
///  1. every ColorScheme role pair (Material reads these when a widget has no
///     colour of its own),
///  2. every component theme's resolved text / icon colour on its surface,
///  3. real rendered widgets (snackbar, dialog, buttons), read back from the
///     widget tree.
///
/// Adding a themed widget? Add its pair here. A new Material default that
/// slips through shows up as a failure in one theme, not as a bug report.
void main() {
  // Audit S10: the last card ends one group gap (24) above the dock's top, not 16.
  test('dock clearance is dock height + dock bottom + AppSpace.l', () {
    expect(AppSpace.tabBarClearance, AppLayout.dockHeight + AppLayout.dockBottom + AppSpace.l);
    expect(AppSpace.tabBarClearance, 112);
  });

  const min = 4.5;

  void ok(String what, Color? fg, Color? bg, {double need = min}) {
    expect(fg, isNotNull, reason: '$what: foreground is not set (Material would pick its own)');
    expect(bg, isNotNull, reason: '$what: background is not set (Material would pick its own)');
    final r = contrast(fg!, Color.alphaBlend(bg!, bg));
    expect(r, greaterThanOrEqualTo(need), reason: '$what is ${r.toStringAsFixed(2)}:1, needs $need:1');
  }

  for (final b in Brightness.values) {
    final theme = buildTheme(b);
    final s = theme.colorScheme;
    final c = b == Brightness.light ? AppColors.light : AppColors.dark;
    final n = b.name;

    group('$n: ColorScheme pairs', () {
      final pairs = <String, (Color, Color)>{
        'onSurface on surface': (s.onSurface, s.surface),
        'onSurfaceVariant on surface': (s.onSurfaceVariant, s.surface),
        'onSurfaceVariant on surfaceContainerLow': (s.onSurfaceVariant, s.surfaceContainerLow),
        'onSurface on surfaceContainerHighest': (s.onSurface, s.surfaceContainerHighest),
        'onPrimary on primary': (s.onPrimary, s.primary),
        'onSecondary on secondary': (s.onSecondary, s.secondary),
        'onTertiary on tertiary': (s.onTertiary, s.tertiary),
        'onError on error': (s.onError, s.error),
        'onPrimaryContainer on primaryContainer': (s.onPrimaryContainer, s.primaryContainer),
        'onSecondaryContainer on secondaryContainer': (s.onSecondaryContainer, s.secondaryContainer),
        'onTertiaryContainer on tertiaryContainer': (s.onTertiaryContainer, s.tertiaryContainer),
        'onErrorContainer on errorContainer': (s.onErrorContainer, s.errorContainer),
        'onInverseSurface on inverseSurface': (s.onInverseSurface, s.inverseSurface),
        // Material draws snackbar actions in inversePrimary.
        'inversePrimary on inverseSurface': (s.inversePrimary, s.inverseSurface),
      };
      for (final e in pairs.entries) {
        test(e.key, () => ok(e.key, e.value.$1, e.value.$2));
      }
    });

    group('$n: component themes', () {
      test('snackbar message, action and close icon sit on the toast surface', () {
        final t = theme.snackBarTheme;
        ok('message', t.contentTextStyle?.color, t.backgroundColor);
        ok('action', t.actionTextColor, t.backgroundColor);
        ok('close icon', t.closeIconColor, t.backgroundColor);
      });

      test('text buttons are readable on bg, card and card2', () {
        final fg = theme.textButtonTheme.style?.foregroundColor?.resolve({});
        for (final (name, surface) in [('bg', c.bg), ('card', c.card), ('card2', c.card2)]) {
          ok('text button on $name', fg, surface);
        }
      });

      test('outlined button label on its own fill', () {
        final st = theme.outlinedButtonTheme.style!;
        ok('outlined', st.foregroundColor?.resolve({}), st.backgroundColor?.resolve({}));
      });

      test('filled button label on its fill', () {
        final st = theme.filledButtonTheme.style!;
        ok('filled', st.foregroundColor?.resolve({}), st.backgroundColor?.resolve({}));
      });

      test('dialog, sheet and list text on card', () {
        ok('dialog title', theme.textTheme.titleLarge?.color, theme.dialogTheme.backgroundColor);
        ok('dialog body', theme.textTheme.bodyMedium?.color, theme.dialogTheme.backgroundColor);
        ok('sheet title', theme.textTheme.titleMedium?.color, theme.bottomSheetTheme.backgroundColor);
        ok('list title', theme.listTileTheme.titleTextStyle?.color, c.card);
        ok('list subtitle', theme.listTileTheme.subtitleTextStyle?.color, c.card);
        ok('list icon', theme.listTileTheme.iconColor, c.card, need: 3);
      });

      test('input label, hint and error on the field fill', () {
        final d = theme.inputDecorationTheme;
        ok('label', d.labelStyle?.color, d.fillColor);
        ok('floating label', d.floatingLabelStyle?.color, d.fillColor);
        ok('error', s.error, d.fillColor);
      });

      test('chip label on chip surface', () {
        ok('chip', theme.chipTheme.labelStyle?.color, c.card);
        ok('chip on bg', theme.chipTheme.labelStyle?.color, c.bg);
      });

      test('text on every surface it can sit on', () {
        for (final (name, surface) in [('bg', c.bg), ('card', c.card), ('card2', c.card2)]) {
          ok('ink on $name', c.ink, surface);
          ok('ink2 on $name', c.ink2, surface);
          ok('ink3 on $name', c.ink3, surface);
          ok('link on $name', c.link, surface);
        }
        ok('toast action on toast', c.toastAction, c.toast);
        ok('onToast on toast', c.onToast, c.toast);
      });
    });

    // The failure that started this: Undo drawn white on a white bar in dark.
    // Read the colours off a real rendered snackbar, not off the theme.
    group('$n: rendered', () {
      testWidgets('snackbar message and Undo are readable', (tester) async {
        usePhone(tester);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: const Text('Confirmed Swiggy'), action: SnackBarAction(label: 'Undo', onPressed: () {})),
                  ),
                  child: const Text('go'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('go'));
        await tester.pumpAndSettle();
        final bar = tester.widget<Material>(find.descendant(of: find.byType(SnackBar), matching: find.byType(Material)).first);
        final undo = tester.widget<TextButton>(find.descendant(of: find.byType(SnackBarAction), matching: find.byType(TextButton)));
        ok('rendered Undo', undo.style?.foregroundColor?.resolve({}), bar.color);
        final message = tester.widget<Text>(find.text('Confirmed Swiggy'));
        ok('rendered message', message.style?.color ?? DefaultTextStyle.of(tester.element(find.text('Confirmed Swiggy'))).style.color, bar.color);
      });

      testWidgets('dialog actions are readable on the dialog', (tester) async {
        usePhone(tester);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: const Scaffold(
              body: AlertDialog(
                title: Text('Discard changes?'),
                content: Text('Your edits will be lost.'),
                actions: [TextButton(onPressed: null, child: Text('Cancel')), TextButton(onPressed: _noop, child: Text('Discard'))],
              ),
            ),
          ),
        );
        final dialog = tester.widget<Material>(find.descendant(of: find.byType(AlertDialog), matching: find.byType(Material)).first);
        final live = tester.widgetList<TextButton>(find.byType(TextButton)).last;
        final fg = live.style?.foregroundColor?.resolve({}) ?? theme.textButtonTheme.style?.foregroundColor?.resolve({});
        ok('rendered dialog action', fg, dialog.color);
      });
    });
  }
}

void _noop() {}

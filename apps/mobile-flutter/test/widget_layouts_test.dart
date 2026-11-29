import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// A widget layout is inflated by the launcher through RemoteViews, which refuses any view class outside a short
/// list ("Class not allowed to be inflated android.view.View"). The launcher then says "Couldn't add widget".
/// This keeps a plain `<View>` (or any other class off the list) out of the widget layouts.
const _allowed = {
  'FrameLayout',
  'LinearLayout',
  'RelativeLayout',
  'GridLayout',
  'AnalogClock',
  'Button',
  'Chronometer',
  'ImageButton',
  'ImageView',
  'ProgressBar',
  'TextView',
  'ViewFlipper',
  'ListView',
  'GridView',
  'StackView',
  'AdapterViewFlipper',
  'TextClock',
};

void main() {
  munshiWidgetTests();
  const res = 'android/app/src/main/res';
  final layouts =
      Directory('$res/layout')
          .listSync()
          .whereType<File>()
          .where((f) => RegExp(r'widget_\w+\.xml$').hasMatch(f.path))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  test('there are widget layouts to check', () {
    expect(layouts, isNotEmpty);
  });

  for (final file in layouts) {
    test(
      '${file.uri.pathSegments.last} only uses view classes a widget may inflate',
      () {
        final xml = file.readAsStringSync().replaceAll(
          RegExp(r'<!--.*?-->', dotAll: true),
          '',
        );
        final tags = RegExp(r'<([A-Za-z][\w.]*)')
            .allMatches(xml)
            .map((m) => m.group(1)!)
            .toSet();
        expect(tags, isNotEmpty);
        expect(tags.difference(_allowed), isEmpty);
      },
    );
  }

  test(
    'every layout a widget info file names is one of the checked layouts',
    () {
      final checked = layouts
          .map((f) => f.uri.pathSegments.last.replaceAll('.xml', ''))
          .toSet();
      final infos = Directory('$res/xml')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('_info.xml'));
      for (final info in infos) {
        final refs = RegExp(r'@layout/(\w+)')
            .allMatches(info.readAsStringSync())
            .map((m) => m.group(1)!);
        for (final ref in refs) {
          expect(
            checked,
            contains(ref),
            reason: '${info.path} uses @layout/$ref',
          );
        }
      }
    },
  );

  group('every widget is its own receiver with a complete picker entry', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final receivers = RegExp(r'<receiver\s[^>]*?android:name="\.widget\.(\w+)"[^>]*?>(.*?)</receiver>', dotAll: true)
        .allMatches(manifest)
        .toList();

    test('five widgets are registered, each with its own provider file', () {
      expect(receivers.map((m) => m.group(1)).toSet(), {
        'ExpenseWidgetProvider',
        'QuickAddWidgetProvider',
        'RecentWidgetProvider',
        'MonthWidgetProvider',
        'MunshiWidgetProvider',
      });
      final infos = receivers
          .map((m) => RegExp(r'android:resource="@xml/(\w+)"').firstMatch(m.group(2)!)!.group(1)!)
          .toSet();
      expect(infos, hasLength(receivers.length));
    });

    test('labels differ, so the picker lists each widget by its own name', () {
      final labels = RegExp(r'<receiver\s[^>]*?\.widget\.\w+"[^>]*?android:label="([^"]+)"', dotAll: true)
          .allMatches(manifest)
          .map((m) => m.group(1))
          .toList();
      expect(labels.toSet(), hasLength(labels.length));
    });

    for (final m in receivers) {
      final info = RegExp(r'android:resource="@xml/(\w+)"').firstMatch(m.group(2)!)!.group(1)!;
      test('$info names a size, resize mode, preview, description and the home screen', () {
        final xml = File('$res/xml/$info.xml').readAsStringSync();
        for (final attr in [
          'targetCellWidth',
          'targetCellHeight',
          'minResizeWidth',
          'minResizeHeight',
          'resizeMode',
          'updatePeriodMillis',
          'initialLayout',
          'previewImage',
          'previewLayout',
          'description',
          'widgetCategory',
        ]) {
          expect(xml, contains('android:$attr='), reason: '$info lacks $attr');
        }
        expect(xml, contains('android:widgetCategory="home_screen"'));
        final period = int.parse(RegExp(r'updatePeriodMillis="(\d+)"').firstMatch(xml)!.group(1)!);
        expect(period == 0 || period >= 1800000, isTrue, reason: 'the platform ignores less than 30 minutes');
      });
    }

    test('the Spent list service can be bound by the system only', () {
      final service = RegExp(r'<service\s[^>]*?MonthWidgetService[^>]*?/>', dotAll: true).firstMatch(manifest)!.group(0)!;
      expect(service, contains('android:permission="android.permission.BIND_REMOTEVIEWS"'));
      expect(service, contains('android:exported="false"'));
    });

    test('the list service can be bound by the system only', () {
      final service = RegExp(r'<service\s[^>]*?RecentWidgetService[^>]*?/>', dotAll: true).firstMatch(manifest)!.group(0)!;
      expect(service, contains('android:permission="android.permission.BIND_REMOTEVIEWS"'));
      expect(service, contains('android:exported="false"'));
    });
  });

  group('widget resources follow the rules', () {
    final files = [
      ...Directory('$res/layout').listSync().whereType<File>().where((f) => f.path.contains('widget_')),
      ...Directory('$res/drawable').listSync().whereType<File>().where((f) => f.path.contains('widget_') && f.path.endsWith('.xml')),
    ];

    test('no raw colour outside widget_colors.xml (they mirror tokens and have night values)', () {
      for (final f in files) {
        final xml = f.readAsStringSync().replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');
        expect(RegExp(r'#[0-9A-Fa-f]{3,8}\b').hasMatch(xml), isFalse, reason: f.path);
      }
    });

    test('quick add buttons are at least 48dp tall and say what they do', () {
      final xml = File('$res/layout/widget_quick_add.xml').readAsStringSync();
      for (final id in ['widget_qa_expense', 'widget_qa_income', 'widget_qa_transfer']) {
        final block = RegExp('<LinearLayout[^>]*?@\\+id/$id"[^>]*?>', dotAll: true).firstMatch(xml)!.group(0)!;
        expect(block, contains('android:contentDescription='), reason: id);
        expect(block, contains('android:minHeight="48dp"'), reason: id);
      }
    });

    test('the round quick add buttons are 48dp touch targets and say what they do', () {
      final xml = File('$res/layout/widget_quick_add.xml').readAsStringSync();
      for (final id in ['widget_qac_expense', 'widget_qac_income', 'widget_qac_transfer']) {
        final block = RegExp('<FrameLayout[^>]*?@\\+id/$id"[^>]*?>', dotAll: true).firstMatch(xml)!.group(0)!;
        expect(block, contains('android:contentDescription='), reason: id);
        expect(block, contains('android:minHeight="48dp"'), reason: id);
      }
    });

    test('Left today keeps a 48dp Add target and every widget default is small', () {
      expect(File('$res/layout/widget_4x1.xml').readAsStringSync(), contains('android:layout_width="48dp"'));
      final sizes = {
        'expense_widget_info': (2, 1),
        'quick_add_widget_info': (3, 1),
        'month_widget_info': (2, 1),
        'recent_widget_info': (2, 2),
        'munshi_widget_info': (2, 1),
      };
      sizes.forEach((info, cells) {
        final xml = File('$res/xml/$info.xml').readAsStringSync();
        expect(xml, contains('android:targetCellWidth="${cells.$1}"'), reason: info);
        expect(xml, contains('android:targetCellHeight="${cells.$2}"'), reason: info);
      });
    });

    test('the list rows and the header add button are 48dp touch targets with descriptions', () {
      final row = File('$res/layout/widget_recent_row.xml').readAsStringSync();
      expect(row, contains('android:minHeight="48dp"'));
      final list = File('$res/layout/widget_recent.xml').readAsStringSync();
      expect(RegExp(r'widget_recent_add"[^>]*?layout_width="48dp"[^>]*?layout_height="48dp"[^>]*?contentDescription', dotAll: true).hasMatch(list), isTrue);
    });

    test('no widget code reads a colour at draw time (it would stay as it was after a light or dark switch)', () {
    final dir = Directory('android/app/src/main/kotlin/app/trace/money/widget');
    for (final f in dir.listSync().whereType<File>().where((f) => f.path.endsWith('.kt') && !f.path.endsWith('.g.kt'))) {
      final code = f.readAsStringSync();
      expect(code.contains('getColor('), isFalse, reason: f.path);
      expect(code.contains('setTextColor('), isFalse, reason: f.path);
    }
  });

  test('a launcher before Android 12 gets a corner radius, Android 12 and later the system one', () {
      expect(File('$res/values/widget_dimens.xml').readAsStringSync(), contains('name="widget_corner"'));
      final v31 = File('$res/values-v31/widget_dimens.xml').readAsStringSync();
      expect(v31, contains('@android:dimen/system_app_widget_background_radius'));
      expect(v31, contains('@android:dimen/system_app_widget_inner_radius'));
    });
  });

  group('stretching a widget uses the room', () {
    String info(String name) => File('$res/xml/$name.xml').readAsStringSync();

    test('Spent has no maximum size: its largest layout fills any height with a list', () {
      final xml = info('month_widget_info');
      expect(xml, isNot(contains('maxResizeWidth')));
      expect(xml, isNot(contains('maxResizeHeight')));
      expect(xml, contains('android:resizeMode="horizontal|vertical"'));
    });

    test('the widgets with nothing more to show cannot be stretched into empty space', () {
      expect(info('expense_widget_info'), allOf(contains('maxResizeWidth='), contains('maxResizeHeight=')));
      expect(info('quick_add_widget_info'), contains('maxResizeWidth='));
      expect(info('quick_add_widget_info'), isNot(contains('vertical')));
      expect(info('recent_widget_info'), contains('maxResizeHeight='));
      expect(info('munshi_widget_info'), contains('maxResizeWidth='));
      expect(info('munshi_widget_info'), isNot(contains('vertical')));
    });

    final layouts = ['widget_month_tall', 'widget_month_wide', 'widget_month_full'];

    for (final name in layouts) {
      test('$name is top-aligned (spare height is spare, never a centred gap) and carries the launch id', () {
        final xml = File('$res/layout/$name.xml').readAsStringSync().replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');
        final root = RegExp(r'<LinearLayout[^>]*?>', dotAll: true).firstMatch(xml)!.group(0)!;
        expect(root, isNot(contains('android:gravity=')));
        expect(root, contains('android:id="@android:id/background"'));
        for (final id in ['widget_month_caption', 'widget_month_figure', 'widget_month_note', 'widget_month_left', 'widget_month_left_line']) {
          expect(xml, contains('@+id/$id"'), reason: '$name lacks $id');
        }
      });
    }

    test('the stacked layouts have row slots for the expenses and the wide one a strip that takes the spare height', () {
      for (final name in ['widget_month_tall', 'widget_month_wide']) {
        final xml = File('$res/layout/$name.xml').readAsStringSync();
        expect(xml, contains('@+id/widget_month_row2_amount"'), reason: name);
        expect(xml, contains('@+id/widget_month_rows_message"'), reason: name);
      }
      final wide = File('$res/layout/widget_month_wide.xml').readAsStringSync();
      expect(RegExp(r'widget_month_week"[^>]*?layout_height="0dp"[^>]*?layout_weight="1"', dotAll: true).hasMatch(wide), isTrue);
    });

    test('the largest layout has the three add buttons as 48dp targets that say what they do, and a scrolling list', () {
      final xml = File('$res/layout/widget_month_full.xml').readAsStringSync();
      for (final id in [
        'widget_month_qa_expense',
        'widget_month_qa_income',
        'widget_month_qa_transfer',
        'widget_month_qai_expense',
        'widget_month_qai_income',
        'widget_month_qai_transfer',
      ]) {
        final block = RegExp('<(?:Linear|Frame)Layout[^>]*?@\\+id/$id"[^>]*?>', dotAll: true).firstMatch(xml)!.group(0)!;
        expect(block, contains('android:contentDescription='), reason: id);
        expect(block, contains('android:layout_height="48dp"'), reason: id);
      }
      expect(RegExp(r'<ListView[^>]*?widget_month_list"[^>]*?layout_height="0dp"[^>]*?layout_weight="1"', dotAll: true).hasMatch(xml), isTrue);
      final row = File('$res/layout/widget_month_list_row.xml').readAsStringSync();
      expect(row, contains('android:minHeight="48dp"'));
    });

    test('every id the Spent provider sets exists in the layouts that use it (a missing id is a silent no-op)', () {
      final code = File('android/app/src/main/kotlin/app/trace/money/widget/MonthWidgetProvider.kt').readAsStringSync();
      final ids = RegExp(r'R\.id\.(widget_month_\w+)').allMatches(code).map((m) => m.group(1)!).toSet();
      expect(ids, isNotEmpty);
      final full = File('$res/layout/widget_month_full.xml').readAsStringSync();
      final stacked = ['widget_month_tall', 'widget_month_wide'].map((n) => File('$res/layout/$n.xml').readAsStringSync()).join();
      const fullOnly = {'widget_month_list', 'widget_month_qa_chips', 'widget_month_qa_icons'};
      const stackedOnly = {'widget_month_rows'};
      for (final id in ids) {
        final present = full.contains('@+id/$id"') || stacked.contains('@+id/$id"') || File('$res/layout/widget_month.xml').readAsStringSync().contains('@+id/$id"');
        expect(present, isTrue, reason: '$id is set in code but is in no layout');
      }
      for (final id in fullOnly) {
        expect(full, contains('@+id/$id"'));
      }
      for (final id in stackedOnly) {
        expect(stacked, contains('@+id/$id"'));
      }
      for (final id in ids.where((i) => i.startsWith('widget_month_qa') || i.startsWith('widget_month_qai'))) {
        expect(full, contains('@+id/$id"'), reason: id);
      }
    });

    test('the strip bars are level lists in widget colours only, today in the accent', () {
      final past = File('$res/drawable/widget_week_bar.xml').readAsStringSync();
      final today = File('$res/drawable/widget_week_bar_today.xml').readAsStringSync();
      expect(past, contains('@color/widget_ink2'));
      expect(today, contains('@color/widget_accent'));
      for (final xml in [past, today]) {
        for (var level = 0; level <= 10; level++) {
          expect(xml, contains('android:minLevel="$level"'));
        }
      }
    });
  });
}

// Munshi's widget opens a floating window over the home screen, not the app.
void munshiWidgetTests() {
  const res = 'android/app/src/main/res';
  group('the Munshi widget opens a window, not the app', () {
    test('its tap goes to the floating window activity, never MainActivity', () {
      final intents = File('android/app/src/main/kotlin/app/trace/money/widget/WidgetIntents.kt').readAsStringSync();
      final provider = File('android/app/src/main/kotlin/app/trace/money/widget/MunshiWidgetProvider.kt').readAsStringSync();
      expect(provider, contains('openMunshiWindow'));
      expect(provider, isNot(contains('MainActivity')));
      expect(intents, contains('MunshiQuickActivity::class.java'));
    });

    test('the window is private, out of Recents and transparent', () {
      final m = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      final a = RegExp(r'<activity\s[^>]*?\.MunshiQuickActivity"[^>]*?>', dotAll: true).firstMatch(m)!.group(0)!;
      expect(a, contains('android:exported="false"'));
      expect(a, contains('android:excludeFromRecents="true"'));
      expect(a, contains('@style/QuickTheme'));
      expect(File('$res/values/styles.xml').readAsStringSync(), contains('windowIsTranslucent'));
    });

    test('the window closes when it stops being visible, so it never shows unlocked after a screen off', () {
      final k = File('android/app/src/main/kotlin/app/trace/money/MunshiQuickActivity.kt').readAsStringSync();
      expect(k, contains('override fun onStop()'));
      expect(k, contains('finish()'));
    });

    test('it shows no number and has a 48dp tap target with a description', () {
      final xml = File('$res/layout/widget_munshi.xml').readAsStringSync();
      expect(xml, contains('android:contentDescription='));
      expect(xml, contains('android:minHeight="48dp"'));
      expect(xml, isNot(contains('₹')));
    });
  });
}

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
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    final receivers = RegExp(
      r'<receiver\s[^>]*?android:name="\.widget\.(\w+)"[^>]*?>(.*?)</receiver>',
      dotAll: true,
    ).allMatches(manifest).toList();

    test('two widgets are registered (Quick add, Recent activity), each with its own provider file', () {
      expect(receivers.map((m) => m.group(1)).toSet(), {
        'QuickAddWidgetProvider',
        'RecentWidgetProvider',
      });
      final infos = receivers
          .map(
            (m) =>
                RegExp(r'android:resource="@xml/(\w+)"')
                    .firstMatch(m.group(2)!)!
                    .group(1)!,
          )
          .toSet();
      expect(infos, hasLength(receivers.length));
    });

    test('labels differ, so the picker lists each widget by its own name', () {
      final labels = RegExp(
        r'<receiver\s[^>]*?\.widget\.\w+"[^>]*?android:label="([^"]+)"',
        dotAll: true,
      ).allMatches(manifest).map((m) => m.group(1)).toList();
      expect(labels.toSet(), hasLength(labels.length));
    });

    for (final m in receivers) {
      final info = RegExp(r'android:resource="@xml/(\w+)"')
          .firstMatch(m.group(2)!)!
          .group(1)!;
      test(
        '$info names a size, resize mode, preview, description and the home screen',
        () {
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
            expect(
              xml,
              contains('android:$attr='),
              reason: '$info lacks $attr',
            );
          }
          expect(xml, contains('android:widgetCategory="home_screen"'));
          final period = int.parse(
            RegExp(r'updatePeriodMillis="(\d+)"').firstMatch(xml)!.group(1)!,
          );
          expect(
            period == 0 || period >= 1800000,
            isTrue,
            reason: 'the platform ignores less than 30 minutes',
          );
        },
      );
    }

    test('the list service can be bound by the system only', () {
      final service = RegExp(
        r'<service\s[^>]*?RecentWidgetService[^>]*?/>',
        dotAll: true,
      ).firstMatch(manifest)!.group(0)!;
      expect(
        service,
        contains('android:permission="android.permission.BIND_REMOTEVIEWS"'),
      );
      expect(service, contains('android:exported="false"'));
    });
  });

  group('widget resources follow the rules', () {
    final files = [
      ...Directory('$res/layout')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.contains('widget_')),
      ...Directory('$res/drawable')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.contains('widget_') && f.path.endsWith('.xml')),
    ];

    test('no raw colour outside widget_colors.xml (they mirror tokens and have night values)', () {
      for (final f in files) {
        final xml = f.readAsStringSync().replaceAll(
          RegExp(r'<!--.*?-->', dotAll: true),
          '',
        );
        expect(
          RegExp(r'#[0-9A-Fa-f]{3,8}\b').hasMatch(xml),
          isFalse,
          reason: f.path,
        );
      }
    });

    test('quick add buttons are at least 48dp tall and say what they do', () {
      final xml = File('$res/layout/widget_quick_add.xml').readAsStringSync();
      for (final id in [
        'widget_qa_expense',
        'widget_qa_income',
        'widget_qa_transfer',
      ]) {
        final block = RegExp(
          '<LinearLayout[^>]*?@\\+id/$id"[^>]*?>',
          dotAll: true,
        ).firstMatch(xml)!.group(0)!;
        expect(block, contains('android:contentDescription='), reason: id);
        expect(block, contains('android:minHeight="48dp"'), reason: id);
      }
    });

    test(
      'the round quick add buttons are 48dp touch targets and say what they do',
      () {
        final xml = File('$res/layout/widget_quick_add.xml').readAsStringSync();
        for (final id in [
          'widget_qac_expense',
          'widget_qac_income',
          'widget_qac_transfer',
        ]) {
          final block = RegExp(
            '<FrameLayout[^>]*?@\\+id/$id"[^>]*?>',
            dotAll: true,
          ).firstMatch(xml)!.group(0)!;
          expect(block, contains('android:contentDescription='), reason: id);
          expect(block, contains('android:minHeight="48dp"'), reason: id);
        }
      },
    );

    test(
      'Left today keeps a 48dp Add target and every widget default is small',
      () {
        expect(
          File('$res/layout/widget_4x1.xml').readAsStringSync(),
          contains('android:layout_width="48dp"'),
        );
        final sizes = {
          'expense_widget_info': (2, 1),
          'quick_add_widget_info': (3, 1),
          'recent_widget_info': (2, 2),
        };
        sizes.forEach((info, cells) {
          final xml = File('$res/xml/$info.xml').readAsStringSync();
          expect(
            xml,
            contains('android:targetCellWidth="${cells.$1}"'),
            reason: info,
          );
          expect(
            xml,
            contains('android:targetCellHeight="${cells.$2}"'),
            reason: info,
          );
        });
      },
    );

    test('the list rows and the header add button are 48dp touch targets with descriptions', () {
      final row = File('$res/layout/widget_recent_row.xml').readAsStringSync();
      expect(row, contains('android:minHeight="48dp"'));
      final list = File('$res/layout/widget_recent.xml').readAsStringSync();
      expect(
        RegExp(
          r'widget_recent_add"[^>]*?layout_width="48dp"[^>]*?layout_height="48dp"[^>]*?contentDescription',
          dotAll: true,
        ).hasMatch(list),
        isTrue,
      );
    });

    test('no widget code reads a colour at draw time (it would stay as it was after a light or dark switch)', () {
      final dir = Directory('android/app/src/main/kotlin/com/trace/app/widget');
      for (final f in dir.listSync().whereType<File>().where(
        (f) => f.path.endsWith('.kt') && !f.path.endsWith('.g.kt'),
      )) {
        final code = f.readAsStringSync();
        expect(code.contains('getColor('), isFalse, reason: f.path);
        expect(code.contains('setTextColor('), isFalse, reason: f.path);
      }
    });

    test('a launcher before Android 12 gets a corner radius, Android 12 and later the system one', () {
      expect(
        File('$res/values/widget_dimens.xml').readAsStringSync(),
        contains('name="widget_corner"'),
      );
      final v31 = File('$res/values-v31/widget_dimens.xml').readAsStringSync();
      expect(
        v31,
        contains('@android:dimen/system_app_widget_background_radius'),
      );
      expect(v31, contains('@android:dimen/system_app_widget_inner_radius'));
    });
  });

  group('stretching a widget uses the room', () {
    String info(String name) => File('$res/xml/$name.xml').readAsStringSync();

    test('the widgets with nothing more to show cannot be stretched into empty space', () {
      expect(
        info('expense_widget_info'),
        allOf(contains('maxResizeWidth='), contains('maxResizeHeight=')),
      );
      expect(info('quick_add_widget_info'), contains('maxResizeWidth='));
      expect(info('quick_add_widget_info'), isNot(contains('vertical')));
      expect(info('recent_widget_info'), contains('maxResizeHeight='));
    });
  });
}

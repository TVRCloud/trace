import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/shared/large_title_scaffold.dart';

/// The page's large title with this text, not the dock tab label or the collapsed bar pill.
Finder pageTitle(String title) =>
    find.byWidgetPredicate((w) => w is Text && w.key == largeTitleKey && w.data == title, description: 'page title "$title"');

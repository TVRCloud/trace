import 'dart:ui' show Size;
import 'package:trace_money/core/share_origin.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the share anchor is a point in the middle of the window (an iPad popover needs one)', (tester) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(1668, 2388); // an iPad Pro 11-inch
    addTearDown(tester.view.reset);
    final r = shareOrigin(view: tester.view);
    expect(r.center.dx, 417);
    expect(r.center.dy, 597);
    expect(r.width, greaterThan(0));
    expect(r.height, greaterThan(0));
  });
}

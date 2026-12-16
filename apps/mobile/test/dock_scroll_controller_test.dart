import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/shared/dock/dock_scroll_controller.dart';

FixedScrollMetrics _m(double pixels, {double max = 2000}) => FixedScrollMetrics(
  minScrollExtent: 0,
  maxScrollExtent: max,
  pixels: pixels,
  viewportDimension: 600,
  axisDirection: AxisDirection.down,
  devicePixelRatio: 1,
);

final _drag = DragStartDetails();
late BuildContext _ctx;

Future<void> _mount(WidgetTester t) => t.pumpWidget(
  Builder(
    builder: (c) {
      _ctx = c;
      return const SizedBox();
    },
  ),
);

ScrollStartNotification _start(double p, {bool drag = true}) =>
    ScrollStartNotification(metrics: _m(p), context: _ctx, dragDetails: drag ? _drag : null);
ScrollUpdateNotification _update(double p, double delta, {bool drag = true, double max = 2000}) =>
    ScrollUpdateNotification(
      metrics: _m(p, max: max),
      context: _ctx,
      scrollDelta: delta,
      dragDetails: drag ? DragUpdateDetails(globalPosition: Offset.zero) : null,
    );
ScrollEndNotification _end(double p) => ScrollEndNotification(metrics: _m(p), context: _ctx);
UserScrollNotification _user(double p, ScrollDirection d) =>
    UserScrollNotification(metrics: _m(p), context: _ctx, direction: d);

/// A finger reading down from [from] in steps of 10 until [to].
void _readDown(DockScrollController c, double from, double to, {double max = 2000}) {
  c.onScroll(_start(from));
  c.onScroll(_user(from, ScrollDirection.reverse));
  for (var p = from + 10; p <= to; p += 10) {
    c.onScroll(_update(p, 10, max: max));
  }
}

void main() {
  _dockResetTests();
  testWidgets('collapses after reading down, expands on a scroll up', (t) async {
    await _mount(t);
    final c = DockScrollController();
    addTearDown(c.dispose);
    _readDown(c, 100, 300);
    expect(c.value, isTrue);
    c.onScroll(_update(280, -20));
    expect(c.value, isFalse);
  });

  testWidgets('a finger held down while reading never brings the dock back (idle timer)', (t) async {
    await _mount(t);
    final c = DockScrollController();
    addTearDown(c.dispose);
    _readDown(c, 100, 300);
    expect(c.value, isTrue);
    // The finger rests for longer than the idle time: no update arrives, the drag is still on.
    await t.pump(DockScrollController.idle * 2);
    expect(c.value, isTrue, reason: 'no pop back in while the finger is still down');
    c.onScroll(_update(310, 10));
    expect(c.value, isTrue);
  });

  testWidgets('a slow read through a fling keeps it collapsed, the timer starts only when scrolling ended', (t) async {
    await _mount(t);
    final c = DockScrollController();
    addTearDown(c.dispose);
    _readDown(c, 100, 300);
    // Finger lifted, the fling goes on (no drag details): still one scroll.
    c.onScroll(_update(400, 100, drag: false));
    await t.pump(DockScrollController.idle * 2);
    expect(c.value, isTrue);
    c.onScroll(_end(450));
    c.onScroll(_user(450, ScrollDirection.idle));
    await t.pump(DockScrollController.idle - const Duration(milliseconds: 100));
    expect(c.value, isTrue);
    await t.pump(const Duration(milliseconds: 200));
    expect(c.value, isFalse, reason: 'comes back once scrolling stopped for the idle time');
  });

  testWidgets('programmatic scrolls (jumpTo, animateTo, restored position) never collapse', (t) async {
    await _mount(t);
    final c = DockScrollController();
    addTearDown(c.dispose);
    c.onScroll(_start(0, drag: false));
    for (var p = 100.0; p <= 600; p += 100) {
      c.onScroll(_update(p, 100, drag: false));
    }
    c.onScroll(_end(600));
    expect(c.value, isFalse);
  });

  testWidgets('end of a list expands, a bounce or a growing list does not flip it back and forth', (t) async {
    await _mount(t);
    final c = DockScrollController();
    addTearDown(c.dispose);
    _readDown(c, 1000, 1400);
    expect(c.value, isTrue);
    // Reaches the end: expands.
    c.onScroll(_update(1996, 30));
    expect(c.value, isFalse);
    // The next page loads (the list grows), the person nudges on down: must not collapse again at once.
    for (var p = 2000.0; p <= 2150; p += 10) {
      c.onScroll(_update(p, 10, max: 3000));
    }
    expect(c.value, isFalse, reason: 'hysteresis after the end');
    // A real stretch back up, then reading down again collapses as usual.
    c.onScroll(_update(2100, -50, max: 3000));
    _readDown(c, 2100, 2300, max: 3000);
    expect(c.value, isTrue);
  });

  testWidgets('a tab change while collapsed: expand(), then a restored position does not collapse it', (t) async {
    await _mount(t);
    final c = DockScrollController();
    addTearDown(c.dispose);
    _readDown(c, 100, 300);
    expect(c.value, isTrue);
    c.expand();
    expect(c.value, isFalse);
    // The new tab restores its offset and lays out its first frame: programmatic updates.
    c.onScroll(_start(0, drag: false));
    c.onScroll(_update(900, 900, drag: false));
    c.onScroll(_end(900));
    await t.pump(DockScrollController.idle * 2);
    expect(c.value, isFalse);
  });

  testWidgets('horizontal and nested scrollables are ignored', (t) async {
    await _mount(t);
    final c = DockScrollController();
    addTearDown(c.dispose);
    final h = ScrollUpdateNotification(
      metrics: FixedScrollMetrics(
        minScrollExtent: 0,
        maxScrollExtent: 2000,
        pixels: 500,
        viewportDimension: 300,
        axisDirection: AxisDirection.right,
        devicePixelRatio: 1,
      ),
      context: _ctx,
      scrollDelta: 100,
      dragDetails: DragUpdateDetails(globalPosition: Offset.zero),
    );
    c.onScroll(h);
    expect(c.value, isFalse);
  });
}

void _dockResetTests() {
  testWidgets('reset (tab change) clears the end block so the next tab collapses', (t) async {
    await _mount(t);
    final c = DockScrollController();
    addTearDown(c.dispose);
    // Read to the end of a list: expanded and blocked.
    _readDown(c, 1500, 2000);
    c.onScroll(_end(2000));
    expect(c.value, isFalse);
    c.reset();
    _readDown(c, 100, 300);
    expect(c.value, isTrue, reason: 'the block of the tab that was left must not hold the next one');
  });

  testWidgets('a stale user flag does not let a programmatic scroll collapse after a tab change', (t) async {
    await _mount(t);
    final c = DockScrollController();
    addTearDown(c.dispose);
    // A fling is cut by the tab switch: no end notification arrives.
    _readDown(c, 100, 130);
    c.reset();
    for (var p = 200.0; p <= 400; p += 10) {
      c.onScroll(_update(p, 10, drag: false));
    }
    expect(c.value, isFalse);
  });
}

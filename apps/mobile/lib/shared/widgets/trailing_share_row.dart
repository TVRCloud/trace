// ignore_for_file: prefer_initializing_formals
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// The one trailing rule as a layout: [main] on the left takes the row, [trailing] on the right takes only what it
/// needs. When both fit at their natural widths nothing is cut; when they do not, [trailing] is capped at [share] of the
/// row width and [main] gets the rest. Both are centred on the row's height, or top-aligned with
/// [topAligned].
///
/// With [stackIfOver] a trailing part wider than the share drops under [main] (left-aligned, [stackGap] below) instead
/// of being squeezed or cut, so a long amount keeps its size and the name keeps its words.
///
/// Unlike a `LayoutBuilder` this answers intrinsic sizes, so it works inside `IntrinsicHeight` and `IntrinsicWidth`.
class TrailingShareRow extends MultiChildRenderObjectWidget {
  TrailingShareRow({
    super.key,
    required Widget main,
    required Widget trailing,
    this.share = 0.4,
    this.gap = 0,
    this.stackGap = 0,
    this.stackIfOver = false,
    this.topAligned = false,
  }) : super(children: [main, trailing]);

  final double share;

  /// Space between [main] and [trailing] side by side.
  final double gap;

  /// Space between them when stacked.
  final double stackGap;
  final bool stackIfOver;
  final bool topAligned;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderTrailingShareRow(share: share, gap: gap, stackGap: stackGap, stackIfOver: stackIfOver, topAligned: topAligned);

  @override
  void updateRenderObject(BuildContext context, RenderTrailingShareRow renderObject) {
    renderObject
      ..share = share
      ..gap = gap
      ..stackGap = stackGap
      ..stackIfOver = stackIfOver
      ..topAligned = topAligned;
  }
}

class _ParentData extends ContainerBoxParentData<RenderBox> {}

class RenderTrailingShareRow extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _ParentData>, RenderBoxContainerDefaultsMixin<RenderBox, _ParentData> {
  RenderTrailingShareRow({
    required double share,
    required double gap,
    required double stackGap,
    required bool stackIfOver,
    required bool topAligned,
  }) : _share = share,
       _gap = gap,
       _stackGap = stackGap,
       _stackIfOver = stackIfOver,
       _topAligned = topAligned;

  double _share;
  double _gap;
  double _stackGap;
  bool _stackIfOver;
  bool _topAligned;

  set share(double v) {
    if (v == _share) return;
    _share = v;
    markNeedsLayout();
  }

  set gap(double v) {
    if (v == _gap) return;
    _gap = v;
    markNeedsLayout();
  }

  set stackGap(double v) {
    if (v == _stackGap) return;
    _stackGap = v;
    markNeedsLayout();
  }

  set stackIfOver(bool v) {
    if (v == _stackIfOver) return;
    _stackIfOver = v;
    markNeedsLayout();
  }

  set topAligned(bool v) {
    if (v == _topAligned) return;
    _topAligned = v;
    markNeedsLayout();
  }

  RenderBox get _main => firstChild!;
  RenderBox get _side => childAfter(firstChild!)!;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ParentData) child.parentData = _ParentData();
  }

  /// Both parts fit side by side at their natural widths in [width]: nothing is cut, whatever the share.
  bool _fits(double width) =>
      _main.getMaxIntrinsicWidth(double.infinity) + _gap + _side.getMaxIntrinsicWidth(double.infinity) <= width;

  /// The most width the trailing part may take at [width]: all of it while both fit, else [_share] of the row.
  double _sideCap(double width) => _fits(width) ? width : math.max(0, width * _share - _gap);

  /// The trailing part's width at [width]: its natural width, at most [_sideCap].
  double _sideWidth(double width) => math.min(_side.getMaxIntrinsicWidth(double.infinity), _sideCap(width));

  bool _stacks(double width) =>
      _stackIfOver && !_fits(width) && _side.getMaxIntrinsicWidth(double.infinity) + _gap > width * _share;

  @override
  double computeMinIntrinsicWidth(double height) => math.max(_main.getMinIntrinsicWidth(height), _side.getMinIntrinsicWidth(height));

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _main.getMaxIntrinsicWidth(height) + _gap + _side.getMaxIntrinsicWidth(height);

  double _height(double width) {
    if (!width.isFinite) return math.max(_main.getMinIntrinsicHeight(width), _side.getMinIntrinsicHeight(width));
    if (_stacks(width)) {
      return _main.getMinIntrinsicHeight(width) + _stackGap + _side.getMinIntrinsicHeight(width);
    }
    final sw = _sideWidth(width);
    return math.max(_main.getMinIntrinsicHeight(math.max(0, width - sw - _gap)), _side.getMinIntrinsicHeight(sw));
  }

  @override
  double computeMinIntrinsicHeight(double width) => _height(width);

  @override
  double computeMaxIntrinsicHeight(double width) => _height(width);

  @override
  Size computeDryLayout(BoxConstraints constraints) => _layout(constraints, dry: true);

  @override
  void performLayout() {
    size = _layout(constraints, dry: false);
  }

  Size _layout(BoxConstraints constraints, {required bool dry}) {
    final width = constraints.maxWidth;
    final loose = BoxConstraints(maxHeight: constraints.maxHeight);
    if (_stacks(width)) {
      final mainBox = loose.copyWith(minWidth: width, maxWidth: width);
      final sideBox = loose.copyWith(maxWidth: width);
      final mainSize = dry ? _main.getDryLayout(mainBox) : (_main..layout(mainBox, parentUsesSize: true)).size;
      final sideSize = dry ? _side.getDryLayout(sideBox) : (_side..layout(sideBox, parentUsesSize: true)).size;
      if (!dry) {
        (_main.parentData! as _ParentData).offset = Offset.zero;
        (_side.parentData! as _ParentData).offset = Offset(0, mainSize.height + _stackGap);
      }
      return constraints.constrain(Size(width, mainSize.height + _stackGap + sideSize.height));
    }
    final sideBox = loose.copyWith(maxWidth: _sideCap(width));
    final sideSize = dry ? _side.getDryLayout(sideBox) : (_side..layout(sideBox, parentUsesSize: true)).size;
    final mainWidth = math.max(0.0, width - sideSize.width - _gap);
    final mainBox = loose.copyWith(minWidth: mainWidth, maxWidth: mainWidth);
    final mainSize = dry ? _main.getDryLayout(mainBox) : (_main..layout(mainBox, parentUsesSize: true)).size;
    final height = math.max(mainSize.height, sideSize.height);
    if (!dry) {
      double dy(Size s) => _topAligned ? 0 : (height - s.height) / 2;
      (_main.parentData! as _ParentData).offset = Offset(0, dy(mainSize));
      (_side.parentData! as _ParentData).offset = Offset(mainWidth + _gap, dy(sideSize));
    }
    return constraints.constrain(Size(width, height));
  }

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

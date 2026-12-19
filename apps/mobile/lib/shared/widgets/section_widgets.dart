import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/money.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../scale.dart';
import 'rows.dart' show GroupedSection;

/// Signed amount (tabular figures) with a spoken label for TalkBack:
/// "Spent, 250 rupees, Swiggy". Direction is carried by the sign and the
/// semantic label, colour is only a supplement.
///
/// One rule for every screen (audit H20): a single transaction ([showSign], the default) always carries its sign and
/// its direction colour (green in, red out); a total or a category sum (`showSign: false`) is ink with no sign.
class AmountText extends StatelessWidget {
  const AmountText({
    super.key,
    required this.paise,
    required this.isCredit,
    this.counterparty,
    this.money = MoneySize.row,
    this.showSign = true,
  });

  final int paise;
  final bool isCredit;
  final String? counterparty;
  final MoneySize money;

  /// True for one transaction: signed and coloured by direction. False for totals: no sign, ink.
  final bool showSign;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = showSign ? formatSignedPaise(paise, isCredit: isCredit) : formatPaise(paise);
    return Semantics(
      label: showSign
          ? amountSemantics(paise: paise, isCredit: isCredit, counterparty: counterparty)
          : spokenPaise(paise),
      excludeSemantics: true,
      child: Text(
        text,
        style: moneyFor(context, money, color: !showSign ? c.ink : (isCredit ? c.income : c.expense)),
      ),
    );
  }
}

/// Solid content card.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.child, this.padding = const EdgeInsets.all(AppSpace.gutter)});
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(padding: padding, child: child),
  );
}

/// Past this text scale a section header puts its action under the title instead of beside it, so the title keeps
/// the full width and never breaks inside a word.
const double kStackedHeaderScale = 1.3;

/// A [SectionHeader] title (and its skeleton) grows with the person's text size only up to this scale, so at 200%
/// the 20 sp title (40 sp unclamped) stays well under the page title (34 sp, capped at 1.3x, about 44) (audit T4 to T8).
const double kSectionTitleCap = 1.6;

/// [child] with the text scale held to [kSectionTitleCap].
Widget capSectionTitle(Widget child) => MediaQuery.withClampedTextScaling(maxScaleFactor: kSectionTitleCap, child: child);

/// Whether a [SectionHeader] with an action stacks it under the title at the current text scale.
bool stackSectionAction(BuildContext context) => MediaQuery.textScalerOf(context).scale(20) / 20 > kStackedHeaderScale;

class SectionHeader extends StatelessWidget {
  const SectionHeader(
    this.title, {
    super.key,
    this.trailing,
    this.actionLabel,
    this.onAction,
    this.top = AppSpace.xl,
  });
  final String title;

  /// Space above the title: 32 between sections. A header right under a page title passes `AppSpace.gutter`.
  final double top;
  final Widget? trailing;

  /// Right-aligned text link, e.g. "See all". Under the title at large text (see [stackSectionAction]).
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final titleRow = Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: capSectionTitle(Text(title, style: t.titleLarge, maxLines: 2, overflow: TextOverflow.ellipsis)),
          ),
        ),
        ?trailing,
      ],
    );
    final stacked = stackSectionAction(context);
    final action = actionLabel == null
        ? null
        // Capped so a long label never squeezes the title to nothing.
        : ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: TextButton(
              onPressed: onAction,
              // Ink at 500 with a trailing chevron: a navigation link, not the ember (audit K3).
              // [TapTargetLink] lays the link out at the title's height and gives it a 48 dp box for touch and TalkBack.
              style: TextButton.styleFrom(
                foregroundColor: context.colors.ink,
                // Stacked under the title the label starts at the title's own x (no left padding); beside it the
                // padding keeps the chevron off the page edge. The 48 dp touch box is [TapTargetLink]'s either way.
                padding: stacked
                    ? const EdgeInsets.only(right: AppSpace.s)
                    : const EdgeInsets.symmetric(horizontal: AppSpace.s),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      actionLabel!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.labelLarge?.copyWith(color: context.colors.ink, fontWeight: FontWeight.w500),
                    ),
                  ),
                  const SizedBox(width: 2),
                  ExcludeSemantics(
                    child: Icon(
                      LucideIcons.chevronRight,
                      key: const ValueKey('sectionActionChevron'),
                      size: scaledIconSize(context, 16),
                      color: context.colors.ink,
                    ),
                  ),
                ],
              ),
            ),
          );
    final padding = EdgeInsets.fromLTRB(0, top, 0, AppSpace.s);
    if (action == null) return Padding(padding: padding, child: titleRow);
    // Beside the title the link takes no height of its own (the row is the title); under it, one link line.
    final link = TapTargetLink(
      layoutHeight: stacked ? linkLineHeight(context) : 0,
      child: action,
    );
    return TouchSlop(
      child: Padding(
        padding: padding,
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [titleRow, Align(alignment: Alignment.centerLeft, child: link)],
              )
            : Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: capSectionTitle(Text(title, style: t.titleLarge, maxLines: 2, overflow: TextOverflow.ellipsis)),
                    ),
                  ),
                  ?trailing,
                  link,
                ],
              ),
      ),
    );
  }

  /// The link's own line: its label or its chevron, whichever is taller, at the current text scale.
  static double linkLineHeight(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge;
    final painter = TextPainter(
      text: TextSpan(text: 'Ag', style: DefaultTextStyle.of(context).style.merge(style)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final line = painter.height;
    painter.dispose();
    final chevron = scaledIconSize(context, 16);
    return line > chevron ? line : chevron;
  }
}

/// A link that is laid out [layoutHeight] tall (0 beside a title: the row is as tall as the title, the link adds
/// nothing) but is a full [AppSizes.tapTarget] box for touch and for TalkBack / Accessibility Scanner, centred on its
/// layout slot. The stock 48 dp button stretched the header row (audit S1); a shrink-wrapped one left a 20 dp target.
/// Pair it with [TouchSlop] on the header so a touch in the header's padding, beside the layout slot, reaches it.
class TapTargetLink extends SingleChildRenderObjectWidget {
  const TapTargetLink({super.key, required super.child, this.layoutHeight = 0});
  final double layoutHeight;

  @override
  RenderObject createRenderObject(BuildContext context) => RenderTapTargetLink(layoutHeight);

  @override
  void updateRenderObject(BuildContext context, RenderTapTargetLink renderObject) =>
      renderObject.layoutHeight = layoutHeight;
}

class RenderTapTargetLink extends RenderShiftedBox {
  RenderTapTargetLink(this._layoutHeight) : super(null);

  double _layoutHeight;
  set layoutHeight(double v) {
    if (v == _layoutHeight) return;
    _layoutHeight = v;
    markNeedsLayout();
  }

  /// The 48 dp box of the link, in this object's coordinates (it reaches past [size]).
  Rect get touchRect {
    final c = child;
    if (c == null || !c.hasSize) return Rect.zero;
    return (c.parentData! as BoxParentData).offset & c.size;
  }

  @override
  void performLayout() {
    final c = child;
    if (c == null) {
      size = constraints.constrain(Size.zero);
      return;
    }
    c.layout(
      BoxConstraints(minHeight: AppSizes.tapTarget, maxHeight: AppSizes.tapTarget, maxWidth: constraints.maxWidth),
      parentUsesSize: true,
    );
    size = constraints.constrain(Size(c.size.width, _layoutHeight));
    (c.parentData! as BoxParentData).offset = Offset(0, (size.height - c.size.height) / 2);
  }

  @override
  double computeMinIntrinsicHeight(double width) => _layoutHeight;
  @override
  double computeMaxIntrinsicHeight(double width) => _layoutHeight;

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final c = child;
    if (c == null) return constraints.constrain(Size.zero);
    final inner = c.getDryLayout(
      BoxConstraints(minHeight: AppSizes.tapTarget, maxHeight: AppSizes.tapTarget, maxWidth: constraints.maxWidth),
    );
    return constraints.constrain(Size(inner.width, _layoutHeight));
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) => hitTestChildren(result, position: position);
}

/// Wrap a header that holds a [TapTargetLink]: a touch inside the header's bounds that lands in the link's 48 dp box
/// (above or below the title line, in the header's padding) is handed to the link.
class TouchSlop extends SingleChildRenderObjectWidget {
  const TouchSlop({super.key, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderTouchSlop();
}

class _RenderTouchSlop extends RenderProxyBox {
  RenderTapTargetLink? _find(RenderObject node) {
    if (node is RenderTapTargetLink) return node;
    RenderTapTargetLink? found;
    node.visitChildren((c) => found ??= _find(c));
    return found;
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (super.hitTest(result, position: position)) return true;
    final link = _find(this);
    if (link == null || !link.attached || !link.hasSize || !size.contains(position)) return false;
    final transform = link.getTransformTo(this);
    final rect = MatrixUtils.transformRect(transform, link.touchRect);
    if (!rect.contains(position)) return false;
    return result.addWithPaintTransform(
      transform: transform,
      position: position,
      hitTest: (result, local) => link.hitTestChildren(result, position: local),
    );
  }
}

/// A heading over a field or a group of fields on a sheet or form: the group label style (`labelMedium` 13/500 ink2)
/// with [AppSpace.s] under it, and an optional [caption] line in the small grey style.
///
/// [inGroup] false (a bare field on a page or sheet): the heading starts at the page edge, the same x as the field box.
/// [inGroup] true (fields inside a card): it starts [AppSpace.gutter] in from the card edge, the same x as a
/// [GroupedSection] label. One widget for both, so sheets do not each nudge their own headings.
class FieldHeading extends StatelessWidget {
  const FieldHeading(this.label, {super.key, this.caption, this.inGroup = false});
  final String label;

  /// A short grey line under the label (a hint or the current value).
  final String? caption;

  /// Inset by the card's inner padding, like a group label (x = card edge + 16).
  final bool inGroup;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final inset = inGroup ? AppSpace.gutter : 0.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(inset, 0, inset, AppSpace.s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(label, style: GroupedSection.headerStyle(context)),
          ),
          if (caption != null) Text(caption!, style: t.bodySmall?.copyWith(color: context.colors.ink3)),
        ],
      ),
    );
  }
}

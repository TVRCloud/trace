import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../theme/tokens.dart';
import 'notification_bell.dart';
import 'profile_button.dart';
import 'top_bar.dart';
import 'window_class.dart';

/// Tab-root page: a large left-aligned title that scrolls away with the
/// content while a compact centred title fades into a translucent bar
/// above it. Controls in the bar (a tab root's [TopBarCapsule], a pushed page's back button and [TopBarAction])
/// sit on their own glass at rest and go bare once the bar collapses ([TopBarScope]). At rest the bar is clear (no strip of chrome); once content
/// scrolls under it the bar turns into a blurred material with a hairline,
/// so the edge only appears where content actually meets it.
///
/// Give either [children] (padded to the side gutter, with room for the
/// floating tab bar) or raw [slivers].
class LargeTitleScaffold extends StatefulWidget {
  const LargeTitleScaffold({
    super.key,
    required this.title,
    this.children,
    this.slivers,
    this.actions = const [],
    this.leading,
    this.onRefresh,
    this.controller,
    this.bottomBar,
    this.maxContentWidth,
    this.showProfile = false,
    this.eager = false,
  }) : assert((children == null) != (slivers == null), 'Give children or slivers');

  final String title;
  final List<Widget>? children;
  final List<Widget>? slivers;
  final List<Widget> actions;
  final Widget? leading;
  final Future<void> Function()? onRefresh;
  final ScrollController? controller;
  final Widget? bottomBar;

  /// Replaces the window class's column cap, for a page that lays out two columns on a wide window.
  final double? maxContentWidth;

  /// The profile avatar after everything else in the bar: on the three tab roots only.
  final bool showProfile;

  /// Build [children] in one piece instead of lazily. For a short page that starts with one tall card (Overview): a
  /// lazy list guesses the height of the rows it has dropped from the ones it has, and with a tall hero over short
  /// rows at 200% text that guess flipped every frame, so a fling to the end never came to rest.
  final bool eager;

  static const barHeight = 52.0;

  /// A tab root has no bar row of its own: the capsule sits on the title row, which starts this far under the status
  /// bar so the 48 high capsule is centred in the 52 the collapsed bar takes (it does not move as the bar collapses).
  static const capsuleInset = (barHeight - TopBarCapsule.height) / 2;

  /// The 34 sp title's line box (height 1.1) puts the cap top [_capInset] under its top edge and the baseline
  /// [_descent] above its bottom edge, at 1x text. Both grow with the title's own text scale (capped at
  /// [largeTitleCap]), so the gaps below are written in glyphs, as the eye reads them, at any size.
  static const _capInset = 5.0;
  static const _descent = 7.0;

  /// The title's own text scale: the user's, capped like the title itself.
  static double titleScale(BuildContext context) =>
      math.min(MediaQuery.textScalerOf(context).scale(34) / 34, largeTitleCap);

  /// The back button (48 high) is centred in the bar's 52, so its glass ends this far above the bar's bottom edge.
  static const _backInset = (barHeight - kMinInteractiveDimension) / 2;

  /// A pushed page's title starts so its capital letters sit [AppSpace.gutter] (16) under the back button's glass.
  /// The back button is 48 high ([kMinInteractiveDimension]; its glass fills the target) and is centred in the bar's
  /// 52, so its glass ends [_backInset] (2) above the title's line box. (Owner, phone checks 2026-12-19:
  /// "more room at the top"; it was 12 laid out and about 10 seen.)
  static double pushedTitleGap(double scale) =>
      math.max(0.0, AppSpace.gutter - _backInset - _capInset * scale);

  /// Under the title: its baseline to the first content is [AppSpace.gutter] on every page.
  static double titleBelow(double scale) => AppSpace.gutter - _descent * scale;

  /// A tab root's title shares its row with the 48 high capsule, which hangs below the title's baseline. The first
  /// content keeps [AppSpace.l] (24, a group gap) under the whole row (capsule included), so nothing touches the
  /// capsule (owner, phone checks: 4 dp, then 12, then 16 read as cramped; 2026-12-19: 24).
  static double tabRootTitleBelow(double scale) => AppSpace.l;

  /// Scroll distance over which the large title hands over to the bar.
  static const _handover = 44.0;

  @override
  State<LargeTitleScaffold> createState() => _LargeTitleScaffoldState();
}

class _LargeTitleScaffoldState extends State<LargeTitleScaffold> {
  final _progress = ValueNotifier(0.0);

  bool _onScroll(ScrollNotification n) {
    if (n.depth == 0 && n.metrics.axis == Axis.vertical) {
      _progress.value = (n.metrics.pixels / LargeTitleScaffold._handover).clamp(0.0, 1.0);
    }
    return false;
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final top = MediaQuery.paddingOf(context).top;
    final barExtent = top + LargeTitleScaffold.barHeight;
    // A tab root's capsule shares the title's row, so the page starts right under the status bar.
    final onTitleRow = widget.showProfile;
    final pageTop = onTitleRow ? top + LargeTitleScaffold.capsuleInset : barExtent;
    final titleScale = LargeTitleScaffold.titleScale(context);

    final windowClass = windowClassOf(context);
    final insets = MediaQuery.paddingOf(context);
    // The floating dock has icons only, so its height does not follow the text size. A wide window has a side rail
    // instead and needs no more than a little room.
    // A pushed page (over the root navigator) has neither: a section gap, and the phone's bottom inset unless a
    // bottom bar already sits above it.
    final clearance = !onTitleRow
        ? AppSpace.l + (widget.bottomBar == null ? MediaQuery.viewPaddingOf(context).bottom : 0)
        : windowClass.hasRail
        ? AppLayout.bottomRoom + insets.bottom
        : AppSpace.tabBarClearance + MediaQuery.viewPaddingOf(context).bottom;

    Widget scroll = LayoutBuilder(
      builder: (context, box) {
        // The column stops growing at the class's width and is centred, so lines and cards stay a readable size; a
        // phone's own margin is the gutter. The notch or rounded corners of a phone on its side are kept clear.
        final room = box.maxWidth - insets.left - insets.right;
        final side = math.max(AppSpace.gutter, (room - (widget.maxContentWidth ?? windowClass.contentMaxWidth)) / 2);
        final left = side + insets.left;
        final right = side + insets.right;
        // Room the capsule takes on the title row: the bar draws it at this scaffold's own right edge (a list column
        // beside a detail pane is its own scaffold), so only the part of it that reaches into the column is reserved.
        // [actions] (Accounts' round add button) sit before the capsule, a round button and a gap each.
        // Each action's real width at this text size (a "+ Add" pill is wider than a round button; see
        // [TopBarAction.restWidthOf]), so a title never runs under it.
        // On a tab root the action is a round 48 button ([TopBarScope.onTitleRow]); on a pushed page the labelled pill.
        final controls =
            TopBarCapsule.width +
            [
              for (final a in widget.actions)
                (a is TopBarAction && !onTitleRow ? a.restWidthOf(context) : kMinInteractiveDimension) + AppSpace.s,
            ].fold(0.0, (a, b) => a + b);
        final reserve = onTitleRow ? math.max(0.0, AppSpace.gutter + insets.right + controls + AppSpace.s - right) : 0.0;
        final content =
            widget.slivers ??
            [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(left, 0, right, clearance),
                // See [eager]: a short page with one tall card is built in one piece.
                sliver: widget.eager
                    ? SliverToBoxAdapter(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.children!),
                      )
                    : SliverList.list(children: widget.children!),
              ),
            ];
        return CustomScrollView(
          controller: widget.controller,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: SizedBox(height: pageTop)),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  left,
                  onTitleRow ? 0 : LargeTitleScaffold.pushedTitleGap(titleScale),
                  right + reserve,
                  onTitleRow
                      ? LargeTitleScaffold.tabRootTitleBelow(titleScale)
                      : LargeTitleScaffold.titleBelow(titleScale),
                ),
                // On a tab root the row is as tall as the capsule and the title is centred on it; a title that
                // wraps starts at the top, level with the capsule's first line.
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: onTitleRow ? TopBarCapsule.height : 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Semantics(
                      header: true,
                      // Beside the capsule (and an action) a long word may shrink to [largeTitleFloorBeside] rather than break.
                      child: _LargeTitle(title: widget.title, style: t.displaySmall!, floor: reserve > 0 ? largeTitleFloorBeside : largeTitleFloor),
                    ),
                  ),
                ),
              ),
            ),
            ...content,
          ],
        );
      },
    );
    if (widget.onRefresh != null) {
      scroll = RefreshIndicator(onRefresh: widget.onRefresh!, edgeOffset: pageTop, child: scroll);
    }

    // No AppBar here, so set the status bar icons ourselves.
    final overlay = context.brightness == Brightness.light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        bottomNavigationBar: widget.bottomBar,
        body: Stack(
          children: [
            // Reading order: a pushed page reads Back first (Android's "navigate up"), then the title and the page; a tab
            // root has no Back and reads its title first, then the bell and the avatar.
            Semantics(
              container: true,
              sortKey: OrdinalSortKey(widget.leading == null ? 0 : 1),
              child: NotificationListener<ScrollNotification>(onNotification: _onScroll, child: scroll),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: barExtent,
              child: Semantics(
                container: true,
                sortKey: OrdinalSortKey(widget.leading == null ? 1 : 0),
                child: _Bar(
                progress: _progress,
                title: widget.title,
                leading: widget.leading,
                actions: [
                  ...widget.actions,
                  // One glass capsule for the trailing group: the bell, then the avatar (see [TopBarCapsule]).
                  if (widget.showProfile) const TopBarCapsule(children: [NotificationBell(), ProfileButton()]),
                ],
                top: top,
                onTitleRow: widget.showProfile,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.progress,
    required this.title,
    required this.leading,
    required this.actions,
    required this.top,
    required this.onTitleRow,
  });
  final ValueNotifier<double> progress;
  final String title;
  final Widget? leading;
  final List<Widget> actions;
  final double top;
  final bool onTitleRow;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final solid = MediaQuery.maybeHighContrastOf(context) ?? false;
    return ValueListenableBuilder<double>(
      valueListenable: progress,
      builder: (context, p, _) {
        final material = DecoratedBox(
          decoration: BoxDecoration(
            color: c.bg.withValues(alpha: solid ? p : 0.72 * p),
            border: Border(
              bottom: BorderSide(color: c.line.withValues(alpha: p), width: 0.5),
            ),
          ),
          child: const SizedBox.expand(),
        );
        return Stack(
          children: [
            Positioned.fill(
              child: p < 0.01 || solid
                  ? material
                  : ClipRect(
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 20 * p, sigmaY: 20 * p),
                        child: material,
                      ),
                    ),
            ),
            Positioned(
              top: top,
              left: 0,
              right: 0,
              height: LargeTitleScaffold.barHeight,
              child: TopBarScope(
                progress: p,
                onTitleRow: onTitleRow,
                child: NavigationToolbar(
                // Back is read before the page's action (sort keys 0 and 1 inside the bar).
                leading: leading == null
                    ? null
                    : Semantics(
                        container: true,
                        sortKey: const OrdinalSortKey(0),
                        child: Padding(
                          padding: EdgeInsets.only(left: AppSpace.gutter + MediaQuery.paddingOf(context).left),
                          // Centred in the bar's height (the toolbar would otherwise leave it as tall as the button).
                          child: Align(alignment: AlignmentDirectional.centerStart, widthFactor: 1, child: leading),
                        ),
                      ),
                // Compact title only exists once the large one has scrolled
                // away, so there is never a duplicate for tests or TalkBack.
                middle: p < 0.01
                    ? null
                    : ExcludeSemantics(
                        child: Opacity(
                          // A tab root's large title starts inside the bar band, so the small one waits until it has
                          // mostly left.
                          opacity: onTitleRow ? (2 * p - 1).clamp(0.0, 1.0) : p,
                          // Capped at 1.3x like the large title's floor, one line, ellipsis: it never wraps into the buttons.
                          child: MediaQuery.withClampedTextScaling(
                            maxScaleFactor: largeTitleCap,
                            child: Text(
                              title,
                              style: t.titleMedium,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ),
                trailing: actions.isEmpty
                    ? null
                    : Semantics(
                        container: true,
                        sortKey: const OrdinalSortKey(1),
                        child: Padding(
                        padding: EdgeInsets.only(right: AppSpace.gutter + MediaQuery.paddingOf(context).right),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final (i, a) in actions.indexed) ...[if (i > 0) const SizedBox(width: AppSpace.s), a],
                          ],
                        ),
                      ),
                      ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// True for a word in a script that can break between any two letters (Chinese, Japanese, Korean, Thai, Lao,
/// Khmer): such a title wraps normally, so it is never shrunk to fit.
bool _wrapsAnywhere(String word) => word.runes.any(
  (r) =>
      (r >= 0x0E00 && r <= 0x0EFF) || // Thai, Lao
      (r >= 0x1780 && r <= 0x17FF) || // Khmer
      (r >= 0x2E80 && r <= 0x9FFF) || // CJK, kana
      (r >= 0xAC00 && r <= 0xD7AF), // Hangul
);

/// Key of the large title's [Text], so a test can tell the page title from the dock label and the collapsed pill.
@visibleForTesting
const largeTitleKey = ValueKey('large-title');

/// The most the large title (and the collapsed bar title) grows with the user's text size, so the content grows more
/// than the title.
const largeTitleCap = 1.3;

/// The lowest text scale the large title is shrunk to to keep a long word whole (a floor: below it the word wraps).
const largeTitleFloor = 1.0;

/// The floor beside the title-row controls of a tab root: a long word ("Accounts") may shrink further to stay whole
/// on a narrow phone (320 dp) instead of breaking inside the word.
const largeTitleFloorBeside = 0.85;

/// The scale for the large title, or null to leave the text as it is. [longest] is the width of the longest
/// unbreakable word at the user's text size (already capped at [largeTitleCap]), [maxWidth] the room, [userScale]
/// that capped size as a factor. It is
/// null when the word fits, and never below [largeTitleFloor] (or below the user's own size when that is already
/// smaller): a word that still does not fit then wraps inside the word rather than becoming unreadably small.
@visibleForTesting
double? largeTitleScale({
  required double longest,
  required double maxWidth,
  required double userScale,
  double floor = largeTitleFloor,
}) {
  if (longest <= 0 || longest <= maxWidth) return null;
  final fitted = userScale * (maxWidth / longest) * 0.99;
  final lowest = math.min(floor, userScale);
  return math.max(fitted, lowest);
}

/// The large title. It wraps between words, but a single long word ("Investments", "Subscriptions") at 200% text
/// is wider than the page and would break in the middle of the word, so the text is capped at [largeTitleCap] and,
/// if its longest word is still too wide, scaled down just enough to fit on one line, down to [largeTitleFloor]. A title in a script with no spaces wraps as it is.
class _LargeTitle extends StatelessWidget {
  const _LargeTitle({required this.title, required this.style, this.floor = largeTitleFloor});
  final String title;
  final TextStyle style;
  final double floor;

  @override
  Widget build(BuildContext context) =>
      // Capped at 1.3x ([largeTitleCap]; the scaler below is the capped one, so the fit starts from it) so the content grows more than the title (the same cap as the collapsed bar title).
      MediaQuery.withClampedTextScaling(maxScaleFactor: largeTitleCap, child: Builder(builder: _fitted));

  Widget _fitted(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final fontSize = style.fontSize ?? 14;
    return LayoutBuilder(
      builder: (context, box) {
        var longest = 0.0;
        for (final word in title.split(' ')) {
          if (_wrapsAnywhere(word)) continue;
          final p = TextPainter(
            text: TextSpan(text: word, style: style),
            textDirection: Directionality.of(context),
            textScaler: scaler,
          )..layout();
          longest = math.max(longest, p.width);
          p.dispose();
        }
        final userScale = scaler.scale(fontSize) / fontSize;
        final fit = largeTitleScale(longest: longest, maxWidth: box.maxWidth, userScale: userScale, floor: floor);
        return Text(
          title,
          key: largeTitleKey,
          style: style,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textScaler: fit == null ? null : TextScaler.linear(fit),
        );
      },
    );
  }
}


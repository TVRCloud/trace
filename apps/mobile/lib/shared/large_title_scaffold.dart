import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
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

    final windowClass = windowClassOf(context);
    final insets = MediaQuery.paddingOf(context);
    // The floating dock has icons only, so its height does not follow the text size. A wide window has a side rail
    // instead and needs no more than a little room.
    final clearance = windowClass.hasRail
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
            SliverToBoxAdapter(child: SizedBox(height: barExtent)),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(left, 0, right, AppSpace.s),
                child: Semantics(
                  header: true,
                  child: _LargeTitle(title: widget.title, style: t.displaySmall!),
                ),
              ),
            ),
            ...content,
          ],
        );
      },
    );
    if (widget.onRefresh != null) {
      scroll = RefreshIndicator(onRefresh: widget.onRefresh!, edgeOffset: barExtent, child: scroll);
    }

    // No AppBar here, so set the status bar icons ourselves.
    final overlay = context.brightness == Brightness.light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        bottomNavigationBar: widget.bottomBar,
        body: Stack(
          children: [
            NotificationListener<ScrollNotification>(onNotification: _onScroll, child: scroll),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: barExtent,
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
  });
  final ValueNotifier<double> progress;
  final String title;
  final Widget? leading;
  final List<Widget> actions;
  final double top;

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
                child: NavigationToolbar(
                leading: leading == null
                    ? null
                    : Padding(
                        padding: EdgeInsets.only(left: AppSpace.gutter + MediaQuery.paddingOf(context).left),
                        child: leading,
                      ),
                // Compact title only exists once the large one has scrolled
                // away, so there is never a duplicate for tests or TalkBack.
                middle: p < 0.01
                    ? null
                    : ExcludeSemantics(
                        child: Opacity(
                          opacity: p,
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
                    : Padding(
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

/// The scale for the large title, or null to leave the text as it is. [longest] is the width of the longest
/// unbreakable word at the user's text size (already capped at [largeTitleCap]), [maxWidth] the room, [userScale]
/// that capped size as a factor. It is
/// null when the word fits, and never below [largeTitleFloor] (or below the user's own size when that is already
/// smaller): a word that still does not fit then wraps inside the word rather than becoming unreadably small.
@visibleForTesting
double? largeTitleScale({required double longest, required double maxWidth, required double userScale}) {
  if (longest <= 0 || longest <= maxWidth) return null;
  final fitted = userScale * (maxWidth / longest) * 0.99;
  final floor = math.min(largeTitleFloor, userScale);
  return math.max(fitted, floor);
}

/// The large title. It wraps between words, but a single long word ("Investments", "Subscriptions") at 200% text
/// is wider than the page and would break in the middle of the word, so the text is capped at [largeTitleCap] and,
/// if its longest word is still too wide, scaled down just enough to fit on one line, down to [largeTitleFloor]. A title in a script with no spaces wraps as it is.
class _LargeTitle extends StatelessWidget {
  const _LargeTitle({required this.title, required this.style});
  final String title;
  final TextStyle style;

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
        final fit = largeTitleScale(longest: longest, maxWidth: box.maxWidth, userScale: userScale);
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


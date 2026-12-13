import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/app_lock.dart';
import '../core/home.dart';
import '../core/offline/connectivity.dart';
import '../core/offline/pending_writes.dart';
import '../core/prefs.dart';
import '../features/activity/add_transaction_sheet.dart';
import '../theme/tokens.dart';
import 'haptics.dart';
import 'liquid_glass.dart';
import 'motion.dart';
import 'offline_banner.dart';
import 'window_class.dart';

/// Time source for the double-back window. Tests move it; the app never does.
@visibleForTesting
DateTime Function() backClock = DateTime.now;

/// Four tabs (Home, Transactions, Plan, Accounts) in a floating glass capsule, the active one on a tinted pill that
/// glides across, and beside it the round New entry button (primary: off-white in dark, black in light), the app's one main action. Icons carry a visible
/// label (an icon alone is a guess); Transactions shows how many captured payments wait in Review. Review, the Weekly
/// recap and Settings are pages pushed over the tabs. This list is the one place the app's destinations are defined
/// (ADR 0037); the branch order in `lib/router.dart` matches it.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  static const tabs = [
    (label: 'Home', icon: Icons.home_outlined, selected: Icons.home_rounded),
    (label: 'Transactions', icon: Icons.receipt_long_outlined, selected: Icons.receipt_long_rounded),
    (label: 'Plan', icon: Icons.event_note_outlined, selected: Icons.event_note_rounded),
    (label: 'Accounts', icon: Icons.account_balance_wallet_outlined, selected: Icons.account_balance_wallet_rounded),
  ];

  /// The tab that carries the Review count.
  static const badgedTab = 'Transactions';

  /// The bar never grows wider than this (tablets, landscape).
  static const maxBarWidth = 420.0;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  /// The bar slides away while scrolling down (more room for the list) and
  /// returns on the first scroll up, at the top, or on a tab change.
  bool _barShown = true;
  double _downTravel = 0;

  /// When back was last pressed on Home: a second press within [_exitWindow]
  /// leaves the app.
  DateTime? _lastBack;
  static const _exitWindow = Duration(seconds: 2);

  /// Back from a tab root: other tabs return to Home; on Home the first press
  /// asks, the second (within two seconds) exits. Screens, sheets, dialogs
  /// and the keyboard are on top of this and handle back first.
  void _onBack() {
    // Locked: nothing behind the lock may be navigated, so back just leaves.
    if (ref.read(appLockedProvider) && ref.read(appLockEnabledProvider)) {
      SystemNavigator.pop();
      return;
    }
    if (widget.shell.currentIndex != 0) {
      Haptics.select();
      widget.shell.goBranch(0);
      return;
    }
    final now = backClock();
    final last = _lastBack;
    if (last != null && now.difference(last) < _exitWindow) {
      SystemNavigator.pop();
      return;
    }
    _lastBack = now;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Press back again to exit'), duration: _exitWindow));
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    if (n is ScrollUpdateNotification) {
      final d = n.scrollDelta ?? 0;
      final atTop = n.metrics.pixels <= n.metrics.minScrollExtent + 8;
      final short = n.metrics.maxScrollExtent <= 0;
      if (atTop || short || d < -6) {
        _downTravel = 0;
        _set(true);
      } else if (d > 0) {
        _downTravel += d;
        if (_downTravel > 48) _set(false);
      }
    }
    return false;
  }

  void _set(bool shown) {
    if (_barShown != shown && mounted) setState(() => _barShown = shown);
  }

  @override
  Widget build(BuildContext context) {
    // Badge from the home data (counts only), not the full review inbox.
    final count = ref.watch(homeProvider.select((h) => h.value?.toReview ?? 0));
    final shell = widget.shell;
    final shown = _barShown || Motion.reduced(context);
    final rail = windowClassOf(context).hasRail;
    // The bar slid away while scrolling down and a rotation took it out of the tree: it comes back with the next one.
    if (rail && !_barShown) WidgetsBinding.instance.addPostFrameCallback((_) => _set(true));

    void select(int i) {
      if (i != shell.currentIndex) Haptics.tab();
      _downTravel = 0;
      _set(true);
      // Re-tapping the active tab pops it back to its root.
      shell.goBranch(i, initialLocation: i == shell.currentIndex);
    }

    // The offline banner and the saves waiting on this phone sit above the pages; while it shows, it takes the status
    // bar's room so the page below does not leave it a second time.
    final banner = ref.watch(connectivityProvider) || ref.watch(pendingWritesProvider).isNotEmpty;
    final content = Column(
      children: [
        OfflineBanner(onFix: (item) => fixPendingWrite(context, item)),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: banner,
            child: Stack(
              fit: StackFit.expand,
              children: [
                PopScope(
                  canPop: false,
                  onPopInvokedWithResult: (didPop, _) {
                    if (!didPop) _onBack();
                  },
                  child: NotificationListener<ScrollNotification>(onNotification: _onScroll, child: shell),
                ),
              ],
            ),
          ),
        ),
      ],
    );

    return Scaffold(
      extendBody: true,
      // Wide windows: the tabs sit in a glass rail on the left and the pages get the rest. Narrow ones keep the bar.
      // The same shape in both cases (the rail's slot is empty on a narrow window), so the pages, their scroll positions
      // are not rebuilt from nothing when a rotation or a split-screen resize crosses 600 wide.
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (rail)
            _SideRail(key: const Key('sideRail'), index: shell.currentIndex, reviewCount: count, onSelect: select)
          else
            const SizedBox.shrink(),
          // The rail already took the left safe area (a notch on a phone on its side).
          Expanded(
            child: MediaQuery.removePadding(context: context, removeLeft: rail, child: content),
          ),
        ],
      ),
      bottomNavigationBar: rail
          ? null
          : AnimatedSlide(
              duration: Motion.of(context, Motion.base),
              curve: Motion.settle,
              offset: shown ? Offset.zero : const Offset(0, 1.6),
              child: AnimatedOpacity(
                duration: Motion.of(context, Motion.base),
                opacity: shown ? 1 : 0,
                child: IgnorePointer(
                  ignoring: !shown,
                  child: SafeArea(
                    minimum: const EdgeInsets.only(bottom: 10),
                    child: Center(
                      heightFactor: 1,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: AppShell.maxBarWidth),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
                          child: Row(
                            children: [
                              Expanded(
                                child: _TabBar(
                                  key: const Key('tabBar'),
                                  index: shell.currentIndex,
                                  reviewCount: count,
                                  onSelect: select,
                                ),
                              ),
                              const SizedBox(width: AppSpace.m),
                              const NewEntryButton(),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

/// The tabs on wide windows: a glass column floating at the left edge, vertically centred, with the same four tabs, the
/// Review badge and a tinted pill that slides to the active one. Tap only (there is no scrubbing: a column has no room
/// for it). It scrolls on its own when the window is shorter than the column (a phone on its side).
class _SideRail extends StatelessWidget {
  const _SideRail({super.key, required this.index, required this.reviewCount, required this.onSelect});
  final int index;
  final int reviewCount;
  final ValueChanged<int> onSelect;

  static const _pad = 6.0;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final badge = reviewCount > 99 ? '99+' : '$reviewCount';
    final column = SizedBox(
      width: AppLayout.railWidth,
      height: AppLayout.railTab * AppShell.tabs.length + _pad * 2,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadii.xl),
          // The soft tier: the bar's large shadow drops 14dp, which on a tall column reads as a slab under it.
          boxShadow: AppShadows.sm(context.brightness),
        ),
        child: LiquidGlass(
          blur: 24,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.xl)),
          child: Padding(
            padding: const EdgeInsets.all(_pad),
            child: Stack(
              children: [
                AnimatedPositioned(
                  duration: Motion.of(context, Motion.base),
                  curve: Motion.settle,
                  left: 0,
                  right: 0,
                  top: index * AppLayout.railTab,
                  height: AppLayout.railTab,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadii.lg),
                      color: c.ink.withValues(alpha: context.brightness == Brightness.light ? 0.08 : 0.14),
                    ),
                  ),
                ),
                for (final (i, t) in AppShell.tabs.indexed)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: i * AppLayout.railTab,
                    height: AppLayout.railTab,
                    child: _TabButton(
                      label: t.label,
                      icon: i == index ? t.selected : t.icon,
                      selected: i == index,
                      badge: t.label == AppShell.badgedTab && reviewCount > 0 ? badge : null,
                      tooltip: t.label == AppShell.badgedTab && reviewCount > 0
                          ? '${t.label}, $reviewCount to review'
                          : t.label,
                      onTap: () => onSelect(i),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    return SafeArea(
      right: false,
      child: SizedBox(
        width: AppLayout.railWidth + AppLayout.railInset * 2,
        child: Semantics(
          container: true,
          explicitChildNodes: true,
          label: 'Tab bar',
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppLayout.railInset),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  column,
                  const SizedBox(height: AppSpace.m),
                  const NewEntryButton(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Glass capsule with a tinted pill that glides to the active tab on a
/// spring and stretches while it travels.
class _TabBar extends StatefulWidget {
  const _TabBar({super.key, required this.index, required this.reviewCount, required this.onSelect});
  final int index;
  final int reviewCount;
  final ValueChanged<int> onSelect;

  static const height = 64.0;
  static const pad = 5.0;

  @override
  State<_TabBar> createState() => _TabBarState();
}

class _TabBarState extends State<_TabBar> with SingleTickerProviderStateMixin {
  late final AnimationController _pos = AnimationController.unbounded(vsync: this, value: widget.index.toDouble());
  late double _from = widget.index.toDouble();

  /// A finger is scrubbing the pill. The tab only changes on release.
  bool _dragging = false;

  /// Tab under the pill while scrubbing, so its icon and label light up.
  int? _preview;

  /// Where on the pill the finger grabbed it (px), kept so the pill does
  /// not jump under the finger.
  double _grab = 0;

  // Critically damped (damping ratio 1 = 2 * sqrt(420)): a tap has no
  // momentum, so the pill settles without bouncing.
  static const _spring = SpringDescription(mass: 1, stiffness: 420, damping: 41);

  @override
  void didUpdateWidget(_TabBar old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    _from = _pos.value;
    final to = widget.index.toDouble();
    if (Motion.reduced(context)) {
      _pos.value = to;
    } else {
      _pos.animateWith(SpringSimulation(_spring, _pos.value, to, _pos.velocity));
    }
  }

  int _nearest(double p) => p.round().clamp(0, AppShell.tabs.length - 1);

  void _dragStart(DragStartDetails d, double tabW) {
    _pos.stop();
    final pillCentre = (_pos.value + 0.5) * tabW;
    // Grabbing the pill keeps the offset; grabbing elsewhere centres it.
    _grab = (d.localPosition.dx - pillCentre).abs() <= tabW / 2 ? pillCentre - d.localPosition.dx : 0;
    setState(() {
      _dragging = true;
      _preview = _nearest(_pos.value);
    });
    Haptics.select();
  }

  void _dragUpdate(DragUpdateDetails d, double tabW) {
    final max = (AppShell.tabs.length - 1).toDouble();
    // 1:1 inside the bar; a little resistance past either end.
    var p = (d.localPosition.dx + _grab) / tabW - 0.5;
    if (p < 0) p = -_rubber(-p);
    if (p > max) p = max + _rubber(p - max);
    _pos.value = p;
    final near = _nearest(p);
    if (near != _preview) {
      Haptics.select();
      setState(() => _preview = near);
    }
  }

  /// Progressive resistance: the further past the end, the less it follows.
  double _rubber(double over) => 0.35 * (1 - 1 / (over * 1.6 + 1));

  void _dragEnd(DragEndDetails d, double tabW) {
    // Land where the throw is heading (exponential-decay projection), then
    // hand the finger's velocity to the spring so there is no seam.
    final v = d.velocity.pixelsPerSecond.dx / tabW; // tabs per second
    const rate = 0.99;
    final projected = _pos.value + v * rate / (1 - rate) / 1000;
    final target = _nearest(projected);
    _from = _pos.value;
    setState(() {
      _dragging = false;
      _preview = null;
    });
    if (Motion.reduced(context)) {
      _pos.value = target.toDouble();
    } else {
      _pos.animateWith(SpringSimulation(_spring, _pos.value, target.toDouble(), v));
    }
    if (target != widget.index) {
      widget.onSelect(target);
    }
  }

  void _dragCancel() {
    if (!_dragging) return;
    setState(() {
      _dragging = false;
      _preview = null;
    });
    _pos.animateWith(SpringSimulation(_spring, _pos.value, widget.index.toDouble(), 0));
  }

  @override
  void dispose() {
    _pos.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final badge = widget.reviewCount > 99 ? '99+' : '${widget.reviewCount}';
    final n = AppShell.tabs.length;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Tab bar',
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadii.pill),
          boxShadow: AppShadows.lg(context.brightness),
        ),
        child: LiquidGlass(
          blur: 24,
          child: Padding(
            padding: const EdgeInsets.all(_TabBar.pad),
            child: LayoutBuilder(
              builder: (context, box) {
                final tabW = box.maxWidth / n;
                return AnimatedBuilder(
                  animation: _pos,
                  builder: (context, _) {
                    final p = _pos.value;
                    final to = widget.index.toDouble();
                    final span = (to - _from).abs();
                    // 0 at rest, 1 mid-flight: the pill stretches, then settles.
                    var travel = span < 0.001 ? 0.0 : math.sin(math.pi * ((p - _from).abs() / span).clamp(0.0, 1.0));
                    var stretch = 18 * travel * math.min(span, 2) / 2 + 6 * travel;
                    if (_dragging) {
                      // Held: the pill swells slightly, like a lens under the finger.
                      travel = 1;
                      stretch = 12;
                    }
                    return GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onHorizontalDragStart: (d) => _dragStart(d, tabW),
                      onHorizontalDragUpdate: (d) => _dragUpdate(d, tabW),
                      onHorizontalDragEnd: (d) => _dragEnd(d, tabW),
                      onHorizontalDragCancel: _dragCancel,
                      child: SizedBox(
                        height: _TabBar.height - _TabBar.pad * 2,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned(
                              left: p * tabW - stretch / 2,
                              top: travel * 2,
                              bottom: travel * 2,
                              width: tabW + stretch,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(AppRadii.pill),
                                  color: c.ink.withValues(alpha: context.brightness == Brightness.light ? 0.08 : 0.14),
                                ),
                              ),
                            ),
                            for (final (i, t) in AppShell.tabs.indexed)
                              Positioned(
                                left: i * tabW,
                                top: 0,
                                bottom: 0,
                                width: tabW,
                                child: _TabButton(
                                  label: t.label,
                                  icon: i == (_preview ?? widget.index) ? t.selected : t.icon,
                                  selected: i == (_preview ?? widget.index),
                                  badge: t.label == AppShell.badgedTab && widget.reviewCount > 0 ? badge : null,
                                  tooltip: t.label == AppShell.badgedTab && widget.reviewCount > 0
                                      ? '${t.label}, ${widget.reviewCount} to review'
                                      : t.label,
                                  onTap: () => widget.onSelect(i),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.tooltip,
    required this.onTap,
    this.badge,
  });
  final String label;
  final IconData icon;
  final bool selected;
  final String tooltip;
  final String? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final fg = selected ? c.ink : c.ink2;
    return Semantics(
      button: true,
      selected: selected,
      label: tooltip,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: Pressable(
          scale: 0.92,
          child: Material(
            type: MaterialType.transparency,
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: onTap,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Badge(
                      isLabelVisible: badge != null,
                      label: badge == null ? null : Pop(value: badge!, child: Text(badge!)),
                      backgroundColor: c.expense,
                      offset: const Offset(6, -3),
                      child: AnimatedSwitcher(
                        duration: Motion.of(context, Motion.fast),
                        child: Icon(icon, key: ValueKey('$icon-$selected'), size: 24, color: fg),
                      ),
                    ),
                    const SizedBox(height: 3),
                    // Four labels share the bar beside the add button, so the label stops growing at
                    // 130% text (the tooltip and semantics label carry the full word).
                    MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.3,
                      // "Transactions" is wider than the side rail's 76dp column: it shrinks to fit, never cut.
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          maxLines: 1,
                          style: t.labelSmall?.copyWith(
                            color: fg,
                            fontSize: 11,
                            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The round primary button beside the tab bar (under the rail on a wide window): a new expense, income, transfer
/// or loan entry. Presses in on touch-down; the sheet rises from the bottom edge it sits on.
class NewEntryButton extends StatelessWidget {
  const NewEntryButton({super.key});

  static const size = 64.0;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: 'New entry',
      excludeSemantics: true,
      child: Tooltip(
        message: 'New entry',
        child: Pressable(
          scale: 0.9,
          child: GestureDetector(
            key: const Key('newEntry'),
            behavior: HitTestBehavior.opaque,
            onTap: () {
              Haptics.select();
              addTransactionFlow(context);
            },
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.primary,
                // Light: a plain lift. Dark: a black shadow vanishes on the near-black page, so a faint halo of the
                // button's own off-white gives it depth instead.
                boxShadow: context.brightness == Brightness.light
                    ? AppShadows.lg(context.brightness)
                    : [BoxShadow(color: c.primary.withValues(alpha: 0.14), blurRadius: 18, spreadRadius: 1)],
              ),
              child: Icon(Icons.add_rounded, size: 30, color: c.onPrimary),
            ),
          ),
        ),
      ),
    );
  }
}

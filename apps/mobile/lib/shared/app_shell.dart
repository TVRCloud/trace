import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/app_lock.dart';
import '../core/home.dart';
import '../core/offline/connectivity.dart';
import '../core/offline/pending_writes.dart';
import '../core/prefs.dart';
import '../theme/tokens.dart';
import 'dock/dock.dart';
import 'dock/dock_scroll_controller.dart';
import 'dock/side_rail.dart';
import 'haptics.dart';
import 'motion.dart';
import 'offline_banner.dart';
import 'window_class.dart';

/// Time source for the double-back window. Tests move it; the app never does.
@visibleForTesting
DateTime Function() backClock = DateTime.now;

/// Four tabs (Home, Transactions, Plan, Accounts) as icons in a floating glass dock, the active one on a soft lens
/// that glides across, and beside it the round New entry button (primary: off-white in dark, black in light), the app's
/// one main action. Scrolling down collapses the dock to a small pill with the tab's name (`lib/shared/dock/`); the
/// name is also the tooltip and the TalkBack label. Transactions shows how many captured payments wait in Review.
/// Review, the Weekly recap and Settings are pages pushed over the tabs. The destinations are defined once in
/// `dock/dock_tab.dart` (ADR 0037); the branch order in `lib/router.dart` matches it.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  /// The dock never grows wider than this (tablets, landscape).
  static const maxBarWidth = 420.0;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  /// Collapsed while reading down a page; expands on scroll up, at the top or end, when scrolling stops, on a tab
  /// change and on a tap on the pill.
  final _dock = DockScrollController();

  @override
  void dispose() {
    _dock.dispose();
    super.dispose();
  }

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
      _dock.expand();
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

  /// Only the visible branch drives the dock: the others stay in the tree with their tickers off, and a scroll there
  /// (a refresh, a restored position) must not collapse it.
  bool _onScroll(ScrollNotification n) {
    final ctx = n.context;
    if (ctx != null && !TickerMode.valuesOf(ctx).enabled) return false;
    return _dock.onScroll(n);
  }

  @override
  Widget build(BuildContext context) {
    // Badge from the home data (counts only), not the full review inbox.
    final count = ref.watch(homeProvider.select((h) => h.value?.toReview ?? 0));
    final shell = widget.shell;
    final reduced = Motion.reduced(context);
    // Under "remove animations" the dock never collapses.
    _dock.enabled = !reduced;
    final rail = windowClassOf(context).hasRail;

    void select(int i) {
      if (i != shell.currentIndex) Haptics.tab();
      _dock.expand();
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
            SideRail(key: const Key('sideRail'), index: shell.currentIndex, reviewCount: count, onSelect: select)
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
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.only(bottom: AppLayout.dockBottom),
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: AppShell.maxBarWidth),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
                      child: ValueListenableBuilder<bool>(
                        valueListenable: _dock,
                        builder: (context, collapsed, _) => Dock(
                          index: shell.currentIndex,
                          reviewCount: count,
                          collapsed: collapsed && !reduced,
                          onSelect: select,
                          onExpand: _dock.expand,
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

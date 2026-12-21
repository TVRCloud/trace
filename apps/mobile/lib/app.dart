import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/review_pending.dart';
import 'core/auth/auth_look.dart';
import 'core/auth/reauth.dart';
import 'core/auth/session.dart';
import 'core/offline/pending_writes.dart';
import 'core/offline/resume_gate.dart';
import 'core/app_lock.dart';
import 'core/currencies.dart';
import 'core/dates.dart';
import 'core/prefs.dart';
import 'core/push.dart';
import 'core/update.dart';
import 'core/widget_sync.dart';
import 'features/activity/add_transaction_flow.dart';
import 'features/auth/reauth_sheet.dart';
import 'core/providers.dart';
import 'core/screen_events.dart';
import 'core/realtime/realtime_dispatcher.dart';
import 'core/screenshot_policy.dart';
import 'shared/brand_mark.dart';
import 'features/lock/lock_screen.dart';
import 'features/splash/splash_overlay.dart';
import 'router.dart';
import 'theme/app_theme.dart';

// Built once: a new ThemeData per rebuild would make AnimatedTheme lerp.
final _light = buildTheme(Brightness.light);
final _dark = buildTheme(Brightness.dark);

/// iOS scrolling everywhere: rubber-band overscroll, no Android glow.
class _AppScrollBehavior extends MaterialScrollBehavior {
  const _AppScrollBehavior();
  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) => child;
}

/// Follows the system light/dark setting unless the user picked one in
/// Settings > Appearance. [showSplash] draws the launch
/// splash over the first screen (main turns it on; tests leave it off).
class TraceApp extends ConsumerStatefulWidget {
  const TraceApp({super.key, this.showSplash = false});
  final bool showSplash;

  @override
  ConsumerState<TraceApp> createState() => _TraceAppState();
}

class _TraceAppState extends ConsumerState<TraceApp> {
  late final AppLifecycleListener _lifecycle;
  late bool _splash = widget.showSplash;

  /// The app is not in the foreground: the recent-apps card must not show
  /// balances, so a cover is drawn (Settings > Privacy).
  bool _away = false;

  /// A return to the app refreshes from the server only after a real trip to the background, and at most once per
  /// 90 seconds (audit H4).
  final _resume = ResumeGate();

  @override
  void initState() {
    super.initState();
    // A 401 or SESSION_NOT_FRESH opens the re-auth sheet over the current route instead of wiping the phone.
    ref.read(reauthCoordinatorProvider).prompt = ({required bool notFresh}) async {
      final ctx = rootNavigatorContext;
      if (ctx == null || !ctx.mounted) return ReauthOutcome.dismissed;
      return showReauthSheet(ctx, notFresh: notFresh);
    };
    // Coming back from system Settings (permissions, notification access)
    // or from the background: refresh native status.
    // Quiet check for a newer version shortly after launch.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(appUpdateProvider.notifier).check();
      unawaited(ref.read(authLookProvider.notifier).refresh());
      // Blocked screenshots apply from the first frame (saved value), then the server's current answer.
      unawaited(ref.read(screenshotPolicyProvider.notifier).apply());
      unawaited(ref.read(screenshotPolicyProvider.notifier).refresh());
      // The home screen widget: keep it in step, and see whether its Add button opened the app.
      ref.read(widgetSyncProvider);
      ref.read(widgetLaunchProvider.notifier).check();
      // A tap on a push notification opened the app: its screen follows the unlock.
      unawaited(ref.read(pushLaunchProvider.notifier).check());
      // Saves kept while offline (or by an app that was killed): send what waits.
      if (ref.read(sessionProvider)) unawaited(ref.read(pendingWritesProvider.notifier).flush());
    });
    ScreenEvents.listen(() => ref.read(appLockedProvider.notifier).onScreenOff());
    _lifecycle = AppLifecycleListener(
      onResume: () {
        // On the phone only: no request to the server.
        ref.read(outboxTickProvider.notifier).bump();
        // The clock may have crossed midnight while away: today and the month are read again.
        ref.invalidate(zonedNowProvider);
        ref.read(widgetLaunchProvider.notifier).check();
        unawaited(ref.read(pushLaunchProvider.notifier).check());
        // A tap that arrived before this resume was held back; the lock is now decided, so try again.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _openAddIfReady();
          _openPushIfReady();
        });
        final update = ref.read(appUpdateProvider.notifier);
        if (!_resume.resumed()) {
          unawaited(update.onResume());
          return;
        }
        unawaited(ref.read(authLookProvider.notifier).refresh());
        unawaited(ref.read(screenshotPolicyProvider.notifier).refresh());
        // Whatever happened while away (web edits, delivered captures), and saves the background job may have sent.
        if (ref.read(sessionProvider)) {
          ref.read(realtimeDispatcherProvider).requestFull();
          final pending = ref.read(pendingWritesProvider.notifier);
          unawaited(pending.load(force: true).then((_) => pending.flush()));
        }
        update.onResume().then((_) => update.check());
      },
      onStateChange: (state) {
        ref.read(appLockedProvider.notifier).onLifecycle(state);
        if (state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden ||
            state == AppLifecycleState.detached) {
          _resume.left();
          // A kill in the background must not drop a confirm or remove still waiting on its Undo.
          ref.read(reviewPendingProvider.notifier).flushWaiting();
        }
        final away = state != AppLifecycleState.resumed;
        if (away != _away && mounted) setState(() => _away = away);
      },
    );
  }

  /// The app lock is showing, or is due the moment the app is back in front: nothing a tap opens may show (or be marked
  /// read) before the person has unlocked. The tap reaches Dart before the resume is handled, so "due" is decided from
  /// the time away.
  bool _lockBlocks() =>
      ref.read(appLockEnabledProvider) &&
      (ref.read(appLockedProvider) || ref.read(appLockedProvider.notifier).isLockDue());

  /// A widget opened the app: show what it asked for (an add sheet, Activity or Budgets) once the app is unlocked
  /// and signed in (a locked phone shows the lock screen first and it follows the unlock). Signed out, it is dropped.
  void _openAddIfReady() {
    if (!mounted || !ref.read(widgetLaunchProvider)) return;
    if (ref.read(widgetLaunchProvider.notifier).expired()) return;
    // Still waiting for the stored key to be checked: "signed out" may only mean "not known yet", so keep the Add;
    // the session or settled listener comes back here with the answer.
    if (!ref.read(sessionSettledProvider) && !ref.read(sessionProvider)) return;
    if (!ref.read(sessionProvider)) {
      // Signed out for certain: the Add is dropped, not kept for a later connect (the person did not ask for it then).
      ref.read(widgetLaunchProvider.notifier).consume();
      return;
    }
    if (_lockBlocks()) return;
    final ctx = rootNavigatorContext;
    if (ctx == null) {
      // The router is not built yet: try again after the next frame.
      WidgetsBinding.instance.addPostFrameCallback((_) => _openAddIfReady());
      return;
    }
    final notifier = ref.read(widgetLaunchProvider.notifier);
    final asked = notifier.action;
    notifier.consume();
    switch (asked) {
      case 'activity':
        ref.read(routerProvider).go('/activity');
      case 'budgets':
        ref.read(routerProvider).go('/plan');
        ref.read(routerProvider).push('/plan/budgets');
      case 'income':
        addTransactionFlow(ctx, kind: 'income');
      case 'transfer':
        addTransactionFlow(ctx, kind: 'transfer');
      default:
        addTransactionFlow(ctx);
    }
  }

  /// A tap on a push notification opened the app: open what it names once the app is unlocked and signed in (the lock
  /// screen comes first). Signed out, it is dropped. The notification is marked read.
  void _openPushIfReady() {
    if (!mounted || !ref.read(pushLaunchProvider)) return;
    if (!ref.read(sessionSettledProvider) && !ref.read(sessionProvider)) return;
    if (!ref.read(sessionProvider)) {
      ref.read(pushLaunchProvider.notifier).consume();
      return;
    }
    if (_lockBlocks()) return;
    if (rootNavigatorContext == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openPushIfReady());
      return;
    }
    final notifier = ref.read(pushLaunchProvider.notifier);
    final id = notifier.id;
    final link = notifier.link ?? '';
    notifier.consume();
    if (id != null) unawaited(markOpenedRead(ProviderScope.containerOf(context), id));
    unawaited(openNotificationLink(ref.read(routerProvider), link));
  }

  /// Marks every element dirty (state is kept) so each amount is drawn again with the new currency sign.
  void _rebuildEverything() {
    void dirty(Element e) {
      e.markNeedsBuild();
      e.visitChildren(dirty);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(dirty);
    WidgetsBinding.instance.scheduleFrame();
  }

  bool _signingOut = false;

  /// Any API call answered 401: the session is gone. Sign out once, with a plain note on the sign-in screen.
  void _onUnauthorized() {
    if (_signingOut || !ref.read(sessionProvider) || ref.read(disconnectingProvider)) return;
    _signingOut = true;
    endSession(ProviderScope.containerOf(context), notice: sessionEndedNotice, tellServer: false, keepSaves: true)
        .whenComplete(() => _signingOut = false)
        .ignore();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    ScreenEvents.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    ref.listen(sessionProvider, (_, _) => _openAddIfReady());
    ref.listen(sessionSettledProvider, (_, _) => _openAddIfReady());
    ref.listen(unauthorizedTickProvider, (_, _) => _onUnauthorized());
    ref.listen(widgetLaunchProvider, (_, _) => _openAddIfReady());
    ref.listen(appLockedProvider, (_, _) => _openAddIfReady());
    ref.listen(sessionProvider, (_, _) => _openPushIfReady());
    ref.listen(sessionSettledProvider, (_, _) => _openPushIfReady());
    ref.listen(pushLaunchProvider, (_, _) => _openPushIfReady());
    ref.listen(appLockedProvider, (_, _) => _openPushIfReady());
    final themeMode = ref.watch(themeModeProvider);
    // Every amount is drawn by a plain function reading the base currency, so when it changes (the first load
    // for a non-rupee account that had no remembered base) every widget is asked to rebuild, keeping its state: a
    // sheet being typed in stays open. Nothing happens for a rupee account, or when the remembered base was right.
    ref.listen(baseCurrencyProvider, (prev, next) {
      if (prev != null && prev != next) _rebuildEverything();
    });
    // Nothing private is on screen before sign-in (the tour, sign-in, sign-up), so there is nothing to cover: a focus
    // loss there (the keyboard's autofill prompt, a system dialog) must not black the form out behind a logo. While
    // signing out the cover stays until the account's data is let go.
    final cover = ref.watch(privacyCoverProvider) &&
        (ref.watch(sessionProvider) || ref.watch(disconnectingProvider));
    // Locked only matters once there is data to protect.
    final locked = ref.watch(appLockedProvider) && ref.watch(appLockEnabledProvider) && ref.watch(sessionProvider);
    return MaterialApp.router(
      title: 'Trace',
      debugShowCheckedModeBanner: false,
      theme: _light,
      darkTheme: _dark,
      themeMode: themeMode,
      scrollBehavior: const _AppScrollBehavior(),
      builder: (context, child) => Stack(
        fit: StackFit.expand,
        children: [
          // While locked, the app below is invisible to screen readers too.
          ExcludeSemantics(excluding: locked, child: child ?? const SizedBox.shrink()),
          if (locked) const LockScreen(),
          if (_splash) SplashOverlay(onDone: () => setState(() => _splash = false)),
          // The lock screen already hides everything, so no cover over it.
          if (cover && _away && !locked) const _PrivacyCover(),
        ],
      ),
      routerConfig: router,
    );
  }
}

/// Opaque card shown while the app is in the background.
class _PrivacyCover extends StatelessWidget {
  const _PrivacyCover();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Theme.of(context).scaffoldBackgroundColor,
    child: const Center(child: BrandMark(size: 72)),
  );
}

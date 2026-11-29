import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/currencies.dart';
import '../../core/native/capture_native.dart';
import '../../core/native/munshi_native.dart';
import '../../core/prefs.dart';
import '../../core/providers.dart';
import '../../shared/haptics.dart';
import '../../shared/liquid_glass.dart';
import '../../shared/motion.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'munshi_controller.dart';
import 'munshi_popover.dart';
import 'voice_light.dart';

/// Entry of the home screen widget's floating window (`MunshiQuickActivity` runs this on its own Flutter engine).
/// Lighter than `main`: no splash, no realtime, no update check, no widget sync. It reads the saved key and
/// preferences, then shows Munshi over whatever is behind it.
Future<void> runMunshiQuick() async {
  WidgetsFlutterBinding.ensureInitialized();
  final native = PigeonCaptureNative();
  var connected = false;
  try {
    connected = (await native.credentialStatus().timeout(const Duration(seconds: 2))).connected;
  } catch (_) {
    // Treated as not connected: the window says so and offers the app.
  }
  SharedPreferences? prefs;
  try {
    prefs = await SharedPreferences.getInstance();
  } catch (_) {
    // Preferences fall back to defaults for this window.
  }
  restoreBaseCurrency(prefs);
  final container = ProviderContainer(
    overrides: [
      captureNativeProvider.overrideWithValue(native),
      prefsProvider.overrideWithValue(prefs),
      sessionProvider.overrideWith(() => Session(connected)),
      sessionSettledProvider.overrideWith(() => SessionSettled(true)),
    ],
    retry: (_, _) => null,
  );
  runApp(UncontrolledProviderScope(container: container, child: const MunshiQuickApp()));
}

/// The floating window's app: transparent, the same theme as the app.
class MunshiQuickApp extends ConsumerWidget {
  const MunshiQuickApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: ref.watch(themeModeProvider),
      home: const MunshiQuickWindow(),
    );
  }
}

/// Munshi as a card floating at the bottom of the home screen. Behind the card the home screen stays visible; a tap
/// there, or back, puts the window away. It never opens the app by itself: "Open app" does.
class MunshiQuickWindow extends ConsumerStatefulWidget {
  const MunshiQuickWindow({super.key});

  @override
  ConsumerState<MunshiQuickWindow> createState() => _MunshiQuickWindowState();
}

class _MunshiQuickWindowState extends ConsumerState<MunshiQuickWindow> {
  bool _seenOpen = false;

  bool get _connected => ref.read(sessionProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // No fingerprint here: like the home screen widgets it is read without opening the app, and Hide balance still
      // masks the figures. The app lock guards the app itself.
      if (_connected) ref.read(munshiProvider.notifier).open();
    });
  }

  void _close() => ref.read(munshiNativeProvider).closeQuick();

  @override
  Widget build(BuildContext context) {
    // The card was put away from inside (Not now): so is the window.
    ref.listen(munshiProvider.select((m) => m.open), (_, open) {
      if (open) {
        _seenOpen = true;
      } else if (_seenOpen) {
        _close();
      }
    });
    final s = ref.watch(munshiProvider);
    final connected = ref.watch(sessionProvider);
    final mq = MediaQuery.of(context);

    Widget card;
    if (!connected) {
      card = _InfoCard(
        title: 'Not connected',
        message: 'Open Expense Companion to connect, then ask Munshi from here.',
        primary: 'Open app',
        onPrimary: () => ref.read(munshiNativeProvider).openApp(),
      );
    } else {
      card = MunshiPopover(onOpenApp: () => ref.read(munshiNativeProvider).openApp());
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          VoiceLight(level: s.level, visible: s.listening),
          // Tap anywhere on the home screen behind to put Munshi away.
          Positioned.fill(
            child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _close),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpace.gutter,
                mq.padding.top + AppSpace.l,
                AppSpace.gutter,
                mq.padding.bottom + AppSpace.l + mq.viewInsets.bottom,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 420, maxHeight: mq.size.height * 0.7),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: Motion.reduced(context) ? 1 : 0.9, end: 1),
                  duration: Motion.of(context, Motion.base),
                  curve: Motion.settle,
                  builder: (_, v, child) => Opacity(
                    opacity: ((v - 0.9) / 0.1).clamp(0.0, 1.0),
                    child: Transform.scale(scale: v, alignment: Alignment.bottomCenter, child: child),
                  ),
                  child: SingleChildScrollView(child: card),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A short message card with one or two actions (not connected).
class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.title,
    required this.message,
    required this.primary,
    required this.onPrimary,
  });
  final String title;
  final String message;
  final String primary;
  final VoidCallback onPrimary;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return LiquidGlass(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.xl)),
      blur: 24,
      tint: Color.alphaBlend(c.card, c.bg),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.gutter),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: t.titleLarge),
            const SizedBox(height: AppSpace.s),
            Text(message, style: t.bodyMedium?.copyWith(color: c.ink2)),
            const SizedBox(height: AppSpace.l),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      Haptics.select();
                      onPrimary();
                    },
                    child: Text(primary),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/category_style.dart';
import '../../core/platform_capabilities.dart';
import '../../core/providers.dart';
import '../../shared/brand_mark.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'onboarding_store.dart';

/// First-run welcome tour: three pages, one idea each (what it does, why
/// it is safe, what you get), then on to Connect. Graphite look: warm
/// lamplight on the page, left-set Bricolage titles, and the captured payment
/// written onto a [HeroCard]. Skippable at any point,
/// swipeable, and the visuals drift at a different speed from the text so
/// the pages feel layered rather than flat.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  /// The width the visuals are drawn at (a phone's page less its margins); they scale down from here, never up.
  static const _visualWidth = 312.0;

  final _pages = PageController();
  double _page = 0;

  /// What the tour says. A phone that cannot capture bank messages (iOS) skips the page about it and words the privacy
  /// page for what it does have, so the tour never promises something the app cannot do there.
  List<({String title, String body, Widget visual})> _tour() {
    final captures = ref.read(platformCapabilitiesProvider).autoCapture;
    return [
      if (captures)
        (
          title: 'Every bank alert,\nturned into a record',
          body: 'Payment texts and bank-app notifications are read on this phone and added to your ledger. No typing.',
          visual: const _CaptureVisual(),
        ),
      (
        title: 'Private by design',
        body: captures
            ? 'Only real bank messages are kept. One-time passwords are dropped, and your sign-in stays in this phone\'s secure storage.'
            : 'Your sign-in stays in this phone\'s secure storage, and what the app saves here is encrypted. Nothing goes anywhere but your Trace account.',
        visual: _PrivacyVisual(captures: captures),
      ),
      (
        title: 'See where it goes',
        body: 'Balances, monthly spending and categories at a glance. Anything uncertain waits for one tap to confirm.',
        visual: const _InsightVisual(),
      ),
    ];
  }

  @override
  void initState() {
    super.initState();
    _pages.addListener(() => setState(() => _page = _pages.page ?? 0));
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    Haptics.success();
    ref.read(onboardingDoneProvider.notifier).set(true);
    await saveOnboardingDone();
    if (mounted) context.go('/sign-in');
  }

  void _next() {
    Haptics.select();
    if (_page.round() >= _tour().length - 1) {
      _finish();
    } else {
      _pages.nextPage(duration: Motion.of(context, const Duration(milliseconds: 420)), curve: Motion.settle);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final copy = _tour();
    final current = _page.round().clamp(0, copy.length - 1);
    final last = current == copy.length - 1;

    return Scaffold(
      body: Stack(
        children: [
          // Lamplight on the page: a warm ember pool from the top that drifts with the swipe, graphite from below.
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0.7 - _page * 0.5, -1.1),
                  radius: 1.1,
                  colors: [
                    c.hero.withValues(alpha: context.brightness == Brightness.dark ? 0.22 : 0.18),
                    c.hero.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-1.0, 1.1),
                  radius: 1.0,
                  colors: [
                    AppFixed.glowSlate.withValues(alpha: context.brightness == Brightness.dark ? 0.28 : 0.10),
                    AppFixed.glowSlate.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                SizedBox(
                  height: 56,
                  child: Row(
                    children: [
                      const SizedBox(width: AppSpace.gutter + 4),
                      const BrandMark(size: 30, shadow: false),
                      const Spacer(),
                      AnimatedOpacity(
                        opacity: last ? 0 : 1,
                        duration: Motion.of(context, Motion.base),
                        child: TextButton(
                          onPressed: last ? null : _finish,
                          child: Text('Skip', style: t.labelLarge?.copyWith(color: c.ink2, fontSize: 16)),
                        ),
                      ),
                      const SizedBox(width: AppSpace.s),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _pages,
                    itemCount: copy.length,
                    physics: const BouncingScrollPhysics(),
                    onPageChanged: (_) => Haptics.select(),
                    itemBuilder: (context, i) {
                      final delta = (_page - i).clamp(-1.0, 1.0);
                      final active = 1 - delta.abs();
                      // The visual takes what room is left and shrinks to fit it; when the words alone need more than
                      // the page (big text) the page scrolls instead of clipping them.
                      return Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: AppLayout.contentMedium),
                          child: LayoutBuilder(
                            builder: (context, box) => SingleChildScrollView(
                              padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter + 8),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(minHeight: box.maxHeight),
                                child: IntrinsicHeight(
                                  child: Column(
                                    children: [
                                      Expanded(
                                        child: Opacity(
                                          opacity: active.clamp(0.0, 1.0),
                                          child: Transform.translate(
                                            offset: Offset(-delta * 90, 0),
                                            child: Transform.scale(
                                              scale: 0.92 + 0.08 * active,
                                              // An illustration, drawn at phone width: its words stop growing at 130%.
                                              child: Center(
                                                child: MediaQuery.withClampedTextScaling(
                                                  maxScaleFactor: 1.3,
                                                  child: FittedBox(
                                                    fit: BoxFit.scaleDown,
                                                    child: SizedBox(width: _visualWidth, child: copy[i].visual),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      Opacity(
                                        opacity: Curves.easeOut.transform(active.clamp(0.0, 1.0)),
                                        child: Transform.translate(
                                          offset: Offset(-delta * 28, 0),
                                          child: SizedBox(
                                            width: double.infinity,
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Semantics(
                                                  header: true,
                                                  child: Text(
                                                    copy[i].title,
                                                    style: t.displaySmall?.copyWith(
                                                      fontSize: 32,
                                                      height: 1.1,
                                                      letterSpacing: -0.8,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(height: AppSpace.m),
                                                Text(
                                                  copy[i].body,
                                                  style: t.bodyLarge?.copyWith(color: c.ink2, height: 1.45),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: AppSpace.l),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                _Dots(count: copy.length, page: _page),
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpace.gutter + 8, AppSpace.l, AppSpace.gutter + 8, AppSpace.l),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _next,
                      child: AnimatedSwitcher(
                        duration: Motion.of(context, Motion.fast),
                        child: Text(last ? 'Get started' : 'Continue', key: ValueKey(last)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.page});
  final int count;
  final double page;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      label: 'Page ${page.round() + 1} of $count',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: 8 + 18 * (1 - (page - i).abs().clamp(0.0, 1.0)),
              height: 8,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                color: Color.lerp(c.ink3.withValues(alpha: 0.4), c.primary, (1 - (page - i).abs()).clamp(0.0, 1.0)),
              ),
            ),
        ],
      ),
    );
  }
}

/// Loops a 0..1 value forever (skipped under reduced motion: holds 1).
class _Loop extends StatefulWidget {
  const _Loop({required this.duration, required this.builder});
  final Duration duration;
  final Widget Function(BuildContext context, double t) builder;

  @override
  State<_Loop> createState() => _LoopState();
}

class _LoopState extends State<_Loop> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.duration);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (Motion.reduced(context)) {
      _c.value = 1;
    } else {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      AnimatedBuilder(animation: _c, builder: (context, _) => widget.builder(context, _c.value));
}

/// Page 1: a bank text on top, the clean ledger row it becomes below,
/// with a pulse travelling between them.
class _CaptureVisual extends StatelessWidget {
  const _CaptureVisual();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return _Loop(
      duration: const Duration(milliseconds: 3600),
      builder: (context, v) {
        // 0..0.35 text visible alone, then the pulse, then the row lights up.
        final pulse = ((v - 0.3) / 0.35).clamp(0.0, 1.0);
        final row = Curves.easeOutCubic.transform(((v - 0.55) / 0.2).clamp(0.0, 1.0));
        final fadeOut = ((v - 0.92) / 0.08).clamp(0.0, 1.0);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Transform.rotate(
              angle: -0.03,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c.card,
                  borderRadius: BorderRadius.circular(AppRadii.lg),
                  boxShadow: AppShadows.lg(context.brightness),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.gutter),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(color: RowColors.green, borderRadius: BorderRadius.circular(7)),
                            child: const Icon(Icons.sms_rounded, size: 16, color: Colors.white),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'VM-HDFCBK',
                            style: t.labelMedium?.copyWith(fontWeight: FontWeight.w600, color: c.ink),
                          ),
                          const Spacer(),
                          Text('now', style: t.bodySmall),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text.rich(
                        TextSpan(
                          style: t.bodyMedium?.copyWith(color: c.ink, height: 1.35),
                          children: [
                            const TextSpan(text: 'Rs '),
                            TextSpan(
                              text: '349.00',
                              style: TextStyle(fontWeight: FontWeight.w700, color: Color.lerp(c.ink, c.primary, pulse)),
                            ),
                            const TextSpan(text: ' debited from A/c XX1234 to VPA '),
                            TextSpan(
                              text: 'swiggy@icici',
                              style: TextStyle(fontWeight: FontWeight.w700, color: Color.lerp(c.ink, c.primary, pulse)),
                            ),
                            const TextSpan(text: '. UPI Ref 426912345678'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SizedBox(
              height: 64,
              child: Center(
                child: Opacity(
                  opacity: (1 - fadeOut) * (pulse > 0 ? 1 : 0.35),
                  child: Transform.translate(
                    offset: Offset(0, (pulse - 0.5) * 18),
                    child: Icon(Icons.south_rounded, size: 30, color: c.hero),
                  ),
                ),
              ),
            ),
            // The same payment, written into the ledger: the one ledger page of the tour.
            Opacity(
              opacity: 0.25 + 0.75 * row,
              child: Transform.scale(
                scale: 0.97 + 0.03 * row,
                child: HeroCard(
                  padding: const EdgeInsets.fromLTRB(AppSpace.l + 4, AppSpace.gutter, AppSpace.gutter, AppSpace.gutter),
                  child: Builder(
                    builder: (context) {
                      final ink = context.colors;
                      final it = Theme.of(context).textTheme;
                      return Row(
                        children: [
                          const CategoryTile(category: 'food', size: 46),
                          const SizedBox(width: AppSpace.m),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Swiggy', style: it.titleMedium?.copyWith(color: ink.ink)),
                                const SizedBox(height: 2),
                                Text('Food, added just now', style: it.bodySmall?.copyWith(color: ink.ink2)),
                              ],
                            ),
                          ),
                          Text('−₹349.00', style: moneyStyle(context, size: 17, color: ink.expense)),
                        ],
                      );
                    },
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

/// Page 2: a lock at the centre of slowly pulsing rings, with the three
/// guarantees as chips.
class _PrivacyVisual extends StatelessWidget {
  const _PrivacyVisual({required this.captures});

  /// False where the phone cannot read bank messages: the chips then describe what it does protect.
  final bool captures;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    Widget chip(IconData icon, String label) => DecoratedBox(
      decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(AppRadii.pill)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 9, 16, 9),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: c.income),
            const SizedBox(width: 8),
            Text(
              label,
              style: t.labelMedium?.copyWith(color: c.ink, fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 220,
          height: 220,
          child: _Loop(
            duration: const Duration(milliseconds: 3200),
            builder: (context, v) => CustomPaint(
              painter: _RingsPainter(t: v, color: c.hero),
              child: Center(
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(30),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: AppGradients.hero,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppFixed.glowEmber.withValues(alpha: 0.28),
                        blurRadius: 28,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.lock_rounded, size: 46, color: AppFixed.glowEmber),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.s),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            if (captures)
              chip(Icons.password_rounded, 'OTPs never kept')
            else
              chip(Icons.key_rounded, 'Key in secure storage'),
            chip(Icons.enhanced_encryption_rounded, 'Encrypted on-device'),
            if (captures)
              chip(Icons.account_balance_rounded, 'Bank senders only')
            else
              chip(Icons.dns_rounded, 'Your server only'),
          ],
        ),
      ],
    );
  }
}

class _RingsPainter extends CustomPainter {
  _RingsPainter({required this.t, required this.color});
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    for (var i = 0; i < 3; i++) {
      final p = (t + i / 3) % 1;
      final r = 52 + p * 58;
      canvas.drawCircle(
        centre,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = color.withValues(alpha: (1 - p) * 0.35),
      );
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.t != t || old.color != color;
}

/// Page 3: a donut that fills in category by category, with its legend.
class _InsightVisual extends StatelessWidget {
  const _InsightVisual();

  static const _data = [
    ('groceries', 0.35),
    ('shopping', 0.27),
    ('food', 0.19),
    ('transport', 0.12),
    ('entertainment', 0.07),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 230,
          height: 230,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: Motion.of(context, const Duration(milliseconds: 1400)),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => CustomPaint(
              painter: _DonutPainter(
                progress: v,
                track: c.card2,
                slices: [for (final (cat, share) in _data) (categoryStyle(cat).color, share)],
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('This month', style: t.bodySmall),
                    const SizedBox(height: 2),
                    Text('₹23,450', style: moneyStyle(context, size: 30)),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.m),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (final cat in const ['groceries', 'shopping', 'food']) ...[
              CategoryTile(category: cat, size: 40),
              const SizedBox(width: AppSpace.s),
            ],
            DecoratedBox(
              decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(14)),
              child: SizedBox(
                width: 40,
                height: 40,
                child: Center(
                  child: Text('+2', style: t.labelMedium?.copyWith(color: c.ink2)),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({required this.progress, required this.track, required this.slices});
  final double progress;
  final Color track;
  final List<(Color, double)> slices;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 26.0;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = track,
    );
    const gap = 0.05;
    var start = -math.pi / 2;
    final total = math.pi * 2 * progress;
    var used = 0.0;
    for (final (color, share) in slices) {
      final full = share * math.pi * 2;
      final sweep = math.min(full, math.max(0.0, total - used)) - gap;
      used += full;
      if (sweep <= 0) {
        start += full;
        continue;
      }
      canvas.drawArc(
        rect,
        start + gap / 2,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = color,
      );
      start += full;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) => old.progress != progress || old.track != track;
}

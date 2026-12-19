import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/money.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'motion.dart';
import 'scale.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Where a save button is: waiting for a tap, sending, or sent.
enum SavePhase { idle, busy, done }

/// Primary action of a form sheet. The label gives way to a spinner while
/// the request runs and to a check once it went through, so the person sees
/// the result on the button they just pressed. The colour never changes:
/// the state is carried by the icon and the words.
class ProgressButton extends StatelessWidget {
  const ProgressButton({
    super.key,
    required this.label,
    required this.phase,
    required this.onPressed,
    this.doneLabel = 'Saved',
    this.destructive = false,
  });
  final String label;
  final SavePhase phase;

  /// Null while the form is not valid; ignored while busy or done.
  final VoidCallback? onPressed;
  final String doneLabel;

  /// The expense red instead of the primary black: the button of a permanent loss (Delete account).
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final settled = phase != SavePhase.idle;
    return FilledButton(
      onPressed: phase == SavePhase.idle ? onPressed : null,
      style: FilledButton.styleFrom(
        backgroundColor: destructive ? c.expense : null,
        foregroundColor: destructive ? c.onPrimary : null,
        disabledBackgroundColor: settled ? (destructive ? c.expense : c.primary) : (destructive ? c.expense.withValues(alpha: 0.35) : null),
        disabledForegroundColor: settled ? c.onPrimary : (destructive ? c.onPrimary.withValues(alpha: 0.7) : null),
      ),
      child: AnimatedSwitcher(
        duration: Motion.of(context, Motion.base),
        switchInCurve: Motion.settle,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: ScaleTransition(
            scale: Tween(begin: 0.85, end: 1.0).animate(a),
            child: child,
          ),
        ),
        child: switch (phase) {
          SavePhase.idle => Text(
            label,
            key: const ValueKey('idle'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          SavePhase.busy => const SizedBox(
            key: ValueKey('busy'),
            height: 22,
            width: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              semanticsLabel: 'Saving',
            ),
          ),
          SavePhase.done => Semantics(
            key: const ValueKey('done'),
            liveRegion: true,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(LucideIcons.check, size: 22),
                const SizedBox(width: AppSpace.s),
                Flexible(
                  child: Text(
                    doneLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        },
      ),
    );
  }
}

/// Groups the digits of an amount as they are typed, like the figures around it (audit H20): "5000" becomes "5,000",
/// and on INR "1250000" becomes "12,50,000" (the lakh grouping of `formatPaise`). Commas and everything but digits and
/// the first dot are dropped first, so a pasted "1,250.5" works; `parseRupeesToPaise` strips the commas again. The
/// cursor stays after the same digit.
class AmountGroupingFormatter extends TextInputFormatter {
  const AmountGroupingFormatter({this.decimals = 2});

  /// [raw] with its integer part grouped (the part after the first dot is kept as typed).
  static String group(String raw, {bool indian = true}) {
    final dot = raw.indexOf('.');
    final whole = (dot < 0 ? raw : raw.substring(0, dot)).replaceAll(RegExp(r'[^\d]'), '');
    final frac = dot < 0 ? null : raw.substring(dot + 1).replaceAll(RegExp(r'[^\d]'), '');
    final b = StringBuffer();
    for (var i = 0; i < whole.length; i++) {
      final left = whole.length - i; // digits from here to the end of the integer part
      if (i > 0) {
        final comma = indian ? (left == 3 || (left > 3 && (left - 3) % 2 == 0)) : left % 3 == 0;
        if (comma) b.write(',');
      }
      b.write(whole[i]);
    }
    return frac == null ? b.toString() : '${b.toString()}.$frac';
  }

  /// Whole digits an amount may have (`parseRupeesToPaise` takes 9).
  static const maxWholeDigits = 9;

  /// Decimals allowed (2 for INR); more are rejected.
  final int decimals;

  /// Whether [raw] (commas allowed in the whole part) is an amount this field accepts: digits, at most one dot, at
  /// most [maxWholeDigits] whole digits and [decimals] decimals. "1.250,50" (a comma after the dot) is not.
  static bool accepts(String raw, {int decimals = 2}) {
    if (!RegExp(r'^[\d,]*\.?\d*$').hasMatch(raw)) return false;
    final dot = raw.indexOf('.');
    final whole = (dot < 0 ? raw : raw.substring(0, dot)).replaceAll(',', '');
    final frac = dot < 0 ? '' : raw.substring(dot + 1);
    return whole.length <= maxWholeDigits && frac.length <= decimals;
  }

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final text = newValue.text;
    if (!accepts(text, decimals: decimals)) return oldValue;
    final grouped = group(text, indian: baseCurrencyCode == 'INR');
    if (grouped == text) return newValue;
    // Keep the cursor after the same number of digits (and a typed dot).
    final cursor = newValue.selection.baseOffset.clamp(0, text.length);
    final before = text.substring(0, cursor).replaceAll(RegExp(r'[^\d.]'), '').length;
    var seen = 0;
    var at = grouped.length;
    if (before == 0) at = 0;
    for (var i = 0; i < grouped.length && before > 0; i++) {
      if (grouped[i] != ',') seen++;
      if (seen == before) {
        at = i + 1;
        break;
      }
    }
    return TextEditingValue(text: grouped, selection: TextSelection.collapsed(offset: at));
  }
}

/// The amount a sheet is about, typed straight into a big figure with a
/// small rupee sign beside it. Shrinks to fit rather than wrapping, so a
/// long amount or 200% text still reads as one number.
///
/// Digits are grouped as they are typed ([AmountGroupingFormatter]), and a figure already in [controller] when the
/// field opens is grouped too, so the field matches the "₹5,000.00" lines around it. Read the value with
/// `parseRupeesToPaise`, which ignores the commas.
class HeroAmountField extends StatefulWidget {
  const HeroAmountField({
    super.key,
    required this.controller,
    required this.semanticLabel,
    this.focusNode,
    this.enabled = true,
    this.inputFormatters,
    this.onChanged,
    this.fieldKey,
    this.hintText = '0',
  });
  final TextEditingController controller;

  /// What the empty field shows: "0", or dots while balances are hidden and the stored figure must not be drawn.
  final String hintText;

  /// Spoken name of the field ("Monthly limit"); the figure itself has no label on screen.
  final String semanticLabel;
  final FocusNode? focusNode;
  final bool enabled;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final Key? fieldKey;

  @override
  State<HeroAmountField> createState() => _HeroAmountFieldState();
}

class _HeroAmountFieldState extends State<HeroAmountField> {
  /// What the TextField edits: always the grouped text, built before the first frame without touching the caller's
  /// controller (a sheet listens to it and may not setState during a build). The caller's controller follows it.
  late final TextEditingController _view = TextEditingController(text: _grouped(widget.controller.text));
  bool _syncing = false;

  static String _grouped(String t) => t.isEmpty ? t : AmountGroupingFormatter.group(t, indian: baseCurrencyCode == 'INR');

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_fromOuter);
    _view.addListener(_fromView);
    // The caller's own text is grouped after the first frame; the field shows it grouped from the first.
    WidgetsBinding.instance.addPostFrameCallback((_) => _fromView());
  }

  @override
  void didUpdateWidget(HeroAmountField old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_fromOuter);
      widget.controller.addListener(_fromOuter);
      _view.text = _grouped(widget.controller.text);
      WidgetsBinding.instance.addPostFrameCallback((_) => _fromView());
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_fromOuter);
    _view.dispose();
    super.dispose();
  }

  void _fromView() {
    if (!mounted || _syncing || widget.controller.text == _view.text) return;
    _syncing = true;
    widget.controller.value = _view.value;
    _syncing = false;
  }

  void _fromOuter() {
    if (_syncing) return;
    final g = _grouped(widget.controller.text);
    if (g == _view.text) return;
    _syncing = true;
    _view.value = TextEditingValue(text: g, selection: TextSelection.collapsed(offset: g.length));
    _syncing = false;
    // An outside write that was not grouped: group it too, once this event is over.
    WidgetsBinding.instance.addPostFrameCallback((_) => _fromView());
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final big = moneyFor(context, MoneySize.hero);
    return Semantics(
      label: widget.semanticLabel,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ExcludeSemantics(
              child: Text(
                currencySymbol(baseCurrencyCode),
                style: moneyFor(context, MoneySize.large, color: c.ink3),
              ),
            ),
            const SizedBox(width: AppSpace.xs),
            IntrinsicWidth(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 40),
                child: TextField(
                  key: widget.fieldKey,
                  controller: _view,
                  focusNode: widget.focusNode,
                  enabled: widget.enabled,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [...?widget.inputFormatters, const AmountGroupingFormatter()],
                  onChanged: widget.onChanged,
                  textAlign: TextAlign.center,
                  style: big,
                  cursorColor: c.link,
                  cursorHeight: 44,
                  decoration: InputDecoration(
                    isCollapsed: true,
                    filled: false,
                    // The big figure is a field: an underline in the field border (3:1, WCAG 1.4.11), the ink at 2px
                    // while typing.
                    border: UnderlineInputBorder(borderSide: BorderSide(color: c.fieldBorder)),
                    enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: c.fieldBorder)),
                    focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: c.ink, width: 2)),
                    disabledBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: c.fieldBorder.withValues(alpha: 0.4)),
                    ),
                    contentPadding: const EdgeInsets.only(bottom: AppSpace.xs),
                    hintText: widget.hintText,
                    hintStyle: big.copyWith(
                      color: c.ink3.withValues(alpha: 0.55),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A progress ring drawn straight from [value] with no easing, for a value
/// the finger is dragging (a slider): feedback has to stay glued to the
/// touch, so it does not chase the value the way `ProgressRing` does.
class LiveRing extends StatelessWidget {
  const LiveRing({
    super.key,
    required this.value,
    required this.color,
    this.size = 64,
    this.stroke = 6,
    this.child,
  });
  final double value;
  final Color color;
  final double size;
  final double stroke;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // The ring grows with the text so a figure like "80%" stays inside it; the figure shrinks only as a last resort.
    final box = scaledIconSize(context, size);
    return SizedBox(
      width: box,
      height: box,
      child: CustomPaint(
        painter: _LiveRingPainter(
          value.clamp(0.0, 1.0),
          color,
          c.ink.withValues(alpha: 0.09),
          stroke,
        ),
        child: Center(child: child == null ? null : FittedBox(fit: BoxFit.scaleDown, child: child)),
      ),
    );
  }
}

class _LiveRingPainter extends CustomPainter {
  _LiveRingPainter(this.value, this.color, this.track, this.stroke);
  final double value;
  final Color color;
  final Color track;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect =
        Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;
    canvas.drawArc(rect, 0, math.pi * 2, false, p..color = track);
    if (value > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * value,
        false,
        p..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_LiveRingPainter old) =>
      old.value != value || old.color != color || old.track != track;
}

/// A [LiveRing] that eases to a new [value] (a tap changed it, nothing is
/// dragging): starts from where the ring is now, never from zero or the
/// target, so a second change mid-flight does not jump.
class EasedRing extends StatelessWidget {
  const EasedRing({
    super.key,
    required this.value,
    required this.color,
    this.size = 64,
    this.stroke = 6,
    this.child,
  });
  final double value;
  final Color color;
  final double size;
  final double stroke;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.isNaN ? 0.0 : value.clamp(0.0, 1.0)),
      duration: Motion.of(context, const Duration(milliseconds: 500)),
      curve: Motion.settle,
      builder: (_, v, child) => LiveRing(
        value: v,
        color: color,
        size: size,
        stroke: stroke,
        child: child,
      ),
      child: child,
    );
  }
}

/// Fades the bottom edge of a scrolling body into the sheet, so content
/// slides under the pinned action instead of being cut by a hard edge.
class ScrollFade extends StatelessWidget {
  const ScrollFade({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (r) => const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Colors.white, Colors.white, Colors.transparent],
      stops: [0, 0.93, 1],
    ).createShader(r),
    child: child,
  );
}

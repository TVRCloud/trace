import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/backup_api.dart';
import '../../shared/motion.dart';
import '../../theme/tokens.dart';

/// How good a passphrase is, in three steps. The server only enforces the length; the steps nudge toward a few
/// random words, which a stolen file is far harder to guess than a short mixed-up word.
enum PassphraseStrength {
  tooShort('Use at least 12 characters'),
  okay('Okay. A few random words is stronger'),
  strong('Strong');

  const PassphraseStrength(this.label);
  final String label;

  /// 0 to 3 filled segments.
  int get segments => switch (this) {
    tooShort => 1,
    okay => 2,
    strong => 3,
  };
}

/// Length, plus a bonus for several separate words (a phrase), since a phrase of the same length is easier to
/// remember and no easier to guess.
PassphraseStrength passphraseStrength(String s) {
  final n = s.length;
  if (n < minPassphraseLength) return PassphraseStrength.tooShort;
  final words = s
      .trim()
      .split(RegExp(r'\s+'))
      .where((w) => w.length >= 3)
      .length;
  if (n >= 20 || (n >= 16 && words >= 3)) return PassphraseStrength.strong;
  return PassphraseStrength.okay;
}

/// A passphrase box: hidden by default with a reveal button, and set up so the keyboard does not learn it,
/// suggest it or fill it in elsewhere. The text lives only in [controller], which the caller clears and
/// disposes.
class PassphraseField extends StatefulWidget {
  const PassphraseField({
    super.key,
    this.fieldKey,
    required this.controller,
    required this.label,
    this.enabled = true,
    this.onSubmitted,
    this.textInputAction,
    this.focusNode,
    this.errorText,
  });

  final Key? fieldKey;
  final TextEditingController controller;
  final String label;
  final bool enabled;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? textInputAction;
  final FocusNode? focusNode;
  final String? errorText;

  @override
  State<PassphraseField> createState() => _PassphraseFieldState();
}

class _PassphraseFieldState extends State<PassphraseField> {
  bool _shown = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      label: widget.label,
      textField: true,
      child: TextField(
        key: widget.fieldKey,
        controller: widget.controller,
        focusNode: widget.focusNode,
        enabled: widget.enabled,
        obscureText: !_shown,
        enableSuggestions: false,
        autocorrect: false,
        enableIMEPersonalizedLearning: false,
        smartDashesType: SmartDashesType.disabled,
        smartQuotesType: SmartQuotesType.disabled,
        autofillHints: null,
        keyboardType: TextInputType.visiblePassword,
        textInputAction: widget.textInputAction,
        onSubmitted: widget.onSubmitted,
        maxLength: maxPassphraseLength,
        decoration: InputDecoration(
          filled: true,
          fillColor: c.ink.withValues(alpha: 0.07),
          labelText: widget.label,
          counterText: '',
          errorText: widget.errorText,
          suffixIcon: IconButton(
            tooltip: _shown ? 'Hide passphrase' : 'Show passphrase',
            onPressed: widget.enabled
                ? () => setState(() => _shown = !_shown)
                : null,
            icon: Icon(_shown ? LucideIcons.eyeOff : LucideIcons.eye, size: 20),
          ),
        ),
      ),
    );
  }
}

/// Three segments that fill as the passphrase gets stronger, with the words beside them so colour is never the
/// only signal.
class StrengthMeter extends StatelessWidget {
  const StrengthMeter({super.key, required this.strength, required this.empty});
  final PassphraseStrength strength;
  final bool empty;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final tone = switch (strength) {
      PassphraseStrength.tooShort => c.ink3,
      PassphraseStrength.okay => RowColors.amber,
      PassphraseStrength.strong => c.income,
    };
    final filled = empty ? 0 : strength.segments;
    return Semantics(
      label: empty
          ? 'Passphrase strength: not typed yet'
          : 'Passphrase strength: ${strength.label}',
      excludeSemantics: true,
      child: Row(
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: AppSpace.xs),
            AnimatedContainer(
              duration: Motion.of(context, Motion.base),
              curve: Motion.settle,
              width: 28,
              height: 6,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.pill),
                color: i < filled ? tone : c.ink.withValues(alpha: 0.12),
              ),
            ),
          ],
          const SizedBox(width: AppSpace.m),
          Expanded(
            child: Text(
              empty ? 'At least 12 characters' : strength.label,
              style: t.bodySmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

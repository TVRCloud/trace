import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/auth/auth_look.dart';
import '../../shared/brand_mark.dart';
import '../../shared/motion.dart';
import '../../shared/scale.dart';
import '../../theme/tokens.dart';
import 'sign_up_steps.dart';

/// The look the open auth screen was built in (fixed while it is open).
class AuthLookScope extends InheritedWidget {
  const AuthLookScope({super.key, required this.look, required super.child});
  final AuthLook look;

  static AuthLook of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AuthLookScope>()?.look ?? AuthLook.dark;

  @override
  bool updateShouldNotify(AuthLookScope old) => look != old.look;
}

/// A squircle (continuous corners): the shape of the auth fields, the sheet and the visual's card.
ContinuousRectangleBorder squircle(double radius, {BorderSide side = BorderSide.none}) =>
    ContinuousRectangleBorder(borderRadius: BorderRadius.circular(radius * 2), side: side);

/// Text field: a short label above, a solid 56-tall squircle with a 1px border (1.5 focused or in error), no glow, no
/// underline. Password fields end in an eye button that has its own fixed room, so showing the text moves nothing.
class AuthTextField extends StatefulWidget {
  const AuthTextField({
    super.key,
    required this.label,
    required this.controller,
    this.placeholder,
    this.error,
    this.secure = false,
    this.autofocus = false,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.autofillHints,
    this.textInputAction,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.maxLength,
  });

  final String label;
  final TextEditingController controller;
  final String? placeholder;
  final String? error;
  final bool secure;
  final bool autofocus;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final int? maxLength;

  @override
  State<AuthTextField> createState() => _AuthTextFieldState();
}

class _AuthTextFieldState extends State<AuthTextField> {
  late final FocusNode _node = widget.focusNode ?? FocusNode();
  bool _focused = false;
  bool _visible = false;

  void _onFocus() => setState(() => _focused = _node.hasFocus);

  @override
  void initState() {
    super.initState();
    _node.addListener(_onFocus);
  }

  @override
  void dispose() {
    _node.removeListener(_onFocus);
    if (widget.focusNode == null) _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final dark = AuthLookScope.of(context) == AuthLook.dark;
    final hasError = widget.error != null;
    final active = _focused || hasError;
    // The sheet look sits on the light or dark page, so its outline is the shared field border (3:1, WCAG 1.4.11) and
    // focus is the ink; the dark look keeps its glass edge and ember focus on the always-dark backdrop.
    final border = hasError
        ? c.expense
        : (_focused ? (dark ? c.hero : c.ink) : (dark ? c.glassBorder : c.fieldBorder));
    const none = InputBorder.none;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            widget.label,
            style: t.labelMedium?.copyWith(color: hasError ? c.expense : c.ink2),
          ),
        ),
        const SizedBox(height: AppSpace.s),
        // DecoratedBox, not Container: a border drawn by a decoration never takes room from the child, so going from
        // 1 to 1.5 on focus cannot move the text.
        DecoratedBox(
          decoration: ShapeDecoration(
            color: dark ? c.card : c.bg,
            shape: squircle(AppRadii.md, side: BorderSide(color: border, width: active ? 1.5 : 1)),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.button),
            child: Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: AppSpace.gutter, right: AppSpace.s),
                    child: TextField(
                      controller: widget.controller,
                      focusNode: _node,
                      autofocus: widget.autofocus,
                      obscureText: widget.secure && !_visible,
                      keyboardType: widget.keyboardType,
                      textCapitalization: widget.textCapitalization,
                      textInputAction: widget.textInputAction,
                      autofillHints: widget.autofillHints,
                      autocorrect: false,
                      enableSuggestions: !widget.secure,
                      maxLength: widget.maxLength,
                      maxLengthEnforcement: MaxLengthEnforcement.none,
                      inputFormatters: widget.maxLength == null ? null : [LengthLimitingTextInputFormatter(widget.maxLength! + 64)],
                      onChanged: widget.onChanged,
                      onSubmitted: widget.onSubmitted,
                      cursorColor: c.hero,
                      style: t.bodyLarge?.copyWith(color: c.ink),
                      decoration: InputDecoration(
                        hintText: widget.placeholder,
                        hintStyle: t.bodyLarge?.copyWith(color: c.ink3),
                        filled: false,
                        isDense: true,
                        counterText: '',
                        contentPadding: const EdgeInsets.symmetric(vertical: AppSpace.gutter),
                        border: none,
                        enabledBorder: none,
                        focusedBorder: none,
                        errorBorder: none,
                        focusedErrorBorder: none,
                        disabledBorder: none,
                      ),
                    ),
                  ),
                ),
                if (widget.secure)
                  Semantics(
                    button: true,
                    label: _visible ? 'Hide password' : 'Show password, it will be visible on screen',
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _visible = !_visible),
                      child: SizedBox.square(
                        dimension: 48,
                        child: Icon(_visible ? LucideIcons.eyeOff : LucideIcons.eye, size: scaledIconSize(context, 20), color: c.ink2),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (hasError)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.only(top: AppSpace.s, left: 2, right: 2),
              child: Text(widget.error!, style: t.bodySmall?.copyWith(color: c.expense)),
            ),
          ),
      ],
    );
  }
}

/// The big question or greeting at the top of a form, with one quiet line under it.
class AuthTitle extends StatelessWidget {
  const AuthTitle({super.key, required this.title, this.subtitle});
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final dark = AuthLookScope.of(context) == AuthLook.dark;
    return Padding(
      padding: EdgeInsets.only(top: dark ? AppSpace.xl + AppSpace.l : 0, bottom: dark ? AppSpace.l : AppSpace.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: dark
                  ? t.displaySmall?.copyWith(color: c.ink)
                  : t.headlineSmall?.copyWith(color: c.ink),
            ),
          ),
          if (subtitle != null) ...[
            SizedBox(height: dark ? AppSpace.s : AppSpace.xs),
            Text(subtitle!, style: (dark ? t.bodyLarge : t.bodyMedium)?.copyWith(color: c.ink2)),
          ],
        ],
      ),
    );
  }
}

/// Back button (or the brand mark on the first screen) and, in the sign-up flow, the step progress.
class AuthTopBar extends StatelessWidget {
  const AuthTopBar({super.key, this.onBack, this.step, this.total});
  final VoidCallback? onBack;
  final int? step;
  final int? total;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s),
      child: Row(
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.tapTarget, minWidth: AppSizes.tapTarget),
            child: onBack != null
                ? Semantics(
                    button: true,
                    label: 'Back',
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onBack,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Icon(LucideIcons.chevronLeft, size: 28, color: c.ink),
                      ),
                    ),
                  )
                : const Align(alignment: Alignment.centerLeft, child: BrandMark(size: 40, shadow: false)),
          ),
          if (total != null) ...[
            const SizedBox(width: AppSpace.l),
            Expanded(
              child: Semantics(
                label: 'Step ${(step ?? 0) + 1} of $total',
                excludeSemantics: true,
                child: Row(
                  children: [
                    for (var i = 0; i < total!; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(child: _Segment(done: i <= (step ?? 0))),
                    ],
                  ],
                ),
              ),
            ),
          ] else
            const Spacer(),
        ],
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({required this.done});
  final bool done;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.pill),
      child: SizedBox(
        height: 3,
        child: ColoredBox(
          color: c.card2,
          child: AnimatedFractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: done ? 1 : 0,
            duration: Motion.of(context, const Duration(milliseconds: 260)),
            child: ColoredBox(color: c.hero),
          ),
        ),
      ),
    );
  }
}

/// The primary button: full width, a spinner in place of the label while it works.
class AuthButton extends StatelessWidget {
  const AuthButton({super.key, required this.label, required this.onPressed, this.loading = false, this.secondary = false});
  final String label;
  final VoidCallback onPressed;
  final bool loading;
  final bool secondary;

  @override
  Widget build(BuildContext context) {
    final child = loading
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: AppSpace.m),
              Flexible(child: Text(label, semanticsLabel: '$label, working', textAlign: TextAlign.center)),
            ],
          )
        : Text(label, textAlign: TextAlign.center);
    final cb = loading ? null : onPressed;
    return SizedBox(
      width: double.infinity,
      child: secondary
          ? OutlinedButton(onPressed: cb, child: child)
          : FilledButton(onPressed: cb, child: child),
    );
  }
}

/// "New to Trace? Create account" under the main button. Wraps under big text.
class ModeLink extends StatelessWidget {
  const ModeLink({super.key, required this.signIn, required this.onPressed});
  final bool signIn;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(signIn ? 'New to Trace?' : 'Already have an account?', style: t.bodyMedium?.copyWith(color: c.ink2)),
        TextButton(onPressed: onPressed, child: Text(signIn ? 'Create account' : 'Sign in')),
      ],
    );
  }
}

/// A whole-form message (wrong password, rate limit, "session ended") above the fields.
class AuthMessage extends StatelessWidget {
  const AuthMessage({super.key, required this.message, this.warn = true});
  final String message;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final color = warn ? c.expense : c.ink2;
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.m),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2, right: AppSpace.s),
              child: Icon(warn ? LucideIcons.circleAlert : LucideIcons.info, size: 16, color: color),
            ),
            Expanded(child: Text(message, style: t.bodyMedium?.copyWith(color: color))),
          ],
        ),
      ),
    );
  }
}

/// The password rules, visible before submitting and ticked live as you type.
class PasswordChecklist extends StatelessWidget {
  const PasswordChecklist({super.key, required this.password, required this.email});
  final String password;
  final String email;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final dark = AuthLookScope.of(context) == AuthLook.dark;
    return DecoratedBox(
      decoration: ShapeDecoration(color: dark ? c.card : c.bg, shape: squircle(AppRadii.sm)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.m),
        child: Semantics(
          label: 'Password requirements',
          child: Column(
            children: [
              for (final check in passwordChecks(password, email))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Semantics(
                    label: '${check.label}: ${check.met ? 'done' : 'not yet'}',
                    excludeSemantics: true,
                    child: Row(
                      children: [
                        Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: check.met ? c.income : Colors.transparent,
                            border: Border.all(color: check.met ? c.income : c.line, width: 1.5),
                          ),
                          child: check.met ? Icon(LucideIcons.check, size: 12, color: c.onPrimary) : null,
                        ),
                        const SizedBox(width: AppSpace.s),
                        Expanded(
                          child: Text(check.label, style: t.bodySmall?.copyWith(color: check.met ? c.ink : c.ink2)),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Which field a sign-up step edits, for the form's text (label, placeholder, autofill).
String fieldLabel(SignUpField f) => switch (f) {
  SignUpField.name => 'Name',
  SignUpField.email => 'Email',
  SignUpField.password => 'Password',
};

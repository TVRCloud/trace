import 'package:flutter/material.dart';
import '../../shared/legal_links.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_error.dart';
import '../../core/auth/session.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../theme/tokens.dart';
import 'auth_errors.dart';
import 'auth_layout.dart';
import 'auth_widgets.dart';
import 'sign_up_steps.dart';

/// Create an account one question at a time (name, email, password): one big question, one field, Continue pinned above
/// the keyboard. The email step asks the server whether the address is free before moving on. A server error sends the
/// person back to the step it belongs to.
class SignUpForm extends ConsumerStatefulWidget {
  const SignUpForm({super.key, required this.email, required this.onEmailChanged, required this.onSwitch, this.again = false});
  final TextEditingController email;
  final ValueChanged<String> onEmailChanged;
  final VoidCallback onSwitch;
  final bool again;

  @override
  ConsumerState<SignUpForm> createState() => _SignUpFormState();
}

class _SignUpFormState extends ConsumerState<SignUpForm> {
  final _name = TextEditingController();
  final _password = TextEditingController();
  int _step = 0;
  bool _forward = true;
  bool _busy = false;
  bool _emailTaken = false;
  int _shake = 0;
  String? _formError;
  final _errors = <SignUpField, String>{};

  static const _last = 2;

  SignUpStep get _current => signUpSteps[_step];

  TextEditingController _controller(SignUpField f) => switch (f) {
    SignUpField.name => _name,
    SignUpField.email => widget.email,
    SignUpField.password => _password,
  };

  @override
  void initState() {
    super.initState();
    _password.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _password.dispose();
    super.dispose();
  }

  void _go(int to) => setState(() {
    _forward = to > _step;
    _step = to;
    _formError = null;
  });

  void _fail() {
    Haptics.warn();
    setState(() => _shake++);
  }

  Future<void> _next() async {
    if (_busy) return;
    final container = ProviderScope.containerOf(context);
    final router = GoRouter.of(context);
    final field = _current.field;
    final error = validateField(field, name: _name.text, email: widget.email.text, password: _password.text);
    setState(() {
      _formError = null;
      _emailTaken = false;
      _errors.remove(field);
      if (error != null) _errors[field] = error;
    });
    if (error != null) return _fail();
    final api = container.read(authApiProvider);
    if (field == SignUpField.email) {
      setState(() => _busy = true);
      try {
        final free = await api.emailAvailable(widget.email.text);
        if (!mounted) return;
        setState(() => _busy = false);
        if (!free) {
          setState(() {
            _errors[SignUpField.email] = 'An account with this email already exists.';
            _emailTaken = true;
          });
          return _fail();
        }
      } on ApiException catch (e) {
        if (!mounted) return;
        // A failed check never blocks: only a rate limit or no network says so and stops here.
        setState(() => _busy = false);
        if (e.isRateLimited || e.isNetwork) {
          setState(() => _formError = authFormErrors(e).form);
          return _fail();
        }
      }
    }
    if (_step < _last) return _go(_step + 1);
    setState(() => _busy = true);
    try {
      final result = await api.signUp(name: _name.text, email: widget.email.text, password: _password.text);
      await completeSignIn(container, result);
      Haptics.success();
      if (widget.again) router.go('/home');
    } on ApiException catch (e) {
      if (!mounted) return;
      final errors = authFormErrors(e);
      _fail();
      setState(() {
        _busy = false;
        _formError = errors.form;
        _errors
          ..clear()
          ..addAll(errors.fields);
        _emailTaken = errors.fields.containsKey(SignUpField.email);
      });
      final to = firstErrorStep(errors.fields.keys);
      if (to != null && to != _step) _go(to);
    } on Object {
      if (!mounted) return;
      _fail();
      setState(() {
        _busy = false;
        _formError = 'Something went wrong. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final step = _current;
    final field = step.field;
    final cb = _step > 0 ? () => _go(_step - 1) : (widget.again ? () => context.pop() : null);
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step > 0) _go(_step - 1);
      },
      child: AuthLayout(
        topBar: AuthTopBar(onBack: cb, step: _step, total: signUpSteps.length),
        actions: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AuthButton(label: _step == _last ? 'Create account' : 'Continue', loading: _busy, onPressed: _next),
            if (_emailTaken && field == SignUpField.email) ...[
              const SizedBox(height: AppSpace.s),
              AuthButton(label: 'Sign in with this email', secondary: true, onPressed: widget.onSwitch),
            ],
            if (_step == 0) ...[
              const SizedBox(height: AppSpace.xs),
              ModeLink(signIn: false, onPressed: widget.onSwitch),
            ],
          ],
        ),
        children: [
          AnimatedSwitcher(
            duration: Motion.of(context, const Duration(milliseconds: 240)),
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween(begin: Offset(_forward ? 0.08 : -0.08, 0), end: Offset.zero).animate(anim),
                child: child,
              ),
            ),
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topCenter,
              children: [...previous, ?current],
            ),
            child: KeyedSubtree(
              key: ValueKey(_step),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AuthTitle(title: step.title, subtitle: step.subtitle),
                  Shake(
                    trigger: _shake,
                    child: AutofillGroup(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_formError != null) AuthMessage(message: _formError!),
                          AuthTextField(
                            label: fieldLabel(field),
                            placeholder: switch (field) {
                              SignUpField.name => 'Your first name',
                              SignUpField.email => 'you@example.com',
                              SignUpField.password => 'At least $passwordMin characters',
                            },
                            controller: _controller(field),
                            error: _errors[field],
                            autofocus: true,
                            secure: field == SignUpField.password,
                            maxLength: field == SignUpField.name ? nameMax : null,
                            keyboardType: field == SignUpField.email ? TextInputType.emailAddress : null,
                            textCapitalization: field == SignUpField.name ? TextCapitalization.words : TextCapitalization.none,
                            autofillHints: switch (field) {
                              SignUpField.name => const [AutofillHints.name],
                              SignUpField.email => const [AutofillHints.username, AutofillHints.email],
                              SignUpField.password => const [AutofillHints.newPassword],
                            },
                            textInputAction: _step == _last ? TextInputAction.go : TextInputAction.next,
                            onChanged: (v) {
                              if (field == SignUpField.email) {
                                widget.onEmailChanged(v);
                                if (_emailTaken) setState(() => _emailTaken = false);
                              }
                              if (_errors.containsKey(field)) setState(() => _errors.remove(field));
                            },
                            onSubmitted: (_) => _next(),
                          ),
                          if (field == SignUpField.password) ...[
                            const SizedBox(height: AppSpace.m),
                            PasswordChecklist(password: _password.text, email: widget.email.text),
                            const SizedBox(height: AppSpace.s),
                            const LegalAgreement(),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

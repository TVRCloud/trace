import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_error.dart';
import '../../core/auth/session.dart';
import '../../core/auth/auth_look.dart';
import '../../core/legal.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../theme/tokens.dart';
import 'auth_errors.dart';
import 'auth_layout.dart';
import 'auth_widgets.dart';
import 'sign_up_steps.dart';

/// Sign in: both fields on one screen so a password manager fills them in one go. After success the session turns on
/// and the router leaves for the app ([again]: signed in already and asked to sign in again, so go back to Home).
class SignInForm extends ConsumerStatefulWidget {
  const SignInForm({super.key, required this.email, required this.onEmailChanged, required this.onSwitch, this.again = false});
  final TextEditingController email;
  final ValueChanged<String> onEmailChanged;
  final VoidCallback onSwitch;
  final bool again;

  @override
  ConsumerState<SignInForm> createState() => _SignInFormState();
}

class _SignInFormState extends ConsumerState<SignInForm> {
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  String? _emailError;
  String? _passwordError;
  String? _formError;
  bool _busy = false;
  int _shake = 0;

  @override
  void dispose() {
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  void _fail() {
    Haptics.warn();
    setState(() => _shake++);
  }

  Future<void> _submit() async {
    if (_busy) return;
    final container = ProviderScope.containerOf(context);
    final router = GoRouter.of(context);
    final emailError = validateEmail(widget.email.text);
    final passwordError = validateSignInPassword(_password.text);
    setState(() {
      _emailError = emailError;
      _passwordError = passwordError;
      _formError = null;
    });
    if (emailError != null || passwordError != null) return _fail();
    setState(() => _busy = true);
    try {
      final result = await container.read(authApiProvider).signIn(email: widget.email.text, password: _password.text);
      await completeSignIn(container, result);
      Haptics.success();
      if (widget.again) router.go('/home');
    } on ApiException catch (e) {
      if (!mounted) return;
      final errors = authFormErrors(e);
      _fail();
      // Keep what they typed; clear only the password.
      _password.clear();
      setState(() {
        _busy = false;
        _formError = errors.form ?? errors.fields.values.firstOrNull;
      });
    } on Object {
      if (!mounted) return;
      _fail();
      setState(() {
        _busy = false;
        _formError = 'Something went wrong. Try again.';
      });
    }
  }

  /// Password reset is a web page (the email link opens there too), so this only opens the browser.
  Future<void> _forgotPassword() async {
    Haptics.select();
    final ok = await openInBrowser(forgotPasswordUri, launcher: ref.read(urlOpenerProvider));
    if (!ok && mounted) {
      setState(
        () => _formError = "Couldn't open the browser. Go to ${forgotPasswordUri.host}/forgot-password to reset it.",
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = AuthLookScope.of(context) == AuthLook.dark;
    final notice = ref.watch(sessionNoticeProvider);
    return AuthLayout(
      topBar: AuthTopBar(onBack: widget.again ? () => context.pop() : null),
      actions: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AuthButton(label: 'Sign in', loading: _busy, onPressed: _submit),
          const SizedBox(height: AppSpace.xs),
          ModeLink(signIn: true, onPressed: widget.onSwitch),
        ],
      ),
      children: [
        AuthTitle(
          title: dark ? 'Welcome\nback.' : 'Welcome back',
          subtitle: dark ? 'Your ledger is right where you left it.' : null,
        ),
        Shake(
          trigger: _shake,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_formError != null)
                  AuthMessage(message: _formError!)
                else if (notice != null)
                  AuthMessage(message: notice, warn: false),
                if (notice == sessionEndedWithSavesNotice && _formError == null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      key: const Key('forget-waiting-saves'),
                      onPressed: () => forgetKeptSaves(ProviderScope.containerOf(context)),
                      child: const Text('Forget waiting entries'),
                    ),
                  ),
                AuthTextField(
                  label: 'Email',
                  placeholder: 'you@example.com',
                  controller: widget.email,
                  error: _emailError,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.username, AutofillHints.email],
                  textInputAction: TextInputAction.next,
                  onChanged: widget.onEmailChanged,
                  onSubmitted: (_) => _passwordFocus.requestFocus(),
                ),
                const SizedBox(height: AppSpace.m),
                AuthTextField(
                  label: 'Password',
                  placeholder: 'Your password',
                  controller: _password,
                  focusNode: _passwordFocus,
                  error: _passwordError,
                  secure: true,
                  autofillHints: const [AutofillHints.password],
                  textInputAction: TextInputAction.go,
                  onSubmitted: (_) => _submit(),
                ),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: MergeSemantics(
                    child: Semantics(
                      hint: 'Opens the browser',
                      child: TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(AppSizes.fieldTarget, AppSizes.fieldTarget),
                          tapTargetSize: MaterialTapTargetSize.padded,
                        ),
                        onPressed: _busy ? null : _forgotPassword,
                        child: const Text('Forgot password?'),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

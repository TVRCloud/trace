import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_look.dart';
import '../../theme/app_theme.dart';
import 'auth_widgets.dart';
import 'sign_in_form.dart';
import 'sign_up_form.dart';

enum AuthMode { signIn, signUp }

// Built once: the dark look is dark whatever the system setting says.
final _darkTheme = buildTheme(Brightness.dark);

/// Sign in and create account, switching in place so the email carries across. The look comes from the `auth_look`
/// app control: "dark" is always dark; "sheet" follows the system theme. It is fixed for as long as the screen is open:
/// a new value applies the next time it opens.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key, required this.initialMode, this.again = false});
  final AuthMode initialMode;

  /// Opened while signed in (a rejected session on Profile or Home): the screen has a back button and goes Home after.
  final bool again;

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  late AuthMode _mode = widget.initialMode;
  late final AuthLook _look = ref.read(authLookProvider);
  final _email = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _switch() => setState(() => _mode = _mode == AuthMode.signIn ? AuthMode.signUp : AuthMode.signIn);

  @override
  Widget build(BuildContext context) {
    final dark = _look == AuthLook.dark;
    Widget body = AuthLookScope(
      look: _look,
      child: _mode == AuthMode.signIn
          ? SignInForm(
              key: const ValueKey('sign-in'),
              email: _email,
              onEmailChanged: (_) {},
              onSwitch: _switch,
              again: widget.again,
            )
          : SignUpForm(
              key: const ValueKey('sign-up'),
              email: _email,
              onEmailChanged: (_) {},
              onSwitch: _switch,
              again: widget.again,
            ),
    );
    if (dark) {
      body = AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Theme(data: _darkTheme, child: body),
      );
    }
    return body;
  }
}

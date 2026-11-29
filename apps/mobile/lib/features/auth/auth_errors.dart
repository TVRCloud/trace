import '../../core/api/api_error.dart';
import 'sign_up_steps.dart';

/// What an auth form shows for a server answer: a message per field and/or one for the whole form.
class AuthFormErrors {
  const AuthFormErrors({this.fields = const {}, this.form});
  final Map<SignUpField, String> fields;
  final String? form;
}

/// Better Auth and Trace error codes into plain words (same wording as the web and the old Expo app).
AuthFormErrors authFormErrors(ApiException e) {
  switch (e.code) {
    case 'INVALID_EMAIL_OR_PASSWORD':
      return const AuthFormErrors(form: "That email and password don't match. Check them and try again.");
    case 'USER_ALREADY_EXISTS':
    case 'USER_ALREADY_EXISTS_USE_ANOTHER_EMAIL':
      return const AuthFormErrors(
        fields: {SignUpField.email: 'An account with this email already exists. Sign in instead.'},
      );
    case 'PASSWORD_TOO_SHORT':
      return const AuthFormErrors(fields: {SignUpField.password: 'Use at least $passwordMin characters.'});
    case 'PASSWORD_TOO_LONG':
      return const AuthFormErrors(fields: {SignUpField.password: 'Use at most $passwordMax characters.'});
    case 'RATE_LIMITED':
      final s = e.retryAfterSeconds;
      return AuthFormErrors(
        form: s == null ? 'Too many attempts. Wait a few seconds and try again.' : 'Too many attempts. Try again in ${s}s.',
      );
    case 'VALIDATION_ERROR':
      final fields = <SignUpField, String>{};
      final issues = e.details?['issues'];
      if (issues is List) {
        for (final i in issues) {
          if (i is! Map) continue;
          final f = SignUpField.values.where((v) => v.name == i['path']?.toString()).firstOrNull;
          if (f != null && !fields.containsKey(f)) fields[f] = i['message']?.toString() ?? '';
        }
      }
      fields.removeWhere((_, v) => v.isEmpty);
      return fields.isEmpty ? AuthFormErrors(form: e.plainMessage) : AuthFormErrors(fields: fields);
    case 'BAD_RESPONSE':
      return const AuthFormErrors(form: 'Something went wrong. Try again.');
  }
  // Network, timeout, server problems have fixed copy; anything else says what the server said.
  return AuthFormErrors(form: e.userMessage);
}

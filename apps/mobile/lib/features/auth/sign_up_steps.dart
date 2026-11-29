/// Create-account rules and steps as pure functions, so the form stays thin and the rules are tested. The limits match
/// the server (`packages/shared/src/schemas/auth.ts`, the API's minPasswordLength and maxPasswordLength).
const passwordMin = 10;
const passwordMax = 128;
const nameMax = 80;

enum SignUpField { name, email, password }

class SignUpStep {
  const SignUpStep(this.field, this.title, this.subtitle);
  final SignUpField field;
  final String title;
  final String subtitle;
}

/// One question per step.
const signUpSteps = [
  SignUpStep(SignUpField.name, 'What should we call you?', 'Your first name is enough.'),
  SignUpStep(SignUpField.email, "What's your email?", "You'll sign in with it. We never share it."),
  SignUpStep(SignUpField.password, 'Create a password', 'It protects every rupee you track.'),
];

/// The step that asks for [field], so an error from the server sends the person back to it.
int stepOfField(SignUpField field) => signUpSteps.indexWhere((s) => s.field == field);

/// The earliest step among [fields] that have errors, or null when none do.
int? firstErrorStep(Iterable<SignUpField> fields) {
  final steps = fields.map(stepOfField).toList();
  if (steps.isEmpty) return null;
  steps.sort();
  return steps.first;
}

final _emailShape = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

String? validateName(String v) {
  final n = v.trim();
  if (n.isEmpty) return 'Enter your name.';
  if (n.length > nameMax) return 'Keep it under $nameMax characters.';
  return null;
}

String? validateEmail(String v) {
  final e = v.trim();
  if (e.isEmpty) return 'Enter your email.';
  if (!_emailShape.hasMatch(e)) return 'Enter a valid email, like name@example.com.';
  return null;
}

/// Sign-in only asks for something to send.
String? validateSignInPassword(String v) => v.isEmpty ? 'Enter your password.' : null;

String? validateNewPassword(String password, String email) {
  if (password.length < passwordMin) return 'Use at least $passwordMin characters.';
  if (password.length > passwordMax) return 'Use at most $passwordMax characters.';
  if (password.trim().toLowerCase() == email.trim().toLowerCase()) return 'Choose something other than your email address.';
  return null;
}

String? validateField(SignUpField f, {required String name, required String email, required String password}) =>
    switch (f) {
      SignUpField.name => validateName(name),
      SignUpField.email => validateEmail(email),
      SignUpField.password => validateNewPassword(password, email),
    };

/// One line of the live password checklist.
class PasswordCheck {
  const PasswordCheck(this.id, this.label, this.met);
  final String id;
  final String label;
  final bool met;
}

/// The password rules ticked live as the person types. "notTooLong" only shows once it fails.
List<PasswordCheck> passwordChecks(String password, [String email = '']) => [
  PasswordCheck('length', 'At least $passwordMin characters', password.length >= passwordMin),
  PasswordCheck(
    'notEmail',
    'Not your email address',
    password.isNotEmpty && password.trim().toLowerCase() != email.trim().toLowerCase(),
  ),
  if (password.length > passwordMax) PasswordCheck('notTooLong', 'At most $passwordMax characters', false),
];

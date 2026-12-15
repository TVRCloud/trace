import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_error.dart';
import '../../core/auth/reauth.dart';
import '../../core/auth/session.dart';
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets/messages.dart';
import '../../theme/tokens.dart';
import 'auth_errors.dart';

/// The words at the top of the sheet (states.md sections 7 and 8).
const reauthSignedOutText =
    "You've been signed out. Sign in to continue. Your changes are kept.";
const reauthNotFreshText =
    'For your security, sign in again to continue. Your changes are kept.';

/// Shows the re-auth sheet over whatever is on screen (a form keeps its values underneath) and answers what came of
/// it. Signing in as the same person keeps everything; Sign out ends the session as the Profile button does.
Future<ReauthOutcome> showReauthSheet(
  BuildContext context, {
  required bool notFresh,
}) async {
  final outcome = await showAppSheet<ReauthOutcome>(
    context,
    detents: false,
    builder: (_) => ReauthSheet(notFresh: notFresh),
  );
  return outcome ?? ReauthOutcome.dismissed;
}

class ReauthSheet extends ConsumerStatefulWidget {
  const ReauthSheet({super.key, required this.notFresh});
  final bool notFresh;

  @override
  ConsumerState<ReauthSheet> createState() => _ReauthSheetState();
}

class _ReauthSheetState extends ConsumerState<ReauthSheet> {
  final _password = TextEditingController();
  SavePhase _phase = SavePhase.idle;
  String? _error;

  @override
  void initState() {
    super.initState();
    _password.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    final email = ref.read(signedInUserProvider)?.email ?? '';
    if (_phase != SavePhase.idle || _password.text.isEmpty || email.isEmpty) {
      return;
    }
    final container = ProviderScope.containerOf(context);
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    try {
      final result = await container
          .read(authApiProvider)
          .signIn(email: email, password: _password.text);
      final same = await reauthenticate(
        container,
        result,
        confirmSend: (count) async =>
            mounted &&
            (await showAppDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    key: const Key('confirmSendSaves'),
                    title: Text(
                      count == null
                          ? 'Send waiting saves to this account?'
                          : 'Send $count waiting ${count == 1 ? 'save' : 'saves'} to this account?',
                    ),
                    content: const Text("Trace can't tell whose they are. If they aren't yours, don't send them."),
                    actions: [
                      TextButton(
                        key: const Key('confirmSendNo'),
                        onPressed: () => Navigator.of(ctx).pop(false),
                        child: const Text("Don't send"),
                      ),
                      TextButton(
                        key: const Key('confirmSendYes'),
                        onPressed: () => Navigator.of(ctx).pop(true),
                        child: const Text('Send'),
                      ),
                    ],
                  ),
                ) ??
                false),
      );
      Haptics.success();
      if (mounted) {
        Navigator.of(context).pop(same ? ReauthOutcome.signedIn : ReauthOutcome.signedOut);
      }
    } on ApiException catch (e) {
      Haptics.warn();
      _password.clear();
      final errors = authFormErrors(e);
      if (mounted) {
        setState(
          () => _error =
              errors.form ?? errors.fields.values.firstOrNull ?? e.plainMessage,
        );
      }
    } on Object {
      Haptics.warn();
      if (mounted) setState(() => _error = 'Something went wrong. Try again.');
    } finally {
      // Every path ends with the button usable again.
      if (mounted && _phase == SavePhase.busy) {
        setState(() => _phase = SavePhase.idle);
      }
    }
  }

  Future<void> _signOut() async {
    final container = ProviderScope.containerOf(context);
    final nav = Navigator.of(context);
    nav.pop(ReauthOutcome.signedOut);
    await endSession(container, notice: sessionEndedNotice, tellServer: false);
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final email = ref.watch(signedInUserProvider)?.email ?? '';
    final busy = _phase != SavePhase.idle;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SheetHeader(title: 'Sign in again'),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.gutter,
                AppSpace.xs,
                AppSpace.gutter,
                AppSpace.l,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      widget.notFresh
                          ? reauthNotFreshText
                          : reauthSignedOutText,
                      style: tt.bodyMedium,
                    ),
                  ),
                  const SizedBox(height: AppSpace.l),
                  if (email.isNotEmpty) ...[
                    Text(
                      email,
                      key: const Key('reauthEmail'),
                      style: tt.titleSmall,
                    ),
                    const SizedBox(height: AppSpace.m),
                  ],
                  TextField(
                    key: const Key('reauthPassword'),
                    controller: _password,
                    enabled: !busy,
                    obscureText: true,
                    autofocus: true,
                    autofillHints: const [AutofillHints.password],
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _signIn(),
                    decoration: const InputDecoration(labelText: 'Password'),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: AppSpace.m),
                    InlineMessage(
                      message: _error!,
                      icon: Icons.error_outline,
                      warn: true,
                    ),
                  ],
                  const SizedBox(height: AppSpace.l),
                  ProgressButton(
                    label: 'Sign in',
                    phase: _phase,
                    onPressed: _password.text.isEmpty || email.isEmpty
                        ? null
                        : _signIn,
                  ),
                  const SizedBox(height: AppSpace.s),
                  TextButton(
                    key: const Key('reauthSignOut'),
                    onPressed: busy ? null : _signOut,
                    child: const Text('Sign out instead'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

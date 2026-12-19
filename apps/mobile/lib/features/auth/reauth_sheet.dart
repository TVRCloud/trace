import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_error.dart';
import '../../core/auth/reauth.dart';
import '../../core/auth/session.dart';
import '../../core/push.dart';
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/scale.dart';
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
    // No drag-down: a swipe mid sign-in would close it with the cookie maybe stored. Cancel, Back and the scrim
    // close it, and the sheet itself blocks them while a sign-in is in flight.
    guardDiscard: true,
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
  bool _showPassword = false;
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
                  // Only a button answers: neither a tap outside nor the system back may delete the entries.
                  barrierDismissible: false,
                  builder: (ctx) => PopScope(
                    canPop: false,
                    child: AppAlertDialog(
                      key: const Key('confirmSendSaves'),
                      title: Text(
                        count == null
                            ? 'Send waiting entries to this account?'
                            : 'Send $count waiting ${count == 1 ? 'entry' : 'entries'} to this account?',
                      ),
                      content: const Text(
                        "Trace can't tell whose they are. If they aren't yours, delete them. Deleted entries can't be brought back.",
                      ),
                      actions: [
                        TextButton(
                          key: const Key('confirmSendNo'),
                          style: dialogActionStyle(ctx, DialogAction.destructive),
                          onPressed: () {
                            Haptics.warn();
                            Navigator.of(ctx).pop(false);
                          },
                          child: const Text('Delete them'),
                        ),
                        TextButton(
                          key: const Key('confirmSendYes'),
                          style: dialogActionStyle(ctx, DialogAction.primary),
                          onPressed: () => Navigator.of(ctx).pop(true),
                          child: const Text('Send'),
                        ),
                      ],
                    ),
                  ),
                ) ??
                false),
      );
      Haptics.success();
      if (mounted) {
        Navigator.of(context)
            .pop(same ? ReauthOutcome.signedIn : ReauthOutcome.signedOut);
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
    // The person chose to sign out, so this phone stops getting the account's notifications (token deleted here; the
    // session is gone or not fresh, so the server is not asked). Before endSession clears the session flag.
    await container
        .read(pushServiceProvider)
        .teardownForSignOut(tellServer: false);
    // The entries and drafts waiting stay, encrypted, for the same person to send after signing in again (the sheet
    // promises "Your changes are kept."); only the person's own Profile sign-out wipes them.
    await endSession(
      container,
      notice: sessionEndedNotice,
      tellServer: false,
      keepSaves: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final email = ref.watch(signedInUserProvider)?.email ?? '';
    final busy = _phase != SavePhase.idle;
    return PopScope(
      canPop: !busy,
      child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetHeader(
              title: 'Sign in again',
              // Same way out as Back or the scrim: the outcome is "dismissed".
              leading: SheetAction('Cancel', onPressed: busy ? null : () => Navigator.of(context).maybePop()),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.gutter,
                0,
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
                    obscureText: !_showPassword,
                    autofocus: true,
                    autofillHints: const [AutofillHints.password],
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _signIn(),
                    decoration: InputDecoration(
                      labelText: 'Password',
                      // Same eye as sign-in; the button keeps its own 48dp so showing the text moves nothing.
                      suffixIcon: Semantics(
                        button: true,
                        label: _showPassword ? 'Hide password' : 'Show password, it will be visible on screen',
                        excludeSemantics: true,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => _showPassword = !_showPassword),
                          child: SizedBox.square(
                            dimension: 48,
                            child: Icon(
                              _showPassword ? LucideIcons.eyeOff : LucideIcons.eye,
                              size: scaledIconSize(context, 20),
                              color: context.colors.ink2,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: AppSpace.m),
                    InlineMessage(
                      message: _error!,
                      icon: LucideIcons.circleAlert,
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
      ),
    );
  }
}

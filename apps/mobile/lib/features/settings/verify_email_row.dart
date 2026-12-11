import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_error.dart';
import '../../core/auth/auth_api.dart';
import '../../core/auth/session.dart';
import '../../core/offline/connectivity.dart';
import '../../shared/haptics.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';

enum _Resend { idle, sending, sent, rateLimited, failed }

/// "Retry-After" seconds as words: under a minute in seconds, otherwise whole minutes rounded up.
String retryAfterWords(int? seconds) {
  if (seconds == null || seconds <= 0) return 'in a few minutes';
  if (seconds < 60) return seconds == 1 ? 'in 1 second' : 'in $seconds seconds';
  final minutes = (seconds / 60).ceil();
  return minutes == 1 ? 'in 1 minute' : 'in $minutes minutes';
}

/// Profile's quiet "Verify your email" row, shown only while the signed-in user's `emailVerified` is false (soft: the
/// app works either way). "Resend email" asks Better Auth for a new link; it says sending, sent ("Check your inbox"),
/// too many tries (with the server's Retry-After) or why it failed, with Try again.
class VerifyEmailRow extends ConsumerStatefulWidget {
  const VerifyEmailRow({super.key, required this.user});
  final SignedInUser user;

  @override
  ConsumerState<VerifyEmailRow> createState() => _VerifyEmailRowState();
}

class _VerifyEmailRowState extends ConsumerState<VerifyEmailRow> {
  _Resend _state = _Resend.idle;
  ApiException? _error;

  Future<void> _resend() async {
    if (_state == _Resend.sending) return;
    Haptics.select();
    final send = ref.read(verificationSenderProvider);
    final users = ref.read(signedInUserProvider.notifier);
    setState(() {
      _state = _Resend.sending;
      _error = null;
    });
    try {
      await send(widget.user.email);
      if (!mounted) return;
      Haptics.success();
      setState(() => _state = _Resend.sent);
    } on ApiException catch (e) {
      if (isAlreadyVerified(e)) {
        // Confirmed on the web while the phone still had the old user: the row simply goes away.
        final u = widget.user;
        users.set(SignedInUser(id: u.id, name: u.name, email: u.email, role: u.role));
        if (mounted) setState(() => _state = _Resend.idle);
        return;
      }
      if (!mounted) return;
      Haptics.warn();
      setState(() {
        _error = e;
        _state = e.isRateLimited ? _Resend.rateLimited : _Resend.failed;
      });
    } on Object {
      if (!mounted) return;
      Haptics.warn();
      setState(() {
        _error = null;
        _state = _Resend.failed;
      });
    }
  }

  String _status(bool offline) => switch (_state) {
    _Resend.sent => 'Check your inbox. A new link is on its way to ${widget.user.email}.',
    _Resend.rateLimited =>
      "You've asked for a few already. Try again ${retryAfterWords(_error?.retryAfterSeconds)}.",
    _Resend.failed => _error?.plainMessage ?? 'Something went wrong. Try again.',
    _ when offline => "You're offline. Connect to the internet to send the email again.",
    _ => 'Open the link we sent to ${widget.user.email} to confirm it.',
  };

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final offline = ref.watch(connectivityProvider);
    final sending = _state == _Resend.sending;
    final problem = _state == _Resend.failed || _state == _Resend.rateLimited;
    final label = problem ? 'Try again' : 'Resend email';

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, AppSpace.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: AppSpace.xs),
            child: RowIcon(Icons.mark_email_unread_rounded, color: RowColors.amber),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.xs),
                  child: Text(
                    'Verify your email',
                    style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w500, color: c.ink),
                  ),
                ),
                const SizedBox(height: 2),
                Semantics(
                  liveRegion: true,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (problem) ...[
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Icon(Icons.error_rounded, size: 14, color: RowColors.amber),
                        ),
                        const SizedBox(width: AppSpace.xs),
                      ],
                      Flexible(
                        child: Text(
                          _status(offline),
                          style: problem ? t.bodySmall?.copyWith(color: c.onWarningSurface) : t.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_state != _Resend.sent)
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(AppSizes.fieldTarget, AppSizes.fieldTarget),
                      tapTargetSize: MaterialTapTargetSize.padded,
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s),
                    ),
                    onPressed: sending ? null : _resend,
                    child: sending
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox.square(
                                dimension: 14,
                                child: CircularProgressIndicator(strokeWidth: 2, color: c.ink3),
                              ),
                              const SizedBox(width: AppSpace.s),
                              const Flexible(child: Text('Sending…')),
                            ],
                          )
                        : Text(label),
                  )
                else
                  const SizedBox(height: AppSpace.s),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

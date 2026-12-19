import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/auth/auth_api.dart';
import '../../core/auth/session.dart';
import '../../core/offline/connectivity.dart';
import '../../core/prefs.dart';
import '../../shared/haptics.dart';
import '../../shared/widgets/rows.dart';
import '../../theme/tokens.dart';

enum _Resend { idle, sending, sent, rateLimited, failed }

/// "Retry-After" seconds as words: under a minute in seconds, otherwise whole minutes rounded up.
String retryAfterWords(int? seconds) {
  if (seconds == null || seconds <= 0) return 'in a few minutes';
  if (seconds < 60) return seconds == 1 ? 'in 1 second' : 'in $seconds seconds';
  final minutes = (seconds / 60).ceil();
  return minutes == 1 ? 'in 1 minute' : 'in $minutes minutes';
}

/// How long "Resend email" waits after a link was sent.
const resendCooldown = Duration(seconds: 60);

const _kCooldowns = 'pref.verifyEmailCooldown.v1';

/// Seconds as a countdown, `m:ss` ("0:59", "2:00").
String countdownText(int seconds) => '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

/// When "Resend email" may be used again, per address (epoch ms), kept in the prefs store so leaving Profile or
/// restarting the app keeps the wait. Ended entries are dropped on every write.
class ResendCooldowns extends Notifier<Map<String, int>> {
  @override
  Map<String, int> build() {
    final raw = ref.read(prefsProvider)?.getString(_kCooldowns);
    if (raw == null) return const {};
    try {
      final j = jsonDecode(raw);
      if (j is! Map) return const {};
      return {
        for (final e in j.entries)
          if (e.value is int) e.key.toString(): e.value as int,
      };
    } on FormatException {
      return const {};
    }
  }

  static String _key(String email) => email.trim().toLowerCase();

  /// The end of the wait for [email], or null when it may send now.
  int? endFor(String email) {
    final end = state[_key(email)];
    return end != null && end > clock.now().millisecondsSinceEpoch ? end : null;
  }

  void start(String email, Duration wait) {
    final now = clock.now().millisecondsSinceEpoch;
    final next = {
      for (final e in state.entries)
        if (e.value > now) e.key: e.value,
      _key(email): now + wait.inMilliseconds,
    };
    state = next;
    ref.read(prefsProvider)?.setString(_kCooldowns, jsonEncode(next));
  }
}

final resendCooldownsProvider = NotifierProvider<ResendCooldowns, Map<String, int>>(ResendCooldowns.new);

/// Profile's quiet "Verify your email" row, shown only while the signed-in user's `emailVerified` is false (soft: the
/// app works either way). "Resend email" asks Better Auth for a new link; it says sending, sent ("Check your inbox"),
/// too many tries (with the server's Retry-After) or why it failed, with Try again. After a send (or a 429 with
/// Retry-After) the button waits, "Resend in 0:59", counting down each second; the wait survives leaving Profile.
/// TalkBack hears the wait once through the status line ("You can send another in 1 minute") and once when it ends,
/// never each second.
class VerifyEmailRow extends ConsumerStatefulWidget {
  const VerifyEmailRow({super.key, required this.user});
  final SignedInUser user;

  @override
  ConsumerState<VerifyEmailRow> createState() => _VerifyEmailRowState();
}

class _VerifyEmailRowState extends ConsumerState<VerifyEmailRow> {
  _Resend _state = _Resend.idle;
  ApiException? _error;

  /// End of the current wait (epoch ms), null when the button may be used.
  int? _until;
  Timer? _tick;

  /// The wait just ended: the status line says so once (it is the live region).
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _until = ref.read(resendCooldownsProvider.notifier).endFor(widget.user.email);
    if (_until != null) _startTicking();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _startTicking() {
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_msLeft() > 0) {
        setState(() {});
        return;
      }
      _tick?.cancel();
      _tick = null;
      setState(() {
        _until = null;
        _ready = true;
        _state = _Resend.idle;
        _error = null;
      });
    });
  }

  int _msLeft() => _until == null ? 0 : _until! - clock.now().millisecondsSinceEpoch;

  void _wait(Duration wait) {
    ref.read(resendCooldownsProvider.notifier).start(widget.user.email, wait);
    _until = clock.now().millisecondsSinceEpoch + wait.inMilliseconds;
    _startTicking();
  }

  Future<void> _resend() async {
    if (_state == _Resend.sending || _msLeft() > 0) return;
    Haptics.select();
    final send = ref.read(verificationSenderProvider);
    final users = ref.read(signedInUserProvider.notifier);
    setState(() {
      _state = _Resend.sending;
      _error = null;
      _ready = false;
    });
    try {
      await send(widget.user.email);
      if (!mounted) return;
      Haptics.success();
      setState(() {
        _state = _Resend.sent;
        _wait(resendCooldown);
      });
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
        final after = e.retryAfterSeconds;
        if (e.isRateLimited && after != null && after > 0) _wait(Duration(seconds: after));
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
    _Resend.sent =>
      'Check your inbox. A new link is on its way to ${widget.user.email}. '
          'You can send another ${retryAfterWords(resendCooldown.inSeconds)}.',
    _Resend.rateLimited => "You've asked for a few already. Try again ${retryAfterWords(_error?.retryAfterSeconds)}.",
    _Resend.failed => _error?.plainMessage ?? 'Something went wrong. Try again.',
    _ when offline => "You're offline. Connect to the internet to send the email again.",
    _ when _ready => 'You can send another email now.',
    _ => 'Open the link we sent to ${widget.user.email} to confirm it.',
  };

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final offline = ref.watch(connectivityProvider);
    final sending = _state == _Resend.sending;
    final problem = _state == _Resend.failed || _state == _Resend.rateLimited;
    final ms = _msLeft();
    final waiting = ms > 0;
    final label = problem && !waiting ? 'Try again' : 'Resend email';

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, AppSpace.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.xs),
            child: RowIcon.tinted(LucideIcons.mail, color: c.amberText),
          ),
          const SizedBox(width: AppSpace.m),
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
                          child: Icon(LucideIcons.circleAlert, size: 14, color: c.amberText),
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
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(AppSizes.fieldTarget, AppSizes.fieldTarget),
                    tapTargetSize: MaterialTapTargetSize.padded,
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.s),
                  ),
                  onPressed: sending || waiting ? null : _resend,
                  child: waiting
                      // One steady spoken label: the ticking text is never read out each second.
                      ? Semantics(
                          label: 'Resend email, wait to send again',
                          excludeSemantics: true,
                          child: Text(
                            'Resend in ${countdownText((ms - 1) ~/ 1000)}',
                            style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
                          ),
                        )
                      : sending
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
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

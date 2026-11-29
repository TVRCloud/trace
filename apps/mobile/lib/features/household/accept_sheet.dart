import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_error.dart';
import '../../core/api/household_api.dart';
import '../../core/api/idempotency.dart';
import '../../core/household.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'household_look.dart';

/// What the person chose in [showAcceptSheet].
enum InviteAnswer { accepted, declined }

/// Enter the code the owner gave you to accept [invite], or decline it (no code needed). Null when closed.
Future<InviteAnswer?> showAcceptSheet(
  BuildContext context,
  HouseholdShare invite,
) => showAppSheet<InviteAnswer>(
  context,
  detents: false,
  // Nothing to discard, but this turns the drag-down off: it would close the sheet while a join is on its way.
  guardDiscard: true,
  builder: (_) => AcceptSheet(invite: invite),
);

class AcceptSheet extends ConsumerStatefulWidget {
  const AcceptSheet({super.key, required this.invite});
  final HouseholdShare invite;

  @override
  ConsumerState<AcceptSheet> createState() => _AcceptSheetState();
}

class _AcceptSheetState extends ConsumerState<AcceptSheet> {
  final _code = TextEditingController();
  SavePhase _phase = SavePhase.idle;
  bool _declining = false;
  String? _error;
  int _shake = 0;
  final _declineKey = newIdempotencyKey();

  /// One key per code typed: a retry of the same attempt reuses it, a different code is a different request.
  String _acceptKey = newIdempotencyKey();
  String? _acceptFor;

  bool get _busy => _phase != SavePhase.idle || _declining;

  /// Seconds left of the wait the server asked for (ten wrong codes in ten minutes): Join and the field stay off
  /// until it is over. Counted by ticks, not by the clock, so it cannot be skipped by changing the phone's time.
  int _left = 0;
  Timer? _tick;

  bool get _locked => _left > 0;

  void _lock(int seconds) {
    _left = seconds < 1 ? 1 : seconds;
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() {
        _left--;
        if (_left <= 0) {
          t.cancel();
          _error = null;
        }
      });
    });
  }

  /// "9:05" left of the wait.
  String get _countdown =>
      '${_left ~/ 60}:${(_left % 60).toString().padLeft(2, '0')}';

  @override
  void dispose() {
    _tick?.cancel();
    _code.dispose();
    super.dispose();
  }

  void _fail(String message) {
    Haptics.warn();
    setState(() {
      _phase = SavePhase.idle;
      _declining = false;
      _error = message;
      _shake++;
    });
  }

  Future<void> _accept() async {
    final code = cleanCode(_code.text);
    if (code.isEmpty) {
      _fail('Type the code the owner gave you');
      return;
    }
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    try {
      if (_acceptFor != code) {
        _acceptKey = newIdempotencyKey();
        _acceptFor = code;
      }
      await ref
          .read(householdProvider.notifier)
          .accept(widget.invite, code, key: _acceptKey);
      if (!mounted) return;
      Haptics.success();
      setState(() => _phase = SavePhase.done);
      await Future<void>.delayed(
        Motion.of(context, const Duration(milliseconds: 420)),
      );
      if (mounted) Navigator.of(context).pop(InviteAnswer.accepted);
    } catch (e) {
      if (!mounted) return;
      // Only the wrong-code limit locks Join; a generic rate limit just says to wait.
      if (e is ApiException && e.isRateLimited && e.reason == 'RATE_LIMITED') {
        _lock(e.retryAfterSeconds ?? 600);
      }
      _fail(householdMessage(e));
    }
  }

  Future<void> _decline() async {
    setState(() {
      _declining = true;
      _error = null;
    });
    try {
      await ref
          .read(householdProvider.notifier)
          .decline(widget.invite, key: _declineKey);
      if (!mounted) return;
      Haptics.success();
      Navigator.of(context).pop(InviteAnswer.declined);
    } catch (e) {
      if (mounted) _fail(householdMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final inv = widget.invite;
    return PopScope(
      canPop: !_busy,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetHeader(
              title: 'Join household',
              leading: SheetAction(
                'Cancel',
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.gutter,
                  AppSpace.s,
                  AppSpace.gutter,
                  AppSpace.m,
                ),
                children: [
                  Text(
                    '${inv.owner.label} wants to share ${accountsLine(inv.accountCount)} with you as ${roleLabel(inv.role).toLowerCase()}.',
                    style: t.bodyLarge,
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Text(roleExplain(inv.role), style: t.bodySmall),
                  const SizedBox(height: AppSpace.l),
                  TextField(
                    key: const ValueKey('accept-code'),
                    controller: _code,
                    enabled: !_busy && !_locked,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) => setState(() => _error = null),
                    onSubmitted: (_) => _accept(),
                    decoration: const InputDecoration(
                      labelText: 'Invite code',
                      hintText: 'The code they gave you',
                    ),
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Text(
                    'You must be signed in with the email they invited.',
                    style: t.bodySmall,
                  ),
                  if (_error != null || _locked) ...[
                    const SizedBox(height: AppSpace.m),
                    Shake(
                      trigger: _shake,
                      child: InlineMessage(
                        warn: true,
                        icon: Icons.error_outline_rounded,
                        message: _locked
                            ? 'Too many wrong codes. Try again in $_countdown.'
                            : _error!,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.gutter,
                AppSpace.s,
                AppSpace.gutter,
                AppSpace.s,
              ),
              child: SizedBox(
                width: double.infinity,
                child: ProgressButton(
                  label: 'Join',
                  doneLabel: 'Joined',
                  phase: _phase,
                  onPressed: _locked ? null : _accept,
                ),
              ),
            ),
            TextButton(
              key: const ValueKey('decline-invite'),
              onPressed: _busy ? null : _decline,
              child: Text(_declining ? 'Declining' : 'Decline invite'),
            ),
            const SizedBox(height: AppSpace.s),
          ],
        ),
      ),
    );
  }
}

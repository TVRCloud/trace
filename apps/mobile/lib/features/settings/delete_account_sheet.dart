import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';

import '../../core/api/api_error.dart';
import '../../shared/haptics.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../theme/tokens.dart';

/// The word the person types to arm the Delete button.
const deleteAccountWord = 'DELETE';

/// What the sheet shows for a failed delete: a wrong password and a refusal (the server's own words, for example
/// the only admin) are said plainly; offline, rate limits and server trouble use the app's fixed copy.
String deleteAccountError(ApiException e) {
  if (e.isNetwork || e.isUnauthorized || e.isRateLimited) return e.userMessage;
  if ((e.status ?? 0) >= 500) return e.userMessage;
  final m = e.message.toLowerCase();
  if (e.code.contains('PASSWORD') ||
      (m.contains('password') && (m.contains('invalid') || m.contains('incorrect') || m.contains('wrong')))) {
    return 'That password is not right. Try again.';
  }
  if (e.message.isNotEmpty) return e.message;
  return "Couldn't delete the account. Try again.";
}

/// Confirm sheet for deleting the account. [delete] sends the request with the typed password and may throw
/// [ApiException] (shown inline). Closes with true once the server has deleted the account; the caller then wipes
/// the phone. Cancel is blocked while the request runs.
Future<bool?> showDeleteAccountSheet(
  BuildContext context, {
  required Future<void> Function(String password) delete,
}) => showAppSheet<bool>(
  context,
  detents: false,
  builder: (_) => DeleteAccountSheet(delete: delete),
);

class DeleteAccountSheet extends StatefulWidget {
  const DeleteAccountSheet({super.key, required this.delete});
  final Future<void> Function(String password) delete;

  @override
  State<DeleteAccountSheet> createState() => _DeleteAccountSheetState();
}

class _DeleteAccountSheetState extends State<DeleteAccountSheet> {
  final _password = TextEditingController();
  final _word = TextEditingController();
  SavePhase _phase = SavePhase.idle;
  bool _visible = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _word.dispose();
    super.dispose();
  }

  bool get _busy => _phase != SavePhase.idle;
  bool get _armed => _password.text.isNotEmpty && _word.text.trim() == deleteAccountWord;

  Future<void> _submit() async {
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    try {
      await widget.delete(_password.text);
    } on ApiException catch (e) {
      _fail(deleteAccountError(e));
      return;
    } catch (_) {
      _fail("Couldn't delete the account. Try again.");
      return;
    }
    Haptics.success();
    if (!mounted) return;
    setState(() => _phase = SavePhase.done);
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (mounted) Navigator.of(context).pop(true);
  }

  void _fail(String message) {
    if (!mounted) return;
    Haptics.warn();
    setState(() {
      _phase = SavePhase.idle;
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return PopScope(
      canPop: !_busy,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetHeader(
              title: 'Delete account',
              leading: SheetAction('Cancel', onPressed: _busy ? null : () => Navigator.of(context).pop(false)),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.m),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // In ink, with only the loss itself emphasised: a whole red paragraph reads as an error.
                    Text.rich(
                      TextSpan(
                        text:
                            'This deletes your accounts, transactions, budgets, recurring bills, captured payments and '
                            'settings. It happens at once and ',
                        children: [
                          TextSpan(
                            text: 'cannot be undone',
                            style: TextStyle(color: c.expense, fontWeight: FontWeight.w600),
                          ),
                          const TextSpan(text: '.'),
                        ],
                      ),
                      style: t.bodyMedium?.copyWith(color: c.ink),
                    ),
                    const SizedBox(height: AppSpace.l),
                    TextField(
                      key: const ValueKey('delete-password'),
                      controller: _password,
                      enabled: !_busy,
                      obscureText: !_visible,
                      autocorrect: false,
                      enableSuggestions: false,
                      autofillHints: const [AutofillHints.password],
                      textInputAction: TextInputAction.next,
                      onChanged: (_) => setState(() => _error = null),
                      decoration: InputDecoration(
                        labelText: 'Password',
                        suffixIcon: IconButton(
                          tooltip: _visible ? 'Hide password' : 'Show password, it will be visible on screen',
                          icon: Icon(_visible ? LucideIcons.eyeOff : LucideIcons.eye),
                          onPressed: () => setState(() => _visible = !_visible),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.m),
                    TextField(
                      key: const ValueKey('delete-word'),
                      controller: _word,
                      enabled: !_busy,
                      autocorrect: false,
                      enableSuggestions: false,
                      textCapitalization: TextCapitalization.characters,
                      inputFormatters: [LengthLimitingTextInputFormatter(16)],
                      onChanged: (_) => setState(() => _error = null),
                      decoration: const InputDecoration(labelText: 'Type $deleteAccountWord to confirm'),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: AppSpace.s),
                      Semantics(
                        liveRegion: true,
                        child: Text(_error!, style: t.bodySmall?.copyWith(color: c.expense)),
                      ),
                    ],
                    const SizedBox(height: AppSpace.l),
                    ProgressButton(
                      label: 'Delete account',
                      doneLabel: 'Deleted',
                      destructive: true,
                      phase: _phase,
                      onPressed: _armed ? _submit : null,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

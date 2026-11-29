import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/household_api.dart';
import '../../core/household.dart';
import '../../core/secure_window.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart' show displayMoney;
import '../../shared/premium.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'household_look.dart';

/// Shows the one-time invite code held in [shareCodeProvider] and drops it when the sheet closes. [share] is the
/// pending invite, so a lost code can be replaced with a new one.
Future<void> showCodeSheet(
  BuildContext context,
  ProviderContainer container,
  HouseholdShare share,
) async {
  final copied = ValueNotifier<String?>(null);
  try {
    await showAppSheet<void>(
      context,
      detents: false,
      // Nothing to discard, but this turns the drag-down off: it would close the sheet while a new code is made.
      guardDiscard: true,
      builder: (_) => CodeSheet(share: share, copied: copied),
    );
  } finally {
    // The code lives in memory for this sheet only.
    container.read(shareCodeProvider.notifier).clear();
    // And not on the clipboard either, if it is still what was copied from here.
    final text = copied.value;
    copied.dispose();
    if (text != null) {
      try {
        final now = await Clipboard.getData(Clipboard.kTextPlain);
        if (now?.text == text) {
          await Clipboard.setData(const ClipboardData(text: ''));
        }
      } on Object {
        // No clipboard to clear (a test, a platform without one).
      }
    }
  }
}

class CodeSheet extends ConsumerStatefulWidget {
  const CodeSheet({super.key, required this.share, this.copied});
  final HouseholdShare share;

  /// Told the text copied from this sheet, so it can be taken off the clipboard when the sheet closes.
  final ValueNotifier<String?>? copied;

  @override
  ConsumerState<CodeSheet> createState() => _CodeSheetState();
}

class _CodeSheetState extends ConsumerState<CodeSheet> {
  bool _copied = false;
  bool _busy = false;
  late final SecureWindow _secure;

  @override
  void initState() {
    super.initState();
    // An invite code is on show: keep the window out of screenshots, screen recordings and the recent apps picture.
    // Held in a field: `ref` cannot be read in dispose.
    _secure = ref.read(secureWindowProvider);
    _secure.set(true);
  }

  @override
  void dispose() {
    _secure.set(false);
    super.dispose();
  }

  String? _error;

  Future<void> _copy(String code) async {
    // Told first: a sheet closed mid-copy must still know to take the code off the clipboard.
    widget.copied?.value = code;
    await Clipboard.setData(ClipboardData(text: code));
    Haptics.success();
    if (mounted) setState(() => _copied = true);
  }

  Future<void> _renew() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // A fresh key each time, never a retry's: the server leaves the code out of a replayed answer, and the old code
      // may already be dead, so repeating the request would only show nothing. Another rotation shows a code.
      final fresh = await ref
          .read(householdProvider.notifier)
          .newCode(widget.share);
      if (mounted) {
        ref.read(shareCodeProvider.notifier).show(fresh);
        Haptics.success();
        setState(() {
          _busy = false;
          _copied = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      Haptics.warn();
      setState(() {
        _busy = false;
        _error = householdMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final held = ref.watch(shareCodeProvider);
    final code = held?.shareId == widget.share.id ? held?.code : null;
    final who = widget.share.member.label;
    // While a new code is being made the old one is already dead: the sheet stays until the new one is on screen.
    return PopScope(
      canPop: !_busy,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetHeader(
              title: 'Invite code',
              trailing: SheetAction(
                'Done',
                strong: true,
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
                  AppSpace.l,
                ),
                children: [
                  if (code != null) ...[
                    Text(
                      'Invite for $who',
                      style: t.bodyMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpace.m),
                    Slab(
                      tint: c.hero,
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpace.l,
                        horizontal: AppSpace.gutter,
                      ),
                      child: Semantics(
                        container: true,
                        label: 'Invite code, ${spokenCode(code)}',
                        child: ExcludeSemantics(
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.center,
                              child: Text(
                                code,
                                key: const ValueKey('invite-code'),
                                style: displayMoney(
                                  context,
                                  size: 36,
                                ).copyWith(letterSpacing: 4),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.m),
                    InlineMessage(
                      icon: Icons.mark_email_unread_outlined,
                      message: codeNote,
                    ),
                    const SizedBox(height: AppSpace.s),
                    Text(
                      'This is the only time the app shows it. If it gets lost, make a new code and the old one stops working.',
                      style: t.bodySmall,
                    ),
                    const SizedBox(height: AppSpace.l),
                    OutlinedButton.icon(
                      key: const ValueKey('copy-code'),
                      onPressed: () => _copy(code),
                      icon: Icon(
                        _copied ? Icons.check_rounded : Icons.copy_rounded,
                        size: 18,
                      ),
                      label: Text(_copied ? 'Copied' : 'Copy code'),
                    ),
                  ] else ...[
                    EmptyState(
                      icon: Icons.key_off_outlined,
                      title: 'No code to show',
                      message:
                          'The code is only shown once, when the invite is made. Make a new code for $who: the old one stops working.',
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: AppSpace.m),
                    InlineMessage(
                      warn: true,
                      icon: Icons.error_outline_rounded,
                      message: _error!,
                    ),
                  ],
                  const SizedBox(height: AppSpace.s),
                  TextButton(
                    key: const ValueKey('new-code'),
                    onPressed: _busy ? null : _renew,
                    child: Text(
                      _busy ? 'Making a new code' : 'Make a new code',
                    ),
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

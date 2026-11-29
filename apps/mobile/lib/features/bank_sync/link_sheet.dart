import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/aa_api.dart';
import '../../core/api/api_error.dart';
import '../../core/api/idempotency.dart';
import '../../core/bank_sync.dart';
import '../../shared/haptics.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'bank_sync_copy.dart';
import 'bank_sync_screen.dart' show BridgeMark, Fact;

/// Opens the link flow. Pops with the id of the link when it was approved (so the caller can open it to map
/// accounts), or null when closed.
Future<String?> showLinkBankSheet(BuildContext context) =>
    showAppSheet<String>(context, detents: false, builder: (_) => const LinkBankSheet());

enum _Step { before, opening, waiting, checking, pending, linked, ended }

/// The link flow in one sheet: what to do first, make the link, open the bank's page in the browser, then on the way
/// back read the link's status. The address of the bank's page is used once and never kept (not in state, not in
/// the log).
class LinkBankSheet extends ConsumerStatefulWidget {
  const LinkBankSheet({super.key});

  @override
  ConsumerState<LinkBankSheet> createState() => _LinkBankSheetState();
}

class _LinkBankSheetState extends ConsumerState<LinkBankSheet> with WidgetsBindingObserver {
  _Step _step = _Step.before;
  String? _consentId;
  String? _error;
  // One key per tap on Continue; kept across a retry of the same tap, renewed when the answer had no address.
  String _key = newIdempotencyKey();
  AaConsent? _consent;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from the browser: read the link once without a tap.
    if (state == AppLifecycleState.resumed && _step == _Step.waiting) _check();
  }

  Future<void> _continue() async {
    Haptics.select();
    setState(() {
      _step = _Step.opening;
      _error = null;
    });
    final notifier = ref.read(bankSyncProvider.notifier);
    final launcher = ref.read(externalLauncherProvider);
    final api = ref.read(aaApiProvider);
    try {
      final made = await notifier.link(key: _key);
      _consentId = made.consent.id;
      // Closed while the link was being made: its page can never be opened, so end it again.
      if (!mounted) {
        await _dropUnopened(api, notifier, made.consent.id);
        return;
      }
      final uri = safeConsentUri(made.redirectUrl);
      if (made.redirectUrl == null) {
        // A replay of an earlier tap: its address was shown once already, so that link is ended and a new tap makes a new one.
        _key = newIdempotencyKey();
        await _dropUnopened(api, notifier, made.consent.id);
        if (!mounted) return;
        return _stop('That link was already started and its page can only be opened once. Start a new link.');
      }
      if (uri == null) {
        _key = newIdempotencyKey();
        await _dropUnopened(api, notifier, made.consent.id);
        if (!mounted) return;
        return _stop("The page the provider sent isn't a secure address, so it wasn't opened. Start a new link.");
      }
      var opened = false;
      try {
        opened = await launcher(uri);
      } catch (_) {
        // A launcher that throws is the same as a browser that would not open.
      }
      if (!opened) {
        _key = newIdempotencyKey();
        await _dropUnopened(api, notifier, made.consent.id);
        if (!mounted) return;
        return _stop("Couldn't open your browser. Start a new link, or end this one from the list.");
      }
      if (!mounted) return;
      setState(() => _step = _Step.waiting);
    } catch (e) {
      if (!mounted) return;
      // Only a failure with no answer (the network, or an answer that could not be read) may be retried under the same
      // key; a rejection by the server (the limit, a provider error) could be replayed from that key.
      // An idempotency conflict means the first request is still running: a new key would make a second link.
      if (e is ApiException && !e.isNetwork && (e.status ?? 0) >= 400 && e.code != 'IDEMPOTENCY_CONFLICT') {
        _key = newIdempotencyKey();
      }
      // The answer may have been lost after the link was made: it would sit in the list, without its page, until revoked.
      final lost = e is ApiException && (e.isNetwork || e.code == 'BAD_RESPONSE')
          ? ' If you close this and the link was made anyway, it counts toward your 5 bank links until you revoke it from the list.'
          : '';
      _stop('${aaErrorText(e, AaAction.link)}$lost');
    }
  }

  /// A link whose page could not be opened can never be approved (its address was sent once) and would count toward
  /// the limit of five, so it is ended again. Best effort, straight on the client taken before the awaits (no `ref`,
  /// so it is safe after the sheet is gone): the list still offers Revoke if this fails, and the server's `aa` event
  /// refreshes any open list.
  Future<void> _dropUnopened(AaApi api, BankSyncNotifier notifier, String id) async {
    try {
      await api.revoke(id, idempotencyKey: newIdempotencyKey());
    } catch (_) {
      return;
    }
    // The list behind still shows the link made a moment ago as waiting; read it again (a gone notifier is fine).
    try {
      await notifier.refresh();
    } catch (_) {}
  }

  void _stop(String message) {
    Haptics.warn();
    setState(() {
      _step = _Step.before;
      _error = message;
    });
  }

  Future<void> _check() async {
    final id = _consentId;
    if (id == null || _step == _Step.checking) return;
    setState(() {
      _step = _Step.checking;
      _error = null;
    });
    try {
      final consent = await ref.read(bankSyncProvider.notifier).refreshConsent(id);
      if (!mounted) return;
      final done = consent.status == ConsentStatus.active;
      final over = const {ConsentStatus.failed, ConsentStatus.expired, ConsentStatus.revoked}.contains(consent.status);
      if (done) Haptics.success();
      if (over) Haptics.warn();
      setState(() {
        _consent = consent;
        _step = done ? _Step.linked : (over ? _Step.ended : _Step.pending);
      });
    } catch (e) {
      if (!mounted) return;
      Haptics.warn();
      setState(() {
        _step = _Step.waiting;
        _error = aaErrorText(e, AaAction.check);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keeps the list alive while the sheet is open, so making the link updates it.
    ref.listen(bankSyncProvider, (_, _) {});
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final busy = _step == _Step.opening || _step == _Step.checking;
    final linked = _step == _Step.linked;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(
          title: 'Link a bank',
          leading: SheetAction(linked ? 'Later' : 'Close', onPressed: () => Navigator.of(context).pop()),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, AppSpace.m),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BridgeMark(live: linked),
                const SizedBox(height: AppSpace.l),
                ..._body(t, c),
                if (_error != null) ...[
                  const SizedBox(height: AppSpace.m),
                  InlineMessage(warn: true, icon: Icons.error_outline_rounded, message: _error!),
                ],
              ],
            ),
          ),
        ),
        // The action stays in thumb reach however long the text above grows (200% text scrolls only the words).
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.xs, AppSpace.gutter, AppSpace.l),
          child: SizedBox(width: double.infinity, child: _action(busy)),
        ),
      ],
    );
  }

  List<Widget> _body(TextTheme t, AppColors c) => switch (_step) {
    _Step.before || _Step.opening => [
      Text('Before you go', style: t.titleLarge),
      const SizedBox(height: AppSpace.m),
      const Fact(
        icon: LucideIcons.externalLink,
        title: 'You will leave the app',
        body: 'Your bank or its provider asks you to approve the link in your browser. Come back here afterwards.',
      ),
      const Fact(
        icon: LucideIcons.scale,
        title: 'Set your account balance first',
        body: 'Transactions older than today are added without changing the balance. Make each account balance match your bank.',
      ),
      const Fact(
        icon: LucideIcons.indianRupee,
        title: 'Rupee transactions only',
        body: 'Anything in another currency is left out.',
      ),
    ],
    _Step.waiting || _Step.checking => [
      Text('Finish at your bank', style: t.titleLarge),
      const SizedBox(height: AppSpace.s),
      Text('Approve the link in your browser, then come back. This checks by itself when you return.', style: t.bodyMedium),
    ],
    _Step.pending => [
      Text('Not approved yet', style: t.titleLarge),
      const SizedBox(height: AppSpace.s),
      Text(
        'Your bank has not confirmed the link. Finish approving it in the browser, then check again.',
        style: t.bodyMedium,
      ),
    ],
    _Step.ended => [
      Text("This link didn't go through", style: t.titleLarge),
      const SizedBox(height: AppSpace.s),
      Text(
        'The bank did not approve it, or it ended. Start a new link to try again.',
        style: t.bodyMedium,
      ),
    ],
    _Step.linked => [
      Text('Bank linked', style: t.titleLarge),
      const SizedBox(height: AppSpace.s),
      Text(
        _consent == null || _consent!.linkedAccounts.isEmpty
            ? 'The link is active. Its accounts have not shown up yet; open the link to check again.'
            : '${accountsCount(_consent!)} found. Choose which of your accounts each one feeds. '
                  'An account left unmapped is never read.',
        style: t.bodyMedium,
      ),
    ],
  };

  Widget _action(bool busy) {
    switch (_step) {
      case _Step.before:
      case _Step.opening:
        return ProgressButton(
          label: 'Continue',
          phase: busy ? SavePhase.busy : SavePhase.idle,
          onPressed: _continue,
        );
      case _Step.waiting:
      case _Step.pending:
      case _Step.checking:
        return ProgressButton(
          label: _step == _Step.pending ? 'Check again' : 'Check now',
          phase: busy ? SavePhase.busy : SavePhase.idle,
          onPressed: _check,
        );
      case _Step.ended:
        return FilledButton(
          onPressed: () => setState(() {
            _step = _Step.before;
            _consentId = null;
            _key = newIdempotencyKey();
          }),
          child: const Text('Start again'),
        );
      case _Step.linked:
        return FilledButton(onPressed: () => Navigator.of(context).pop(_consentId), child: const Text('Choose accounts'));
    }
  }
}

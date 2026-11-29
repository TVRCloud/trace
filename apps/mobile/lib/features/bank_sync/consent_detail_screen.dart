import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/aa_api.dart';
import '../../core/api/api_error.dart';
import '../../core/api/idempotency.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/models.dart' show Account;
import '../../core/bank_sync.dart';
import '../../core/providers.dart';
import '../../shared/account_picker.dart';
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'bank_sync_copy.dart';
import 'bank_sync_screen.dart' show BridgeMark, NotSetUp;
import 'link_sheet.dart';

/// One bank link: its status, the accounts it reached with a picker for which of your accounts each feeds, Sync now
/// and Revoke. Accounts left unmapped are never read, and the screen says so.
class ConsentDetailScreen extends ConsumerStatefulWidget {
  const ConsentDetailScreen({super.key, required this.id});
  final String id;

  @override
  ConsumerState<ConsentDetailScreen> createState() => _ConsentDetailScreenState();
}

class _ConsentDetailScreenState extends ConsumerState<ConsentDetailScreen> {
  SavePhase _sync = SavePhase.idle;
  List<String>? _syncLines;
  String? _syncProblem;
  bool _checking = false;
  bool _revoking = false;
  // Set after Revoke when the provider did not confirm.
  bool _withdrawAtBank = false;
  // One idempotency key per tap, kept only while a retry follows a dropped connection: an answer from the server
  // (or success) ends it, so the next tap is a new action.
  final _keys = <String, String>{};

  String _keyFor(String action) => _keys.putIfAbsent(action, newIdempotencyKey);

  void _settle(String action, Object? error) {
    if (error is ApiException && !error.isNetwork || error == null) _keys.remove(action);
  }

  void _said(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _check() async {
    if (_checking) return;
    setState(() => _checking = true);
    try {
      await ref.read(bankSyncProvider.notifier).refreshConsent(widget.id);
    } catch (e) {
      Haptics.warn();
      _said(aaErrorText(e, AaAction.check));
    }
    if (mounted) setState(() => _checking = false);
  }

  Future<void> _pick(AaConsent consent, LinkedAccount linked) async {
    Haptics.select();
    final List<Account> accounts;
    try {
      accounts = await ref.read(accountsProvider.future);
    } catch (e) {
      _said(aaErrorText(e, AaAction.load));
      return;
    }
    if (!mounted) return;
    final choice = await showAccountPicker(
      context,
      accounts: accounts,
      selectedId: linked.mappedAccountId,
      allowAll: true,
      allLabel: 'Do not import this account',
      title: 'Import ${linked.bankName} into',
    );
    if (!mounted || choice == null || choice.id == linked.mappedAccountId) return;
    try {
      final action = 'map:${linked.id}:${choice.id}';
      try {
        await ref.read(bankSyncProvider.notifier).mapAccount(consent.id, linked.id, choice.id, key: _keyFor(action));
        _keys.removeWhere((k, _) => k.startsWith('map:${linked.id}:'));
      } catch (e) {
        _settle(action, e);
        if (e is ApiException && !e.isNetwork) _keys.removeWhere((k, _) => k.startsWith('map:${linked.id}:'));
        rethrow;
      }
      Haptics.success();
    } catch (e) {
      Haptics.warn();
      _said(aaErrorText(e, AaAction.map));
    }
  }

  Future<void> _syncNow() async {
    setState(() {
      _sync = SavePhase.busy;
      _syncLines = null;
      _syncProblem = null;
    });
    try {
      final r = await ref.read(bankSyncProvider.notifier).sync(widget.id, key: _keyFor('sync'));
      _settle('sync', null);
      if (!mounted) return;
      if (r.failed || r.linkEnded) {
        Haptics.warn();
      } else {
        Haptics.success();
      }
      setState(() {
        _sync = r.failed || r.linkEnded ? SavePhase.idle : SavePhase.done;
        _syncLines = syncLines(r);
      });
      if (!r.failed && !r.linkEnded) {
        await Future<void>.delayed(const Duration(milliseconds: 1400));
        if (mounted) setState(() => _sync = SavePhase.idle);
      }
    } catch (e) {
      _settle('sync', e);
      if (!mounted) return;
      Haptics.warn();
      setState(() {
        _sync = SavePhase.idle;
        _syncProblem = aaErrorText(e, AaAction.sync);
      });
    }
  }

  Future<void> _revoke(AaConsent consent) async {
    if (_revoking) return;
    setState(() => _revoking = true);
    final ok = await confirmDestructive(
      context,
      title: 'Revoke this link?',
      body: 'Reading from ${consentTitle(consent)} stops. Transactions already imported stay. You can link the bank again later.',
      action: 'Revoke',
    );
    if (!mounted) return;
    if (!ok) {
      setState(() => _revoking = false);
      return;
    }
    try {
      final r = await ref.read(bankSyncProvider.notifier).revoke(consent.id, key: _keyFor('revoke'));
      _settle('revoke', null);
      if (!mounted) return;
      setState(() => _withdrawAtBank = !r.providerRevoked);
      if (r.providerRevoked) _said('Link revoked');
    } catch (e) {
      _settle('revoke', e);
      // A revoke that landed but whose answer was lost: the retry is refused as already ended. Read the list again
      // and, if the link is ended, just show it as Ended.
      var ended = false;
      if (e is ApiException && e.status == 409 && mounted) {
        await ref.read(bankSyncProvider.notifier).refresh();
        if (!mounted) return;
        ended = ref.read(bankSyncProvider).value?.consents.where((c) => c.id == consent.id).firstOrNull?.status == ConsentStatus.revoked;
      }
      if (!ended) {
        Haptics.warn();
        _said(aaErrorText(e, AaAction.revoke));
      }
    }
    if (mounted) setState(() => _revoking = false);
  }

  Future<void> _relink() async {
    Haptics.select();
    final id = await showLinkBankSheet(context);
    if (id != null && mounted && id != widget.id) context.pushReplacement('/settings/bank-sync/$id');
  }

  @override
  Widget build(BuildContext context) {
    final overview = ref.watch(bankSyncProvider);
    final consent = overview.value?.consents.where((c) => c.id == widget.id).firstOrNull;
    // A deep link to a link when the server has no provider: the calm state, nothing to press.
    final off = overview.value?.configured == false;
    return DetailScaffold(
      showAlertsBell: false,
      title: 'Bank link',
      onRefresh: () => ref.read(bankSyncProvider.notifier).refresh(),
      children: [
        if (off)
          const NotSetUp()
        else if (consent != null)
          ..._content(consent)
        else if (overview.hasError)
          _error(overview.error!)
        else if (overview.hasValue)
          ErrorState(message: 'This link is no longer in your list.', onRetry: () => ref.invalidate(bankSyncProvider))
        else
          const Column(
            children: [
              Skeleton(height: 150, radius: AppRadii.xl),
              SizedBox(height: AppSpace.m),
              Skeleton(height: 120, radius: AppRadii.lg),
            ],
          ),
        const SizedBox(height: AppSpace.l),
      ],
    );
  }

  Widget _error(Object error) {
    if (isAaNotConfigured(error)) return const NotSetUp();
    if (isOldServer(error)) return const InlineMessage(warn: true, icon: Icons.system_update_alt_rounded, message: aaOldServerText);
    return ErrorState(message: aaErrorText(error, AaAction.load), onRetry: () => ref.invalidate(bankSyncProvider));
  }

  List<Widget> _content(AaConsent consent) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final hidden = ref.watch(balanceHiddenProvider);
    final status = consent.status;
    String nameOf(String? id) {
      for (final a in accounts) {
        if (a.id == id) return a.name;
      }
      return 'an account';
    }

    final ends = consent.expiresAt?.toLocal();
    final canSync = status == ConsentStatus.active && consent.hasMapped;
    return [
      Entrance(
        child: Slab(
          tint: status == ConsentStatus.active ? c.income : null,
          radius: AppRadii.xl,
          padding: const EdgeInsets.all(AppSpace.gutter),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BridgeMark(live: status == ConsentStatus.active && consent.hasMapped),
              const SizedBox(height: AppSpace.m),
              Semantics(header: true, child: Text(consentTitle(consent), style: t.titleLarge)),
              const SizedBox(height: AppSpace.s),
              Wrap(
                spacing: AppSpace.s,
                runSpacing: AppSpace.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  StatusPill(icon: statusIcon(status), label: statusLabel(status), tone: statusTone(status)),
                  Text(lastSyncText(consent), style: t.bodyMedium?.copyWith(color: c.ink2)),
                ],
              ),
              if (ends != null && consent.live) ...[
                const SizedBox(height: AppSpace.xs),
                Text('Access ends ${DateFormat('d MMM y').format(ends)}', style: t.bodySmall?.copyWith(color: c.ink3)),
              ],
            ],
          ),
        ),
      ),
      if (consent.lastError != null && consent.live) ...[
        const SizedBox(height: AppSpace.m),
        const InlineMessage(
          warn: true,
          icon: LucideIcons.circleAlert,
          message: 'The last read ran into a problem. Syncing again may fix it.',
        ),
      ],
      ..._statusNote(consent),
      if (_withdrawAtBank || (status == ConsentStatus.revoked && consent.lastError == 'revoke_not_confirmed')) ...[
        const SizedBox(height: AppSpace.m),
        const InlineMessage(
          warn: true,
          icon: LucideIcons.triangleAlert,
          message: "The link is ended here, but the provider didn't confirm it. You may need to withdraw access in your bank's app or website too.",
        ),
      ],
      if (consent.linkedAccounts.isNotEmpty) ...[
        const SizedBox(height: AppSpace.m),
        Entrance(
          index: 1,
          child: GroupedSection(
            header: 'Linked accounts',
            footer: consent.live
                ? 'Each account is read only if you pick where it goes. An account left unmapped is never read.'
                : null,
            children: [
              for (final a in consent.linkedAccounts)
                ListRow(
                  leading: RowIcon(a.mapped ? LucideIcons.link : LucideIcons.unlink, color: a.mapped ? RowColors.green : RowColors.graphite),
                  title: '${a.bankName} ${hidden ? '•• ••••' : (a.last4 == null ? '' : '•• ${a.last4}')}'.trim(),
                  subtitle: a.mapped
                      ? 'Goes into ${nameOf(a.mappedAccountId)}'
                      : 'Not mapped, so not read',
                  chevron: consent.live,
                  onTap: consent.live ? () => _pick(consent, a) : null,
                ),
            ],
          ),
        ),
      ],
      if (consent.live && consent.linkedAccounts.isNotEmpty) ...[
        const SizedBox(height: AppSpace.m),
        const InlineMessage(
          icon: LucideIcons.scale,
          message: "Transactions from before you linked are added without changing balances. Set each account's balance to match your bank.",
        ),
      ],
      if (status == ConsentStatus.active) ...[
        const SizedBox(height: AppSpace.l),
        ProgressButton(label: 'Sync now', doneLabel: 'Synced', phase: _sync, onPressed: canSync ? _syncNow : null),
        if (!canSync)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s),
            child: Text('Pick where an account goes above to start syncing.', style: t.bodySmall?.copyWith(color: c.ink3)),
          ),
        if (_syncProblem != null) ...[
          const SizedBox(height: AppSpace.m),
          InlineMessage(warn: true, icon: Icons.error_outline_rounded, message: _syncProblem!),
        ],
        if (_syncLines != null) ...[const SizedBox(height: AppSpace.m), _SyncResult(lines: _syncLines!)],
      ],
      if (consent.live) ...[
        const SizedBox(height: AppSpace.l),
        Center(
          child: TextButton(
            onPressed: _revoking ? null : () => _revoke(consent),
            style: TextButton.styleFrom(foregroundColor: c.expense),
            child: Text(_revoking ? 'Revoking' : 'Revoke this link'),
          ),
        ),
      ],
    ];
  }

  List<Widget> _statusNote(AaConsent consent) {
    switch (consent.status) {
      case ConsentStatus.pending:
        return [
          const SizedBox(height: AppSpace.m),
          InlineMessage(
            icon: LucideIcons.clock,
            message: 'Waiting for you to approve this link at your bank. After approving, check its status.',
            action: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(onPressed: _checking ? null : _check, child: Text(_checking ? 'Checking' : 'Check status')),
            ),
          ),
        ];
      case ConsentStatus.paused:
        return const [
          SizedBox(height: AppSpace.m),
          InlineMessage(warn: true, icon: LucideIcons.circlePause, message: 'This link is paused, so nothing is read until it resumes.'),
        ];
      case ConsentStatus.revoked:
      case ConsentStatus.expired:
      case ConsentStatus.failed:
        final why = switch (consent.status) {
          ConsentStatus.revoked => 'This link was ended. Nothing is read from it, and the transactions already imported stay.',
          ConsentStatus.expired => 'Access ran out. Link the bank again to keep syncing; what was imported stays.',
          _ => "This link didn't finish. Start a new link to try again.",
        };
        return [
          const SizedBox(height: AppSpace.m),
          InlineMessage(
            icon: LucideIcons.circleSlash,
            message: why,
            action: consent.status == ConsentStatus.revoked
                ? null
                : Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(onPressed: _relink, child: const Text('Link a bank')),
                  ),
          ),
        ];
      case ConsentStatus.active:
      case ConsentStatus.unknown:
        return const [];
    }
  }
}

class _SyncResult extends StatelessWidget {
  const _SyncResult({required this.lines});
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Slab(
      radius: AppRadii.md,
      padding: const EdgeInsets.all(AppSpace.gutter),
      child: Semantics(
        liveRegion: true,
        container: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(lines.first, style: t.titleSmall),
            for (final l in lines.skip(1)) Padding(padding: const EdgeInsets.only(top: AppSpace.xs), child: Text(l, style: t.bodyMedium)),
          ],
        ),
      ),
    );
  }
}

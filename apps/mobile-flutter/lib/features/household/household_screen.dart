import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/household_api.dart';
import '../../core/household.dart';
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'accept_sheet.dart';
import 'code_sheet.dart';
import 'household_look.dart';
import 'invite_sheet.dart';

/// Settings > Household (and the Plan entry): who you share accounts with, and the households shared with you.
class HouseholdScreen extends ConsumerStatefulWidget {
  const HouseholdScreen({super.key});

  @override
  ConsumerState<HouseholdScreen> createState() => _HouseholdScreenState();
}

class _HouseholdScreenState extends ConsumerState<HouseholdScreen> {
  void _said(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _refresh() =>
      ref.read(householdProvider.notifier).refresh().catchError((_) {});

  Future<void> _invite() async {
    Haptics.select();
    final container = ProviderScope.containerOf(context);
    final saved = await showInviteSheet(context);
    if (saved == null) return;
    // The screen went away during the sheet's closing beat: the code has nothing left to show it.
    if (!mounted) {
      container.read(shareCodeProvider.notifier).clear();
      return;
    }
    await showCodeSheet(context, container, saved);
  }

  Future<void> _accept(HouseholdShare invite) async {
    Haptics.select();
    final answer = await showAcceptSheet(context, invite);
    if (!mounted || answer == null) return;
    _said(
      answer == InviteAnswer.accepted
          ? 'You joined ${invite.owner.label}'
          : 'Invite declined',
    );
  }

  Future<void> _actions(HouseholdShare share) async {
    Haptics.select();
    final container = ProviderScope.containerOf(context);
    final pick = await showAppSheet<_ShareAction>(
      context,
      detents: false,
      builder: (ctx) => _ActionsSheet(share: share),
    );
    if (pick == null || !mounted) return;
    switch (pick) {
      case _ShareAction.edit:
        final saved = await showInviteSheet(context, share: share);
        if (saved != null) _said('Access updated');
      case _ShareAction.code:
        try {
          // A fresh key each time: a replayed answer has no code (see the code sheet).
          final fresh = await ref
              .read(householdProvider.notifier)
              .newCode(share);
          // Nothing left to show it (the screen went away): the new code is not kept.
          if (!mounted) return;
          container.read(shareCodeProvider.notifier).show(fresh);
        } catch (e) {
          _said(householdMessage(e));
          return;
        }
        if (mounted) await showCodeSheet(context, container, share);
      case _ShareAction.stop:
        await _stop(share);
    }
  }

  Future<void> _stop(HouseholdShare share) async {
    final ok = await confirmDestructive(
      context,
      title: share.needsCode
          ? 'Cancel this invite?'
          : 'Stop sharing with ${share.member.label}?',
      body: share.needsCode
          ? 'The code stops working. You can invite them again later.'
          : 'They lose access to your shared accounts right away. Nothing is deleted from your accounts.',
      action: share.needsCode ? 'Cancel invite' : 'Stop sharing',
    );
    if (!ok || !mounted) return;
    try {
      await ref
          .read(actionKeysProvider)
          .run(
            'stop:${share.id}',
            (key) =>
                ref.read(householdProvider.notifier).remove(share, key: key),
          );
      _said(share.needsCode ? 'Invite cancelled' : 'Stopped sharing');
    } catch (e) {
      _said(householdMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final shares = ref.watch(householdProvider);
    final tooOld = shares.hasError && isOldServer(shares.error!);
    return DetailScaffold(
      showAlertsBell: false,
      title: 'Household',
      actions: [
        RoundIconButton(
          tooltip: 'Invite someone',
          icon: LucideIcons.userPlus,
          onPressed: tooOld ? null : _invite,
        ),
      ],
      onRefresh: _refresh,
      children: [
        ...switch (shares) {
          AsyncData(:final value) when value.isEmpty => [
            HouseholdEmpty(onInvite: _invite),
          ],
          AsyncData(:final value) => _list(value),
          AsyncError(:final error) => [_errorView(error)],
          _ => const [SkeletonRows(count: 3)],
        },
        const SizedBox(height: AppSpace.l),
      ],
    );
  }

  List<Widget> _list(SharesResult r) {
    final t = Theme.of(context).textTheme;
    return [
      if (r.invites.isNotEmpty)
        Entrance(
          child: GroupedSection(
            header: 'Invites for you',
            dividerIndent: ListRow.textInset - 14,
            children: [
              for (final s in r.invites)
                ListRow(
                  key: ValueKey('invite-${s.id}'),
                  leading: InitialsAvatar(name: s.owner.label, size: 40),
                  title: s.owner.label,
                  subtitle:
                      '${accountsLine(s.accountCount)}, ${roleLabel(s.role).toLowerCase()}',
                  value: 'Join',
                  chevron: true,
                  onTap: () => _accept(s),
                ),
            ],
          ),
        ),
      if (r.households.isNotEmpty)
        Entrance(
          index: 1,
          child: GroupedSection(
            header: 'Shared with you',
            dividerIndent: ListRow.textInset - 14,
            children: [
              for (final s in r.households)
                ListRow(
                  key: ValueKey('household-${s.id}'),
                  leading: InitialsAvatar(name: s.owner.label, size: 40),
                  title: s.owner.label,
                  subtitle:
                      '${accountsLine(s.accountCount)}, ${roleLabel(s.role).toLowerCase()}',
                  chevron: true,
                  onTap: s.owner.id == null
                      ? null
                      : () => context.push('/plan/household/${s.owner.id}'),
                ),
            ],
          ),
        ),
      Entrance(
        index: 2,
        child: GroupedSection(
          header: 'You share',
          dividerIndent: ListRow.textInset - 14,
          footer: r.owned.isEmpty
              ? 'Nobody yet. Use the plus to invite someone.'
              : null,
          children: [
            for (final s in r.owned)
              ListRow(
                key: ValueKey('owned-${s.id}'),
                leading: InitialsAvatar(name: s.member.label, size: 40),
                title: s.member.label,
                subtitle: [
                  accountsLine(s.accountCount),
                  roleLabel(s.role).toLowerCase(),
                  if (s.includeBudgets) 'with budgets',
                ].join(', '),
                trailing: StatusPill(
                  icon: s.needsCode ? LucideIcons.clock : LucideIcons.check,
                  label: switch (s.status) {
                    ShareStatus.pending => 'Waiting',
                    ShareStatus.expired => 'Expired',
                    ShareStatus.active => 'Active',
                  },
                  tone: s.needsCode ? PillTone.warn : PillTone.good,
                ),
                onTap: () => _actions(s),
              ),
            if (r.owned.isEmpty)
              Padding(
                padding: const EdgeInsets.all(AppSpace.gutter),
                child: Text(
                  'You are not sharing anything.',
                  style: t.bodyMedium,
                ),
              ),
          ],
        ),
      ),
    ];
  }

  Widget _errorView(Object error) {
    if (isOldServer(error)) {
      return InlineMessage(
        warn: true,
        icon: Icons.system_update_alt_rounded,
        message: "This server can't share households yet. Update the server, then pull down to try again.",
        action: TextButton(
          onPressed: () => ref.invalidate(householdProvider),
          child: const Text('Try again'),
        ),
      );
    }
    return ErrorState(
      message: error is ApiException
          ? error.plainMessage
          : "Couldn't load your household.",
      onRetry: () => ref.invalidate(householdProvider),
    );
  }
}

/// First run: nothing shared and no invite waiting.
class HouseholdEmpty extends StatelessWidget {
  const HouseholdEmpty({super.key, required this.onInvite});
  final VoidCallback onInvite;

  @override
  Widget build(BuildContext context) => EmptyState(
    icon: LucideIcons.house,
    title: 'Share with someone you trust',
    message: 'Let a partner or family member see the accounts you pick, or add to them. You choose what they see and can stop at any time. An invite for you shows up here.',
    action: FilledButton(
      onPressed: onInvite,
      child: const Text('Invite someone'),
    ),
  );
}

enum _ShareAction { edit, code, stop }

class _ActionsSheet extends StatelessWidget {
  const _ActionsSheet({required this.share});
  final HouseholdShare share;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    void pick(_ShareAction a) {
      Haptics.select();
      Navigator.of(context).pop(a);
    }

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: share.member.label,
            leading: SheetAction(
              'Cancel',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(
                AppSpace.gutter,
                0,
                AppSpace.gutter,
                AppSpace.l,
              ),
              children: [
                GroupedSection(
                  dividerIndent: ListRow.textInset,
                  children: [
                    ListRow(
                      key: const ValueKey('action-edit'),
                      leading: const RowIcon(
                        LucideIcons.slidersHorizontal,
                        color: RowColors.blue,
                      ),
                      title: 'Change access',
                      subtitle: 'Accounts, role and budgets',
                      chevron: true,
                      onTap: () => pick(_ShareAction.edit),
                    ),
                    if (share.needsCode)
                      ListRow(
                        key: const ValueKey('action-code'),
                        leading: const RowIcon(
                          LucideIcons.keyRound,
                          color: RowColors.indigo,
                        ),
                        title: 'New invite code',
                        subtitle: 'The old code stops working',
                        chevron: true,
                        onTap: () => pick(_ShareAction.code),
                      ),
                  ],
                ),
                GroupedSection(
                  children: [
                    ListRow(
                      key: const ValueKey('action-stop'),
                      title: share.needsCode ? 'Cancel invite' : 'Stop sharing',
                      destructive: true,
                      onTap: () => pick(_ShareAction.stop),
                    ),
                  ],
                ),
                if (share.needsCode)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.s),
                    child: Text(
                      'They have not joined yet. $codeNote',
                      style: t.bodySmall,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

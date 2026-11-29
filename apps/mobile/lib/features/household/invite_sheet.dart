import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/household_api.dart';
import '../../core/api/models.dart' show Account;
import '../../core/api/idempotency.dart';
import '../../core/household.dart';
import '../../core/labels.dart';
import '../../core/providers.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'household_look.dart';

/// Invite someone (when [share] is null) or change what an existing share gives. Returns the saved share, or null
/// when the sheet was closed without saving. A new invite's code is held in [shareCodeProvider] for the code sheet.
Future<HouseholdShare?> showInviteSheet(
  BuildContext context, {
  HouseholdShare? share,
}) => showAppSheet<HouseholdShare>(
  context,
  detents: false,
  guardDiscard: true,
  discardMessage: 'Discard this invite?',
  builder: (_) => InviteSheet(share: share),
);

class InviteSheet extends ConsumerStatefulWidget {
  const InviteSheet({super.key, this.share});
  final HouseholdShare? share;

  @override
  ConsumerState<InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends ConsumerState<InviteSheet> {
  late final TextEditingController _email = TextEditingController(
    text: widget.share?.member.email ?? '',
  );
  late final Set<String> _accounts = {...?widget.share?.accountIds};
  late ShareRole _role = widget.share?.role ?? ShareRole.viewer;
  late bool _budgets = widget.share?.includeBudgets ?? false;
  String? _error;
  int _shake = 0;
  SavePhase _phase = SavePhase.idle;

  /// One key per action: a retry of the same save reuses it so the server applies it once; a changed form gets a new
  /// one (the server rejects a key reused with a different body).
  String _key = newIdempotencyKey();
  String? _keyFor;

  bool get _editing => widget.share != null;
  bool get _busy => _phase != SavePhase.idle;

  @override
  void initState() {
    super.initState();
    _email.addListener(_changed);
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    SheetDiscardGuard.setDirty(context, _dirty);
    setState(() => _error = null);
  }

  bool get _dirty {
    final s = widget.share;
    if (s == null) return _email.text.trim().isNotEmpty || _accounts.isNotEmpty;
    return _role != s.role ||
        _budgets != s.includeBudgets ||
        !_sameIds(_accounts, s.accountIds);
  }

  static bool _sameIds(Set<String> a, List<String> b) =>
      a.length == b.toSet().length && a.containsAll(b);

  String? _validate() {
    if (!_editing && !looksLikeEmail(_email.text)) {
      return 'Type the email they use for this app';
    }
    if (_accounts.isEmpty) return 'Pick at least one account to share';
    if (_accounts.length > 20) return 'Share 20 accounts at most';
    return null;
  }

  void _fail(String message) {
    Haptics.warn();
    setState(() {
      _phase = SavePhase.idle;
      _error = message;
      _shake++;
    });
    SheetDiscardGuard.setDirty(context, _dirty);
  }

  Future<void> _save() async {
    final problem = _validate();
    if (problem != null) {
      _fail(problem);
      return;
    }
    // Only accounts still on offer: one the owner archived since cannot be unticked here and would fail the save.
    final offered = ref.read(accountsProvider).value?.map((a) => a.id).toSet();
    final ids = [
      for (final id in _accounts)
        if (offered == null || offered.contains(id)) id,
    ]..sort();
    if (ids.isEmpty) {
      _fail('Pick at least one account to share');
      return;
    }
    final email = _email.text.trim().toLowerCase();
    final signature = '$email|${ids.join(',')}|${_role.name}|$_budgets';
    if (_keyFor != signature) {
      _key = newIdempotencyKey();
      _keyFor = signature;
    }
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    // Nothing to discard once it is on its way: the sheet stays until the server has answered, so a back press
    // cannot drop the invite (and its code) mid-flight.
    SheetDiscardGuard.setDirty(context, false);
    try {
      final notifier = ref.read(householdProvider.notifier);
      final existing = widget.share;
      IssuedShare? created;
      final HouseholdShare saved;
      if (existing == null) {
        created = await notifier.invite(
          email: email,
          accountIds: ids,
          role: _role,
          includeBudgets: _budgets,
          key: _key,
        );
        saved = created.share;
      } else {
        saved = await notifier.changeAccess(
          existing,
          accountIds: ids,
          role: _role,
          includeBudgets: _budgets,
          key: _key,
        );
      }
      if (!mounted) return;
      if (created != null) {
        // Only now, with this sheet still here to hand it on: the code never waits in memory with nothing to show it.
        final issued = created;
        ref
            .read(shareCodeProvider.notifier)
            .show(
              ShareCode(
                shareId: issued.share.id,
                email: email,
                code: issued.code,
              ),
            );
      }
      Haptics.success();
      SheetDiscardGuard.setDirty(context, false);
      setState(() => _phase = SavePhase.done);
      await Future<void>.delayed(
        Motion.of(context, const Duration(milliseconds: 420)),
      );
      if (mounted) Navigator.of(context).pop(saved);
    } catch (e) {
      if (!mounted) return;
      _fail(householdMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider);
    return PopScope(
      canPop: !_busy,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetHeader(
              title: _editing ? 'Access' : 'Invite',
              leading: SheetAction(
                'Cancel',
                onPressed: _busy
                    ? null
                    : () => Navigator.of(context).maybePop(),
              ),
            ),
            Flexible(child: _form(context, accounts)),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.gutter,
                AppSpace.s,
                AppSpace.gutter,
                AppSpace.m,
              ),
              child: SizedBox(
                width: double.infinity,
                child: ProgressButton(
                  label: _editing ? 'Save access' : 'Create invite',
                  doneLabel: _editing ? 'Saved' : 'Invite created',
                  phase: _phase,
                  onPressed: _save,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _form(BuildContext context, AsyncValue<List<Account>> accounts) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(
        AppSpace.gutter,
        0,
        AppSpace.gutter,
        AppSpace.l,
      ),
      children: [
        if (!_editing) ...[
          TextField(
            key: const ValueKey('invite-email'),
            controller: _email,
            enabled: !_busy,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: 'Their email',
              hintText: 'name@example.com',
            ),
          ),
          const SizedBox(height: AppSpace.xs),
          Text(
            'They must sign in with this email to accept.',
            style: t.bodySmall,
          ),
        ] else
          ListRow(
            title: widget.share!.member.label,
            subtitle: 'Invited by email',
          ),
        const SizedBox(height: AppSpace.l),
        Semantics(
          header: true,
          child: Text('Accounts they can see', style: t.titleSmall),
        ),
        const SizedBox(height: AppSpace.s),
        switch (accounts) {
          AsyncData(:final value) when value.isEmpty => Text(
            'You have no accounts to share yet.',
            style: t.bodyMedium,
          ),
          AsyncData(:final value) => GroupedSection(
            dividerIndent: AppSpace.gutter,
            children: [
              for (final a in value)
                Semantics(
                  selected: _accounts.contains(a.id),
                  child: ListRow(
                    key: ValueKey('pick-${a.id}'),
                    leading: RowIcon(
                      accountIcon(a.type),
                      color: RowColors.blue,
                    ),
                    title: a.name,
                    trailing: Icon(
                      _accounts.contains(a.id)
                          ? Icons.check_circle_rounded
                          : Icons.circle_outlined,
                      color: _accounts.contains(a.id) ? c.link : c.ink3,
                    ),
                    onTap: _busy
                        ? null
                        : () {
                            Haptics.select();
                            setState(() {
                              _error = null;
                              if (!_accounts.remove(a.id)) _accounts.add(a.id);
                            });
                            SheetDiscardGuard.setDirty(context, _dirty);
                          },
                  ),
                ),
            ],
          ),
          AsyncError() => Text(
            "Couldn't load your accounts. Close this and try again.",
            style: t.bodyMedium,
          ),
          _ => const SkeletonRows(count: 2),
        },
        const SizedBox(height: AppSpace.l),
        Semantics(
          header: true,
          child: Text('What they can do', style: t.titleSmall),
        ),
        const SizedBox(height: AppSpace.s),
        SegmentedPills<ShareRole>(
          values: ShareRole.values,
          labelOf: roleLabel,
          selected: _role,
          onChanged: (r) {
            if (_busy) return;
            setState(() {
              _role = r;
              _error = null;
            });
            SheetDiscardGuard.setDirty(context, _dirty);
          },
        ),
        const SizedBox(height: AppSpace.s),
        AnimatedSwitcher(
          duration: Motion.of(context, Motion.fast),
          child: Text(
            roleExplain(_role),
            key: ValueKey(_role),
            style: t.bodySmall,
          ),
        ),
        const SizedBox(height: AppSpace.l),
        GroupedSection(
          dividerIndent: AppSpace.gutter,
          children: [
            ListRow(
              title: 'Share budgets too',
              subtitle: 'Your monthly budgets by category',
              trailing: Switch(
                key: const ValueKey('invite-budgets'),
                value: _budgets,
                onChanged: _busy
                    ? null
                    : (v) {
                        Haptics.select();
                        setState(() => _budgets = v);
                        SheetDiscardGuard.setDirty(context, _dirty);
                      },
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s),
        InlineMessage(
          warn: _budgets,
          icon: Icons.visibility_outlined,
          message: budgetsWarning,
        ),
        if (_error != null) ...[
          const SizedBox(height: AppSpace.m),
          Shake(
            trigger: _shake,
            child: InlineMessage(
              warn: true,
              icon: Icons.error_outline_rounded,
              message: _error!,
            ),
          ),
        ],
      ],
    );
  }
}

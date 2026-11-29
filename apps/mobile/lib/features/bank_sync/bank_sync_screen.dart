import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/aa_api.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/bank_sync.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'bank_sync_copy.dart';
import 'link_sheet.dart';

/// Bank sync: pull bank transactions through an Account Aggregator, with the person's consent. Reached from
/// Settings > Sources and from Plan. States: loading, error, "update the server", the server has no provider yet
/// (calm, no buttons), no links yet (what is shared and read, then Link a bank), and the list of links.
class BankSyncScreen extends ConsumerStatefulWidget {
  const BankSyncScreen({super.key});

  @override
  ConsumerState<BankSyncScreen> createState() => _BankSyncScreenState();
}

class _BankSyncScreenState extends ConsumerState<BankSyncScreen> {
  Future<void> _link() async {
    Haptics.select();
    final id = await showLinkBankSheet(context);
    if (id != null && mounted) context.push('/settings/bank-sync/$id');
  }

  @override
  Widget build(BuildContext context) {
    final overview = ref.watch(bankSyncProvider);
    final canLink = overview.value?.configured == true;
    return DetailScaffold(
      showAlertsBell: false,
      title: 'Bank sync',
      actions: [
        if (canLink && overview.value!.consents.isNotEmpty)
          RoundIconButton(tooltip: 'Link a bank', icon: LucideIcons.plus, onPressed: _link),
      ],
      onRefresh: () => ref.read(bankSyncProvider.notifier).refresh(),
      children: [
        ...switch (overview) {
          AsyncData(:final value) when !value.configured => [const Entrance(child: NotSetUp())],
          AsyncData(:final value) when value.consents.isEmpty => [Entrance(child: _EmptyBankSync(onLink: _link))],
          AsyncData(:final value) => _list(value),
          AsyncError(:final error) => [_errorView(error)],
          _ => const [_BankSyncSkeleton()],
        },
        const SizedBox(height: AppSpace.l),
      ],
    );
  }

  List<Widget> _list(AaOverview o) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return [
      Entrance(child: Padding(padding: const EdgeInsets.only(bottom: AppSpace.m), child: _Summary(overview: o))),
      if (o.sandbox)
        Entrance(
          index: 1,
          child: const Padding(
            padding: EdgeInsets.only(bottom: AppSpace.m),
            child: InlineMessage(
              icon: LucideIcons.flaskConical,
              message: 'Your server uses a test provider. The banks and transactions are made up, for trying the flow.',
            ),
          ),
        ),
      for (final (i, consent) in o.consents.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.m),
          child: Entrance(index: i + 2, child: ConsentCard(consent: consent)),
        ),
      const SizedBox(height: AppSpace.xs),
      OutlinedButton.icon(onPressed: _link, icon: const Icon(LucideIcons.plus, size: 18), label: const Text('Link another bank')),
      Padding(
        padding: const EdgeInsets.fromLTRB(AppSpace.xs, AppSpace.m, AppSpace.xs, 0),
        child: Text(
          'Only rupee transactions are read. Your server checks for new ones every hour, so you do not need to open this screen.',
          style: t.bodySmall?.copyWith(color: c.ink3),
        ),
      ),
    ];
  }

  Widget _errorView(Object error) {
    if (isAaNotConfigured(error)) return const NotSetUp();
    if (isOldServer(error)) {
      return InlineMessage(
        warn: true,
        icon: Icons.system_update_alt_rounded,
        message: aaOldServerText,
        action: TextButton(onPressed: () => ref.invalidate(bankSyncProvider), child: const Text('Try again')),
      );
    }
    return ErrorState(message: aaErrorText(error, AaAction.load), onRetry: () => ref.invalidate(bankSyncProvider));
  }
}

/// The server has the framework but no Account Aggregator provider: said calmly, with nothing to press.
class NotSetUp extends StatelessWidget {
  const NotSetUp({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Slab(
      radius: AppRadii.xl,
      padding: const EdgeInsets.all(AppSpace.gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const BridgeMark(live: false),
          const SizedBox(height: AppSpace.m),
          Semantics(header: true, child: Text('Bank sync is not set up on your server yet', style: t.titleLarge)),
          const SizedBox(height: AppSpace.s),
          Text(
            'It needs a licensed Account Aggregator provider on the server before banks can be linked. '
            'Whoever runs your server can add one.',
            style: t.bodyMedium,
          ),
          const SizedBox(height: AppSpace.s),
          Text('Capturing bank messages keeps working as it is.', style: t.bodySmall?.copyWith(color: c.ink3)),
        ],
      ),
    );
  }
}

class _EmptyBankSync extends StatelessWidget {
  const _EmptyBankSync({required this.onLink});
  final VoidCallback onLink;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Slab(
          radius: AppRadii.xl,
          padding: const EdgeInsets.all(AppSpace.gutter),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const BridgeMark(live: false),
              const SizedBox(height: AppSpace.m),
              Semantics(header: true, child: Text('Link a bank', style: t.titleLarge)),
              const SizedBox(height: AppSpace.xs),
              Text(
                'Bring in transactions straight from your bank, next to the ones read from messages.',
                style: t.bodyMedium,
              ),
              const SizedBox(height: AppSpace.l),
              const Fact(
                icon: LucideIcons.share2,
                title: 'You choose what is shared',
                body: 'At your bank you pick the accounts. Nothing else is shared.',
              ),
              const Fact(
                icon: LucideIcons.eye,
                title: 'Read only, transactions only',
                body: 'It cannot move money, and it never sees your bank login.',
              ),
              const Fact(
                icon: LucideIcons.circleStop,
                title: 'You can stop any time',
                body: 'Revoking a link stops the reading. Transactions already imported stay.',
              ),
              const SizedBox(height: AppSpace.m),
              FilledButton(onPressed: onLink, child: const Text('Link a bank')),
            ],
          ),
        ),
      ],
    );
  }
}

/// One line of "what you should know": an icon, a short title and a sentence.
class Fact extends StatelessWidget {
  const Fact({super.key, required this.icon, required this.title, required this.body});
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.m),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(child: Icon(icon, size: 20, color: c.ink2)),
          const SizedBox(width: AppSpace.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.titleSmall),
                const SizedBox(height: 2),
                Text(body, style: t.bodySmall?.copyWith(color: c.ink2)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The one picture on the screen: a bank and this app, joined by a line that is drawn solid when a link is working
/// and dashed when there is none. It is decoration; the words beside it say the same.
class BridgeMark extends StatelessWidget {
  const BridgeMark({super.key, required this.live});
  final bool live;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ExcludeSemantics(
      child: Row(
        children: [
          const TileIcon(LucideIcons.landmark, size: AppSizes.tile, square: true, tint: RowColors.blue),
          Expanded(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: live ? 1 : 0),
              duration: Motion.of(context, Motion.slow),
              curve: Motion.settle,
              builder: (_, v, _) => SizedBox(
                height: 24,
                child: CustomPaint(painter: _BridgePainter(progress: v, solid: c.income, dashed: c.ink3)),
              ),
            ),
          ),
          const TileIcon(LucideIcons.wallet, size: AppSizes.tile, square: true, tint: RowColors.green),
        ],
      ),
    );
  }
}

class _BridgePainter extends CustomPainter {
  _BridgePainter({required this.progress, required this.solid, required this.dashed});
  final double progress;
  final Color solid;
  final Color dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    const pad = AppSpace.s;
    final left = pad, right = size.width - pad;
    final dash = Paint()
      ..color = dashed.withValues(alpha: lerpDouble(0.9, 0.0, progress)!)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var x = left; x < right - 4; x += 10) {
      canvas.drawLine(Offset(x, y), Offset(x + 4, y), dash);
    }
    if (progress > 0) {
      final line = Paint()
        ..color = solid
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(left, y), Offset(lerpDouble(left, right, progress)!, y), line);
    }
  }

  @override
  bool shouldRepaint(_BridgePainter old) => old.progress != progress || old.solid != solid || old.dashed != dashed;
}

/// Top of the list: how many links are working and how many accounts they feed.
class _Summary extends StatelessWidget {
  const _Summary({required this.overview});
  final AaOverview overview;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final active = overview.consents.where((x) => x.status == ConsentStatus.active).length;
    final feeds = overview.consents
        .where((x) => x.status == ConsentStatus.active)
        .fold<int>(0, (n, x) => n + x.linkedAccounts.where((a) => a.mapped).length);
    final headline = active == 0
        ? 'No bank is syncing right now'
        : active == 1
        ? '1 bank is syncing'
        : '$active banks are syncing';
    final sub = active == 0
        ? 'Open a link below to see what it needs.'
        : feeds == 0
        ? 'Pick which of your accounts each linked account feeds.'
        : 'Feeding $feeds ${feeds == 1 ? 'account' : 'accounts'} in this app.';
    return Slab(
      tint: active > 0 ? c.income : null,
      radius: AppRadii.xl,
      padding: const EdgeInsets.all(AppSpace.gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BridgeMark(live: active > 0 && feeds > 0),
          const SizedBox(height: AppSpace.m),
          Semantics(header: true, child: Text(headline, style: t.titleLarge)),
          const SizedBox(height: 2),
          Text(sub, style: t.bodyMedium?.copyWith(color: c.ink2)),
        ],
      ),
    );
  }
}

/// One link in the list. A tap opens it.
class ConsentCard extends StatelessWidget {
  const ConsentCard({super.key, required this.consent});
  final AaConsent consent;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final title = consentTitle(consent);
    return Slab(
      onTap: () => context.push('/settings/bank-sync/${consent.id}'),
      semanticLabel: '$title, ${statusLabel(consent.status)}, ${lastSyncText(consent)}',
      child: Row(
        children: [
          TileIcon(LucideIcons.landmark, size: AppSizes.tile, square: true, tint: consent.live ? RowColors.blue : null),
          const SizedBox(width: AppSpace.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.titleSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: AppSpace.xs),
                Wrap(
                  spacing: AppSpace.s,
                  runSpacing: AppSpace.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusPill(icon: statusIcon(consent.status), label: statusLabel(consent.status), tone: statusTone(consent.status)),
                    Text(lastSyncText(consent), style: t.bodySmall?.copyWith(color: c.ink2)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.s),
          Icon(LucideIcons.chevronRight, size: 18, color: c.ink3),
        ],
      ),
    );
  }
}

class _BankSyncSkeleton extends StatelessWidget {
  const _BankSyncSkeleton();

  @override
  Widget build(BuildContext context) => const Column(
    children: [
      Skeleton(height: 150, radius: AppRadii.xl),
      SizedBox(height: AppSpace.m),
      Skeleton(height: 84, radius: AppRadii.lg),
      SizedBox(height: AppSpace.m),
      Skeleton(height: 84, radius: AppRadii.lg),
    ],
  );
}

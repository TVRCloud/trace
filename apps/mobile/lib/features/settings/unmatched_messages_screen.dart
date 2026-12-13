import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/kept_messages.dart';
import '../../core/labels.dart';
import '../../core/mask_message.dart';
import '../../core/native/capture_native.dart';
import '../../core/providers.dart';
import '../../core/share_origin.dart';
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/premium.dart';
import '../../shared/widgets/messages.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/states.dart';
import '../../theme/tokens.dart';

/// Settings > Unmatched messages: bank messages no parser format matched, kept on this phone only (90 days, 200
/// at most) so the owner can see what they said and hand a masked copy over when the parser is improved.
class UnmatchedMessagesScreen extends ConsumerWidget {
  const UnmatchedMessagesScreen({super.key});

  /// The whole log as one text, masked (balances, long numbers, masked-account digits, one-time codes).
  static String exportText(List<KeptMessage> items) {
    final f = DateFormat('d MMM yyyy HH:mm');
    return items
        .map((m) {
          final when = f.format(DateTime.fromMillisecondsSinceEpoch(m.receivedAtMillis));
          return '[$when] ${channelShort(m.channel.name)} ${maskMessage(m.sender)}\n${maskMessage(m.text)}';
        })
        .join('\n\n');
  }

  Future<void> _share(BuildContext context, List<KeptMessage> items) async {
    Haptics.select();
    final origin = shareOrigin();
    await SharePlus.instance.share(
      ShareParams(
        subject: 'Trace unmatched messages (masked)',
        text: exportText(items),
        sharePositionOrigin: origin,
      ),
    );
  }

  Future<void> _clear(BuildContext context, WidgetRef ref) async {
    final ok = await confirmDestructive(
      context,
      title: 'Clear the log?',
      body: 'The messages are removed from this phone. Anything still waiting in Review loses its preview.',
      action: 'Clear',
    );
    if (!ok) return;
    await ref.read(captureNativeProvider).clearUnmatchedMessages();
    Haptics.success();
    ref.invalidate(unmatchedMessagesProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final log = ref.watch(unmatchedMessagesProvider);
    final items = log.value ?? const <KeptMessage>[];
    return DetailScaffold(
      title: 'Unmatched messages',
      // Awaited, so the pull spinner stays until the log is read again (a failure shows below, not here).
      onRefresh: () async {
        ref.invalidate(unmatchedMessagesProvider);
        await ref.read(unmatchedMessagesProvider.future).then<void>((_) {}, onError: (_) {});
      },
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.m),
          child: Text(
            'Bank messages Trace has no format for yet. They stay on this phone, are never uploaded, and go after 90 days. '
            'Share sends a copy with balances, account digits, reference numbers and codes hidden.',
            style: t.bodySmall,
          ),
        ),
        switch (log) {
          _ when log.hasValue && items.isEmpty => const EmptyState(
            icon: Icons.mark_email_read_outlined,
            title: 'Nothing unmatched',
            message: 'Every message Trace has read so far matched a format.',
          ),
          _ when log.hasValue => Column(
            children: [
              GroupedSection(header: '${items.length} ${items.length == 1 ? 'message' : 'messages'}', children: [for (final m in items) _Row(m)]),
              const SizedBox(height: AppSpace.m),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
                // Side by side; stacked full width at large text so neither label is cut.
                child: MediaQuery.textScalerOf(context).scale(1) > 1.3
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          FilledButton.icon(onPressed: () => _share(context, items), icon: const Icon(Icons.ios_share_rounded), label: const Text('Share masked copy')),
                          const SizedBox(height: AppSpace.s),
                          OutlinedButton(onPressed: () => _clear(context, ref), child: const Text('Clear')),
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(onPressed: () => _share(context, items), icon: const Icon(Icons.ios_share_rounded), label: const Text('Share masked copy')),
                          ),
                          const SizedBox(width: AppSpace.s),
                          OutlinedButton(onPressed: () => _clear(context, ref), child: const Text('Clear')),
                        ],
                      ),
              ),
            ],
          ),
          AsyncError() => Padding(
            padding: const EdgeInsets.all(AppSpace.gutter),
            child: InlineMessage(
              message: "Couldn't read the log on this phone.",
              icon: Icons.error_outline,
              warn: true,
              action: TextButton(
                onPressed: () => ref.invalidate(unmatchedMessagesProvider),
                child: const Text('Retry'),
              ),
            ),
          ),
          _ => const Padding(
            padding: EdgeInsets.all(AppSpace.xl),
            child: Center(child: CircularProgressIndicator(semanticsLabel: 'Loading unmatched messages')),
          ),
        },
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.m);
  final KeptMessage m;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final when = DateFormat('d MMM, HH:mm').format(DateTime.fromMillisecondsSinceEpoch(m.receivedAtMillis));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Wraps the time under the sender at large text instead of overflowing.
          Wrap(
            spacing: AppSpace.s,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(m.sender, style: t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(when, style: t.bodySmall),
            ],
          ),
          const SizedBox(height: AppSpace.xs),
          SelectableText(m.text, style: t.bodyMedium),
        ],
      ),
    );
  }
}

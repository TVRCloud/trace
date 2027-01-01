import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/dates.dart' show shortDay, zonedNowOf;
import '../../core/kept_messages.dart';
import '../../core/labels.dart';
import '../../core/mask_message.dart';
import '../../core/native/capture_native.dart';
import '../../core/providers.dart';
import '../../core/share_origin.dart';
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/premium.dart';
import '../../shared/skeleton.dart';
import '../../shared/widgets/messages.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/states.dart';
import '../../theme/tokens.dart';

/// Settings > Messages Trace couldn't read: bank messages no parser format matched, kept on this phone only (90 days, 200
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
        subject: "Messages Trace couldn't read (masked)",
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
      title: "Messages Trace couldn't read",
      // Awaited, so the pull spinner stays until the log is read again (a failure shows below, not here).
      onRefresh: () async {
        ref.invalidate(unmatchedMessagesProvider);
        await ref.read(unmatchedMessagesProvider.future).then<void>((_) {}, onError: (_) {});
      },
      children: [
        Padding(
          // The page already has its 16 side margin: no second one.
          padding: const EdgeInsets.only(bottom: AppSpace.m),
          child: Text(
            'Bank messages Trace has no format for yet. They stay on this phone, are never uploaded, and go after 90 days. '
            'Share sends a copy with balances, account digits, reference numbers and codes hidden.',
            style: t.bodySmall,
          ),
        ),
        switch (log) {
          _ when log.hasValue && items.isEmpty => const EmptyState(
            icon: LucideIcons.mailCheck,
            title: 'Nothing here',
            message: 'Trace could read every bank message so far.',
          ),
          _ when log.hasValue => Column(
            children: [
              GroupedSection(header: '${items.length} ${items.length == 1 ? 'message' : 'messages'}', children: [for (final m in items) _Row(m)]),
              const SizedBox(height: AppSpace.m),
              // Side by side; stacked full width at large text so neither label is cut.
              MediaQuery.textScalerOf(context).scale(1) > 1.3
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          FilledButton.icon(onPressed: () => _share(context, items), icon: const Icon(LucideIcons.share), label: const Text('Share masked copy')),
                          const SizedBox(height: AppSpace.s),
                          OutlinedButton(onPressed: () => _clear(context, ref), child: const Text('Clear')),
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(onPressed: () => _share(context, items), icon: const Icon(LucideIcons.share), label: const Text('Share masked copy')),
                          ),
                          const SizedBox(width: AppSpace.s),
                          OutlinedButton(onPressed: () => _clear(context, ref), child: const Text('Clear')),
                        ],
                      ),
            ],
          ),
          AsyncError() => Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.gutter),
            child: InlineMessage(
              message: "Couldn't read the log on this phone.",
              icon: LucideIcons.circleAlert,
              warn: true,
              action: TextButton(
                onPressed: () => ref.invalidate(unmatchedMessagesProvider),
                child: const Text('Retry'),
              ),
            ),
          ),
          // A header and a card of message rows (sender and time, then the text), like the loaded log.
          _ => const SkeletonRegion(label: "Loading messages Trace couldn't read", child: _LoadingRows()),
        },
        const SizedBox(key: Key('unmatchedEnd'), height: 0),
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
    final at = DateTime.fromMillisecondsSinceEpoch(m.receivedAtMillis);
    final when = '${shortDay(at, now: zonedNowOf(context))}, ${DateFormat('HH:mm').format(at)}';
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

/// The log's shape while it loads: a section header, then rows of a sender line and the message text, the text wrapped
/// to the lines a sample message takes at the row's width and the person's text size.
class _LoadingRows extends StatelessWidget {
  const _LoadingRows();

  static bool _senderWraps(BuildContext context, TextTheme t, double width) {
    double w(String text, TextStyle? style) {
      final p = TextPainter(
        text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
        textDirection: ui.TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final r = p.width;
      p.dispose();
      return r;
    }

    return w('AX-HDFCBK', t.titleSmall) + AppSpace.s + w('18 Nov, 16:36', t.bodySmall) > width;
  }

  static const _sample = 'Dear customer, Rs.1,250.00 was debited from your account on 12-12-26 at a merchant. Ref 12345678. Not you? Call the bank now.';

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.l, AppSpace.gutter, AppSpace.s),
          child: SkeletonText(style: GroupedSection.headerStyle(context), widths: const [0.3]),
        ),
        Card(
          child: LayoutBuilder(
            builder: (context, box) {
              final p = TextPainter(
                text: TextSpan(text: _sample, style: DefaultTextStyle.of(context).style.merge(t.bodyMedium)),
                textDirection: ui.TextDirection.ltr,
                textScaler: MediaQuery.textScalerOf(context),
              )..layout(maxWidth: box.maxWidth - AppSpace.gutter * 2);
              final lines = p.computeLineMetrics().length;
              p.dispose();
              return Column(
                children: [
                  for (var i = 0; i < 3; i++) ...[
                    if (i > 0) Divider(indent: ListRow.textInsetOf(context)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.m),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // The sender and the time share a line, and wrap under each other when they do not fit.
                          SkeletonText(style: t.titleSmall, widths: const [0.5]),
                          if (_senderWraps(context, t, box.maxWidth - AppSpace.gutter * 2))
                            SkeletonText(style: t.bodySmall, widths: const [0.4]),
                          const SizedBox(height: AppSpace.xs),
                          SkeletonText(style: t.bodyMedium, widths: [for (var j = 0; j < lines; j++) j == lines - 1 ? 0.6 : 1]),
                        ],
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
        // The Share and Clear buttons under the log (side by side, stacked at large text, where the Share label wraps).
        const SizedBox(height: AppSpace.m),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
          child: LayoutBuilder(
            builder: (context, box) {
              final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
              final style = t.labelLarge;
              final p = TextPainter(
                text: TextSpan(text: 'Share masked copy', style: DefaultTextStyle.of(context).style.merge(style)),
                textDirection: ui.TextDirection.ltr,
                textScaler: MediaQuery.textScalerOf(context),
              )..layout(maxWidth: box.maxWidth - 32 - 18 - 8);
              final share = p.height < AppSizes.button ? AppSizes.button : p.height;
              p.dispose();
              return large
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SkeletonBox(height: share, radius: AppRadii.pill),
                        const SizedBox(height: AppSpace.s),
                        const SkeletonBox(height: AppSizes.button, radius: AppRadii.pill),
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(child: SkeletonBox(height: share, radius: AppRadii.pill)),
                        const SizedBox(width: AppSpace.s),
                        const SkeletonBox(width: 88, height: AppSizes.button, radius: AppRadii.pill),
                      ],
                    );
            },
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/kept_messages.dart';
import '../../shared/widgets/rows.dart';
import '../../theme/tokens.dart';

/// The bank message behind a Review item, so the person can see what it said before filing it. It is read from this
/// phone: the server never gets the text.
class MessagePreview extends ConsumerWidget {
  const MessagePreview({super.key, required this.captureId});
  final String captureId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final text = ref.watch(messageTextProvider(captureId));
    return GroupedSection(
      header: 'The message',
      footer: 'Kept on this phone only, never uploaded. It is removed when you finish with this item.',
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.m),
          child: switch (text) {
            AsyncData(:final value) when value != null => SelectableText(value, style: t.bodyMedium),
            AsyncData() => Text(
              'The message is not on this phone any more. It is kept for 30 days, and only on the phone that received it.',
              style: t.bodySmall,
            ),
            AsyncError() => Text("Couldn't read the message.", style: t.bodySmall),
            _ => const SizedBox(height: AppSpace.l),
          },
        ),
      ],
    );
  }
}

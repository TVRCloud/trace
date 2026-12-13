import 'package:flutter/material.dart';

import 'widgets/messages.dart';

/// "Restore unsaved entry?" at the top of a sheet that finds a draft an app kill left (ticket 56).
class RestoreDraftNotice extends StatelessWidget {
  const RestoreDraftNotice({super.key, required this.onRestore, required this.onDiscard});
  final VoidCallback onRestore;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) => InlineMessage(
    key: const Key('restoreDraft'),
    message: 'Restore unsaved entry?',
    icon: Icons.restore,
    action: Wrap(
      children: [
        TextButton(onPressed: onRestore, child: const Text('Restore')),
        TextButton(onPressed: onDiscard, child: const Text('Discard')),
      ],
    ),
  );
}

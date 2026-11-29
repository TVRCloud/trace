import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'haptics.dart';

/// Destructive confirmation with an explicit Cancel. Used only where data
/// changes in a way people may not expect (voiding, discarding,
/// disconnecting). The warning haptic fires on the confirming tap, so it is
/// caused by the action, not by the dialog appearing.
Future<bool> confirmDestructive(BuildContext context, {required String title, required String body, required String action}) async {
  final result = await showAdaptiveDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog.adaptive(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: ctx.colors.expense),
          onPressed: () {
            Haptics.warn();
            Navigator.of(ctx).pop(true);
          },
          child: Text(action, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    ),
  );
  return result ?? false;
}

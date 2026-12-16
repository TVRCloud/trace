import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers.dart';
import 'dialogs.dart';
import 'haptics.dart';

enum _UnsentChoice { sendNow, discard, cancel }

/// Asks before something removes captures that were not sent yet
/// (Disconnect, or a key for a different server). With nothing waiting it is
/// the plain destructive confirm (or nothing at all with [onlyIfWaiting]). With captures waiting the person chooses:
/// send them now, or discard them. Returns true when it is safe to go on.
Future<bool> resolveUnsent(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  required String body,
  required String action,
  bool onlyIfWaiting = false,
}) async {
  final native = ref.read(captureNativeProvider);
  var waiting = 0;
  try {
    waiting = (await native.captureStatus()).pendingCount;
  } catch (_) {
    // Can't count: fall back to the plain confirm below.
  }
  if (!context.mounted) return false;
  if (waiting == 0 && onlyIfWaiting) return true;
  if (waiting == 0) return confirmDestructive(context, title: title, body: body, action: action);

  final messenger = ScaffoldMessenger.of(context);
  while (waiting > 0) {
    final choice = await showAppDialog<_UnsentChoice>(
      context: context,
      builder: (ctx) => AppAlertDialog(
        title: Text(waiting == 1 ? '1 capture not sent yet' : '$waiting captures not sent yet'),
        content: Text('$body\n\nSend ${waiting == 1 ? 'it' : 'them'} first, or discard ${waiting == 1 ? 'it' : 'them'}.'),
        actions: [
          TextButton(
            style: dialogActionStyle(ctx, DialogAction.quiet),
            onPressed: () => Navigator.of(ctx).pop(_UnsentChoice.cancel),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: dialogActionStyle(ctx, DialogAction.destructive),
            onPressed: () {
              Haptics.warn();
              Navigator.of(ctx).pop(_UnsentChoice.discard);
            },
            child: const Text('Discard'),
          ),
          TextButton(
            style: dialogActionStyle(ctx, DialogAction.primary),
            onPressed: () => Navigator.of(ctx).pop(_UnsentChoice.sendNow),
            child: const Text('Send now'),
          ),
        ],
      ),
    );
    switch (choice ?? _UnsentChoice.cancel) {
      case _UnsentChoice.cancel:
        return false;
      case _UnsentChoice.discard:
        return true;
      case _UnsentChoice.sendNow:
        try {
          await native.syncNow();
          waiting = (await native.captureStatus()).pendingCount;
        } catch (_) {
          // Keep the count: the loop offers send or discard again.
        }
        if (waiting > 0) {
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(content: Text("$waiting still couldn't be sent. Check your connection, or discard them.")),
            );
        }
        if (!context.mounted) return false;
    }
  }
  // Everything went out: still confirm the action itself.
  Haptics.success();
  if (onlyIfWaiting) return true;
  if (!context.mounted) return false;
  return confirmDestructive(context, title: title, body: body, action: action);
}

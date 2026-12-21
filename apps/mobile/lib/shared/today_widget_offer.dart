import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/prefs.dart';
import '../core/widget_sync.dart';

/// Shows [message] as a snackbar. The first time this runs on a phone that can pin widgets, the snackbar also
/// carries a quiet "Add" action for the Today widget; that offer is made once, ever (it is remembered even when
/// ignored), and never as a dialog. Call it right after a plan or a daily amount was saved.
Future<void> showSavedWithWidgetOffer(
  ScaffoldMessengerState messenger,
  ProviderContainer container,
  String message,
) async {
  var offer = false;
  try {
    if (!container.read(todayWidgetOfferedProvider) &&
        await container.read(widgetNativeProvider).canPinToday()) {
      container.read(todayWidgetOfferedProvider.notifier).set(true);
      offer = true;
    }
  } catch (_) {
    offer = false;
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          offer
              ? '$message. Add the Today widget to your home screen.'
              : message,
        ),
        duration: offer
            ? const Duration(seconds: 8)
            : const Duration(milliseconds: 4000),
        action: offer
            ? SnackBarAction(
                label: 'Add',
                onPressed: () =>
                    container.read(widgetNativeProvider).requestPinToday(),
              )
            : null,
      ),
    );
}

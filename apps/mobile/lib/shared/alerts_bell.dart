import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/notifications.dart';
import 'haptics.dart';
import 'motion.dart';
import 'widgets.dart';

/// The route the bell opens (the Alerts inbox, pushed on the root navigator).
const alertsRoute = '/plan/notifications';

/// The Alerts bell for a top bar: a round glass button with a badge dot while any alert is unread, opening the
/// Alerts inbox. The scaffolds put it at the right end of the bar on every screen by default; a screen that must
/// not have one (Profile and its pages, Alerts itself) passes `showAlertsBell: false` to its scaffold.
///
/// The count comes from [unreadNotificationsProvider], which the app keeps fresh from the `notifications`
/// realtime event and on resume. While it is unknown (not loaded yet, an older server without the route, offline)
/// the bell shows no badge and says plain "Alerts": the inbox itself explains what is wrong.
class AlertsBell extends ConsumerWidget {
  const AlertsBell({super.key});

  /// What TalkBack says and the long-press tooltip shows.
  static String label(int unread) => unread > 0 ? 'Alerts, $unread unread' : 'Alerts';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadNotificationsProvider);
    return Pop(
      value: unread,
      child: RoundIconButton(
        tooltip: label(unread),
        icon: unread > 0 ? LucideIcons.bellRing : LucideIcons.bell,
        badge: unread > 0,
        onPressed: () {
          Haptics.select();
          context.push(alertsRoute);
        },
      ),
    );
  }
}

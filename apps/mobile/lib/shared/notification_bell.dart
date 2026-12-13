import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/notifications.dart';
import '../theme/tokens.dart';
import 'haptics.dart';
import 'motion.dart';
import 'widgets/rows.dart';

/// The bell in the trailing [TopBarCapsule] of every tab root (ADR 0038, D3). Opens the inbox at `/notifications`.
/// An ember dot says something is unread; it follows [hasUnreadProvider], which Home's overview feeds, so a tab switch
/// asks the server nothing. 48 target; TalkBack says "Notifications" or "Notifications, unread".
class NotificationBell extends ConsumerWidget {
  const NotificationBell({super.key});

  static const hit = 48.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(hasUnreadProvider);
    final c = context.colors;
    return Semantics(
      button: true,
      label: unread ? 'Notifications, unread' : 'Notifications',
      excludeSemantics: true,
      child: Tooltip(
        message: 'Notifications',
        child: Pressable(
          scale: 0.9,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              Haptics.select();
              context.push('/notifications');
            },
            child: SizedBox(
              width: hit,
              height: hit,
              child: Center(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(LucideIcons.bell, size: RoundIconButton.iconSizeOf(context), color: c.ink),
                    if (unread)
                      Positioned(
                        top: -2,
                        right: -2,
                        child: DecoratedBox(
                          key: const Key('unreadDot'),
                          decoration: BoxDecoration(
                            color: c.hero,
                            shape: BoxShape.circle,
                            border: Border.all(color: c.card, width: 1.5),
                          ),
                          child: const SizedBox.square(dimension: 10),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

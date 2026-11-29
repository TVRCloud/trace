import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/notifications_api.dart';
import '../../theme/tokens.dart';

/// Icon and colour for each kind of alert. The colour is a graphic accent
/// (the tile and the glow); the title and body carry the meaning.
({IconData icon, Color color}) styleOf(NotificationKind kind) => switch (kind) {
  NotificationKind.budget => (
    icon: LucideIcons.chartPie,
    color: RowColors.amber,
  ),
  NotificationKind.goal => (icon: LucideIcons.target, color: RowColors.yellow),
  NotificationKind.loan => (
    icon: LucideIcons.handCoins,
    color: RowColors.purple,
  ),
  NotificationKind.creditDue => (
    icon: LucideIcons.creditCard,
    color: RowColors.indigo,
  ),
  NotificationKind.creditOverdue => (
    icon: LucideIcons.triangleAlert,
    color: RowColors.red,
  ),
  NotificationKind.emi => (
    icon: LucideIcons.calendarClock,
    color: RowColors.teal,
  ),
  NotificationKind.transaction => (
    icon: LucideIcons.receipt,
    color: RowColors.green,
  ),
  NotificationKind.weekly => (
    icon: LucideIcons.calendarRange,
    color: RowColors.blue,
  ),
  NotificationKind.anomaly => (icon: LucideIcons.shieldAlert, color: RowColors.amber),
  NotificationKind.system => (
    icon: LucideIcons.megaphone,
    color: RowColors.graphite,
  ),
  NotificationKind.other => (icon: LucideIcons.bell, color: RowColors.graphite),
};

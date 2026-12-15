import 'package:flutter/material.dart';

/// The app's four destinations, defined once (ADR 0037). The branch order in `lib/router.dart` matches this list.
typedef DockTab = ({String label, IconData icon, IconData selected});

const dockTabs = <DockTab>[
  (label: 'Home', icon: Icons.home_outlined, selected: Icons.home_rounded),
  (label: 'Transactions', icon: Icons.swap_vert_rounded, selected: Icons.swap_vert_rounded),
  (label: 'Plan', icon: Icons.pie_chart_outline_rounded, selected: Icons.pie_chart_rounded),
  (label: 'Accounts', icon: Icons.account_balance_wallet_outlined, selected: Icons.account_balance_wallet_rounded),
];

/// The tab that carries the Review count.
const dockBadgedTab = 'Transactions';

/// "99+" past two digits.
String badgeText(int count) => count > 99 ? '99+' : '$count';

/// The Review count text for [label]'s tab, or null when that tab carries no badge (not the badged tab, or nothing waits).
String? tabBadgeText(String label, int reviewCount) =>
    label == dockBadgedTab && reviewCount > 0 ? badgeText(reviewCount) : null;

/// The words a screen reader hears for a tab: the name, plus how many payments wait in Review on the badged tab.
String tabSemantics(String label, int reviewCount) =>
    label == dockBadgedTab && reviewCount > 0 ? '$label, $reviewCount to review' : label;

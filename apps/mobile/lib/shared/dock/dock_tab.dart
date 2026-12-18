import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_600.dart';

/// The app's four destinations, defined once (ADR 0037). The branch order in `lib/router.dart` matches this list.
///
/// [selected] is the same glyph in the heavier 600 stroke (`LucideIcons600`), so the chosen tab differs by weight as well
/// as by colour and the gliding pill (Lucide has no filled glyphs).
typedef DockTab = ({String label, IconData icon, IconData selected});

const dockTabs = <DockTab>[
  (label: 'Home', icon: LucideIcons.house, selected: LucideIcons600.house),
  (label: 'Transactions', icon: LucideIcons.arrowUpDown, selected: LucideIcons600.arrowUpDown),
  (label: 'Plan', icon: LucideIcons.chartPie, selected: LucideIcons600.chartPie),
  (label: 'Accounts', icon: LucideIcons.wallet, selected: LucideIcons600.wallet),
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

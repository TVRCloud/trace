import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/anomalies_api.dart';
import '../../core/category_style.dart';
import '../../core/money.dart';
import '../../theme/tokens.dart';

/// "5x", "2.5x": whole numbers from 10 up, one decimal below, no trailing ".0".
String ratioText(double r) {
  if (r >= 10) return '${r.round()}x';
  final one = (r * 10).round() / 10;
  return one == one.roundToDouble() ? '${one.round()}x' : '${one}x';
}

/// An amount as shown (or spoken) on this screen: dots when balances are hidden.
String anomalyAmount(int minor, bool hidden) =>
    hidden ? '••••' : formatPaise(minor);
String anomalyAmountSpoken(int minor, bool hidden) =>
    hidden ? 'amount hidden' : spokenPaise(minor);

/// The one-line headline in plain words, for example "Dining spend ₹4,200 is 5x your usual ₹800".
String anomalyTitle(Anomaly a, {required bool hidden}) {
  final cat = categoryLabel(a.category);
  switch (a.kind) {
    case AnomalyKind.largeSpend:
      final r = a.ratio;
      final usual = a.typical;
      if (r == null || usual == null) {
        return '$cat spend ${anomalyAmount(a.amount, hidden)} is higher than usual';
      }
      return '$cat spend ${anomalyAmount(a.amount, hidden)} is ${ratioText(r)} your usual ${anomalyAmount(usual, hidden)}';
    case AnomalyKind.duplicateCharge:
      return 'Possible double charge';
    case AnomalyKind.categoryJump:
      final r = a.ratio;
      return r == null
          ? '$cat is higher than usual this month'
          : '$cat is ${ratioText(r)} usual this month';
    case AnomalyKind.other:
      return 'Unusual spending in $cat';
  }
}

/// The second line: what was compared, in words.
String anomalyDetail(Anomaly a, {required bool hidden}) {
  final amt = anomalyAmount(a.amount, hidden);
  switch (a.kind) {
    case AnomalyKind.largeSpend:
      return 'One ${categoryLabel(a.category).toLowerCase()} payment, much bigger than your recent ones.';
    case AnomalyKind.duplicateCharge:
      final w = a.windowMinutes;
      return '$amt on ${categoryLabel(a.category).toLowerCase()} was charged twice${w == null ? '' : ' within $w minutes'}.';
    case AnomalyKind.categoryJump:
      final base = a.baseline;
      return base == null
          ? '$amt so far this month.'
          : '$amt so far this month, against about ${anomalyAmount(base, hidden)} by this point in a usual month.';
    case AnomalyKind.other:
      return '$amt.';
  }
}

({IconData icon, Color color}) anomalyStyle(AnomalyKind kind) => switch (kind) {
  AnomalyKind.largeSpend => (
    icon: LucideIcons.trendingUp,
    color: RowColors.amber,
  ),
  AnomalyKind.duplicateCharge => (icon: LucideIcons.copy, color: RowColors.red),
  AnomalyKind.categoryJump => (
    icon: LucideIcons.chartNoAxesColumnIncreasing,
    color: RowColors.purple,
  ),
  AnomalyKind.other => (
    icon: LucideIcons.triangleAlert,
    color: RowColors.graphite,
  ),
};

/// What the answer was, in the person's words.
String statusLabel(AnomalyStatus s) => switch (s) {
  AnomalyStatus.open => 'To check',
  AnomalyStatus.confirmedMine => 'You said this was you',
  AnomalyStatus.reported => 'Reported',
  AnomalyStatus.dismissed => 'Dismissed',
};

String answerToast(AnomalyAnswer a) => switch (a) {
  AnomalyAnswer.thisWasMe => 'Marked as yours',
  AnomalyAnswer.report => 'Reported',
  AnomalyAnswer.dismiss => 'Dismissed',
};

String answerLabel(AnomalyAnswer a) => switch (a) {
  AnomalyAnswer.thisWasMe => 'This was me',
  AnomalyAnswer.report => 'Report',
  AnomalyAnswer.dismiss => 'Dismiss',
};

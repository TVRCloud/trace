/// How much of a limit is used, as people read it. Integers only, so a figure never lands on the wrong side of a
/// boundary through floating point.
///
/// - Nothing used: 0.
/// - Under the limit: rounded down, so 99.6% reads 99% (not "100%" while there is still room).
/// - Over the limit: rounded up, so 100.2% reads 101% (never "100%" when it is over).
/// - Exactly the limit: 100.
///
/// A ring or bar clamps its own fill to 0..1; the label never does (112% over the limit reads 112%).
int usedPercent(int part, int whole) {
  if (whole <= 0 || part <= 0) return 0;
  final scaled = part * 100;
  return part > whole ? (scaled + whole - 1) ~/ whole : scaled ~/ whole;
}

/// [usedPercent] as a label: "<1%" when something is used but under one percent, else "37%".
String usedPercentLabel(int part, int whole) {
  if (whole > 0 && part > 0 && part * 100 < whole) return '<1%';
  return '${usedPercent(part, whole)}%';
}

/// [usedPercentLabel] for TalkBack: "less than 1 percent", "37 percent".
String usedPercentSpoken(int part, int whole) {
  if (whole > 0 && part > 0 && part * 100 < whole) return 'less than 1 percent';
  return '${usedPercent(part, whole)} percent';
}

/// The fill of a ring or bar for [part] of [whole]: 0 to 1, full once over.
double usedFill(int part, int whole) => whole <= 0 || part <= 0 ? 0 : (part / whole).clamp(0.0, 1.0);

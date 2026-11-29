import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/holdings_api.dart';
import '../../core/money.dart';
import '../../shared/widgets.dart' show PillTone;

/// The icon a kind of holding wears.
IconData holdingIcon(HoldingKind k) => switch (k) {
  HoldingKind.stock => LucideIcons.chartCandlestick,
  HoldingKind.mutualFund => LucideIcons.chartPie,
  HoldingKind.gold => LucideIcons.gem,
  HoldingKind.fixedDeposit => LucideIcons.landmark,
  HoldingKind.ppf => LucideIcons.piggyBank,
  HoldingKind.other => LucideIcons.briefcaseBusiness,
};

/// An amount: whole currency units when there are no minor units ("₹24,000"), else exact ("₹16,666.67"). The
/// decimals only show when they carry something.
String holdingMoney(int minor) => minor % 100 == 0 ? formatRupees(minor) : formatPaise(minor);

/// [holdingMoney], or dots while balances are hidden.
String shownMoney(int minor, bool hidden) => hidden ? '••••' : holdingMoney(minor);

/// How a gain reads: direction as an icon and a word as well as a colour, so it never rests on colour alone.
enum GainDirection { up, down, flat }

GainDirection gainDirection(int gain) => gain > 0
    ? GainDirection.up
    : gain < 0
    ? GainDirection.down
    : GainDirection.flat;

IconData gainIcon(GainDirection d) => switch (d) {
  GainDirection.up => LucideIcons.trendingUp,
  GainDirection.down => LucideIcons.trendingDown,
  GainDirection.flat => LucideIcons.minus,
};

PillTone gainTone(GainDirection d) => switch (d) {
  GainDirection.up => PillTone.good,
  GainDirection.down => PillTone.bad,
  GainDirection.flat => PillTone.neutral,
};

/// "12.4%" for a percent the server rounded to one decimal; whole numbers drop the ".0".
String percentLabel(double p) {
  final a = p.abs();
  return '${a == a.roundToDouble() ? a.toStringAsFixed(0) : a.toStringAsFixed(1)}%';
}

/// "+₹1,200 (12.4%)", "−₹300 (2.5%)", "No gain or loss". The percent is left out when nothing is invested.
String gainLine(int gain, double? percent, {bool hidden = false}) {
  final d = gainDirection(gain);
  if (d == GainDirection.flat) return 'No gain or loss';
  final sign = d == GainDirection.up ? '+' : '−';
  final amount = hidden ? '••••' : holdingMoney(gain.abs());
  return '$sign$amount${percent == null ? '' : ' (${percentLabel(percent)})'}';
}

/// The same for TalkBack: "Up 1,200 rupees, 12.4 percent".
String gainSpoken(int gain, double? percent, {bool hidden = false}) {
  final d = gainDirection(gain);
  if (d == GainDirection.flat) return 'no gain or loss';
  final word = d == GainDirection.up ? 'up' : 'down';
  final pct = percent == null
      ? ''
      : ', ${percent.abs().toStringAsFixed(percent.abs() == percent.abs().roundToDouble() ? 0 : 1)} percent';
  return hidden ? '$word, amount hidden$pct' : '$word ${spokenPaise(gain.abs())}$pct';
}

final _day = DateFormat('d MMM');
final _dayYear = DateFormat('d MMM yyyy');

/// "5 Nov", with the year when it is not this year.
String holdingDate(DateTime d, {DateTime? now}) {
  final n = now ?? DateTime.now();
  return d.year == n.year ? _day.format(d) : _dayYear.format(d);
}

/// "1st", "2nd", "3rd", "11th", "22nd".
String ordinal(int n) {
  final t = n % 100;
  if (t >= 11 && t <= 13) return '${n}th';
  return switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  };
}

/// "Matures in 214 days", "Matures tomorrow", "Matures today", "Matured on 12 Mar 2026".
String maturityLine(HoldingFd fd, {DateTime? now}) {
  if (fd.matured) return 'Matured on ${_dayYear.format(fd.maturityDay)}';
  final d = fd.daysToMaturity;
  if (d <= 0) return 'Matures today';
  if (d == 1) return 'Matures tomorrow';
  return 'Matures in $d days';
}

/// The rate as people say it: 7.1% or 7.25%.
String rateLabel(int bps) {
  final p = bps / 100;
  final s = p.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  return '$s%';
}

/// "SIP ₹5,000 on the 5th, next 5 Nov" or "SIP ₹5,000 on the 5th, paused".
String sipLine(HoldingSip sip, {bool hidden = false, DateTime? now}) {
  final base = 'SIP ${shownMoney(sip.amount, hidden)} on the ${ordinal(sip.dayOfMonth)}';
  if (!sip.active) return '$base, paused';
  final next = sip.nextDue;
  return next == null ? base : '$base, next ${holdingDate(next, now: now)}';
}

/// What sits under a holding's name: the units, or the rate for a deposit. Units reveal wealth, so they are dots
/// while balances are [hidden].
String holdingSubtitle(Holding h, {bool hidden = false}) {
  final fd = h.fd;
  if (fd != null) return 'Fixed deposit at ${rateLabel(fd.rateBps)}';
  if (hidden && h.units != null) return '${h.kind.label} · •••• units';
  final u = h.units == null ? null : trimUnits(h.units!);
  return u == null ? h.kind.label : '${h.kind.label} · $u ${u == '1' ? 'unit' : 'units'}';
}

/// "12.500000" to "12.5": the trailing zeros of a decimal string go.
String trimUnits(String units) {
  if (!units.contains('.')) return units;
  return units.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
}

/// The most units the server keeps: 1,000,000,000.
const maxUnitsText = '1000000000';

/// A count of units that is a real, positive decimal with at most six places and at most 1,000,000,000.
bool validUnits(String s) {
  final t = s.trim();
  final m = RegExp(r'^(\d{1,12})(?:\.(\d{1,6}))?$').firstMatch(t);
  if (m == null) return false;
  final micro = BigInt.parse('${m.group(1)}${(m.group(2) ?? '').padRight(6, '0')}');
  return micro > BigInt.zero && micro <= BigInt.parse('${maxUnitsText}000000');
}

/// A price per unit: a positive decimal with at most four places.
bool validPrice(String s) {
  final m = RegExp(r'^\d{1,9}(\.\d{1,4})?$').firstMatch(s.trim());
  return m != null && s.trim().replaceAll(RegExp(r'[0.]'), '').isNotEmpty;
}

/// About what [units] at [price] come to in minor units, for the hint while typing. Worked in whole numbers: the
/// units have up to six decimals and the price four, so the product is scaled by 1e10 and then rounded to two
/// decimals of the currency. The server's own figure is what is saved and shown.
int? previewTotal(String units, String price) {
  if (!validUnits(units) || !validPrice(price)) return null;
  BigInt scaled(String s, int places) {
    final parts = s.trim().split('.');
    final frac = (parts.length > 1 ? parts[1] : '').padRight(places, '0');
    return BigInt.parse('${parts[0]}$frac');
  }

  final product = scaled(units, 6) * scaled(price, 4); // 1e10 per unit of currency
  final minor = (product * BigInt.from(100) + BigInt.from(5000000000)) ~/ BigInt.from(10000000000);
  return minor > BigInt.from(maxHoldingMinor) ? null : minor.toInt();
}

/// Whole days from [from] to [to], as calendar days (no time zone or daylight saving drift).
int daysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// The most days a deposit can run: 50 years.
const maxDepositDays = 365 * 50;

/// Interest on [principal] for [days] days at [bps] a year: principal times rate times days over 365, rounded half
/// up, as the server counts it. Worked in whole numbers.
BigInt simpleInterestMinor(int principal, int bps, int days) {
  if (days <= 0 || bps <= 0 || principal <= 0) return BigInt.zero;
  final num = BigInt.from(principal) * BigInt.from(bps) * BigInt.from(days);
  final den = BigInt.from(10000) * BigInt.from(365);
  return (num * BigInt.two + den) ~/ (den * BigInt.two);
}

/// Why a deposit's terms cannot be saved, in plain words, or null when they can: a maturity that is not after the
/// start, a term over 50 years, or a value at maturity (principal plus interest) over what an amount can hold. The
/// same three the server refuses, so the person is told before Save, not after.
String? depositProblem({
  required int principal,
  required int rateBps,
  required DateTime start,
  required DateTime maturity,
}) {
  final days = daysBetween(start, maturity);
  if (days <= 0) return 'The maturity date has to be after the start date.';
  if (days > maxDepositDays) return 'A deposit can run for at most 50 years. Pick an earlier maturity date.';
  final atMaturity = BigInt.from(principal) + simpleInterestMinor(principal, rateBps, days);
  if (atMaturity > BigInt.from(maxHoldingMinor)) {
    return 'This deposit would be worth more than can be kept at maturity. Lower the principal, the rate or the term.';
  }
  return null;
}

/// What the server's own deposit messages (`details.fieldErrors.fd` of a 400) say, in the app's words. Null for a
/// message the app does not know.
String? _depositReason(String m) {
  final t = m.toLowerCase();
  if (t.contains('after the start')) return 'The maturity date has to be after the start date.';
  if (t.contains('50 years')) return 'A deposit can run for at most 50 years. Pick an earlier maturity date.';
  if (t.contains('worth more than can be kept')) {
    return 'This deposit would be worth more than can be kept at maturity. Lower the principal, the rate or the term.';
  }
  return null;
}

/// The messages the server listed for [field] in a validation answer (`details.fieldErrors`, a flattened schema
/// error), or none.
List<String> _fieldErrors(ApiException e, String field) {
  final fe = e.details?['fieldErrors'];
  final list = fe is Map ? fe[field] : null;
  return [
    if (list is List)
      for (final m in list)
        if (m is String) m,
  ];
}

/// True when the server has answered a write with a refusal (a 4xx): its idempotency key is spent, so the next try
/// is a new action with a new key. False for no answer at all (no connection, a timeout), where a retry must carry
/// the same key so the server applies the save once, for a server error (5xx, a gateway that dropped the answer: the
/// save may have been applied), and for "still being applied", which is the first call
/// answering the retry.
bool keyIsSpent(Object e) =>
    e is ApiException && e.status != null && e.status! < 500 && e.code != 'IDEMPOTENCY_CONFLICT';

const _twoDecimals = "Your base currency doesn't use two decimals, so investments can't be tracked in it yet.";

/// Plain words for what a write or a load can answer, never the server's own text. An older server (404 with no
/// such code) says to update. The base currency refusal comes as the top-level code
/// `BASE_CURRENCY_ONLY_TWO_DECIMALS` with `details.errorCode` `UNSUPPORTED_BASE_CURRENCY`: either says it. A
/// deposit the server refuses (a 400 with its reasons in `details.fieldErrors.fd`) is explained reason by reason.
String holdingErrorText(Object e, {String fallback = "Couldn't save. Try again."}) {
  if (e is! ApiException) return fallback;
  if (isOldServer(e)) {
    return "This server can't track investments from the app yet. Update the server.";
  }
  if (e.code == 'BASE_CURRENCY_ONLY_TWO_DECIMALS') return _twoDecimals;
  final reasons = [
    for (final m in _fieldErrors(e, 'fd'))
      if (_depositReason(m) != null) _depositReason(m)!,
  ];
  if (reasons.isNotEmpty) return reasons.join(' ');
  return switch (e.errorCode) {
    'BASE_CURRENCY_ONLY_TWO_DECIMALS' || 'UNSUPPORTED_BASE_CURRENCY' => _twoDecimals,
    'HOLDING_LIMIT' => "You've reached the limit of 500 investments. Archive one to add another.",
    'HOLDING_NOT_FOUND' => 'This investment no longer exists. Pull down to refresh.',
    'NOT_ALLOWED' => "That can't be changed for this kind of investment.",
    'UNITS_REQUIRED' => 'Add the number of units first to set a price per unit.',
    'VALUE_NOT_SETTABLE' => "A fixed deposit's value follows its rate and dates. It can't be set by hand.",
    _ => e.plainMessage,
  };
}

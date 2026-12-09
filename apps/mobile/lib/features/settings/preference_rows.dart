import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_error.dart';
import '../../core/api/settings_api.dart';
import '../../core/currencies.dart';
import '../../core/home.dart';
import '../../core/weekly_review.dart';
import '../../core/money.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'spend_limit_sheet.dart';

/// Week start choices Trace offers (0 Sunday ... 6 Saturday).
const weekStarts = <({int value, String label})>[
  (value: 1, label: 'Monday'),
  (value: 0, label: 'Sunday'),
  (value: 6, label: 'Saturday'),
];

/// Time zones offered in the picker (the saved one is always added). Trace takes any IANA name; a phone has no
/// list of them, so this is the common set.
const commonTimeZones = <String>[
  'Asia/Kolkata', 'Asia/Dubai', 'Asia/Singapore', 'Asia/Hong_Kong', 'Asia/Tokyo', 'Asia/Karachi', 'Asia/Dhaka',
  'Asia/Colombo', 'Asia/Kathmandu', 'Asia/Bangkok', 'Asia/Jakarta', 'Asia/Manila', 'Asia/Seoul', 'Asia/Riyadh',
  'Europe/London', 'Europe/Dublin', 'Europe/Paris', 'Europe/Berlin', 'Europe/Madrid', 'Europe/Rome',
  'Europe/Amsterdam', 'Europe/Moscow', 'Africa/Cairo', 'Africa/Johannesburg', 'Africa/Lagos',
  'America/New_York', 'America/Chicago', 'America/Denver', 'America/Los_Angeles', 'America/Toronto',
  'America/Sao_Paulo', 'America/Mexico_City', 'Australia/Sydney', 'Australia/Perth', 'Pacific/Auckland', 'UTC', //
];

/// "Asia/Kolkata" becomes "Kolkata (Asia)".
String timeZoneLabel(String zone) {
  final parts = zone.split('/');
  final city = parts.last.replaceAll('_', ' ');
  return parts.length > 1 ? '$city (${parts.first})' : city;
}

/// The preference rows backed by Trace settings: currency, time zone, week start. Empty until the settings load.
List<Widget> preferenceRows(BuildContext context, WidgetRef ref) {
  final s = ref.watch(settingsProvider).value;
  if (s == null) return const [];
  Future<void> save(Map<String, Object?> changes, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(settingsProvider.notifier).save(changes);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(done)));
    } on ApiException catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.status == 409 ? 'Your currency is fixed once you have money in the app.' : e.plainMessage)));
    }
  }

  return [
    ListRow(
      leading: const RowIcon(Icons.currency_exchange_rounded, color: RowColors.teal),
      title: 'Currency',
      subtitle: s.currencyLocked ? 'Fixed once you have money in the app' : 'Totals are counted in this currency',
      value: s.baseCurrency,
      chevron: !s.currencyLocked,
      onTap: s.currencyLocked
          ? null
          : () async {
              final code = await _pick<String>(
                context,
                title: 'Your currency',
                selected: s.baseCurrency,
                options: [for (final e in currencyNames.entries) (value: e.key, label: '${e.key}  ${e.value}')],
              );
              if (code != null && code != s.baseCurrency) await save({'baseCurrency': code}, 'Currency set to $code');
            },
    ),
    ListRow(
      leading: const RowIcon(Icons.public_rounded, color: RowColors.blue),
      title: 'Time zone',
      value: timeZoneLabel(s.timezone),
      chevron: true,
      onTap: () async {
        final zones = {...commonTimeZones, s.timezone}.toList()
          ..sort((a, b) => timeZoneLabel(a).compareTo(timeZoneLabel(b)));
        final zone = await _pick<String>(
          context,
          title: 'Time zone',
          selected: s.timezone,
          options: [for (final z in zones) (value: z, label: timeZoneLabel(z))],
        );
        if (zone != null && zone != s.timezone) await save({'timezone': zone}, 'Time zone set to ${timeZoneLabel(zone)}');
      },
    ),
    ListRow(
      leading: const RowIcon(Icons.calendar_view_week_rounded, color: RowColors.indigo),
      title: 'Week starts on',
      value: weekStarts.where((w) => w.value == s.weekStartsOn).firstOrNull?.label ?? 'Monday',
      chevron: true,
      onTap: () async {
        final day = await _pick<int>(
          context,
          title: 'Week starts on',
          selected: s.weekStartsOn,
          options: [for (final w in weekStarts) (value: w.value, label: w.label)],
        );
        if (day != null && day != s.weekStartsOn) {
          await save({'weekStartsOn': day}, 'Week starts on ${weekStarts.firstWhere((w) => w.value == day).label}');
        }
      },
    ),
    _limitRow(
      context,
      ref,
      icon: Icons.today_rounded,
      title: 'Daily limit',
      hint: 'What you aim to spend in a day',
      key: 'dailyLimit',
      current: s.dailyLimit,
      done: 'Daily limit',
    ),
    _limitRow(
      context,
      ref,
      icon: Icons.date_range_rounded,
      title: 'Weekly limit',
      hint: 'What you aim to spend in a week',
      key: 'weeklyLimit',
      current: s.weeklyLimit,
      done: 'Weekly limit',
    ),
  ];
}

/// A spend limit row: the amount (or "Not set") that opens the amount sheet; an empty save clears the limit.
Widget _limitRow(
  BuildContext context,
  WidgetRef ref, {
  required IconData icon,
  required String title,
  required String hint,
  required String key,
  required int? current,
  required String done,
}) {
  return ListRow(
    leading: RowIcon(icon, color: RowColors.amber),
    title: title,
    value: current == null ? 'Not set' : formatLimit(current),
    chevron: true,
    onTap: () async {
      final messenger = ScaffoldMessenger.of(context);
      final saved = await showSpendLimitSheet(
        context,
        title: title,
        hint: hint,
        current: current,
        save: (paise) async {
          await ref.read(settingsProvider.notifier).save({key: paise});
          // Home's Spend limit card and the weekly review read the limits.
          ref.invalidate(weeklyReviewProvider);
          unawaited(ref.read(homeProvider.notifier).refresh().catchError((_) {}));
        },
      );
      if (saved == true) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('$done saved')));
      }
    },
  );
}

Future<T?> _pick<T>(
  BuildContext context, {
  required String title,
  required T selected,
  required List<({T value, String label})> options,
}) {
  return showAppSheet<T>(
    context,
    detents: false,
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(title: title, leading: SheetAction('Cancel', onPressed: () => Navigator.of(ctx).pop())),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.l),
            children: [
              GroupedSection(
                children: [
                  for (final o in options)
                    Semantics(
                      selected: o.value == selected,
                      child: ListRow(
                        title: o.label,
                        trailing: SizedBox(
                          width: 24,
                          child: o.value == selected ? Icon(Icons.check_rounded, color: ctx.colors.ink, size: 22) : null,
                        ),
                        onTap: () {
                          Haptics.select();
                          Navigator.of(ctx).pop(o.value);
                        },
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

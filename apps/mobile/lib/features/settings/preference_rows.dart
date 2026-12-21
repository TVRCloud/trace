import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_error.dart';
import '../../core/api/settings_api.dart';
import '../../core/currencies.dart';
import '../../core/money.dart';
import '../../core/offline/pending_writes.dart';
import '../../core/offline/save_runner.dart';
import '../../core/realtime/realtime_dispatcher.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../shared/error_text.dart';
import '../../shared/skeleton.dart';
import 'skeleton_group.dart';
import '../../shared/widgets/messages.dart';
import '../../shared/widgets/rows.dart';
import '../../theme/tokens.dart';
import 'settings_conflict.dart';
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

/// The preference rows backed by Trace settings: currency, time zone, week start.
/// Skeleton rows while they first load, a line with Retry when they could not load, nothing when the server has no
/// settings.
List<Widget> preferenceRows(BuildContext context, WidgetRef ref) {
  final async = ref.watch(settingsProvider);
  final s = async.value;
  if (s == null) {
    if (isNotConnected(async.error)) return const [];
    if (async.hasError && !async.isLoading) {
      return [
        Padding(
          padding: const EdgeInsets.all(AppSpace.m),
          child: InlineMessage(
            warn: true,
            icon: LucideIcons.cloudOff,
            message: "Couldn't load your preferences. ${errorText(async.error)}",
            action: TextButton(onPressed: () => ref.invalidate(settingsProvider), child: const Text('Retry')),
          ),
        ),
      ];
    }
    if (async.isLoading) {
      // The three rows with their own words (the grouped card's dividers sit where the real ones do), one
      // "Loading preferences" node each.
      return const [
        SkeletonRegion(
          label: 'Loading preferences',
          child: SkeletonSettingsRow(
            SkeletonRowSpec(
              'Currency',
              subtitle: 'Totals are counted in this currency',
              value: 'INR',
              chevron: true,
            ),
          ),
        ),
        SkeletonRegion(
          label: 'Loading preferences',
          child: SkeletonSettingsRow(SkeletonRowSpec('Time zone', value: 'Kolkata (Asia)', chevron: true)),
        ),
        SkeletonRegion(
          label: 'Loading preferences',
          child: SkeletonSettingsRow(SkeletonRowSpec('Week starts on', value: 'Monday', chevron: true)),
        ),
      ];
    }
    return const [];
  }
  // Through the shared save helper (ticket 56): a weak connection is retried with the same change, every error ends
  // in a plain line, and offline the change can wait on the phone ("Save when connection is back").
  Future<void> save(Map<String, Object?> changes, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    final pending = ref.read(pendingWritesProvider.notifier);
    final container = ProviderScope.containerOf(context, listen: false);
    final result = await ref.read(saveRunnerProvider).run<void>(() => ref.read(settingsProvider.notifier).save(changes));
    final String text;
    SnackBarAction? action;
    switch (result) {
      case Saved<void>():
        text = done;
        // Currency, time zone and week start change Home, Plan, Weekly, Budgets and Trends: one refresh of all.
        unawaited(container.read(realtimeDispatcherProvider).afterWrite(const [Resource.settings]));
      case SaveOffline<void>(:final writes):
        text = "You're offline. Your change isn't saved yet.";
        action = SnackBarAction(
          label: 'Save when back',
          onPressed: () => unawaited(pending.add(kind: 'settings', label: done, writes: writes)),
        );
      case SaveConflict<void>(:final current):
        // Another device changed it first: say which kind of clash, and reload so the rows show the latest.
        text = settingsConflictText(changes, current);
        ref.invalidate(settingsProvider);
      case SaveFailed<void>(:final error):
        text = error is ApiException && error.status == 409 && changes.containsKey('baseCurrency')
            ? currencyFixedText
            : result.message;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), action: action));
  }

  return [
    ListRow(
      leading: const RowIcon(LucideIcons.circleDollarSign, color: RowColors.teal),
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
      leading: const RowIcon(LucideIcons.globe, color: RowColors.blue),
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
      leading: const RowIcon(LucideIcons.calendarDays, color: RowColors.indigo),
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
  ];
}

/// A spend limit row (the daily one lives in Plan settings, the weekly one on the Weekly recap): the amount (or "Not set") that opens the amount sheet; an empty save clears the limit.
Widget spendLimitRow(
  BuildContext context,
  WidgetRef ref, {
  required IconData icon,
  required String title,
  required String hint,
  required String key,
  required int? current,
  required String done,
  Key? rowKey,
}) {
  return ListRow(
    key: rowKey,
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
          try {
            await ref.read(settingsProvider.notifier).save({key: paise});
          } on ApiException catch (e) {
            // Changed on another device: the rows reload to the latest while the sheet says so.
            if (e.isConflict) ref.invalidate(settingsProvider);
            rethrow;
          }
          // Home's Spend limit card and the weekly review read the limits.
          // Never awaited inside the save: the refresh must not count against the retry budget or hold the sheet.
          unawaited(ref.read(realtimeDispatcherProvider).afterWrite(const [Resource.settings]));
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
                          child: o.value == selected ? Icon(LucideIcons.check, color: ctx.colors.ink, size: 22) : null,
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

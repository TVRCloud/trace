import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/alerts.dart';
import '../../core/api/api_error.dart';
import '../../core/api/currencies_api.dart';
import '../../core/api/idempotency.dart';
import '../../core/currencies.dart';
import '../../core/native/capture_native.dart';
import '../../core/home.dart';
import '../../core/platform_capabilities.dart';
import '../../core/private_files.dart';
import '../../core/app_lock.dart';
import '../../core/prefs.dart';
import '../../core/streak.dart';
import '../../core/providers.dart';
import '../../core/update.dart';
import '../../core/version.dart';
import '../../shared/account_reset.dart';
import '../../shared/unsent_prompt.dart';
import '../../shared/haptics.dart';
import '../../core/api/models.dart';
import '../../core/money.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/profile_button.dart';
import '../../theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import '../activity/currency_sheets.dart';
import '../update/update_sheet.dart';

/// Counts shown as row values; refreshed when a sub-screen closes.
final bankAppsCountProvider = FutureProvider.autoDispose<int>(
  (ref) async => (await ref.watch(captureNativeProvider).bankApps()).length,
);
final senderCountProvider = FutureProvider.autoDispose<int>(
  (ref) async => (await ref.watch(captureNativeProvider).senderAllowlist()).length,
);

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _toggle(BuildContext context, WidgetRef ref, CaptureChannel ch, bool on) async {
    Haptics.select();
    final native = ref.read(captureNativeProvider);
    if (on) {
      // Rationale first, OS prompt only from there.
      await context.push('/settings/rationale/${ch == CaptureChannel.sms ? 'sms' : 'notification'}');
    } else {
      await native.toggleChannel(ch, false);
    }
    ref.read(outboxTickProvider.notifier).bump();
  }

  /// Rationale first on the way in; the system prompt (Android 13 and later) comes from there. Off needs no prompt.
  Future<void> _toggleAlerts(BuildContext context, WidgetRef ref, bool on) async {
    Haptics.select();
    final alerts = ref.read(alertsProvider.notifier);
    if (on) {
      await context.push('/settings/rationale/alerts');
      await alerts.refresh();
    } else {
      await alerts.turnOff();
    }
  }

  Future<void> _open(BuildContext context, WidgetRef ref, String path) async {
    await context.push(path);
    ref.invalidate(bankAppsCountProvider);
    ref.invalidate(senderCountProvider);
    ref.read(outboxTickProvider.notifier).bump();
  }

  Future<void> _disconnect(BuildContext context, WidgetRef ref) async {
    // Everything after the first await goes through this container and the things taken from it now: ending the
    // session sends the router to Connect, which disposes this screen, and a `ref` must not be used after that.
    final container = ProviderScope.containerOf(context);
    final messenger = ScaffoldMessenger.of(context);
    final native = container.read(captureNativeProvider);
    final alertsController = container.read(alertsProvider.notifier);
    final homeCache = container.read(homeCacheProvider);
    final ok = await resolveUnsent(
      context,
      ref,
      title: 'Disconnect this phone?',
      body:
          'Capture turns off and the key is removed from this phone. Anything not yet sent is deleted from the phone. '
          'Revoke the key in the web app if you no longer need it.',
      action: 'Disconnect',
    );
    if (!ok) return;
    // No session first, and in the same breath the cached key header and the API client: from here nothing that
    // watches the session asks the server again with the old key (the currency table bails out, the Activity feed
    // does not load), however long the awaits below take.
    // The phone still holds the key for these few awaits, so the auth source is told there is none (`disconnecting`):
    // a request started now, by any screen, goes out with no key at all rather than with the old one.
    container.read(disconnectingProvider.notifier).set(true);
    container.read(sessionProvider.notifier).set(false);
    container.invalidate(authSourceProvider);
    container.invalidate(reviewApiProvider);
    try {
      await native.toggleChannel(CaptureChannel.sms, false);
      await native.toggleChannel(CaptureChannel.notification, false);
      await native.clearCredentials();
      // Native stops its alert check with the key too; this makes the row and the phone agree. Never throws.
      await alertsController.turnOff();
    } on Object {
      // The key is still on the phone: put the app back as it was, so both sides agree (connected, key in use),
      // and say so. Capture may be off already; the person can turn it on again.
      container.read(disconnectingProvider.notifier).set(false);
      container.read(sessionProvider.notifier).set(true);
      container.invalidate(authSourceProvider);
      container.invalidate(reviewApiProvider);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text("Couldn't disconnect this phone. Try again. Capture may be switched off.")),
        );
      return;
    }
    // The key is gone from the phone: `header()` has nothing to hand out from here on anyway.
    container.read(disconnectingProvider.notifier).set(false);
    // Nothing from this account stays on the phone: the Home copy, then everything held in memory (lists, feeds,
    // receipt photos, search history, the base currency and its table).
    await homeCache.clear();
    resetAccountData(container);
    // Files made for sharing (CSV exports, backups, the share sheet's own copies) hold the account's data in plain
    // sight in the cache folder: remove them with the account. A failure is logged (a count, never a name) and does
    // not stop the Disconnect.
    await container.read(privateFilesWiperProvider)();
  }

  /// The home currency: where every total is counted. It can be chosen until
  /// the first amount is stored (the server then fixes it); after that the row
  /// says why it cannot change. Hidden on a server without currencies.
  Widget? _currencyRow(BuildContext context, WidgetRef ref) {
    final table = ref.watch(currenciesProvider).value;
    if (table == null) return null;
    final change = table.canChangeBase && table.baseSupported && table.baseChoices.length > 1;
    return ListRow(
      leading: const RowIcon(Icons.currency_exchange_rounded, color: RowColors.teal),
      title: 'Currency',
      subtitle: !table.baseSupported
          ? 'Not supported for amounts from the app yet'
          : (change ? 'Totals are counted in this currency' : 'Fixed once you have money in the app'),
      value: table.base,
      chevron: change,
      onTap: change ? () => _pickBase(context, ref, table) : null,
    );
  }

  Future<void> _pickBase(BuildContext context, WidgetRef ref, CurrencyTable table) async {
    final messenger = ScaffoldMessenger.of(context);
    // Plain amounts are kept in hundredths, so only two-digit currencies can be the base one.
    final choice = await showCurrencyPicker(
      context,
      table: table.withCurrencies(table.baseChoices),
      selected: table.base,
      title: 'Your currency',
    );
    final code = choice?.code;
    if (code == null || code == table.base) return;
    try {
      await ref.read(currenciesApiProvider).setBase(code, idempotencyKey: newIdempotencyKey());
      ref.invalidate(currenciesProvider);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Currency set to $code')));
    } on ApiException catch (e) {
      // The server refuses once any money is stored; its reason is shown.
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.userMessage)));
    }
  }

  static String _delayLabel(int minutes) => switch (minutes) {
    lockOnScreenOff => 'When screen turns off',
    0 => 'Immediately',
    1 => 'After 1 minute',
    _ => 'After $minutes minutes',
  };

  /// Turning the lock on first proves the phone can ask (a screen lock is
  /// set) and that the person can pass it, so they are never locked out of
  /// the app by a setting.
  Future<void> _toggleLock(BuildContext context, WidgetRef ref, bool on) async {
    final messenger = ScaffoldMessenger.of(context);
    Haptics.select();
    if (!on) {
      ref.read(appLockEnabledProvider.notifier).set(false);
      ref.read(appLockedProvider.notifier).unlock();
      return;
    }
    final auth = ref.read(appAuthProvider);
    if (!await auth.available()) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text("Set a screen lock in your phone's settings first.")));
      return;
    }
    final outcome = await auth.authenticate('Confirm it is you to turn on the lock');
    if (outcome == AuthOutcome.success) {
      Haptics.success();
      ref.read(appLockEnabledProvider.notifier).set(true);
    } else if (outcome == AuthOutcome.failed || outcome == AuthOutcome.notSet) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text("Couldn't turn the lock on. Check your screen lock and try again.")),
        );
    }
  }

  String? _count(AsyncValue<int> v) => switch (v) {
    AsyncData(:final value) => value == 0 ? 'None' : '$value',
    _ => null,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(captureStatusProvider).value;
    final creds = ref.watch(credentialStatusProvider).value;
    final caps = ref.watch(platformCapabilitiesProvider);
    // The counts ask native for the bank apps and the SMS senders: only where capture exists.
    final apps = caps.notificationCapture ? ref.watch(bankAppsCountProvider) : null;
    final senders = caps.smsCapture ? ref.watch(senderCountProvider) : null;
    final alerts = ref.watch(alertsProvider);

    Widget channel(
      CaptureChannel ch,
      ChannelStatus? s, {
      required String title,
      required IconData icon,
      required Color color,
    }) {
      final needsFix = s != null && s.enabled && !s.permissionGranted;
      final route = '/settings/rationale/${ch == CaptureChannel.sms ? 'sms' : 'notification'}';
      return ListRow(
        leading: RowIcon(icon, color: color),
        title: title,
        subtitle: needsFix ? 'Needs permission' : null,
        warn: needsFix,
        onTap: needsFix ? () => _open(context, ref, route) : null,
        trailing: Switch(value: s?.enabled ?? false, onChanged: s == null ? null : (v) => _toggle(context, ref, ch, v)),
      );
    }

    return DetailScaffold(
      showAlertsBell: false,
      title: 'Profile',
      children: [
        _ProfileHeader(status: status, creds: creds, captures: caps.autoCapture),
        if (creds?.reconnectNeeded ?? false)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.m),
            child: InlineMessage(
              warn: true,
              icon: Icons.link_off,
              message: 'The server rejected this key. Replace it to resume uploads.',
              action: FilledButton(
                onPressed: () => _open(context, ref, '/connect?replace=1'),
                child: const Text('Replace key'),
              ),
            ),
          ),
        if (caps.autoCapture)
          GroupedSection(
            header: 'Capture',
            footer: 'Only bank messages with an amount leave this phone. OTPs never do.',
            children: [
              if (caps.smsCapture)
                channel(
                  CaptureChannel.sms,
                  status?.sms,
                  title: 'Bank SMS',
                  icon: Icons.sms_rounded,
                  color: RowColors.green,
                ),
              if (caps.notificationCapture)
                channel(
                  CaptureChannel.notification,
                  status?.notification,
                  title: 'Bank-app notifications',
                  icon: Icons.notifications_rounded,
                  color: RowColors.indigo,
                ),
              if (apps != null)
                ListRow(
                  leading: const RowIcon(Icons.account_balance_rounded, color: RowColors.blue),
                  title: 'Bank apps',
                  value: _count(apps),
                  chevron: true,
                  onTap: () => _open(context, ref, '/settings/bank-apps'),
                ),
              if (senders != null)
                ListRow(
                  leading: const RowIcon(Icons.playlist_add_check_rounded, color: RowColors.teal),
                  title: 'Extra SMS senders',
                  value: _count(senders),
                  chevron: true,
                  onTap: () => _open(context, ref, '/settings/senders'),
                ),
              ListRow(
                leading: const RowIcon(Icons.health_and_safety_rounded, color: RowColors.green),
                title: 'Check capture',
                value: ref.watch(captureCheckedProvider) ? null : 'Not checked',
                chevron: true,
                onTap: () => _open(context, ref, '/settings/check'),
              ),
              if (caps.batteryHelp)
                ListRow(
                  leading: const RowIcon(Icons.battery_charging_full_rounded, color: RowColors.amber),
                  title: 'Keep capture running',
                  value: status == null ? null : (status.batteryOptimizationIgnored ? 'On' : 'Set up'),
                  warn: status != null && !status.batteryOptimizationIgnored,
                  chevron: true,
                  onTap: () => _open(context, ref, '/settings/battery'),
                ),
            ],
          ),
        if (caps.phoneAlerts)
          GroupedSection(
            header: 'Alerts',
            // The footer wraps; a row subtitle would be cut to one line at normal text size.
            footer:
                'Get budget, bill and weekly review alerts as phone notifications. Checked every 15 minutes or so.'
                '${alerts.denied ? '\nNotifications are off for this app in Android settings.' : ''}',
            children: [
              ListRow(
                leading: const RowIcon(Icons.notifications_active_rounded, color: RowColors.amber),
                title: 'Alerts on this phone',
                trailing: Switch(
                  value: alerts.on,
                  onChanged: alerts.busy ? null : (v) => _toggleAlerts(context, ref, v),
                ),
              ),
            ],
          ),
        GroupedSection(
          header: 'Sources and rules',
          children: [
            ListRow(
              leading: const RowIcon(Icons.account_balance_outlined, color: RowColors.indigo),
              title: 'Bank sync',
              subtitle: 'Pull transactions from your bank',
              chevron: true,
              onTap: () => _open(context, ref, '/settings/bank-sync'),
            ),
            ListRow(
              leading: const RowIcon(Icons.auto_fix_high_rounded, color: RowColors.purple),
              title: 'Categorise rules',
              subtitle: 'Same merchant, same category, every time',
              chevron: true,
              onTap: () => _open(context, ref, '/settings/rules'),
            ),
            ListRow(
              leading: const RowIcon(Icons.shield_outlined, color: RowColors.amber),
              title: 'Unusual spending alerts',
              subtitle: 'Large spends, double charges, category jumps',
              chevron: true,
              onTap: () => _open(context, ref, '/plan/anomalies'),
            ),
          ],
        ),
        GroupedSection(
          header: 'Appearance',
          children: [
            for (final (mode, label, icon, color) in [
              (ThemeMode.system, 'Match system', Icons.brightness_auto_rounded, RowColors.graphite),
              (ThemeMode.light, 'Light', Icons.light_mode_rounded, RowColors.amber),
              (ThemeMode.dark, 'Dark', Icons.dark_mode_rounded, RowColors.indigo),
            ])
              ListRow(
                leading: RowIcon(icon, color: color),
                title: label,
                trailing: ref.watch(themeModeProvider) == mode
                    ? Icon(Icons.check_rounded, color: context.colors.link)
                    : null,
                semanticsLabel: ref.watch(themeModeProvider) == mode ? '$label, selected' : label,
                onTap: () {
                  Haptics.select();
                  ref.read(themeModeProvider.notifier).set(mode);
                },
              ),
          ],
        ),
        GroupedSection(
          header: 'Preferences',
          children: [
            ListRow(
              leading: const RowIcon(Icons.local_fire_department_rounded, color: RowColors.amber),
              title: 'Show streak on Home',
              subtitle: 'Days in a row within your spend limit',
              trailing: Switch(
                value: ref.watch(streakVisibleProvider),
                onChanged: (v) {
                  Haptics.select();
                  ref.read(streakVisibleProvider.notifier).set(v);
                },
              ),
            ),
            ?_currencyRow(context, ref),
          ],
        ),
        GroupedSection(
          header: 'Privacy',
          footer: 'The lock uses your phone\'s fingerprint, face or screen lock. The cover hides balances in the recent apps list. Munshi listens only after you tap the orb; the phone\'s speech service may send that audio to its maker unless an offline speech pack is installed.',
          children: [
            ListRow(
              leading: const RowIcon(LucideIcons.mic, color: RowColors.amber),
              title: 'Munshi voice orb',
              trailing: Switch(
                value: ref.watch(munshiEnabledProvider),
                onChanged: (v) => ref.read(munshiEnabledProvider.notifier).set(v),
              ),
            ),
            ListRow(
              leading: const RowIcon(Icons.fingerprint_rounded, color: RowColors.green),
              title: 'Lock the app',
              trailing: Switch(
                value: ref.watch(appLockEnabledProvider),
                onChanged: (v) => _toggleLock(context, ref, v),
              ),
            ),
            if (ref.watch(appLockEnabledProvider))
              ListRow(
                leading: const RowIcon(Icons.timer_rounded, color: RowColors.amber),
                title: 'Ask again',
                value: _delayLabel(ref.watch(appLockDelayProvider)),
                chevron: true,
                semanticsLabel: 'Ask again, ${_delayLabel(ref.watch(appLockDelayProvider))}. Tap to change.',
                onTap: () {
                  Haptics.select();
                  // "When screen turns off" needs a screen-off signal from the phone; without one it would never lock.
                  final steps = [0, 1, 5, if (caps.screenOffLock) lockOnScreenOff];
                  final i = steps.indexOf(ref.read(appLockDelayProvider));
                  ref.read(appLockDelayProvider.notifier).set(steps[(i + 1) % steps.length]);
                },
              ),
            if (ref.watch(appLockEnabledProvider))
              ListRow(
                leading: const RowIcon(Icons.lock_rounded, color: RowColors.graphite),
                title: 'Lock now',
                onTap: () {
                  Haptics.select();
                  ref.read(appLockedProvider.notifier).lock();
                },
              ),
            ListRow(
              leading: const RowIcon(Icons.visibility_off_rounded, color: RowColors.teal),
              title: 'Hide balance on open',
              trailing: Switch(
                value: ref.watch(hideBalanceOnOpenProvider),
                onChanged: (v) {
                  Haptics.select();
                  ref.read(hideBalanceOnOpenProvider.notifier).set(v);
                },
              ),
            ),
            ListRow(
              leading: const RowIcon(Icons.shield_rounded, color: RowColors.blue),
              title: 'Cover in recent apps',
              trailing: Switch(
                value: ref.watch(privacyCoverProvider),
                onChanged: (v) {
                  Haptics.select();
                  ref.read(privacyCoverProvider.notifier).set(v);
                },
              ),
            ),
          ],
        ),
        GroupedSection(
          header: 'Data and sharing',
          children: [
            ListRow(
              leading: const RowIcon(Icons.import_export_rounded, color: RowColors.teal),
              title: 'Your data',
              subtitle: 'Export to CSV, import a statement',
              chevron: true,
              onTap: () => _open(context, ref, '/settings/data'),
            ),
            ListRow(
              leading: const RowIcon(Icons.lock_rounded, color: RowColors.indigo),
              title: 'Backup and restore',
              subtitle: 'An encrypted file only you can open',
              chevron: true,
              onTap: () => _open(context, ref, '/settings/backup'),
            ),
            ListRow(
              leading: const RowIcon(Icons.group_rounded, color: RowColors.green),
              title: 'Household',
              subtitle: 'Share accounts with family',
              chevron: true,
              onTap: () => _open(context, ref, '/plan/household'),
            ),
          ],
        ),
        GroupedSection(
          header: 'Connection',
          children: [
            ListRow(leading: const RowIcon(Icons.dns_rounded), title: 'Server', value: creds?.host ?? 'Not connected'),
            ListRow(
              leading: const RowIcon(Icons.key_rounded),
              title: 'Key',
              value: creds?.keyLast4 == null ? 'None' : '…${creds!.keyLast4}',
            ),
            ListRow(
              leading: const RowIcon(Icons.swap_horiz_rounded),
              title: 'Replace key',
              chevron: true,
              onTap: () => _open(context, ref, '/connect?replace=1'),
            ),
          ],
        ),
        GroupedSection(
          header: 'About',
          footer: caps.autoCapture
              ? 'Bank messages are filtered on this phone. OTPs and personal messages never leave it. '
                    'No analytics or crash reporting.'
              : 'No analytics or crash reporting.',
          children: [
            if (caps.apkUpdate) _UpdateRow(onOpen: () => showUpdateSheet(context)),
            if (kDebugMode)
              ListRow(
                leading: const RowIcon(Icons.palette_rounded, color: RowColors.purple),
                title: 'Design system',
                chevron: true,
                onTap: () => context.push('/design-system'),
              ),
          ],
        ),
        const SizedBox(height: AppSpace.l),
        GroupedSection(
          children: [ListRow(title: 'Disconnect', destructive: true, onTap: () => _disconnect(context, ref))],
        ),
        const _VersionLine(),
      ],
    );
  }
}

/// The one ledger page of Profile: who this is, where the phone sends, whether capture is healthy, and three figures
/// from the account (net worth, accounts, the day streak when there is one). Problems show here first.
class _ProfileHeader extends ConsumerWidget {
  const _ProfileHeader({required this.status, required this.creds, required this.captures});
  final CaptureStatus? status;
  final CredentialStatus? creds;

  /// False where the phone has no automatic capture: the status then says only that it is connected.
  final bool captures;

  /// The status line and its dot colour. Existing wording, kept word for word: tests and the QA matrix read it.
  (String, Color) _status() {
    final s = status;
    final reconnect = creds?.reconnectNeeded ?? false;
    final broken =
        s != null &&
        ((s.sms.enabled && !s.sms.permissionGranted) || (s.notification.enabled && !s.notification.permissionGranted));
    final off = s != null && !s.sms.enabled && !s.notification.enabled;
    return switch (s) {
      _ when reconnect => ('Uploads paused', RowColors.amber),
      _ when !captures && creds == null => ('Checking…', RowColors.graphite),
      _ when !captures => ('Connected', RowColors.green),
      _ when broken => ('Capture needs permission', RowColors.amber),
      _ when off => ('Capture is off', RowColors.graphite),
      null => ('Checking…', RowColors.graphite),
      final s when s.pendingCount > 0 => ('Capture on · ${s.pendingCount} waiting to send', RowColors.green),
      _ => ('Capture on · all sent', RowColors.green),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = ref.watch(homeProvider).value;
    final name = home?.summary.userName?.trim() ?? '';
    final accounts = home?.summary.accounts ?? const [];
    final hidden = ref.watch(balanceHiddenProvider);
    // Only fetched while the person shows the streak; a broken streak (0) is left out, not shown as "0 days".
    final streak = ref.watch(streakVisibleProvider) ? ref.watch(streakProvider).value : null;
    final (line, dot) = _status();

    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s),
      child: HeroCard(
        child: Builder(
          builder: (context) {
            final t = Theme.of(context).textTheme;
            final c = context.colors;
            final big = MediaQuery.textScalerOf(context).scale(10) > 13;
            final details = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name.isEmpty ? 'Your ledger' : name,
                  style: t.headlineSmall?.copyWith(color: c.ink),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  creds?.host ?? 'Not connected',
                  style: t.bodyMedium?.copyWith(color: c.ink2),
                  maxLines: big ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            );
            final figures = <Widget>[
              _Figure(
                label: 'Balance',
                semantics: hidden ? 'Balance hidden' : 'Balance ${formatPaise(home?.summary.totalBalance ?? 0)}',
                child: home == null
                    ? Text('—', style: moneyStyle(context, size: 24, color: c.ink))
                    : hidden
                    ? Text('••••', style: moneyStyle(context, size: 24, color: c.ink))
                    : AnimatedMoney(
                        paise: home.summary.totalBalance,
                        format: formatRupees,
                        style: moneyStyle(context, size: 24, color: c.ink),
                      ),
              ),
              _Figure(
                label: accounts.length == 1 ? 'Account' : 'Accounts',
                semantics: '${accounts.length} ${accounts.length == 1 ? 'account' : 'accounts'}',
                child: Text(
                  home == null ? '—' : '${accounts.length}',
                  style: moneyStyle(context, size: 24, color: c.ink),
                ),
              ),
              if (streak != null && streak.current > 0)
                _Figure(
                  label: streak.current == 1 ? 'Day streak' : 'Days streak',
                  semantics: '${streak.current} day streak',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${streak.current}', style: moneyStyle(context, size: 24, color: c.ink)),
                      const SizedBox(width: AppSpace.xs),
                      Icon(Icons.local_fire_department_rounded, size: 20, color: c.hero),
                    ],
                  ),
                ),
            ];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MergeSemantics(
                  child: Flex(
                    // Under big text the avatar sits above the name, so the name and host keep the full width.
                    direction: big ? Axis.vertical : Axis.horizontal,
                    crossAxisAlignment: big ? CrossAxisAlignment.start : CrossAxisAlignment.center,
                    children: [
                      ProfileAvatar(name: name, size: 68),
                      SizedBox(width: AppSpace.gutter, height: AppSpace.m),
                      if (big) details else Expanded(child: details),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpace.m),
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: AppSpace.s),
                    Flexible(
                      child: Text(line, style: t.bodyMedium?.copyWith(color: c.ink)),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.l),
                if (big)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (i, f) in figures.indexed) ...[if (i > 0) const SizedBox(height: AppSpace.m), f],
                    ],
                  )
                else
                  LayoutBuilder(
                    builder: (context, box) {
                      // On a phone the figures share the width (net worth gets the most); on a wide window they keep
                      // their own width, set from the left, so the row does not drift apart.
                      final wide = box.maxWidth >= 480;
                      return IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final (i, f) in figures.indexed) ...[
                              if (i > 0)
                                Padding(
                                  padding: EdgeInsets.symmetric(horizontal: wide ? AppSpace.l : AppSpace.m),
                                  child: VerticalDivider(width: 1, thickness: 1, color: c.line),
                                ),
                              if (wide) f else Expanded(flex: i == 0 ? 2 : 1, child: f),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// One figure of the Profile header: the value large in Bricolage, its plain label under it.
class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.semantics, required this.child});
  final String label;
  final String semantics;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Semantics(
      label: semantics,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: child),
          const SizedBox(height: 2),
          Text(
            label,
            style: t.bodySmall?.copyWith(color: context.colors.ink2),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// The app's version, quiet at the very foot of Profile.
class _VersionLine extends StatelessWidget {
  const _VersionLine();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.l, AppSpace.gutter, AppSpace.s),
      child: Text(
        'Expense Companion, version $appVersion',
        textAlign: TextAlign.center,
        style: t.bodySmall?.copyWith(color: context.colors.ink3),
      ),
    );
  }
}

/// "Check for updates": asks the server on tap, then opens the update sheet.
class _UpdateRow extends ConsumerWidget {
  const _UpdateRow({required this.onOpen});
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(appUpdateProvider);
    final (String? value, bool warn) = switch (s.phase) {
      UpdatePhase.checking => ('Checking…', false),
      UpdatePhase.upToDate => ('Up to date', false),
      UpdatePhase.failed when s.release == null => ('Couldn\'t check', true),
      _ when s.hasUpdate => ('Version ${s.release!.version}', true),
      _ => (null, false),
    };
    return ListRow(
      leading: const RowIcon(Icons.system_update_rounded, color: RowColors.blue),
      title: s.hasUpdate ? 'Update available' : 'Check for updates',
      value: value,
      warn: warn,
      chevron: true,
      onTap: () async {
        Haptics.select();
        if (!s.hasUpdate) await ref.read(appUpdateProvider.notifier).check(force: true);
        if (context.mounted) onOpen();
      },
    );
  }
}

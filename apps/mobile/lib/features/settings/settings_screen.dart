import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/auth/auth_api.dart' show SignedInUser;
import '../../core/auth/session.dart';
import '../../core/currencies.dart' show settingsProvider;
import '../../core/home.dart';
import '../../core/platform_capabilities.dart';
import '../../core/app_lock.dart';
import '../../core/prefs.dart';
import '../../core/providers.dart';
import '../../core/update.dart';
import '../../core/version.dart';
import '../../core/legal.dart';
import '../../shared/legal_links.dart';
import '../../shared/unsent_prompt.dart';
import '../../shared/haptics.dart';
import '../../shared/premium.dart';
import '../../shared/profile_button.dart';
import '../../shared/widgets/messages.dart';
import '../../shared/widgets/rows.dart';
import '../../theme/tokens.dart';
import 'delete_account_sheet.dart';
import '../../core/screenshot_policy.dart';
import '../plan/plan_setup_sheet.dart';
import 'bank_messages_screen.dart' show captureStatusLine;
import 'preference_rows.dart';
import 'verify_email_row.dart';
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

  Future<void> _open(BuildContext context, WidgetRef ref, String path) async {
    await context.push(path);
    ref.invalidate(bankAppsCountProvider);
    ref.invalidate(senderCountProvider);
    ref.read(outboxTickProvider.notifier).bump();
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    // Everything after the first await goes through this container and the things taken from it now: ending the
    // session sends the router to sign-in, which disposes this screen, and a `ref` must not be used after that.
    final container = ProviderScope.containerOf(context);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await resolveUnsent(
      context,
      ref,
      title: 'Sign out of Trace?',
      body:
          'Capture turns off and you are signed out on this phone. Anything not yet sent is deleted from the phone. '
          'Your data stays safe in your account.',
      action: 'Sign out',
    );
    if (!ok) return;
    // Order and failure path live in `endSession` (`lib/core/auth/session.dart`).
    final done = await endSession(container);
    if (!done) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text("Couldn't sign out of this phone. Try again. Capture may be switched off.")));
    }
  }

  /// Deletes the account on the server, then forgets everything on this phone the way sign-out does. Same rule as
  /// [_signOut]: after the first await only the container is used, never `ref`.
  Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
    final container = ProviderScope.containerOf(context);
    final messenger = ScaffoldMessenger.of(context);
    // Captures not sent yet are deleted with the account: offer to send or discard first (no plain confirm here, the
    // sheet is the confirmation).
    final ok = await resolveUnsent(
      context,
      ref,
      title: 'Delete your account?',
      body: 'Your account and everything in it will be deleted, and anything not yet sent is deleted from the phone.',
      action: 'Delete account',
      onlyIfWaiting: true,
    );
    if (!ok || !context.mounted) return;
    final deleted = await showDeleteAccountSheet(
      context,
      delete: (password) async {
        // The cookie is read for this one request and not kept.
        final header = await container.read(authSourceProvider).header();
        final cookie = header?.authorization;
        if (cookie == null || cookie.isEmpty) {
          throw const ApiException(code: 'UNAUTHORIZED', message: '', status: 401);
        }
        await container.read(authApiProvider).deleteAccount(cookie, password);
      },
    );
    if (deleted != true) return;
    // The server already deleted everything: only the phone is wiped, with no sign-out call.
    final done = await endSession(container, notice: 'Your account was deleted.', tellServer: false);
    if (!done) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text("Your account was deleted, but this phone couldn't clear its sign-in. Sign out to finish.")));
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final creds = ref.watch(credentialStatusProvider).value;
    final status = ref.watch(captureStatusProvider).value;
    final user = ref.watch(signedInUserProvider);
    final caps = ref.watch(platformCapabilitiesProvider);
    final theme = ref.watch(themeModeProvider);
    final screenshotsAllowed = ref.watch(screenshotPolicyProvider);
    final (captureLine, _) = captureStatusLine(status: status, creds: creds, captures: caps.autoCapture);

    return DetailScaffold(
      title: 'Settings',
      children: [
        _ProfileHeader(user: user, host: creds?.host),
        if (creds?.reconnectNeeded ?? false)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.m),
            child: InlineMessage(
              warn: true,
              icon: Icons.link_off,
              message: 'Your session ended. Sign in again to resume uploads.',
              action: FilledButton(
                onPressed: () => _open(context, ref, '/sign-in?again=1'),
                child: const Text('Sign in again'),
              ),
            ),
          ),
        GroupedSection(
          header: 'You',
          children: [
            if (user != null && !user.emailVerified) VerifyEmailRow(user: user),
            ListRow(leading: const RowIcon(Icons.person_rounded), title: 'Name', value: user?.name ?? '—'),
            ListRow(
              leading: const RowIcon(Icons.alternate_email_rounded),
              title: 'Email',
              value: user?.email ?? '—',
              trailing: user == null ? null : _EmailStatus(verified: user.emailVerified),
              semanticsLabel: user == null
                  ? null
                  : 'Email, ${user.email}, ${user.emailVerified ? 'verified' : 'not verified'}',
            ),
          ],
        ),
        GroupedSection(
          header: 'Plan & money',
          children: [
            ...preferenceRows(context, ref),
            // The row is static text, so it is there from the first frame and stays: while the settings load it
            // does nothing, and when they failed a tap tries loading them again (a dead end otherwise).
            if (ref.watch(settingsProvider) case final st)
              ListRow(
                key: const Key('planSettings'),
                leading: const RowIcon(LucideIcons.chartPie, color: RowColors.indigo),
                title: 'Plan settings',
                subtitle: st.value == null && st.hasError
                    ? "Couldn't load your settings. Tap to try again"
                    : 'Take-home pay, the split, savings, your own daily amount',
                chevron: true,
                onTap: st.value != null
                    ? () => showPlanSetup(context)
                    : st.hasError && !st.isLoading
                    ? () => ref.invalidate(settingsProvider)
                    : null,
              ),
          ],
        ),
        GroupedSection(
          header: 'Notifications',
          children: [
            ListRow(
              key: const Key('notificationSettings'),
              leading: const RowIcon(LucideIcons.bell, color: RowColors.red),
              title: 'Notifications',
              subtitle: 'Choose what shows up in the bell',
              chevron: true,
              onTap: () => _open(context, ref, '/settings/notifications'),
            ),
          ],
        ),
        if (caps.autoCapture)
          GroupedSection(
            header: 'Bank messages',
            children: [
              ListRow(
                key: const Key('bankMessages'),
                leading: const RowIcon(Icons.sms_rounded, color: RowColors.green),
                title: 'Capture and status',
                subtitle: captureLine,
                warn: status != null && captureLine == 'Capture needs permission',
                chevron: true,
                onTap: () => _open(context, ref, '/settings/bank-messages'),
              ),
            ],
          ),
        GroupedSection(
          header: 'Categories',
          children: [
            ListRow(
              leading: const RowIcon(LucideIcons.shapes, color: RowColors.pink),
              title: 'Manage categories',
              subtitle: 'Add, rename or archive the categories you file spending under',
              chevron: true,
              onTap: () => _open(context, ref, '/settings/categories'),
            ),
          ],
        ),
        GroupedSection(
          header: 'Appearance',
          footer: "The lock uses your phone's fingerprint, face or screen lock.",
          children: [
            ListRow(
              leading: RowIcon(
                switch (theme) {
                  ThemeMode.system => Icons.brightness_auto_rounded,
                  ThemeMode.light => Icons.light_mode_rounded,
                  ThemeMode.dark => Icons.dark_mode_rounded,
                },
                color: RowColors.graphite,
              ),
              title: 'Theme',
              value: switch (theme) {
                ThemeMode.system => 'Match system',
                ThemeMode.light => 'Light',
                ThemeMode.dark => 'Dark',
              },
              chevron: true,
              semanticsLabel: 'Theme, ${theme.name}. Tap to change.',
              onTap: () {
                Haptics.select();
                ref.read(themeModeProvider.notifier).set(ThemeMode.values[(theme.index + 1) % ThemeMode.values.length]);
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
            // With screenshots blocked the whole window is private already: the cover would do nothing.
            if (screenshotsAllowed)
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
          ],
        ),
        GroupedSection(
          header: 'About & account',
          footer: caps.autoCapture
              ? 'Bank messages are filtered on this phone. OTPs and personal messages never leave it. '
                    'For a message it cannot read, the phone sends only a masked outline of the wording (names, numbers, amounts, codes, emails and links hidden), never the message itself. '
                    'No analytics. If the app crashes, a report with no personal data (no amounts, messages, names or emails) is sent so the bug can be fixed.'
              : 'No analytics. If the app crashes, a report with no personal data is sent so the bug can be fixed.',
          children: [
            if (caps.apkUpdate) _UpdateRow(onOpen: () => showUpdateSheet(context)),
            ListRow(
              leading: const RowIcon(Icons.privacy_tip_rounded, color: RowColors.teal),
              title: LegalPage.privacy.title,
              chevron: true,
              onTap: () => showLegal(context, LegalPage.privacy),
            ),
            ListRow(
              leading: const RowIcon(Icons.description_rounded, color: RowColors.indigo),
              title: LegalPage.terms.title,
              chevron: true,
              onTap: () => showLegal(context, LegalPage.terms),
            ),
            if (kDebugMode) ...[
              ListRow(leading: const RowIcon(Icons.dns_rounded), title: 'Server', value: creds?.host ?? 'Not signed in'),
              ListRow(
                leading: const RowIcon(Icons.palette_rounded, color: RowColors.purple),
                title: 'Design system',
                chevron: true,
                onTap: () => context.push('/design-system'),
              ),
            ],
            ListRow(
              leading: const RowIcon(Icons.delete_forever_rounded, color: RowColors.red),
              title: 'Delete account',
              destructive: true,
              chevron: true,
              onTap: () => _deleteAccount(context, ref),
            ),
            ListRow(title: 'Sign out', destructive: true, onTap: () => _signOut(context, ref)),
          ],
        ),
        const _VersionLine(),
      ],
    );
  }
}

/// Who this is: avatar, name and email on the hero card. Capture status and figures live elsewhere now (Bank messages,
/// the Accounts tab).
class _ProfileHeader extends ConsumerWidget {
  const _ProfileHeader({required this.user, required this.host});
  final SignedInUser? user;
  final String? host;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = ref.watch(homeProvider).value;
    final name = (user?.name.trim().isNotEmpty ?? false) ? user!.name.trim() : (home?.summary.userName?.trim() ?? '');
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
          (user?.email.isNotEmpty ?? false) ? user!.email : (host ?? 'Not signed in'),
          style: t.bodyMedium?.copyWith(color: c.ink2),
          maxLines: big ? 2 : 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s),
      child: HeroCard(
        child: MergeSemantics(
          child: Flex(
            // Under big text the avatar sits above the name, so the name and email keep the full width.
            direction: big ? Axis.vertical : Axis.horizontal,
            crossAxisAlignment: big ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            children: [
              ProfileAvatar(name: name, size: 68),
              SizedBox(width: AppSpace.gutter, height: AppSpace.m),
              if (big) details else Expanded(child: details),
            ],
          ),
        ),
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
        'Trace, version $appVersion',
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


/// The Email row's status mark: a green seal when the address is verified, an amber dot when it is not
/// (the Verify your email row above it then offers Resend email). Spoken through the row's label.
class _EmailStatus extends StatelessWidget {
  const _EmailStatus({required this.verified});
  final bool verified;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ExcludeSemantics(
      child: Tooltip(
        message: verified ? 'Verified' : 'Not verified',
        child: Icon(
          verified ? Icons.verified_rounded : Icons.error_rounded,
          size: 18,
          color: verified ? c.income : RowColors.amber,
        ),
      ),
    );
  }
}

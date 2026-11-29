import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/aa_api.dart';
import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../shared/widgets.dart' show PillTone, relativeTime;

/// Words for a link's status. Always read with the icon, never colour alone.
String statusLabel(ConsentStatus s) => switch (s) {
  ConsentStatus.pending => 'Waiting for approval',
  ConsentStatus.active => 'Active',
  ConsentStatus.paused => 'Paused',
  ConsentStatus.revoked => 'Ended',
  ConsentStatus.expired => 'Expired',
  ConsentStatus.failed => 'Failed',
  ConsentStatus.unknown => 'Unknown',
};

IconData statusIcon(ConsentStatus s) => switch (s) {
  ConsentStatus.pending => LucideIcons.clock,
  ConsentStatus.active => LucideIcons.circleCheck,
  ConsentStatus.paused => LucideIcons.circlePause,
  ConsentStatus.revoked => LucideIcons.circleSlash,
  ConsentStatus.expired => LucideIcons.calendarX,
  ConsentStatus.failed => LucideIcons.circleAlert,
  ConsentStatus.unknown => LucideIcons.circleHelp,
};

PillTone statusTone(ConsentStatus s) => switch (s) {
  ConsentStatus.active => PillTone.good,
  ConsentStatus.pending || ConsentStatus.paused => PillTone.warn,
  ConsentStatus.failed => PillTone.bad,
  _ => PillTone.neutral,
};

/// What the link is called: the banks it reached, or when it was started while it has none yet.
String consentTitle(AaConsent c) {
  final banks = <String>[];
  for (final a in c.linkedAccounts) {
    if (!banks.contains(a.bankName)) banks.add(a.bankName);
  }
  if (banks.isNotEmpty) return banks.join(', ');
  final made = c.createdAt?.toLocal();
  return made == null ? 'Bank link' : 'Bank link from ${made.day}/${made.month}/${made.year}';
}

/// "Synced 2 h ago", or what is true when it has not synced.
String lastSyncText(AaConsent c, {DateTime? now}) {
  final at = c.lastSyncAt;
  if (at != null) return 'Synced ${relativeTime(at.toLocal(), now: now)}';
  return switch (c.status) {
    ConsentStatus.pending => 'Not approved yet',
    ConsentStatus.active => c.hasMapped ? 'Not synced yet' : 'Pick accounts to start',
    _ => 'Never synced',
  };
}

String accountsCount(AaConsent c) {
  final n = c.linkedAccounts.length;
  return n == 0 ? 'No accounts yet' : '$n ${n == 1 ? 'account' : 'accounts'}';
}

/// The result of a sync in plain sentences, most important first. Never empty.
List<String> syncLines(AaSyncResult r) {
  String rows(int n) => n == 1 ? '1 transaction' : '$n transactions';
  final out = <String>[];
  if (r.linkEnded) {
    // The server checked the link first and found it no longer active (ended at the bank, expired, or unknown there).
    out.add("This link isn't active any more, so nothing was read. Check its status.");
  } else if (r.failed) {
    out.add("The bank or the provider reported a problem, so this read didn't finish. Try again later.");
  } else if (r.skipped && r.created == 0 && r.updated == 0) {
    out.add('Nothing to read right now.');
  } else if (r.created == 0 && r.updated == 0) {
    out.add(r.fetched == 0 ? 'No new transactions.' : 'No new transactions. All ${r.fetched} were already here.');
  } else {
    out.add('Added ${rows(r.created)}.');
    if (r.updated > 0) out.add('${rows(r.updated)} updated.');
    if (r.duplicates > 0) out.add('${r.duplicates} already here.');
  }
  if (r.queued > 0) out.add('${rows(r.queued)} waiting for you in Review.');
  if (r.partial) out.add('Read part of your history. Sync again to carry on.');
  if (r.unmappedAccounts > 0) {
    out.add(
      r.unmappedAccounts == 1
          ? "1 linked account isn't mapped to an account here, so it was not read."
          : "${r.unmappedAccounts} linked accounts aren't mapped to an account here, so they were not read.",
    );
  }
  if (r.skippedCurrency > 0) out.add('${rows(r.skippedCurrency)} not in rupees ${r.skippedCurrency == 1 ? 'was' : 'were'} left out.');
  if (r.skippedInvalid > 0) out.add("${rows(r.skippedInvalid)} couldn't be read.");
  return out;
}

/// What each thing the screen asks of the server is called when it fails.
enum AaAction { load, link, check, map, sync, revoke }

const aaNotConfiguredText = 'Bank sync is not set up on your server yet.';
const aaOldServerText = "This server can't do bank sync yet. Update the server, then try again.";

/// Plain words for a failure, never a raw server string.
String aaErrorText(Object error, AaAction action) {
  if (error is! ApiException) return 'Something went wrong. Try again.';
  if (isAaNotConfigured(error)) return aaNotConfiguredText;
  if (isOldServer(error)) return aaOldServerText;
  switch (action) {
    case AaAction.link:
      if (error.status == 409 && error.reason == 'limit') {
        return 'You already have 5 bank links in use. End one before adding another.';
      }
      if (error.code == 'AA_PROVIDER_ERROR' || error.status == 502) {
        return "The bank sync provider can't be reached right now. Try again in a little while.";
      }
    case AaAction.map:
      if (error.status == 404) return "That account wasn't found. Pull down to refresh and try again.";
      if (error.code == 'CONFLICT') {
        return 'That account is already fed by another linked bank account, or this link just changed. Check the list and pick again.';
      }
    case AaAction.sync:
      if (error.isRateLimited) {
        final s = error.retryAfterSeconds;
        if (s == null) return 'Just synced. Wait a few minutes before syncing again.';
        return s < 60 ? 'Just synced. Try again in $s seconds.' : 'Just synced. Try again in ${(s / 60).ceil()} min.';
      }
      if (error.code == 'CONFLICT') return "This link isn't active, so it can't sync. Check its status first.";
    case AaAction.check:
    case AaAction.revoke:
    case AaAction.load:
      if (error.code == 'AA_PROVIDER_ERROR' || error.status == 502) {
        return "The bank sync provider can't be reached right now. Try again in a little while.";
      }
      if (error.code == 'CONFLICT') return "This link can't do that in its current state. Pull down to refresh.";
  }
  return error.plainMessage;
}

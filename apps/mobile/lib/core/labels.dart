import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../shared/widgets/pills.dart';
import 'native/capture_native.dart';

/// Outcome chip for a capture-log row. Local status wins until the server
/// acks; then the server's ingest status decides.
class Outcome {
  const Outcome(this.label, this.icon, this.tone);
  final String label;
  final IconData icon;
  final PillTone tone;

  static const added = Outcome(
    'Added',
    Icons.check_circle_outline,
    PillTone.good,
  );
  static const updatedFromSms = Outcome(
    'Updated from SMS',
    Icons.sync_alt,
    PillTone.good,
  );
  static const needsReview = Outcome(
    'Needs review',
    Icons.rate_review_outlined,
    PillTone.warn,
  );
  static const couldntMatch = Outcome(
    "Couldn't match",
    Icons.help_outline,
    PillTone.warn,
  );
  static const duplicate = Outcome(
    'Duplicate',
    Icons.content_copy,
    PillTone.neutral,
  );
  static const mergedIntoSms = Outcome(
    'Merged into SMS',
    Icons.call_merge,
    PillTone.neutral,
  );
  static const waitingForSms = Outcome(
    'Waiting for SMS',
    Icons.hourglass_top,
    PillTone.neutral,
  );
  static const waitingForNetwork = Outcome(
    'Waiting for network',
    Icons.cloud_off_outlined,
    PillTone.neutral,
  );
  static const ignored = Outcome('Ignored', Icons.block, PillTone.neutral);
  static const notSent = Outcome('Not sent', Icons.error_outline, PillTone.bad);
}

/// Queue reasons that mean "we read it, please check" vs "we couldn't place it".
const _needsReviewReasons = {
  'low_confidence',
  'possible_duplicate',
  'source_conflict',
};

Outcome outcomeFor(OutboxEntry e) {
  switch (e.localStatus) {
    case 'held':
      return Outcome.waitingForSms;
    case 'ready':
      return Outcome.waitingForNetwork;
    case 'merged_into_sms':
      return Outcome.mergedIntoSms;
    case 'failed':
      return Outcome.notSent;
  }
  switch (e.serverStatus) {
    case 'created':
      return Outcome.added;
    case 'updated':
      return Outcome.updatedFromSms;
    case 'queued':
      return _needsReviewReasons.contains(e.serverReason)
          ? Outcome.needsReview
          : Outcome.couldntMatch;
    case 'pending':
      return Outcome.waitingForSms;
    case 'duplicate':
      return Outcome.duplicate;
    case 'ignored':
      return Outcome.ignored;
  }
  return Outcome.added;
}

String channelShort(String channel) => switch (channel) {
  'sms' => 'SMS',
  'notification' => 'Notification',
  'n8n' => 'n8n',
  'aa' => 'Bank sync',
  _ => channel,
};

IconData channelIcon(String channel) => switch (channel) {
  'sms' => Icons.sms_outlined,
  'notification' => Icons.notifications_none,
  'n8n' => Icons.forward_to_inbox_outlined,
  'aa' => Icons.account_balance_outlined,
  _ => Icons.edit_note,
};

/// Row status line for a ledger transaction, as in "Received" / "Paid".
String ledgerStatus(String type) => switch (type) {
  'income' => 'Received',
  'expense' => 'Paid',
  'transfer' => 'Transfer',
  _ => type,
};

String sourceShort(String source) => switch (source) {
  'manual' => 'Added by you',
  _ => channelShort(source),
};

IconData accountIcon(String type) => switch (type) {
  'credit_card' || 'credit' => LucideIcons.creditCard,
  'cash' => LucideIcons.banknote,
  'wallet' => LucideIcons.wallet,
  'loan' => LucideIcons.handCoins,
  'investment' => LucideIcons.trendingUp,
  'savings' => LucideIcons.piggyBank,
  _ => LucideIcons.landmark,
};

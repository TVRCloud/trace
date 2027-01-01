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
    LucideIcons.circleCheck,
    PillTone.good,
  );
  static const updatedFromSms = Outcome(
    'Updated from SMS',
    LucideIcons.arrowLeftRight,
    PillTone.good,
  );
  static const needsReview = Outcome(
    'Needs review',
    LucideIcons.notebookPen,
    PillTone.warn,
  );
  static const couldntMatch = Outcome(
    'Needs an account',
    LucideIcons.circleQuestionMark,
    PillTone.warn,
  );
  static const duplicate = Outcome(
    'Duplicate',
    LucideIcons.copy,
    PillTone.neutral,
  );
  static const mergedIntoSms = Outcome(
    'Merged into SMS',
    LucideIcons.gitMerge,
    PillTone.neutral,
  );
  static const waitingForSms = Outcome(
    'Waiting for SMS',
    LucideIcons.hourglass,
    PillTone.neutral,
  );
  static const waitingForNetwork = Outcome(
    'Waiting for network',
    LucideIcons.cloudOff,
    PillTone.neutral,
  );
  static const ignored = Outcome('Ignored', LucideIcons.ban, PillTone.neutral);
  static const notSent = Outcome('Not sent', LucideIcons.circleAlert, PillTone.bad);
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
  'sms' => LucideIcons.messageSquare,
  'notification' => LucideIcons.bell,
  'n8n' => LucideIcons.mailPlus,
  'aa' => LucideIcons.landmark,
  _ => LucideIcons.notebookPen,
};

/// Row status line for a ledger transaction, as in "Received" / "Spent".
String ledgerStatus(String type) => switch (type) {
  'income' => 'Received',
  'expense' => 'Spent',
  'transfer' => 'Moved',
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

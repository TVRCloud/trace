import 'api/models.dart';
import 'api/overview_api.dart';
import 'dates.dart';
import 'money.dart';

/// What the transaction detail (the receipt) says. Mirrors `apps/web/src/features/transactions/utils/transaction-view.ts`
/// string for string (`test/receipt_text_test.dart` holds the web's fixtures), so the app and the web read the same.

/// The direction in words, so the amount never relies on colour alone.
String directionWord(String type) => switch (type) {
  'income' => 'Received',
  'transfer' => 'Moved',
  _ => 'Spent',
};

/// The account row's label: "Paid with" an expense, "Received in" an income; a transfer's two rows read "From" and "To".
String accountLabel(String type) => switch (type) {
  'income' => 'Received in',
  'transfer' => 'From',
  _ => 'Paid with',
};

/// The account row of an account that no longer exists.
const deletedAccountText = 'An account that was deleted';

/// The amount with its direction sign: "−₹250.00" spent (U+2212), "+₹250.00" received, a transfer unsigned.
String signedFigure(String type, int amount) {
  final sign = type == 'expense' ? minusSign : (type == 'income' ? '+' : '');
  return '$sign${formatPaise(amount)}';
}

/// What a screen reader hears for the amount, direction first: "Spent ₹250.00" (the web's `spokenFigure`).
String spokenFigure(String type, int amount) => '${directionWord(type)} ${formatPaise(amount)}';

/// "28 November", "28 November 2025" (the year when it is not this one), "Today", "Yesterday": the shared `dayLabel`.
String receiptDayLabel(String date, String today) {
  if (date == today) return 'Today';
  final d = DateTime.tryParse(date);
  final t = DateTime.tryParse(today);
  if (d == null || t == null) return date;
  if (DateTime.utc(d.year, d.month, d.day) == DateTime.utc(t.year, t.month, t.day - 1)) return 'Yesterday';
  const months = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];
  final base = '${d.day} ${months[d.month - 1]}';
  return d.year == t.year ? base : '$base ${d.year}';
}

/// When it happened: "Today, 2:32 pm", "Yesterday, 9:05 am", "28 November, 2:32 pm".
String whenText(String localDate, int occurredAt, String today, String? timeZone) =>
    '${receiptDayLabel(localDate, today)}, ${timeOfDay(occurredAt, timeZone)}';

/// Any moment, day first: "Today, 3:10 pm" (the last change).
String momentText(int atMs, String today, String? timeZone) =>
    '${receiptDayLabel(dayIn(atMs, timeZone), today)}, ${timeOfDay(atMs, timeZone)}';

/// Where the row came from: "Captured from SMS · HDFC", "Captured from a bank notification", "Added by you".
String sourceText(String source, {String? bank}) {
  final from = source == 'sms' ? 'SMS' : (source == 'notification' ? 'a bank notification' : null);
  if (from == null) return 'Added by you';
  return bank == null || bank.isEmpty ? 'Captured from $from' : 'Captured from $from · $bank';
}

/// The source row of the grouped list (label, value): ("Captured", "SMS · HDFC"), ("Captured", "Notification · HDFC"),
/// ("Added", "Added by you").
({String label, String value}) sourceRow(String source, {String? bank}) {
  final from = source == 'sms' ? 'SMS' : (source == 'notification' ? 'Notification' : null);
  if (from == null) return (label: 'Added', value: 'Added by you');
  return (label: 'Captured', value: bank != null && bank.isNotEmpty ? '$from · $bank' : from);
}

/// An account in one short line: "HDFC •• 2499" (bank and last digits), else its name with the digits when it has them.
String accountLine(String name, {String? bank, String? digits}) =>
    [if (bank != null && bank.isNotEmpty) bank else name, if (digits != null && digits.isNotEmpty) '•• $digits'].join(' ');

/// "₹4,211 on Food this month", from the Overview already in memory (no request of its own). Only for spending in the
/// Overview's month; null when there is nothing to say. [hidden] gives the masked figure (Hide balance).
String? categoryMonthText(
  Overview? overview,
  LedgerTransaction t,
  String? categoryName, {
  bool hidden = false,
}) {
  if (overview == null || t.type != 'expense' || t.categoryId == null || categoryName == null) return null;
  if (t.localDate.length < 7 || t.localDate.substring(0, 7) != overview.today.substring(0, 7)) return null;
  var spent = 0;
  for (final c in overview.byCategory) {
    if (c.categoryId == t.categoryId) spent = c.spent;
  }
  if (spent == 0) return null;
  return '${hidden ? hiddenMoney() : formatRupees(spent)} on $categoryName this month';
}

/// The short reference: the id's last 8 characters (its random part in a UUIDv7).
String shortReference(String id) {
  final s = id.replaceAll('-', '');
  return s.length <= 8 ? s : s.substring(s.length - 8);
}

/// Whether the row was changed after it was added (a minute's grace, so the first save's own write does not count).
bool wasEdited(LedgerTransaction t) => t.updatedAt - t.createdAt > 60000;

/// The review state beside the time while a captured payment waits (the Confirm button says what to do).
const waitingText = 'Waiting for review';

/// What "Add again" fills in the New entry sheet.
class EntryPreset {
  const EntryPreset({
    required this.type,
    required this.amount,
    this.accountId,
    this.toAccountId,
    this.categoryId,
    this.payee,
  });
  final String type;
  final int amount;
  final String? accountId;
  final String? toAccountId;
  final String? categoryId;
  final String? payee;
}

/// New entry preset to add the same thing again: type, amount, what it was for, the category and accounts. The date is
/// left to today. An archived account or category is left out, so the form falls back to its defaults.
EntryPreset duplicatePreset(
  LedgerTransaction t, {
  required Set<String> accountIds,
  required Set<String> categoryIds,
}) {
  String? account(String? id) => id != null && accountIds.contains(id) ? id : null;
  final transfer = t.type == 'transfer';
  final category = t.categoryId;
  return EntryPreset(
    type: t.type,
    amount: t.amount,
    accountId: account(t.accountId),
    toAccountId: transfer ? account(t.toAccountId) : null,
    categoryId: !transfer && category != null && categoryIds.contains(category) ? category : null,
    payee: t.payee,
  );
}

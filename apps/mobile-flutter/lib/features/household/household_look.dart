import '../../core/api/household_api.dart';
import '../../core/money.dart';

/// "Viewer" or "Editor".
String roleLabel(ShareRole role) =>
    role == ShareRole.editor ? 'Editor' : 'Viewer';

/// What a role lets the other person do, in plain words.
String roleExplain(ShareRole role) => role == ShareRole.editor
    ? 'Can see the accounts and add income and expenses to them. Cannot edit, delete or transfer.'
    : 'Can see the accounts and their transactions. Cannot change anything.';

/// The warning shown next to the budgets switch: a budget total counts the owner's spending across every account.
const budgetsWarning =
    'Budget totals include your spending from all your accounts, not only the ones you share. They will see those totals.';

/// The note the code sheet always carries.
const codeNote = 'Give this code to them yourself. It is not emailed.';

/// "2 accounts", "1 account".
String accountsLine(int count) =>
    '$count ${count == 1 ? 'account' : 'accounts'}';

/// An amount in the owner's currency, or dots when balances are hidden.
String sharedMoney(int minor, String currency, {required bool hidden}) =>
    hidden ? '••••' : formatMinor(minor, currency);

/// What a screen reader says for [sharedMoney].
String sharedSpoken(int minor, String currency, {required bool hidden}) =>
    hidden ? 'hidden' : spokenMinor(minor, currency);

final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

/// True when [text] looks like an email address. The server decides the rest.
bool looksLikeEmail(String text) =>
    text.trim().length <= 254 && _email.hasMatch(text.trim());

/// A code typed back from a message: spaces dropped (a pasted code may carry one), nothing else changed.
String cleanCode(String typed) => typed.replaceAll(RegExp(r'\s'), '');

/// A code read one character at a time, for a screen reader.
String spokenCode(String code) => code.split('').join(' ');

import 'realtime_dispatcher.dart';

/// What [resourcesForWrite] answers for an API write nobody mapped. The interceptor then refreshes everything (safe),
/// and `test/write_resources_test.dart` fails until the path is added to [_rules].
const unmappedWrite = '__unmapped__';

class _Rule {
  const _Rule(this.pattern, this.resources);
  final String pattern;
  final Set<String> resources;
}

// Paths use `{id}` for any one segment. The first rule that matches wins, so the narrow ones come first. An empty set
// means "this write changes no data the app shows" and is written down on purpose.
const _rules = <_Rule>[
  // Transactions: a create, an edit, a delete, a restore, a receipt.
  _Rule('/api/transactions', {Resource.transactions}),
  _Rule('/api/transactions/{id}', {Resource.transactions}),
  _Rule('/api/transactions/{id}/restore', {Resource.transactions}),
  _Rule('/api/transactions/{id}/receipt', {Resource.transactions}),
  // Review: confirming or removing a row changes the ledger; a capture resolved becomes a transaction.
  _Rule('/api/review/transactions/{id}/confirm', {Resource.transactions}),
  _Rule('/api/review/transactions/{id}/unconfirm', {Resource.transactions}),
  _Rule('/api/review/confirm-all', {Resource.transactions}),
  _Rule('/api/review/captures/{id}/resolve', {Resource.transactions}),
  _Rule('/api/review/captures/{id}', {Resource.transactions}),
  // Accounts, including the order.
  _Rule('/api/accounts', {Resource.accounts}),
  _Rule('/api/accounts/order', {Resource.accounts}),
  _Rule('/api/accounts/{id}', {Resource.accounts}),
  // Budgets.
  _Rule('/api/budgets', {Resource.budgets}),
  _Rule('/api/budgets/{id}', {Resource.budgets}),
  // Categories, and the plan's buckets (the plan reads them).
  _Rule('/api/categories', {Resource.categories}),
  _Rule('/api/categories/buckets', {Resource.categories, Resource.plan}),
  _Rule('/api/categories/{id}', {Resource.categories}),
  // Settings.
  _Rule('/api/settings', {Resource.settings}),
  // Recurring: paying a bill makes a transaction.
  _Rule('/api/recurring', {Resource.recurring}),
  _Rule('/api/recurring/{id}', {Resource.recurring}),
  _Rule('/api/recurring/{id}/post', {Resource.transactions, Resource.recurring}),
  _Rule('/api/recurring/{id}/skip', {Resource.recurring}),
  // Notifications: the notifier applies read, read-all and delete to its own list and the bell dot at once, so a
  // refresh would only send page 2 back to page 1 and reload Home per tap. The push preferences and the device
  // endpoint show nowhere.
  _Rule('/api/notifications/read-all', {}),
  _Rule('/api/notifications/settings', {}),
  _Rule('/api/notifications/endpoints', {}),
  _Rule('/api/notifications/endpoints/current', {}),
  _Rule('/api/notifications/{id}/read', {}),
  _Rule('/api/notifications/{id}', {}),
  // The plan has no write of its own today; its inputs are mapped above.
  _Rule('/api/plan', {Resource.plan}),
  // Captured bank messages.
  _Rule('/api/captures', {Resource.captures}),
  _Rule('/api/captures/{id}', {Resource.captures}),
  // Not data: sign-in and sign-out, password, the app update check.
  _Rule('/api/auth/{id}', {}),
  _Rule('/api/auth/{id}/{id}', {}),
  _Rule('/api/app/update', {}),
];

final _compiled = [
  for (final r in _rules)
    (
      RegExp('^${r.pattern.replaceAll('{id}', r'[^/]+')}\$'),
      r.resources,
    ),
];

/// Every path in the table with `{id}` kept, for the enforcement test.
List<String> get mappedWritePaths => [for (final r in _rules) r.pattern];

/// The one place that says what an API write changes. The interceptor on the API client calls this after every
/// successful write and refreshes what shows those resources; a path that is not listed answers `{unmappedWrite}`.
/// [path] may carry a query string and a trailing slash. [method] is the HTTP verb.
Set<String> resourcesForWrite(String method, String path) {
  if (method.toUpperCase() == 'GET') return const {};
  var p = path.split('?').first;
  if (p.length > 1 && p.endsWith('/')) p = p.substring(0, p.length - 1);
  for (final (re, resources) in _compiled) {
    if (re.hasMatch(p)) return resources;
  }
  return const {unmappedWrite};
}

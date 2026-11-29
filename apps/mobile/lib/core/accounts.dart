import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/accounts_api.dart';
import 'api/models.dart';
import 'providers.dart';

final accountsApiProvider = Provider<AccountsApi>(
  (ref) => AccountsApi(ref.watch(reviewApiProvider)),
);

/// Every account including archived ones, for the Accounts manager. The shared
/// [accountsProvider] (pickers, Home) is the live ones only.
final managedAccountsProvider = FutureProvider.autoDispose<List<Account>>(
  (ref) => ref.watch(accountsApiProvider).list(),
);

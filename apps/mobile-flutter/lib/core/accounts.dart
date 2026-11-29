import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/accounts_api.dart';
import 'providers.dart';

final accountsApiProvider = Provider<AccountsApi>((ref) => AccountsApi(ref.watch(reviewApiProvider)));

/// Every account including archived ones, for the Accounts manager. The shared
/// [accountsProvider] (pickers, Home) stays active accounts only.
final managedAccountsProvider = FutureProvider.autoDispose<List<ManagedAccount>>(
  (ref) => ref.watch(accountsApiProvider).list(),
);

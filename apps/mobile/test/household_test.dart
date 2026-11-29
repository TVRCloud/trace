import 'dart:async';

import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/household_api.dart';
import 'package:trace_money/core/household.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/secure_window.dart';
import 'package:trace_money/features/household/household_look.dart';
import 'package:trace_money/features/household/household_screen.dart';
import 'package:trace_money/features/household/shared_household_screen.dart';
import 'package:trace_money/theme/app_theme.dart';
import 'package:trace_money/shared/account_reset.dart';
import 'package:trace_money/shared/haptics.dart';
import 'package:trace_money/shared/widgets.dart' show RoundIconButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

const issuedCode = 'K7M2-9QXB';
const newCode = 'NEWC-0DE1';

/// A share as the tests write it down: every field either view needs. `ownedView` and `receivedView` cut it to what
/// the server really sends for each side (docs/api-contracts.md, Household sharing).
Map<String, Object?> shareDoc({
  String id = 's1',
  String status = 'active',
  String role = 'viewer',
  String ownerId = 'o1',
  String? ownerName = 'Asha Rao',
  String memberEmail = 'ravi@example.com',
  String? memberName = 'Ravi Rao',
  List<String> accountIds = const ['acc1', 'acc2'],
  bool budgets = false,
  int? count,
}) => {
  'id': id,
  'status': status,
  'role': role,
  'includeBudgets': budgets,
  'owner': {'id': ownerId, 'name': ownerName},
  'member': {'email': memberEmail, 'name': memberName},
  'accountIds': accountIds,
  'accountCount': count ?? accountIds.length,
};

/// What `GET shares` sends for a share you own: no owner, no count.
Map<String, Object?> ownedView(Map<String, Object?> doc) => {
  'id': doc['id'],
  'status': doc['status'],
  'role': doc['role'],
  'includeBudgets': doc['includeBudgets'],
  'accountIds': doc['accountIds'],
  'member': doc['member'],
  'inviteExpiresAt': null,
  'acceptedAt': null,
  'createdAt': '2026-10-20T10:00:00.000Z',
};

/// What it sends for a share you received: the owner, a count, and no ids until the share is active.
Map<String, Object?> receivedView(Map<String, Object?> doc) => {
  'id': doc['id'],
  'status': doc['status'],
  'role': doc['role'],
  'includeBudgets': doc['includeBudgets'],
  'owner': doc['owner'],
  'accountCount': doc['accountCount'],
  'accountIds': doc['status'] == 'active' ? doc['accountIds'] : <String>[],
  'inviteExpiresAt': null,
  'acceptedAt': null,
  'createdAt': '2026-10-20T10:00:00.000Z',
};

/// A ledger row as the server sends it: `account` and `transferTo` are account ids (null for an unshared side),
/// `addedBy` is `{id, name}` or null.
Map<String, Object?> txnDoc({
  String id = 't1',
  String type = 'expense',
  int amount = 45000,
  String category = 'groceries',
  String? description = 'Weekly shop',
  Map<String, Object?>? addedBy = const {'id': 'u2', 'name': 'Ravi Rao'},
  String? account = 'acc1',
  String? transferTo,
  String? date,
}) => {
  'id': id,
  'account': account,
  'transferTo': transferTo,
  'type': type,
  'amount': amount,
  'category': category,
  'subcategory': null,
  'description': description,
  'date': date ?? DateTime.now().toUtc().toIso8601String(),
  'addedBy': addedBy,
};

Map<String, Object?> sharedAccountsDoc({
  String role = 'viewer',
  bool budgets = false,
  String currency = 'INR',
}) => {
  'owner': {'id': 'o1', 'name': 'Asha Rao'},
  'role': role,
  'includeBudgets': budgets,
  'currency': currency,
  'accounts': [
    {
      'id': 'acc1',
      'name': 'Joint account',
      'type': 'bank',
      'balance': 12345600,
      'color': null,
      'icon': null,
    },
    {
      'id': 'acc2',
      'name': 'Household cash',
      'type': 'cash',
      'balance': 250000,
      'color': null,
      'icon': null,
    },
  ],
};

Map<String, Object?> summaryDoc({
  int balance = 12595600,
  int income = 8500000,
  int expense = 3100000,
}) => {
  'owner': {'id': 'o1', 'name': 'Asha Rao'},
  'currency': 'INR',
  'accountCount': 2,
  'balance': balance,
  'month': {'year': 2026, 'month': 10, 'income': income, 'expense': expense},
};

/// A small in-memory server for the sharing routes, shaped like the real one.
class FakeHousehold {
  FakeHousehold({
    List<Map<String, Object?>>? owned,
    List<Map<String, Object?>>? received,
  }) : owned = owned ?? [],
       received = received ?? [];
  final List<Map<String, Object?>> owned;
  final List<Map<String, Object?>> received;
  final calls = <({String method, String path, Object? body, String? key})>[];
  Object? failWith;
  Object? Function(String method, String path)? failOn;
  String role = 'viewer';
  bool budgets = false;
  String currency = 'INR';
  int ledgerCount = 2;
  final replays = <String, Map<String, Object?>>{};
  final replayedKeys = <String>{};

  /// Holds the invite POST until completed, to look at the sheet while it is on its way.
  Completer<void>? hold;

  /// Holds the new-code POST the same way.
  Completer<void>? holdCode;
  var _n = 100;

  Future<Object?> call(
    String method,
    String path, {
    Object? body,
    String? idempotencyKey,
  }) async {
    calls.add((method: method, path: path, body: body, key: idempotencyKey));
    if (method != 'GET') {
      expect(
        idempotencyKey,
        isNotNull,
        reason: 'every write carries an idempotency key: $method $path',
      );
    }
    final f = failOn?.call(method, path);
    if (f != null) throw f;
    final fail = failWith;
    if (fail != null) throw fail;
    final base = '/api/integrations/';
    final p = path.substring(base.length).split('?').first.split('/');
    final q = Uri.parse(path).queryParameters;
    switch ((method, p)) {
      case ('GET', ['shares']):
        return {
          'owned': [for (final s in owned) ownedView(s)],
          'received': [for (final s in received) receivedView(s)],
        };
      case ('POST', ['shares']):
        await hold?.future;
        final replay = replays[idempotencyKey];
        if (replay != null) return {'share': ownedView(replay)};
        final b = (body! as Map).cast<String, Object?>();
        final made = shareDoc(
          id: 'n${_n++}',
          status: 'pending',
          role: b['role']! as String,
          memberEmail: b['email']! as String,
          memberName: null,
          accountIds: (b['accountIds']! as List).cast<String>(),
          budgets: b['includeBudgets']! as bool,
        );
        replays[idempotencyKey!] = made;
        owned.add(made);
        return {'share': ownedView(made), 'code': issuedCode};
      case ('POST', ['shares', final id, 'code']):
        await holdCode?.future;
        // The server adds a code to the first answer only: a retry with the same key replays the share alone.
        final share = ownedView(owned.firstWhere((x) => x['id'] == id));
        if (!replayedKeys.add(idempotencyKey!)) return {'share': share};
        return {'share': share, 'code': newCode};
      case ('POST', ['shares', final id, 'accept']):
        if ((body! as Map)['code'] != issuedCode) {
          throw const ApiException(
            code: 'NOT_FOUND',
            message: 'Not found',
            status: 404,
          );
        }
        final s = received.firstWhere((x) => x['id'] == id);
        s['status'] = 'active';
        return {'share': receivedView(s)};
      case ('POST', ['shares', final id, 'decline']):
        received.removeWhere((x) => x['id'] == id);
        return {
          'share': {'id': id, 'status': 'declined'},
        };
      case ('PATCH', ['shares', final id]):
        final s = owned.firstWhere((x) => x['id'] == id);
        final b = (body! as Map).cast<String, Object?>();
        s['accountIds'] = b['accountIds'];
        s['accountCount'] = (b['accountIds']! as List).length;
        s['role'] = b['role'];
        s['includeBudgets'] = b['includeBudgets'];
        return {'share': ownedView(s)};
      case ('DELETE', ['shares', final id]):
        owned.removeWhere((x) => x['id'] == id);
        received.removeWhere((x) => x['id'] == id);
        return {'id': id, 'status': 'revoked'};
      case ('GET', ['shared', _, 'accounts']):
        return sharedAccountsDoc(
          role: role,
          budgets: budgets,
          currency: currency,
        );
      case ('GET', ['shared', _, 'summary']):
        return summaryDoc();
      case ('GET', ['shared', _, 'transactions']):
        final skip = int.parse(q['skip'] ?? '0');
        final limit = int.parse(q['limit'] ?? '50');
        final rows = [
          for (var i = 0; i < ledgerCount; i++)
            if (i == 1)
              // A transfer out of a shared account to one that is not shared: no counterparty.
              txnDoc(
                id: 't$i',
                type: 'transfer',
                category: 'transfer',
                description: null,
                transferTo: null,
                addedBy: const {'id': 'u1', 'name': 'Asha Rao'},
              )
            else if (i == 2)
              // A transfer between two shared accounts: both sides are named from the account list.
              txnDoc(
                id: 't$i',
                type: 'transfer',
                category: 'transfer',
                description: null,
                account: 'acc1',
                transferTo: 'acc2',
                addedBy: null,
              )
            else
              txnDoc(id: 't$i', description: 'Shop $i'),
        ];
        return {
          'currency': currency,
          'data': rows.skip(skip).take(limit).toList(),
          'total': rows.length,
          'skip': skip,
          'limit': limit,
        };
      case ('GET', ['shared', _, 'budgets']):
        if (!budgets) {
          throw const ApiException(
            code: 'NOT_FOUND',
            message: 'Not found',
            status: 404,
          );
        }
        return {
          'currency': currency,
          'month': 10,
          'year': 2026,
          'budgets': [
            {
              'id': 'b1',
              'category': 'food',
              'limitAmount': 2000000,
              'effectiveLimit': 2000000,
              'spent': 1500000,
              'rollover': false,
              'isActive': true,
            },
          ],
        };
      case ('POST', ['shared', _, 'transactions']):
        final b = (body! as Map).cast<String, Object?>();
        return {
          'transaction': {
            'id': 'new',
            'account': b['accountId'],
            'type': b['type'],
            'amount': b['amount'],
            'currency': currency,
            'category': b['category'],
            'description': b['description'],
            'note': b['note'],
            'date': b['date'],
            'addedBy': 'u2',
          },
        };
    }
    throw StateError('unexpected $method $path');
  }
}

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

Widget app(
  FakeHousehold server, {
  Widget screen = const HouseholdScreen(),
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool hidden = false,
  bool noAnimations = true,
  SecureWindow? secure,
}) => harness(
  screen: screen,
  brightness: brightness,
  textScale: scale,
  disableAnimations: noAnimations,
  native: FakeNative(),
  extra: [
    householdApiProvider.overrideWithValue(HouseholdApi(server.call)),
    if (secure != null) secureWindowProvider.overrideWithValue(secure),
    if (hidden) balanceHiddenProvider.overrideWith(_Hidden.new),
  ],
);

Future<void> afterSheetCloses(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pumpAndSettle();
}

class _RecordingSecure implements SecureWindow {
  final states = <bool>[];
  @override
  Future<void> set(bool on) async => states.add(on);
}

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));

void main() {
  setUp(() => Haptics.onPlay = (_) {});
  tearDown(() => Haptics.onPlay = null);

  group('models', () {
    Matcher badResponse() => throwsA(
      isA<ApiException>().having((e) => e.code, 'code', 'BAD_RESPONSE'),
    );

    test('a pending invite you own shows the typed email and no name', () {
      final s = HouseholdShare.owned(
        ownedView(
          shareDoc(
            status: 'pending',
            memberName: null,
            memberEmail: 'new@example.com',
          ),
        ),
      );
      expect(s.pending, isTrue);
      expect(
        (s.member.email, s.member.name, s.member.label),
        ('new@example.com', null, 'new@example.com'),
      );
      expect(s.accountIds, ['acc1', 'acc2']);
      expect((s.accountCount, s.role), (2, ShareRole.viewer));
    });

    test('a share you own can be expired, and an expired invite can still be given a new code', () {
      final s = HouseholdShare.owned(ownedView(shareDoc(status: 'expired')));
      expect(
        (s.status, s.pending, s.needsCode),
        (ShareStatus.expired, false, true),
      );
      expect(HouseholdShare.owned(ownedView(shareDoc())).needsCode, isFalse);
    });

    test('a received invite has the owner and a count, and no ids until it is active', () {
      final s = HouseholdShare.received(
        receivedView(shareDoc(status: 'pending', ownerName: null)),
      );
      expect(
        (s.owner.id, s.owner.name, s.owner.label),
        ('o1', null, 'Household'),
        reason: 'no name: a plain word',
      );
      expect(s.accountIds, isEmpty);
      expect(s.accountCount, 2);
    });

    test('owned and received are split into invites and households', () {
      final r = SharesResult.fromJson({
        'owned': [ownedView(shareDoc(id: 'a'))],
        'received': [
          receivedView(shareDoc(id: 'b', status: 'pending')),
          receivedView(shareDoc(id: 'c')),
        ],
      });
      expect(r.invites.map((s) => s.id), ['b']);
      expect(r.households.map((s) => s.id), ['c']);
      expect(r.invites.single.accountCount, 2);
      expect(r.isEmpty, isFalse);
      expect(
        SharesResult.fromJson({'owned': [], 'received': []}).isEmpty,
        isTrue,
      );
    });

    test('the first answer carries the code, a replay does not', () {
      final view = ownedView(shareDoc());
      expect(
        IssuedShare.fromJson({'share': view, 'code': issuedCode}).code,
        issuedCode,
      );
      expect(IssuedShare.fromJson({'share': view}).code, isNull);
    });

    test('shared accounts name an account by id, and never an id that is not shared', () {
      final a = SharedAccounts.fromJson(
        sharedAccountsDoc(role: 'editor', budgets: true, currency: 'USD'),
      );
      expect(
        (a.role, a.canAdd, a.includeBudgets, a.currency, a.accounts.length),
        (ShareRole.editor, true, true, 'USD', 2),
      );
      expect(a.nameOf('acc2'), 'Household cash');
      expect(a.nameOf('not-shared'), isNull);
      expect(a.nameOf(null), isNull);
    });

    test('a ledger row keeps ids, the adder\'s name, and a null for an unshared side', () {
      final t = SharedTransaction.fromJson(
        txnDoc(type: 'transfer', transferTo: null),
      );
      expect(
        (t.isTransfer, t.account, t.transferTo, t.addedBy),
        (true, 'acc1', null, 'Ravi Rao'),
      );
      expect(SharedTransaction.fromJson(txnDoc(addedBy: null)).addedBy, isNull);
      expect(
        SharedTransaction.fromJson(
          txnDoc(addedBy: const {'id': 'u', 'name': null}),
        ).addedBy,
        isNull,
      );
    });

    test('a page of the ledger reads `data` and `total`', () {
      final page = SharedPage.fromJson({
        'currency': 'INR',
        'data': [txnDoc(id: 'a'), txnDoc(id: 'b')],
        'total': 7,
        'skip': 0,
        'limit': 2,
      });
      expect(page.rows.map((r) => r.id).toList(), ['a', 'b']);
      expect(page.total, 7);
    });

    test('the summary reads the balance and the month', () {
      final s = SharedSummary.fromJson(
        summaryDoc(balance: 5, income: 3, expense: 2),
      );
      expect((s.balance, s.income, s.expense), (5, 3, 2));
    });

    test('a field the server must send but did not is a bad response, never a guess', () {
      final owned = ownedView(shareDoc());
      final received = receivedView(shareDoc());
      for (final bad in <void Function()>[
        () => HouseholdShare.owned({...owned, 'id': null}),
        () => HouseholdShare.owned({...owned, 'accountIds': null}),
        () => HouseholdShare.owned({...owned, 'member': null}),
        () => HouseholdShare.owned({
          ...owned,
          'member': {'name': 'x'},
        }),
        () => HouseholdShare.owned({...owned, 'includeBudgets': null}),
        () => HouseholdShare.owned({...owned, 'status': 'revoked'}),
        () => HouseholdShare.owned({...owned, 'status': 'accepted'}),
        () => HouseholdShare.received({...received, 'status': 'expired'}),
        () => HouseholdShare.received({...received, 'owner': null}),
        () => HouseholdShare.received({
          ...received,
          'owner': {'name': 'x'},
        }),
        () => HouseholdShare.received({...received, 'accountCount': null}),
        () => HouseholdShare.received({...received, '_id': 'x', 'id': null}),
        () => SharesResult.fromJson({'owned': []}),
        () => SharesResult.fromJson({'received': []}),
        () => SharesResult.fromJson('nope'),
        () => IssuedShare.fromJson({'code': issuedCode}),
        () => SharedAccount.fromJson({'id': 'x', 'name': 'n', 'balance': 1}),
        () =>
            SharedAccounts.fromJson({...sharedAccountsDoc(), 'currency': null}),
        () =>
            SharedAccounts.fromJson({...sharedAccountsDoc(), 'accounts': null}),
        () => SharedAccounts.fromJson({
          ...sharedAccountsDoc(),
          'includeBudgets': null,
        }),
        () => SharedTransaction.fromJson({...txnDoc(), 'type': null}),
        () => SharedTransaction.fromJson({...txnDoc(), 'category': null}),
        () => SharedTransaction.fromJson({...txnDoc(), 'amount': 'a'}),
        () => SharedTransaction.fromJson({...txnDoc(), 'date': 'nope'}),
        () => SharedPage.fromJson({'transactions': [], 'total': 0}),
        () => SharedPage.fromJson({'data': [], 'total': null}),
        () => SharedPage.fromJson([txnDoc()]),
        () => SharedSummary.fromJson({'income': 1, 'expense': 2, 'balance': 1}),
        () => SharedSummary.fromJson({...summaryDoc(), 'balance': null}),
      ]) {
        expect(bad, badResponse());
      }
    });
  });

  group('look', () {
    test('error words', () {
      String of(ApiException e) => householdMessage(e);
      expect(
        of(const ApiException(code: 'NOT_FOUND', message: 'x', status: 404)),
        'This invite or share is not available.',
      );
      expect(
        of(const ApiException(code: 'HTTP', message: '', status: 404)),
        contains('Update the server'),
      );
      expect(
        of(const ApiException(code: 'FORBIDDEN', message: '', status: 403)),
        contains('editor access'),
      );
      expect(
        of(
          const ApiException(
            code: 'CONFLICT',
            message: '',
            status: 409,
            reason: 'ALREADY_SHARED',
          ),
        ),
        contains('already share with that address'),
      );
      expect(
        of(
          const ApiException(
            code: 'CONFLICT',
            message: '',
            status: 409,
            reason: 'LIMIT_REACHED',
          ),
        ),
        contains('limit'),
      );
      expect(
        of(
          const ApiException(
            code: 'RATE_LIMITED',
            message: '',
            status: 429,
            retryAfterSeconds: 600,
          ),
        ),
        'Too many tries. Try again in 10 minutes.',
      );
      expect(
        of(const ApiException(code: 'RATE_LIMITED', message: '', status: 429)),
        contains('a few minutes'),
      );
      expect(
        householdMessage(StateError('x')),
        'Something went wrong. Try again.',
      );
    });

    test('helpers', () {
      expect(looksLikeEmail('a@b.co'), isTrue);
      expect(looksLikeEmail('a@b'), isFalse);
      expect(cleanCode(' K7M2 9QXB\n'), 'K7M29QXB');
      expect(accountsLine(1), '1 account');
      expect(accountsLine(2), '2 accounts');
      expect(sharedMoney(12345, 'USD', hidden: false), r'$123.45');
      expect(sharedMoney(12345, 'USD', hidden: true), '••••');
    });
  });

  group('api', () {
    test('every call goes to its route with its body and key', () async {
      final s = FakeHousehold(
        owned: [shareDoc(status: 'pending')],
        received: [shareDoc(id: 'r1', status: 'pending')],
      );
      final api = HouseholdApi(s.call);
      await api.shares();
      await api.invite(
        email: 'a@b.co',
        accountIds: ['acc1'],
        role: ShareRole.editor,
        includeBudgets: true,
        idempotencyKey: 'k1',
      );
      await api.newCode('s1', idempotencyKey: 'k2');
      await api.accept('r1', issuedCode, idempotencyKey: 'k3');
      await api.update(
        's1',
        accountIds: ['acc2'],
        role: ShareRole.viewer,
        includeBudgets: false,
        idempotencyKey: 'k4',
      );
      await api.decline('r1', idempotencyKey: 'k5').catchError((_) {});
      await api.remove('s1', idempotencyKey: 'k6');
      await api.accounts('o1');
      await api.summary('o1');
      await api.transactions('o1', skip: 50, limit: 50, accountId: 'acc1');
      await api.addTransaction(
        'o1',
        accountId: 'acc1',
        type: 'expense',
        amount: 500,
        category: 'food',
        date: DateTime.utc(2026, 10, 25),
        idempotencyKey: 'k7',
      );
      final seen = [
        for (final c in s.calls)
          '${c.method} ${c.path.replaceFirst('/api/integrations/', '')}',
      ];
      expect(seen, [
        'GET shares',
        'POST shares',
        'POST shares/s1/code',
        'POST shares/r1/accept',
        'PATCH shares/s1',
        'POST shares/r1/decline',
        'DELETE shares/s1',
        'GET shared/o1/accounts',
        'GET shared/o1/summary',
        'GET shared/o1/transactions?skip=50&limit=50&accountId=acc1',
        'POST shared/o1/transactions',
      ]);
      expect(s.calls[1].body, {
        'email': 'a@b.co',
        'accountIds': ['acc1'],
        'role': 'editor',
        'includeBudgets': true,
      });
      expect(s.calls[3].body, {'code': issuedCode});
      expect(s.calls.last.body, {
        'accountId': 'acc1',
        'type': 'expense',
        'amount': 500,
        'category': 'food',
        'date': '2026-10-25T00:00:00.000Z',
      });
    });
  });

  group('providers', () {
    test('an invite hands back its code once and a replay has none', () async {
      final s = FakeHousehold();
      final c = ProviderContainer(
        overrides: [
          householdApiProvider.overrideWithValue(HouseholdApi(s.call)),
        ],
      );
      addTearDown(c.dispose);
      c.listen(householdProvider, (_, _) {});
      await c.read(householdProvider.future);
      final n = c.read(householdProvider.notifier);
      final first = await n.invite(
        email: 'a@b.co',
        accountIds: ['acc1'],
        role: ShareRole.viewer,
        includeBudgets: false,
        key: 'same',
      );
      expect(first.code, issuedCode);
      expect(
        c.read(shareCodeProvider),
        isNull,
        reason: 'the notifier never holds a code: only a sheet that is still there to show it does',
      );
      final replay = await n.invite(
        email: 'a@b.co',
        accountIds: ['acc1'],
        role: ShareRole.viewer,
        includeBudgets: false,
        key: 'same',
      );
      expect(
        replay.code,
        isNull,
        reason: 'the app says there is no code, never an old one',
      );
      expect(
        c.read(householdProvider).requireValue.owned,
        hasLength(1),
        reason: 'the replay did not make a second share',
      );
    });

    test('the code is never written to preferences', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final s = FakeHousehold();
      final c = ProviderContainer(
        overrides: [
          householdApiProvider.overrideWithValue(HouseholdApi(s.call)),
          prefsProvider.overrideWithValue(prefs),
        ],
      );
      addTearDown(c.dispose);
      c.listen(householdProvider, (_, _) {});
      await c.read(householdProvider.future);
      await c
          .read(householdProvider.notifier)
          .invite(
            email: 'a@b.co',
            accountIds: ['acc1'],
            role: ShareRole.viewer,
            includeBudgets: false,
          );
      for (final k in prefs.getKeys()) {
        expect('${prefs.get(k)}', isNot(contains(issuedCode)), reason: k);
      }
      expect(
        ShareCode(shareId: 's', email: 'a@b.co', code: issuedCode).toString(),
        isNot(contains(issuedCode)),
      );
    });

    test('a failed refresh keeps what is on screen', () async {
      final s = FakeHousehold(owned: [shareDoc()]);
      final c = ProviderContainer(
        overrides: [
          householdApiProvider.overrideWithValue(HouseholdApi(s.call)),
        ],
      );
      addTearDown(c.dispose);
      c.listen(householdProvider, (_, _) {});
      await c.read(householdProvider.future);
      s.failWith = const ApiException(code: 'NETWORK', message: '');
      await c.read(householdProvider.notifier).refresh();
      expect(c.read(householdProvider).requireValue.owned, hasLength(1));
    });

    test(
      'the ledger pages 50 at a time and stops when a page is short',
      () async {
        final s = FakeHousehold()..ledgerCount = 70;
        final c = ProviderContainer(
          overrides: [
            householdApiProvider.overrideWithValue(HouseholdApi(s.call)),
          ],
        );
        addTearDown(c.dispose);
        c.listen(sharedLedgerProvider('o1'), (_, _) {});
        final first = await c.read(sharedLedgerProvider('o1').future);
        expect((first.rows.length, first.hasMore), (50, true));
        await c.read(sharedLedgerProvider('o1').notifier).more();
        final all = c.read(sharedLedgerProvider('o1')).requireValue;
        expect((all.rows.length, all.hasMore), (70, false));
        expect(s.calls.last.path, contains('skip=50'));
      },
    );
  });

  group('Household screen', () {
    testWidgets('empty: an invitation to share', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(app(FakeHousehold()));
      await tester.pumpAndSettle();
      expect(find.text('Share with someone you trust'), findsOneWidget);
      expect(find.text('Invite someone'), findsWidgets);
    });

    testWidgets('lists invites for you, households and what you share', (
      tester,
    ) async {
      usePhone(tester);
      final s = FakeHousehold(
        owned: [
          shareDoc(
            id: 'o-a',
            status: 'pending',
            memberEmail: 'new@example.com',
            memberName: null,
            accountIds: const ['acc1'],
          ),
          shareDoc(
            id: 'o-b',
            memberName: 'Ravi Rao',
            role: 'editor',
            budgets: true,
          ),
        ],
        received: [
          shareDoc(
            id: 'r-a',
            status: 'pending',
            ownerName: 'Meera Nair',
            ownerId: 'o2',
            accountIds: const [],
          ).also((m) => m['accountCount'] = 3),
          shareDoc(id: 'r-b'),
        ],
      );
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.text('Meera Nair'), findsOneWidget);
      expect(find.text('3 accounts, viewer'), findsOneWidget);
      expect(find.text('Asha Rao'), findsOneWidget);
      expect(
        find.text('new@example.com'),
        findsOneWidget,
        reason: 'a pending invite shows the typed email',
      );
      expect(find.text('Waiting'), findsOneWidget);
      expect(find.text('Ravi Rao'), findsOneWidget);
      expect(find.text('2 accounts, editor, with budgets'), findsOneWidget);
    });

    testWidgets('an older server says to update it and nothing else', (
      tester,
    ) async {
      usePhone(tester);
      final s = FakeHousehold()
        ..failWith = const ApiException(
          code: 'BAD_RESPONSE',
          message: '',
          status: 404,
        );
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.textContaining('Update the server'), findsOneWidget);
      expect(find.byTooltip('Invite someone'), findsOneWidget);
      final plus = tester.widget<RoundIconButton>(
        find.byWidgetPredicate(
          (w) => w is RoundIconButton && w.tooltip == 'Invite someone',
        ),
      );
      expect(
        plus.onPressed,
        isNull,
        reason: 'cannot invite on a server without the routes',
      );
    });

    testWidgets('a failure offers Try again', (tester) async {
      usePhone(tester);
      final s = FakeHousehold()
        ..failWith = const ApiException(
          code: 'INTERNAL_ERROR',
          message: '',
          status: 500,
        );
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsOneWidget);
      s.failWith = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Share with someone you trust'), findsOneWidget);
    });

    testWidgets(
      'invite: pick an account, create it, the code shows once with Copy, and is gone when closed',
      (tester) async {
        usePhone(tester, logical: const Size(400, 900));
        final s = FakeHousehold();
        String? copied;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copied = (call.arguments as Map)['text'] as String?;
            }
            if (call.method == 'Clipboard.getData') return {'text': copied};
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Invite someone'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Create invite'));
        await tester.pumpAndSettle();
        expect(
          find.text('Type the email they use for this app'),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(const ValueKey('invite-email')),
          'ravi@example.com',
        );
        await tester.tap(find.text('Create invite'));
        await tester.pumpAndSettle();
        expect(find.text('Pick at least one account to share'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('pick-acc1')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Editor'));
        await tester.pumpAndSettle();
        expect(find.textContaining('add income and expenses'), findsOneWidget);
        expect(
          find.textContaining('spending from all your accounts'),
          findsOneWidget,
          reason: 'the budgets warning is always there',
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey('invite-budgets')),
        );
        await tester.tap(find.byKey(const ValueKey('invite-budgets')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Create invite'));
        await afterSheetCloses(tester);

        final post = s.calls.firstWhere((c) => c.method == 'POST');
        expect(post.body, {
          'email': 'ravi@example.com',
          'accountIds': ['acc1'],
          'role': 'editor',
          'includeBudgets': true,
        });
        expect(find.byKey(const ValueKey('invite-code')), findsOneWidget);
        expect(find.text(issuedCode), findsOneWidget);
        expect(find.text(codeNote), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('copy-code')));
        await tester.pumpAndSettle();
        expect(copied, issuedCode);
        expect(find.text('Copied'), findsOneWidget);

        final c = containerOf(tester);
        expect(c.read(shareCodeProvider)?.code, issuedCode);
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(
          c.read(shareCodeProvider),
          isNull,
          reason: 'the code is dropped when the sheet closes',
        );
        expect(
          copied,
          '',
          reason: 'the copied code is taken off the clipboard',
        );
        expect(find.text(issuedCode), findsNothing);
        expect(find.text('ravi@example.com'), findsOneWidget);
      },
    );

    testWidgets(
      'a retry of a failed invite keeps its key, and a replay without a code says to make a new one',
      (tester) async {
        usePhone(tester, logical: const Size(400, 900));
        final s = FakeHousehold();
        var failed = false;
        s.failOn = (m, p) {
          if (m == 'POST' && p.endsWith('/shares') && !failed) {
            failed = true;
            return const ApiException(code: 'NETWORK', message: '');
          }
          return null;
        };
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Invite someone'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('invite-email')),
          'ravi@example.com',
        );
        await tester.tap(find.byKey(const ValueKey('pick-acc1')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Create invite'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining("Couldn't reach the server"),
          findsOneWidget,
        );
        await tester.tap(find.text('Create invite'));
        await afterSheetCloses(tester);
        final keys = [
          for (final c in s.calls)
            if (c.method == 'POST') c.key,
        ];
        expect(keys, hasLength(2));
        expect(keys.first, keys.last, reason: 'same action, same key');
        expect(find.text(issuedCode), findsOneWidget);

        // The server saw the first request after all: the same key now replays without the code.
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        final c = containerOf(tester);
        c
            .read(shareCodeProvider.notifier)
            .show(const ShareCode(shareId: 'n100', email: 'ravi@example.com'));
        await tester.tap(find.text('ravi@example.com'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('action-code')));
        await tester.pumpAndSettle();
        expect(
          find.text(newCode),
          findsOneWidget,
          reason: 'a new code replaces the lost one',
        );
      },
    );

    testWidgets('the code sheet with no code explains and offers a new one', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(400, 900));
      final s = FakeHousehold(
        owned: [
          shareDoc(
            id: 's1',
            status: 'pending',
            memberName: null,
            memberEmail: 'ravi@example.com',
          ),
        ],
      );
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      // As after a replayed answer: the share exists, the code does not.
      await tester.tap(find.text('ravi@example.com'));
      await tester.pumpAndSettle();
      expect(find.text('New invite code'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('action-code')));
      await tester.pumpAndSettle();
      final post = s.calls.last;
      expect(
        (post.method, post.path),
        ('POST', '/api/integrations/shares/s1/code'),
      );
      expect(find.text(newCode), findsOneWidget);
    });

    testWidgets('change access sends the new picks, stop sharing asks first', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(400, 900));
      final s = FakeHousehold(owned: [shareDoc(id: 's1')]);
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ravi Rao'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('action-edit')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('pick-acc2')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save access'));
      await afterSheetCloses(tester);
      final patch = s.calls.firstWhere((c) => c.method == 'PATCH');
      expect(patch.body, {
        'accountIds': ['acc1'],
        'role': 'viewer',
        'includeBudgets': false,
      });
      expect(find.text('1 account, viewer'), findsOneWidget);

      await tester.tap(find.text('Ravi Rao'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('action-stop')));
      await tester.pumpAndSettle();
      expect(find.textContaining('lose access'), findsOneWidget);
      expect(s.calls.where((c) => c.method == 'DELETE'), isEmpty);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(s.calls.where((c) => c.method == 'DELETE'), isEmpty);
      await tester.tap(find.text('Ravi Rao'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('action-stop')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Stop sharing').last);
      await tester.pumpAndSettle();
      expect(s.calls.where((c) => c.method == 'DELETE'), hasLength(1));
      expect(find.text('Share with someone you trust'), findsOneWidget);
    });

    testWidgets(
      'accepting needs the code: a wrong one says the invite is not available',
      (tester) async {
        usePhone(tester, logical: const Size(400, 900));
        final s = FakeHousehold(
          received: [
            shareDoc(
              id: 'r1',
              status: 'pending',
              ownerName: 'Meera Nair',
              ownerId: 'o2',
            ),
          ],
        );
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Meera Nair'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Join'));
        await tester.pumpAndSettle();
        expect(find.text('Type the code the owner gave you'), findsOneWidget);
        await tester.enterText(
          find.byKey(const ValueKey('accept-code')),
          'WRONG',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Join'));
        await tester.pumpAndSettle();
        expect(
          find.text('This invite or share is not available.'),
          findsOneWidget,
        );
        await tester.enterText(
          find.byKey(const ValueKey('accept-code')),
          ' $issuedCode ',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Join'));
        await afterSheetCloses(tester);
        expect(find.text('You joined Meera Nair'), findsOneWidget);
        expect(find.text('Shared with you'), findsOneWidget);
      },
    );

    testWidgets('too many wrong codes says when to try again', (tester) async {
      usePhone(tester, logical: const Size(400, 900));
      final s = FakeHousehold(
        received: [shareDoc(id: 'r1', status: 'pending')],
      );
      s.failOn = (m, p) => p.endsWith('/accept')
          ? const ApiException(
              code: 'RATE_LIMITED',
              message: '',
              status: 429,
              retryAfterSeconds: 540,
              reason: 'RATE_LIMITED',
            )
          : null;
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Asha Rao'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('accept-code')), 'X');
      await tester.tap(find.widgetWithText(FilledButton, 'Join'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.text('Too many wrong codes. Try again in 9:00.'),
        findsOneWidget,
      );
      FilledButton join() => tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Join'),
      );
      TextField field() =>
          tester.widget<TextField>(find.byKey(const ValueKey('accept-code')));
      expect(
        join().onPressed,
        isNull,
        reason: 'Join stays off until the wait is over',
      );
      expect(field().enabled, isFalse);
      final calls = s.calls.length;

      await tester.pump(const Duration(seconds: 60));
      expect(
        find.text('Too many wrong codes. Try again in 8:00.'),
        findsOneWidget,
        reason: 'the wait counts down',
      );
      expect(s.calls.length, calls, reason: 'nothing is sent while it waits');

      await tester.pump(const Duration(seconds: 481));
      await tester.pump();
      expect(find.textContaining('Too many wrong codes'), findsNothing);
      expect(join().onPressed, isNotNull);
      expect(field().enabled, isTrue);
    });

    testWidgets('declining needs no code', (tester) async {
      usePhone(tester, logical: const Size(400, 900));
      final s = FakeHousehold(
        received: [shareDoc(id: 'r1', status: 'pending')],
      );
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Asha Rao'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('decline-invite')));
      await tester.pumpAndSettle();
      final d = s.calls.firstWhere((c) => c.path.endsWith('/decline'));
      expect(d.body, isEmpty);
      expect(find.text('Invite declined'), findsOneWidget);
    });

    testWidgets(
      'a share that is full or already made names the limit in words',
      (tester) async {
        usePhone(tester, logical: const Size(400, 900));
        final s = FakeHousehold()
          ..failOn = (m, p) => m == 'POST'
              ? const ApiException(
                  code: 'CONFLICT',
                  message: '',
                  status: 409,
                  reason: 'LIMIT_REACHED',
                )
              : null;
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Invite someone'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('invite-email')),
          'ravi@example.com',
        );
        await tester.tap(find.byKey(const ValueKey('pick-acc1')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Create invite'));
        await tester.pumpAndSettle();
        expect(find.textContaining('sharing limit'), findsOneWidget);
      },
    );
  });

  group('Shared household screen', () {
    Widget screen(
      FakeHousehold s, {
      bool hidden = false,
      Brightness b = Brightness.light,
      double scale = 1,
    }) => app(
      s,
      screen: const SharedHouseholdScreen(ownerId: 'o1'),
      hidden: hidden,
      brightness: b,
      scale: scale,
    );

    testWidgets(
      'shows the balance, accounts and who added each row, in the owner currency',
      (tester) async {
        usePhone(tester, logical: const Size(400, 1600));
        final s = FakeHousehold(received: [shareDoc()]);
        await tester.pumpWidget(screen(s));
        await tester.pumpAndSettle();
        expect(find.text('Asha Rao'), findsWidgets);
        expect(find.text('Viewer'), findsOneWidget);
        expect(find.text('₹1,25,956.00'), findsOneWidget);
        expect(find.text('Joint account'), findsOneWidget);
        expect(find.text('₹1,23,456.00'), findsOneWidget);
        expect(find.text('Shop 0'), findsOneWidget);
        expect(find.textContaining('added by Ravi Rao'), findsOneWidget);
        expect(
          find.text('Transfer'),
          findsOneWidget,
          reason: 'the unshared side of a transfer is not named',
        );
        expect(
          find.byTooltip('Add a transaction'),
          findsNothing,
          reason: 'a viewer cannot add',
        );
        expect(find.text('Budgets this month'), findsNothing);
        expect(s.calls.where((c) => c.path.contains('/budgets')), isEmpty);
      },
    );

    testWidgets('amounts follow the owner currency, not the phone base', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(400, 1600));
      final s = FakeHousehold(received: [shareDoc()])..currency = 'USD';
      await tester.pumpWidget(screen(s));
      await tester.pumpAndSettle();
      expect(find.text(r'$123,456.00'), findsOneWidget);
    });

    testWidgets('hide balance masks every amount here too', (tester) async {
      usePhone(tester, logical: const Size(400, 1600));
      final s = FakeHousehold(received: [shareDoc()])..budgets = true;
      await tester.pumpWidget(screen(s, hidden: true));
      await tester.pumpAndSettle();
      expect(find.textContaining('₹'), findsNothing);
      expect(find.text('••••'), findsWidgets);
    });

    testWidgets(
      'budgets show when the share includes them, with the warning about totals',
      (tester) async {
        usePhone(tester, logical: const Size(400, 1800));
        final s = FakeHousehold(received: [shareDoc(budgets: true)])
          ..budgets = true;
        await tester.pumpWidget(screen(s));
        await tester.pumpAndSettle();
        expect(find.text('Budgets this month'), findsOneWidget);
        expect(find.text('Food'), findsOneWidget);
        expect(find.text('₹5,000.00 left'), findsOneWidget);
        expect(
          find.textContaining('count all of their spending'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'an editor adds an expense with a key, in the owner currency, and the lists reload',
      (tester) async {
        usePhone(tester, logical: const Size(400, 1600));
        final s = FakeHousehold(received: [shareDoc(role: 'editor')])
          ..role = 'editor';
        await tester.pumpWidget(screen(s));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Add a transaction'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add expense'));
        await tester.pumpAndSettle();
        expect(find.text('Type an amount above zero'), findsOneWidget);
        await tester.enterText(
          find.byKey(const ValueKey('shared-amount')),
          '250.5',
        );
        await tester.tap(find.text('Add expense'));
        await tester.pumpAndSettle();
        expect(find.text('Pick a category'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('cat-food')));
        await tester.tap(find.text('Add expense'));
        await afterSheetCloses(tester);
        final post = s.calls.lastWhere((c) => c.method == 'POST');
        expect(post.path, '/api/integrations/shared/o1/transactions');
        expect(post.key, isNotNull);
        final body = (post.body! as Map).cast<String, Object?>();
        expect(
          (body['accountId'], body['type'], body['amount'], body['category']),
          ('acc1', 'expense', 25050, 'food'),
        );
        expect(body.containsKey('description'), isFalse);
        expect(find.text('Added'), findsOneWidget);
        expect(
          s.calls
              .where((c) => c.method == 'GET' && c.path.contains('/summary'))
              .length,
          2,
        );
      },
    );

    testWidgets('a viewer who is refused is told to ask for editor access', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(400, 1600));
      final s = FakeHousehold(received: [shareDoc(role: 'editor')])
        ..role = 'editor';
      s.failOn = (m, p) => m == 'POST'
          ? const ApiException(code: 'FORBIDDEN', message: '', status: 403)
          : null;
      await tester.pumpWidget(screen(s));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add a transaction'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('shared-amount')), '10');
      await tester.tap(find.byKey(const ValueKey('cat-food')));
      await tester.tap(find.text('Add expense'));
      await tester.pumpAndSettle();
      expect(find.textContaining('editor access'), findsOneWidget);
    });

    testWidgets('a 404 is one neutral message with no hint why', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(400, 900));
      final s = FakeHousehold()
        ..failWith = const ApiException(
          code: 'NOT_FOUND',
          message: 'Not found',
          status: 404,
        );
      await tester.pumpWidget(screen(s));
      await tester.pumpAndSettle();
      expect(
        find.text('This invite or share is not available.'),
        findsOneWidget,
      );
      expect(find.text('Not available'), findsOneWidget);
    });

    testWidgets('an older server says to update it', (tester) async {
      usePhone(tester, logical: const Size(400, 900));
      final s = FakeHousehold()
        ..failWith = const ApiException(
          code: 'BAD_RESPONSE',
          message: '',
          status: 404,
        );
      await tester.pumpWidget(screen(s));
      await tester.pumpAndSettle();
      expect(find.textContaining('Update the server'), findsOneWidget);
    });

    testWidgets('leaving asks first, then removes the share', (tester) async {
      usePhone(tester, logical: const Size(400, 1600));
      final s = FakeHousehold(received: [shareDoc(id: 'r1')]);
      await tester.pumpWidget(screen(s));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Leave this household'));
      await tester.tap(find.text('Leave this household'));
      await tester.pumpAndSettle();
      expect(find.byWidgetPredicate((w) => w is AlertDialog), findsOneWidget);
      expect(s.calls.where((c) => c.method == 'DELETE'), isEmpty);
      await tester.tap(find.text('Leave').last);
      await tester.pumpAndSettle();
      expect(
        s.calls.where((c) => c.method == 'DELETE').single.path,
        '/api/integrations/shares/r1',
      );
    });

    testWidgets('pull down loads it again; there is no realtime', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(400, 1600));
      final s = FakeHousehold(received: [shareDoc()]);
      await tester.pumpWidget(screen(s));
      await tester.pumpAndSettle();
      final before = s.calls.where((c) => c.path.endsWith('/accounts')).length;
      await tester.fling(
        find.byType(Scrollable).first,
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();
      expect(
        s.calls.where((c) => c.path.endsWith('/accounts')).length,
        greaterThan(before),
      );
    });
  });

  group('real shapes and retries', () {
    testWidgets(
      'account ids are shown as the account names, and an unshared side is never named',
      (tester) async {
        usePhone(tester, logical: const Size(400, 1800));
        final s = FakeHousehold(received: [shareDoc()])..ledgerCount = 3;
        await tester.pumpWidget(
          app(s, screen: const SharedHouseholdScreen(ownerId: 'o1')),
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Joint account, '),
          findsWidgets,
          reason: 'the id acc1 became its name',
        );
        expect(
          find.textContaining('acc1'),
          findsNothing,
          reason: 'no raw id on screen',
        );
        expect(find.textContaining('acc2'), findsNothing);
        expect(
          find.text('Transfer to Household cash'),
          findsOneWidget,
          reason: 'a shared destination is named from the list',
        );
        expect(
          find.text('Transfer'),
          findsOneWidget,
          reason: 'an unshared destination is not',
        );
        expect(find.textContaining('added by Ravi Rao'), findsWidgets);
        expect(find.textContaining('added by Asha Rao'), findsOneWidget);
      },
    );

    test('more rows are asked for from the total, and stop at it', () async {
      final s = FakeHousehold()..ledgerCount = 50;
      final c = ProviderContainer(
        overrides: [
          householdApiProvider.overrideWithValue(HouseholdApi(s.call)),
        ],
      );
      addTearDown(c.dispose);
      c.listen(sharedLedgerProvider('o1'), (_, _) {});
      final first = await c.read(sharedLedgerProvider('o1').future);
      expect(
        (first.rows.length, first.total, first.hasMore),
        (50, 50, false),
        reason: 'a full page that is also the last',
      );
      await c.read(sharedLedgerProvider('o1').notifier).more();
      expect(
        s.calls.where((x) => x.path.contains('/transactions')).length,
        1,
        reason: 'nothing more to ask for',
      );
    });

    test('a retry after a dropped connection keeps its key, an answer ends the action', () async {
      final keys = ActionKeys();
      final seen = <String>[];
      Future<void> run({ApiException? fail}) => keys.run('stop', (key) async {
        seen.add(key);
        if (fail != null) throw fail;
      });
      await expectLater(
        run(
          fail: const ApiException(code: 'NETWORK', message: ''),
        ),
        throwsA(isA<ApiException>()),
      );
      await run();
      expect(seen[1], seen[0], reason: 'the retry reuses the key');
      await run();
      expect(
        seen[2],
        isNot(seen[0]),
        reason: 'a finished action starts the next one fresh',
      );
      await expectLater(
        run(
          fail: const ApiException(code: 'NOT_FOUND', message: '', status: 404),
        ),
        throwsA(isA<ApiException>()),
      );
      await run();
      expect(
        seen[4],
        isNot(seen[3]),
        reason: 'a server answer, even a refusal, ends the action',
      );
    });

    test('a server error or a still-running first try keeps the key for the retry', () async {
      final keys = ActionKeys();
      final seen = <String>[];
      Future<void> run(ApiException? fail) => keys.run('leave', (key) async {
        seen.add(key);
        if (fail != null) throw fail;
      });
      await expectLater(
        run(const ApiException(code: 'INTERNAL_ERROR', message: '', status: 503)),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        run(const ApiException(code: 'IDEMPOTENCY_CONFLICT', message: '', status: 409)),
        throwsA(isA<ApiException>()),
      );
      await run(null);
      expect(seen[1], seen[0], reason: 'a 5xx keeps the key');
      expect(seen[2], seen[0], reason: 'a conflict while the first try runs keeps the key');
    });

    testWidgets(
      'stopping a share again after a dropped connection sends the same key',
      (tester) async {
        usePhone(tester, logical: const Size(400, 900));
        final s = FakeHousehold(owned: [shareDoc(id: 's1')]);
        var dropped = false;
        s.failOn = (m, p) {
          if (m == 'DELETE' && !dropped) {
            dropped = true;
            return const ApiException(code: 'NETWORK', message: '');
          }
          return null;
        };
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        for (var i = 0; i < 2; i++) {
          await tester.tap(find.text('Ravi Rao'));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('action-stop')));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Stop sharing').last);
          await tester.pumpAndSettle();
        }
        final keys = [
          for (final c in s.calls)
            if (c.method == 'DELETE') c.key,
        ];
        expect(keys, hasLength(2));
        expect(keys.first, keys.last);
      },
    );

    test('a shared budget row takes its month and year from the answer, and sends no threshold of its own', () async {
      final s = FakeHousehold()..budgets = true;
      final list = await HouseholdApi(s.call)
          .budgets('o1', month: 10, year: 2026);
      expect(
        (
          list.single.month,
          list.single.year,
          list.single.category,
          list.single.limit,
          list.single.spent,
        ),
        (10, 2026, 'food', 2000000, 1500000),
      );
    });

    test('a role the server does not know is a bad response', () {
      expect(
        () => HouseholdShare.owned({...ownedView(shareDoc()), 'role': 'owner'}),
        throwsA(isA<ApiException>()),
      );
    });

    testWidgets('a transfer in from an unshared account reads as in', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(400, 900));
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            body: SharedTxnRow(
              row: SharedTransaction.fromJson(
                txnDoc(
                  type: 'transfer',
                  account: null,
                  transferTo: 'acc2',
                  addedBy: null,
                ),
              ),
              currency: 'INR',
              hidden: false,
              transferName: 'Household cash',
            ),
          ),
        ),
      );
      expect(find.text('Transfer in'), findsOneWidget);
    });

    testWidgets('while a join is on its way the sheet cannot be dismissed', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(400, 900));
      final gate = Completer<void>();
      final s = FakeHousehold(
        received: [shareDoc(id: 'r1', status: 'pending')],
      );
      final api = HouseholdApi((m, p, {body, idempotencyKey}) async {
        if (p.endsWith('/accept')) await gate.future;
        return s.call(m, p, body: body, idempotencyKey: idempotencyKey);
      });
      await tester.pumpWidget(
        harness(
          screen: const HouseholdScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [householdApiProvider.overrideWithValue(api)],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Asha Rao'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('accept-code')),
        issuedCode,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Join'));
      await tester.pump();
      // A drag down is not a back press: it must not close the sheet either.
      await tester.fling(
        find.byKey(const ValueKey('accept-code')),
        const Offset(0, 500),
        2000,
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.byKey(const ValueKey('accept-code')),
        findsOneWidget,
        reason: 'a drag did nothing mid-join',
      );
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.byKey(const ValueKey('accept-code')),
        findsOneWidget,
        reason: 'back did nothing mid-join',
      );
      gate.complete();
      await afterSheetCloses(tester);
      expect(find.byKey(const ValueKey('accept-code')), findsNothing);
    });

    testWidgets(
      'a new code is asked for with a fresh key each time, so a retry never lands on a codeless replay',
      (tester) async {
        usePhone(tester, logical: const Size(400, 900));
        final s = FakeHousehold(
          owned: [shareDoc(id: 's1', status: 'pending', memberName: null)],
        );
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        await tester.tap(find.text('ravi@example.com'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('action-code')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('new-code')));
        await tester.pumpAndSettle();
        final keys = [
          for (final c in s.calls)
            if (c.path.endsWith('/code')) c.key,
        ];
        expect(keys, hasLength(2));
        expect(keys.first, isNot(keys.last));
        expect(find.text(newCode), findsOneWidget);
      },
    );

    test('a new code replayed with the same key has no code', () async {
      final s = FakeHousehold(
        owned: [shareDoc(id: 's1', status: 'pending')],
      );
      final c = ProviderContainer(
        overrides: [
          householdApiProvider.overrideWithValue(HouseholdApi(s.call)),
        ],
      );
      addTearDown(c.dispose);
      c.listen(householdProvider, (_, _) {});
      final share = (await c.read(householdProvider.future)).owned.single;
      final n = c.read(householdProvider.notifier);
      expect((await n.newCode(share, key: 'k')).code, newCode);
      expect(
        (await n.newCode(share, key: 'k')).code,
        isNull,
        reason: 'the server never repeats a code',
      );
    });

    testWidgets(
      'a generic rate limit says to wait without claiming wrong codes, and does not lock Join',
      (tester) async {
        usePhone(tester, logical: const Size(400, 900));
        final s = FakeHousehold(
          received: [shareDoc(id: 'r1', status: 'pending')],
        );
        s.failOn = (m, p) => p.endsWith('/accept')
            ? const ApiException(
                code: 'RATE_LIMITED',
                message: '',
                status: 429,
                retryAfterSeconds: 540,
              )
            : null;
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Asha Rao'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const ValueKey('accept-code')), 'X');
        await tester.tap(find.widgetWithText(FilledButton, 'Join'));
        await tester.pumpAndSettle();
        expect(
          find.text('Too many tries. Try again in 9 minutes.'),
          findsOneWidget,
        );
        expect(find.textContaining('wrong codes'), findsNothing);
        expect(
          tester
              .widget<FilledButton>(find.widgetWithText(FilledButton, 'Join'))
              .onPressed,
          isNotNull,
        );
      },
    );

    testWidgets(
      'dragging the code sheet down while a new code is made does not close it',
      (tester) async {
        usePhone(tester, logical: const Size(400, 900));
        final s = FakeHousehold(
          owned: [shareDoc(id: 's1', status: 'pending', memberName: null)],
        );
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        await tester.tap(find.text('ravi@example.com'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('action-code')));
        await tester.pumpAndSettle();
        s.holdCode = Completer<void>();
        await tester.tap(find.byKey(const ValueKey('new-code')));
        await tester.pump();
        await tester.fling(
          find.text('Invite code'),
          const Offset(0, 500),
          2000,
        );
        await tester.pump(const Duration(milliseconds: 500));
        expect(
          find.text('Invite code'),
          findsOneWidget,
          reason: 'the sheet stayed',
        );
        await tester.binding.handlePopRoute();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Invite code'), findsOneWidget);
        s.holdCode!.complete();
        await tester.pumpAndSettle();
        expect(
          find.text(newCode),
          findsOneWidget,
          reason: 'the new code is on screen',
        );
      },
    );

    test(
      'an account with no balance counts as zero, and other fields stay strict',
      () {
        final a = SharedAccount.fromJson({
          'id': 'a',
          'name': 'n',
          'type': 'bank',
        });
        expect(a.balance, 0);
        expect(
          SharedAccount.fromJson({
            'id': 'a',
            'name': 'n',
            'type': 'bank',
            'balance': null,
          }).balance,
          0,
        );
        expect(
          () => SharedAccount.fromJson({
            'id': 'a',
            'name': 'n',
            'type': 'bank',
            'balance': 'x',
          }),
          throwsA(isA<ApiException>()),
        );
        expect(
          () => SharedAccount.fromJson({'id': 'a', 'name': 'n', 'balance': 1}),
          throwsA(isA<ApiException>()),
        );
      },
    );

    test('action keys belong to the account: they outlive a screen and go on Disconnect', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final first = c.read(actionKeysProvider);
      expect(identical(c.read(actionKeysProvider), first), isTrue);
      c.invalidate(actionKeysProvider);
      expect(identical(c.read(actionKeysProvider), first), isFalse);
    });

    testWidgets('an expired invite says so and can be given a new code', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(400, 900));
      final s = FakeHousehold(
        owned: [shareDoc(id: 's1', status: 'expired', memberName: null)],
      );
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.text('Expired'), findsOneWidget);
      await tester.tap(find.text('ravi@example.com'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('action-code')), findsOneWidget);
    });

    testWidgets('while an invite is on its way the sheet cannot be dismissed', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(400, 900));
      final s = FakeHousehold()..hold = Completer<void>();
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Invite someone'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('invite-email')),
        'ravi@example.com',
      );
      await tester.tap(find.byKey(const ValueKey('pick-acc1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create invite'));
      await tester.pump();
      await tester.binding.handlePopRoute();
      // The button's spinner never settles while the request is held.
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.byKey(const ValueKey('invite-email')),
        findsOneWidget,
        reason: 'back did nothing',
      );
      expect(
        findDialog,
        findsNothing,
        reason: 'and it did not offer to discard',
      );
      s.hold!.complete();
      await afterSheetCloses(tester);
      expect(
        find.text(issuedCode),
        findsOneWidget,
        reason: 'the code arrived and is shown',
      );
    });

    testWidgets(
      'the window stays out of screenshots while the code is on show',
      (tester) async {
        usePhone(tester, logical: const Size(400, 900));
        final secure = _RecordingSecure();
        await tester.pumpWidget(app(FakeHousehold(), secure: secure));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Invite someone'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('invite-email')),
          'ravi@example.com',
        );
        await tester.tap(find.byKey(const ValueKey('pick-acc1')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Create invite'));
        await afterSheetCloses(tester);
        expect(secure.states, [true]);
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(secure.states, [true, false]);
      },
    );

    testWidgets('an amount over the limit is told apart from no amount', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(400, 1600));
      final s = FakeHousehold(received: [shareDoc(role: 'editor')])
        ..role = 'editor';
      await tester.pumpWidget(
        app(s, screen: const SharedHouseholdScreen(ownerId: 'o1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add a transaction'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('shared-amount')),
        '999999999999',
      );
      await tester.tap(find.byKey(const ValueKey('cat-food')));
      await tester.tap(find.text('Add expense'));
      await tester.pumpAndSettle();
      expect(find.text('That amount is too large'), findsOneWidget);
      expect(find.text('Type an amount above zero'), findsNothing);
    });
  });

  group('Disconnect', () {
    testWidgets('drops shared data and the invite code held in memory', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(400, 1600));
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final s = FakeHousehold(received: [shareDoc()]);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...defaultOverrides(FakeNative()),
            householdApiProvider.overrideWithValue(HouseholdApi(s.call)),
            prefsProvider.overrideWithValue(prefs),
          ],
          retry: (_, _) => null,
          child: Consumer(
            builder: (context, ref, _) {
              ref.watch(householdProvider);
              ref.watch(sharedAccountsProvider('o1'));
              ref.watch(sharedSummaryProvider('o1'));
              ref.watch(sharedLedgerProvider('o1'));
              ref.watch(shareCodeProvider);
              return MaterialApp(
                home: TextButton(
                  onPressed: () =>
                      resetAccountData(ProviderScope.containerOf(context)),
                  child: const Text('reset'),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      final c = ProviderScope.containerOf(tester.element(find.text('reset')));
      c
          .read(shareCodeProvider.notifier)
          .show(
            const ShareCode(shareId: 's', email: 'a@b.co', code: issuedCode),
          );
      final loads = s.calls.where((x) => x.method == 'GET').length;
      expect(loads, 4);
      await tester.tap(find.text('reset'));
      await tester.pumpAndSettle();
      expect(
        c.read(shareCodeProvider),
        isNull,
        reason: 'the invite code is gone',
      );
      expect(
        s.calls.where((x) => x.method == 'GET').length,
        8,
        reason: 'everything shared loads again for the next account',
      );
    });
  });

  group('layout', () {
    for (final (b, scale) in variants) {
      testWidgets('household overview fits at ${scale}x ${b.name}', (
        tester,
      ) async {
        usePhone(tester);
        final s = FakeHousehold(
          owned: [
            shareDoc(
              id: 'o-a',
              status: 'pending',
              memberEmail: 'a.very.long.email.address@example-domain.com',
              memberName: null,
            ),
            shareDoc(id: 'o-b', budgets: true, role: 'editor'),
          ],
          received: [
            shareDoc(
              id: 'r-a',
              status: 'pending',
              ownerName: 'Meera Nair',
              ownerId: 'o2',
            ),
            shareDoc(id: 'r-b'),
          ],
        );
        await tester.pumpWidget(app(s, brightness: b, scale: scale));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });

      testWidgets('shared household fits at ${scale}x ${b.name}', (
        tester,
      ) async {
        usePhone(tester);
        final s =
            FakeHousehold(received: [shareDoc(budgets: true, role: 'editor')])
              ..budgets = true
              ..role = 'editor';
        await tester.pumpWidget(
          app(
            s,
            screen: const SharedHouseholdScreen(ownerId: 'o1'),
            brightness: b,
            scale: scale,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });

      testWidgets('invite and code sheets fit at ${scale}x ${b.name}', (
        tester,
      ) async {
        usePhone(tester);
        final s = FakeHousehold();
        await tester.pumpWidget(app(s, brightness: b, scale: scale));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Invite someone'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.enterText(
          find.byKey(const ValueKey('invite-email')),
          'ravi@example.com',
        );
        await tester.ensureVisible(find.byKey(const ValueKey('pick-acc1')));
        await tester.tap(find.byKey(const ValueKey('pick-acc1')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Create invite'));
        await afterSheetCloses(tester);
        expect(find.text(issuedCode), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}

extension _Also<T> on T {
  T also(void Function(T) f) {
    f(this);
    return this;
  }
}

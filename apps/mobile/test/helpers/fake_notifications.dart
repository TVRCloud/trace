import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/notifications_api.dart';

/// `{id, kind, title, body, link, data, createdAt, readAt}` as `GET /api/notifications` answers one row.
Map<String, dynamic> notificationJson({
  String id = 'n1',
  String kind = 'bill_due',
  String title = 'Rent is due tomorrow',
  String body = 'Tap to add it or skip it.',
  String link = '/recurring',
  Map<String, dynamic>? data = const {'amount': 1500000},
  int createdAt = 1795000000000,
  int? readAt,
}) => {
  'id': id,
  'kind': kind,
  'title': title,
  'body': body,
  'link': link,
  'data': data,
  'createdAt': createdAt,
  'readAt': readAt,
};

/// A scripted inbox: pages by cursor, switches with a version, and a log of what was asked. Nothing touches the network.
class FakeNotificationsApi implements NotificationsApi {
  FakeNotificationsApi({
    List<List<Map<String, dynamic>>>? pages,
    this.unread = false,
    Map<String, bool>? enabled,
    this.updatedAt = 0,
    this.quietStart = NotificationSettings.defaultQuietStart,
    this.quietEnd = NotificationSettings.defaultQuietEnd,
    this.showAmounts = false,
  }) : pages = pages ?? [[]],
       enabled = enabled ?? {for (final k in notificationKinds) k: true};

  /// Page i is returned for cursor `p$i` (the first for no cursor); every page but the last has a next cursor.
  final List<List<Map<String, dynamic>>> pages;
  bool unread;
  final Map<String, bool> enabled;
  int updatedAt;
  int quietStart;
  int quietEnd;
  bool showAmounts;

  /// Set to make every call of that name throw it: `list`, `markRead`, `markAll`, `delete`, `settings`, `update`, `register`, `unregister`, `test`.
  final Map<String, Object> failures = {};

  /// What was called, in order: `list:<cursor>`, `read:<id>`, `readAll`, `delete:<id>`, `update:<kind>=<value>@<base>`, `register:<token>|<label>`, `unregister`, `test`.
  final List<String> calls = [];

  /// Throws once (the first matching call) rather than on every call.
  final Set<String> failOnce = {};

  void _maybeFail(String name) {
    final e = failures[name];
    if (e != null) {
      if (failOnce.remove(name)) failures.remove(name);
      throw e;
    }
  }

  @override
  Future<NotificationPage> list({String? cursor}) async {
    calls.add('list:${cursor ?? ''}');
    _maybeFail('list');
    final i = cursor == null ? 0 : int.parse(cursor.substring(1));
    return NotificationPage.fromJson({'items': pages[i], 'nextCursor': i + 1 < pages.length ? 'p${i + 1}' : null});
  }

  @override
  Future<bool> hasUnread() async => unread;

  @override
  Future<AppNotification> markRead(String id) async {
    calls.add('read:$id');
    _maybeFail('markRead');
    for (final p in pages) {
      for (final n in p) {
        if (n['id'] == id) n['readAt'] = 1795000009999;
      }
    }
    unread = pages.any((p) => p.any((n) => n['readAt'] == null));
    return AppNotification.fromJson(pages.expand((p) => p).firstWhere((n) => n['id'] == id));
  }

  @override
  Future<void> markAllRead() async {
    calls.add('readAll');
    _maybeFail('markAll');
    for (final p in pages) {
      for (final n in p) {
        n['readAt'] ??= 1795000009999;
      }
    }
    unread = false;
  }

  @override
  Future<void> delete(String id) async {
    calls.add('delete:$id');
    _maybeFail('delete');
    for (final p in pages) {
      p.removeWhere((n) => n['id'] == id);
    }
    unread = pages.any((p) => p.any((n) => n['readAt'] == null));
  }

  @override
  Future<NotificationSettings> settings() async {
    _maybeFail('settings');
    return NotificationSettings(
      enabled: Map.of(enabled),
      updatedAt: updatedAt,
      quietStart: quietStart,
      quietEnd: quietEnd,
      showAmounts: showAmounts,
    );
  }

  @override
  Future<NotificationSettings> updateSettings(
    Map<String, bool>? changes, {
    int? quietStart,
    int? quietEnd,
    bool? showAmounts,
    int? baseUpdatedAt,
  }) async {
    final parts = [
      ...?changes?.entries.map((e) => '${e.key}=${e.value}'),
      if (quietStart != null) 'quietStart=$quietStart',
      if (quietEnd != null) 'quietEnd=$quietEnd',
      if (showAmounts != null) 'showAmounts=$showAmounts',
    ];
    calls.add('update:${parts.join(',')}@${baseUpdatedAt ?? 0}');
    _maybeFail('update');
    if (changes != null) enabled.addAll(changes);
    this.quietStart = quietStart ?? this.quietStart;
    this.quietEnd = quietEnd ?? this.quietEnd;
    this.showAmounts = showAmounts ?? this.showAmounts;
    updatedAt += 1000;
    return NotificationSettings(
      enabled: Map.of(enabled),
      updatedAt: updatedAt,
      quietStart: this.quietStart,
      quietEnd: this.quietEnd,
      showAmounts: this.showAmounts,
    );
  }

  @override
  Future<void> registerEndpoint(String token, String label) async {
    calls.add('register:$token|$label');
    _maybeFail('register');
  }

  @override
  Future<void> unregisterCurrent() async {
    calls.add('unregister');
    _maybeFail('unregister');
  }

  @override
  Future<void> sendTest() async {
    calls.add('test');
    _maybeFail('test');
  }
}

/// A 409 with the settings as another device left them.
ApiException settingsConflict() => const ApiException(
  code: 'CONFLICT',
  message: 'Changed',
  status: 409,
  details: {
    'current': {'updatedAt': 5000},
  },
);

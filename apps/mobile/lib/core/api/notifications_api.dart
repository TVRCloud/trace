// Notifications (ADR 0038): the inbox, its settings and this phone's push registration (`/api/notifications`). Plain
// Dart. Amounts live in `data` as integer paise; `title` and `body` never hold one.
import 'api_error.dart';
import 'review_api.dart';

/// The kinds the server makes, as it names them (`NOTIFICATION_KINDS`). A kind this build does not know is kept as it
/// is and shown with its title and body only.
const notificationKinds = ['bill_due', 'budget_near', 'budget_over', 'review_digest', 'weekly_recap', 'announcement'];

Map<String, dynamic> _map(Object? v) {
  if (v is Map<String, dynamic>) return v;
  if (v is Map) return v.cast<String, dynamic>();
  throw const ApiException(code: 'BAD_RESPONSE', message: '');
}

/// One inbox row.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.link,
    required this.data,
    required this.createdAt,
    required this.readAt,
  });

  factory AppNotification.fromJson(Object? json) {
    final m = _map(json);
    final id = m['id'];
    final title = m['title'];
    final createdAt = m['createdAt'];
    if (id is! String || title is! String || createdAt is! num) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final data = m['data'];
    final readAt = m['readAt'];
    return AppNotification(
      id: id,
      kind: m['kind'] is String ? m['kind'] as String : '',
      title: title,
      body: m['body'] is String ? m['body'] as String : '',
      link: m['link'] is String ? m['link'] as String : '',
      data: data is Map ? data.cast<String, dynamic>() : null,
      createdAt: createdAt.toInt(),
      readAt: readAt is num ? readAt.toInt() : null,
    );
  }

  final String id;
  final String kind;
  final String title;
  final String body;

  /// An app route the tap opens; see [notificationRoute].
  final String link;
  final Map<String, dynamic>? data;

  /// Unix ms.
  final int createdAt;

  /// Unix ms when read; null while unread.
  final int? readAt;

  bool get unread => readAt == null;

  AppNotification asRead(int at) => AppNotification(
    id: id,
    kind: kind,
    title: title,
    body: body,
    link: link,
    data: data,
    createdAt: createdAt,
    readAt: readAt ?? at,
  );
}

/// One page of the inbox, newest first.
class NotificationPage {
  const NotificationPage({required this.items, required this.nextCursor});

  factory NotificationPage.fromJson(Object? json) {
    final m = _map(json);
    final items = m['items'];
    if (items is! List) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    final next = m['nextCursor'];
    return NotificationPage(
      items: [for (final i in items) AppNotification.fromJson(i)],
      nextCursor: next is String && next.isNotEmpty ? next : null,
    );
  }

  final List<AppNotification> items;
  final String? nextCursor;
}

/// The settings (`GET` and `PATCH /api/notifications/settings`): the switches, quiet hours (minutes after midnight in the
/// person's time zone, used by push) and whether a push may show amounts.
class NotificationSettings {
  const NotificationSettings({
    required this.enabled,
    required this.updatedAt,
    this.quietStart = defaultQuietStart,
    this.quietEnd = defaultQuietEnd,
    this.showAmounts = false,
  });

  factory NotificationSettings.fromJson(Object? json) {
    final m = _map(json);
    final e = m['enabled'];
    final enabled = e is Map ? e : const {};
    int minute(Object? v, int fallback) => v is num && v >= 0 && v < 1440 ? v.toInt() : fallback;
    return NotificationSettings(
      enabled: {for (final k in notificationKinds) k: enabled[k] != false},
      updatedAt: m['updatedAt'] is num ? (m['updatedAt'] as num).toInt() : 0,
      quietStart: minute(m['quietStart'], defaultQuietStart),
      quietEnd: minute(m['quietEnd'], defaultQuietEnd),
      showAmounts: m['showAmounts'] == true,
    );
  }

  /// 22:00 and 08:00, the server's defaults.
  static const defaultQuietStart = 22 * 60;
  static const defaultQuietEnd = 8 * 60;

  final Map<String, bool> enabled;

  /// Unix ms of the last change, 0 before the first save: sent as `X-Base-Updated-At` on the next edit.
  final int updatedAt;

  /// Quiet hours: a push waits until they end. Minutes after midnight.
  final int quietStart;
  final int quietEnd;

  /// Whether a push may carry amounts (they then pass through Google's servers).
  final bool showAmounts;

  bool on(String kind) => enabled[kind] ?? true;
}

/// Where a tap on a notification goes: the server sends a web route, the app maps it to its own screen. Unknown goes
/// to Home.
String notificationRoute(String link) => switch (link) {
  '/recurring' => '/plan/recurring',
  '/plan' => '/plan',
  '/review' => '/review',
  '/weekly-review' => '/weekly-review',
  '/notifications' => '/notifications',
  // Messages from Trace (announcements) name any screen the web has.
  '/' => '/home',
  '/transactions' => '/activity',
  '/accounts' => '/accounts',
  '/settings' => '/settings',
  _ => '/home',
};

/// The routes that are tabs (opened with `go`); every other route is pushed over them.
const notificationTabRoutes = {'/home', '/plan', '/activity', '/accounts'};

/// The second line with amounts, the same words as the web (`notificationDetail` in
/// `packages/shared/src/notifications.ts`, pinned by `notifications-golden.json`). Null when the kind has none or the
/// data is not what the server wrote. [format] turns paise into text (so Hide balance can mask it).
String? notificationDetail(String kind, Map<String, dynamic>? data, String Function(int paise) format) {
  int? n(String key) => data?[key] is num ? (data![key] as num).toInt() : null;
  int atLeast0(int v) => v < 0 ? 0 : v;
  switch (kind) {
    case 'bill_due':
      final amount = n('amount');
      return amount == null ? null : '${format(amount)} due';
    case 'budget_near':
    case 'budget_over':
      final spent = n('spent');
      final limit = n('limit');
      if (spent == null || limit == null) return null;
      return kind == 'budget_over'
          ? 'Over by ${format(atLeast0(spent - limit))} this month'
          : '${format(atLeast0(limit - spent))} left of ${format(limit)}';
    case 'weekly_recap':
      final spent = n('spent');
      return spent == null ? null : 'You spent ${format(spent)}';
  }
  return null;
}

/// `/api/notifications`.
class NotificationsApi {
  const NotificationsApi(this._api);
  final ReviewApi _api;

  Future<NotificationPage> list({String? cursor}) async => NotificationPage.fromJson(
    await _api.getJson('/api/notifications${cursor == null ? '' : '?cursor=${Uri.encodeQueryComponent(cursor)}'}'),
  );

  Future<bool> hasUnread() async => _map(await _api.getJson('/api/notifications/unread'))['hasUnread'] == true;

  Future<AppNotification> markRead(String id) async =>
      AppNotification.fromJson(await _api.write('POST', '/api/notifications/$id/read'));

  Future<void> markAllRead() async {
    await _api.write('POST', '/api/notifications/read-all');
  }

  /// A notification already gone counts as deleted.
  Future<void> delete(String id) async {
    try {
      await _api.write('DELETE', '/api/notifications/$id');
    } on ApiException catch (e) {
      if (e.code != 'NOT_FOUND') rethrow;
    }
  }

  Future<NotificationSettings> settings() async =>
      NotificationSettings.fromJson(await _api.getJson('/api/notifications/settings'));

  /// Changes the switches ([enabled]), quiet hours or "show amounts". [baseUpdatedAt] is the settings' `updatedAt` when
  /// they were read (ADR 0032): a 409 `CONFLICT` with `current` when they changed on another device since.
  Future<NotificationSettings> updateSettings(
    Map<String, bool>? enabled, {
    int? quietStart,
    int? quietEnd,
    bool? showAmounts,
    int? baseUpdatedAt,
  }) async => NotificationSettings.fromJson(
    await _api.write(
      'PATCH',
      '/api/notifications/settings',
      body: {
        'enabled': ?enabled,
        'quietStart': ?quietStart,
        'quietEnd': ?quietEnd,
        'showAmounts': ?showAmounts,
      },
      // The server answers `updatedAt` 0 for the default (never saved) settings, and those are loaded from it, so 0
      // is a real base here and is sent (it matches the default row).
      headers: baseUpdatedAt == 0 ? {ReviewApi.baseHeader: '0'} : ReviewApi.baseHeaders(baseUpdatedAt),
    ),
  );

  /// `PUT /endpoints`: registers this phone's Firebase token for the signed-in session ([label] is the phone's model).
  Future<void> registerEndpoint(String token, String label) async {
    await _api.write('PUT', '/api/notifications/endpoints', body: {'kind': 'fcm', 'token': token, 'label': label});
  }

  /// `DELETE /endpoints/current`: removes this session's registration (the server treats a repeat as done).
  Future<void> unregisterCurrent() async {
    await _api.write('DELETE', '/api/notifications/endpoints/current');
  }

  /// `POST /test`: sends a test push to this phone. `PUSH_NOT_CONFIGURED` (503) when the server has no FCM keys.
  Future<void> sendTest() async {
    await _api.write('POST', '/api/notifications/test');
  }
}

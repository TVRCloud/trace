import 'api_error.dart';
import 'goals_api.dart' show ApiCall;

/// What kind of alert the server raised. Anything it adds later lands on
/// [other] and still shows, with a plain icon.
enum NotificationKind {
  budget,
  goal,
  loan,
  creditDue,
  creditOverdue,
  emi,
  transaction,
  system,

  /// The weekly review nudge: a `system` alert whose `meta.kind` is
  /// `weekly_review`.
  weekly,

  /// An unusual-spending alert: a `system` alert whose `meta.kind` is `anomaly`. Opens the alerts inbox.
  anomaly,
  other,
}

NotificationKind kindOf(String type) => switch (type) {
  'budget_alert' => NotificationKind.budget,
  'goal_reached' => NotificationKind.goal,
  'loan_due' => NotificationKind.loan,
  'credit_due' => NotificationKind.creditDue,
  'credit_overdue' => NotificationKind.creditOverdue,
  'emi_due' => NotificationKind.emi,
  'transaction' => NotificationKind.transaction,
  'system' => NotificationKind.system,
  _ => NotificationKind.other,
};

/// One row of the inbox from `GET /api/integrations/notifications`.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.isRead,
    required this.createdAt,
    this.metaKind,
  });

  final String id;
  final String type;
  final String title;
  final String body;
  final bool isRead;
  final DateTime createdAt;

  /// What the server says this alert is about (`meta.kind`), when it does.
  final String? metaKind;

  NotificationKind get kind => switch (metaKind) {
    'weekly_review' => NotificationKind.weekly,
    'anomaly' => NotificationKind.anomaly,
    _ => kindOf(type),
  };

  AppNotification withRead(bool read) => AppNotification(
    id: id,
    type: type,
    title: title,
    body: body,
    isRead: read,
    createdAt: createdAt,
    metaKind: metaKind,
  );

  /// Throws [ApiException] `BAD_RESPONSE` for a row that is not a notification.
  factory AppNotification.fromJson(Object? json) {
    if (json is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final id = json['_id'] ?? json['id'];
    final created = json['createdAt'];
    if (id is! String || json['title'] is! String) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final body = json['body'];
    return AppNotification(
      id: id,
      type: json['type'] is String ? json['type'] as String : 'system',
      title: json['title'] as String,
      body: body is String ? body : '',
      isRead: json['isRead'] == true,
      metaKind: json['meta'] is Map && (json['meta'] as Map)['kind'] is String ? (json['meta'] as Map)['kind'] as String : null,
      createdAt:
          (created is String ? DateTime.tryParse(created) : null)?.toLocal() ??
          DateTime.now(),
    );
  }
}

/// A page of the inbox plus the counts the server sends with it.
class NotificationsPage {
  const NotificationsPage({
    required this.items,
    required this.total,
    required this.unreadCount,
  });
  final List<AppNotification> items;

  /// Notifications the server holds (all pages).
  final int total;
  final int unreadCount;

  bool get hasMore => items.length < total;

  NotificationsPage copyWith({
    List<AppNotification>? items,
    int? total,
    int? unreadCount,
  }) => NotificationsPage(
    items: items ?? this.items,
    total: total ?? this.total,
    unreadCount: unreadCount ?? this.unreadCount,
  );

  factory NotificationsPage.fromJson(Object? json) {
    if (json is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final items = json['items'];
    if (items is! List) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final list = [for (final e in items) AppNotification.fromJson(e)];
    final total = json['total'];
    final unread = json['unreadCount'];
    return NotificationsPage(
      items: list,
      total: total is num ? total.toInt() : list.length,
      unreadCount: unread is num
          ? unread.toInt()
          : list.where((n) => !n.isRead).length,
    );
  }
}

/// The inbox: list, mark one read or unread, mark all read. Server routes:
/// GET `/api/integrations/notifications`, PATCH `.../{id}`, POST
/// `.../read-all`. There is no delete from the app.
class NotificationsApi {
  NotificationsApi(this._call);
  final ApiCall _call;

  static const _base = '/api/integrations/notifications';

  /// Newest first. An older server without these routes answers 404, which
  /// the caller shows as "update the server".
  Future<NotificationsPage> list({int skip = 0, int limit = 30}) async {
    final data = await _call('GET', '$_base?skip=$skip&limit=$limit');
    return NotificationsPage.fromJson(data);
  }

  Future<void> setRead(String id, bool read, {String? idempotencyKey}) async {
    await _call(
      'PATCH',
      '$_base/$id',
      body: {'isRead': read},
      idempotencyKey: idempotencyKey,
    );
  }

  Future<void> readAll({String? idempotencyKey}) async {
    await _call('POST', '$_base/read-all', idempotencyKey: idempotencyKey);
  }
}

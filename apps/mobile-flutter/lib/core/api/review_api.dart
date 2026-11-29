import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'api_error.dart';
import 'idempotency.dart';
import '../offload.dart';
import '../update_models.dart';
import 'models.dart';

/// Where the per-request credentials come from: the native side in the app,
/// a fixed pair while verifying a key on the Connect screen, a fake in tests.
abstract class AuthSource {
  /// Returns (baseUrl, "Bearer ...") or null when not connected.
  Future<({String baseUrl, String authorization})?> header();
}

class FixedAuth implements AuthSource {
  FixedAuth(this.baseUrl, String apiKey) : _auth = 'Bearer $apiKey';
  final String baseUrl;
  final String _auth;
  @override
  Future<({String baseUrl, String authorization})?> header() async => (baseUrl: baseUrl, authorization: _auth);
}

const _reviewReasons = {
  'wrong_amount',
  'wrong_type',
  'wrong_account',
  'wrong_date',
  'wrong_category',
  'wrong_merchant',
  'duplicate',
  'not_a_transaction',
  'other',
};

/// Typed client for /api/integrations/{summary,accounts,transactions,review/...}.
/// Every mutation sends an Idempotency-Key (required by the backend).
class ReviewApi {
  ReviewApi({required this._auth, Dio? dio, String Function()? idempotencyKeys})
      : _dio = dio ?? Dio(),
        _newKey = idempotencyKeys ?? newIdempotencyKey {
    _dio.options
      ..connectTimeout = const Duration(seconds: 15)
      ..receiveTimeout = const Duration(seconds: 30)
      ..followRedirects = false
      // Decode ourselves: a proxy's HTML error page must map to a server
      // error, not a JSON parse failure.
      ..responseType = ResponseType.plain
      ..validateStatus = (_) => true; // map every status ourselves
  }

  final AuthSource _auth;
  final Dio _dio;
  final String Function() _newKey;

  Future<Object?> _send(
    String method,
    String path, {
    Object? body,
    String? idempotencyKey,
    Duration? receiveTimeout,
  }) async {
    final h = await _auth.header();
    if (h == null) throw const ApiException(code: 'NOT_CONNECTED', message: '');
    final headers = <String, Object>{'Authorization': h.authorization, 'Accept': 'application/json'};
    if (idempotencyKey != null) headers['Idempotency-Key'] = idempotencyKey;
    try {
      final res = await _dio.request<String>(
        '${h.baseUrl}$path',
        data: body,
        options: Options(
          method: method,
          headers: headers,
          contentType: body == null ? null : 'application/json',
          receiveTimeout: receiveTimeout,
        ),
      );
      return unwrapEnvelope(await _decodeBig(res.data), res.statusCode);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// GET a plain-text answer (a CSV file) rather than the JSON envelope. A failure still carries the envelope, so it
  /// maps to the same [ApiException]s. Header names come back lower-cased.
  Future<({String body, Map<String, String> headers})> getText(String path, {Duration? receiveTimeout}) async {
    final h = await _auth.header();
    if (h == null) throw const ApiException(code: 'NOT_CONNECTED', message: '');
    try {
      final res = await _dio.request<String>(
        '${h.baseUrl}$path',
        options: Options(
          method: 'GET',
          headers: {'Authorization': h.authorization, 'Accept': 'text/csv, application/json'},
          receiveTimeout: receiveTimeout ?? const Duration(seconds: 90),
        ),
      );
      final status = res.statusCode ?? 0;
      if (status >= 200 && status < 300) {
        return (
          body: res.data ?? '',
          headers: {for (final e in res.headers.map.entries) e.key.toLowerCase(): e.value.join(',')},
        );
      }
      throw ApiException.fromEnvelope(_decode(res.data), status);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// One authenticated call for feature APIs that live in their own files
  /// (see accounts_api.dart), so this class does not grow with every screen.
  ///
  /// [receiveTimeout] lifts the wait for the answer for one call (the shared limit is 30 seconds); a [body] that is
  /// already a JSON `String` is sent as it is.
  Future<Object?> request(
    String method,
    String path, {
    Object? body,
    String? idempotencyKey,
    Duration? receiveTimeout,
  }) => _send(method, path, body: body, idempotencyKey: idempotencyKey, receiveTimeout: receiveTimeout);

  /// An answer past this many characters is decoded on another isolate: a backup comes back as a few megabytes of
  /// JSON, and decoding that on the UI isolate would freeze the screen.
  static const _bigAnswer = 200000;

  static Future<Object?> _decodeBig(String? raw) async {
    if (raw == null || raw.length < _bigAnswer) return _decode(raw);
    return offload(() => _decode(raw));
  }

  /// POST of raw bytes (a receipt photo): the body is the file itself, not
  /// JSON. The answer is the usual envelope. Always carries an
  /// Idempotency-Key (the given one, or a fresh one).
  Future<Object?> sendBytes(String path, Uint8List bytes, {String? idempotencyKey}) async {
    final h = await _auth.header();
    if (h == null) throw const ApiException(code: 'NOT_CONNECTED', message: '');
    try {
      final res = await _dio.request<String>(
        '${h.baseUrl}$path',
        data: bytes,
        options: Options(
          method: 'POST',
          contentType: 'application/octet-stream',
          headers: {
            'Authorization': h.authorization,
            'Accept': 'application/json',
            'Idempotency-Key': idempotencyKey ?? _newKey(),
          },
          // A photo can be a few MB on a weak link.
          sendTimeout: const Duration(seconds: 90),
        ),
      );
      return unwrapEnvelope(_decode(res.data), res.statusCode);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// GET of a file (a receipt image) as bytes. A failure answers the usual
  /// JSON envelope, which arrives as bytes too (the response type is bytes):
  /// it is decoded and mapped to an [ApiException], whether Dio hands it back
  /// as a response or throws it as a bad response.
  Future<Uint8List> getBytes(String path) async {
    final h = await _auth.header();
    if (h == null) throw const ApiException(code: 'NOT_CONNECTED', message: '');
    try {
      final res = await _dio.request<List<int>>(
        '${h.baseUrl}$path',
        options: Options(
          method: 'GET',
          responseType: ResponseType.bytes,
          headers: {'Authorization': h.authorization},
          receiveTimeout: const Duration(seconds: 60),
        ),
      );
      final status = res.statusCode ?? 0;
      final data = res.data;
      if (status >= 200 && status < 300 && data != null && data.isNotEmpty) return Uint8List.fromList(data);
      unwrapEnvelope(_decodeBytes(data), status);
      throw ApiException(code: 'BAD_RESPONSE', message: '', status: status);
    } on DioException catch (e) {
      final body = e.response?.data;
      if (e.type == DioExceptionType.badResponse && body is List<int>) {
        unwrapEnvelope(_decodeBytes(body), e.response?.statusCode); // throws the mapped error
      }
      throw ApiException.fromDio(e);
    }
  }

  static Object? _decodeBytes(List<int>? bytes) => bytes == null ? null : _decode(utf8.decode(bytes, allowMalformed: true));

  static Object? _decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      return jsonDecode(raw);
    } on FormatException {
      return null;
    }
  }

  /// GET /api/integrations/changes: which resources changed since [since]
  /// (epoch ms). No [since] answers an empty list plus the server clock.
  Future<({int now, List<String> changed})> changes({int? since}) async {
    final path = since == null ? '/api/integrations/changes' : '/api/integrations/changes?since=$since';
    final m = _map(await _send('GET', path));
    final now = m['now'];
    final changed = m['changed'];
    if (now is! num) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    return (now: now.toInt(), changed: [if (changed is List) for (final c in changed) c.toString()]);
  }

  /// GET /api/integrations/events as decoded text chunks (Server-Sent
  /// Events). Ends when the server closes the stream; cancelling the
  /// subscription closes the connection. Failures are [ApiException]s.
  Stream<String> eventStream() async* {
    final h = await _auth.header();
    if (h == null) throw const ApiException(code: 'NOT_CONNECTED', message: '');
    final cancel = CancelToken();
    try {
      final Response<ResponseBody> res;
      try {
        res = await _dio.request<ResponseBody>(
          '${h.baseUrl}/api/integrations/events',
          cancelToken: cancel,
          options: Options(
            method: 'GET',
            responseType: ResponseType.stream,
            receiveTimeout: Duration.zero, // long-lived: no idle cut-off here
            headers: {'Authorization': h.authorization, 'Accept': 'text/event-stream', 'Cache-Control': 'no-cache'},
          ),
        );
      } on DioException catch (e) {
        throw ApiException.fromDio(e);
      }
      final body = res.data;
      if (body == null) throw const ApiException(code: 'BAD_RESPONSE', message: '');
      final status = res.statusCode;
      if (status != 200) {
        final raw = await utf8.decodeStream(body.stream);
        unwrapEnvelope(_decode(raw), status); // throws the mapped error
        throw ApiException(code: 'BAD_RESPONSE', message: '', status: status);
      }
      try {
        yield* utf8.decoder.bind(body.stream);
      } on DioException catch (e) {
        throw ApiException.fromDio(e);
      }
    } finally {
      if (!cancel.isCancelled) cancel.cancel();
    }
  }

  Future<Object?> _mutate(String method, String path, {Object? body, String? idempotencyKey}) =>
      _send(method, path, body: body ?? const <String, Object>{}, idempotencyKey: idempotencyKey ?? _newKey());

  /// Raw GET for feature clients that keep their own models (`budgets_api.dart`):
  /// same credentials, envelope unwrapping and error mapping as every call here.
  Future<Object?> getJson(String path) => _send('GET', path);

  /// Raw mutation for feature clients. Sends an Idempotency-Key: pass the one
  /// made for this user action so a retry is applied once, or leave it out.
  Future<Object?> mutateJson(String method, String path, {Object? body, String? idempotencyKey}) =>
      _mutate(method, path, body: body, idempotencyKey: idempotencyKey);

  /// For feature clients that live in their own files (goals, budgets, ...):
  /// the same credentials, envelope unwrapping and error mapping. Anything but
  /// GET is a mutation and carries an Idempotency-Key; pass [idempotencyKey]
  /// to keep one key across a retry of the same user action.
  Future<Object?> call(String method, String path, {Object? body, String? idempotencyKey}) =>
      method == 'GET' ? _send(method, path) : _mutate(method, path, body: body, idempotencyKey: idempotencyKey);

  /// For API files beside this one (`transactions_api.dart`): the same
  /// credentials, envelope and error mapping as every call here. A write
  /// always sends an Idempotency-Key (the given one, or a fresh one).
  Future<Object?> write(String method, String path, {Object? body, String? idempotencyKey}) =>
      _mutate(method, path, body: body, idempotencyKey: idempotencyKey);

  /// The `data` of a response as a map, or [ApiException] `BAD_RESPONSE`.
  Map<String, dynamic> asMap(Object? data) => _map(data);

  Map<String, dynamic> _map(Object? data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return data.cast<String, dynamic>();
    throw const ApiException(code: 'BAD_RESPONSE', message: '');
  }

  Future<Summary> summary() async {
    final m = _map(await _send('GET', '/api/integrations/summary'));
    final user = m['user'];
    return Summary.fromJson({
      ...m,
      if (user is Map && user['name'] is String) 'userName': user['name'],
    });
  }

  Future<List<Account>> accounts() async {
    final data = await _send('GET', '/api/integrations/accounts');
    if (data is! List) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    return data.map((e) => Account.fromJson(_map(e))).toList();
  }

  /// Newest first. [type] is income | expense | transfer; null for all.
  Future<TransactionPage> transactions({
    int skip = 0,
    int limit = 30,
    String? type,
    String? accountId,
    String? search,
    String? category,
    DateTime? dateFrom,
    DateTime? dateTo,
    String? tag,
  }) async {
    // Whole local days, sent as UTC instants.
    String day(DateTime d, {required bool end}) => (end ? DateTime(d.year, d.month, d.day, 23, 59, 59, 999) : DateTime(d.year, d.month, d.day))
        .toUtc()
        .toIso8601String();
    final q = <String, String>{
      'skip': '$skip',
      'limit': '$limit',
      'hideFuture': 'true',
      'type': ?type,
      'accountId': ?accountId,
      // An account's list also shows transfers INTO it (older servers ignore this).
      if (accountId != null) 'includeIncomingTransfers': 'true',
      'category': ?category,
      'tag': ?tag,
      if (dateFrom != null) 'dateFrom': day(dateFrom, end: false),
      if (dateTo != null) 'dateTo': day(dateTo, end: true),
      if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
    };
    final path = Uri(path: '/api/integrations/transactions', queryParameters: q).toString();
    return TransactionPage.fromJson(_map(await _send('GET', path)));
  }

  /// Set once the server answered 404 for /home (an older server): the
  /// app then goes straight to the separate calls for this session.
  bool _noHomeEndpoint = false;

  /// Everything the home screen shows, as the raw JSON map of
  /// GET /api/integrations/home: summary fields plus `latest` and
  /// `reviewCounts`. Older servers without that endpoint get the same map
  /// assembled from summary + transactions + review.
  Future<Map<String, dynamic>> homeJson({int latest = 3}) async {
    if (!_noHomeEndpoint) {
      try {
        return _map(await _send('GET', '/api/integrations/home?latest=$latest'));
      } on ApiException catch (e) {
        if (e.status != 404) rethrow;
        _noHomeEndpoint = true;
      }
    }
    final results = await Future.wait([
      _send('GET', '/api/integrations/summary'),
      _send('GET', '/api/integrations/transactions?skip=0&limit=$latest&hideFuture=true&total=false'),
      _send('GET', '/api/integrations/review'),
    ]);
    final summary = _map(results[0]);
    final page = _map(results[1]);
    final review = _map(results[2]);
    return {...summary, 'latest': page['data'] ?? const [], 'reviewCounts': review['counts'] ?? const {}};
  }

  /// The newest app release the server knows about, or null when updates
  /// are not set up there (an older server answers 404, which is the same).
  Future<AppRelease?> latestRelease() async {
    try {
      final data = _map(await _send('GET', '/api/integrations/app-update'));
      final latest = data['latest'];
      return latest is Map ? AppRelease.fromJson(Map<String, dynamic>.from(latest)) : null;
    } on ApiException catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  /// A short-lived signed URL for the APK of the latest release.
  Future<String> releaseDownloadUrl() async {
    final data = _map(await _send('GET', '/api/integrations/app-update/download'));
    final url = data['url'];
    if (url is! String || !url.startsWith('https://')) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return url;
  }

  Future<ReviewInbox> inbox() async => ReviewInbox.fromJson(_map(await _send('GET', '/api/integrations/review')));

  Future<List<Correction>> history() async {
    final m = _map(await _send('GET', '/api/integrations/review/history'));
    final list = m['corrections'];
    if (list is! List) return const [];
    return list.map((e) => Correction.fromJson(_map(e))).toList();
  }

  Future<Provenance> provenance(String transactionId) async =>
      Provenance.fromJson(_map(await _send('GET', '/api/integrations/review/transactions/${Uri.encodeComponent(transactionId)}')));

  /// The daily and weekly spend limit, with today's and this week's progress.
  Future<Map<String, dynamic>> spendLimitJson() async => _map(await _send('GET', '/api/integrations/spend-limit'));

  /// Change spend limit settings. Send only what changes; a null value clears
  /// a limit (or resumes a paused one). Returns the new status.
  Future<Map<String, dynamic>> saveSpendLimit(Map<String, Object?> changes, {String? idempotencyKey}) async =>
      _map(await _mutate('PUT', '/api/integrations/spend-limit', body: changes, idempotencyKey: idempotencyKey));

  Future<void> confirm(String transactionId, {String? idempotencyKey}) async {
    await _mutate('POST', '/api/integrations/review/transactions/${Uri.encodeComponent(transactionId)}/confirm',
        idempotencyKey: idempotencyKey);
  }

  /// [changes] keys: amount (paise), type (income|expense), accountId, date
  /// (ISO UTC), category, description.
  Future<String?> correct(
    String transactionId, {
    required Map<String, Object> changes,
    required String reason,
    String? note,
    String? idempotencyKey,
  }) async {
    assert(_reviewReasons.contains(reason), 'unknown correction reason $reason');
    final data = await _mutate(
      'POST',
      '/api/integrations/review/transactions/${Uri.encodeComponent(transactionId)}/corrections',
      body: {'changes': changes, 'reason': reason, if (note != null && note.trim().isNotEmpty) 'note': note.trim()},
      idempotencyKey: idempotencyKey,
    );
    return data is Map ? data['correctionId']?.toString() : null;
  }

  Future<String?> resolveCapture(String captureId, Map<String, Object> action, {String? idempotencyKey}) async {
    final data = await _mutate('POST', '/api/integrations/review/captures/${Uri.encodeComponent(captureId)}/resolve',
        body: action, idempotencyKey: idempotencyKey);
    return data is Map ? data['transactionId']?.toString() : null;
  }

  Future<void> discardCapture(String captureId, {String? idempotencyKey}) async {
    await _mutate('DELETE', '/api/integrations/review/captures/${Uri.encodeComponent(captureId)}',
        idempotencyKey: idempotencyKey);
  }
}

/// Resolve bodies (src/lib/reconcile/inbox.ts resolveCaptureSchema).
abstract final class ResolveAction {
  static Map<String, Object> create({
    required String accountId,
    required String type,
    required int amount,
    String category = 'other',
    String? description,
    DateTime? date,
    bool rememberDigits = false,
  }) =>
      {
        'action': 'create',
        'accountId': accountId,
        'type': type,
        'amount': amount,
        'category': category.trim().isEmpty ? 'other' : category.trim(),
        if (description != null && description.trim().isNotEmpty) 'description': description.trim(),
        if (date != null) 'date': date.toUtc().toIso8601String(),
        'rememberDigits': rememberDigits,
      };

  static const Map<String, Object> link = {'action': 'link'};
  static Map<String, Object> keepMine({String? note}) =>
      {'action': 'keep_mine', if (note != null && note.trim().isNotEmpty) 'note': note.trim()};
  static const Map<String, Object> useSms = {'action': 'use_sms'};
}

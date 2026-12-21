import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'api_error.dart';
import 'idempotency.dart';
import '../offline/write_recorder.dart';
import '../offload.dart';
import '../realtime/write_batch.dart';
import '../version.dart';
import '../update_models.dart';
import 'review_models.dart';

/// Where the per-request credentials come from: the native side in the app,
/// a fixed pair while verifying a key on the Connect screen, a fake in tests.
abstract class AuthSource {
  /// Returns (baseUrl, the session cookie as sent in a Cookie header) or null when signed out. The field keeps its
  /// old name `authorization`: native storage and the capture uploader hold it as one opaque string.
  Future<({String baseUrl, String authorization})?> header();
}

class FixedAuth implements AuthSource {
  FixedAuth(this.baseUrl, this._cookie);
  final String baseUrl;
  final String _cookie;
  @override
  Future<({String baseUrl, String authorization})?> header() async => (baseUrl: baseUrl, authorization: _cookie);
}

/// Headers every signed-in call carries. `expo-origin` is how Better Auth's Expo plugin (still the API's mobile
/// door) learns the origin of a non-browser client; `x-trace-client` says which app and version made the call.
Map<String, Object> traceHeaders(String cookie) => {
  'Cookie': cookie,
  'expo-origin': 'trace://',
  'x-trace-client': 'android/${appVersion.split('+').first}',
};

/// Asked when a call answers 401 or 403 `SESSION_NOT_FRESH`: shows the re-auth sheet over the current screen and
/// answers true once the person signed in again (the call is then sent once more), false otherwise.
typedef ReauthHandler = Future<bool> Function(ApiException error);

/// Typed client for /api/integrations/{summary,accounts,transactions,review/...}.
/// Every mutation sends an Idempotency-Key. The API does not read it; the header is harmless and does nothing. A retry
/// is safe only where the route makes it so: a client-made id (create), `alreadyApplied` (update with
/// `X-Base-Updated-At`), a repeated delete is a success, and `X-Occurrence` (recurring post and skip).
class ReviewApi {
  ReviewApi({required this._auth, Dio? dio, String Function()? idempotencyKeys, this.onAuthFailure})
    : _dio = dio ?? Dio(),
      _newKey = idempotencyKeys ?? newIdempotencyKey {
    _dio.options
      // Per try (ticket 56): a save retries on its own (`SaveRunner`), so one slow try must not eat the whole wait.
      ..connectTimeout = connectTimeout
      ..receiveTimeout = receiveTimeout
      ..followRedirects = false
      // Decode ourselves: a proxy's HTML error page must map to a server
      // error, not a JSON parse failure.
      ..responseType = ResponseType.plain
      ..validateStatus = (_) => true; // map every status ourselves
  }

  static const connectTimeout = Duration(seconds: 8);
  static const receiveTimeout = Duration(seconds: 15);

  final AuthSource _auth;
  final Dio _dio;
  final String Function() _newKey;

  /// See [ReauthHandler]. Null in tests and on the Connect check: a 401 is then simply thrown.
  final ReauthHandler? onAuthFailure;

  Future<Object?> _send(
    String method,
    String path, {
    Object? body,
    String? idempotencyKey,
    Duration? receiveTimeout,
    Map<String, String>? headers,
  }) async {
    if (method != 'GET') WriteRecorder.current?.record(method, path, body, idempotencyKey, headers);
    Future<Object?> once() => _sendOnce(
      method,
      path,
      body: body,
      idempotencyKey: idempotencyKey,
      receiveTimeout: receiveTimeout,
      extra: headers,
    );
    try {
      return await once();
    } on ApiException catch (e) {
      final handler = onAuthFailure;
      if (handler == null || !(e.isUnauthorized || e.isSessionNotFresh)) rethrow;
      // The person signs in again over the screen they are on; then the same call goes once more.
      if (!await handler(e)) rethrow;
      return once();
    }
  }

  Future<Object?> _sendOnce(
    String method,
    String path, {
    Object? body,
    String? idempotencyKey,
    Duration? receiveTimeout,
    Map<String, String>? extra,
  }) async {
    final h = await _auth.header();
    if (h == null) throw const ApiException(code: 'NOT_CONNECTED', message: '');
    final headers = <String, Object>{...?extra, ...traceHeaders(h.authorization), 'Accept': 'application/json'};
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
          extra: {WriteBatch.extraKey: ?WriteBatch.current},
        ),
      );
      return unwrapEnvelope(
        await _decodeBig(res.data),
        res.statusCode,
        retryAfter: retryAfterOf(res.headers),
        requestId: requestIdOf(res.headers),
      );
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
          headers: {...traceHeaders(h.authorization), 'Accept': 'text/csv, application/json'},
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
      throw ApiException.fromEnvelope(_decode(res.data), status, requestId: requestIdOf(res.headers));
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// One authenticated call for feature APIs that live in their own files
  /// (see accounts_api.dart), so this class does not grow with every screen.
  ///
  /// [receiveTimeout] lifts the wait for the answer for one call (the shared limit is 15 seconds); a [body] that is
  /// already a JSON `String` is sent as it is. [headers] adds request headers (an edit's [baseHeader]).
  Future<Object?> request(
    String method,
    String path, {
    Object? body,
    String? idempotencyKey,
    Duration? receiveTimeout,
    Map<String, String>? headers,
  }) => _send(
    method,
    path,
    body: body,
    idempotencyKey: idempotencyKey,
    receiveTimeout: receiveTimeout,
    headers: headers,
  );

  /// The header an edit carries with the `updatedAt` it was made from (ADR 0032): the server answers 409 `CONFLICT`
  /// with the row as it is now when it changed on another device in between.
  static const baseHeader = 'X-Base-Updated-At';

  /// [baseHeader] for an edit made from [updatedAt], or null when it is not known (0: models default a missing `updatedAt` to 0, so it is not sent).
  static Map<String, String>? baseHeaders(int? updatedAt) =>
      updatedAt == null || updatedAt <= 0 ? null : {baseHeader: '$updatedAt'};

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
            ...traceHeaders(h.authorization),
            'Accept': 'application/json',
            'Idempotency-Key': idempotencyKey ?? _newKey(),
          },
          // A photo can be a few MB on a weak link.
          sendTimeout: const Duration(seconds: 90),
        ),
      );
      return unwrapEnvelope(_decode(res.data), res.statusCode, requestId: requestIdOf(res.headers));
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
          headers: traceHeaders(h.authorization),
          receiveTimeout: const Duration(seconds: 60),
        ),
      );
      final status = res.statusCode ?? 0;
      final data = res.data;
      if (status >= 200 && status < 300 && data != null && data.isNotEmpty) return Uint8List.fromList(data);
      unwrapEnvelope(_decodeBytes(data), status, requestId: requestIdOf(res.headers));
      throw ApiException(code: 'BAD_RESPONSE', message: '', status: status, requestId: requestIdOf(res.headers));
    } on DioException catch (e) {
      final body = e.response?.data;
      if (e.type == DioExceptionType.badResponse && body is List<int>) {
        // Throws the mapped error.
        unwrapEnvelope(_decodeBytes(body), e.response?.statusCode, requestId: requestIdOf(e.response?.headers));
      }
      throw ApiException.fromDio(e);
    }
  }

  static Object? _decodeBytes(List<int>? bytes) =>
      bytes == null ? null : _decode(utf8.decode(bytes, allowMalformed: true));

  static Object? _decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      return jsonDecode(raw);
    } on FormatException {
      return null;
    }
  }

  /// Inside a save (`SaveRunner`) every try of the same write keeps one Idempotency-Key (the API ignores it; see the class comment for what makes a retry safe).
  Future<Object?> _mutate(
    String method,
    String path, {
    Object? body,
    String? idempotencyKey,
    Map<String, String>? headers,
  }) => _send(
    method,
    path,
    headers: headers,
    body: body ?? const <String, Object>{},
    idempotencyKey: idempotencyKey ?? WriteRecorder.current?.keyFor(method, path, _newKey) ?? _newKey(),
  );

  /// Raw GET for feature clients that keep their own models (`budgets_api.dart`):
  /// same credentials, envelope unwrapping and error mapping as every call here.
  Future<Object?> getJson(String path) => _send('GET', path);

  /// Raw mutation for feature clients. Sends an Idempotency-Key: the API
  /// ignores it, so a retry is safe only by what the route does (see the class comment).
  Future<Object?> mutateJson(String method, String path, {Object? body, String? idempotencyKey}) =>
      _mutate(method, path, body: body, idempotencyKey: idempotencyKey);

  /// For feature clients that live in their own files (goals, budgets, ...):
  /// the same credentials, envelope unwrapping and error mapping. Anything but
  /// GET is a mutation and carries an Idempotency-Key; [idempotencyKey]
  /// is optional and ignored by the API.
  Future<Object?> call(String method, String path, {Object? body, String? idempotencyKey}) =>
      method == 'GET' ? _send(method, path) : _mutate(method, path, body: body, idempotencyKey: idempotencyKey);

  /// For API files beside this one (`transactions_api.dart`): the same
  /// credentials, envelope and error mapping as every call here. A write
  /// always sends an Idempotency-Key (the given one, or a fresh one).
  Future<Object?> write(
    String method,
    String path, {
    Object? body,
    String? idempotencyKey,
    Map<String, String>? headers,
  }) => _mutate(method, path, body: body, idempotencyKey: idempotencyKey, headers: headers);

  /// The `data` of a response as a map, or [ApiException] `BAD_RESPONSE`.
  Map<String, dynamic> asMap(Object? data) => _map(data);

  Map<String, dynamic> _map(Object? data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return data.cast<String, dynamic>();
    throw const ApiException(code: 'BAD_RESPONSE', message: '');
  }

  /// `GET /api/app/update` (public): the newest installable release, or null when there is none or GitHub could not
  /// be reached (the API answers `latest: null` then).
  Future<AppRelease?> latestRelease() async {
    final data = _map(await _send('GET', '/api/app/update'));
    final latest = data['latest'];
    if (latest is! Map) return null;
    final r = AppRelease.fromJson(Map<String, dynamic>.from(latest));
    return r.url.startsWith('https://') ? r : null;
  }

  // ---- Review (ADR 0025): GET /api/review, /api/review/counts and the actions on what waits there. ----

  /// Captured payments to confirm, and messages that could not be matched.
  Future<Inbox> inbox() async => Inbox.fromJson(await _send('GET', '/api/review'));

  /// The numbers for the Review tab badge.
  Future<InboxCounts> reviewCounts() async => InboxCounts.fromJson(await _send('GET', '/api/review/counts'));

  /// Confirms one captured payment. [remember] also files every later payment to this merchant under the
  /// payment's category (a category rule).
  Future<void> confirm(String transactionId, {bool remember = false, String? idempotencyKey}) async {
    await _mutate(
      'POST',
      '/api/review/transactions/${Uri.encodeComponent(transactionId)}/confirm',
      body: {'remember': remember},
      idempotencyKey: idempotencyKey,
    );
  }

  /// Undo of [confirm]: puts the payment back in Review (a category rule saved by "remember" is kept).
  Future<void> unconfirm(String transactionId, {String? idempotencyKey}) async {
    await _mutate(
      'POST',
      '/api/review/transactions/${Uri.encodeComponent(transactionId)}/unconfirm',
      body: const <String, Object?>{},
      idempotencyKey: idempotencyKey,
    );
  }

  /// Confirms every captured payment waiting in Review; answers how many.
  Future<int> confirmAll({String? idempotencyKey}) async {
    final data = await _mutate('POST', '/api/review/confirm-all', idempotencyKey: idempotencyKey);
    final n = data is Map ? data['confirmed'] : null;
    return n is num ? n.toInt() : 0;
  }

  /// A correction is an ordinary edit of the transaction (`PATCH /api/transactions/{id}`). [changes] keys: type,
  /// amount (paise), accountId, categoryId, localDate (YYYY-MM-DD), occurredAt (ms), payee. Confirm afterwards.
  Future<void> correct(String transactionId, Map<String, Object?> changes, {String? idempotencyKey}) async {
    await _mutate(
      'PATCH',
      '/api/transactions/${Uri.encodeComponent(transactionId)}',
      body: changes,
      idempotencyKey: idempotencyKey,
    );
  }

  /// "Not mine" and "Duplicate": delete the captured transaction (soft delete; [restore] is the Undo).
  Future<void> removeCaptured(String transactionId, {String? idempotencyKey}) async {
    await _mutate('DELETE', '/api/transactions/${Uri.encodeComponent(transactionId)}', idempotencyKey: idempotencyKey);
  }

  /// Undo of [removeCaptured].
  Future<void> restoreCaptured(String transactionId, {String? idempotencyKey}) async {
    await _mutate(
      'POST',
      '/api/transactions/${Uri.encodeComponent(transactionId)}/restore',
      idempotencyKey: idempotencyKey,
    );
  }

  /// Makes the transaction for a message that could not be matched; the app picks [transactionId] (a UUIDv7) so a
  /// retry cannot add it twice. Answers the created transaction's id. An expense or income takes [categoryId]; a card
  /// bill payment is [type] `transfer` from [accountId] (the bank) to [toAccountId] (the card), with no category.
  Future<String?> resolveCapture(
    String captureId, {
    required String transactionId,
    required String accountId,
    String? categoryId,
    String? toAccountId,
    required String type,
    required int amount,
    String? payee,
    bool rememberDigits = true,
    String? idempotencyKey,
  }) async {
    final data = await _mutate(
      'POST',
      '/api/review/captures/${Uri.encodeComponent(captureId)}/resolve',
      body: {
        'transactionId': transactionId,
        'accountId': accountId,
        'categoryId': ?categoryId,
        'toAccountId': ?toAccountId,
        'type': type,
        'amount': amount,
        'payee': (payee == null || payee.trim().isEmpty) ? null : payee.trim(),
        'rememberDigits': rememberDigits,
      },
      idempotencyKey: idempotencyKey,
    );
    return data is Map ? data['id']?.toString() : null;
  }

  /// "Not a payment": the message leaves Review.
  Future<void> discardCapture(String captureId, {String? idempotencyKey}) async {
    await _mutate('DELETE', '/api/review/captures/${Uri.encodeComponent(captureId)}', idempotencyKey: idempotencyKey);
  }
}

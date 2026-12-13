import 'dart:convert';

import 'package:dio/dio.dart';

import '../api/api_error.dart';
import '../api/review_api.dart' show traceHeaders;

/// Who signed in, from Better Auth's `user` object.
class SignedInUser {
  const SignedInUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.emailVerified = true,
  });
  final String id;
  final String name;
  final String email;

  /// `user` or `admin` (ADR 0021). Only the server can change it.
  final String role;

  bool get isAdmin => role == 'admin';

  /// Better Auth's `emailVerified`. True when the server does not send it (an older server must not nag), so only an
  /// explicit `false` shows "Verify your email" in Profile.
  final bool emailVerified;

  factory SignedInUser.fromJson(Map<String, dynamic> j) => SignedInUser(
    id: j['id']?.toString() ?? '',
    name: j['name']?.toString() ?? '',
    email: j['email']?.toString() ?? '',
    role: j['role']?.toString() ?? 'user',
    emailVerified: j['emailVerified'] != false,
  );
}

/// A finished sign-in: the user and the session cookie to keep (`name=value`, the session token only).
typedef SignIn = ({SignedInUser user, String cookie});

/// Better Auth calls that run before there is a session (sign-in, sign-up, email check) and the ones that end it.
/// The API strips the session token from JSON bodies (ADR 0014), so the token comes from `Set-Cookie`.
class AuthApi {
  AuthApi({required this.baseUrl, Dio? dio}) : _dio = dio ?? Dio() {
    _dio.options
      ..connectTimeout = const Duration(seconds: 15)
      ..receiveTimeout = const Duration(seconds: 30)
      ..followRedirects = false
      ..responseType = ResponseType.plain
      ..validateStatus = (_) => true;
  }

  final String baseUrl;
  final Dio _dio;

  Future<Response<String>> _post(
    String path,
    Object body, {
    String? cookie,
  }) async {
    try {
      return await _dio.post<String>(
        '$baseUrl/api/auth$path',
        data: jsonEncode(body),
        options: Options(
          contentType: 'application/json',
          headers: {...traceHeaders(cookie ?? ''), 'Accept': 'application/json'}
            ..removeWhere((k, v) => k == 'Cookie' && (v as String).isEmpty),
        ),
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  static Map<String, dynamic> _json(String? raw) {
    if (raw == null || raw.isEmpty) return const {};
    try {
      final v = jsonDecode(raw);
      return v is Map<String, dynamic> ? v : const {};
    } on FormatException {
      return const {};
    }
  }

  static void _throwIfFailed(Response<String> res) {
    final status = res.statusCode ?? 0;
    if (status >= 200 && status < 300) return;
    throw ApiException.fromEnvelope(
      _json(res.data),
      status,
      retryAfter: retryAfterOf(res.headers),
    );
  }

  /// The session-token cookie out of the response, as `name=value`. Better Auth names it
  /// `better-auth.session_token`, with a `__Secure-` prefix on https.
  static String? sessionCookie(Headers headers) {
    for (final line in headers['set-cookie'] ?? const <String>[]) {
      final pair = line.split(';').first.trim();
      final name = pair.split('=').first;
      if (name.endsWith('better-auth.session_token') &&
          pair.length > name.length + 1) {
        return pair;
      }
    }
    return null;
  }

  /// Better Auth's signed session cache cookie (`better-auth.session_data`, `__Secure-` on https) out of a
  /// response, as `name=value`. An empty string means the server cleared it (empty value or `Max-Age=0`); null means
  /// the response did not touch it. Sent back on every call it lets the API answer from the cookie instead of running
  /// Better Auth against the database (ADR 0014, audit H3).
  static String? sessionDataCookie(Headers headers) {
    for (final line in headers['set-cookie'] ?? const <String>[]) {
      final parts = line.split(';');
      final pair = parts.first.trim();
      final eq = pair.indexOf('=');
      if (eq <= 0) continue;
      final name = pair.substring(0, eq);
      if (!name.endsWith('better-auth.session_data')) continue;
      final value = pair.substring(eq + 1);
      final expired = parts.skip(1).any((p) {
        final a = p.trim().toLowerCase();
        return a == 'max-age=0' || a.startsWith('max-age=-');
      });
      return value.isEmpty || expired ? '' : pair;
    }
    return null;
  }

  /// [cookie] (a Cookie header value) with the session cache cookie replaced by [pair], or removed when [pair] is
  /// null or empty. The session token and anything else are kept as they are.
  static String withSessionData(String cookie, String? pair) {
    final kept = [
      for (final part in cookie.split(';'))
        if (part.trim().isNotEmpty && !part.trim().split('=').first.endsWith('better-auth.session_data')) part.trim(),
    ];
    if (pair != null && pair.isNotEmpty) kept.add(pair);
    return kept.join('; ');
  }

  SignIn _signedIn(Response<String> res) {
    _throwIfFailed(res);
    final cookie = sessionCookie(res.headers);
    final user = _json(res.data)['user'];
    if (cookie == null || user is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return (
      user: SignedInUser.fromJson(Map<String, dynamic>.from(user)),
      cookie: cookie,
    );
  }

  Future<SignIn> signIn({
    required String email,
    required String password,
  }) async => _signedIn(
    await _post('/sign-in/email', {
      'email': email.trim(),
      'password': password,
    }),
  );

  Future<SignIn> signUp({
    required String name,
    required String email,
    required String password,
  }) async => _signedIn(
    await _post('/sign-up/email', {
      'name': name.trim(),
      'email': email.trim(),
      'password': password,
    }),
  );

  /// True when no account uses this email yet (so sign-up can go on). Rate limited by the server.
  Future<bool> emailAvailable(String email) async {
    final res = await _post('/sign-up/check-email', {'email': email.trim()});
    _throwIfFailed(res);
    return _json(res.data)['available'] != false;
  }

  /// The signed-in user for this cookie, or null when the session is gone (expired, revoked).
  Future<SignedInUser?> currentUser(String cookie) async {
    try {
      final res = await _dio.get<String>(
        '$baseUrl/api/auth/get-session',
        options: Options(
          headers: {...traceHeaders(cookie), 'Accept': 'application/json'},
        ),
      );
      final status = res.statusCode ?? 0;
      if (status == 401) return null;
      _throwIfFailed(res);
      final user = _json(res.data)['user'];
      return user is Map
          ? SignedInUser.fromJson(Map<String, dynamic>.from(user))
          : null;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Ends the session on the server. A failure is ignored by the caller: the phone forgets the cookie either way.
  Future<void> signOut(String cookie) async =>
      _throwIfFailed(await _post('/sign-out', const {}, cookie: cookie));

  /// Asks Better Auth to send the verify-email link again (`POST /api/auth/send-verification-email`). The link lands
  /// on the web app ([callbackUrl]). Throws [ApiException]: a 429 carries `Retry-After` as `retryAfterSeconds`.
  /// [cookie] is used for this one request and never kept or logged.
  Future<void> sendVerificationEmail({
    required String cookie,
    required String email,
    required String callbackUrl,
  }) async => _throwIfFailed(
    await _post('/send-verification-email', {
      'email': email.trim(),
      'callbackURL': callbackUrl,
    }, cookie: cookie),
  );

  /// Deletes the account and everything in it on the server (Better Auth `delete-user`, password checked there).
  /// Throws [ApiException] on a wrong password, a refusal (for example the only admin) or no network; nothing is
  /// deleted then. [cookie] is used for this one request and never kept or logged.
  Future<void> deleteAccount(String cookie, String password) async =>
      _throwIfFailed(
        await _post('/delete-user', {'password': password}, cookie: cookie),
      );
}

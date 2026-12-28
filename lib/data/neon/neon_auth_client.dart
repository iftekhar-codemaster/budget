import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/neon_config.dart';

class NeonAuthException implements Exception {
  const NeonAuthException(this.message, {this.statusCode, this.code});

  final String message;
  final int? statusCode;
  final String? code;

  @override
  String toString() => message;
}

class NeonAuthSessionUser {
  const NeonAuthSessionUser({
    required this.id,
    required this.email,
    required this.name,
    this.image,
  });

  final String id;
  final String email;
  final String name;
  final String? image;

  factory NeonAuthSessionUser.fromJson(Map<String, dynamic> json) {
    return NeonAuthSessionUser(
      id: (json['id'] as String?) ?? '',
      email: (json['email'] as String?) ?? '',
      name: (json['name'] as String?) ?? 'Hostel Mate',
      image: json['image'] as String?,
    );
  }
}

/// REST client for Managed Neon Auth (Better Auth).
///
/// - Sends `Origin: NeonConfig.authOrigin` on every `POST` request.
/// - Persists the `__Secure-neon-auth.session_token` cookie in `SharedPreferences`.
/// - Caches the 15-minute EdDSA JWT from `GET /token` and refreshes it automatically.
class NeonAuthClient {
  NeonAuthClient({
    http.Client? httpClient,
    String? authBaseUrl,
    String? authOrigin,
    Future<SharedPreferences> Function()? prefsFactory,
  })  : _client = httpClient ?? http.Client(),
        _authBaseUrl = _stripTrailingSlash(
          authBaseUrl ?? NeonConfig.authBaseUrl,
        ),
        _authOrigin = _stripTrailingSlash(authOrigin ?? NeonConfig.authOrigin),
        _prefsFactory = prefsFactory ?? SharedPreferences.getInstance;

  static const String sessionCookiePrefsKey = 'hisabmate_neon_session_cookie';
  static const Duration _jwtRefreshBuffer = Duration(seconds: 60);

  final http.Client _client;
  final String _authBaseUrl;
  final String _authOrigin;
  final Future<SharedPreferences> Function() _prefsFactory;

  String? _cookieHeader;
  bool _cookieLoaded = false;
  String? _cachedJwt;
  DateTime? _cachedJwtExpiryUtc;

  static String _stripTrailingSlash(String raw) {
    var s = raw.trim();
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    return s;
  }

  Future<String?> _loadCookieHeader() async {
    if (_cookieLoaded) return _cookieHeader;
    _cookieLoaded = true;
    try {
      final prefs = await _prefsFactory();
      final saved = prefs.getString(sessionCookiePrefsKey);
      if (saved != null && saved.trim().isNotEmpty) {
        _cookieHeader = saved.trim();
      }
    } catch (_) {
      // Non-fatal if prefs unavailable in headless tests.
    }
    return _cookieHeader;
  }

  Future<void> _saveCookieHeader(String? cookie) async {
    _cookieLoaded = true;
    _cookieHeader = cookie;
    try {
      final prefs = await _prefsFactory();
      if (cookie == null || cookie.isEmpty) {
        await prefs.remove(sessionCookiePrefsKey);
      } else {
        await prefs.setString(sessionCookiePrefsKey, cookie);
      }
    } catch (_) {
      // Ignore persistence failures gracefully.
    }
  }

  Future<bool> hasStoredSession() async {
    final cookie = await _loadCookieHeader();
    return cookie != null && cookie.isNotEmpty;
  }

  Future<NeonAuthSessionUser> signUpEmail({
    required String name,
    required String email,
    required String password,
  }) async {
    final res = await _postJson(
      '/sign-up/email',
      <String, dynamic>{
        'name': name.trim(),
        'email': email.trim(),
        'password': password,
      },
      includeCookie: false,
    );
    await _captureSessionHeaders(res);
    final body = _decodeJsonMap(res.body);
    final userRaw = body?['user'];
    if (userRaw is! Map<String, dynamic>) {
      throw const NeonAuthException(
        'Neon Auth sign-up did not return user details.',
      );
    }
    return NeonAuthSessionUser.fromJson(userRaw);
  }

  Future<NeonAuthSessionUser> signInEmail({
    required String email,
    required String password,
  }) async {
    final res = await _postJson(
      '/sign-in/email',
      <String, dynamic>{
        'email': email.trim(),
        'password': password,
      },
      includeCookie: false,
    );
    await _captureSessionHeaders(res);
    final body = _decodeJsonMap(res.body);
    final userRaw = body?['user'];
    if (userRaw is! Map<String, dynamic>) {
      throw const NeonAuthException(
        'Neon Auth sign-in did not return user details.',
      );
    }
    return NeonAuthSessionUser.fromJson(userRaw);
  }

  /// Calls `GET /get-session`. Returns `null` when Better Auth responds with
  /// HTTP 200 `null` or when no cookie is stored.
  Future<NeonAuthSessionUser?> getSession() async {
    final cookie = await _loadCookieHeader();
    if (cookie == null || cookie.isEmpty) {
      return null;
    }

    final uri = Uri.parse('$_authBaseUrl/get-session');
    final res = await _client.get(
      uri,
      headers: <String, String>{
        'Accept': 'application/json',
        'Cookie': cookie,
      },
    );

    if (res.statusCode == 401 || res.statusCode == 403) {
      await clearLocalSession();
      return null;
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw _extractError(res, fallback: 'Unable to check Neon Auth session.');
    }

    await _captureSessionHeaders(res);
    final trimmed = res.body.trim();
    if (trimmed.isEmpty || trimmed == 'null') {
      await clearLocalSession();
      return null;
    }

    final body = _decodeJsonMap(trimmed);
    final userRaw = body?['user'];
    if (userRaw is! Map<String, dynamic>) {
      return null;
    }
    return NeonAuthSessionUser.fromJson(userRaw);
  }

  /// Returns a valid EdDSA JWT from cache or fetches a fresh one from `GET /token`.
  Future<String> getJwtToken({bool forceRefresh = false}) async {
    final now = DateTime.now().toUtc();
    if (!forceRefresh &&
        _cachedJwt != null &&
        _cachedJwtExpiryUtc != null &&
        now.add(_jwtRefreshBuffer).isBefore(_cachedJwtExpiryUtc!)) {
      return _cachedJwt!;
    }

    final cookie = await _loadCookieHeader();
    if (cookie == null || cookie.isEmpty) {
      throw const NeonAuthException(
        'Not signed in to Neon Auth.',
        statusCode: 401,
      );
    }

    final uri = Uri.parse('$_authBaseUrl/token');
    final res = await _client.get(
      uri,
      headers: <String, String>{
        'Accept': 'application/json',
        'Cookie': cookie,
      },
    );

    if (res.statusCode == 401 || res.statusCode == 403) {
      await clearLocalSession();
      throw const NeonAuthException(
        'Session expired. Please sign in again.',
        statusCode: 401,
      );
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw _extractError(res, fallback: 'Failed to obtain auth token.');
    }

    await _captureSessionHeaders(res);
    final body = _decodeJsonMap(res.body);
    final token = body?['token'] as String?;
    if (token == null || token.isEmpty) {
      throw const NeonAuthException('Neon Auth /token returned an empty JWT.');
    }

    _cacheJwt(token);
    return token;
  }

  Future<void> updateUser({String? name, String? image}) async {
    final payload = <String, dynamic>{};
    if (name != null) payload['name'] = name.trim();
    if (image != null) payload['image'] = image;
    if (payload.isEmpty) return;

    final res = await _postJson(
      '/update-user',
      payload,
      includeCookie: true,
    );
    await _captureSessionHeaders(res);
  }

  Future<void> signOut() async {
    final cookie = await _loadCookieHeader();
    try {
      if (cookie != null && cookie.isNotEmpty) {
        final uri = Uri.parse('$_authBaseUrl/sign-out');
        await _client.post(
          uri,
          headers: <String, String>{
            'Content-Type': 'application/json',
            'Accept': 'application/json',
            'Origin': _authOrigin,
            'Cookie': cookie,
          },
          body: '{}',
        );
      }
    } catch (_) {
      // Always clear local session even if offline during sign-out.
    } finally {
      await clearLocalSession();
    }
  }

  Future<void> clearLocalSession() async {
    _cachedJwt = null;
    _cachedJwtExpiryUtc = null;
    await _saveCookieHeader(null);
  }

  Future<http.Response> _postJson(
    String path,
    Map<String, dynamic> body, {
    required bool includeCookie,
  }) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Origin': _authOrigin,
    };
    if (includeCookie) {
      final cookie = await _loadCookieHeader();
      if (cookie != null && cookie.isNotEmpty) {
        headers['Cookie'] = cookie;
      }
    }

    final uri = Uri.parse('$_authBaseUrl$path');
    final res = await _client.post(
      uri,
      headers: headers,
      body: jsonEncode(body),
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw _extractError(res, fallback: 'Authentication request failed.');
    }
    return res;
  }

  Future<void> _captureSessionHeaders(http.Response res) async {
    final jwtHeader = _headerIgnoreCase(res.headers, 'set-auth-jwt');
    if (jwtHeader != null && jwtHeader.isNotEmpty) {
      _cacheJwt(jwtHeader);
    }

    final setCookie = _headerIgnoreCase(res.headers, 'set-cookie');
    if (setCookie != null && setCookie.isNotEmpty) {
      final extracted = extractSessionCookie(setCookie);
      if (extracted != null && extracted.isNotEmpty) {
        await _saveCookieHeader(extracted);
      }
    }
  }

  void _cacheJwt(String token) {
    _cachedJwt = token;
    _cachedJwtExpiryUtc = parseJwtExpiryUtc(token) ??
        DateTime.now().toUtc().add(const Duration(minutes: 14));
  }

  /// Extracts `__Secure-neon-auth.session_token=...` (or `neon-auth.session_token=...`)
  /// from a potentially comma-joined `Set-Cookie` header.
  static String? extractSessionCookie(String rawSetCookie) {
    final secureMatch = RegExp(
      r'(__Secure-neon-auth\.session_token=[^;,\s]+)',
    ).firstMatch(rawSetCookie);
    if (secureMatch != null) {
      return secureMatch.group(1);
    }
    final plainMatch = RegExp(
      r'(neon-auth\.session_token=[^;,\s]+)',
    ).firstMatch(rawSetCookie);
    return plainMatch?.group(1);
  }

  /// Reads the `exp` claim from a standard 3-part JWT payload without verifying.
  static DateTime? parseJwtExpiryUtc(String jwt) {
    try {
      final parts = jwt.split('.');
      if (parts.length != 3) return null;
      final normalized = base64Url.normalize(parts[1]);
      final decoded = utf8.decode(base64Url.decode(normalized));
      final map = jsonDecode(decoded);
      if (map is Map<String, dynamic>) {
        final exp = map['exp'];
        if (exp is num) {
          return DateTime.fromMillisecondsSinceEpoch(
            exp.toInt() * 1000,
            isUtc: true,
          );
        }
      }
    } catch (_) {
      // Ignore malformed JWT payloads and use default expiry.
    }
    return null;
  }

  static String? _headerIgnoreCase(Map<String, String> headers, String name) {
    final target = name.toLowerCase();
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == target) {
        return entry.value;
      }
    }
    return null;
  }

  static Map<String, dynamic>? _decodeJsonMap(String body) {
    final trimmed = body.trim();
    if (trimmed.isEmpty || trimmed == 'null') return null;
    try {
      final decoded = jsonDecode(trimmed);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static NeonAuthException _extractError(
    http.Response res, {
    required String fallback,
  }) {
    final map = _decodeJsonMap(res.body);
    final msg = (map?['message'] as String?) ??
        (map?['error'] as String?) ??
        fallback;
    final code = map?['code'] as String?;
    return NeonAuthException(msg, statusCode: res.statusCode, code: code);
  }
}

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/config/neon_config.dart';
import 'neon_auth_client.dart';

class NeonApiException implements Exception {
  const NeonApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  bool get isClientError => statusCode >= 400 && statusCode < 500;

  @override
  String toString() => 'NeonApiException($statusCode): $message';
}

/// Authenticated JSON client for the deployed HisabMate Neon Function API.
///
/// Automatically attaches `Authorization: Bearer <EdDSA JWT>` and retries once
/// on HTTP `401` after forcing a fresh JWT from [NeonAuthClient].
class NeonApiClient {
  NeonApiClient({
    required this._authClient,
    http.Client? httpClient,
    String? apiBaseUrl,
  })  : _client = httpClient ?? http.Client(),
        _apiBaseUrl = _stripTrailingSlash(apiBaseUrl ?? NeonConfig.apiBaseUrl);

  final NeonAuthClient _authClient;
  final http.Client _client;
  final String _apiBaseUrl;

  static String _stripTrailingSlash(String raw) {
    var s = raw.trim();
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    return s;
  }

  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, String>? queryParameters,
  }) {
    return _sendJson(
      method: 'GET',
      path: path,
      queryParameters: queryParameters,
    );
  }

  Future<Map<String, dynamic>> postJson(
    String path,
    Map<String, dynamic> body,
  ) {
    return _sendJson(method: 'POST', path: path, body: body);
  }

  Future<Map<String, dynamic>> putJson(
    String path,
    Map<String, dynamic> body,
  ) {
    return _sendJson(method: 'PUT', path: path, body: body);
  }

  Future<Map<String, dynamic>> patchJson(
    String path,
    Map<String, dynamic> body,
  ) {
    return _sendJson(method: 'PATCH', path: path, body: body);
  }

  Future<Map<String, dynamic>> deleteJson(
    String path, {
    Map<String, String>? queryParameters,
  }) {
    return _sendJson(
      method: 'DELETE',
      path: path,
      queryParameters: queryParameters,
    );
  }

  Future<Map<String, dynamic>> _sendJson({
    required String method,
    required String path,
    Map<String, String>? queryParameters,
    Map<String, dynamic>? body,
  }) async {
    Future<http.Response> execute(String jwt) async {
      final base = Uri.parse('$_apiBaseUrl$path');
      final uri = queryParameters == null || queryParameters.isEmpty
          ? base
          : base.replace(queryParameters: queryParameters);

      final headers = <String, String>{
        'Authorization': 'Bearer $jwt',
        'Accept': 'application/json',
        if (body != null) 'Content-Type': 'application/json',
      };

      final encoded = body == null ? null : jsonEncode(body);
      return switch (method) {
        'GET' => _client.get(uri, headers: headers),
        'POST' => _client.post(uri, headers: headers, body: encoded),
        'PUT' => _client.put(uri, headers: headers, body: encoded),
        'PATCH' => _client.patch(uri, headers: headers, body: encoded),
        'DELETE' => _client.delete(uri, headers: headers),
        _ => throw ArgumentError('Unsupported HTTP method: $method'),
      };
    }

    var jwt = await _authClient.getJwtToken();
    var res = await execute(jwt);

    if (res.statusCode == 401) {
      jwt = await _authClient.getJwtToken(forceRefresh: true);
      res = await execute(jwt);
    }

    final decoded = _tryDecodeMap(res.body);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      final msg = (decoded?['error'] as String?) ??
          (decoded?['message'] as String?) ??
          'Request failed (${res.statusCode})';
      throw NeonApiException(res.statusCode, msg);
    }

    return decoded ?? <String, dynamic>{};
  }

  static Map<String, dynamic>? _tryDecodeMap(String body) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return null;
    try {
      final parsed = jsonDecode(trimmed);
      return parsed is Map<String, dynamic> ? parsed : null;
    } catch (_) {
      return null;
    }
  }
}

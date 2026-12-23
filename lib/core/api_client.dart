import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'session_store.dart';

class ApiException implements Exception {
  final String message;
  final int statusCode;
  final Map<String, dynamic>? payload;

  ApiException(this.message, {this.statusCode = 0, this.payload});

  @override
  String toString() => message;
}

/// Authenticated REST client wrapping Codeat ERP `/flutter_api/*` and `/api/*` endpoints.
class ApiClient {
  final SessionStore session;
  final http.Client _http = http.Client();

  ApiClient(this.session);

  Uri uri(String path, [Map<String, dynamic>? query]) {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final raw = '${session.baseUrl}$normalizedPath';
    final parsed = Uri.parse(raw);
    if (query == null || query.isEmpty) return parsed;
    final cleanQuery = <String, String>{};
    query.forEach((key, value) {
      if (value != null && value.toString().isNotEmpty) {
        cleanQuery[key] = value.toString();
      }
    });
    return parsed.replace(queryParameters: cleanQuery);
  }

  String resolveUrl(String? path) {
    if (path == null || path.trim().isEmpty) return '';
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    final clean = path.startsWith('/') ? path : '/$path';
    return '${session.baseUrl}$clean';
  }

  Map<String, String> authHeaders({bool json = true}) {
    final headers = <String, String>{};
    if (json) headers['Content-Type'] = 'application/json';
    if (session.token != null && session.token!.isNotEmpty) {
      headers['Authorization'] = 'Bearer ${session.token}';
    }
    if (session.sessionToken != null && session.sessionToken!.isNotEmpty) {
      headers['x-session-token'] = session.sessionToken!;
    }
    return headers;
  }

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    return _send(() => _http.get(uri(path, query), headers: authHeaders()));
  }

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    bool skipAuthRedirect = false,
  }) async {
    return _send(
      () => _http.post(
        uri(path),
        headers: authHeaders(),
        body: jsonEncode(body ?? const <String, dynamic>{}),
      ),
      skipAuthRedirect: skipAuthRedirect,
    );
  }

  Future<Map<String, dynamic>> put(
    String path, {
    Map<String, dynamic>? body,
  }) async {
    return _send(
      () => _http.put(
        uri(path),
        headers: authHeaders(),
        body: jsonEncode(body ?? const <String, dynamic>{}),
      ),
    );
  }

  Future<Map<String, dynamic>> delete(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    return _send(
      () => _http.delete(uri(path, query), headers: authHeaders()),
    );
  }

  Future<Map<String, dynamic>> uploadFile(
    String path, {
    required String fieldName,
    required String filePath,
  }) async {
    try {
      final req = http.MultipartRequest('POST', uri(path));
      req.headers.addAll(authHeaders(json: false));
      req.files.add(await http.MultipartFile.fromPath(fieldName, filePath));
      final streamed = await req.send().timeout(const Duration(seconds: 25));
      final response = await http.Response.fromStream(streamed);
      return _decodeResponse(response);
    } on SocketException {
      throw ApiException('Cannot reach ${session.baseUrl}. Check server URL & network.');
    } on TimeoutException {
      throw ApiException('Upload timed out. Please try again.');
    }
  }

  Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() requestFn, {
    bool skipAuthRedirect = false,
  }) async {
    try {
      final response = await requestFn().timeout(const Duration(seconds: 20));
      return await _decodeResponse(response, skipAuthRedirect: skipAuthRedirect);
    } on ApiException {
      rethrow;
    } on SocketException {
      throw ApiException(
        'Cannot connect to ${session.baseUrl}. Verify server is running and URL is reachable.',
      );
    } on TimeoutException {
      throw ApiException('Server took too long to respond.');
    } catch (e) {
      throw ApiException('Unexpected error: $e');
    }
  }

  Future<Map<String, dynamic>> _decodeResponse(
    http.Response response, {
    bool skipAuthRedirect = false,
  }) async {
    Map<String, dynamic> decoded = <String, dynamic>{};
    if (response.body.isNotEmpty) {
      try {
        final raw = jsonDecode(response.body);
        if (raw is Map<String, dynamic>) {
          decoded = raw;
        }
      } catch (_) {
        decoded = {'error': 'Server returned invalid response (${response.statusCode})'};
      }
    }

    if (response.statusCode == 401 && !skipAuthRedirect) {
      final isExpired = decoded['sessionExpired'] == true;
      final msg = decoded['error']?.toString() ??
          (isExpired ? 'Logged in from another device.' : 'Session expired. Please sign in again.');
      await session.logout(notice: msg);
      throw ApiException(msg, statusCode: 401, payload: decoded);
    }

    if (response.statusCode < 200 || response.statusCode >= 300 || decoded['success'] == false) {
      final msg = decoded['error']?.toString() ??
          decoded['message']?.toString() ??
          'Request failed (${response.statusCode})';
      throw ApiException(msg, statusCode: response.statusCode, payload: decoded);
    }

    return decoded;
  }
}

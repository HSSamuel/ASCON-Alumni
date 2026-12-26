import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config.dart';
import '../config/storage_config.dart';

typedef JsonMap = Map<String, dynamic>;
typedef HeaderMap = Map<String, String>;

class ApiException implements Exception {
  final String message;
  final int? statusCode;

  ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class ApiClient {
  static final ApiClient _instance = ApiClient._internal();
  factory ApiClient() => _instance;
  ApiClient._internal();

  final http.Client _client = http.Client();
  final _secureStorage = StorageConfig.storage;
  String? _memoryToken;
  int _authEpoch = 0;
  int _logoutEpoch = 0;
  Future<String?>? _refreshInFlight;

  Future<String?> Function()? onTokenRefresh;

  void setAuthToken(String token) {
    _authEpoch++;
    _memoryToken = token;
  }

  void clearAuthToken() {
    _authEpoch++;
    _logoutEpoch++;
    _memoryToken = null;
  }

  Uri _buildUri(String endpoint) {
    final base = AppConfig.baseUrl.endsWith('/')
        ? AppConfig.baseUrl.substring(0, AppConfig.baseUrl.length - 1)
        : AppConfig.baseUrl;
    final path = endpoint.startsWith('/') ? endpoint : '/$endpoint';
    return Uri.parse('$base$path');
  }

  Future<HeaderMap> _getSecureHeaders({bool includeJsonContentType = true}) async {
    final int readEpoch = _authEpoch;
    String? token = _memoryToken;
    if (token == null) {
      try {
        token = await _secureStorage.read(key: 'auth_token');
      } catch (e) {
        debugPrint("⚠️ Secure storage read failed: $e");
      }
    }

    // One-time migration for legacy SharedPreferences tokens, then wipe plaintext copy
    if (token == null) {
      final prefs = await SharedPreferences.getInstance();
      final legacyToken = prefs.getString('auth_token');
      if (legacyToken != null && legacyToken.isNotEmpty) {
        token = legacyToken;
        try {
          await _secureStorage.write(key: 'auth_token', value: legacyToken);
          await prefs.remove('auth_token');
        } catch (e) {
          debugPrint("⚠️ Secure storage migration write failed: $e");
        }
      }
    }

    if (token != null && token.isNotEmpty && readEpoch == _authEpoch) {
      _memoryToken = token;
    }

    return {
      if (includeJsonContentType) 'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'auth-token': token,
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  Future<JsonMap> post(String endpoint, JsonMap body,
      {bool requiresAuth = true}) async {
    return _request(
      (headers) => _client.post(
        _buildUri(endpoint),
        headers: headers,
        body: jsonEncode(body),
      ),
      requiresAuth: requiresAuth,
    );
  }

  Future<JsonMap> put(String endpoint, JsonMap body,
      {bool requiresAuth = true}) async {
    return _request(
      (headers) => _client.put(
        _buildUri(endpoint),
        headers: headers,
        body: jsonEncode(body),
      ),
      requiresAuth: requiresAuth,
    );
  }

  Future<JsonMap> get(String endpoint, {bool requiresAuth = true}) async {
    return _request(
      (headers) => _client.get(
        _buildUri(endpoint),
        headers: headers,
      ),
      requiresAuth: requiresAuth,
    );
  }

  Future<JsonMap> delete(
    String endpoint, {
    JsonMap? body,
    bool requiresAuth = true,
  }) async {
    return _request(
      (headers) => _client.delete(
        _buildUri(endpoint),
        headers: headers,
        body: body != null ? jsonEncode(body) : null,
      ),
      requiresAuth: requiresAuth,
    );
  }

  /// Sends a multipart form-data request with automatic 401 token refresh and retry.
  /// Pass [buildFiles] as a factory so fresh file streams are created if a retry occurs.
  Future<JsonMap> multipart(
    String method,
    String endpoint, {
    Map<String, String> fields = const {},
    Future<List<http.MultipartFile>> Function()? buildFiles,
    bool requiresAuth = true,
  }) async {
    return _request(
      (headers) async {
        final request = http.MultipartRequest(method, _buildUri(endpoint));
        request.headers.addAll(headers);
        request.fields.addAll(fields);
        if (buildFiles != null) {
          final files = await buildFiles();
          request.files.addAll(files);
        }
        final streamed = await _client.send(request).timeout(AppConfig.apiTimeout);
        return http.Response.fromStream(streamed).timeout(AppConfig.apiTimeout);
      },
      requiresAuth: requiresAuth,
      includeJsonContentType: false,
    );
  }

  Future<JsonMap> _request(
    Future<http.Response> Function(HeaderMap headers) req, {
    bool requiresAuth = true,
    bool includeJsonContentType = true,
  }) async {
    try {
      final int startLogoutEpoch = _logoutEpoch;
      final HeaderMap initialHeaders = requiresAuth
          ? await _getSecureHeaders(
              includeJsonContentType: includeJsonContentType)
          : {if (includeJsonContentType) 'Content-Type': 'application/json'};
      final String? usedToken = initialHeaders['auth-token'];

      var response = await req(initialHeaders).timeout(AppConfig.apiTimeout);

      if (requiresAuth && response.statusCode == 401 && onTokenRefresh != null) {
        String? nextToken;
        // Reuse already-rotated token if another in-flight request refreshed it first
        if (startLogoutEpoch == _logoutEpoch &&
            _memoryToken != null &&
            _memoryToken!.isNotEmpty &&
            _memoryToken != usedToken) {
          nextToken = _memoryToken;
        } else if (startLogoutEpoch == _logoutEpoch) {
          debugPrint("🔄 401 Detected. Attempting Refresh...");
          try {
            _refreshInFlight ??= onTokenRefresh!().whenComplete(() {
              _refreshInFlight = null;
            });
            nextToken = await _refreshInFlight;
          } catch (refreshErr) {
            debugPrint("⚠️ Token refresh callback threw: $refreshErr");
            nextToken = null;
          }
        }

        if (startLogoutEpoch == _logoutEpoch &&
            nextToken != null &&
            nextToken.isNotEmpty) {
          if (_memoryToken != nextToken) {
            setAuthToken(nextToken);
          }
          debugPrint("✅ Token Refreshed. Retrying Request...");
          final retryHeaders = await _getSecureHeaders(
              includeJsonContentType: includeJsonContentType);
          response = await req(retryHeaders).timeout(AppConfig.apiTimeout);
        }
      }

      return _processResponse(response);
    } on TimeoutException {
      throw ApiException(
        'Server is taking too long to respond. Please check your connection.',
        statusCode: 408,
      );
    } on SocketException {
      throw ApiException(
        'No internet connection. Please try again later.',
        statusCode: 0,
      );
    } on http.ClientException {
      throw ApiException(
        'Unable to reach the server. Please check your internet connection.',
        statusCode: 0,
      );
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException('Connection error: $e');
    }
  }

  Map<String, dynamic> _processResponse(http.Response response) {
    dynamic body;
    try {
      body = response.body.isNotEmpty ? jsonDecode(response.body) : {};
    } catch (_) {
      body = {};
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return {
        'success': true,
        'statusCode': response.statusCode,
        'data': body,
      };
    } else {
      final errorMessage = (body is Map && body['message'] != null)
          ? body['message'].toString()
          : (body is Map && body['error'] != null)
              ? body['error'].toString()
              : 'Request failed with status ${response.statusCode}';

      throw ApiException(errorMessage, statusCode: response.statusCode);
    }
  }
}
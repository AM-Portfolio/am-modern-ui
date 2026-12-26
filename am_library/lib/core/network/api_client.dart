import 'dart:convert';
import 'dart:io';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../errors/api_exception.dart';
import '../services/secure_storage_service.dart';
import '../utils/logger.dart';
import '../telemetry/product_telemetry.dart';
import '../di/service_registry.dart';
import 'api_http_client_stub.dart'
    if (dart.library.html) 'api_http_client_web.dart' as platform_http;

/// Base API client for handling HTTP requests
class ApiClient {
  /// Constructor — [baseUrl] must come from ConfigService / EnvDomains / DI.
  /// Falls back to same-origin (web) so cluster never needs a baked host.
  ApiClient({String? baseUrl, http.Client? client, String? category})
      : baseUrl = _resolveBaseUrl(baseUrl),
        category = category ?? 'API',
        _client = client ?? platform_http.createPlatformHttpClient();

  /// Auth package can register its refresh flow without making this shared
  /// networking package depend on the auth UI package.
  static Future<bool> Function()? _refreshAuthToken;

  static void configureAuthTokenRefresh(
    Future<bool> Function() refreshAuthToken,
  ) {
    _refreshAuthToken = refreshAuthToken;
  }

  /// Optional callback invoked once when auth refresh fails so the host app
  /// can clear tokens and redirect to login without coupling this shared
  /// networking package to the auth UI or router packages.
  static void Function()? _onSessionExpired;

  /// Single-flight guard so parallel 401/expired-token requests trigger
  /// [_onSessionExpired] only once until a valid token is attached again.
  static bool _sessionExpiredNotified = false;

  static void configureSessionExpired(void Function() onSessionExpired) {
    _onSessionExpired = onSessionExpired;
  }

  static void _notifySessionExpiredOnce() {
    if (_sessionExpiredNotified) return;
    _sessionExpiredNotified = true;
    _onSessionExpired?.call();
  }

  static String _resolveBaseUrl(String? baseUrl) {
    if (baseUrl != null && baseUrl.isNotEmpty) return baseUrl;
    if (kIsWeb) {
      final origin = Uri.base.origin;
      if (origin.isNotEmpty) return origin;
    }
    return '';
  }

  /// Base URL for API requests
  final String baseUrl;

  /// Category for telemetry
  final String category;

  /// HTTP client for making requests
  final http.Client _client;

  /// In-flight GET futures keyed by method+uri so duplicate UI fans share one call.
  final Map<String, Future<dynamic>> _inFlightGets = {};

  /// In-flight read-only analytical POST futures so parallel widgets share one request.
  final Map<String, Future<dynamic>> _inFlightPosts = {};

  static bool _isReadOnlyAnalyticalPost(Uri uri) {
    final p = uri.path;
    return p.contains('/v1/analytics/') ||
        p.endsWith('/fundamentals') ||
        p.endsWith('/batch-search');
  }

  /// Default timeout for HTTP requests (overridable per call).
  static const Duration defaultTimeout = Duration(seconds: 30);

  /// Get authentication token from secure storage
  Future<String?> _getAuthToken() async {
    final secureStorage = SecureStorageService();
    final token = await secureStorage.getAccessToken();
    AppLogger.debug(
      '🔐 Auth token present: ${token != null}',
      tag: 'ApiClient',
    );
    return token;
  }

  /// Match [AuthInterceptor]: only real JWTs go on Authorization.
  /// Cookie / BFF markers must not be sent as Bearer (causes 401).
  static bool _shouldAttachBearer(String token) {
    if (token == 'bff_cookie_session' || token.startsWith('web-access-')) {
      return false;
    }
    return token.split('.').length >= 3;
  }

  /// Create headers with authentication token
  Future<Map<String, String>> _createHeaders({
    Map<String, String>? additionalHeaders,
    bool requireAuth = true,
  }) async {
    var token = requireAuth ? await _getAuthToken() : null;
    // An expired JWT is intentionally returned as null by getAccessToken().
    // Detect that case and refresh before sending the request, so authenticated
    // calls never go out without Authorization and fail immediately with 401.
    if (requireAuth && (token == null || token.isEmpty)) {
      final storage = SecureStorageService();
      final storedToken = await storage.getAccessToken(checkExpiry: false);
      if (storedToken == null || _shouldAttachBearer(storedToken)) {
        final refreshed = await _refreshAuthToken?.call() ?? false;
        if (refreshed) {
          token = await _getAuthToken();
        } else if (_refreshAuthToken != null) {
          // Single-flight guard prevents parallel unauthenticated calls from
          // spamming session-expired redirects.
          _notifySessionExpiredOnce();
        }
      }
    }
    final attach =
        token != null && token.isNotEmpty && _shouldAttachBearer(token);

    if (attach) {
      _sessionExpiredNotified = false;
      AppLogger.debug('Attach token to header (length: ${token.length})');
    } else {
      final isSameOriginBff = kIsWeb &&
          token != null &&
          token.isNotEmpty &&
          !_shouldAttachBearer(token) &&
          (baseUrl.isEmpty || baseUrl == Uri.base.origin);
      if (requireAuth && !isSameOriginBff) {
        // Fail fast when no attachable JWT remains after refresh so
        // unauthenticated requests never hit the server and cascade 401s.
        _notifySessionExpiredOnce();
        throw ApiException('Session expired', statusCode: 401);
      }
      AppLogger.debug(
        'No Bearer auth for request (requireAuth: $requireAuth, token: ${token == null ? 'null' : 'present-non-jwt'})',
      );
    }

    return {
      'Content-Type': 'application/json',
      if (attach) 'Authorization': 'Bearer $token',
      if (additionalHeaders != null) ...additionalHeaders,
    };
  }

  /// Build URI from endpoint, handling both complete URLs and relative paths
  /// Automatically replaces localhost with 10.0.2.2 for Android emulator compatibility
  Uri _buildUri(String endpoint, {Map<String, dynamic>? queryParams}) {
    var finalEndpoint = endpoint;
    var finalBaseUrl = baseUrl;

    AppLogger.debug(
      '🌐 URI Building - Original endpoint: $endpoint, baseUrl: $baseUrl',
      tag: 'ApiClient',
    );

    // Replace localhost with 10.0.2.2 for Android platform (mobile/emulator)
    if (!kIsWeb && Platform.isAndroid) {
      finalEndpoint = _replaceLocalhostForAndroid(finalEndpoint);
      finalBaseUrl = _replaceLocalhostForAndroid(finalBaseUrl);
      AppLogger.debug(
        '🌐 Android detected - Transformed endpoint: $finalEndpoint, baseUrl: $finalBaseUrl',
        tag: 'ApiClient',
      );
    }

    Uri finalUri;
    // Check if endpoint is already a complete URL (contains protocol)
    if (finalEndpoint.startsWith('http://') ||
        finalEndpoint.startsWith('https://')) {
      finalUri = Uri.parse(finalEndpoint).replace(queryParameters: queryParams);
      AppLogger.debug(
        '🌐 Complete URL detected - Final URI: $finalUri',
        tag: 'ApiClient',
      );
    } else {
      // For relative endpoints, combine with base URL
      final cleanEndpoint = finalEndpoint.startsWith('/')
          ? finalEndpoint.substring(1)
          : finalEndpoint;
      final combinedUrl = '$finalBaseUrl/$cleanEndpoint';
      finalUri = Uri.parse(combinedUrl).replace(queryParameters: queryParams);
      AppLogger.debug(
        '🌐 Relative endpoint - Combined URL: $combinedUrl, Final URI: $finalUri',
        tag: 'ApiClient',
      );
    }

    return finalUri;
  }

  /// Replace localhost with 10.0.2.2 for Android emulator compatibility
  String _replaceLocalhostForAndroid(String url) =>
      url.replaceAll('localhost', '10.0.2.2');

  /// Handle HTTP response
  T _handleResponse<T>(
    http.Response response,
    T Function(dynamic data) parser,
  ) {
    AppLogger.debug(
      '📥 Response received - Status: ${response.statusCode}, Body length: ${response.body.length}',
      tag: 'ApiClient',
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      try {
        if (response.body.isEmpty) {
          return parser(null);
        }
        // Flutter web-server / gateway SPA shells return HTML with 200 for
        // unknown paths (e.g. missing `/portfolio` prefix). Surface that
        // clearly instead of a raw FormatException.
        final trimmed = response.body.trimLeft();
        if (trimmed.startsWith('<')) {
          throw ApiException(
            'Unexpected HTML from API (wrong base URL or gateway SPA fallback)',
            statusCode: response.statusCode,
          );
        }
        final dynamic data = jsonDecode(response.body);
        return parser(data);
      } catch (e) {
        if (e is ApiException) rethrow;
        AppLogger.error('❌ JSON parsing failed', tag: 'ApiClient', error: e);
        rethrow;
      }
    } else {
      // 4xx errors should NOT be retried (except maybe 408)
      // 5xx errors WILL be retried by _requestWithRetry if it catches this ApiException
      String message = 'Unknown error';
      dynamic errorBody;
      try {
        final errorData = jsonDecode(response.body);
        errorBody = errorData is Map ? errorData : null;
        if (errorData is Map) {
          message = (errorData['message'] ??
                  errorData['error'] ??
                  errorData['detail'] ??
                  message)
              .toString();
          if (errorData['detail'] is Map) {
            message = errorData['detail'].toString();
          }
          // A validation list repeats what was sent (`input`); keep only why.
          final detail = errorData['detail'];
          if (detail is List) {
            message = detail
                .whereType<Map>()
                .map((e) => '${(e['loc'] as List?)?.join('.') ?? '?'}: ${e['msg'] ?? 'invalid'}')
                .join('; ');
          }
          // Surface field-level validation (e.g. createdBy @NotBlank) in the UI.
          final errors = errorData['errors'];
          if (errors is List && errors.isNotEmpty) {
            final fields = errors.map((e) {
              if (e is Map) {
                final field = e['field'] ?? e['name'] ?? '';
                final msg = e['message'] ?? e['defaultMessage'] ?? e.toString();
                return field.toString().isEmpty
                    ? msg.toString()
                    : '$field: $msg';
              }
              return e.toString();
            }).join('; ');
            if (fields.isNotEmpty) {
              message = '$message ($fields)';
            }
          }
        } else if (errorData is String && errorData.isNotEmpty) {
          message = errorData;
        }
      } catch (_) {
        message = 'Error ${response.statusCode}: ${response.reasonPhrase}';
      }

      throw ApiException(
        message,
        statusCode: response.statusCode,
        data: errorBody,
      );
    }
  }

  /// Helper to wrap requests with retry logic
  Future<T> _requestWithRetry<T>(
    Future<T> Function(int attempt) request, {
    bool retryOnTimeout = true,
    int maxAttempts = 3,
  }) async {
    int attempt = 0;

    while (true) {
      attempt++;
      try {
        return await request(attempt);
      } catch (e) {
        bool shouldRetry = true;

        if (e is ApiException) {
          // Don't retry client errors (4xx) except maybe request timeout
          if (e.statusCode != null &&
              e.statusCode! >= 400 &&
              e.statusCode! < 500) {
            if (e.statusCode != 408) {
              shouldRetry = false;
            }
          }
        } else if (e is TimeoutException) {
          shouldRetry = retryOnTimeout;
        }

        if (!shouldRetry || attempt >= maxAttempts) {
          if (attempt >= maxAttempts) {
            AppLogger.error(
              '❌ Request failed after $maxAttempts attempts',
              tag: 'ApiClient',
              error: e,
            );
          }
          rethrow;
        }

        AppLogger.warning(
          '⚠️ Request attempt $attempt failed (Status: ${e is ApiException ? e.statusCode : "Network"}). Retrying...',
          tag: 'ApiClient',
        );

        // Delay before retry - exponential backoff: 1s, 2s
        await Future.delayed(Duration(seconds: attempt));
      }
    }
  }

  /// Make GET request
  Future<T> get<T>(
    String endpoint, {
    required T Function(dynamic data) parser,
    Map<String, String>? headers,
    Map<String, dynamic>? queryParams,
    bool requireAuth = true,
    Duration? timeout,
  }) async {
    final uri = _buildUri(endpoint, queryParams: queryParams);
    final dedupeKey = 'GET:${uri.toString()}';
    final existing = _inFlightGets[dedupeKey];
    if (existing != null) {
      final shared = await existing;
      return parser(shared);
    }

    final effectiveTimeout = timeout ?? defaultTimeout;
    late final Future<dynamic> rawFuture;
    rawFuture = _requestWithRetry((attempt) async {
      final stopwatch = Stopwatch()..start();
      try {
        final requestHeaders = await _createHeaders(
          additionalHeaders: headers,
          requireAuth: requireAuth,
        );

        AppLogger.info(
          '🚀 GET Request - Full endpoint: ${uri.toString()}',
          tag: 'ApiClient',
        );
        AppLogger.apiRequest(
          'GET',
          uri.toString(),
          tag: 'ApiClient',
          headers: requestHeaders,
        );

        final response =
            await _client.get(uri, headers: requestHeaders).timeout(
                  effectiveTimeout,
                  onTimeout: () => throw TimeoutException(
                    'GET timed out after ${effectiveTimeout.inSeconds}s',
                  ),
                );
        stopwatch.stop();

        ServiceRegistry.telemetry.recordApi(
          category,
          'GET',
          uri.path,
          response.statusCode,
          duration: stopwatch.elapsed,
          extra: {'full_url': uri.toString(), 'attempt': attempt},
        );
        ProductTelemetry.instance.apiTiming(
          method: 'GET',
          path: uri.path,
          status: response.statusCode,
          durationMs: stopwatch.elapsedMilliseconds,
          category: category,
        );

        AppLogger.apiResponse(
          'GET',
          uri.toString(),
          response.statusCode,
          tag: 'ApiClient',
          duration: stopwatch.elapsedMilliseconds,
        );

        // Store decoded JSON (pre-parser) so coalesced callers can re-parse.
        if (response.statusCode >= 200 && response.statusCode < 300) {
          if (response.body.isEmpty) {
            return null;
          }
          final trimmed = response.body.trimLeft();
          if (trimmed.startsWith('<')) {
            throw ApiException(
              'Unexpected HTML from API (wrong base URL or gateway SPA fallback)',
              statusCode: response.statusCode,
            );
          }
          return jsonDecode(response.body);
        }
        return _handleResponse(response, (data) => data);
      } catch (e) {
        stopwatch.stop();
        AppLogger.error(
          'GET request failed - Endpoint: $endpoint, Full URI: ${uri.toString()}',
          tag: 'ApiClient',
          error: e,
          stackTrace: StackTrace.current,
        );

        if (e is ApiException) {
          rethrow;
        }
        if (e is TimeoutException) {
          throw ApiException('Request timed out: ${e.message}');
        }
        throw ApiException('Network error: ${e.toString()}');
      }
    }, retryOnTimeout: false);
    _inFlightGets[dedupeKey] = rawFuture;
    try {
      final raw = await rawFuture;
      return parser(raw);
    } finally {
      if (identical(_inFlightGets[dedupeKey], rawFuture)) {
        _inFlightGets.remove(dedupeKey);
      }
    }
  }

  /// Make POST request
  Future<T> post<T>(
    String endpoint, {
    required T Function(dynamic data) parser,
    Map<String, String>? headers,
    Map<String, dynamic>? queryParams,
    body,
    bool requireAuth = true,
    Duration? timeout,
    bool? dedupeInFlight,
  }) async {
    final uri = _buildUri(endpoint, queryParams: queryParams);
    final shouldDedupe = dedupeInFlight ?? _isReadOnlyAnalyticalPost(uri);
    final String? dedupeKey = shouldDedupe
        ? 'POST:${uri.toString()}:${body != null ? jsonEncode(body) : ''}'
        : null;
    if (dedupeKey != null) {
      final existing = _inFlightPosts[dedupeKey];
      if (existing != null) {
        final shared = await existing;
        return parser(shared);
      }
    }

    final effectiveTimeout = timeout ?? defaultTimeout;
    late final Future<dynamic> rawFuture;
    rawFuture = _requestWithRetry((attempt) async {
      final stopwatch = Stopwatch()..start();
      try {
        final requestHeaders = await _createHeaders(
          additionalHeaders: headers,
          requireAuth: requireAuth,
        );

        AppLogger.info(
          '🚀 POST Request - Full endpoint: ${uri.toString()}',
          tag: 'ApiClient',
        );
        AppLogger.apiRequest(
          'POST',
          uri.toString(),
          tag: 'ApiClient',
          headers: requestHeaders,
          body: body,
        );

        final response = await _client
            .post(
              uri,
              headers: requestHeaders,
              body: body != null ? jsonEncode(body) : null,
            )
            .timeout(
              effectiveTimeout,
              onTimeout: () => throw TimeoutException(
                'POST timed out after ${effectiveTimeout.inSeconds}s',
              ),
            );

        stopwatch.stop();

        // Record Telemetry
        ServiceRegistry.telemetry.recordApi(
          category,
          'POST',
          uri.path,
          response.statusCode,
          duration: stopwatch.elapsed,
          extra: {'full_url': uri.toString(), 'attempt': attempt},
        );
        ProductTelemetry.instance.apiTiming(
          method: 'POST',
          path: uri.path,
          status: response.statusCode,
          durationMs: stopwatch.elapsedMilliseconds,
          category: category,
        );

        AppLogger.apiResponse(
          'POST',
          uri.toString(),
          response.statusCode,
          tag: 'ApiClient',
          duration: stopwatch.elapsedMilliseconds,
        );

        if (dedupeKey != null &&
            response.statusCode >= 200 &&
            response.statusCode < 300) {
          if (response.body.isEmpty) {
            return null;
          }
          final trimmed = response.body.trimLeft();
          if (trimmed.startsWith('<')) {
            throw ApiException(
              'Unexpected HTML from API (wrong base URL or gateway SPA fallback)',
              statusCode: response.statusCode,
            );
          }
          return jsonDecode(response.body);
        }
        return _handleResponse(response, dedupeKey != null ? (d) => d : parser);
      } catch (e) {
        stopwatch.stop();
        AppLogger.error(
          'POST request failed - Endpoint: $endpoint, Full URI: ${uri.toString()}',
          tag: 'ApiClient',
          error: e,
          stackTrace: StackTrace.current,
        );

        if (e is ApiException) {
          rethrow;
        }
        if (e is TimeoutException) {
          throw ApiException('Request timed out: ${e.message}');
        }
        throw ApiException('Network error: ${e.toString()}');
      }
    }, retryOnTimeout: false);

    if (dedupeKey == null) {
      return await rawFuture as T;
    }
    _inFlightPosts[dedupeKey] = rawFuture;
    try {
      final raw = await rawFuture;
      return parser(raw);
    } finally {
      if (identical(_inFlightPosts[dedupeKey], rawFuture)) {
        _inFlightPosts.remove(dedupeKey);
      }
    }
  }

  /// Make PUT request
  Future<T> put<T>(
    String endpoint, {
    required T Function(dynamic data) parser,
    Map<String, String>? headers,
    Map<String, dynamic>? queryParams,
    body,
    bool requireAuth = true,
    Duration? timeout,
  }) async {
    final effectiveTimeout = timeout ?? defaultTimeout;
    return _requestWithRetry((attempt) async {
      try {
        final uri = _buildUri(endpoint, queryParams: queryParams);

        final requestHeaders = await _createHeaders(
          additionalHeaders: headers,
          requireAuth: requireAuth,
        );

        final stopwatch = Stopwatch()..start();
        final response = await _client
            .put(
              uri,
              headers: requestHeaders,
              body: body != null ? jsonEncode(body) : null,
            )
            .timeout(
              effectiveTimeout,
              onTimeout: () => throw TimeoutException(
                'PUT timed out after ${effectiveTimeout.inSeconds}s',
              ),
            );
        stopwatch.stop();

        // Record Telemetry
        ServiceRegistry.telemetry.recordApi(
          category,
          'PUT',
          uri.path,
          response.statusCode,
          duration: stopwatch.elapsed,
          extra: {'full_url': uri.toString(), 'attempt': attempt},
        );
        ProductTelemetry.instance.apiTiming(
          method: 'PUT',
          path: uri.path,
          status: response.statusCode,
          durationMs: stopwatch.elapsedMilliseconds,
          category: category,
        );

        return _handleResponse(response, parser);
      } catch (e) {
        if (e is ApiException) {
          rethrow;
        }
        if (e is TimeoutException) {
          throw ApiException('Request timed out: ${e.message}');
        }
        throw ApiException('Network error: ${e.toString()}');
      }
    }, retryOnTimeout: false);
  }

  /// Make PATCH request
  Future<T> patch<T>(
    String endpoint, {
    required T Function(dynamic data) parser,
    Map<String, String>? headers,
    Map<String, dynamic>? queryParams,
    body,
    bool requireAuth = true,
    Duration? timeout,
  }) async {
    final effectiveTimeout = timeout ?? defaultTimeout;
    return _requestWithRetry((attempt) async {
      final uri = _buildUri(endpoint, queryParams: queryParams);
      final requestHeaders = await _createHeaders(
        additionalHeaders: headers,
        requireAuth: requireAuth,
      );
      try {
        final stopwatch = Stopwatch()..start();
        final response = await _client
            .patch(
              uri,
              headers: requestHeaders,
              body: body != null ? jsonEncode(body) : null,
            )
            .timeout(effectiveTimeout);
        stopwatch.stop();
        ServiceRegistry.telemetry.recordApi(
          category,
          'PATCH',
          uri.path,
          response.statusCode,
          duration: stopwatch.elapsed,
          extra: {'full_url': uri.toString(), 'attempt': attempt},
        );
        ProductTelemetry.instance.apiTiming(
          method: 'PATCH',
          path: uri.path,
          status: response.statusCode,
          durationMs: stopwatch.elapsedMilliseconds,
          category: category,
        );
        return _handleResponse(response, parser);
      } catch (e) {
        if (e is ApiException) rethrow;
        if (e is TimeoutException) {
          throw ApiException('PATCH timed out: ${e.message}');
        }
        throw ApiException('Network error: ${e.toString()}');
      }
    }, retryOnTimeout: false);
  }

  /// Make DELETE request
  Future<T> delete<T>(
    String endpoint, {
    required T Function(dynamic data) parser,
    Map<String, String>? headers,
    Map<String, dynamic>? queryParams,
    body,
    bool requireAuth = true,
    Duration? timeout,
    bool retry = true,
  }) async {
    final effectiveTimeout = timeout ?? defaultTimeout;
    return _requestWithRetry((attempt) async {
      try {
        final uri = _buildUri(endpoint, queryParams: queryParams);

        final requestHeaders = await _createHeaders(
          additionalHeaders: headers,
          requireAuth: requireAuth,
        );

        final stopwatch = Stopwatch()..start();
        final response = await _client
            .delete(
              uri,
              headers: requestHeaders,
              body: body != null ? jsonEncode(body) : null,
            )
            .timeout(
              effectiveTimeout,
              onTimeout: () => throw TimeoutException(
                'DELETE timed out after ${effectiveTimeout.inSeconds}s',
              ),
            );
        stopwatch.stop();

        // Record Telemetry
        ServiceRegistry.telemetry.recordApi(
          category,
          'DELETE',
          uri.path,
          response.statusCode,
          duration: stopwatch.elapsed,
          extra: {'full_url': uri.toString(), 'attempt': attempt},
        );
        ProductTelemetry.instance.apiTiming(
          method: 'DELETE',
          path: uri.path,
          status: response.statusCode,
          durationMs: stopwatch.elapsedMilliseconds,
          category: category,
        );

        return _handleResponse(response, parser);
      } catch (e) {
        if (e is ApiException) {
          rethrow;
        }
        if (e is TimeoutException) {
          throw ApiException('Request timed out: ${e.message}');
        }
        throw ApiException('Network error: ${e.toString()}');
      }
    }, retryOnTimeout: false, maxAttempts: retry ? 3 : 1);
  }

  /// Allow the next GET to start a new request without cancelling existing callers.
  void forgetInFlightGet(String endpoint) {
    _inFlightGets.remove('GET:${_buildUri(endpoint)}');
  }

  /// Close the HTTP client
  void dispose() {
    _client.close();
  }
}

/// API response wrapper
class ApiResponse<T> {
  /// Constructor for successful response
  ApiResponse.success(this.data) : error = null;

  /// Constructor for error response
  ApiResponse.error(this.error) : data = null;

  /// Response data
  final T? data;

  /// Error message if request failed
  final String? error;

  /// Whether the request was successful
  bool get isSuccess => error == null && data != null;
}

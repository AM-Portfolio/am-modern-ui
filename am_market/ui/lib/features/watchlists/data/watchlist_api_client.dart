import 'package:dio/dio.dart';
import 'package:am_common/am_common.dart' hide ApiClient;
import 'package:am_auth_ui/am_auth_ui.dart';
import 'models/watchlist_model.dart';

class WatchlistApiClient {
  final Dio _dio;

  /// Use the shared authenticated client by default. It attaches the current
  /// bearer token and refreshes/retries once when the access token expires.
  WatchlistApiClient({Dio? dio}) : _dio = dio ?? _authenticatedMarketDio();

  static Dio _authenticatedMarketDio() {
    final configuredBaseUrl = EnvDomains.market;
    // Native unit tests have no configured origin; production config always
    // supplies an absolute market URL before this client is constructed.
    final baseUrl = Uri.tryParse(configuredBaseUrl)?.hasScheme == true
        ? configuredBaseUrl
        : 'http://localhost';
    final dio = Dio(BaseOptions(baseUrl: baseUrl));
    // Resolve auth restoration before the first request so a page-open race
    // cannot send an anonymous watchlist call.
    dio.interceptors.add(WatchlistAuthReadyInterceptor());
    // Reuse the central token/refresh policy while keeping the market base URL
    // local to this client; auth endpoints use their own Dio base configuration.
    AuthProviders.attachAuthInterceptor(dio);
    return dio;
  }

  /// Exposed for focused client tests; production callers use the methods below.
  Dio get dio => _dio;

  Future<List<Watchlist>> getWatchlists() async {
    final response = await _dio.get('/v1/watchlists');
    final data = response.data as List;
    return data
        .map((json) => Watchlist.fromJson(json as Map<String, dynamic>))
        .toList();
  }

  Future<Watchlist> createWatchlist(String name) async {
    final response = await _dio.post('/v1/watchlists', data: {'name': name});
    return Watchlist.fromJson(response.data as Map<String, dynamic>);
  }

  Future<Watchlist> updateWatchlist(String id, String name) async {
    final response = await _dio.put('/v1/watchlists/$id', data: {'name': name});
    return Watchlist.fromJson(response.data as Map<String, dynamic>);
  }

  Future<void> deleteWatchlist(String id) async {
    await _dio.delete('/v1/watchlists/$id');
  }

  Future<List<WatchlistItem>> getWatchlistItems(String id) async {
    final response = await _dio.get('/v1/watchlists/$id/items');
    final data = response.data as List;
    return data
        .map((json) => WatchlistItem.fromJson(json as Map<String, dynamic>))
        .toList();
  }

  Future<WatchlistItem> addStock(String id, String symbol) async {
    final response =
        await _dio.post('/v1/watchlists/$id/items', data: {'symbol': symbol});
    return WatchlistItem.fromJson(response.data as Map<String, dynamic>);
  }

  Future<void> removeStock(String id, String symbol) async {
    await _dio.delete('/v1/watchlists/$id/items/$symbol');
  }

  Future<List<WatchlistCheckStatus>> checkStockInWatchlists(
      String symbol) async {
    final response = await _dio.get('/v1/watchlists/check/$symbol');
    final data = response.data as List;
    return data
        .map((json) =>
            WatchlistCheckStatus.fromJson(json as Map<String, dynamic>))
        .toList();
  }

  Future<Map<String, Map<String, dynamic>>> getLiveLTP(
      List<String> symbols) async {
    if (symbols.isEmpty) return {};
    try {
      final response = await _dio.get(
        '/v1/market-data/live-ltp',
        queryParameters: {
          'symbols': symbols.join(','),
          'isIndexSymbol': 'false',
          'timeframe': '1D',
          'refresh': 'false',
        },
      );
      if (response.data is Map && response.data['data'] is Map) {
        final dataMap = response.data['data'] as Map;
        return dataMap.map((key, val) => MapEntry(key.toString().toUpperCase(),
            (val as Map).cast<String, dynamic>()));
      }
    } catch (e) {
      // ignore
    }
    return {};
  }

  Future<Map<String, String>> getInstrumentNames(List<String> symbols) async {
    if (symbols.isEmpty) return {};
    try {
      final response = await _dio.post(
        '/v1/instruments/search',
        data: {'tradingSymbols': symbols},
      );
      if (response.data is List) {
        final res = <String, String>{};
        for (final item in response.data as List) {
          if (item is Map) {
            final sym = item['trading_symbol'] ??
                item['tradingSymbol'] ??
                item['symbol'];
            final name =
                item['name'] ?? item['company_name'] ?? item['companyName'];
            if (sym != null && name != null) {
              res[sym.toString().toUpperCase()] = name.toString();
            }
          }
        }
        return res;
      }
    } catch (_) {}
    return {};
  }
}

/// Ensures the initial protected request has a real JWT before it reaches the
/// server. Expired JWTs are still handled by [AuthInterceptor]'s 401 retry.
class WatchlistAuthReadyInterceptor extends Interceptor {
  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    var token = await AuthProviders.secureStorageService.getAccessToken();
    if (!_isJwt(token)) {
      await AuthProviders.tokenRefreshService.refreshAccessToken();
      token = await AuthProviders.secureStorageService.getAccessToken();
    }

    if (!_isJwt(token)) {
      handler.reject(
        DioException(
          requestOptions: options,
          type: DioExceptionType.unknown,
          message: 'Authentication is required before loading watchlists',
        ),
      );
      return;
    }

    handler.next(options);
  }

  static bool _isJwt(String? token) =>
      token != null && token.isNotEmpty && token.split('.').length >= 3;
}

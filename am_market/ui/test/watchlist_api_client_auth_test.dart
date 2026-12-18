import 'package:flutter_test/flutter_test.dart';
import 'package:am_auth_ui/am_auth_ui.dart';
import 'package:am_common/am_common.dart';

import 'package:am_market_ui/features/watchlists/data/watchlist_api_client.dart';

void main() {
  test('default watchlist client uses the shared auth interceptor', () {
    final client = WatchlistApiClient();

    expect(
      client.dio.interceptors
          .any((interceptor) => interceptor is AuthInterceptor),
      isTrue,
    );
    expect(
      client.dio.interceptors
          .any((interceptor) => interceptor is WatchlistAuthReadyInterceptor),
      isTrue,
    );
    expect(client.dio.options.baseUrl, isNotEmpty);
  });
}

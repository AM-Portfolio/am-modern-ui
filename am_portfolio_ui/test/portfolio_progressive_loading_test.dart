import 'dart:convert';

import 'package:am_common/am_common.dart';
import 'package:am_library/am_library.dart';
import 'package:am_portfolio_ui/features/portfolio/internal/data/datasources/portfolio_remote_data_source.dart';
import 'package:am_portfolio_ui/features/portfolio/internal/domain/entities/portfolio_intelligence.dart';
import 'package:am_portfolio_ui/features/portfolio/providers/cas_providers.dart';
import 'package:am_portfolio_ui/features/portfolio/providers/portfolio_providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _RecordingRemoteDataSource implements PortfolioRemoteDataSource {
  final List<String> calls = [];

  @override
  Future<StressResult> getPortfolioStress(
    String portfolioId, {
    String? preset,
    List<String>? presets,
    Map<String, dynamic>? custom,
  }) async {
    calls.add('stress:$portfolioId');
    return StressResult.fromJson({
      'portfolioId': portfolioId,
      'estimateLabel': 'Scenario estimate',
      'scenarios': const <dynamic>[],
    });
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    calls.add(invocation.memberName.toString());
    return super.noSuchMethod(invocation);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const storageChannel = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(storageChannel, (call) async => null);
  ServiceRegistry.initialize();

  test('Portfolio 204 switches to Trade-only cleanup and surfaces a 500 once',
      () async {
    final requests = <http.Request>[];
    const id = 'bfb9e838-1eb0-49b7-822e-7378c2eb5899';
    final client = ApiClient(
      baseUrl: 'https://example.test',
      client: MockClient((request) async {
        requests.add(request);
        return requests.length == 1
            ? http.Response('', 204)
            : http.Response('{}', 500);
      }),
    );
    final dataSource = PortfolioRemoteDataSourceImpl(apiClient: client);

    await expectLater(
      dataSource.deletePortfolio(id, deleteTrades: true),
      throwsA(
        predicate((error) => error.toString().contains('Trade cleanup failed')),
      ),
    );
    expect(requests, hasLength(2));
    expect(requests.first.url.path, endsWith('/v1/portfolios/$id'));
    expect(requests.last.url.path, endsWith('/v1/portfolios/$id/trade-records'));
    expect(requests.last.url.queryParameters['deleteTrades'], 'true');
  });

  test('legacy portfolio IDs go straight to Trade for deletion', () async {
    final requests = <http.Request>[];
    final client = ApiClient(
      baseUrl: 'https://example.test',
      client: MockClient((request) async {
        requests.add(request);
        return http.Response('', 204);
      }),
    );
    final dataSource = PortfolioRemoteDataSourceImpl(apiClient: client);

    await dataSource.deletePortfolio('2 sources + 100%', deleteTrades: true);

    final request = requests.single;
    expect(request.method, 'DELETE');
    expect(request.url.pathSegments.last, 'portfolios');
    expect(request.url.queryParameters['portfolioId'], '2 sources + 100%');
    expect(request.url.queryParameters['deleteTrades'], 'true');
  });

  test('retry after a Portfolio 404 still cleans up Trade and checks the list',
      () async {
    final requests = <http.Request>[];
    const id = 'bfb9e838-1eb0-49b7-822e-7378c2eb5899';
    final client = ApiClient(
      baseUrl: 'https://example.test',
      client: MockClient((request) async {
        requests.add(request);
        if (request.method == 'GET') return http.Response('[]', 200);
        return requests.length == 1
            ? http.Response('{}', 404)
            : http.Response('', 204);
      }),
    );
    final dataSource = PortfolioRemoteDataSourceImpl(apiClient: client);

    await dataSource.deletePortfolio(id, deleteTrades: true);

    expect(requests, hasLength(3));
    expect(requests[1].url.path, endsWith('/v1/portfolios/$id/trade-records'));
    expect(requests[2].url.path, endsWith('/v1/portfolios/list'));
  });

  test('casFoliosProvider skips network for aggregate/non-UUID portfolioIds',
      () async {
    final recorder = _RecordingRemoteDataSource();
    final container = ProviderContainer(
      overrides: [
        portfolioRemoteDataSourceProvider.overrideWith((_) async => recorder),
      ],
    );
    addTearDown(container.dispose);

    expect(await container.read(casFoliosProvider('all').future), isEmpty);
    expect(
      await container.read(casFoliosProvider('all|household').future),
      isEmpty,
    );
    expect(
      await container.read(casFoliosProvider('not-a-uuid').future),
      isEmpty,
    );
    expect(recorder.calls, isEmpty);
  });

  test('ApiClient.post coalesces identical concurrent analytical POST calls',
      () async {
    int networkHits = 0;
    final mockHttp = MockClient((request) async {
      networkHits++;
      await Future<void>.delayed(const Duration(milliseconds: 25));
      return http.Response(
        jsonEncode({'portfolioId': 'all', 'summary': null}),
        200,
      );
    });
    final client = ApiClient(baseUrl: 'https://example.test', client: mockHttp);

    final f1 = client.post<Map<String, dynamic>>(
      '/v1/analytics/portfolio/all/advanced',
      requireAuth: false,
      body: {'timeFrame': '1D'},
      parser: (d) => Map<String, dynamic>.from(d as Map),
    );
    final f2 = client.post<Map<String, dynamic>>(
      '/v1/analytics/portfolio/all/advanced',
      requireAuth: false,
      body: {'timeFrame': '1D'},
      parser: (d) => Map<String, dynamic>.from(d as Map),
    );

    final results = await Future.wait([f1, f2]);
    expect(networkHits, 1);
    expect(results[0]['portfolioId'], 'all');
    expect(results[1]['portfolioId'], 'all');
  });

  test('PortfolioRemoteDataSource normalizes all|household to /all?persona=household for stress, suggest, what-if',
      () async {
    final requestedUrls = <String>[];
    final mockHttp = MockClient((request) async {
      requestedUrls.add(request.url.toString());
      if (request.url.path.endsWith('/suggest')) {
        return http.Response(jsonEncode({'suggestions': <dynamic>[]}), 200);
      }
      if (request.url.path.endsWith('/what-if')) {
        return http.Response(
          jsonEncode({
            'before': <String, dynamic>{},
            'after': <String, dynamic>{},
            'deltas': <String, dynamic>{},
          }),
          200,
        );
      }
      return http.Response(
        jsonEncode({'portfolioId': 'all', 'scenarios': <dynamic>[]}),
        200,
      );
    });

    final client = ApiClient(baseUrl: 'https://example.test', client: mockHttp);
    final ds = PortfolioRemoteDataSourceImpl(apiClient: client);

    await ds.getPortfolioStress('all|household', preset: 'NIFTY_DOWN_10');
    await ds.getIntelligenceSuggest('all|household', context: 'STRESS_SECTOR');
    await ds.getPortfolioWhatIf('all|household', {'mode': 'SELL'});

    expect(
      requestedUrls[0],
      endsWith('/v1/analytics/portfolio/all/stress?persona=household'),
    );
    expect(
      requestedUrls[1],
      contains('/v1/analytics/portfolio/all/suggest?'),
    );
    expect(requestedUrls[1], contains('persona=household'));
    expect(
      requestedUrls[2],
      endsWith('/v1/analytics/portfolio/all/what-if?persona=household'),
    );
  });
}

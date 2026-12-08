import 'dart:async';

import 'package:am_common/am_common.dart';
import 'package:am_trade_ui/features/trade/internal/data/datasources/trade_remote_data_source.dart';
import 'package:am_trade_ui/features/trade/internal/data/repositories/trade_repository_impl.dart';
import 'package:flutter_test/flutter_test.dart';

class _RecordingApiClient extends ApiClient {
  _RecordingApiClient({required this.handler})
      : super(baseUrl: 'https://trade.test');

  final Future<dynamic> Function(
    String endpoint,
    Map<String, dynamic>? queryParams,
  ) handler;

  final List<Map<String, dynamic>?> recordedQueryParams = [];

  @override
  Future<T> get<T>(
    String endpoint, {
    required T Function(dynamic data) parser,
    Map<String, String>? headers,
    Map<String, dynamic>? queryParams,
    bool requireAuth = true,
    Duration? timeout,
  }) async {
    recordedQueryParams.add(queryParams);
    final raw = await handler(endpoint, queryParams);
    return parser(raw);
  }
}

TradeApiConfig _tradeConfig() => const TradeApiConfig(
      baseUrl: 'https://trade.test',
      portfolioListResource: '/v1/portfolio-summary/by-owner',
      portfolioSummaryResource: '/v1/portfolio-summary',
      holdingsResource: '/v2/trades/details/portfolio',
      tradeDetailsResource: '/v1/trades/details',
      calendarMonthResource: '/v1/trades/calendar/month',
      calendarDayResource: '/v1/trades/calendar/day',
      calendarQuarterResource: '/v1/trades/calendar/quarter',
      calendarFinancialYearResource: '/v1/trades/calendar/financial-year',
      searchResource: '/v1/trades/search',
    );

Map<String, dynamic> _tradeJson(String tradeId, String symbol) => {
      'tradeId': tradeId,
      'portfolioId': 'p-dhan',
      'userId': 'u-1',
      'symbol': symbol,
      'status': 'OPEN',
      'tradePositionType': 'LONG',
      'instrumentInfo': {
        'symbol': symbol,
        'description': symbol,
      },
      'entryInfo': {
        'quantity': 10,
        'price': 100.0,
      },
    };

void main() {
  test('Portfolio fallback valuations refresh by instrument after row order changes', () async {
    var calls = 0;
    final client = _RecordingApiClient(handler: (endpoint, queryParams) async {
      calls++;
      return {
        'content': [{
          ..._tradeJson('demo-holding-p-dhan-INFY-${calls == 1 ? 0 : 3}', 'INFY'),
          'currentPrice': calls == 1 ? 100.0 : 110.0,
          'metrics': {'profitLoss': calls == 1 ? 0.0 : 100.0, 'todayProfitLoss': 50.0},
        }],
        'last': true,
        'totalPages': 1,
      };
    });
    final repo = TradeRepositoryImpl(remoteDataSource: TradeRemoteDataSourceImpl(
      apiClient: client, tradeConfig: _tradeConfig(),
    ));
    addTearDown(repo.dispose);

    final saved = await repo.getTradeHoldings('p-dhan');
    final valuations = await repo.getOpenTradeValuations(saved.content);
    expect(valuations.keys, ['demo-holding-p-dhan-INFY-0']);
    expect(valuations.values.single.currentPrice, 110);
    expect(valuations.values.single.profitLoss, 100);
    expect(calls, 2);
  });

  test(
      'TradeRemoteDataSourceImpl fetches remaining holdings pages concurrently in order',
      () async {
    var activePageRequests = 0;
    var maxConcurrentRequests = 0;
    final pageGate = Completer<void>();
    var seenSubsequentPages = 0;

    final client = _RecordingApiClient(
      handler: (endpoint, queryParams) async {
        final page = int.parse('${queryParams?['page'] ?? '0'}');
        if (page == 0) {
          return {
            'content': [_tradeJson('t-0', 'SYM0')],
            'number': 0,
            'totalPages': 5,
            'totalElements': 5,
            'size': 250,
            'numberOfElements': 1,
            'first': true,
            'last': false,
            'empty': false,
          };
        }

        activePageRequests++;
        if (activePageRequests > maxConcurrentRequests) {
          maxConcurrentRequests = activePageRequests;
        }
        seenSubsequentPages++;
        if (seenSubsequentPages == 4 && !pageGate.isCompleted) {
          pageGate.complete();
        }
        await pageGate.future;
        activePageRequests--;

        return {
          'content': [_tradeJson('t-$page', 'SYM$page')],
          'number': page,
          'totalPages': 5,
          'totalElements': 5,
          'size': 250,
          'numberOfElements': 1,
          'first': false,
          'last': page == 4,
          'empty': false,
        };
      },
    );

    final ds = TradeRemoteDataSourceImpl(
      apiClient: client,
      tradeConfig: _tradeConfig(),
    );

    final result = await ds.getTradeHoldings('p-dhan');

    expect(maxConcurrentRequests, 4);
    expect(client.recordedQueryParams.first?['size'], '250');
    expect(
      result.content.map((e) => e.tradeId).toList(),
      ['t-0', 't-1', 't-2', 't-3', 't-4'],
    );
  });

  test('TradeRepositoryImpl deduplicates concurrent getTradeHoldings calls',
      () async {
    var calls = 0;
    final gate = Completer<void>();

    final client = _RecordingApiClient(
      handler: (endpoint, queryParams) async {
        calls++;
        await gate.future;
        return {
          'content': [_tradeJson('t-0', 'INFY')],
          'number': 0,
          'totalPages': 1,
          'totalElements': 1,
          'size': 250,
          'numberOfElements': 1,
          'first': true,
          'last': true,
          'empty': false,
        };
      },
    );

    final repo = TradeRepositoryImpl(
      remoteDataSource: TradeRemoteDataSourceImpl(
        apiClient: client,
        tradeConfig: _tradeConfig(),
      ),
    );
    addTearDown(repo.dispose);

    final f1 = repo.getTradeHoldings('p-dhan');
    final f2 = repo.getTradeHoldings('p-dhan');
    final streamFuture = repo.watchTradeHoldings('p-dhan').first;
    gate.complete();

    final results = await Future.wait([f1, f2]);
    final streamed = await streamFuture;

    expect(calls, 1);
    expect(results[0].content.single.symbol, 'INFY');
    expect(results[1].content.single.symbol, 'INFY');
    expect(streamed.content.single.symbol, 'INFY');
  });

  test('cached holdings render first and refresh when revisited', () async {
    var calls = 0;
    final refreshGate = Completer<void>();
    final client = _RecordingApiClient(
      handler: (endpoint, queryParams) async {
        calls++;
        if (calls == 2) await refreshGate.future;
        return {
          'content': [_tradeJson('t-0', calls == 1 ? 'INFY' : 'TCS')],
          'number': 0,
          'totalPages': 1,
          'totalElements': 1,
          'size': 250,
          'numberOfElements': 1,
          'first': true,
          'last': true,
          'empty': false,
        };
      },
    );
    final repo = TradeRepositoryImpl(
      remoteDataSource: TradeRemoteDataSourceImpl(
        apiClient: client,
        tradeConfig: _tradeConfig(),
      ),
    );
    addTearDown(repo.dispose);

    await repo.getTradeHoldings('p-dhan');
    final observed = repo.watchTradeHoldings('p-dhan').take(2).toList();
    await Future<void>.delayed(Duration.zero);
    expect(calls, 2);
    refreshGate.complete();

    expect((await observed).map((e) => e.content.single.symbol).toList(),
        ['INFY', 'TCS']);
  });
}

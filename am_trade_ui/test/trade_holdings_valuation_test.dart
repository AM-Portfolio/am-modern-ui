import 'dart:async';

import 'package:am_common/am_common.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:am_trade_ui/features/trade/internal/data/datasources/trade_remote_data_source.dart';
import 'package:am_trade_ui/features/trade/internal/data/dtos/trade_portfolio_dto.dart';
import 'package:am_trade_ui/features/trade/internal/data/repositories/trade_repository_impl.dart';
import 'package:am_trade_ui/features/trade/internal/domain/entities/trade_controller_entities.dart';
import 'package:am_trade_ui/features/trade/internal/domain/entities/trade_holding.dart';
import 'package:am_trade_ui/features/trade/internal/domain/entities/trade_valuation.dart';
import 'package:am_trade_ui/features/trade/internal/domain/enums/trade_statuses.dart';
import 'package:am_trade_ui/features/trade/internal/domain/repositories/trade_repository.dart';
import 'package:am_trade_ui/features/trade/presentation/holdings/mappers/advanced_holding_row_mapper.dart';
import 'package:am_trade_ui/features/trade/presentation/holdings/pages/trade_holdings_dashboard_web_page.dart';
import 'package:am_trade_ui/features/trade/presentation/models/trade_holding_view_model.dart';
import 'package:am_trade_ui/features/trade/providers/trade_internal_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _PostCall {
  const _PostCall(this.endpoint, this.body, this.timeout);

  final String endpoint;
  final dynamic body;
  final Duration? timeout;
}

class _RecordingPostApiClient extends ApiClient {
  _RecordingPostApiClient(this.handler)
      : super(baseUrl: 'https://trade.test');

  final Future<dynamic> Function(
    String endpoint,
    dynamic body,
    Duration? timeout,
  ) handler;

  final List<_PostCall> calls = [];

  @override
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
    calls.add(_PostCall(endpoint, body, timeout));
    final raw = await handler(endpoint, body, timeout);
    return parser(raw);
  }
}

class _ReemittingHoldingsRepository implements TradeRepository {
  final controller = StreamController<TradeHoldings>.broadcast();
  var valuationCalls = 0;

  @override
  Stream<TradeHoldings> watchTradeHoldings(String portfolioId) =>
      controller.stream;

  @override
  Future<Map<String, TradeValuation>> getOpenTradeValuations(
    Iterable<TradeDetails> trades,
  ) async {
    valuationCalls++;
    if (valuationCalls == 1) {
      return {
        't-1': TradeValuation(
          currentPrice: 125.0,
          profitLoss: 250.0,
          profitLossPercentage: 25.0,
          todayProfitLoss: 50.0,
          todayProfitLossPercentage: 4.17,
          quoteTimestamp: DateTime.utc(2026, 12, 8, 9, 30),
          priceStale: false,
        ),
      };
    }
    throw Exception('simulated second-refresh valuation timeout');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UndatedValuationRepository implements TradeRepository {
  final controller = StreamController<TradeHoldings>.broadcast();

  @override
  Stream<TradeHoldings> watchTradeHoldings(String portfolioId) =>
      controller.stream;

  @override
  Future<Map<String, TradeValuation>> getOpenTradeValuations(
    Iterable<TradeDetails> trades,
  ) async =>
      const {
        'mf-1': TradeValuation(currentPrice: 98.0, priceStale: false),
      };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CapturingRemoteDataSource implements TradeRemoteDataSource {
  final List<List<String>> recordedIdLists = [];

  @override
  Future<Map<String, TradeValuation>> getOpenTradeValuations(
    List<String> tradeIds,
  ) async {
    recordedIdLists.add(List.of(tradeIds));
    return {
      for (final id in tradeIds) id: const TradeValuation(currentPrice: 100.0),
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PendingPortfolioLists extends _CapturingRemoteDataSource {
  final requests = <Completer<TradePortfolioListDto>>[];
  bool forgotInFlight = false;

  @override
  Future<TradePortfolioListDto> getTradePortfolios() {
    final request = Completer<TradePortfolioListDto>();
    requests.add(request);
    return request.future;
  }

  @override
  void forgetInFlightPortfolioLists() => forgotInFlight = true;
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

void main() {
  test('a portfolio list started before deletion cannot restore its card',
      () async {
    final remote = _PendingPortfolioLists();
    final repository = TradeRepositoryImpl(remoteDataSource: remote);
    addTearDown(repository.dispose);
    const staleList = TradePortfolioListDto(
      portfolios: [TradePortfolioDto(portfolioId: 'deleted', name: 'Imported')],
    );

    final initial = repository.getTradePortfolios();
    remote.requests[0].complete(staleList);
    expect((await initial).portfolios.single.id, 'deleted');
    final inFlight = repository.getTradePortfolios();

    repository.removeCachedPortfolio('deleted');
    final fresh = repository.getTradePortfolios();
    remote.requests[2].complete(const TradePortfolioListDto(portfolios: []));
    expect((await fresh).portfolios, isEmpty);
    remote.requests[1].complete(staleList);

    expect(remote.forgotInFlight, isTrue);
    expect((await inFlight).portfolios, isEmpty);
  });

  test(
    'getOpenTradeValuations caps concurrency across many batches under one 35s deadline, parses freshness, and preserves partial batches',
    () async {
      final thirdStarted = Completer<void>();
      var inFlight = 0;
      var maxConcurrent = 0;

      final apiClient = _RecordingPostApiClient((endpoint, body, timeout) async {
        final ids = (body as Map<String, dynamic>)['tradeIds'] as List<String>;
        inFlight++;
        if (inFlight > maxConcurrent) {
          maxConcurrent = inFlight;
        }
        if (inFlight == 3 && !thirdStarted.isCompleted) {
          thirdStarted.complete();
        }
        await thirdStarted.future.timeout(const Duration(seconds: 2));
        await Future<void>.delayed(const Duration(milliseconds: 10));
        inFlight--;

        if (ids.length == 50) {
          throw Exception('final chunk timed out');
        }
        return [
          {
            'tradeId': ids.first,
            'currentPrice': 210.5,
            'profitLoss': 105.0,
            'profitLossPercentage': 10.5,
            'todayProfitLoss': 15.0,
            'todayProfitLossPercentage': 0.72,
            'quoteTimestamp': '2026-12-08T09:30:00Z',
            'priceStale': ids.first == 't-200',
          },
          // Zero/non-positive rows must be ignored just like server filtering.
          {
            'tradeId': ids[1],
            'currentPrice': 0.0,
          },
        ];
      });

      final dataSource = TradeRemoteDataSourceImpl(
        apiClient: apiClient,
        tradeConfig: _tradeConfig(),
      );

      final ids = [
        ' ',
        't-0',
        't-0',
        for (var i = 1; i < 1450; i++) 't-$i',
      ];
      final result = await dataSource.getOpenTradeValuations(ids);

      expect(maxConcurrent, 3);
      expect(apiClient.calls, hasLength(8));
      for (final call in apiClient.calls) {
        expect(call.endpoint, 'https://trade.test/v2/trades/valuations');
        expect(call.timeout, isNotNull);
        expect(call.timeout!.inSeconds <= 35, isTrue);
      }
      expect(
        apiClient.calls.map((c) => (c.body as Map<String, dynamic>)['tradeIds'].length),
        unorderedEquals([200, 200, 200, 200, 200, 200, 200, 50]),
      );
      expect(result.keys, containsAll(['t-0', 't-200', 't-1200']));
      expect(result['t-0']!.currentPrice, 210.5);
      expect(result['t-0']!.quoteTimestamp, DateTime.utc(2026, 12, 8, 9, 30));
      expect(result['t-0']!.priceStale, isFalse);
      expect(result['t-200']!.priceStale, isTrue);
    },
  );

  test(
    'getOpenTradeValuations rethrows when all non-empty batches fail',
    () async {
      final apiClient = _RecordingPostApiClient((_, __, ___) async {
        throw StateError('market data unavailable');
      });
      final dataSource = TradeRemoteDataSourceImpl(
        apiClient: apiClient,
        tradeConfig: _tradeConfig(),
      );

      await expectLater(
        () => dataSource.getOpenTradeValuations(['t-1']),
        throwsStateError,
      );
    },
  );

  test(
    'tradeHoldingsStreamProvider marks failed refreshes stale and expires cached valuations after TTL',
    () async {
      var fakeNow = DateTime.utc(2026, 12, 8, 9, 30);
      final repo = _ReemittingHoldingsRepository();
      addTearDown(repo.controller.close);
      final container = ProviderContainer(overrides: [
        tradeValuationClockProvider.overrideWithValue(() => fakeNow),
        tradeRepositoryProvider.overrideWith((ref) async => repo),
      ]);
      addTearDown(container.dispose);

      final pricedFirst = Completer<TradeHoldingsViewModel>();
      final sub = container.listen(tradeHoldingsStreamProvider('p-1'), (_, next) {
        final vm = next.asData?.value;
        if (vm != null &&
            vm.holdings.isNotEmpty &&
            vm.holdings.single.currentPrice == 125.0 &&
            !pricedFirst.isCompleted) {
          pricedFirst.complete(vm);
        }
      });
      addTearDown(sub.close);

      final unpricedSnapshot = TradeHoldings(
        userId: 'u-1',
        portfolioId: 'p-1',
        content: [
          TradeDetails.empty().copyWith(
            tradeId: 't-1',
            portfolioId: 'p-1',
            symbol: 'RELIANCE',
            entryInfo: const EntryExitInfo(price: 100.0, quantity: 10),
          ),
        ],
      );

      container.read(tradeHoldingsStreamProvider('p-1'));
      await Future<void>.delayed(Duration.zero);
      repo.controller.add(unpricedSnapshot);

      final firstPriced = await pricedFirst.future;
      expect(firstPriced.holdings.single.currentPrice, 125.0);
      expect(firstPriced.hasStaleValuations, isFalse);
      expect(firstPriced.valuationAsOf, DateTime.utc(2026, 12, 8, 9, 30));

      // Within 5m TTL, a failed refresh keeps the cached valuation but flags it stale.
      fakeNow = DateTime.utc(2026, 12, 8, 9, 32);
      repo.controller.add(unpricedSnapshot);
      await pumpEventQueue(times: 5);

      final retainedStale =
          container.read(tradeHoldingsStreamProvider('p-1')).asData?.value;
      expect(retainedStale, isNotNull);
      expect(retainedStale!.holdings.single.currentPrice, 125.0);
      expect(retainedStale.hasStaleValuations, isTrue);

      // Past the 5m retention TTL, cached valuations expire so stale P&L clears out.
      fakeNow = DateTime.utc(2026, 12, 8, 9, 36);
      repo.controller.add(unpricedSnapshot);
      await pumpEventQueue(times: 5);

      final expired =
          container.read(tradeHoldingsStreamProvider('p-1')).asData?.value;
      expect(expired, isNotNull);
      expect(expired!.holdings.single.currentPrice, isNull);
      expect(expired.hasStaleValuations, isFalse);
    },
  );

  test(
    'tradeHoldingsStreamProvider treats missing quoteTimestamp as stale instead of substituting cachedAt',
    () async {
      final repo = _UndatedValuationRepository();
      addTearDown(repo.controller.close);
      final container = ProviderContainer(overrides: [
        tradeValuationClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 8, 12, 0)),
        tradeRepositoryProvider.overrideWith((ref) async => repo),
      ]);
      addTearDown(container.dispose);

      final priced = Completer<TradeHoldingsViewModel>();
      final sub = container.listen(tradeHoldingsStreamProvider('p-1'), (_, next) {
        final vm = next.asData?.value;
        if (vm != null && vm.holdings.isNotEmpty && vm.holdings.single.currentPrice == 98.0 && !priced.isCompleted) {
          priced.complete(vm);
        }
      });
      addTearDown(sub.close);

      container.read(tradeHoldingsStreamProvider('p-1'));
      await Future<void>.delayed(Duration.zero);
      repo.controller.add(TradeHoldings(
        userId: 'u-1',
        portfolioId: 'p-1',
        content: [TradeDetails.empty().copyWith(tradeId: 'mf-1', portfolioId: 'p-1')],
      ));

      final vm = await priced.future;
      expect(vm.hasStaleValuations, isTrue);
      expect(vm.valuationAsOf, isNull);
      expect(resolveTradePriceFreshnessLabel(vm), 'Stale cached prices');
    },
  );

  testWidgets(
    'price freshness label is omitted when unpriced and distinguishes fresh vs stale cache',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      const unpricedHolding = TradeHoldingViewModel(
        tradeId: 't-unpriced',
        portfolioId: 'p-1',
        symbol: 'HDBFS',
        companyName: 'HDB FINANCIAL SERVICES LTD',
        status: 'OPEN',
        quantity: 92,
      );
      const pricedHolding = TradeHoldingViewModel(
        tradeId: 't-priced',
        portfolioId: 'p-1',
        symbol: 'ADANIPORTS',
        companyName: 'ADANI PORTS AND SPECIAL',
        status: 'OPEN',
        quantity: 20,
        entryPrice: 1200,
        currentPrice: 1250,
        currentValue: 25000,
        profitLoss: 1000,
        profitLossPercentage: 4.17,
        todayProfitLoss: 200,
        todayProfitLossPercentage: 0.81,
      );

      final sampleStamp = DateTime(2026, 12, 8, 13, 45);
      final freshVm = TradeHoldingsViewModel(
        portfolioId: 'p-1',
        holdings: const [unpricedHolding, pricedHolding],
        totalElements: 2,
        hasStaleValuations: false,
        valuationAsOf: sampleStamp,
      );
      final staleVm = TradeHoldingsViewModel(
        portfolioId: 'p-1',
        holdings: const [unpricedHolding, pricedHolding],
        totalElements: 2,
        hasStaleValuations: true,
        valuationAsOf: sampleStamp,
      );
      final unpricedVm = TradeHoldingsViewModel(
        portfolioId: 'p-1',
        holdings: const [unpricedHolding],
        totalElements: 1,
        hasStaleValuations: true,
        valuationAsOf: sampleStamp,
      );

      expect(resolveTradePriceFreshnessLabel(unpricedVm), isNull);
      expect(resolveTradePriceFreshnessLabel(freshVm), 'As of 2026-12-08 13:45');
      expect(
        resolveTradePriceFreshnessLabel(staleVm),
        'Stale · As of 2026-12-08 13:45',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [AppColorsTheme.light]),
          home: Scaffold(
            body: AdvancedHoldingsTemplate(
              holdings: mapTradeHoldingsToAdvancedRows(unpricedVm.holdings),
              isLoading: false,
              priceFreshnessLabel: resolveTradePriceFreshnessLabel(unpricedVm),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('2026-12-08'), findsNothing);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [AppColorsTheme.light]),
          home: Scaffold(
            body: AdvancedHoldingsTemplate(
              holdings: mapTradeHoldingsToAdvancedRows(staleVm.holdings),
              isLoading: false,
              priceFreshnessLabel: resolveTradePriceFreshnessLabel(staleVm),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Stale · As of 2026-12-08 13:45'), findsOneWidget);
    },
  );

  test(
    'TradeRepositoryImpl delegates >250 open IDs in a single call so remote concurrent batching applies',
    () async {
      final remote = _CapturingRemoteDataSource();
      final repo = TradeRepositoryImpl(remoteDataSource: remote);
      final openTrades = [
        for (var i = 0; i < 310; i++)
          TradeDetails.empty().copyWith(
            tradeId: 'open-$i',
            status: TradeStatuses.open,
          ),
        TradeDetails.empty().copyWith(
          tradeId: 'closed-win-1',
          status: TradeStatuses.win,
        ),
      ];

      final valuations = await repo.getOpenTradeValuations(openTrades);
      expect(remote.recordedIdLists, hasLength(1));
      expect(remote.recordedIdLists.single, hasLength(310));
      expect(valuations, hasLength(310));
      expect(valuations.containsKey('closed-win-1'), isFalse);
    },
  );
}

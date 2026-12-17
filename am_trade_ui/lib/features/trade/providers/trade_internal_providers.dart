import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:am_common/core/config/app_config.dart';
import 'package:am_common/core/telemetry/boot_trace.dart';

import 'package:am_library/am_library.dart';
import '../internal/data/datasources/trade_remote_data_source.dart';
import '../internal/data/repositories/trade_repository_impl.dart';
import '../internal/domain/entities/trade_calendar.dart';
import '../internal/domain/entities/trade_controller_entities.dart';
import '../internal/domain/entities/trade_holding.dart';
import '../internal/domain/entities/trade_portfolio.dart';
import '../internal/domain/entities/trade_summary.dart';
import '../internal/domain/repositories/trade_repository.dart';
import 'package:get_it/get_it.dart';
import 'package:am_common/core/di/network_providers.dart';
import '../internal/domain/entities/trade_valuation.dart';
import '../internal/domain/usecases/get_calendar_latest_activity.dart';
import '../internal/domain/usecases/get_trade_calendar.dart';
import '../internal/domain/usecases/get_trade_calendar_by_date_range.dart';
import '../internal/domain/usecases/get_trade_calendar_by_day.dart';
import '../internal/domain/usecases/get_trade_calendar_by_month.dart';
import '../internal/domain/usecases/get_trade_holdings.dart';
import '../internal/domain/usecases/get_trade_portfolios.dart';
import '../internal/domain/usecases/get_trade_summary.dart';
import '../presentation/models/trade_calendar_view_model.dart';
import '../presentation/models/trade_holding_view_model.dart';
import '../presentation/models/trade_portfolio_view_model.dart';
import 'portfolio_bridge_providers.dart';

/// Provider for trade remote data source
final _tradeRemoteDataSourceProvider =
    FutureProvider<TradeRemoteDataSource>((ref) async {
  final apiClient = await ref.watch(apiClientProvider.future);
  final apiConfig = await ref.watch(appConfigProvider.future);

  TradeApiConfig tradeConfig = apiConfig.api.trade;

  // Local environment override for the Trade API
  const localTradeUrl = String.fromEnvironment('AM_TRADE_BASE_URL');
  if (localTradeUrl.isNotEmpty) {
    tradeConfig = TradeApiConfig(
      baseUrl: localTradeUrl,
      portfolioListResource: tradeConfig.portfolioListResource,
      portfolioSummaryResource: tradeConfig.portfolioSummaryResource,
      holdingsResource: tradeConfig.holdingsResource,
      tradeDetailsResource: tradeConfig.tradeDetailsResource,
      calendarMonthResource: tradeConfig.calendarMonthResource,
      calendarDayResource: tradeConfig.calendarDayResource,
      calendarQuarterResource: tradeConfig.calendarQuarterResource,
      calendarFinancialYearResource: tradeConfig.calendarFinancialYearResource,
      searchResource: tradeConfig.searchResource,
      connectTimeout: tradeConfig.connectTimeout,
      receiveTimeout: tradeConfig.receiveTimeout,
      sendTimeout: tradeConfig.sendTimeout,
      enabled: tradeConfig.enabled,
    );
  }

  return TradeRemoteDataSourceImpl(
    apiClient: apiClient,
    tradeConfig: tradeConfig,
    portfolioConfig: apiConfig.api.portfolio,
    useMockData: apiConfig.api.useMockData,
  );
});

/// Provider for trade repository
final tradeRepositoryProvider = FutureProvider<TradeRepository>((ref) async {
  final remoteDataSource =
      await ref.watch(_tradeRemoteDataSourceProvider.future);
  final stompClient = GetIt.instance.isRegistered<AmStompClient>()
      ? GetIt.instance<AmStompClient>()
      : null;

  return TradeRepositoryImpl(
    remoteDataSource: remoteDataSource,
    stompClient: stompClient,
  );
});

/// Provider for GetTradePortfolios use case
final _getTradePortfoliosProvider =
    FutureProvider<GetTradePortfolios>((ref) async {
  final repository = await ref.watch(tradeRepositoryProvider.future);
  return GetTradePortfolios(repository);
});

/// Provider for GetTradeHoldings use case
final _getTradeHoldingsProvider = FutureProvider<GetTradeHoldings>((ref) async {
  final repository = await ref.watch(tradeRepositoryProvider.future);
  return GetTradeHoldings(repository);
});

/// Provider for GetTradeSummary use case
final _getTradeSummaryProvider = FutureProvider<GetTradeSummary>((ref) async {
  final repository = await ref.watch(tradeRepositoryProvider.future);
  return GetTradeSummary(repository);
});

/// Provider for GetTradeCalendar use case (private)
final _getTradeCalendarProvider = FutureProvider<GetTradeCalendar>((ref) async {
  final repository = await ref.watch(tradeRepositoryProvider.future);
  return GetTradeCalendar(repository);
});

/// Provider for GetTradeCalendar use case (public)
final getTradeCalendarProvider = FutureProvider<GetTradeCalendar>((ref) async {
  final repository = await ref.watch(tradeRepositoryProvider.future);
  return GetTradeCalendar(repository);
});

/// Provider for GetTradeCalendarByMonth use case
final getTradeCalendarByMonthProvider =
    FutureProvider<GetTradeCalendarByMonth>((ref) async {
  final repository = await ref.watch(tradeRepositoryProvider.future);
  return GetTradeCalendarByMonth(repository);
});

/// Provider for GetTradeCalendarByDay use case
final getTradeCalendarByDayProvider =
    FutureProvider<GetTradeCalendarByDay>((ref) async {
  final repository = await ref.watch(tradeRepositoryProvider.future);
  return GetTradeCalendarByDay(repository);
});

/// Provider for GetTradeCalendarByDateRange use case
final getTradeCalendarByDateRangeProvider =
    FutureProvider<GetTradeCalendarByDateRange>((ref) async {
  final repository = await ref.watch(tradeRepositoryProvider.future);
  return GetTradeCalendarByDateRange(repository);
});

/// Provider for GetCalendarLatestActivity use case
final getCalendarLatestActivityProvider =
    FutureProvider<GetCalendarLatestActivity>((ref) async {
  final repository = await ref.watch(tradeRepositoryProvider.future);
  return GetCalendarLatestActivity(repository);
});

/// Invalidates trade data providers so the next watch triggers fresh API calls.
void invalidateTradeData(WidgetRef ref) {
  ref.invalidate(tradeRepositoryProvider);
  ref.invalidate(portfolioOverviewDataSourceProvider);
  ref.invalidate(tradePortfoliosProvider);
  ref.invalidate(tradePortfoliosStreamProvider);
}

/// Provider for trade portfolios list
final tradePortfoliosProvider = FutureProvider<TradePortfolioList>((ref) async {
  final useCase = await ref.watch(_getTradePortfoliosProvider.future);
  return useCase();
});

/// Provider for trade holdings
final tradeHoldingsProvider =
    FutureProvider.autoDispose.family<TradeHoldings, String>((
  ref,
  params,
) async {
  final useCase = await ref.watch(_getTradeHoldingsProvider.future);
  return useCase(params);
});

/// Provider for trade summary
final tradeSummaryProvider =
    FutureProvider.autoDispose.family<TradeSummary, String>((
  ref,
  params,
) async {
  final useCase = await ref.watch(_getTradeSummaryProvider.future);
  return useCase(params);
});

/// Provider for trade calendar
final tradeCalendarProvider =
    FutureProvider.autoDispose.family<TradeCalendar, String>((
  ref,
  params,
) async {
  final useCase = await ref.watch(_getTradeCalendarProvider.future);
  final result = await useCase(params);
  return result;
});

/// Clock used to bound cached holding valuation age (overridable in tests).
final tradeValuationClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

const Duration _valuationCacheTtl = Duration(minutes: 5);

class _CachedValuation {
  const _CachedValuation({
    required this.valuation,
    required this.cachedAt,
    this.servedStale = false,
  });

  final TradeValuation valuation;
  final DateTime cachedAt;
  final bool servedStale;

  _CachedValuation asStale() => servedStale
      ? this
      : _CachedValuation(
          valuation: valuation,
          cachedAt: cachedAt,
          servedStale: true,
        );
}

/// Provider for watching trade holdings (stream) - returns view models.
/// Emits saved Trade rows immediately, then updates open positions with Trade valuations.
final tradeHoldingsStreamProvider = StreamProvider.autoDispose
    .family<TradeHoldingsViewModel, String>((ref, portfolioId) async* {
  if (portfolioId.isEmpty) return;
  final useCase = await ref.watch(_getTradeHoldingsProvider.future);
  final repository = await ref.watch(tradeRepositoryProvider.future);
  final clock = ref.watch(tradeValuationClockProvider);

  // The household selector uses the stable sentinel "all". Build one
  // holdings collection from every visible trade portfolio so the Holdings
  // page can render the aggregate instead of showing the portfolio prompt.
  if (portfolioId == 'all') {
    final portfolios = await ref.watch(tradePortfoliosProvider.future);
    final entities = await Future.wait(
      portfolios.portfolios
          .map((portfolio) => useCase(portfolio.id)),
    );
    final content = entities.expand((entity) => entity.content).toList();
    if (!ref.mounted) return;
    yield* _holdingsWithValuations(
      ref,
      repository,
      Stream.value(TradeHoldings(
        userId: portfolios.userId,
        portfolioId: 'all',
        content: content,
        totalPages: 1,
        last: true,
        totalElements: content.length,
        first: true,
        size: content.length,
        numberOfElements: content.length,
        empty: content.isEmpty,
      )),
      clock: clock,
    );
    return;
  }

  if (!ref.mounted) return;
  yield* _holdingsWithValuations(
    ref,
    repository,
    useCase.watch(portfolioId),
    clock: clock,
  );
});

Stream<TradeHoldingsViewModel> _holdingsWithValuations(
  Ref ref,
  TradeRepository repository,
  Stream<TradeHoldings> holdings, {
  required DateTime Function() clock,
}) {
  final views = StreamController<TradeHoldingsViewModel>();
  final cachedValuations = <String, _CachedValuation>{};
  TradeHoldings? latest;
  TradeHoldings? pending;
  var updating = false;
  var lastRefreshFailed = false;

  TradeHoldingsViewModel buildViewModel(TradeHoldings snapshot) {
    final now = clock();
    cachedValuations.removeWhere(
      (_, entry) => now.difference(entry.cachedAt) > _valuationCacheTtl,
    );

    if (cachedValuations.isEmpty) {
      return TradeHoldingsViewModel.fromEntity(snapshot);
    }

    var anyStale = false;
    DateTime? earliestTimestamp;
    DateTime? latestTimestamp;
    final hydrated = <TradeDetails>[
      for (final trade in snapshot.content)
        () {
          final entry = cachedValuations[trade.tradeId];
          if (entry == null) return trade;
          final ts = entry.valuation.quoteTimestamp;
          final isRowStale = entry.valuation.priceStale ||
              entry.servedStale ||
              lastRefreshFailed ||
              ts == null;
          if (isRowStale) {
            anyStale = true;
          }
          if (ts != null) {
            if (earliestTimestamp == null || ts.isBefore(earliestTimestamp!)) {
              earliestTimestamp = ts;
            }
            if (latestTimestamp == null || ts.isAfter(latestTimestamp!)) {
              latestTimestamp = ts;
            }
          }
          return entry.valuation.applyTo(trade);
        }(),
    ];

    return TradeHoldingsViewModel.fromEntity(
      snapshot.copyWith(content: hydrated),
      hasStaleValuations: anyStale,
      valuationAsOf: anyStale ? earliestTimestamp : latestTimestamp,
    );
  }

  Future<void> refreshValuations() async {
    if (updating || views.isClosed) return;
    updating = true;
    try {
      while (pending != null && !views.isClosed) {
        final snapshot = pending!;
        pending = null;
        final valuations = await repository.getOpenTradeValuations(snapshot.content);
        if (views.isClosed) continue;
        final fetchedAt = clock();
        if (valuations.isEmpty) {
          if (cachedValuations.isNotEmpty) {
            lastRefreshFailed = true;
            cachedValuations.updateAll((_, entry) => entry.asStale());
            if (identical(latest, snapshot)) {
              views.add(buildViewModel(snapshot));
            }
          }
          continue;
        }
        lastRefreshFailed = false;
        for (final trade in snapshot.content) {
          final fresh = valuations[trade.tradeId];
          if (fresh != null) {
            cachedValuations[trade.tradeId] = _CachedValuation(
              valuation: fresh,
              cachedAt: fetchedAt,
              servedStale: fresh.priceStale,
            );
          } else {
            final existing = cachedValuations[trade.tradeId];
            if (existing != null) {
              cachedValuations[trade.tradeId] = existing.asStale();
            }
          }
        }
        if (!identical(latest, snapshot)) continue;
        views.add(buildViewModel(snapshot));
      }
    } catch (error) {
      lastRefreshFailed = true;
      AppLogger.warning('Could not update holdings valuations: ${error.runtimeType}',
          tag: 'TradeHoldings');
      if (!views.isClosed && latest != null) {
        views.add(buildViewModel(latest!));
      }
    } finally {
      updating = false;
    }
  }

  Timer? refreshTimer;
  final subscription = holdings.listen((snapshot) {
    latest = snapshot;
    views.add(buildViewModel(snapshot));
    pending = snapshot;
    unawaited(refreshValuations());
    refreshTimer ??= Timer.periodic(const Duration(seconds: 45), (_) {
      pending = latest;
      unawaited(refreshValuations());
    });
  }, onError: views.addError);

  ref.onDispose(() {
    refreshTimer?.cancel();
    unawaited(subscription.cancel());
    unawaited(views.close());
  });
  return views.stream;
}

/// Provider for watching trade summary (stream)
final tradeSummaryStreamProvider =
    StreamProvider.autoDispose.family<TradeSummary, String>((
  ref,
  portfolioId,
) async* {
  if (portfolioId.isEmpty) return;
  final useCase = await ref.watch(_getTradeSummaryProvider.future);
  yield* useCase.watch(portfolioId);
});

/// Provider for watching trade portfolios (stream) - returns view models
final tradePortfoliosStreamProvider =
    StreamProvider.autoDispose<List<TradePortfolioViewModel>>((ref) async* {
  final useCase = await ref.watch(_getTradePortfoliosProvider.future);
  var first = true;
  await for (final list in useCase.watch()) {
    if (first) {
      BootTrace.instance.mark('portfolio_list_done');
      first = false;
    }
    yield TradePortfolioViewModel.fromEntityList(list.portfolios);
  }
});

/// Provider for watching trade calendar (stream) - returns view models
final tradeCalendarStreamProvider = StreamProvider.autoDispose
    .family<TradeCalendarViewModel, String>((ref, portfolioId) async* {
  if (portfolioId.isEmpty) return;
  final useCase = await ref.watch(_getTradeCalendarProvider.future);
  yield* useCase.watch(portfolioId).map(TradeCalendarViewModel.fromEntity);
});

/// Provider for trade calendar by month - returns view model
final tradeCalendarByMonthProvider = FutureProvider.family<
    TradeCalendarViewModel, ({String portfolioId, int year, int month})>((
  ref,
  params,
) async {
  final useCase = await ref.watch(getTradeCalendarByMonthProvider.future);
  final result =
      await useCase(params.portfolioId, year: params.year, month: params.month);
  return TradeCalendarViewModel.fromEntity(result);
});

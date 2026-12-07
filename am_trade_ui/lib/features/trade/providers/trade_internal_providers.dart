import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:am_common/core/config/config_service.dart';
import 'package:am_common/core/config/app_config.dart';
import 'package:am_common/core/telemetry/boot_trace.dart';

import 'package:am_library/am_library.dart';
import '../internal/data/datasources/trade_remote_data_source.dart';
import '../internal/data/repositories/trade_repository_impl.dart';
import '../internal/domain/entities/trade_calendar.dart';
import '../internal/domain/entities/trade_holding.dart';
import '../internal/domain/entities/trade_portfolio.dart';
import '../internal/domain/entities/trade_summary.dart';
import '../internal/domain/repositories/trade_repository.dart';
import 'package:get_it/get_it.dart';
import 'package:am_common/core/di/network_providers.dart';
import 'package:am_library/am_library.dart';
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

/// Provider for watching trade holdings (stream) - returns view models.
/// Emits Trade data immediately; Portfolio 1D overlay is best-effort and timed out.
final tradeHoldingsStreamProvider = StreamProvider.autoDispose
    .family<TradeHoldingsViewModel, String>((ref, portfolioId) async* {
  if (portfolioId.isEmpty) return;
  final useCase = await ref.watch(_getTradeHoldingsProvider.future);

  // The household selector uses the stable sentinel "all". Build one
  // holdings collection from every visible trade portfolio so the Holdings
  // page can render the aggregate instead of showing the portfolio prompt.
  if (portfolioId == 'all') {
    final portfolios = await ref.watch(tradePortfoliosProvider.future);
    final entities = await Future.wait(
      portfolios.portfolios
          .map((portfolio) => useCase.watch(portfolio.id).first),
    );
    final content = entities.expand((entity) => entity.content).toList();
    yield TradeHoldingsViewModel.fromEntity(
      TradeHoldings(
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
      ),
    );
    return;
  }

  await for (final entity in useCase.watch(portfolioId)) {
    final base = TradeHoldingsViewModel.fromEntity(entity);
    // Never block the spinner on am-portfolio — show Trade rows first.
    yield base;

    // Flat 0.0 from collapsed quotes is not a real day signal.
    final needsOverlay = base.holdings.any(
      (h) =>
          h.todayProfitLoss == null ||
          h.todayProfitLossPercentage == null ||
          (h.todayProfitLoss == 0 && h.todayProfitLossPercentage == 0),
    );
    if (!needsOverlay) continue;

    try {
      final overviewDs = await ref
          .read(portfolioOverviewDataSourceProvider.future)
          .timeout(const Duration(seconds: 3));
      final overlays = await overviewDs
          .getHoldingDayOverlays(portfolioId)
          .timeout(const Duration(seconds: 4), onTimeout: () => const {});
      if (overlays.isEmpty) continue;

      yield TradeHoldingsViewModel(
        portfolioId: base.portfolioId,
        holdings: [
          for (final h in base.holdings)
            () {
              final overlay = overlays[h.symbol.toUpperCase()];
              final dayFlat = h.todayProfitLoss == null ||
                  (h.todayProfitLoss == 0 &&
                      (h.todayProfitLossPercentage == null ||
                          h.todayProfitLossPercentage == 0));
              final pctFlat = h.todayProfitLossPercentage == null ||
                  (h.todayProfitLossPercentage == 0 &&
                      (h.todayProfitLoss == null || h.todayProfitLoss == 0));
              return h.copyWith(
                todayProfitLoss: dayFlat
                    ? (overlay?.todayChange ?? h.todayProfitLoss)
                    : h.todayProfitLoss,
                todayProfitLossPercentage: pctFlat
                    ? (overlay?.todayChangePercentage ??
                        h.todayProfitLossPercentage)
                    : h.todayProfitLossPercentage,
                currentPrice: h.currentPrice ?? overlay?.currentPrice,
                currentValue: h.currentValue ?? overlay?.currentValue,
              );
            }(),
        ],
        totalElements: base.totalElements,
        totalPages: base.totalPages,
        currentPage: base.currentPage,
        hasMore: base.hasMore,
      );
    } catch (_) {
      // Keep base yield — overlay is optional.
    }
  }
});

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

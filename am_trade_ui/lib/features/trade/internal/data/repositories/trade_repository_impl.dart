import 'dart:async';

import 'package:am_common/am_common.dart';
import 'package:get_it/get_it.dart';
import '../../domain/entities/calendar_latest_activity.dart';
import '../../domain/entities/favorite_filter.dart';
import '../../domain/entities/trade_calendar.dart';
import '../../domain/entities/trade_controller_entities.dart';
import '../../domain/entities/trade_holding.dart';
import '../../domain/entities/trade_portfolio.dart';
import '../../domain/entities/trade_summary.dart';
import '../../domain/entities/trade_valuation.dart';
import '../../domain/enums/trade_statuses.dart';
import '../../domain/repositories/trade_repository.dart';
import '../datasources/trade_remote_data_source.dart';
import '../mappers/trade_calendar_mapper.dart';
import '../mappers/trade_holding_mapper.dart';
import '../mappers/trade_portfolio_mapper.dart';
import '../mappers/trade_summary_mapper.dart';
import '../dtos/trade_portfolio_dto.dart';
import 'package:am_library/am_library.dart';
import 'dart:convert';

/// Repository implementation for trade data operations
class TradeRepositoryImpl implements TradeRepository {
  TradeRepositoryImpl({
    required TradeRemoteDataSource remoteDataSource,
    AmStompClient? stompClient,
  })  : _remoteDataSource = remoteDataSource,
        _stompClient = stompClient;

  final TradeRemoteDataSource _remoteDataSource;
  final AmStompClient? _stompClient;
  StreamSubscription? _stompSubscription;

  // Stream controllers for real-time updates
  final StreamController<TradePortfolioList> _portfoliosController =
      StreamController<TradePortfolioList>.broadcast();

  /// Per-portfolio holdings streams (avoids cross-portfolio contamination).
  final Map<String, StreamController<TradeHoldings>> _holdingsControllers = {};
  final StreamController<TradeSummary> _summaryController =
      StreamController<TradeSummary>.broadcast();
  final StreamController<TradeCalendar> _calendarController =
      StreamController<TradeCalendar>.broadcast();
  final StreamController<FavoriteFilterList> _filtersController =
      StreamController<FavoriteFilterList>.broadcast();

  // Cache for the latest data
  TradePortfolioList? _cachedPortfolioList;
  int _portfolioListVersion = 0;
  final Map<String, TradeHoldings> _cachedHoldingsByPortfolio = {};
  final Map<String, Future<TradeHoldings>> _inFlightHoldings = {};
  TradeSummary? _cachedSummary;
  TradeCalendar? _cachedCalendar;
  (String, String, int, int)? _cachedCalendarKey;
  FavoriteFilterList? _cachedFilterList;

  StreamController<TradeHoldings> _holdingsControllerFor(String portfolioId) {
    return _holdingsControllers.putIfAbsent(
      portfolioId,
      () => StreamController<TradeHoldings>.broadcast(),
    );
  }

  @override
  Future<TradePortfolioList> getTradePortfolios() async {
    AppLogger.methodEntry('getTradePortfolios',
        tag: 'TradeRepository', params: {});

    try {
      final version = _portfolioListVersion;
      final dto = await _remoteDataSource.getTradePortfolios();
      if (version != _portfolioListVersion) {
        return _cachedPortfolioList ?? TradePortfolioList.empty('');
      }
      final portfolioList = TradePortfolioMapper.fromListDto(dto);

      _cachedPortfolioList = portfolioList;
      _portfoliosController.add(portfolioList);

      AppLogger.info('Trade portfolios fetched successfully',
          tag: 'TradeRepository');
      AppLogger.methodExit('getTradePortfolios',
          tag: 'TradeRepository', result: 'success');

      return portfolioList;
    } catch (e) {
      AppLogger.error(
        'Failed to fetch trade portfolios',
        tag: 'TradeRepository',
        error: e,
        stackTrace: StackTrace.current,
      );
      AppLogger.methodExit('getTradePortfolios',
          tag: 'TradeRepository', result: 'error');

      if (_cachedPortfolioList != null) {
        AppLogger.info('Returning cached trade portfolios',
            tag: 'TradeRepository');
        return _cachedPortfolioList!;
      }

      rethrow;
    }
  }

  @override
  Future<Map<String, TradeValuation>> getOpenTradeValuations(
    Iterable<TradeDetails> trades,
  ) async {
    final openTrades = trades.where((trade) => trade.status == TradeStatuses.open).toList();
    final ids = {
      for (final trade in openTrades)
        if (trade.tradeId.isNotEmpty &&
            !trade.tradeId.startsWith('demo-holding-'))
          trade.tradeId,
    }.toList();
    final valuations = <String, TradeValuation>{};
    if (ids.isNotEmpty) {
      try {
        valuations.addAll(await _remoteDataSource.getOpenTradeValuations(ids));
      } catch (error) {
        AppLogger.warning('Could not refresh trade valuations: ${error.runtimeType}',
            tag: 'TradeRepository');
      }
    }
    final fallbackPortfolios = {
      for (final trade in openTrades)
        if (trade.tradeId.startsWith('demo-holding-')) trade.portfolioId,
    };
    for (final portfolioId in fallbackPortfolios) {
      try {
        final dto = await _remoteDataSource.getTradeHoldings(portfolioId, includeLivePrices: false);
        final refreshed = TradeHoldingMapper.fromListDto(dto, portfolioId);
        final byInstrument = {
          for (final trade in refreshed.content)
            if (trade.tradeId.startsWith('demo-holding-'))
              (trade.instrumentInfo.isin, trade.symbol): trade,
        };
        for (final original in openTrades.where((trade) => trade.portfolioId == portfolioId &&
            trade.tradeId.startsWith('demo-holding-'))) {
          final trade = byInstrument[(original.instrumentInfo.isin, original.symbol)];
          if (trade == null) continue;
          final price = trade.currentPrice;
          if (price == null || !price.isFinite || price <= 0) continue;
          valuations[original.tradeId] = TradeValuation(
            currentPrice: price,
            profitLoss: trade.metrics?.profitLoss,
            profitLossPercentage: trade.metrics?.profitLossPercentage,
            todayProfitLoss: trade.metrics?.todayProfitLoss,
            todayProfitLossPercentage: trade.metrics?.todayProfitLossPercentage,
            unrealizedBasis: trade.metrics?.unrealizedBasis,
          );
        }
      } catch (error) {
        AppLogger.warning('Could not refresh Portfolio holding valuations: ${error.runtimeType}',
            tag: 'TradeRepository');
      }
    }
    return valuations;
  }

  @override
  Future<TradeHoldings> getTradeHoldings(String portfolioId) {
    final existing = _inFlightHoldings[portfolioId];
    if (existing != null) {
      return existing;
    }
    late final Future<TradeHoldings> future;
    future = _fetchTradeHoldings(portfolioId).whenComplete(() {
      if (identical(_inFlightHoldings[portfolioId], future)) {
        _inFlightHoldings.remove(portfolioId);
      }
    });
    _inFlightHoldings[portfolioId] = future;
    return future;
  }

  Future<TradeHoldings> _fetchTradeHoldings(String portfolioId) async {
    AppLogger.methodEntry(
      'getTradeHoldings',
      tag: 'TradeRepository',
      params: {'portfolioId': portfolioId},
    );

    try {
      // Holdings renders the saved rows before requesting trade valuations.
      final dto = await _remoteDataSource.getTradeHoldings(
        portfolioId,
        includeLivePrices: false,
      );
      final holdings = TradeHoldingMapper.fromListDto(dto, portfolioId);

      _cachedHoldingsByPortfolio[portfolioId] = holdings;
      if (!_holdingsControllerFor(portfolioId).isClosed) {
        _holdingsControllerFor(portfolioId).add(holdings);
      }

      AppLogger.info('Trade holdings fetched successfully',
          tag: 'TradeRepository');
      AppLogger.methodExit('getTradeHoldings',
          tag: 'TradeRepository', result: 'success');

      return holdings;
    } catch (e) {
      AppLogger.error(
        'Failed to fetch trade holdings',
        tag: 'TradeRepository',
        error: e,
        stackTrace: StackTrace.current,
      );
      AppLogger.methodExit('getTradeHoldings',
          tag: 'TradeRepository', result: 'error');

      final cached = _cachedHoldingsByPortfolio[portfolioId];
      if (cached != null && cached.portfolioId == portfolioId) {
        AppLogger.info('Returning cached trade holdings for $portfolioId',
            tag: 'TradeRepository');
        return cached;
      }

      rethrow;
    }
  }

  @override
  Future<TradeSummary> getTradeSummary(String portfolioId) async {
    AppLogger.methodEntry(
      'getTradeSummary',
      tag: 'TradeRepository',
      params: {},
    );

    try {
      final dto = await _remoteDataSource.getTradeSummary(portfolioId);
      final summary = TradeSummaryMapper.fromPortfolioSummaryDto(dto);

      _cachedSummary = summary;
      _summaryController.add(summary);

      AppLogger.info('Trade summary fetched successfully',
          tag: 'TradeRepository');
      AppLogger.methodExit('getTradeSummary',
          tag: 'TradeRepository', result: 'success');

      return summary;
    } catch (e) {
      AppLogger.error(
        'Failed to fetch trade summary',
        tag: 'TradeRepository',
        error: e,
        stackTrace: StackTrace.current,
      );
      AppLogger.methodExit('getTradeSummary',
          tag: 'TradeRepository', result: 'error');

      if (_cachedSummary != null) {
        AppLogger.info('Returning cached trade summary',
            tag: 'TradeRepository');
        return _cachedSummary!;
      }

      rethrow;
    }
  }

  @override
  Future<CalendarLatestActivity?> getCalendarLatestActivity(
      String portfolioId) async {
    AppLogger.methodEntry(
      'getCalendarLatestActivity',
      tag: 'TradeRepository',
      params: {'portfolioId': portfolioId},
    );

    try {
      final dto =
          await _remoteDataSource.getCalendarLatestActivity(portfolioId);
      final entity = dto?.toEntity();
      AppLogger.methodExit(
        'getCalendarLatestActivity',
        tag: 'TradeRepository',
        result: entity == null ? 'empty' : '${entity.year}-${entity.month}',
      );
      return entity;
    } catch (e, stackTrace) {
      AppLogger.error(
        'Failed to fetch calendar latest activity',
        tag: 'TradeRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  @override
  Future<TradeCalendar> getTradeCalendarByMonth(
    String portfolioId, {
    required int year,
    required int month,
  }) async {
    AppLogger.methodEntry(
      'getTradeCalendarByMonth',
      tag: 'TradeRepository',
      params: {},
    );

    try {
      final dto = await _remoteDataSource.getTradeCalendarByMonth(portfolioId,
          year: year, month: month);
      final calendar = TradeCalendarMapper.fromDto(dto);

      _cachedCalendar = calendar;
      _cachedCalendarKey = (portfolioId, 'month', year, month);
      _calendarController.add(calendar);

      AppLogger.info('Trade calendar by month fetched successfully',
          tag: 'TradeRepository');
      AppLogger.methodExit('getTradeCalendarByMonth',
          tag: 'TradeRepository', result: 'success');

      return calendar;
    } catch (e) {
      AppLogger.error(
        'Failed to fetch trade calendar by month',
        tag: 'TradeRepository',
        error: e,
        stackTrace: StackTrace.current,
      );
      AppLogger.methodExit('getTradeCalendarByMonth',
          tag: 'TradeRepository', result: 'error');

      if (_cachedCalendarKey == (portfolioId, 'month', year, month)) {
        AppLogger.info('Returning cached trade calendar',
            tag: 'TradeRepository');
        return _cachedCalendar!;
      }

      rethrow;
    }
  }

  @override
  Future<TradeCalendar> getTradeCalendarByDay(String portfolioId,
      {required DateTime date}) async {
    AppLogger.methodEntry(
      'getTradeCalendarByDay',
      tag: 'TradeRepository',
      params: {},
    );

    try {
      final dto = await _remoteDataSource.getTradeCalendarByDay(portfolioId,
          date: date);
      final calendar = TradeCalendarMapper.fromDto(dto);

      AppLogger.info('Trade calendar by day fetched successfully',
          tag: 'TradeRepository');
      AppLogger.methodExit('getTradeCalendarByDay',
          tag: 'TradeRepository', result: 'success');

      return calendar;
    } catch (e) {
      AppLogger.error(
        'Failed to fetch trade calendar by day',
        tag: 'TradeRepository',
        error: e,
        stackTrace: StackTrace.current,
      );
      AppLogger.methodExit('getTradeCalendarByDay',
          tag: 'TradeRepository', result: 'error');

      rethrow;
    }
  }

  @override
  Future<TradeCalendar> getTradeCalendarByDateRange(
    String portfolioId, {
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    AppLogger.methodEntry(
      'getTradeCalendarByDateRange',
      tag: 'TradeRepository',
      params: {},
    );

    try {
      final dto = await _remoteDataSource.getTradeCalendarByDateRange(
        portfolioId,
        startDate: startDate,
        endDate: endDate,
      );
      final calendar = TradeCalendarMapper.fromDto(dto);

      AppLogger.info('Trade calendar by date range fetched successfully',
          tag: 'TradeRepository');
      AppLogger.methodExit('getTradeCalendarByDateRange',
          tag: 'TradeRepository', result: 'success');

      return calendar;
    } catch (e) {
      AppLogger.error(
        'Failed to fetch trade calendar by date range',
        tag: 'TradeRepository',
        error: e,
        stackTrace: StackTrace.current,
      );
      AppLogger.methodExit('getTradeCalendarByDateRange',
          tag: 'TradeRepository', result: 'error');

      rethrow;
    }
  }

  @override
  Future<TradeCalendar> getTradeCalendarByQuarter(
    String portfolioId, {
    required int year,
    required int quarter,
  }) async {
    AppLogger.methodEntry(
      'getTradeCalendarByQuarter',
      tag: 'TradeRepository',
      params: {},
    );

    try {
      final dto = await _remoteDataSource.getTradeCalendarByQuarter(portfolioId,
          year: year, quarter: quarter);
      final calendar = TradeCalendarMapper.fromDto(dto);

      _cachedCalendar = calendar;
      _cachedCalendarKey = (portfolioId, 'quarter', year, quarter);
      _calendarController.add(calendar);

      AppLogger.info('Trade calendar by quarter fetched successfully',
          tag: 'TradeRepository');
      AppLogger.methodExit('getTradeCalendarByQuarter',
          tag: 'TradeRepository', result: 'success');

      return calendar;
    } catch (e) {
      AppLogger.error(
        'Failed to fetch trade calendar by quarter',
        tag: 'TradeRepository',
        error: e,
        stackTrace: StackTrace.current,
      );
      AppLogger.methodExit('getTradeCalendarByQuarter',
          tag: 'TradeRepository', result: 'error');

      if (_cachedCalendarKey == (portfolioId, 'quarter', year, quarter)) {
        AppLogger.info('Returning cached trade calendar',
            tag: 'TradeRepository');
        return _cachedCalendar!;
      }

      rethrow;
    }
  }

  @override
  Future<TradeCalendar> getTradeCalendarByFinancialYear(
    String portfolioId, {
    required int financialYear,
  }) async {
    AppLogger.methodEntry(
      'getTradeCalendarByFinancialYear',
      tag: 'TradeRepository',
      params: {},
    );

    try {
      final dto = await _remoteDataSource.getTradeCalendarByFinancialYear(
        portfolioId,
        financialYear: financialYear,
      );
      final calendar = TradeCalendarMapper.fromDto(dto);

      _cachedCalendar = calendar;
      _cachedCalendarKey = (portfolioId, 'financialYear', financialYear, 0);
      _calendarController.add(calendar);

      AppLogger.info('Trade calendar by financial year fetched successfully',
          tag: 'TradeRepository');
      AppLogger.methodExit('getTradeCalendarByFinancialYear',
          tag: 'TradeRepository', result: 'success');

      return calendar;
    } catch (e) {
      AppLogger.error(
        'Failed to fetch trade calendar by financial year',
        tag: 'TradeRepository',
        error: e,
        stackTrace: StackTrace.current,
      );
      AppLogger.methodExit('getTradeCalendarByFinancialYear',
          tag: 'TradeRepository', result: 'error');

      if (_cachedCalendarKey == (portfolioId, 'financialYear', financialYear, 0)) {
        AppLogger.info('Returning cached trade calendar',
            tag: 'TradeRepository');
        return _cachedCalendar!;
      }

      rethrow;
    }
  }

  @override
  Future<TradeCalendar> getTradeCalendar(String portfolioId,
      {int? year, int? month}) async {
    // Legacy method - delegates to getTradeCalendarByMonth
    final now = DateTime.now();
    final targetYear = year ?? now.year;
    final targetMonth = month ?? now.month;

    return getTradeCalendarByMonth(portfolioId,
        year: targetYear, month: targetMonth);
  }

  @override
  Stream<TradeHoldings> watchTradeHoldings(String portfolioId) {
    AppLogger.methodEntry(
      'watchTradeHoldings',
      tag: 'TradeRepository',
      params: {'portfolioId': portfolioId},
    );

    final controller = _holdingsControllerFor(portfolioId);
    final cached = _cachedHoldingsByPortfolio[portfolioId];
    if (cached != null && cached.portfolioId == portfolioId) {
      Future.microtask(() {
        if (!controller.isClosed) controller.add(cached);
      });
      // Show the last snapshot immediately, then refresh its market marks.
      // The in-flight map coalesces repeated listeners for this portfolio.
      getTradeHoldings(portfolioId).catchError((error) {
        AppLogger.warning('Could not refresh cached trade holdings',
            tag: 'TradeRepository', error: error);
        return cached;
      });
    } else {
      getTradeHoldings(portfolioId).catchError((error) {
        AppLogger.error('Failed to fetch initial holdings for stream',
            tag: 'TradeRepository', error: error);
        if (!controller.isClosed) controller.addError(error);
        return TradeHoldings.empty('', portfolioId);
      });
    }

    return controller.stream;
  }

  @override
  Stream<TradePortfolioList> watchTradePortfolios() {
    AppLogger.methodEntry('watchTradePortfolios',
        tag: 'TradeRepository', params: {});

    _ensureWebSocketSubscribed('');

    if (_cachedPortfolioList != null) {
      Future.microtask(() => _portfoliosController.add(_cachedPortfolioList!));
    }

    getTradePortfolios().catchError((error) {
      AppLogger.error(
        'Failed to fetch initial portfolios for stream',
        tag: 'TradeRepository',
        error: error,
      );
      _portfoliosController.addError(error);
      return TradePortfolioList.empty('');
    });

    return _portfoliosController.stream;
  }

  @override
  Stream<TradeSummary> watchTradeSummary(String portfolioId) {
    AppLogger.methodEntry(
      'watchTradeSummary',
      tag: 'TradeRepository',
      params: {},
    );

    // Check if cache exists AND matches the requested portfolio
    if (_cachedSummary != null && _cachedSummary!.portfolioId == portfolioId) {
      Future.microtask(() => _summaryController.add(_cachedSummary!));
    } else {
      getTradeSummary(portfolioId).catchError((error) {
        AppLogger.error('Failed to fetch initial summary for stream',
            tag: 'TradeRepository', error: error);
        _summaryController.addError(error);
        return TradeSummary.empty(portfolioId, '');
      });
    }

    return _summaryController.stream;
  }

  @override
  Stream<TradeCalendar> watchTradeCalendar(String portfolioId) {
    AppLogger.methodEntry(
      'watchTradeCalendar',
      tag: 'TradeRepository',
      params: {},
    );

    _ensureWebSocketSubscribed('');

    final now = DateTime.now();
    final cached = _cachedCalendar;
    if (cached != null && _cachedCalendarKey == (portfolioId, 'month', now.year, now.month)) {
      Future.microtask(() {
        if (!_calendarController.isClosed) _calendarController.add(cached);
      });
    } else {
      getTradeCalendar(portfolioId).catchError((error) {
        AppLogger.error('Failed to fetch initial calendar for stream',
            tag: 'TradeRepository', error: error);
        _calendarController.addError(error);
        return TradeCalendar.empty('', portfolioId);
      });
    }

    return _calendarController.stream;
  }

  @override
  Future<void> deleteTrade(String tradeId) async {
    AppLogger.methodEntry('deleteTrade', tag: 'TradeRepository');
    try {
      await _remoteDataSource.deleteTrade(tradeId);
    } catch (e) {
      AppLogger.error('Failed to delete trade',
          tag: 'TradeRepository', error: e);
      rethrow;
    }
  }

  void _ensureWebSocketSubscribed(String defaultUserId) {
    if (_stompClient == null) {
      AppLogger.warning('AmStompClient is null. WebSocket features disabled.',
          tag: 'TradeRepository');
      return;
    }

    if (GetIt.instance.isRegistered<MarketStreamingGate>() &&
        !GetIt.instance<MarketStreamingGate>().isOpen) {
      AppLogger.info(
        'Trade portfolio queue subscribe deferred — market closed',
        tag: 'TradeRepository',
      );
      return;
    }

    final destination = '/user/queue/portfolio';

    if (_stompSubscription == null) {
      AppLogger.info('📡 Subscribing to: $destination', tag: 'TradeRepository');
      _stompClient!.subscribe(destination);

      _stompSubscription = _stompClient!.messages
          .where((frame) => frame.headers['destination'] == destination)
          .listen(
        (frame) {
          if (frame.body == null) return;
          try {
            final json = jsonDecode(frame.body!) as Map<String, dynamic>;
            AppLogger.info('Received real-time portfolio update via WebSocket',
                tag: 'TradeRepository');

            // Flatten nested metrics to the root level since TradePortfolioDto expects flat metrics
            final enriched = Map<String, dynamic>.from(json);
            final metrics = json['metrics'];
            if (metrics is Map<String, dynamic>) {
              metrics.forEach((key, value) {
                // TradePortfolioDto converts metrics.winRate from percent points
                // to a ratio; preserve the nested value so it can do that.
                if (value != null && key != 'winRate') {
                  enriched[key] = value;
                }
              });
            }
            // Fallback for totalValue if missing
            if (enriched['totalValue'] == null &&
                enriched['currentCapital'] != null) {
              enriched['totalValue'] = enriched['currentCapital'];
            }

            // Map the update to our entity using enriched flat map
            final dto = TradePortfolioDto.fromJson(enriched);
            final updatedPortfolio = TradePortfolioMapper.fromDto(dto);

            // Merge with existing cache
            if (_cachedPortfolioList != null) {
              final existingPortfolios =
                  List<TradePortfolio>.from(_cachedPortfolioList!.portfolios);
              final index = existingPortfolios
                  .indexWhere((p) => p.id == updatedPortfolio.id);

              if (index != -1) {
                existingPortfolios[index] = updatedPortfolio;
              } else {
                existingPortfolios.add(updatedPortfolio);
              }

              _cachedPortfolioList = _cachedPortfolioList!
                  .copyWith(portfolios: existingPortfolios);
            } else {
              _cachedPortfolioList = TradePortfolioList(
                  userId: defaultUserId, portfolios: [updatedPortfolio]);
            }

            _portfoliosController.add(_cachedPortfolioList!);
          } catch (e) {
            AppLogger.error('Failed to parse portfolio STOMP message',
                error: e, tag: 'TradeRepository');
          }
        },
        onError: (err) => AppLogger.error('STOMP Subscription error',
            error: err, tag: 'TradeRepository'),
      );
    }
  }

  @override
  void updateCachedPortfolio(
      String portfolioId, String name, String? description) {
    AppLogger.methodEntry('updateCachedPortfolio',
        tag: 'TradeRepository', params: {'portfolioId': portfolioId});
    if (_cachedPortfolioList != null) {
      final updatedPortfolios = _cachedPortfolioList!.portfolios.map((p) {
        if (p.id == portfolioId) {
          return p.copyWith(name: name, description: description);
        }
        return p;
      }).toList();

      _cachedPortfolioList = TradePortfolioList(
        userId: _cachedPortfolioList!.userId,
        portfolios: updatedPortfolios,
        totalCount: _cachedPortfolioList!.totalCount,
      );

      // Emit the updated list to bypass backend cache
      _portfoliosController.add(_cachedPortfolioList!);
      AppLogger.info('Optimistically updated cached portfolio list',
          tag: 'TradeRepository');
    }
  }

  @override
  void removeCachedPortfolio(String portfolioId) {
    AppLogger.methodEntry('removeCachedPortfolio',
        tag: 'TradeRepository', params: {'portfolioId': portfolioId});
    _portfolioListVersion++;
    _remoteDataSource.forgetInFlightPortfolioLists();
    if (_cachedPortfolioList != null) {
      final updatedPortfolios = _cachedPortfolioList!.portfolios
          .where((p) => p.id != portfolioId)
          .toList();

      _cachedPortfolioList = TradePortfolioList(
        userId: _cachedPortfolioList!.userId,
        portfolios: updatedPortfolios,
        totalCount: updatedPortfolios.length,
      );

      // Emit the updated list to bypass backend cache
      _portfoliosController.add(_cachedPortfolioList!);
      AppLogger.info('Optimistically removed portfolio from cached list',
          tag: 'TradeRepository');
    }
  }

  @override
  void addCachedPortfolio(TradePortfolio portfolio) {
    AppLogger.methodEntry('addCachedPortfolio',
        tag: 'TradeRepository', params: {'portfolioId': portfolio.id});
    final currentList = _cachedPortfolioList;
    if (currentList != null) {
      // Prepend so newest portfolio appears at the top
      final updatedPortfolios = [portfolio, ...currentList.portfolios];

      _cachedPortfolioList = TradePortfolioList(
        userId: currentList.userId,
        portfolios: updatedPortfolios,
        totalCount: currentList.totalCount + 1,
      );

      _portfoliosController.add(_cachedPortfolioList!);
      AppLogger.info('Optimistically added new portfolio to cached list',
          tag: 'TradeRepository');
    }
  }

  /// Dispose method to clean up resources
  void dispose() {
    AppLogger.methodEntry('dispose', tag: 'TradeRepository');

    _stompSubscription?.cancel();
    _stompClient?.unsubscribe('/user/queue/portfolio');

    _portfoliosController.close();
    for (final c in _holdingsControllers.values) {
      c.close();
    }
    _holdingsControllers.clear();
    _summaryController.close();
    _calendarController.close();
    _cachedPortfolioList = null;
    _cachedHoldingsByPortfolio.clear();
    _cachedSummary = null;
    _cachedCalendar = null;
    _cachedCalendarKey = null;
    _cachedFilterList = null;

    _filtersController.close();

    AppLogger.info('TradeRepository disposed', tag: 'TradeRepository');
  }
}

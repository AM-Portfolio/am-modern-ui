import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:am_common/am_common.dart';
import 'package:am_library/am_library.dart';
import 'package:am_design_system/am_design_system.dart' as calendar_types;
import 'package:am_design_system/am_design_system.dart';
import '../../internal/domain/entities/trade_calendar.dart' as entities;
import '../../internal/domain/repositories/trade_repository.dart';
import '../../internal/domain/usecases/get_calendar_latest_activity.dart';
import '../../internal/domain/usecases/get_trade_calendar.dart';
import '../../internal/domain/usecases/get_trade_calendar_by_date_range.dart';
import '../../internal/domain/usecases/get_trade_calendar_by_day.dart';
import '../../internal/domain/usecases/get_trade_calendar_by_month.dart';
import '../converters/trade_calendar_converter.dart';
import '../models/calendar_view_models.dart' as view_models;
import '../models/trade_calendar_view_model.dart';
import '../services/calendar_aggregation_service.dart';
import '../services/calendar_navigation_service.dart';
import 'trade_calendar_state.dart';

/// Year/month target for opening the calendar on the user's latest trade.
class CalendarOpenTarget {
  const CalendarOpenTarget({required this.year, required this.month});
  final int year;
  final int month;
}

/// Enhanced Cubit for managing trade calendar state with Universal Calendar integration
/// Provides optimized state management, caching, and seamless universal template integration
/// Now supports hierarchical calendar views (yearly → monthly → daily)
class TradeCalendarCubit extends Cubit<TradeCalendarState> {
  TradeCalendarCubit(
    this._getTradeCalendar,
    this._getTradeCalendarByMonth,
    this._getTradeCalendarByDay,
    this._getTradeCalendarByDateRange,
    this._getCalendarLatestActivity, {
    TradeRepository? repository,
  })  : _repository = repository,
        super(TradeCalendarInitial());

  final GetTradeCalendar _getTradeCalendar;
  final GetTradeCalendarByMonth _getTradeCalendarByMonth;
  final GetTradeCalendarByDay _getTradeCalendarByDay;
  final GetTradeCalendarByDateRange _getTradeCalendarByDateRange;
  final GetCalendarLatestActivity _getCalendarLatestActivity;
  final TradeRepository? _repository;

  // Services
  final CalendarNavigationService _navigationService =
      CalendarNavigationService();
  final CalendarAggregationService _aggregationService =
      CalendarAggregationService();

  // Cache by request dimensions so navigating views never reuses the wrong slice.
  static const _calendarCacheTtl = Duration(seconds: 30);
  static const _calendarCacheLimit = 12;
  final Map<String, ({entities.TradeCalendar data, DateTime storedAt})>
      _calendarCache = {};
  final Map<String, Future<entities.TradeCalendar>> _calendarRequests = {};
  int _calendarCacheGeneration = 0;
  int _viewLoadGeneration = 0;

  // Navigation state
  view_models.CalendarNavigationState _navigationState =
      view_models.CalendarNavigationState.initial();

  Future<entities.TradeCalendar> _loadCachedCalendar(
    String key,
    Future<entities.TradeCalendar> Function() loader, {
    bool forceReload = false,
  }) async {
    final cached = _calendarCache[key];
    if (!forceReload &&
        cached != null &&
        DateTime.now().difference(cached.storedAt) < _calendarCacheTtl)
      return cached.data;
    final pending = _calendarRequests[key];
    if (!forceReload && pending != null) return pending;
    final generation = _calendarCacheGeneration;
    final request = loader();
    _calendarRequests[key] = request;
    try {
      final data = await request;
      if (generation == _calendarCacheGeneration) {
        _calendarCache.remove(key);
        _calendarCache[key] = (data: data, storedAt: DateTime.now());
        while (_calendarCache.length > _calendarCacheLimit) {
          _calendarCache.remove(_calendarCache.keys.first);
        }
      }
      return data;
    } finally {
      if (identical(_calendarRequests[key], request))
        _calendarRequests.remove(key);
    }
  }

  void _clearCache() {
    _calendarCacheGeneration++;
    _calendarCache.clear();
    // Do not let a refresh after a trade mutation join a request started
    // before invalidation. Existing callers may still finish, but the new
    // load should fetch the updated calendar.
    _calendarRequests.clear();
  }

  /// Load trade calendar data for a specific user and portfolio with caching
  Future<void> loadTradeCalendar({
    required String portfolioId,
    DateSelection? dateFilter,
    int? year,
    int? month,
    bool isRefresh = false,
    bool forceReload = false,
  }) async {
    final loadGeneration = ++_viewLoadGeneration;
    AppLogger.methodEntry(
      'loadTradeCalendar',
      tag: 'TradeCalendarCubit',
      params: {
        'portfolioId': portfolioId,
        'dateFilter': dateFilter?.description,
        'year': year,
        'month': month,
        'isRefresh': isRefresh,
        'forceReload': forceReload,
      },
    );

    if (isRefresh && state is TradeCalendarLoaded) {
      emit(TradeCalendarRefreshing(currentData: state as TradeCalendarLoaded));
    } else {
      emit(TradeCalendarLoading(isRefresh: isRefresh));
    }

    try {
      AppLogger.info('Fetching trade calendar data via service',
          tag: 'TradeCalendarCubit');

      final sw = Stopwatch()..start();
      // Fetch trade calendar data from usecase
      final key = 'month:$portfolioId:${year ?? ''}:${month ?? ''}';
      final tradeCalendar = await _loadCachedCalendar(
        key,
        () => _getTradeCalendar(portfolioId, year: year, month: month),
        forceReload: forceReload || isRefresh,
      );
      sw.stop();
      ProductTelemetry.instance.widgetTiming(
        widget: 'trade_calendar',
        durationMs: sw.elapsedMilliseconds,
        operation: 'fetch',
        technicalArea: 'trade',
      );

      if (isClosed || loadGeneration != _viewLoadGeneration) return;
      await _processTradeCalendarData(tradeCalendar, portfolioId, dateFilter,
          isRefresh: isRefresh);
      unawaited(_updateValuations(tradeCalendar, portfolioId, loadGeneration));
    } catch (error, stackTrace) {
      if (isClosed || loadGeneration != _viewLoadGeneration) return;
      ProductTelemetry.instance.clientError(errorType: 'trade_calendar');
      AppLogger.error(
        'Failed to load trade calendar data',
        tag: 'TradeCalendarCubit',
        error: error,
        stackTrace: stackTrace,
      );

      emit(TradeCalendarError(
          message: _getErrorMessage(error), stackTrace: stackTrace));
    }
  }

  /// Process trade calendar data and emit loaded state
  Future<void> _processTradeCalendarData(
    entities.TradeCalendar tradeCalendar,
    String portfolioId,
    DateSelection? dateFilter, {
    required bool isRefresh,
  }) async {
    // Convert entity to calendar data
    final calendarData = TradeCalendarConverter.convertEntityToCalendarData(
        entity: tradeCalendar);

    // Create view model with calendar data
    final viewModel = TradeCalendarViewModel(
      portfolioId: portfolioId,
      calendarData: calendarData,
      dateFilter: dateFilter,
      lastUpdated: DateTime.now(),
    );

    AppLogger.info(
      'Trade calendar data processed successfully (${viewModel.events.length} events)',
      tag: 'TradeCalendarCubit',
    );

    emit(
      TradeCalendarLoaded(
        viewModel: viewModel,
        entityData: tradeCalendar,
        selectedDateRange: dateFilter,
        isFiltered: dateFilter != null,
        lastUpdated: DateTime.now(),
      ),
    );
  }

  /// Apply date filter to current trade calendar data
  Future<void> applyDateFilter({
    required String portfolioId,
    required DateSelection dateSelection,
  }) async {
    final currentState = state;
    if (currentState is! TradeCalendarLoaded) {
      AppLogger.warning('Cannot apply filter: trade calendar not loaded',
          tag: 'TradeCalendarCubit');
      return;
    }

    AppLogger.methodEntry(
      'applyDateFilter',
      tag: 'TradeCalendarCubit',
      params: {'dateSelection': dateSelection.description},
    );

    emit(TradeCalendarFiltering(
        currentData: currentState, filterCriteria: dateSelection));

    try {
      // Convert entity to calendar data
      final calendarData = TradeCalendarConverter.convertEntityToCalendarData(
          entity: currentState.entityData);

      // Filter calendar data by date if needed
      final filteredCalendarData =
          _filterCalendarDataByDate(calendarData, dateSelection);

      // Create filtered view model
      final filteredViewModel = TradeCalendarViewModel(
        portfolioId: portfolioId,
        calendarData: filteredCalendarData,
        dateFilter: dateSelection,
        lastUpdated: DateTime.now(),
      );

      AppLogger.info(
        'Date filter applied successfully (${filteredViewModel.events.length} events)',
        tag: 'TradeCalendarCubit',
      );

      emit(
        currentState.copyWith(
          viewModel: filteredViewModel,
          entityData: currentState.entityData, // Keep original entity data
          selectedDateRange: dateSelection,
          isFiltered: true,
          clearError: true,
        ),
      );
    } catch (error, stackTrace) {
      AppLogger.error('Failed to apply date filter',
          tag: 'TradeCalendarCubit', error: error, stackTrace: stackTrace);

      emit(currentState.copyWith(errorMessage: _getErrorMessage(error)));
    }
  }

  /// Clear current date filter
  Future<void> clearDateFilter({required String portfolioId}) async {
    final currentState = state;
    if (currentState is! TradeCalendarLoaded) return;

    AppLogger.methodEntry('clearDateFilter', tag: 'TradeCalendarCubit');

    // Reload data without filter
    await loadTradeCalendar(portfolioId: portfolioId, isRefresh: true);
  }

  /// Refresh trade calendar data with current filter preserved
  Future<void> refresh(
      {required String portfolioId, bool forceReload = false}) async {
    // Refresh follows edits/live updates; invalidate all view slices before fetching.
    _clearCache();

    final currentState = state;
    DateSelection? currentFilter;

    if (currentState is TradeCalendarLoaded) {
      currentFilter = currentState.selectedDateRange;
    }

    // Always use the hierarchical data loader to maintain current view state
    await _loadDataForCurrentView(portfolioId);

    // Re-apply the filter if one existed
    if (currentFilter != null) {
      await applyDateFilter(
          portfolioId: portfolioId, dateSelection: currentFilter);
    }
  }

  /// Initialize trade calendar with optimal default settings
  Future<void> initialize({
    required String portfolioId,
    DateSelection? initialFilter,
    int? year,
    int? month,
  }) async {
    AppLogger.methodEntry(
      'initialize',
      tag: 'TradeCalendarCubit',
      params: {
        'portfolioId': portfolioId,
        'hasInitialFilter': initialFilter != null,
        'year': year,
        'month': month,
      },
    );

    // Set default filter if none provided (last 30 days)
    final defaultFilter = initialFilter ??
        DateSelection(
          startDate: DateTime.now().subtract(const Duration(days: 30)),
          endDate: DateTime.now(),
          description: 'Last 30 Days',
          filterType: DateFilterMode.quick,
        );

    await loadTradeCalendar(
      portfolioId: portfolioId,
      dateFilter: defaultFilter,
      year: year,
      month: month,
    );
  }

  /// Retry loading after error with exponential backoff
  Future<void> retryLoad({required String portfolioId, int attempt = 1}) async {
    const maxAttempts = 3;
    final backoffDelay = Duration(seconds: attempt * 2);

    if (attempt > maxAttempts) {
      AppLogger.warning('Max retry attempts reached for trade calendar loading',
          tag: 'TradeCalendarCubit');
      return;
    }

    AppLogger.info(
        'Retrying trade calendar load (attempt $attempt/$maxAttempts)',
        tag: 'TradeCalendarCubit');

    // Wait before retry
    await Future.delayed(backoffDelay);

    try {
      await loadTradeCalendar(portfolioId: portfolioId, forceReload: true);
    } catch (error) {
      AppLogger.warning(
        'Retry attempt $attempt failed, scheduling next attempt',
        tag: 'TradeCalendarCubit',
        error: error,
      );

      await retryLoad(portfolioId: portfolioId, attempt: attempt + 1);
    }
  }

  /// Get Universal Calendar compatible data from current state
  Map<String, dynamic> getUniversalCalendarData() {
    final currentState = state;
    if (currentState is! TradeCalendarLoaded) {
      return {};
    }

    return {
      'calendarData': currentState.viewModel.calendarData,
      'selectedDate': currentState.viewModel.selectedDate,
      'dateRange': currentState.viewModel.dateRange,
      'totalPnL': currentState.viewModel.totalPnL,
      'totalTrades': currentState.viewModel.totalTradeCount,
      'winRate': currentState.viewModel.overallWinRate,
    };
  }

  /// Get Universal Calendar card configurations for trading context
  List<calendar_types.CalendarCardConfig> getUniversalCardConfigs() => [
        const calendar_types.CalendarCardConfig(
            type: calendar_types.CalendarCardType.pnlSummary,
            title: 'Daily P&L'),
        const calendar_types.CalendarCardConfig(
          type: calendar_types.CalendarCardType.tradeMetrics,
          title: 'Trade Statistics',
          size: calendar_types.CardSizeType.large,
          layout: calendar_types.CardLayoutStyle.grid,
          theme: calendar_types.CardTheme.info,
        ),
        const calendar_types.CalendarCardConfig(
          type: calendar_types.CalendarCardType.winLossRatio,
          title: 'Win/Loss Ratio',
          size: calendar_types.CardSizeType.small,
          layout: calendar_types.CardLayoutStyle.chart,
          theme: calendar_types.CardTheme.success,
        ),
        const calendar_types.CalendarCardConfig(
          type: calendar_types.CalendarCardType.riskReward,
          title: 'Risk/Reward',
          layout: calendar_types.CardLayoutStyle.comparison,
          theme: calendar_types.CardTheme.info,
        ),
      ];

  /// Filter calendar data by date selection
  Map<String, List<calendar_types.CardData>> _filterCalendarDataByDate(
    Map<String, List<calendar_types.CardData>> calendarData,
    DateSelection dateSelection,
  ) {
    if (dateSelection.startDate == null || dateSelection.endDate == null) {
      return calendarData;
    }

    final filteredData = <String, List<calendar_types.CardData>>{};

    for (final entry in calendarData.entries) {
      final dateKey = entry.key;
      final date = DateTime.parse(dateKey);

      if (date.isAfter(
              dateSelection.startDate!.subtract(const Duration(days: 1))) &&
          date.isBefore(dateSelection.endDate!.add(const Duration(days: 1)))) {
        filteredData[dateKey] = entry.value;
      }
    }

    return filteredData;
  }

  /// Get error message from exception
  String _getErrorMessage(error) {
    if (error is Exception) {
      return error.toString().replaceFirst('Exception: ', '');
    }
    return error?.toString() ?? 'Unknown error occurred';
  }

  /// Check if data is currently loading
  bool get isLoading =>
      state is TradeCalendarLoading || state is TradeCalendarFiltering;

  /// Check if data is loaded
  bool get isLoaded => state is TradeCalendarLoaded;

  /// Check if there's an error
  bool get hasError => state is TradeCalendarError;

  /// Get current error message if any
  String? get errorMessage {
    final currentState = state;
    if (currentState is TradeCalendarError) {
      return currentState.message;
    }
    if (currentState is TradeCalendarLoaded) {
      return currentState.errorMessage;
    }
    return null;
  }

  /// Get current view model if loaded
  TradeCalendarViewModel? get currentViewModel {
    final currentState = state;
    if (currentState is TradeCalendarLoaded) {
      return currentState.viewModel;
    }
    return null;
  }

  /// Get current entity data if loaded
  entities.TradeCalendar? get currentEntityData {
    final currentState = state;
    if (currentState is TradeCalendarLoaded) {
      return currentState.entityData;
    }
    return null;
  }

  // ========== Hierarchical Calendar Navigation Methods ==========

  /// Get current navigation state
  view_models.CalendarNavigationState get navigationState => _navigationState;

  void _prefetchYearly({required String portfolioId, required int year}) {
    final start = DateTime(year, 1, 1);
    final end = DateTime(year, 12, 31);
    final key =
        'range:$portfolioId:${start.toIso8601String()}:${end.toIso8601String()}';
    _loadCachedCalendar(
      key,
      () => _getTradeCalendarByDateRange(portfolioId,
          startDate: start, endDate: end),
    ).then<void>((_) {}, onError: (_) {});
  }

  /// Resolve latest trade year/month without loading calendar data.
  /// Starts prefetching the current calendar year concurrently so active
  /// portfolios do not pay a sequential latest -> date-range round trip.
  /// Falls back to wall-clock now when the portfolio has no trades or the call fails.
  Future<CalendarOpenTarget> resolveLatestOpenTarget({
    required String portfolioId,
    String? userId,
  }) async {
    AppLogger.methodEntry('resolveLatestOpenTarget',
        tag: 'TradeCalendarCubit',
        params: {
          'portfolioId': portfolioId,
        });

    final now = DateTime.now();
    _prefetchYearly(portfolioId: portfolioId, year: now.year);
    var year = now.year;
    var month = now.month;

    try {
      final latest =
          await _getCalendarLatestActivity(portfolioId, userId: userId);
      if (latest != null) {
        if (latest.year > now.year) {
          year = now.year;
          month = now.month;
        } else {
          year = latest.year;
          month = latest.month.clamp(1, 12);
        }
      }
    } catch (error, stackTrace) {
      AppLogger.warning(
        'Latest activity lookup failed; falling back to current year/month',
        tag: 'TradeCalendarCubit',
        error: error,
        stackTrace: stackTrace,
      );
    }

    return CalendarOpenTarget(year: year, month: month);
  }

  void invalidateLatestActivity(String portfolioId) {
    _getCalendarLatestActivity.invalidate(portfolioId);
  }

  /// Resolve latest trade year/month, open yearly view there, and return the target.
  Future<CalendarOpenTarget> openAtLatestActivity(
      {required String portfolioId}) async {
    final target = await resolveLatestOpenTarget(portfolioId: portfolioId);
    await navigateToYearly(portfolioId: portfolioId, year: target.year);
    return target;
  }

  /// Navigate to yearly view
  Future<void> navigateToYearly(
      {required String portfolioId, int? year}) async {
    AppLogger.methodEntry('navigateToYearly', tag: 'TradeCalendarCubit');

    _navigationState = _navigationService.navigateToYearly(
        currentState: _navigationState, year: year);

    await _loadDataForCurrentView(portfolioId, keepCurrentData: true);
  }

  /// Navigate to monthly view
  Future<void> navigateToMonthly(
      {required String portfolioId, required int month}) async {
    AppLogger.methodEntry('navigateToMonthly',
        tag: 'TradeCalendarCubit', params: {'month': month});

    _navigationState = _navigationService.navigateToMonthly(
        currentState: _navigationState, month: month);

    await _loadDataForCurrentView(portfolioId);
  }

  /// Navigate to daily view
  Future<void> navigateToDaily(
      {required String portfolioId, required int day}) async {
    AppLogger.methodEntry('navigateToDaily',
        tag: 'TradeCalendarCubit', params: {'day': day});

    _navigationState = _navigationService.navigateToDaily(
        currentState: _navigationState, day: day);

    await _loadDataForCurrentView(portfolioId);
  }

  /// Navigate back one level
  Future<void> navigateBack({required String portfolioId}) async {
    AppLogger.methodEntry('navigateBack', tag: 'TradeCalendarCubit');

    _navigationState =
        _navigationService.navigateBack(currentState: _navigationState);

    await _loadDataForCurrentView(portfolioId);
  }

  /// Navigate to specific breadcrumb
  Future<void> navigateToBreadcrumb({
    required String portfolioId,
    required view_models.CalendarBreadcrumb breadcrumb,
  }) async {
    AppLogger.methodEntry('navigateToBreadcrumb', tag: 'TradeCalendarCubit');

    _navigationState = _navigationService.navigateToBreadcrumb(
        currentState: _navigationState, breadcrumb: breadcrumb);

    await _loadDataForCurrentView(portfolioId);
  }

  /// Change year in yearly view
  Future<void> changeYear(
      {required String portfolioId, required int year}) async {
    AppLogger.methodEntry('changeYear',
        tag: 'TradeCalendarCubit', params: {'year': year});

    _navigationState = _navigationState.changeYear(year);

    await _loadDataForCurrentView(portfolioId);
  }

  /// Navigate to previous year
  Future<void> navigateToPreviousYear({required String portfolioId}) async {
    _navigationState = _navigationService.navigateToPreviousYear(
        currentState: _navigationState);
    await _loadDataForCurrentView(portfolioId);
  }

  /// Navigate to next year
  Future<void> navigateToNextYear({required String portfolioId}) async {
    _navigationState =
        _navigationService.navigateToNextYear(currentState: _navigationState);
    await _loadDataForCurrentView(portfolioId);
  }

  /// Load data appropriate for current view type
  Future<void> _loadDataForCurrentView(
    String portfolioId, {
    bool keepCurrentData = false,
  }) async {
    final loadGeneration = ++_viewLoadGeneration;
    AppLogger.info(
      '[Cubit] Loading data for view: ${_navigationState.viewType}, portfolioId: $portfolioId, year: ${_navigationState.year}',
      tag: 'TradeCalendarCubit',
    );

    final currentData = switch (state) {
      TradeCalendarLoaded() => state as TradeCalendarLoaded,
      TradeCalendarRefreshing(:final currentData) => currentData,
      TradeCalendarFiltering(:final currentData) => currentData,
      _ => null,
    };
    if (keepCurrentData && currentData != null) {
      emit(TradeCalendarRefreshing(currentData: currentData));
    } else {
      emit(const TradeCalendarLoading());
    }

    try {
      final dateRange =
          _navigationService.getDateRangeForView(_navigationState);

      entities.TradeCalendar calendarData;

      switch (_navigationState.viewType) {
        case view_models.CalendarViewType.yearly:
          // Load entire year data using date range
          AppLogger.debug(
            '[Cubit] Loading yearly data from ${dateRange.startDate} to ${dateRange.endDate}',
            tag: 'TradeCalendarCubit',
          );
          final start = dateRange.startDate;
          final end = dateRange.endDate;
          calendarData = await _loadCachedCalendar(
            'range:$portfolioId:${start.toIso8601String()}:${end.toIso8601String()}',
            () => _getTradeCalendarByDateRange(portfolioId,
                startDate: start, endDate: end),
          );
          break;

        case view_models.CalendarViewType.monthly:
          // Load specific month
          final year = _navigationState.year;
          final month = _navigationState.month!;
          calendarData = await _loadCachedCalendar(
            'month:$portfolioId:$year:$month',
            () =>
                _getTradeCalendarByMonth(portfolioId, year: year, month: month),
          );
          break;

        case view_models.CalendarViewType.daily:
          // Load specific day
          final date = DateTime(_navigationState.year, _navigationState.month!,
              _navigationState.day!);
          calendarData = await _loadCachedCalendar(
            'day:$portfolioId:${date.toIso8601String()}',
            () => _getTradeCalendarByDay(portfolioId, date: date),
          );
          break;
      }

      // Convert to view models and emit state unless superseded by a newer switch/load.
      if (isClosed || loadGeneration != _viewLoadGeneration) return;
      await _emitHierarchicalCalendarState(calendarData, portfolioId);
      unawaited(_updateValuations(calendarData, portfolioId, loadGeneration,
          hierarchical: true));
    } catch (error, stackTrace) {
      if (isClosed || loadGeneration != _viewLoadGeneration) return;
      AppLogger.error(
        'Failed to load calendar data for current view',
        tag: 'TradeCalendarCubit',
        error: error,
        stackTrace: stackTrace,
      );

      emit(TradeCalendarError(
          message: _getErrorMessage(error), stackTrace: stackTrace));
    }
  }

  Future<void> _updateValuations(
    entities.TradeCalendar calendar,
    String portfolioId,
    int loadGeneration, {
    bool hierarchical = false,
  }) async {
    final repository = _repository;
    if (repository == null || isClosed || loadGeneration != _viewLoadGeneration) {
      return;
    }
    final trades = calendar.allTrades;
    if (trades.isEmpty) return;
    try {
      final valuations = await repository.getOpenTradeValuations(trades);
      final current = state;
      if (isClosed || loadGeneration != _viewLoadGeneration ||
          valuations.isEmpty || current is! TradeCalendarLoaded ||
          !identical(current.entityData, calendar)) {
        return;
      }

      final updated = calendar.copyWith(portfolioTrades: {
        for (final entry in calendar.portfolioTrades.entries)
          entry.key: [
            for (final trade in entry.value)
              valuations[trade.tradeId]?.applyTo(trade) ?? trade,
          ],
      });
      final filter = current.selectedDateRange;
      if (filter != null) {
        final data = TradeCalendarConverter.convertEntityToCalendarData(entity: updated);
        final now = DateTime.now();
        emit(current.copyWith(
          entityData: updated,
          lastUpdated: now,
          viewModel: TradeCalendarViewModel(
            portfolioId: portfolioId,
            calendarData: _filterCalendarDataByDate(data, filter),
            dateFilter: filter,
            lastUpdated: now,
          ),
        ));
      } else if (hierarchical) {
        await _emitHierarchicalCalendarState(updated, portfolioId);
      } else {
        await _processTradeCalendarData(updated, portfolioId, null, isRefresh: false);
      }
    } catch (error) {
      AppLogger.warning('Could not update calendar valuations: ${error.runtimeType}',
          tag: 'TradeCalendarCubit');
    }
  }

  /// Emit hierarchical calendar state based on view type
  Future<void> _emitHierarchicalCalendarState(
    entities.TradeCalendar calendarData,
    String portfolioId,
  ) async {
    AppLogger.info(
      '[Cubit] Creating view model from entity with ${calendarData.portfolioTrades.length} portfolios',
      tag: 'TradeCalendarCubit',
    );

    // Use the factory method to properly create view model with tradeDetailsData
    final viewModel = TradeCalendarViewModel.fromEntity(calendarData);

    AppLogger.info(
      '[Cubit] View model created with tradeDetailsData: ${viewModel.tradeDetailsData?.length ?? 0} date entries',
      tag: 'TradeCalendarCubit',
    );

    emit(TradeCalendarLoaded(
        viewModel: viewModel,
        entityData: calendarData,
        lastUpdated: DateTime.now()));
  }

  /// Get aggregated yearly calendar data
  view_models.YearlyCalendarData? getYearlyCalendarData() {
    final currentState = state;
    if (currentState is! TradeCalendarLoaded) {
      AppLogger.info(
        '[Cubit] getYearlyCalendarData called but state is not TradeCalendarLoaded',
        tag: 'TradeCalendarCubit',
      );
      return null;
    }

    final tradeDetailsData = currentState.viewModel.tradeDetailsData ?? {};

    AppLogger.info(
      '[Cubit] getYearlyCalendarData for year ${_navigationState.year}, tradeDetailsData has ${tradeDetailsData.length} date entries',
      tag: 'TradeCalendarCubit',
    );

    if (tradeDetailsData.isEmpty) {
      ProductTelemetry.instance.emptyState('trade_calendar_empty');
      AppLogger.error('[Cubit] ⚠️ tradeDetailsData is EMPTY!',
          tag: 'TradeCalendarCubit');
    } else {
      AppLogger.debug(
        '[Cubit] Sample date keys: ${tradeDetailsData.keys.take(5).join(", ")}',
        tag: 'TradeCalendarCubit',
      );
    }

    return _aggregationService.aggregateYearlyData(
        calendarData: tradeDetailsData, year: _navigationState.year);
  }

  /// Get aggregated monthly calendar data
  view_models.MonthlyCalendarData? getMonthlyCalendarData() {
    final currentState = state;
    if (currentState is! TradeCalendarLoaded || _navigationState.month == null)
      return null;

    final tradeDetailsData = currentState.viewModel.tradeDetailsData ?? {};

    return _aggregationService.aggregateMonthlyData(
      calendarData: tradeDetailsData,
      year: _navigationState.year,
      month: _navigationState.month!,
    );
  }

  /// Get aggregated daily calendar data
  view_models.DailyCalendarData? getDailyCalendarData() {
    final currentState = state;
    if (currentState is! TradeCalendarLoaded ||
        _navigationState.month == null ||
        _navigationState.day == null) return null;

    final tradeDetailsData = currentState.viewModel.tradeDetailsData ?? {};

    return _aggregationService.aggregateDailyData(
      calendarData: tradeDetailsData,
      date: DateTime(_navigationState.year, _navigationState.month!,
          _navigationState.day!),
    );
  }
}

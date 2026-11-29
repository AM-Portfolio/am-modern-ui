import 'package:am_design_system/am_design_system.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:am_common/am_common.dart';
import 'package:am_library/am_library.dart';
import '../../internal/domain/entities/portfolio_holding.dart';
import '../../internal/domain/entities/portfolio_summary.dart';
import '../../internal/services/portfolio_service.dart';
import 'portfolio_state.dart';
import '../../internal/data/dtos/portfolio_summary_dto.dart';
import '../../internal/data/dtos/portfolio_socket_update_dto.dart';
import '../../internal/data/dtos/portfolio_create_request_dto.dart';
import '../../internal/data/dtos/portfolio_update_request_dto.dart';
import 'package:get_it/get_it.dart';
import 'dart:convert';
import 'dart:async';
import 'package:uuid/uuid.dart';

class PortfolioCubit extends Cubit<PortfolioState> {
  final String _debugId = DateTime.now().millisecondsSinceEpoch
      .toString()
      .substring(8);

  PortfolioCubit(this._portfolioService, {AmStompClient? stompClient})
    : _stompClient = stompClient ?? GetIt.instance<AmStompClient>(),
      super(PortfolioInitial());

  final PortfolioService _portfolioService;
  final AmStompClient _stompClient;

  StreamingHeartbeatService? _heartbeat;

  // Subscription management
  bool _isSubscribed = false;
  StreamSubscription? _socketSubscription;
  
  String? _subPortfolioId;
  String? _lastSentPortfolioId;
  DateTime? _lastStatusErrorTime;
  StreamSubscription<StompStatus>? _statusSubscription;

  bool isLiveDataActive = false;
  bool _portfolioStreamingAllowed = false;

  String? _loadingPortfolioId;
  String? _loadedPortfolioId;
  int _requestGen = 0;
  final Map<String, PortfolioLoaded> _scopeSnapshots = {};

  String _currentTimeFrame = 'all';
  String _allPersona = 'household';

  void setTimeFrame(String timeFrame) {
    if (_currentTimeFrame == timeFrame) return;
    _currentTimeFrame = timeFrame;
    _refreshSummaryForTimeFrame();
  }

  Future<void> _refreshSummaryForTimeFrame() async {
    final currentState = state;
    if (currentState is PortfolioLoaded) {
      try {
        emit(currentState.copyWith(isRefreshing: true));
        final summary = await _portfolioService.getPortfolioSummaryById(
          currentState.portfolioId,
          _currentTimeFrame,
        );
        // Day P&L is session-scoped — keep last good pair when interval omits both.
        final day = _mergeDayPnl(
          incomingToday: summary.todayChange,
          incomingPct: summary.todayChangePercentage,
          priorToday: currentState.summary.todayChange,
          priorPct: currentState.summary.todayChangePercentage,
        );
        final merged = summary.copyWith(
          todayChange: day.today,
          todayChangePercentage: day.pct,
        );
        emit(currentState.copyWith(summary: merged, isRefreshing: false));
      } catch (e) {
        CommonLogger.error('Failed to refresh summary for timeframe $_currentTimeFrame', error: e, tag: 'PortfolioCubit');
        emit(currentState.copyWith(isRefreshing: false));
      }
    }
  }

  /// When false (e.g. Dashboard tab active), skip STOMP portfolio interest registration.
  void setPortfolioStreamingAllowed(bool allowed) {
    if (_portfolioStreamingAllowed == allowed) return;
    _portfolioStreamingAllowed = allowed;
    if (!allowed) {
      unsubscribeFromPortfolioUpdates();
    }
  }

  /// Subscribe to portfolio updates via WebSocket
  void subscribeToPortfolioUpdates({
    String? portfolioId,
    bool forceResubscribe = false,
  }) {
    if (portfolioId != null) {
      _subPortfolioId = portfolioId;
    }

    if (!_portfolioStreamingAllowed) return;

    _ensureStatusListener();

    if (_stompClient.isConnected) {
      final portfolioChanged =
          portfolioId != null && portfolioId != _lastSentPortfolioId;
      if (!_isSubscribed || portfolioChanged || forceResubscribe) {
        _performSubscription(
          forceResubscribe: forceResubscribe || portfolioChanged,
        );
      }
      return;
    }

    CommonLogger.info(
      'WebSocket not connected yet. Waiting for connection to subscribe...',
      tag: 'PortfolioCubit',
    );
  }

  void _ensureStatusListener() {
    _statusSubscription ??= _stompClient.status.listen((status) {
      if (status == StompStatus.error) {
        // Throttle error logs to once every 30 seconds
        final now = DateTime.now();
        if (_lastStatusErrorTime == null || 
            now.difference(_lastStatusErrorTime!) > const Duration(seconds: 30)) {
          CommonLogger.info(
            '[$_debugId] PortfolioCubit: Status changed to $status (Throttled)',
            tag: 'PortfolioCubit',
          );
          _lastStatusErrorTime = now;
        }
      } else {
        CommonLogger.info(
          '[$_debugId] PortfolioCubit: Status changed to $status',
          tag: 'PortfolioCubit',
        );
      }
      
      if (status == StompStatus.connected && _portfolioStreamingAllowed) {
        CommonLogger.info(
          '[$_debugId] PortfolioCubit: Connected event received, calling _performSubscription',
          tag: 'PortfolioCubit',
        );
        _performSubscription(
          forceResubscribe: _lastSentPortfolioId != _subPortfolioId,
        );
      }

      if (status == StompStatus.disconnected || status == StompStatus.error) {
        _isSubscribed = false;
        _lastSentPortfolioId = null;
        isLiveDataActive = false;
        if (state is PortfolioLoaded) {
          emit((state as PortfolioLoaded).copyWith(isLiveDataActive: false));
        }
      }
    });
  }

  void _performSubscription({bool forceResubscribe = false}) {
    if (!_portfolioStreamingAllowed) return;

    CommonLogger.info('[$_debugId] Hello', tag: 'PortfolioCubit');

    const destination = '/user/queue/portfolio';
    _stompClient.subscribe(destination, forceResubscribe: forceResubscribe);
    CommonLogger.info(
      '[$_debugId] Subscribed to $destination (forceResubscribe=$forceResubscribe)',
      tag: 'PortfolioCubit',
    );

    // Trigger backend portfolio watch + stream
    if (_subPortfolioId != null &&
        (forceResubscribe || _lastSentPortfolioId != _subPortfolioId)) {
      final traceId = Uuid().v4();
      final body =
          '{"portfolioId": "$_subPortfolioId"}';

      CommonLogger.info(
        'Triggering calculation for portfolio: $_subPortfolioId',
        tag: 'PortfolioCubit',
      );

      _stompClient.send(
        destination: '/app/portfolio/subscribe',
        headers: {
          'X-Correlation-Id': traceId,
          'content-type': 'application/json',
        },
        body: body,
      );
      _lastSentPortfolioId = _subPortfolioId;
    }

    _heartbeat ??= StreamingHeartbeatService(_stompClient);
    _heartbeat!.start();

    if (!_isSubscribed) {
      CommonLogger.info(
        '[$_debugId] 🎧 PortfolioCubit: Setting up message listener...',
        tag: 'PortfolioCubit',
      );

      // Cancel any existing subscription before creating a new one
      _socketSubscription?.cancel();

      _socketSubscription = _stompClient.messages.listen((frame) {
        CommonLogger.info(
          '[$_debugId] 📨 PortfolioCubit: Frame received from stream!',
          tag: 'PortfolioCubit',
        );

        final destination = frame.headers['destination'];
        CommonLogger.info(
          '[$_debugId] 📍 PortfolioCubit: Destination = $destination',
          tag: 'PortfolioCubit',
        );

        if (destination != null && destination.contains('portfolio')) {
          CommonLogger.info(
            '✅ PortfolioCubit: Destination matches "portfolio"',
            tag: 'PortfolioCubit',
          );

          if (frame.body != null) {
            CommonLogger.info(
              '📦 PortfolioCubit: Frame has body, length = ${frame.body!.length}',
              tag: 'PortfolioCubit',
            );

            try {
              CommonLogger.info(
                '⚙️ PortfolioCubit: Parsing JSON...',
                tag: 'PortfolioCubit',
              );
              final json = jsonDecode(frame.body!);

              CommonLogger.info(
                '💾 PortfolioCubit: Calling updateSummaryFromSocket with currentValue=${json['currentValue']}',
                tag: 'PortfolioCubit',
              );
              updateSummaryFromSocket(json);
            } catch (e) {
              CommonLogger.error(
                '❌ PortfolioCubit: Error parsing WebSocket message',
                error: e,
                tag: 'PortfolioCubit',
              );
            }
          } else {
            CommonLogger.warning(
              '⚠️ PortfolioCubit: Frame body is null',
              tag: 'PortfolioCubit',
            );
          }
        } else {
          CommonLogger.debug(
            '⏭️ PortfolioCubit: Skipping frame, destination does not contain "portfolio"',
            tag: 'PortfolioCubit',
          );
        }
      });

      _isSubscribed = true;
      CommonLogger.info(
        '✅ PortfolioCubit: Message listener setup complete',
        tag: 'PortfolioCubit',
      );
    }
  }

  /// Unsubscribe from portfolio updates
  void unsubscribeFromPortfolioUpdates() {
    _heartbeat?.stop();

    if (_stompClient.isConnected) {
      _stompClient.send(
        destination: '/app/portfolio/unsubscribe',
        headers: {'content-type': 'application/json'},
        body: '{}',
      );
    }

    if (_isSubscribed) {
      CommonLogger.info(
        '[$_debugId] PortfolioCubit: Unsubscribing from updates',
        tag: 'PortfolioCubit',
      );
      _stompClient.unsubscribe('/user/queue/portfolio');

      // Cancel the stream subscription to stop listening to messages
      _socketSubscription?.cancel();
      _socketSubscription = null;

      _isSubscribed = false;
    }
  }

  @override
  Future<void> close() {
    _statusSubscription?.cancel();
    _heartbeat?.dispose();
    unsubscribeFromPortfolioUpdates();
    return super.close();
  }

  Future<void> loadPortfolio() async {
    CommonLogger.methodEntry(
      'loadPortfolio',
      tag: 'PortfolioCubit',
      metadata: {},
    );
    CommonLogger.stateChange(
      '${state.runtimeType}',
      'PortfolioLoading',
      tag: 'PortfolioCubit',
    );

    emit(PortfolioLoading(portfolioList: state.portfolioList));

    try {
      CommonLogger.info(
        'Starting portfolio data fetch via service',
        tag: 'PortfolioCubit',
      );

      // Progressive Loading: Fetch Summary first (Fast)
      final summary = await _portfolioService.getPortfolioSummary(_currentTimeFrame);

      if (!isClosed) {
        emit(
          PortfolioLoaded(
            portfolioId: 'GLOBAL',
            summary: summary,
            holdings: const [],
            portfolioList: state.portfolioList,
            isHoldingsLoading: true,
          ),
        );
      }

      // Then fetch Holdings (Slow)
      final holdings = await _portfolioService.getPortfolioHoldings();

      CommonLogger.stateChange(
        'PortfolioLoading',
        'PortfolioLoaded',
        tag: 'PortfolioCubit',
      );
      CommonLogger.info(
        'Portfolio data loaded successfully via service (${holdings.holdings.length} holdings)',
        tag: 'PortfolioCubit',
      );

      if (!isClosed) {
        emit(
          PortfolioLoaded(
            portfolioId: 'GLOBAL',
            summary: summary,
            holdings: holdings.holdings,
            portfolioList: state.portfolioList,
            isHoldingsLoading: false,
          ),
        );
      }

      CommonLogger.methodExit(
        'loadPortfolio',
        tag: 'PortfolioCubit',
        metadata: {'status': 'success'},
      );
    } catch (error) {
      CommonLogger.stateChange(
        'PortfolioLoading',
        'PortfolioError',
        tag: 'PortfolioCubit',
        event: error.toString(),
      );
      CommonLogger.error(
        'Failed to load portfolio via service',
        tag: 'PortfolioCubit',
        error: error,
        stackTrace: StackTrace.current,
      );

      if (!isClosed) {
        emit(
          PortfolioError(error.toString(), portfolioList: state.portfolioList),
        );
      }

      CommonLogger.methodExit(
        'loadPortfolio',
        tag: 'PortfolioCubit',
        metadata: {'status': 'error'},
      );
    }
  }

  /// Load merged data for all portfolios.
  /// [persona] is `you`, `household`, or a family member id.
  Future<void> loadAllPortfolios({String? persona}) async {
    final scope = persona ?? _allPersona;
    _allPersona = scope;
    final scopeId = 'all|$scope';
    if (_loadedPortfolioId == scopeId &&
        state is PortfolioLoaded &&
        (state as PortfolioLoaded).portfolioId == 'all' &&
        !(state as PortfolioLoaded).isStale &&
        !(state as PortfolioLoaded).isRefreshing) {
      return;
    }
    final gen = ++_requestGen;
    bool current() => gen == _requestGen && !isClosed;
    CommonLogger.methodEntry('loadAllPortfolios', tag: 'PortfolioCubit');
    final cached = _scopeSnapshots[scopeId];
    if (cached != null) {
      emit(cached.copyWith(isStale: true, isRefreshing: true));
    } else {
      emit(PortfolioLoading(portfolioList: state.portfolioList));
    }

    try {
      final summary = await _portfolioService.getPortfolioSummaryById(
        scopeId,
        _currentTimeFrame,
      );
      if (!current()) return;
      emit(
        PortfolioLoaded(
          portfolioId: 'all',
          summary: summary,
          holdings: cached?.holdings ?? const [],
          portfolioList: state.portfolioList,
          isHoldingsLoading: true,
          isRefreshing: true,
        ),
      );
      final holdings = await _portfolioService.getPortfolioHoldingsById(scopeId);
      if (!current()) return;
      final loaded = PortfolioLoaded(
        portfolioId: 'all',
        summary: summary,
        holdings: holdings.holdings,
        portfolioList: state.portfolioList,
      );
      _scopeSnapshots[scopeId] = loaded;
      _loadedPortfolioId = scopeId;
      emit(loaded);
    } catch (e) {
      CommonLogger.error('loadAllPortfolios Error', error: e, tag: 'PortfolioCubit');
      if (current()) {
        if (cached != null) {
          emit(cached.copyWith(isStale: false, isRefreshing: false));
        } else {
          emit(PortfolioError(e.toString(), portfolioList: state.portfolioList));
        }
      }
    }
  }

  /// Load portfolio data for a specific portfolio ID
  Future<void> loadPortfolioById(String portfolioId) async {
    if (_loadingPortfolioId == portfolioId) return;

    final currentState = state;
    if (_loadedPortfolioId == portfolioId &&
        currentState is PortfolioLoaded &&
        currentState.portfolioId == portfolioId &&
        !currentState.isStale) {
      return;
    }

    final gen = ++_requestGen;
    bool current() => gen == _requestGen && !isClosed;
    _loadingPortfolioId = portfolioId;

    CommonLogger.methodEntry(
      'loadPortfolioById',
      tag: 'PortfolioCubit',
      metadata: {'portfolioId': portfolioId},
    );
    CommonLogger.stateChange(
      '${state.runtimeType}',
      'PortfolioLoading',
      tag: 'PortfolioCubit',
    );

    final remembered = _scopeSnapshots[portfolioId];
    if (remembered != null && current()) {
      emit(remembered.copyWith(isStale: true, isRefreshing: true));
    }

    try {
      final cachedHoldings = await _portfolioService.getCachedPortfolioHoldingsById(portfolioId);
      final cachedSummary = await _portfolioService.getCachedPortfolioSummaryById(portfolioId);

      if (cachedHoldings != null && cachedSummary != null) {
        if (current()) {
          emit(
            PortfolioLoaded(
              portfolioId: portfolioId,
              summary: cachedSummary,
              holdings: cachedHoldings.holdings,
              portfolioList: state.portfolioList,
              isStale: true,
            ),
          );
        }
      } else {
        if (!isClosed) {
          if (state is PortfolioLoaded) {
            emit((state as PortfolioLoaded).copyWith(isStale: true, isHoldingsLoading: true));
          } else {
            emit(PortfolioLoading(portfolioList: state.portfolioList));
          }
        }
      }
    } catch (e) {
      if (!isClosed) {
        if (state is PortfolioLoaded) {
          emit((state as PortfolioLoaded).copyWith(isStale: true, isHoldingsLoading: true));
        } else {
          emit(PortfolioLoading(portfolioList: state.portfolioList));
        }
      }
    }

    final sw = Stopwatch()..start();
    try {
      CommonLogger.info(
        'Starting portfolio data fetch by ID via service',
        tag: 'PortfolioCubit',
      );

      // Progressive Loading: Fetch Summary first (Fast)
      final summary = await _portfolioService.getPortfolioSummaryById(
        portfolioId,
        _currentTimeFrame,
      );

      if (current()) {
        emit(
          PortfolioLoaded(
            portfolioId: portfolioId,
            summary: summary,
            holdings: const [],
            portfolioList: state.portfolioList,
            isHoldingsLoading: true,
          ),
        );
      }

      // Then fetch Holdings (Slow)
      final holdings = await _portfolioService.getPortfolioHoldingsById(portfolioId);
      sw.stop();
      ProductTelemetry.instance.widgetTiming(
        widget: 'portfolio_holdings',
        durationMs: sw.elapsedMilliseconds,
        operation: 'fetch',
        technicalArea: 'portfolio',
      );
      if (holdings.holdings.isEmpty) {
        ProductTelemetry.instance.emptyState('holdings_empty');
      }

      CommonLogger.stateChange(
        'PortfolioLoading',
        'PortfolioLoaded',
        tag: 'PortfolioCubit',
      );
      CommonLogger.info(
        'Portfolio data loaded successfully by ID via service (${holdings.holdings.length} holdings)',
        tag: 'PortfolioCubit',
      );

      if (current()) {
        _loadedPortfolioId = portfolioId;
        final loaded = PortfolioLoaded(
          portfolioId: portfolioId,
          summary: summary,
          holdings: holdings.holdings,
          portfolioList: state.portfolioList,
          isHoldingsLoading: false,
        );
        _scopeSnapshots[portfolioId] = loaded;
        emit(loaded);
      }

      CommonLogger.methodExit(
        'loadPortfolioById',
        tag: 'PortfolioCubit',
        metadata: {'status': 'success'},
      );
    } catch (error) {
      sw.stop();
      ProductTelemetry.instance.widgetTiming(
        widget: 'portfolio_holdings',
        durationMs: sw.elapsedMilliseconds,
        operation: 'fetch_error',
        technicalArea: 'portfolio',
      );
      ProductTelemetry.instance.clientError(errorType: 'portfolio_holdings');
      CommonLogger.stateChange(
        'PortfolioLoading',
        'PortfolioError',
        tag: 'PortfolioCubit',
        event: error.toString(),
      );
      CommonLogger.error(
        'Failed to load portfolio by ID via service',
        tag: 'PortfolioCubit',
        error: error,
        stackTrace: StackTrace.current,
      );

      if (current()) {
        emit(
          PortfolioError(error.toString(), portfolioList: state.portfolioList),
        );
      }

      CommonLogger.methodExit(
        'loadPortfolioById',
        tag: 'PortfolioCubit',
        metadata: {'status': 'error'},
      );
    } finally {
      if (_loadingPortfolioId == portfolioId) {
        _loadingPortfolioId = null;
      }
    }
  }

  /// Load only portfolio summary (without holdings) for overview page
  Future<void> loadPortfolioSummaryOnly(
    String portfolioId,
  ) async {
    CommonLogger.methodEntry(
      'loadPortfolioSummaryOnly',
      tag: 'PortfolioCubit',
      metadata: {'portfolioId': portfolioId},
    );
    CommonLogger.stateChange(
      '${state.runtimeType}',
      'PortfolioLoading',
      tag: 'PortfolioCubit',
    );

    emit(PortfolioLoading());

    try {
      CommonLogger.info(
        'Starting portfolio summary fetch (without holdings) by ID via service',
        tag: 'PortfolioCubit',
      );

      // Only fetch summary, not holdings
      final summary = await _portfolioService.getPortfolioSummaryById(
        portfolioId,
        _currentTimeFrame,
      );

      CommonLogger.stateChange(
        'PortfolioLoading',
        'PortfolioLoaded',
        tag: 'PortfolioCubit',
      );
      CommonLogger.info(
        'Portfolio summary loaded successfully by ID via service',
        tag: 'PortfolioCubit',
      );

      if (!isClosed) {
        // Emit with empty holdings list since we only need summary for overview
        emit(
          PortfolioLoaded(
            portfolioId: portfolioId,
            summary: summary,
            holdings: [],
            portfolioList: state.portfolioList,
          ),
        );
      }

      CommonLogger.methodExit(
        'loadPortfolioSummaryOnly',
        tag: 'PortfolioCubit',
        metadata: {'status': 'success'},
      );
    } catch (error) {
      CommonLogger.stateChange(
        'PortfolioLoading',
        'PortfolioError',
        tag: 'PortfolioCubit',
        event: error.toString(),
      );
      CommonLogger.error(
        'Failed to load portfolio summary by ID via service',
        tag: 'PortfolioCubit',
        error: error,
        stackTrace: StackTrace.current,
      );

      if (!isClosed) {
        emit(
          PortfolioError(error.toString(), portfolioList: state.portfolioList),
        );
      }

      CommonLogger.methodExit(
        'loadPortfolioSummaryOnly',
        tag: 'PortfolioCubit',
        metadata: {'status': 'error'},
      );
    }
  }

  void changeView(PortfolioViewType viewType) {
    final currentState = state;
    if (currentState is PortfolioLoaded) {
      emit(currentState.copyWith(currentView: viewType));
    }
  }

  Future<void> refreshPortfolio() async {
    final currentState = state;
    if (currentState is PortfolioLoaded) {
      try {
        CommonLogger.info(
          'Refreshing portfolio data via service',
          tag: 'PortfolioCubit',
        );

        // Keep current state while refreshing, set refreshing to true
        if (!isClosed) {
          emit(currentState.copyWith(isRefreshing: true));
        }

        // Use portfolio service to refresh data
        final results = await Future.wait([
          _portfolioService.getPortfolioHoldings(),
          _portfolioService.getPortfolioSummary(_currentTimeFrame),
        ]);

        final holdings = results[0] as PortfolioHoldings;
        final summary = results[1] as PortfolioSummary;

        emit(
          currentState.copyWith(
            summary: summary,
            holdings: holdings.holdings,
            isRefreshing: false,
          ),
        );

        CommonLogger.info(
          'Portfolio data refreshed successfully via service',
          tag: 'PortfolioCubit',
        );
      } catch (error) {
        CommonLogger.error(
          'Failed to refresh portfolio via service',
          tag: 'PortfolioCubit',
        );
        if (!isClosed) {
          emit(
            PortfolioError(
              error.toString(),
              portfolioList: state.portfolioList,
            ),
          );
        }
      }
    } else {
      loadPortfolio();
    }
  }

  /// Refresh portfolio data for a specific portfolio ID
  Future<void> refreshPortfolioById(String portfolioId) async {
    final currentState = state;
    if (currentState is PortfolioLoaded) {
      try {
        CommonLogger.info(
          'Refreshing portfolio data by ID via service',
          tag: 'PortfolioCubit',
        );

        // Keep current state while refreshing, set refreshing to true
        if (!isClosed) {
          emit(currentState.copyWith(isRefreshing: true));
        }

        // Use portfolio service to refresh data by portfolio ID
        final results = await Future.wait([
          _portfolioService.getPortfolioHoldingsById(portfolioId),
          _portfolioService.getPortfolioSummaryById(portfolioId, _currentTimeFrame),
        ]);

        final holdings = results[0] as PortfolioHoldings;
        final summary = results[1] as PortfolioSummary;

        if (!isClosed) {
          emit(
            currentState.copyWith(
              summary: summary,
              holdings: holdings.holdings,
              isRefreshing: false,
            ),
          );
        }

        CommonLogger.info(
          'Portfolio data refreshed successfully by ID via service',
          tag: 'PortfolioCubit',
        );
      } catch (error) {
        CommonLogger.error(
          'Failed to refresh portfolio by ID via service',
          tag: 'PortfolioCubit',
        );
        if (!isClosed) {
          emit(
            PortfolioError(
              error.toString(),
              portfolioList: state.portfolioList,
            ),
          );
        }
      }
    } else {
      loadPortfolioById(portfolioId);
    }
  }

  /// Load portfolios list for the specified user
  Future<void> loadPortfoliosList() async {
    CommonLogger.methodEntry(
      'loadPortfoliosList',
      tag: 'PortfolioCubit',
      metadata: {},
    );
    CommonLogger.stateChange(
      '${state.runtimeType}',
      'PortfolioListLoading',
      tag: 'PortfolioCubit',
    );

    emit(PortfolioListLoading(portfolioList: state.portfolioList));

    try {
      CommonLogger.info(
        'Starting portfolio list fetch via service',
        tag: 'PortfolioCubit',
      );

      final portfolioList = await _portfolioService.getPortfoliosList();

      CommonLogger.stateChange(
        'PortfolioListLoading',
        'PortfolioListLoaded',
        tag: 'PortfolioCubit',
      );
      CommonLogger.info(
        'Portfolio list loaded successfully via service (${portfolioList.count} portfolios)',
        tag: 'PortfolioCubit',
      );

      if (!isClosed) {
        emit(PortfolioListLoaded(portfolioList: portfolioList));
      }

      CommonLogger.methodExit(
        'loadPortfoliosList',
        tag: 'PortfolioCubit',
        metadata: {'status': 'success'},
      );
    } catch (error) {
      CommonLogger.stateChange(
        'PortfolioListLoading',
        'PortfolioListError',
        tag: 'PortfolioCubit',
        event: error.toString(),
      );
      CommonLogger.error(
        'Failed to load portfolio list via service',
        tag: 'PortfolioCubit',
        error: error,
        stackTrace: StackTrace.current,
      );

      if (!isClosed) {
        emit(
          PortfolioListError(
            error.toString(),
            portfolioList: state.portfolioList,
          ),
        );
      }

      CommonLogger.methodExit(
        'loadPortfoliosList',
        tag: 'PortfolioCubit',
        metadata: {'status': 'error'},
      );
    }
  }

  /// Refresh portfolios list
  Future<void> refreshPortfoliosList() async {
    final currentState = state;
    if (currentState is PortfolioListLoaded) {
      try {
        CommonLogger.info(
          'Refreshing portfolio list via service',
          tag: 'PortfolioCubit',
        );

        // Keep current state while refreshing, set refreshing to true
        if (!isClosed) {
          emit(currentState.copyWith(isRefreshing: true));
        }

        final portfolioList = await _portfolioService.getPortfoliosList();

        if (!isClosed) {
          emit(
            currentState.copyWith(
              portfolioList: portfolioList,
              isRefreshing: false,
            ),
          );
        }

        CommonLogger.info(
          'Portfolio list refreshed successfully via service',
          tag: 'PortfolioCubit',
        );
      } catch (error) {
        CommonLogger.error(
          'Failed to refresh portfolio list via service',
          tag: 'PortfolioCubit',
          error: error,
        );
        if (!isClosed) {
          emit(
            PortfolioListError(
              error.toString(),
              portfolioList: state.portfolioList,
            ),
          );
        }
      }
    } else {
      loadPortfoliosList();
    }
  }

  /// Update portfolio summary from WebSocket data
  void updateSummaryFromSocket(Map<String, dynamic> json) {
    if (isClosed) return;

    final currentState = state;
    if (currentState is PortfolioLoaded) {
      try {
        CommonLogger.debug(
          'Processing WebSocket update in Cubit for state: PortfolioLoaded',
          tag: 'PortfolioCubit',
        );
        // 1. Parse DTO using the specific Socket DTO
        final dto = PortfolioSocketUpdateDto.fromJson(json);

        // 1.1 Validate portfolio matching if portfolioId is present in update
        if (dto.portfolioId != null &&
            dto.portfolioId != currentState.portfolioId) {
          CommonLogger.warning(
            '⏭️ Skipping WebSocket update: Portfolio mismatch. Received: ${dto.portfolioId}, Current: ${currentState.portfolioId}',
            tag: 'PortfolioCubit',
          );
          return;
        }

        CommonLogger.info(
          '📨 Received socket update for portfolio: ${dto.portfolioId ?? 'current'}',
          tag: 'PortfolioCubit',
        );

        // 2. Update Summary
        double newTotalGainLoss = dto.totalGainLoss;
        double newTotalGainLossPercentage = dto.totalGainLossPercentage;
        
        if (_currentTimeFrame != 'all') {
          final baselineWealth = currentState.summary.totalValue - currentState.summary.totalGainLoss;
          if (baselineWealth > 0) {
            newTotalGainLoss = dto.currentValue - baselineWealth;
            newTotalGainLossPercentage = (newTotalGainLoss / baselineWealth) * 100.0;
          } else {
            newTotalGainLoss = currentState.summary.totalGainLoss;
            newTotalGainLossPercentage = currentState.summary.totalGainLossPercentage;
          }
        }

        // After cash close, keep API freeze day% — do not let STOMP overwrite session P&L.
        final freezeDayPct = !_isNseCashSessionOpenIst();
        final day = freezeDayPct
            ? (
                today: currentState.summary.todayChange,
                pct: currentState.summary.todayChangePercentage,
              )
            : _mergeDayPnl(
                incomingToday: dto.todayGainLoss,
                incomingPct: dto.todayGainLossPercentage,
                priorToday: currentState.summary.todayChange,
                priorPct: currentState.summary.todayChangePercentage,
              );
        final updatedSummary = currentState.summary.copyWith(
          totalValue: dto.currentValue,
          investmentValue: dto.investmentValue,
          totalGainLoss: newTotalGainLoss,
          totalGainLossPercentage: newTotalGainLossPercentage,
          todayChange: day.today,
          todayChangePercentage: day.pct,
          lastUpdated: DateTime.now(),
        );

        // 3. Update Holdings if present in the update
        List<PortfolioHolding> updatedHoldings = currentState.holdings;

        if (dto.equities.isNotEmpty) {
          updatedHoldings = currentState.holdings
              .map((existing) {
                final update = dto.equities.firstWhere(
                  (e) => e.isin == existing.id || e.symbol == existing.symbol,
                  orElse: () => SocketEquityHoldingDto(
                    isin: '',
                    symbol: '',
                    name: '',
                    quantity: 0,
                    currentPrice: 0,
                    currentValue: 0,
                    investmentValue: 0,
                    profitLoss: 0,
                    profitLossPercentage: 0,
                    todayProfitLoss: 0,
                    todayProfitLossPercentage: 0,
                  ),
                );

                if (update.isin.isNotEmpty || update.symbol.isNotEmpty) {
                  return existing.copyWith(
                    name: update.name.isNotEmpty ? update.name : existing.name,
                    currentPrice: update.currentPrice,
                    currentValue: update.currentValue,
                    investedAmount: update.investmentValue,
                    totalGainLoss: update.profitLoss,
                    totalGainLossPercentage: update.profitLossPercentage,
                    todayChange: freezeDayPct
                        ? existing.todayChange
                        : update.todayProfitLoss,
                    todayChangePercentage: freezeDayPct
                        ? existing.todayChangePercentage
                        : update.todayProfitLossPercentage,
                    quantity: update.quantity > 0
                        ? update.quantity
                        : existing.quantity,
                  );
                }
                return existing;
              })
              .toList()
              .cast<PortfolioHolding>();
        }

        isLiveDataActive = true;

        emit(
          currentState.copyWith(
            summary: updatedSummary,
            holdings: updatedHoldings,
            isLiveDataActive: true,
          ),
        );
        CommonLogger.info(
          'State updated from WebSocket: Val=${dto.currentValue}',
          tag: 'PortfolioCubit',
        );
      } catch (e) {
        CommonLogger.error(
          'Failed to update summary from socket',
          error: e,
          tag: 'PortfolioCubit',
        );
      }
    } else {
      CommonLogger.warning(
        '⏭️ Received WebSocket update but state is ${currentState.runtimeType} (Expected PortfolioLoaded)',
        tag: 'PortfolioCubit',
      );
    }
  }

  /// Create a new portfolio
  Future<void> createPortfolio(PortfolioCreateRequestDto request) async {
    CommonLogger.methodEntry('createPortfolio', tag: 'PortfolioCubit');
    try {
      await _portfolioService.createPortfolio(request);
      await refreshPortfoliosList();
      PortfolioDataRefresh.instance.notifyImported();
      // If no portfolio was loaded (or it was 'all'), we might want to reload
      if (_loadedPortfolioId == 'all' || _loadedPortfolioId == null) {
        loadPortfolioById('all');
      }
    } catch (e) {
      CommonLogger.error(
        'Failed to create portfolio',
        tag: 'PortfolioCubit',
        error: e,
      );
      if (!isClosed) emit(PortfolioError('Failed to create portfolio'));
    }
  }

  /// Update an existing portfolio
  Future<void> updatePortfolio(
    String portfolioId,
    PortfolioUpdateRequestDto request,
  ) async {
    CommonLogger.methodEntry('updatePortfolio', tag: 'PortfolioCubit');
    try {
      await _portfolioService.updatePortfolio(portfolioId, request);
      await refreshPortfoliosList();
      if (_loadedPortfolioId == portfolioId) {
        loadPortfolioById(portfolioId);
      }
    } catch (e) {
      CommonLogger.error(
        'Failed to update portfolio',
        tag: 'PortfolioCubit',
        error: e,
      );
      if (!isClosed) emit(PortfolioError('Failed to update portfolio'));
    }
  }

  /// Delete a portfolio
  Future<void> deletePortfolio(
    String portfolioId, {
    bool deleteTrades = false,
  }) async {
    CommonLogger.methodEntry('deletePortfolio', tag: 'PortfolioCubit');
    try {
      await _portfolioService.deletePortfolio(
        portfolioId,
        deleteTrades: deleteTrades,
      );
      await refreshPortfoliosList();
      PortfolioDataRefresh.instance.notifyImported();
      if (_loadedPortfolioId == portfolioId || _loadedPortfolioId == null) {
        // If we deleted the currently loaded portfolio, switch to 'all' or empty state
        loadPortfolioById('all');
      }
    } catch (e) {
      CommonLogger.error(
        'Failed to delete portfolio',
        tag: 'PortfolioCubit',
        error: e,
      );
      if (!isClosed) emit(PortfolioError('Failed to delete portfolio'));
    }
  }

  /// Clears legacy demo dismiss flag (demo is no longer dismissible — it hides
  /// automatically once the user has a real portfolio). Kept for API compatibility.
  Future<void> dismissDemoPortfolio() async {
    CommonLogger.methodEntry('dismissDemoPortfolio', tag: 'PortfolioCubit');
    try {
      await refreshPortfoliosList();
      loadPortfolioById('all');
    } catch (e) {
      CommonLogger.error(
        'Failed to refresh after demo dismiss',
        tag: 'PortfolioCubit',
        error: e,
      );
      if (!isClosed) emit(PortfolioError('Failed to restore demo portfolio'));
    }
  }

  /// Keep prior day ₹/% only when the payload omits both. Never mix fresh ₹ with stale %.
  static ({double? today, double? pct}) _mergeDayPnl({
    required double? incomingToday,
    required double? incomingPct,
    required double? priorToday,
    required double? priorPct,
  }) {
    if (incomingToday == null && incomingPct == null) {
      return (today: priorToday, pct: priorPct);
    }
    return (today: incomingToday, pct: incomingPct);
  }

  /// NSE cash session Mon–Fri 09:15–15:30 Asia/Kolkata (aligns with backend CashSessionClock heuristic).
  static bool _isNseCashSessionOpenIst() {
    final now = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    if (now.weekday == DateTime.saturday || now.weekday == DateTime.sunday) {
      return false;
    }
    final mins = now.hour * 60 + now.minute;
    return mins >= (9 * 60 + 15) && mins < (15 * 60 + 30);
  }
}

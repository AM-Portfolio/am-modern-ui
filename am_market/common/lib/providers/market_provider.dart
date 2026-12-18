import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:am_design_system/am_design_system.dart';
import '../models/market_data.dart';
import '../models/available_indices.dart';
import '../models/indices_region.dart';
import '../models/historical_performance_model.dart';
import '../models/seasonality_model.dart';
import '../services/api_service.dart';
import '../data/repositories/market_data_repository.dart';

import 'package:am_common/core/services/price_service.dart';
import 'package:am_common/core/models/price_update_model.dart';

/// Market shell / module tabs that are not index symbols — never call
/// [MarketProvider.refreshIndexData] / `fetchIndexData` for these.
@visibleForTesting
const Set<String> kMarketNavigationOnlySelections = {
  'Streamer',
  'Instrument Explorer',
  'Security Explorer',
  'Price Test',
  'ETF Explorer',
  'Admin Dashboard',
  'Analysis Dashboard',
  'Developer Dashboard',
  'Market Analysis',
  'Heatmap',
  'Heatmap Explorer',
  // User-mode tabs (must stay in sync with dashboard_page titles)
  'Paper',
  'Watch List',
  'Watchlist',
  'Equity Insider',
  'Futures & Options',
  'IPO Center',
  'IPO',
};

class MarketProvider with ChangeNotifier {
  ApiService? _apiServiceOrNull;
  final MarketDataRepository? _repository;

  /// Lazily created so unit tests that never hit the network avoid GetIt.
  ApiService get _apiService => _apiServiceOrNull ??= ApiService();

  /// Test-only override for sparkline history fetches.
  @visibleForTesting
  Future<Map<String, List<Map<String, dynamic>>>> Function(
    List<String> symbols,
    String range,
  )? debugHistoryBatchFetcher;

  MarketProvider({
    MarketDataRepository? repository,
    ApiService? apiService,
  })  : _repository = repository,
        _apiServiceOrNull = apiService;

  /// True when [title] is a Market UI tab, not an index symbol.
  static bool isNavigationOnlySelection(String? title) {
    if (title == null || title.isEmpty) return false;
    return kMarketNavigationOnlySelections.contains(title);
  }

  AvailableIndices? _availableIndices;
  StockIndicesMarketData? _currentIndexData;
  List<StockIndicesMarketData> _allIndicesData = []; // Indian Market Overview
  List<StockIndicesMarketData> _globalIndicesData = [];
  IndicesRegion _indicesRegion = IndicesRegion.indian;

  // Metadata is requested by more than one market surface during its first
  // frame. Share an active request instead of issuing identical HTTP calls.
  Future<void>? _indicesLoadInFlight;
  Future<void>? _globalIndicesLoadInFlight;

  String? _selectedIndex;
  bool _isLoading = false;
  String? _error;
  bool _forceRefresh = false; // "Force Refresh" toggle state
  bool _indexSymbol =
      true; // True = fetch index data only, False = expand to constituents

  // Theme Management removed - moved to am_common_ui ThemeCubit

  // PriceService Integration
  PriceService? _priceService;
  final Set<String> _subscribedSymbols = {};
  final Set<String> _detailSymbols = {};
  static const String dashboardSurface = 'market.dashboard';
  static const String allIndicesSurface = 'market.all-indices';
  static const String equityInsiderSurface = 'market.equity-insider';
  static const String watchListSurface = 'market.watch-list';
  static const String paperSurface = 'market.paper';
  static const String chartSurface = 'market.chart';
  static const String futuresOptionsSurface = 'market.futures-options';
  static const String stockDetailSurface = 'market.stock-detail';
  static const String _priceScopeOwner = 'market-ui';
  final Map<String, Map<String, MarketStreamInstrument>> _surfaceSymbols = {};
  String _activeSurface = dashboardSurface;
  int _surfaceGeneration = 0;
  DateTime? _lastNotify;
  Timer? _pendingNotify;
  static const Duration _notifyThrottle = Duration(milliseconds: 300);
  StreamSubscription<MarketDataUpdate>? _priceUpdateSub;

  void setPriceService(PriceService service) {
    if (_priceService == service) {
      unawaited(_resubscribeActiveSymbols());
      return;
    }
    _priceUpdateSub?.cancel();
    _priceService = service;
    CommonLogger.info("PriceService delegated to MarketProvider",
        tag: "MarketProvider");

    unawaited(_publishActiveSurface());

    _priceUpdateSub = _priceService!.updateStream.listen((update) {
      if (update.quotes != null) {
        update.quotes!.forEach((symbol, quote) {
          final data = quote.toJson();
          data['symbol'] = symbol;
          _processSingleUpdate(symbol, data);
        });
      }
    });

    unawaited(_publishActiveSurface());
  }

  /// Max simultaneous live-streamed symbols before evicting lower-priority symbols.
  static const int kMaxLiveSymbolSubscriptions = 100;

  @visibleForTesting
  List<String> prioritizeSubscriptionBudgetForTest(
          Iterable<String> requested) =>
      _prioritizeSubscriptionBudget(requested);

  @visibleForTesting
  Set<String> get subscribedSymbolsForTest =>
      Set.unmodifiable(_subscribedSymbols);

  @visibleForTesting
  set currentIndexDataForTest(StockIndicesMarketData? data) =>
      _currentIndexData = data;

  @visibleForTesting
  set selectedIndexForTest(String? s) => _selectedIndex = s;

  List<String> _prioritizeSubscriptionBudget(Iterable<String> requested) {
    final prioritized = <String>[];
    final seen = <String>{};

    void addSymbol(String s) {
      final norm = s.trim();
      if (norm.isNotEmpty && seen.add(norm.toUpperCase())) {
        prioritized.add(norm);
      }
    }

    // 1. Current active index
    if (_selectedIndex != null &&
        _selectedIndex != 'All Indices' &&
        _selectedIndex != 'Dashboard' &&
        !isNavigationOnlySelection(_selectedIndex)) {
      addSymbol(_selectedIndex!);
    }

    // 2. Explicit detail symbols (e.g. active stock detail page)
    for (final s in _detailSymbols) {
      addSymbol(s);
    }

    // 3. Current active index constituents
    if (_currentIndexData != null) {
      for (final stock in _currentIndexData!.stocks) {
        addSymbol(stock.symbol);
      }
    }

    // 4. Newly requested symbols
    for (final s in requested) {
      addSymbol(s);
    }

    // 5. Existing overview symbols
    for (final e in _allIndicesData) {
      addSymbol(e.indexSymbol);
    }

    if (prioritized.length > kMaxLiveSymbolSubscriptions) {
      return prioritized.take(kMaxLiveSymbolSubscriptions).toList();
    }
    return prioritized;
  }

  Future<void> _resubscribeActiveSymbols() async {
    await _publishActiveSurface();
  }

  /// Activates one Market page without requiring inactive kept-alive widgets
  /// to dispose. The page's cached desired symbols remain available for return.
  Future<void> activateSurface(String surface) async {
    final normalized = surface.trim().isEmpty ? dashboardSurface : surface;
    _activeSurface = normalized;
    await _publishActiveSurface();
  }

  /// Replaces the desired symbols for one page. Only the active page is sent
  /// to PriceService; inactive pages merely update their cached intent.
  Future<void> setSurfaceSymbols(
    String surface,
    Iterable<String> symbols, {
    Iterable<String> indexSymbols = const <String>[],
  }) async {
    final indexSet = indexSymbols
        .map((symbol) => symbol.trim().toUpperCase())
        .where((symbol) => symbol.isNotEmpty)
        .toSet();
    final next = <String, MarketStreamInstrument>{};
    for (final symbol in symbols) {
      final normalized = symbol.trim().toUpperCase();
      if (normalized.isNotEmpty) {
        next[normalized] = MarketStreamInstrument(
          symbol: normalized,
          isIndexSymbol: indexSet.contains(normalized),
        );
      }
    }
    _surfaceSymbols[surface] = next;
    if (surface == _activeSurface) await _publishActiveSurface();
  }

  Future<void> setSurfaceInstruments(
    String surface,
    Iterable<MarketStreamInstrument> instruments,
  ) async {
    final next = <String, MarketStreamInstrument>{};
    for (final instrument in instruments) {
      final symbol = instrument.symbol.trim().toUpperCase();
      if (symbol.isNotEmpty) {
        next[symbol] = MarketStreamInstrument(
          symbol: symbol,
          isIndexSymbol: instrument.isIndexSymbol,
          isDerivative: instrument.isDerivative,
        );
      }
    }
    _surfaceSymbols[surface] = next;
    if (surface == _activeSurface) await _publishActiveSurface();
  }

  Future<void> _publishActiveSurface() async {
    final service = _priceService;
    if (service == null) return;
    final generation = ++_surfaceGeneration;
    final desired = _surfaceSymbols[_activeSurface] ??
        const <String, MarketStreamInstrument>{};
    final instruments = desired.values.toList();
    await service.replaceScope(_priceScopeOwner, instruments);
    if (generation != _surfaceGeneration) return;
    _subscribedSymbols
      ..clear()
      ..addAll(desired.keys);
  }

  Future<void> subscribeLiveSymbol(String symbol,
      {bool isIndexSymbol = false}) async {
    final normalized = symbol.trim();
    if (normalized.isEmpty) return;
    final current = Map<String, MarketStreamInstrument>.from(
      _surfaceSymbols[stockDetailSurface] ??
          const <String, MarketStreamInstrument>{},
    );
    final key = normalized.toUpperCase();
    current[key] = MarketStreamInstrument(
      symbol: key,
      isIndexSymbol: isIndexSymbol,
    );
    _surfaceSymbols[stockDetailSurface] = current;
    await activateSurface(stockDetailSurface);
  }

  Future<void> unsubscribeLiveSymbol(String symbol) async {
    final normalized = symbol.trim();
    if (normalized.isEmpty) return;
    final current = Map<String, MarketStreamInstrument>.from(
      _surfaceSymbols[stockDetailSurface] ??
          const <String, MarketStreamInstrument>{},
    )..remove(normalized.toUpperCase());
    _surfaceSymbols[stockDetailSurface] = current;
    await _publishActiveSurface();
  }

  // Legacy Store Support (if needed, or just defer to PriceService)
  // We keep _livePrices as a local cache only if PriceService is null (fallback)
  // But ideally we read from PriceService.

  // Stream is now from PriceService
  Stream<Map<String, dynamic>> get livePriceStream {
    if (_priceService != null) {
      return _priceService!.priceStream.map((quotes) {
        return quotes.map((key, value) => MapEntry(key, value.toJson()));
      });
    }
    return _livePriceController.stream;
  }

  // Internal Fallback State (initialized if PriceService unavailable)
  final Map<String, Map<String, dynamic>> _internalLivePrices = {};
  final StreamController<Map<String, dynamic>> _livePriceController =
      StreamController<Map<String, dynamic>>.broadcast();

  // Legacy Store Support
  Map<String, Map<String, dynamic>> get livePrices {
    return _internalLivePrices;
  }

  // Unified Price Getter
  DateTime? getQuoteTime(String symbol) => _priceService?.getQuoteTime(symbol);

  Map<String, dynamic>? getPrice(String symbol) {
    if (_priceService != null) {
      final quote = _priceService!.getQuote(symbol);
      if (quote != null) {
        return quote.toJson()..['symbol'] = symbol;
      }
    }
    return _internalLivePrices[symbol] ??
        _internalLivePrices[symbol.toUpperCase()];
  }

  // Restored Getters
  AvailableIndices? get availableIndices => _availableIndices;
  StockIndicesMarketData? get currentIndexData => _currentIndexData;

  /// Indian indices only (backward-compatible name used across the dashboard).
  List<StockIndicesMarketData> get allIndicesData =>
      _withSelectedTimeframe(_allIndicesData);
  List<StockIndicesMarketData> get globalIndicesData =>
      _withSelectedTimeframe(_globalIndicesData);
  IndicesRegion get indicesRegion => _indicesRegion;

  /// Indices shown in All Indices panel for the active region toggle.
  List<StockIndicesMarketData> get indicesForActiveRegion =>
      _indicesRegion == IndicesRegion.global
          ? _globalIndicesData
          : _allIndicesData;

  /// Union used by Compare Indices (mixed Indian + Global selection).
  List<StockIndicesMarketData> get indicesForCompare {
    final bySymbol = <String, StockIndicesMarketData>{};
    for (final i in _allIndicesData) {
      bySymbol[i.indexSymbol] = i;
    }
    for (final i in _globalIndicesData) {
      bySymbol[i.indexSymbol] = i;
    }
    return bySymbol.values.toList();
  }

  bool isGlobalSymbol(String symbol) {
    if (_globalIndicesData.any((e) => e.indexSymbol == symbol)) return true;
    return _availableIndices?.globalIndices.contains(symbol) ?? false;
  }

  void setIndicesRegion(IndicesRegion region) {
    if (_indicesRegion == region) return;
    _indicesRegion = region;
    notifyListeners();
    if (region == IndicesRegion.global && _globalIndicesData.isEmpty) {
      unawaited(loadGlobalIndicesData());
    }
  }

  // Cache for specific index constituents (used by Heatmap/Explorers)
  Map<String, List<StockData>> _indexConstituents = {};
  Map<String, List<StockData>> get indexConstituents => _indexConstituents;

  // Cache for Heatmap Data (Timeframe aware)
  Map<String, List<Map<String, dynamic>>> _heatmapData = {};
  Map<String, List<Map<String, dynamic>>> get heatmapData => _heatmapData;

  // Historical Performance Data (10Y view)
  HistoricalPerformanceResponse? _historicalPerformance;
  HistoricalPerformanceResponse? get historicalPerformance =>
      _historicalPerformance;

  // Seasonality Data
  SeasonalityResponse? _seasonality;
  SeasonalityResponse? get seasonality => _seasonality;

  String? get selectedIndex => _selectedIndex;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get forceRefresh => _forceRefresh;
  bool get indexSymbol => _indexSymbol;

  // New Heatmap Values (Symbol -> Change%)
  Map<String, double>? _heatmapValues;
  Map<String, double>? get heatmapValues => _heatmapValues;

  // Indices timeframe selection (1D uses live day change; others use historical base prices)
  String _selectedIndicesTimeframe = '1D';
  Map<String, double> _timeframeBasePrices = {};
  bool _isLoadingBasePrices = false;
  int _indicesRequestGeneration = 0;

  /// Close-price series for pinned index sparklines (from [ensureIndexSparklines]).
  Map<String, List<double>> _indexSparklines = {};

  /// Shared raw timestamped history used by both the comparison chart and
  /// index-card sparklines. Keys are normalized symbol + requested range.
  final Map<String, List<Map<String, dynamic>>> _historicalHistoryCache = {};
  final Map<String, DateTime> _historicalHistoryFetchedAt = {};
  final Map<String, Future<Map<String, List<Map<String, dynamic>>>>>
      _historicalSymbolInFlight = {};

  /// Test-only clock so history expiry can be exercised without sleeping.
  @visibleForTesting
  DateTime Function() debugClock = DateTime.now;

  /// How long cached history counts as current. Intraday points go stale in
  /// about a minute; longer ranges only gain a point per session.
  static Duration historyCacheTtl(String range) =>
      range.trim().toUpperCase() == '1D'
          ? const Duration(minutes: 1)
          : const Duration(minutes: 5);

  /// Cached points for [symbol] and [range], or null when missing or expired.
  List<Map<String, dynamic>>? _freshHistory(String symbol, String range) {
    final key = _historyKey(symbol, range);
    final cached = _historicalHistoryCache[key];
    if (cached == null || cached.isEmpty) return null;
    final fetchedAt = _historicalHistoryFetchedAt[key];
    if (fetchedAt == null ||
        debugClock().difference(fetchedAt) >= historyCacheTtl(range)) {
      return null;
    }
    return cached;
  }

  bool _isLoadingSparklines = false;
  String? _sparklineRange;
  List<String>? _pendingSparklineSymbols;
  String? _pendingSparklineRange;

  /// Bumped on TF change so in-flight sparkline fetches discard stale results.
  int _sparklineGeneration = 0;

  String get selectedIndicesTimeframe => _selectedIndicesTimeframe;
  Map<String, double> get timeframeBasePrices => _timeframeBasePrices;
  bool get isLoadingBasePrices => _isLoadingBasePrices;
  Map<String, List<double>> get indexSparklines => _indexSparklines;
  bool get isLoadingSparklines => _isLoadingSparklines;

  String _historyKey(String symbol, String range) =>
      '${symbol.trim().toUpperCase()}|${range.trim().toUpperCase()}';

  List<StockIndicesMarketData> _withSelectedTimeframe(
    List<StockIndicesMarketData> source,
  ) {
    if (_selectedIndicesTimeframe == '1D') return source;
    return source
        .map(
          (data) => applyTimeframeMovement(
            data,
            timeframe: _selectedIndicesTimeframe,
            basePrices: _timeframeBasePrices,
          ),
        )
        .toList(growable: false);
  }

  /// Keeps the raw streaming quote untouched and derives range movement from
  /// one cached baseline. This prevents 1D WebSocket fields from being shown
  /// as 1W/1M movement while still allowing every LTP tick to update the UI.
  static StockIndicesMarketData applyTimeframeMovement(
    StockIndicesMarketData data, {
    required String timeframe,
    required Map<String, double> basePrices,
  }) {
    if (timeframe == '1D') return data;
    final baseline = basePrices[data.indexSymbol.trim().toUpperCase()];
    if (baseline == null || !baseline.isFinite || baseline <= 0) {
      return data.copyWith(change: 0, pChange: 0, hasChangeData: false);
    }
    final change = data.lastPrice - baseline;
    final percentage = (change / baseline) * 100;
    return data.copyWith(
      change: change,
      pChange: percentage,
      hasChangeData: change.isFinite && percentage.isFinite,
    );
  }

  /// Loads raw historical points on demand and shares them across dashboard
  /// consumers. A request only fetches symbols that are not already cached;
  /// identical concurrent batches share one future.
  Future<Map<String, List<Map<String, dynamic>>>> loadSharedHistoricalData(
    Iterable<String> symbols,
    String range,
  ) async {
    final unique = symbols
        .map((symbol) => symbol.trim())
        .where((symbol) => symbol.isNotEmpty)
        .toSet()
        .toList();
    if (unique.isEmpty) return {};

    final result = <String, List<Map<String, dynamic>>>{};
    final toFetch = <String>[];
    final waits = <Future<Map<String, List<Map<String, dynamic>>>>>[];
    for (final symbol in unique) {
      final cached = _freshHistory(symbol, range);
      if (cached != null) {
        result[symbol] = cached;
      } else {
        final inFlight = _historicalSymbolInFlight[_historyKey(symbol, range)];
        if (inFlight != null) {
          waits.add(inFlight);
        } else {
          toFetch.add(symbol);
        }
      }
    }

    if (toFetch.isNotEmpty) {
      final fetcher = debugHistoryBatchFetcher ?? _apiService.fetchHistoryBatch;
      late final Future<Map<String, List<Map<String, dynamic>>>> request;
      request = fetcher(toFetch, range).then((fetched) {
        for (final entry in fetched.entries) {
          final points = List<Map<String, dynamic>>.from(entry.value);
          if (points.isNotEmpty) {
            final key = _historyKey(entry.key, range);
            _historicalHistoryCache[key] = points;
            _historicalHistoryFetchedAt[key] = debugClock();
          }
        }
        return fetched;
      });
      for (final symbol in toFetch) {
        _historicalSymbolInFlight[_historyKey(symbol, range)] = request;
      }
      void clearInFlight() {
        for (final symbol in toFetch) {
          final key = _historyKey(symbol, range);
          if (identical(_historicalSymbolInFlight[key], request)) {
            _historicalSymbolInFlight.remove(key);
          }
        }
      }

      request.then<void>(
        (_) => clearInFlight(),
        onError: (Object _, StackTrace __) => clearInFlight(),
      );
      waits.add(request);
    }

    if (waits.isNotEmpty) {
      try {
        await Future.wait(waits);
      } catch (e) {
        CommonLogger.warning(
          'Shared historical request failed: $e',
          tag: 'MarketProvider.loadSharedHistoricalData',
        );
        return result;
      }
      for (final symbol in unique) {
        final cached = _historicalHistoryCache[_historyKey(symbol, range)];
        if (cached != null && cached.isNotEmpty) {
          result[symbol] = cached;
        }
      }
    }

    return result;
  }

  Future<void> setIndicesTimeframe(String timeframe) async {
    if (_selectedIndicesTimeframe == timeframe) return;

    _selectedIndicesTimeframe = timeframe;
    // Baselines belong to exactly one active range. Clearing them before the
    // range changes prevents a valid 1W close from being reused for 1M.
    _timeframeBasePrices.clear();
    // Sparklines must match card TF — clear cache + pending so stale in-flight
    // writes cannot poison the next range.
    _indexSparklines.clear();
    _sparklineRange = null;
    _pendingSparklineSymbols = null;
    _pendingSparklineRange = null;
    _sparklineGeneration++;
    final requestGeneration = ++_indicesRequestGeneration;
    notifyListeners();

    if (timeframe == '1D') {
      _isLoadingBasePrices = false;
      notifyListeners();
      return;
    }

    _isLoadingBasePrices = true;
    notifyListeners();

    try {
      if (_allIndicesData.isEmpty) {
        await loadAllIndicesData(requestGeneration: requestGeneration);
      }
      if (requestGeneration != _indicesRequestGeneration ||
          timeframe != _selectedIndicesTimeframe) {
        return;
      }

      final symbols = <String>{
        ..._allIndicesData.map((item) => item.indexSymbol),
        ..._globalIndicesData.map((item) => item.indexSymbol),
      };
      final history = await loadSharedHistoricalData(symbols, timeframe);
      if (requestGeneration != _indicesRequestGeneration ||
          timeframe != _selectedIndicesTimeframe) {
        return;
      }

      final baselines = <String, double>{};
      for (final entry in history.entries) {
        final closes = extractSparklineCloses(entry.value);
        if (closes.isNotEmpty && closes.first.isFinite && closes.first > 0) {
          baselines[entry.key.trim().toUpperCase()] = closes.first;
        }
      }
      _timeframeBasePrices = baselines;
    } catch (e) {
      CommonLogger.error(
        "Error fetching timeframe data for $timeframe",
        tag: "MarketProvider.setIndicesTimeframe",
        error: e,
      );
    } finally {
      if (requestGeneration == _indicesRequestGeneration) {
        _isLoadingBasePrices = false;
        notifyListeners();
      }
    }
  }

  /// [SIP Optimization] Allows the preloading scheduler and on-demand fetches to register
  /// historical reference prices directly into the provider cache, synchronizing states.
  void updateTimeframeBasePrices(
      String timeframe, Map<String, double> basePrices) {
    if (timeframe == '1D' || timeframe != _selectedIndicesTimeframe) return;
    _timeframeBasePrices.addAll({
      for (final entry in basePrices.entries)
        entry.key.trim().toUpperCase(): entry.value,
    });
    notifyListeners();
  }

  /// Loads mini close-price series for index sparkline cards.
  /// Skips symbols already cached for [range]. Safe to call repeatedly.
  /// Concurrent calls while a fetch is in flight are queued and drained after.
  /// In-flight results are discarded when [setIndicesTimeframe] bumps generation.
  Future<void> ensureIndexSparklines(
    List<String> symbols, {
    String range = '1W',
  }) async {
    final unique = symbols
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList();
    if (unique.isEmpty) return;

    if (_isLoadingSparklines) {
      final pending = <String>{
        ...?_pendingSparklineSymbols,
        ...unique,
      }.toList();
      _pendingSparklineSymbols = pending;
      _pendingSparklineRange = range;
      return;
    }

    // Cache is valid only for the active range (null after TF clear).
    if (_sparklineRange != range) {
      _indexSparklines.clear();
      _sparklineRange = range;
    }

    _populateSparklinesFromHistory(unique, range);
    final missing = unique.where((s) {
      final direct = _indexSparklines[s];
      final upper = _indexSparklines[s.toUpperCase()];
      return (direct?.length ?? 0) < 2 && (upper?.length ?? 0) < 2;
    }).toList();
    if (missing.isEmpty) return;

    final fetchGeneration = _sparklineGeneration;
    _isLoadingSparklines = true;
    notifyListeners();

    try {
      final history = await loadSharedHistoricalData(missing, range);
      // TF may have changed while we awaited — never write a stale series.
      if (fetchGeneration != _sparklineGeneration || _sparklineRange != range) {
        return;
      }
      for (final requested in missing) {
        List<Map<String, dynamic>>? points = history[requested];
        if (points == null) {
          for (final entry in history.entries) {
            if (entry.key.toUpperCase() == requested.toUpperCase()) {
              points = entry.value;
              break;
            }
          }
        }
        if (points == null) continue;
        _storeSparkline(requested, points);
      }
    } catch (e) {
      CommonLogger.error(
        'Error fetching index sparklines',
        tag: 'MarketProvider.ensureIndexSparklines',
        error: e,
      );
    } finally {
      _isLoadingSparklines = false;
      notifyListeners();
      final pending = _pendingSparklineSymbols;
      final pendingRange = _pendingSparklineRange ?? range;
      _pendingSparklineSymbols = null;
      _pendingSparklineRange = null;
      if (pending != null && pending.isNotEmpty) {
        await ensureIndexSparklines(pending, range: pendingRange);
      }
    }
  }

  void _populateSparklinesFromHistory(List<String> symbols, String range) {
    for (final symbol in symbols) {
      final points = _historicalHistoryCache[_historyKey(symbol, range)];
      if (points != null) _storeSparkline(symbol, points);
    }
  }

  void _storeSparkline(String symbol, List<Map<String, dynamic>> points) {
    final closes = extractSparklineCloses(points);
    if (closes.length >= 2) {
      _indexSparklines[symbol] = closes;
      _indexSparklines[symbol.toUpperCase()] = closes;
    }
  }

  /// Maps history data-points to a sparkline close series (testable helper).
  /// Points are sorted ascending by timestamp so first→last slope is correct.
  static List<double> extractSparklineCloses(
      List<Map<String, dynamic>> points) {
    final sorted = List<Map<String, dynamic>>.from(points)
      ..sort((a, b) {
        final ta = _sparklinePointMillis(a);
        final tb = _sparklinePointMillis(b);
        return ta.compareTo(tb);
      });
    final closes = <double>[];
    for (final point in sorted) {
      final raw = point['close'] ??
          point['price'] ??
          point['lastPrice'] ??
          point['value'];
      if (raw is num && raw > 0) {
        closes.add(raw.toDouble());
      }
    }
    return closes;
  }

  static int _sparklinePointMillis(Map<String, dynamic> point) {
    final raw = point['timestamp'] ??
        point['time'] ??
        point['date'] ??
        point['datetime'] ??
        point['ts'];
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) {
      final asInt = int.tryParse(raw);
      if (asInt != null) return asInt;
      return DateTime.tryParse(raw)?.millisecondsSinceEpoch ?? 0;
    }
    return 0;
  }

  void toggleForceRefresh(bool value) {
    _forceRefresh = value;
    notifyListeners();
  }

  void toggleIndexSymbol(bool value) {
    if (_indexSymbol == value) return;
    _indexSymbol = value;
    notifyListeners();
    // Auto-reload data when toggle changes (subscriptions stay — add-only)
    if (_selectedIndex == "All Indices") {
      loadAllIndicesData();
    }
  }

  void updateLivePriceBatch(Map<String, dynamic> quotes) {
    // No-op if using PriceService as it handles its own updates
    if (_priceService != null) return;

    // Fallback for legacy
    if (quotes.isEmpty) return;

    // 1. Summary Log (Once per batch)
    final count = quotes.length;
    final firstKey = quotes.keys.first;
    final firstVal = quotes[firstKey] as Map;

    String logMsg =
        "Received update for optimized batch: $count symbols. Sample: $firstKey -> Price: ${firstVal['lastPrice']}";
    if (count > 1) {
      logMsg += " and ${count - 1} others.";
    }
    CommonLogger.info(logMsg, tag: "MarketUI");

    // 2. Process all
    quotes.forEach((symbol, data) {
      if (data is Map<String, dynamic>) {
        _processSingleUpdate(symbol, data);
      }
    });
  }

  void updateLivePrice(Map<String, dynamic> data) {
    if (_priceService != null) return;
    if (data.containsKey('symbol')) {
      _processSingleUpdate(data['symbol'], data);
    }
  }

  void _processSingleUpdate(String rawSymbol, Map<String, dynamic> data) {
    // 1. Store with raw key
    _internalLivePrices[rawSymbol] = data;
    _internalLivePrices[rawSymbol.toUpperCase()] = data;

    // 2. Store with base key
    if (rawSymbol.contains(':')) {
      final baseSymbol = rawSymbol.split(':').last.toUpperCase();
      _internalLivePrices[baseSymbol] = data;
    }
    if (rawSymbol.contains('|')) {
      final baseSymbol = rawSymbol.split('|').last.toUpperCase();
      _internalLivePrices[baseSymbol] = data;
    }

    // 3. Update index collections and selected-index state.
    final updateSymbolBase = rawSymbol.contains('|')
        ? rawSymbol.split('|').last
        : rawSymbol.contains(':')
            ? rawSymbol.split(':').last
            : rawSymbol;
    final newLtp = _toDouble(data['lastPrice']);
    final newPChange = _toDouble(data['changePercent'] ?? data['pChange']);
    final newChange = _toDouble(data['change'] ?? data['netChange']);
    final previousClose = _toDouble(data['previousClose']);
    final hasValidChangeData = (previousClose != null && previousClose > 0) ||
        (newPChange != null && newPChange != 0) ||
        (newChange != null && newChange != 0);
    var changed = false;

    changed |= _updateIndexList(_allIndicesData, updateSymbolBase, newLtp,
        newPChange, newChange, hasValidChangeData);
    changed |= _updateIndexList(_globalIndicesData, updateSymbolBase, newLtp,
        newPChange, newChange, hasValidChangeData);

    if (_currentIndexData != null &&
        _currentIndexData!.indexSymbol.toUpperCase() ==
            updateSymbolBase.toUpperCase()) {
      _currentIndexData = _currentIndexData!.copyWith(
        lastPrice: newLtp ?? _currentIndexData!.lastPrice,
        pChange: newPChange ?? _currentIndexData!.pChange,
        change: newChange ?? _currentIndexData!.change,
        hasChangeData:
            hasValidChangeData ? true : _currentIndexData!.hasChangeData,
      );
      changed = true;
    }

    if (_currentIndexData != null) {
      final updatedStocks = _currentIndexData!.stocks.map((stock) {
        final matches =
            stock.symbol.toUpperCase() == updateSymbolBase.toUpperCase() ||
                stock.symbol.toUpperCase() == rawSymbol.toUpperCase();
        if (!matches) return stock;
        changed = true;
        return stock.copyWith(
          lastPrice: newLtp ?? stock.lastPrice,
          pChange: newPChange ?? stock.pChange,
          change: newChange ?? stock.change,
        );
      }).toList();
      _currentIndexData = _currentIndexData!.copyWith(stocks: updatedStocks);
    }

    if (changed) _notifyThrottled();

    // Emit event
    _livePriceController.add(data);
  }

  bool _updateIndexList(
    List<StockIndicesMarketData> items,
    String symbol,
    double? ltp,
    double? pChange,
    double? change,
    bool hasValidChangeData,
  ) {
    var changed = false;
    for (var i = 0; i < items.length; i++) {
      if (items[i].indexSymbol.toUpperCase() != symbol.toUpperCase()) continue;
      final current = items[i];
      items[i] = current.copyWith(
        lastPrice: ltp ?? current.lastPrice,
        pChange: pChange ?? current.pChange,
        change: change ?? current.change,
        hasChangeData: hasValidChangeData ? true : current.hasChangeData,
      );
      changed = true;
    }
    return changed;
  }

  static double? _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return value == null ? null : double.tryParse(value.toString());
  }

  void _notifyThrottled() {
    final now = DateTime.now();
    if (_lastNotify != null && now.difference(_lastNotify!) < _notifyThrottle) {
      _pendingNotify ??=
          Timer(_notifyThrottle - now.difference(_lastNotify!), () {
        _pendingNotify = null;
        _lastNotify = DateTime.now();
        notifyListeners();
      });
      return;
    }
    _lastNotify = now;
    notifyListeners();
  }

  void _syncWithPriceService() {
    if (_priceService == null) {
      CommonLogger.warning("Skipping sync - PriceService is null",
          tag: "MarketProvider._syncWithPriceService");
      return;
    }

    if (_allIndicesData.isEmpty) {
      CommonLogger.warning("Skipping sync - No indices loaded",
          tag: "MarketProvider._syncWithPriceService");
      return;
    }

    final symbols = _allIndicesData.map((e) => e.indexSymbol).toList();
    final quotes = _priceService!.getQuotes(symbols);

    CommonLogger.info(
        "Attempting to sync prices for ${symbols.length} symbols. Found ${quotes.length} in PriceService cache.",
        tag: "MarketProvider._syncWithPriceService");

    if (quotes.isNotEmpty) {
      quotes.forEach((symbol, quote) {
        final data = quote.toJson();
        data['symbol'] = symbol;
        _processSingleUpdate(symbol, data);
      });
    }
  }

  @override
  void dispose() {
    _pendingNotify?.cancel();
    _priceUpdateSub?.cancel();
    final service = _priceService;
    if (service != null) {
      unawaited(service.releaseScope(_priceScopeOwner));
    }
    _livePriceController.close();
    super.dispose();
  }

  Future<void> loadIndices() {
    final inFlight = _indicesLoadInFlight;
    if (inFlight != null) return inFlight;

    late final Future<void> request;
    request = _loadIndices().whenComplete(() {
      if (identical(_indicesLoadInFlight, request)) {
        _indicesLoadInFlight = null;
      }
    });
    _indicesLoadInFlight = request;
    return request;
  }

  Future<void> _loadIndices() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final results = await Future.wait([
        _apiService.fetchAvailableIndices(),
        _apiService.fetchAvailableGlobalIndices().catchError((e) {
          CommonLogger.warning(
            "Global available indices unavailable: $e",
            tag: "MarketProvider.loadIndices",
          );
          return <String>[];
        }),
      ]);
      final indian = results[0] as AvailableIndices;
      final global = results[1] as List<String>;
      _availableIndices = indian.copyWith(globalIndices: global);
      CommonLogger.info(
        "Fetched available indices: ${indian.broad.length} broad, ${indian.sectoral.length} sectoral, ${global.length} global",
        tag: "MarketProvider.loadIndices",
      );
      if (_availableIndices?.broad.isNotEmpty ?? false) {
        // Auto-select "All Indices" by default to show overview
        selectIndex("All Indices");
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> selectIndex(String indexSymbol) async {
    final previous = _selectedIndex;
    if (previous == indexSymbol) {
      if (indexSymbol == "All Indices" &&
          _allIndicesData.isNotEmpty &&
          !_forceRefresh) {
        return;
      }
      if (indexSymbol == "Dashboard" &&
          _allIndicesData.isNotEmpty &&
          !_forceRefresh) {
        return;
      }
      if (!["All Indices", "Dashboard", "Streamer"].contains(indexSymbol) &&
          _currentIndexData != null &&
          previous == indexSymbol &&
          !_forceRefresh) {
        return;
      }
    }

    CommonLogger.info("Selecting: $indexSymbol",
        tag: "MarketProvider.selectIndex");

    _selectedIndex = indexSymbol;
    if (previous != indexSymbol) {
      if (indexSymbol == "All Indices" ||
          indexSymbol == "Dashboard" ||
          isNavigationOnlySelection(indexSymbol)) {
        _currentIndexData = null;
      }
      unawaited(_resubscribeActiveSymbols());
    }
    if (_selectedIndex == "All Indices") {
      await loadAllIndicesData();
    } else if (_selectedIndex == "Dashboard") {
      // Dashboard needs all indices data just like "All Indices"
      CommonLogger.debug("Loading Dashboard data",
          tag: "MarketProvider.selectIndex");
      await loadAllIndicesData();
    } else if (isNavigationOnlySelection(_selectedIndex)) {
      CommonLogger.debug(
          "Selected view: $_selectedIndex (no data fetch required)",
          tag: "MarketProvider.selectIndex");
      // Do nothing, just update selection
      notifyListeners();
    } else {
      await refreshIndexData();
    }
  }

  Future<void> refreshIndexData() async {
    if (_selectedIndex == null ||
        _selectedIndex == "All Indices" ||
        _selectedIndex == "Streamer" ||
        isNavigationOnlySelection(_selectedIndex)) {
      CommonLogger.debug("Skip refresh for $_selectedIndex",
          tag: "MarketProvider.refreshIndexData");
      return;
    }

    CommonLogger.info("Refreshing data for $_selectedIndex",
        tag: "MarketProvider.refreshIndexData");
    _isLoading = true;
    _error = null;
    _currentIndexData = null;
    unawaited(_resubscribeActiveSymbols());
    notifyListeners();

    try {
      _currentIndexData = await _apiService.fetchIndexData(_selectedIndex!,
          forceRefresh: _forceRefresh);
      CommonLogger.debug(
          "Data refreshed for $_selectedIndex. Constituents: ${_currentIndexData?.stocks.length ?? 0}",
          tag: "MarketProvider.refreshIndexData");
      if (_selectedIndex != null) {
        _syncWithPriceService();
      }
    } catch (e) {
      CommonLogger.error("Error refreshing $_selectedIndex",
          tag: "MarketProvider.refreshIndexData", error: e);

      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadAllIndicesData({int? requestGeneration}) async {
    final currentGeneration = requestGeneration ?? ++_indicesRequestGeneration;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      // STEP 1: Fetch available indices first if not already loaded
      if (_availableIndices == null) {
        // MarketPage owns initial metadata loading. If another current surface
        // reaches here first, join that request rather than making raw calls.
        await loadIndices();
      } else if (_availableIndices!.globalIndices.isEmpty) {
        final global = await _apiService
            .fetchAvailableGlobalIndices()
            .catchError((_) => <String>[]);
        _availableIndices = _availableIndices!.copyWith(globalIndices: global);
      }

      // STEP 2: Indian symbols only for _allIndicesData (NSE movers / pinned stay Indian-first)
      List<String> indianSymbols = _availableIndices?.indianSymbols ?? [];

      if (indianSymbols.isEmpty) {
        _error = "No indices available";
        CommonLogger.warning("No indices available",
            tag: "MarketProvider.loadAllIndicesData");

        return;
      }

      CommonLogger.info("Loading ${indianSymbols.length} Indian indices",
          tag: "MarketProvider.loadAllIndicesData");

      // Summary cards only need current values and day change. Neither the
      // dashboard nor the All Indices overview needs constituents at startup;
      // those are fetched by refreshIndexData/fetchIndexConstituents when the
      // user opens a specific index detail view.
      final loadedIndices = await _apiService.fetchLiveLtpIndices(
        indianSymbols,
        forceRefresh: _forceRefresh,
      );
      if (currentGeneration != _indicesRequestGeneration) return;
      _allIndicesData = loadedIndices;

      CommonLogger.info(
          "Successfully loaded ${_allIndicesData.length} Indian indices with timeframe $_selectedIndicesTimeframe",
          tag: "MarketProvider.loadAllIndicesData");

      _syncWithPriceService();
    } catch (e) {
      CommonLogger.error("Error loading all indices",
          tag: "MarketProvider.loadAllIndicesData", error: e);
      if (currentGeneration == _indicesRequestGeneration) {
        _error = e.toString();
      }
    } finally {
      if (currentGeneration == _indicesRequestGeneration) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadGlobalIndicesData() {
    final inFlight = _globalIndicesLoadInFlight;
    if (inFlight != null) return inFlight;

    late final Future<void> request;
    request = _loadGlobalIndicesData().whenComplete(() {
      if (identical(_globalIndicesLoadInFlight, request)) {
        _globalIndicesLoadInFlight = null;
      }
    });
    _globalIndicesLoadInFlight = request;
    return request;
  }

  Future<void> _loadGlobalIndicesData() async {
    try {
      if (_availableIndices == null ||
          _availableIndices!.globalIndices.isEmpty) {
        final global = await _apiService.fetchAvailableGlobalIndices();
        _availableIndices = (_availableIndices ?? AvailableIndices())
            .copyWith(globalIndices: global);
      }
      final symbols = _availableIndices?.globalIndices ?? [];
      if (symbols.isEmpty) {
        _globalIndicesData = [];
        notifyListeners();
        return;
      }
      CommonLogger.info(
        "Loading ${symbols.length} global indices",
        tag: "MarketProvider.loadGlobalIndicesData",
      );
      _globalIndicesData = await _apiService.fetchIndicesBatch(
        symbols,
        forceRefresh: _forceRefresh,
      );
      CommonLogger.info(
        "Successfully loaded ${_globalIndicesData.length} global indices",
        tag: "MarketProvider.loadGlobalIndicesData",
      );
      // Global indexes remain REST-backed until the product explicitly
      // enables live global-index streaming. Do not add them to the socket
      // subscription set from this loader.
      notifyListeners();
    } catch (e) {
      CommonLogger.error(
        "Error loading global indices",
        tag: "MarketProvider.loadGlobalIndicesData",
        error: e,
      );
      // Keep Indian flow healthy even if global fails.
    }
  }

  Future<void> refreshCookies() async {
    bool success = await _apiService.refreshCookies();
    if (success) {
      // Re-fetch current view data
      if (_selectedIndex == "All Indices") {
        await loadAllIndicesData();
      } else if (_selectedIndex != null) {
        await refreshIndexData();
      }
    } else {
      _error = "Failed to refresh cookies";
      notifyListeners();
    }
  }

  Future<void> fetchIndexConstituents(String indexSymbol) async {
    CommonLogger.info("Fetching constituents for: $indexSymbol",
        tag: "MarketProvider.fetchIndexConstituents");
    try {
      final data = await _apiService.fetchIndexData(indexSymbol,
          forceRefresh: _forceRefresh);
      if (data != null) {
        _indexConstituents[indexSymbol] = data.stocks;
        notifyListeners();
      }
    } catch (e) {
      CommonLogger.error("Error fetching constituents for $indexSymbol",
          tag: "MarketProvider.fetchIndexConstituents", error: e);
      // Don't set global error to avoid disrupting other views
    }
  }

  Future<void> fetchHeatmapData(String indexSymbol, String timeFrame) async {
    final key = "$indexSymbol:$timeFrame";
    CommonLogger.info("Fetching heatmap data to key: $key",
        tag: "MarketProvider.fetchHeatmapData");

    try {
      // Use new dedicated endpoint for full index performance
      final result = await _apiService.fetchIndexPerformance(
        indexSymbol: indexSymbol,
        timeFrame: timeFrame,
      );

      _heatmapData[key] = result;
      notifyListeners();
    } catch (e) {
      CommonLogger.error("Error fetching heatmap data",
          tag: "MarketProvider.fetchHeatmapData", error: e);
    }
  }

  Future<void> loadHistoricalPerformance(String symbol) async {
    CommonLogger.info("Loading historical performance for $symbol",
        tag: "MarketProvider.loadHistoricalPerformance");
    _isLoading = true;
    // Don't clear previous data immediately to avoid flicker, or maybe clear if symbol changed
    // For now, let's keep it simple
    notifyListeners();

    try {
      // Hardcoded 10 years as per requirement
      _historicalPerformance =
          await _apiService.fetchHistoricalPerformance(symbol, years: 10);
    } catch (e) {
      CommonLogger.error("Error loading historical performance",
          tag: "MarketProvider.loadHistoricalPerformance", error: e);
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  int _heatmapLoadId = 0;
  final Map<String, Future<List<MapEntry<String, double>>>>
      _dashboardHeatmapLoadsInFlight = {};
  final Map<String, Future<Map<String, double>>> _heatmapLoadsInFlight = {};

  String _heatmapRequestKey(String symbol, String timeframe) =>
      '${symbol.trim().toUpperCase()}|${timeframe.trim().toUpperCase()}';

  /// Dashboard heatmap: use the dedicated analysis endpoint. Constituents are
  /// loaded separately only when the user opens an index detail view.
  Future<List<MapEntry<String, double>>> loadDashboardIndexHeatmap(
    String symbol,
    String timeframe,
  ) {
    final key = _heatmapRequestKey(symbol, timeframe);
    final inFlight = _dashboardHeatmapLoadsInFlight[key];
    if (inFlight != null) return inFlight;

    late final Future<List<MapEntry<String, double>>> request;
    request = _loadDashboardIndexHeatmap(symbol, timeframe).whenComplete(() {
      if (identical(_dashboardHeatmapLoadsInFlight[key], request)) {
        _dashboardHeatmapLoadsInFlight.remove(key);
      }
    });
    _dashboardHeatmapLoadsInFlight[key] = request;
    return request;
  }

  Future<List<MapEntry<String, double>>> _loadDashboardIndexHeatmap(
    String symbol,
    String timeframe,
  ) async {
    final trimmed = symbol.trim();
    final heatmapMap = await loadHeatmap(trimmed, timeframe);
    return mergeDashboardHeatmapEntries(
      heatmap: heatmapMap,
      stocks: const [],
    );
  }

  /// Loads heatmap for [symbol]. Always returns the fetched map for the caller
  /// (dashboard must not rely on shared [heatmapValues], which Analysis can race).
  Future<Map<String, double>> loadHeatmap(String symbol, String timeframe) {
    final key = _heatmapRequestKey(symbol, timeframe);
    final inFlight = _heatmapLoadsInFlight[key];
    if (inFlight != null) return inFlight;

    late final Future<Map<String, double>> request;
    request = _loadHeatmap(symbol, timeframe).whenComplete(() {
      if (identical(_heatmapLoadsInFlight[key], request)) {
        _heatmapLoadsInFlight.remove(key);
      }
    });
    _heatmapLoadsInFlight[key] = request;
    return request;
  }

  Future<Map<String, double>> _loadHeatmap(
      String symbol, String timeframe) async {
    final loadId = ++_heatmapLoadId;
    CommonLogger.info("Loading heatmap for $symbol ($timeframe)",
        tag: "MarketProvider.loadHeatmap");
    try {
      var values = await _apiService.fetchHeatmap(symbol, timeframe: timeframe);
      // Stale/bad INDICES 1D Redis cache often returns almost all 0.0 — recompute once.
      if (_isDegenerateIndicesHeatmap(symbol, timeframe, values)) {
        CommonLogger.warning(
          "Degenerate INDICES heatmap cache detected; retrying with forceRefresh",
          tag: "MarketProvider.loadHeatmap",
        );
        values = await _apiService.fetchHeatmap(
          symbol,
          timeframe: timeframe,
          forceRefresh: true,
        );
      }
      // Only publish to shared state if this is still the latest request.
      if (loadId == _heatmapLoadId) {
        _heatmapValues = values;
        notifyListeners();
      }
      return values;
    } catch (e) {
      CommonLogger.error("Error loading heatmap",
          tag: "MarketProvider.loadHeatmap", error: e);
      if (loadId == _heatmapLoadId) {
        _heatmapValues = {};
        notifyListeners();
      }
      return {};
    }
  }

  bool _isDegenerateIndicesHeatmap(
    String symbol,
    String timeframe,
    Map<String, double> values,
  ) {
    if (symbol.toUpperCase() != 'INDICES') return false;
    if (timeframe.toUpperCase() != '1D') return false;
    if (values.length < 5) return false;
    final zeros = values.values.where((v) => v.abs() < 1e-9).length;
    return zeros * 10 >= values.length * 7;
  }

  Future<void> loadSeasonality(String symbol) async {
    CommonLogger.info("Loading seasonality for $symbol",
        tag: "MarketProvider.loadSeasonality");
    try {
      _seasonality = await _apiService.fetchSeasonality(symbol);
      notifyListeners();
    } catch (e) {
      CommonLogger.error("Error loading seasonality",
          tag: "MarketProvider.loadSeasonality", error: e);
    }
  }
}

/// Merge analysis heatmap % with index constituents.
/// When constituents are many (e.g. NIFTY 500), they drive the tile list.
List<MapEntry<String, double>> mergeDashboardHeatmapEntries({
  required Map<String, double> heatmap,
  required List<StockData> stocks,
}) {
  if (stocks.length >= 20) {
    final entries = <MapEntry<String, double>>[];
    for (final stock in stocks) {
      final symbol = stock.symbol.trim();
      if (symbol.isEmpty) continue;
      final fromHeat = heatmap[symbol];
      final pct = (fromHeat != null && fromHeat.abs() > 1e-9)
          ? fromHeat
          : stock.pChange;
      entries.add(MapEntry(symbol, pct));
    }
    entries.sort((a, b) => b.value.compareTo(a.value));
    return entries;
  }

  if (heatmap.isNotEmpty) {
    final entries = heatmap.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries;
  }

  final entries = <MapEntry<String, double>>[];
  for (final stock in stocks) {
    final symbol = stock.symbol.trim();
    if (symbol.isEmpty) continue;
    entries.add(MapEntry(symbol, stock.pChange));
  }
  entries.sort((a, b) => b.value.compareTo(a.value));
  return entries;
}

/// Paging window for dashboard heatmap grids (unit-tested).
({int pageCount, int start, int end}) dashboardHeatmapPageWindow({
  required int total,
  required int page,
  required int pageSize,
}) {
  if (total <= 0 || pageSize <= 0) {
    return (pageCount: 1, start: 0, end: 0);
  }
  final pageCount = (total + pageSize - 1) ~/ pageSize;
  final safePage = page.clamp(0, pageCount - 1);
  final start = safePage * pageSize;
  final end = (start + pageSize).clamp(0, total);
  return (pageCount: pageCount, start: start, end: end);
}

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'dart:async';
import 'package:provider/provider.dart' hide Consumer;
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Provider;
import 'package:go_router/go_router.dart';
import 'package:am_common/am_common.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:am_market_common/providers/market_provider.dart';
import 'package:am_market_common/models/indices_region.dart';
import 'package:am_market_common/models/market_data.dart';
import 'package:am_market_common/models/top_mover_stock.dart';
// REMOVED: import 'package:am_market_ui/shared/widgets/index_card.dart';
import 'package:am_market_ui/features/market/widgets/market_header.dart';
import 'package:am_market_ui/features/market/widgets/market_colors.dart';
import 'package:am_market_ui/features/market/widgets/market_region_toggle.dart';
import 'package:am_market_ui/features/market/widgets/pinned_indices_grid.dart';
import 'package:am_market_ui/features/market/widgets/all_indices_drawer.dart';
import 'package:am_market_ui/features/market/widgets/all_indices_bottom_sheet.dart';
import '../widgets/top_movers_widget_v2.dart';
import '../widgets/dashboard_analysis_heatmap_panel.dart';
import 'package:am_market_common/services/api_service.dart';
import 'package:am_market_ui/features/dashboard/presentation/widgets/selected_index_performance_matrix.dart';
import 'package:am_market_ui/features/equity_insider/providers/equity_insider_provider.dart';

({List<TopMoverStock> gainers, List<TopMoverStock> losers}) rankDashboardMovers(
    Iterable<TopMoverStock> candidates) {
  List<TopMoverStock> rank(bool gains) {
    final rows = candidates.where((row) {
      final value = row.changePercent;
      return !row.changeUnavailable &&
          value.isFinite &&
          (gains ? value > 0 : value < 0);
    }).toList()
      ..sort((a, b) {
        final order = a.changePercent.compareTo(b.changePercent);
        return order == 0
            ? a.symbol.compareTo(b.symbol)
            : (gains ? -order : order);
      });
    return rows.take(5).toList();
  }

  return (gainers: rank(true), losers: rank(false));
}

/// User Dashboard page with API-driven features
class UserDashboardPage extends ConsumerStatefulWidget {
  const UserDashboardPage({
    super.key,
    this.onTopMoverSelected,
    this.onStockSelected,
    this.activeListenable,
  });

  /// Host-owned navigation callback. The dashboard only emits the selected
  /// symbol; MarketContent owns surface selection and Equity Insider routing.
  final ValueChanged<String>? onTopMoverSelected;
  final ValueChanged<String>? onStockSelected;

  /// Optional host-owned active flag so the dashboard can pause polling when
  /// another tab is visible without requiring a GlobalKey.
  final ValueListenable<bool>? activeListenable;

  @override
  UserDashboardPageState createState() => UserDashboardPageState();
}

class UserDashboardPageState extends ConsumerState<UserDashboardPage>
    with TickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  late final ApiService _apiService;
  bool _isDashboardActive = true;

  /// The Market shell keeps this page mounted for fast tab switching. Stop
  /// dashboard-only polling while another surface (for example Paper) is
  /// visible; keeping the widget alive must not keep its network work alive.
  void setDashboardActive(bool active) {
    if (_isDashboardActive == active) return;
    _isDashboardActive = active;
    if (!active) {
      _moversRefreshTimer?.cancel();
      _moversRefreshTimer = null;
      _liveRankTimer?.cancel();
      _liveRankTimer = null;
      return;
    }

    if (mounted && !_moversRequestPending) {
      unawaited(_loadTopMovers(background: true));
    }
    final isOpen = ref.read(marketIsOpenProvider).asData?.value == true;
    if (isOpen) {
      _moversRefreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (!_isDashboardActive) return;
        _updateLiveRanking();
        if (!_moversRequestPending) {
          unawaited(_loadTopMovers(background: true));
        }
      });
    }
  }

  void _onStockTap(String rawSymbol) {
    final symbol = rawSymbol.trim().toUpperCase();
    if (symbol.isEmpty) return;

    if (widget.onStockSelected != null) {
      widget.onStockSelected!(symbol);
      return;
    }
    if (widget.onTopMoverSelected != null) {
      widget.onTopMoverSelected!(symbol);
      return;
    }

    ref.read(equityInsiderActiveSymbolProvider.notifier).state = symbol;
    try {
      context.read<MarketProvider>().selectIndex('Equity Insider');
    } catch (_) {}
  }

  // Selected index for top movers (default: NIFTY 50)
  String selectedIndexForMovers = 'NIFTY 50';

  // Selected indices for comparison chart
  List<String> selectedIndicesForChart = ['NIFTY 50', 'NIFTY BANK'];
  IndicesRegion _compareRegion = IndicesRegion.indian;

  // Top movers data
  List<TopMoverStock> topGainers = [];
  List<TopMoverStock> topLosers = [];
  bool isLoadingMovers = false;
  String? moversError;

  // Historical chart data
  Map<String, List<Map<String, dynamic>>> historicalData = {};
  bool isLoadingChart = false;
  String? chartError;
  bool isBarChart = false; // Chart type toggle
  int _historyRequestId = 0;

  // REMOVED: final ScrollController _indicesScrollController = ScrollController();

  // Desktop drawer animation state
  late AnimationController _drawerController;
  bool _isDrawerVisible = false;

  /// When false, drawer chrome is still animating out but must not eat hits.
  bool _drawerBlocksHits = false;

  // Anchored popover state for indices comparison
  final OverlayPortalController _popoverController = OverlayPortalController();
  final LayerLink _popoverLink = LayerLink();
  late final AnimationController _popoverAnimationController;
  String _popoverSearchQuery = '';

  StreamSubscription<Map<String, dynamic>>? _livePriceSubscription;
  Timer? _moversRefreshTimer;
  Timer? _liveRankTimer;
  int _moversRequestId = 0;
  bool _moversRequestPending = false;
  bool _showingLiveRanking = false;
  List<TopMoverStock> _snapshotGainers = [];
  List<TopMoverStock> _snapshotLosers = [];
  Map<String, double> _moverRangeBaselines = {};
  bool _moverBaselinesRequested = false;

  void _onMoversMarketStatus(bool? previous, bool? isOpen) {
    if (!_isDashboardActive) {
      _moversRefreshTimer?.cancel();
      _moversRefreshTimer = null;
      return;
    }
    if (isOpen == null || isOpen == previous) return;
    _moversRefreshTimer?.cancel();
    if (isOpen) {
      if (previous == false) {
        _moverRangeBaselines = {};
        _moverBaselinesRequested = false;
      }
      if (previous == false && !_moversRequestPending) {
        unawaited(_loadTopMovers(background: true));
      }
      _moversRefreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        _updateLiveRanking();
        if (!_moversRequestPending) unawaited(_loadTopMovers(background: true));
      });
    } else if (previous == true) {
      _liveRankTimer?.cancel();
      ++_moversRequestId;
      _moversRequestPending = false;
      // Let the last intraday movers cache entry expire before settling.
      _moversRefreshTimer = Timer(const Duration(seconds: 31), () {
        if (!_moversRequestPending) {
          unawaited(_loadTopMovers(background: true, retryClose: true));
        }
      });
    }
  }

  /// Ensures visible chart/card history is loaded once when indices arrive.
  bool _dashboardWarmupStarted = false;
  MarketProvider? _marketProvider;
  bool _desktopIndices = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final desktop = MediaQuery.sizeOf(context).width >= 768;
    if (_desktopIndices == desktop) return;
    _desktopIndices = desktop;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = _marketProvider;
      if (mounted && provider != null) _publishDashboardSurface(provider);
    });
  }

  void _onMarketProviderChanged() {
    final provider = _marketProvider;
    if (provider == null || !mounted) return;
    _publishDashboardSurface(provider);
    if (_dashboardWarmupStarted) return;
    if (provider.allIndicesData.isEmpty) return;
    _dashboardWarmupStarted = true;
    unawaited(_loadDashboardHistory(provider));
  }

  Future<void> _loadDashboardHistory(MarketProvider provider,
      {String? range}) async {
    final selectedRange = range ?? _selectedTimeframe;
    final visibleCardSymbols = _desktopIndices
        ? const <String>[]
        : provider.allIndicesData
            .take(12)
            .map((item) => item.indexSymbol)
            .toList();
    final requested = <String>{
      ...visibleCardSymbols,
      ...selectedIndicesForChart,
    };
    if (requested.isEmpty) return;

    // Shared with _loadHistoricalData: whichever chart load started last owns
    // the chart state, so an older response cannot overwrite a newer range.
    final requestId = ++_historyRequestId;

    if (mounted) {
      setState(() {
        isLoadingChart = true;
        chartError = null;
      });
    }

    // One on-demand request for the union. The provider caches raw points and
    // lets chart and sparkline consumers reuse the same response.
    final history = await provider.loadSharedHistoricalData(
      requested,
      selectedRange,
    );
    if (!mounted) return;
    if (requestId == _historyRequestId) {
      final chartData = <String, List<Map<String, dynamic>>>{};
      for (final symbol in selectedIndicesForChart) {
        var points = history[symbol];
        if (points == null) {
          for (final entry in history.entries) {
            if (entry.key.toUpperCase() == symbol.toUpperCase()) {
              points = entry.value;
              break;
            }
          }
        }
        if (points != null && points.isNotEmpty) {
          chartData[symbol] = points;
        }
      }
      setState(() {
        if (chartData.isNotEmpty) historicalData = chartData;
        isLoadingChart = false;
        chartError = chartData.isEmpty ? 'Failed to load chart data' : null;
      });
    }
    // Sparklines belong to the active range only; a superseded range must not
    // start its own sparkline load.
    if (visibleCardSymbols.isNotEmpty && selectedRange == _selectedTimeframe) {
      unawaited(provider.ensureIndexSparklines(
        visibleCardSymbols,
        range: selectedRange,
      ));
    }
  }

  void _publishDashboardSurface(MarketProvider provider) {
    final roster = PinnedIndicesGrid.uniqueIndices(provider.allIndicesData);
    final indexSymbols = (_desktopIndices ? roster : roster.take(12))
        .map((item) => item.indexSymbol);
    final symbols = <String>{
      ...indexSymbols,
      ...selectedIndicesForChart,
      selectedIndexForMovers,
      ...topGainers.map((item) => item.symbol),
      ...topLosers.map((item) => item.symbol),
    };
    unawaited(provider.setSurfaceSymbols(
      MarketProvider.dashboardSurface,
      symbols,
      indexSymbols: {
        ...indexSymbols,
        ...selectedIndicesForChart,
        selectedIndexForMovers,
      },
    ));
  }

  String get _selectedTimeframe => ref.read(appTimeFrameProvider).code;

  void _onGlobalTimeFrameChanged(String tf, MarketProvider provider) {
    unawaited(provider.setIndicesTimeframe(tf).then((_) {
      // A newer selection may have replaced this one while the baseline loaded.
      if (mounted && tf == _selectedTimeframe) {
        unawaited(_loadDashboardHistory(provider, range: tf));
      }
    }));
    _loadTopMovers();
  }

  /// Opens the All Indices panel (from the app bar chip on mobile).
  void openAllIndicesPanel() {
    if (!mounted) return;
    final provider = context.read<MarketProvider>();
    if (MediaQuery.sizeOf(context).width < 768) {
      _showMobileAllIndicesBottomSheet(context, provider);
    } else {
      _openDrawer();
    }
  }

  void _openDrawer() {
    setState(() {
      _isDrawerVisible = true;
      _drawerBlocksHits = true;
    });
    _drawerController.forward();
  }

  void _closeDrawer() {
    if (!_isDrawerVisible) return;
    // Drop hit absorption immediately — waiting on reverse() left an invisible
    // full-page barrier when the ticker stalled (Flutter web / long sessions).
    if (_drawerBlocksHits) {
      setState(() => _drawerBlocksHits = false);
    }
    _drawerController.reverse();
  }

  Future<void> _showMobileAllIndicesBottomSheet(
      BuildContext context, MarketProvider provider) async {
    GlobalBottomNavVisibility.pushModalLock();
    try {
      await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        barrierColor: context.glassOverlay(0.55),
        builder: (context) {
          return ListenableBuilder(
            listenable: provider,
            builder: (context, _) {
              return DraggableScrollableSheet(
                initialChildSize: 0.92,
                minChildSize: 0.6,
                maxChildSize: 0.96,
                expand: false,
                builder: (context, scrollController) => AllIndicesBottomSheet(
                  scrollController: scrollController,
                  indices: provider.allIndicesData,
                  globalIndices: provider.globalIndicesData,
                  selectedIndexSymbol: selectedIndexForMovers,
                  onNeedGlobal: () {
                    if (provider.globalIndicesData.isEmpty) {
                      provider.loadGlobalIndicesData();
                    }
                  },
                  onIndexSelected: (data) {
                    if (!provider.isGlobalSymbol(data.indexSymbol)) {
                      _onDashboardIndexSelected(data);
                    }
                    Navigator.pop(context);
                  },
                ),
              );
            },
          );
        },
      );
    } finally {
      GlobalBottomNavVisibility.popModalLock();
    }
  }

  void _onDashboardActiveChanged() {
    final listenable = widget.activeListenable;
    if (listenable != null) {
      setDashboardActive(listenable.value);
    }
  }

  @override
  void didUpdateWidget(UserDashboardPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeListenable != widget.activeListenable) {
      oldWidget.activeListenable?.removeListener(_onDashboardActiveChanged);
      final next = widget.activeListenable;
      if (next != null) {
        next.addListener(_onDashboardActiveChanged);
        setDashboardActive(next.value);
      }
    }
  }

  @override
  void dispose() {
    widget.activeListenable?.removeListener(_onDashboardActiveChanged);
    _moversRefreshTimer?.cancel();
    _liveRankTimer?.cancel();
    // REMOVED: _indicesScrollController.dispose();
    _marketProvider?.removeListener(_onMarketProviderChanged);
    _marketProvider = null;
    _livePriceSubscription?.cancel();
    _livePriceSubscription = null;
    if (_popoverController.isShowing) {
      _popoverController.hide();
    }
    _drawerController.dispose();
    _popoverAnimationController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final activeListenable = widget.activeListenable;
    if (activeListenable != null) {
      _isDashboardActive = activeListenable.value;
      activeListenable.addListener(_onDashboardActiveChanged);
    }
    _apiService = ApiService();
    ref.listenManual(marketIsOpenProvider, (previous, next) {
      _onMoversMarketStatus(previous?.asData?.value, next.asData?.value);
    }, fireImmediately: true);

    _drawerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
    _popoverAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _drawerController.addStatusListener((status) {
      if (status == AnimationStatus.dismissed) {
        if (mounted) {
          setState(() {
            _isDrawerVisible = false;
          });
        }
      }
    });

    // Load initial data — warmup sparklines once via provider listener (not build).
    Future.delayed(Duration.zero, () {
      if (!mounted) return;
      final provider = context.read<MarketProvider>();
      _marketProvider = provider;
      provider.addListener(_onMarketProviderChanged);
      _livePriceSubscription =
          provider.livePriceStream.listen(_applyLiveMoverUpdates);
      provider.setIndicesTimeframe(_selectedTimeframe);
      provider.selectIndex(selectedIndexForMovers);
      _onMarketProviderChanged();
      _loadTopMovers();
    });
  }

  void _applyLiveMoverUpdates(Map<String, dynamic> quotes) {
    if (!mounted ||
        !_isDashboardActive ||
        quotes.isEmpty ||
        ref.read(marketIsOpenProvider).asData?.value != true ||
        isLoadingMovers) {
      return;
    }
    if (!(_liveRankTimer?.isActive ?? false)) {
      _liveRankTimer = Timer(const Duration(seconds: 1), _updateLiveRanking);
    }
    if (_showingLiveRanking) return;

    List<TopMoverStock> update(List<TopMoverStock> items) {
      return items.map((item) {
        final quote = quotes[item.symbol.toUpperCase()];
        if (quote is! Map<String, dynamic>) return item;
        double? number(String key) {
          final value = quote[key];
          final parsed =
              value is num ? value.toDouble() : double.tryParse('$value');
          return parsed != null && parsed.isFinite ? parsed : null;
        }

        final lastPrice = number('lastPrice');
        return lastPrice != null && lastPrice > 0
            ? item.copyWith(lastPrice: lastPrice)
            : item;
      }).toList();
    }

    final gainers = update(topGainers);
    final losers = update(topLosers);
    bool changed(List<TopMoverStock> before, List<TopMoverStock> after) {
      if (before.length != after.length) return true;
      for (var i = 0; i < before.length; i++) {
        if (before[i].lastPrice != after[i].lastPrice) {
          return true;
        }
      }
      return false;
    }

    if (changed(topGainers, gainers) || changed(topLosers, losers)) {
      setState(() {
        topGainers = gainers;
        topLosers = losers;
      });
    }
  }

  void _updateLiveRanking() {
    final provider = _marketProvider;
    if (!mounted ||
        provider == null ||
        isLoadingMovers ||
        ref.read(marketIsOpenProvider).asData?.value != true) {
      return;
    }
    final index = provider.currentIndexData;
    if (index == null ||
        index.indexSymbol != selectedIndexForMovers ||
        index.stocks.isEmpty) {
      _restoreMoverSnapshot();
      return;
    }
    final cutoff = DateTime.now().subtract(const Duration(minutes: 2));
    final isDaily = _selectedTimeframe == '1D';
    final candidates = <String, TopMoverStock>{};
    for (final stock in index.stocks) {
      final symbol = stock.symbol.trim().toUpperCase();
      final quote = provider.getPrice(symbol);
      final quoteTime = provider.getQuoteTime(symbol);
      final price = quote?['lastPrice'];
      final previousClose =
          isDaily ? (quote?['previousClose']) : _moverRangeBaselines[symbol];
      if (symbol.isEmpty ||
          quoteTime == null ||
          quoteTime.isBefore(cutoff) ||
          price is! num ||
          !price.isFinite ||
          price <= 0 ||
          previousClose is! num ||
          !previousClose.isFinite ||
          previousClose <= 0) {
        _restoreMoverSnapshot();
        return;
      }
      final change = (price - previousClose).toDouble();
      candidates[symbol] = TopMoverStock(
        symbol: symbol,
        companyName: stock.companyName ?? symbol,
        lastPrice: price.toDouble(),
        change: change,
        changePercent: change / previousClose * 100,
        volume: 0,
      );
    }
    final expectedCount = RegExp(r'\b(50|100|150|200|250|500)\b')
        .firstMatch(selectedIndexForMovers)
        ?.group(1);
    if ((expectedCount != null &&
            candidates.length != int.parse(expectedCount)) ||
        [..._snapshotGainers, ..._snapshotLosers].any(
          (row) => !candidates.containsKey(row.symbol.trim().toUpperCase()),
        )) {
      _restoreMoverSnapshot();
      return;
    }
    final ranked = rankDashboardMovers(candidates.values);
    setState(() {
      _showingLiveRanking = true;
      topGainers = ranked.gainers;
      topLosers = ranked.losers;
    });
  }

  void _restoreMoverSnapshot() {
    if (!_showingLiveRanking) return;
    setState(() {
      _showingLiveRanking = false;
      topGainers = _snapshotGainers;
      topLosers = _snapshotLosers;
    });
  }

  /// Load top gainers and losers for selected index
  Future<void> _loadTopMovers({
    bool background = false,
    bool retryClose = false,
  }) async {
    if (!mounted || !_isDashboardActive) return;
    final requestId = ++_moversRequestId;
    final index = selectedIndexForMovers;
    final range = _selectedTimeframe;
    _moversRequestPending = true;

    setState(() {
      if (!background) {
        isLoadingMovers = true;
        _showingLiveRanking = false;
        _snapshotGainers = [];
        _snapshotLosers = [];
        _moverRangeBaselines = {};
        _moverBaselinesRequested = false;
        topGainers = [];
        topLosers = [];
      }
      moversError = null;
    });

    if (range != '1D' &&
        !_moverBaselinesRequested &&
        ref.read(marketIsOpenProvider).asData?.value == true) {
      _moverBaselinesRequested = true;
      unawaited(_loadMoverRangeBaselines(index, range, _moverRangeBaselines));
    }

    final sw = Stopwatch()..start();
    try {
      // Unified call for both gainers and losers
      final unifiedData = await _apiService
          .fetchMoversUnified(
            limit: 5,
            indexSymbol: index,
            timeFrame: range,
          )
          .timeout(const Duration(seconds: 15));
      sw.stop();
      ProductTelemetry.instance.widgetTiming(
        widget: 'market_top_movers',
        durationMs: sw.elapsedMilliseconds,
        operation: 'fetch',
        technicalArea: 'market',
      );

      if (!mounted || requestId != _moversRequestId) return;

      final gainers = (unifiedData['gainers'] ?? [])
          .map((e) => TopMoverStock.fromJson(e))
          .toList();
      final losers = (unifiedData['losers'] ?? [])
          .map((e) => TopMoverStock.fromJson(e))
          .toList();
      if (gainers.isEmpty && losers.isEmpty) {
        ProductTelemetry.instance.emptyState('market_top_movers_empty');
      }

      setState(() {
        _snapshotGainers = gainers;
        _snapshotLosers = losers;
        if (!_showingLiveRanking ||
            ref.read(marketIsOpenProvider).asData?.value != true) {
          _showingLiveRanking = false;
          topGainers = gainers;
          topLosers = losers;
        }
        isLoadingMovers = false;
        moversError = null;
      });
      final provider = _marketProvider;
      if (provider != null) _publishDashboardSurface(provider);
    } catch (e) {
      sw.stop();
      if (!mounted || requestId != _moversRequestId) return;
      ProductTelemetry.instance.widgetTiming(
        widget: 'market_top_movers',
        durationMs: sw.elapsedMilliseconds,
        operation: 'fetch_error',
        technicalArea: 'market',
      );
      ProductTelemetry.instance.clientError(errorType: 'market_top_movers');
      if (!mounted) return;
      setState(() {
        isLoadingMovers = false;
        if (!background || (topGainers.isEmpty && topLosers.isEmpty)) {
          moversError = 'Could not load top movers';
        }
      });
      CommonLogger.error('Error loading top movers',
          tag: 'UserDashboardPage', error: e);
      if (retryClose && ref.read(marketIsOpenProvider).asData?.value == false) {
        _moversRefreshTimer = Timer(const Duration(seconds: 30), () {
          if (_moversRequestId == requestId && !_moversRequestPending) {
            unawaited(_loadTopMovers(background: true));
          }
        });
      }
    } finally {
      if (requestId == _moversRequestId) _moversRequestPending = false;
    }
  }

  Future<void> _loadMoverRangeBaselines(
    String index,
    String range,
    Map<String, double> baselines,
  ) async {
    try {
      final rows = await _apiService
          .fetchIndexPerformance(
            indexSymbol: index,
            timeFrame: range,
          )
          .timeout(const Duration(seconds: 15));
      if (!mounted ||
          !identical(baselines, _moverRangeBaselines) ||
          index != selectedIndexForMovers ||
          range != _selectedTimeframe) {
        return;
      }
      for (final row in rows) {
        final symbol = row['symbol']?.toString().trim().toUpperCase();
        final baseline = double.tryParse('${row['previousClose']}');
        if (symbol != null &&
            baseline != null &&
            baseline.isFinite &&
            baseline > 0) {
          baselines[symbol] = baseline;
        }
      }
    } on TimeoutException {
      // Keep the ranked snapshot while the range baseline is unavailable.
    }
  }

  /// Focus movers, heatmap, and comparison chart on the tapped index.
  void _onDashboardIndexSelected(StockIndicesMarketData data) {
    final symbol = data.indexSymbol;
    final provider = _marketProvider ?? context.read<MarketProvider>();
    setState(() {
      selectedIndexForMovers = symbol;
      final rest = selectedIndicesForChart.where((s) => s != symbol).toList();
      selectedIndicesForChart = [symbol, ...rest].take(5).toList();
      if (selectedIndicesForChart.length == 1) {
        final fallback = symbol == 'NIFTY BANK' ? 'NIFTY 50' : 'NIFTY BANK';
        selectedIndicesForChart = [symbol, fallback];
      }
    });
    provider.selectIndex(symbol);
    _publishDashboardSurface(provider);
    _loadTopMovers();
    _loadHistoricalData();
  }

  /// Load historical data for selected indices
  Future<void> _loadHistoricalData() async {
    if (!mounted) return;
    final requestId = ++_historyRequestId;
    final series = List<String>.from(selectedIndicesForChart);
    final tf = _selectedTimeframe;

    setState(() {
      isLoadingChart = true;
      chartError = null;
    });

    final sw = Stopwatch()..start();
    try {
      final provider = context.read<MarketProvider>();
      final data = await provider.loadSharedHistoricalData(series, tf);
      sw.stop();
      ProductTelemetry.instance.widgetTiming(
        widget: 'market_history_chart',
        durationMs: sw.elapsedMilliseconds,
        operation: 'fetch',
        technicalArea: 'market',
      );

      if (!mounted || requestId != _historyRequestId) return;

      final empty = data.isEmpty || data.values.every((v) => v.isEmpty);
      if (empty) {
        ProductTelemetry.instance.emptyState('market_history_empty');
      }

      setState(() {
        if (data.isNotEmpty) historicalData = data;
        isLoadingChart = false;
        chartError = data.isEmpty ? 'Failed to load chart data' : null;
      });
    } catch (e) {
      sw.stop();
      ProductTelemetry.instance.widgetTiming(
        widget: 'market_history_chart',
        durationMs: sw.elapsedMilliseconds,
        operation: 'fetch_error',
        technicalArea: 'market',
      );
      ProductTelemetry.instance.clientError(errorType: 'market_history_chart');
      if (!mounted || requestId != _historyRequestId) return;
      setState(() {
        chartError = 'Failed to load chart data';
        isLoadingChart = false;
      });
      CommonLogger.error('Error loading historical data',
          tag: 'UserDashboardPage', error: e);
    }
  }

  void _togglePopover() {
    if (_popoverController.isShowing) {
      // Hide barrier immediately; animate the menu out without blocking hits.
      _popoverController.hide();
      _popoverAnimationController.reverse();
    } else {
      setState(() {
        _popoverSearchQuery = '';
      });
      _popoverController.show();
      _popoverAnimationController.forward(from: 0);
    }
  }

  Future<void> _showCompareIndicesBottomSheet(
    BuildContext context,
    MarketProvider marketProvider,
  ) async {
    GlobalBottomNavVisibility.pushModalLock();
    try {
      await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        builder: (sheetContext) {
          return StatefulBuilder(
            builder: (context, setSheetState) {
              final source = _compareRegion == IndicesRegion.global
                  ? marketProvider.globalIndicesData
                  : marketProvider.allIndicesData;
              final filtered = source.where((data) {
                final q = _popoverSearchQuery.toLowerCase();
                if (q.isEmpty) return true;
                return data.indexSymbol.toLowerCase().contains(q) ||
                    (data.indexName?.toLowerCase().contains(q) ?? false);
              }).toList();
              final accent = ModuleColors.market;
              return SafeArea(
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.viewInsetsOf(context).bottom,
                  ),
                  child: SizedBox(
                    height: MediaQuery.sizeOf(context).height * 0.65,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 8),
                        Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color: Theme.of(context).dividerColor,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                          child: Text(
                            'Compare Indices',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: TextField(
                            decoration: InputDecoration(
                              hintText: 'Search indices…',
                              prefixIcon: const Icon(Icons.search, size: 20),
                              isDense: true,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onChanged: (v) {
                              setSheetState(() => _popoverSearchQuery = v);
                            },
                          ),
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: ListView.builder(
                            itemCount: filtered.length,
                            itemBuilder: (context, index) {
                              final data = filtered[index];
                              final selected = selectedIndicesForChart
                                  .contains(data.indexSymbol);
                              return CheckboxListTile(
                                dense: true,
                                activeColor: accent,
                                title: Text(data.indexSymbol),
                                subtitle: data.indexName != null
                                    ? Text(data.indexName!)
                                    : null,
                                value: selected,
                                onChanged: (v) {
                                  setState(() {
                                    if (v == true) {
                                      if (!selectedIndicesForChart
                                          .contains(data.indexSymbol)) {
                                        selectedIndicesForChart = [
                                          ...selectedIndicesForChart,
                                          data.indexSymbol,
                                        ];
                                      }
                                    } else {
                                      selectedIndicesForChart =
                                          List.from(selectedIndicesForChart)
                                            ..remove(data.indexSymbol);
                                    }
                                  });
                                  setSheetState(() {});
                                  if (_marketProvider != null) {
                                    _publishDashboardSurface(_marketProvider!);
                                  }
                                  _loadHistoricalData();
                                },
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      );
    } finally {
      GlobalBottomNavVisibility.popModalLock();
      if (mounted) setState(() => _popoverSearchQuery = '');
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final selectedTimeframe = ref.watch(appTimeFrameProvider).code;

    ref.listen(appTimeFrameProvider, (previous, next) {
      if (previous == next) return;
      final marketProvider = context.read<MarketProvider>();
      _onGlobalTimeFrameChanged(next.code, marketProvider);
    });

    final marketProvider = context.watch<MarketProvider>();

    // Loading state
    if (marketProvider.isLoading && marketProvider.allIndicesData.isEmpty) {
      return Center(
        child: CircularProgressIndicator(
          color: ModuleColors.market,
        ),
      );
    }

    // Main content
    final isMobile = MediaQuery.sizeOf(context).width < 768;
    final chartHeight = isMobile ? 380.0 : 420.0;
    // Shared height so Indices Comparison + Top Movers bottoms align (web)
    // and mobile shows 5 tiles without inner scroll.
    final moversRowHeight = isMobile ? 460.0 : 420.0;
    final marketColor = ModuleColors.market;
    final scaffoldBg = context.colors.scaffoldBackground;

    return Stack(
      children: [
        Positioned.fill(
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  scaffoldBg,
                  Color.alphaBlend(
                      marketColor.withValues(alpha: 0.05), scaffoldBg),
                  context.colors.surface,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                stops: const [0.0, 0.5, 1.0],
              ),
            ),
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                isMobile ? 12 : 20,
                isMobile ? 4 : 12,
                isMobile ? 12 : 20,
                isMobile
                    ? PlatformConstants.globalBottomNavReserve(context) +
                        AppSpacing.sm
                    : 12,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MarketHeader(
                    onAllIndicesPressed: () {
                      if (MediaQuery.of(context).size.width < 768) {
                        _showMobileAllIndicesBottomSheet(
                            context, marketProvider);
                      } else {
                        _openDrawer();
                      }
                    },
                  ),

                  if (!isMobile) const SizedBox(height: 10),

                  // Mobile: title + 1D on row A, full-width indices on row B.
                  if (isMobile) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Text(
                            'Markets at a glance',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: MarketColors.textPrimary(context),
                                ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        GlobalTimeFrameBar(
                          primaryColor: ModuleColors.market,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],

                  PinnedIndicesGrid(
                    indices: marketProvider.allIndicesData,
                    selectedIndexSymbol: selectedIndexForMovers,
                    onIndexSelected: _onDashboardIndexSelected,
                  ),

                  const SizedBox(height: 12),

                  /* // REMOVED:
                    // Index Cards Carousel  
                    SizedBox(
                      height: 156, // Increased height to accommodate scrollbar
                      child: RawScrollbar(
                        controller: _indicesScrollController,
                        thumbVisibility: true,
                        thumbColor: const Color(0xFF00D1FF).withOpacity(0.5),
                        radius: const Radius.circular(8),
                        thickness: 6,
                        padding: const EdgeInsets.only(bottom: 2),
                        child: ListView.builder(
                          controller: _indicesScrollController,
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          itemCount: provider.allIndicesData.length,
                          itemBuilder: (context, index) {
                            final data = provider.allIndicesData[index];
                            final isSelected = data.indexSymbol == selectedIndexForMovers;
                            
                            return GestureDetector(
                              onTap: () {
                                setState(() {
                                  selectedIndexForMovers = data.indexSymbol;
                                });
                                _loadTopMovers();
                              },
                              child: Container(
                                decoration: isSelected
                                    ? BoxDecoration(
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: const Color(0xFF00D1FF),
                                          width: 2,
                                        ),
                                      )
                                    : null,
                                child: IndexCard(data: data),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    */

                  // --- INDICES COMPARISON & MARKET WATCH SECTION ---
                  _ResponsiveRow(
                    isMobile: isMobile,
                    leftFlex: 2,
                    rightFlex: 1,
                    left: Container(
                      height: chartHeight,
                      padding: EdgeInsets.fromLTRB(
                        isMobile ? 10 : 14,
                        isMobile ? 8 : 10,
                        isMobile ? 10 : 14,
                        isMobile ? 8 : 10,
                      ),
                      decoration: BoxDecoration(
                        color: MarketColors.cardSurface(context),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: MarketColors.borderDefault(context)),
                      ),
                      child: Builder(
                        builder: (chartContext) {
                          final primarySymbol =
                              selectedIndicesForChart.isNotEmpty
                                  ? selectedIndicesForChart.first
                                  : 'NIFTY 50';
                          final marketChartPath =
                              '/app/market/chart?symbol=${Uri.encodeComponent(primarySymbol)}&tf=${Uri.encodeComponent(selectedTimeframe)}';
                          return ComparisonChartView(
                            data: MultiSeriesChartData.fromLegacyMaps(
                                historicalData),
                            config: MultiSeriesChartConfig(
                              embedMode: true,
                              selectedSeries: selectedIndicesForChart,
                              isLoading: isLoadingChart,
                              error: chartError,
                              isBarChart: isBarChart,
                              timeFrameCode: selectedTimeframe,
                              expandedChartPath: marketChartPath,
                              priceLookup: (symbol) {
                                for (final d in marketProvider.allIndicesData) {
                                  if (d.indexSymbol.toUpperCase() ==
                                          symbol.toUpperCase() ||
                                      (d.indexName != null &&
                                          d.indexName!.toUpperCase() ==
                                              symbol.toUpperCase())) {
                                    if (d.lastPrice > 0) return d.lastPrice;
                                  }
                                }
                                return null;
                              },
                              changePctLookup: (symbol) {
                                for (final d in marketProvider.allIndicesData) {
                                  if (d.indexSymbol.toUpperCase() ==
                                          symbol.toUpperCase() ||
                                      (d.indexName != null &&
                                          d.indexName!.toUpperCase() ==
                                              symbol.toUpperCase())) {
                                    if (d.lastPrice > 0) return d.pChange;
                                  }
                                }
                                return null;
                              },
                              legendTrailing: _buildChartToolbarControls(
                                marketProvider,
                                isMobile: isMobile,
                              ),
                              onOpenExpanded: () {
                                if (kIsWeb) {
                                  AppWebNavigation.openPathInNewTab(
                                      marketChartPath);
                                } else {
                                  chartContext.go(marketChartPath);
                                }
                              },
                              onRemoveSeries: (symbol) {
                                setState(() {
                                  selectedIndicesForChart =
                                      List.from(selectedIndicesForChart)
                                        ..remove(symbol);
                                });
                              },
                            ),
                          );
                        },
                      ),
                    ),
                    right: SizedBox(
                      height: moversRowHeight,
                      child: TopMoversWidgetV2(
                        gainers: topGainers,
                        losers: topLosers,
                        isLoading: isLoadingMovers,
                        error: moversError,
                        onSymbolTap: _onStockTap,
                        headerTrailing: GestureDetector(
                          onTap: () {
                            if (MediaQuery.sizeOf(context).width < 768) {
                              _showMobileAllIndicesBottomSheet(
                                context,
                                marketProvider,
                              );
                            } else {
                              _openDrawer();
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  ModuleColors.market.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color:
                                    ModuleColors.market.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  selectedIndexForMovers,
                                  style: TextStyle(
                                    color: ModuleColors.market,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 16,
                                  color: ModuleColors.market
                                      .withValues(alpha: 0.9),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // --- INDEX HEATMAP (same API + tiles as Market Analysis) ---
                  Container(
                    decoration: BoxDecoration(
                      color: MarketColors.cardSurface(context),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: MarketColors.borderDefault(context)),
                    ),
                    child: DashboardAnalysisHeatmapPanel(
                      indexSymbol: selectedIndexForMovers,
                      timeframe: selectedTimeframe,
                      onSelectStock: _onStockTap,
                    ),
                  ),
                  // Shown on all widths — section has its own mobile drum-roll layout.
                  const SizedBox(height: 12),
                  GlassCard(
                    padding: EdgeInsets.zero,
                    borderRadius: 12,
                    child: SelectedIndexPerformanceMatrix(
                      symbol: selectedIndexForMovers,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Drawer Overlay (semi-transparent background)
        if (_isDrawerVisible)
          Positioned.fill(
            child: IgnorePointer(
              ignoring: !_drawerBlocksHits,
              child: FadeTransition(
                opacity: _drawerController,
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (_) => _closeDrawer(),
                  child: Container(
                    color: context.glassOverlay(0.5),
                  ),
                ),
              ),
            ),
          ),

        // Drawer Container (slides in from right)
        if (_isDrawerVisible)
          Positioned(
            top: 0,
            bottom: 0,
            right: 0,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(1.0, 0.0),
                end: Offset.zero,
              ).animate(
                CurvedAnimation(
                  parent: _drawerController,
                  curve: Curves.easeOut,
                  reverseCurve: Curves.easeIn,
                ),
              ),
              child: AllIndicesDrawer(
                indices: marketProvider.allIndicesData,
                globalIndices: marketProvider.globalIndicesData,
                region: marketProvider.indicesRegion,
                onRegionChanged: (region) {
                  marketProvider.setIndicesRegion(region);
                  if (region == IndicesRegion.global &&
                      marketProvider.globalIndicesData.isEmpty) {
                    marketProvider.loadGlobalIndicesData();
                  }
                },
                selectedIndexSymbol: selectedIndexForMovers,
                onIndexSelected: (data) {
                  if (!marketProvider.isGlobalSymbol(data.indexSymbol)) {
                    _onDashboardIndexSelected(data);
                  }
                  _closeDrawer();
                },
                onClose: _closeDrawer,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildChartToolbarControls(
    MarketProvider marketProvider, {
    required bool isMobile,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = ModuleColors.market;

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Toggle Chart Type (Line vs Bar)
        Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.05)
                : Colors.black.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Tooltip(
                message: 'Line Chart',
                child: GestureDetector(
                  onTap: () => setState(() => isBarChart = false),
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: isMobile ? 5 : 8,
                      vertical: isMobile ? 3 : 5,
                    ),
                    decoration: BoxDecoration(
                      color: !isBarChart
                          ? accent.withValues(alpha: 0.15)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Icon(
                      Icons.show_chart,
                      size: isMobile ? 14 : 16,
                      color: !isBarChart
                          ? accent
                          : MarketColors.textMuted(context),
                    ),
                  ),
                ),
              ),
              Tooltip(
                message: 'Bar Chart',
                child: GestureDetector(
                  onTap: () => setState(() => isBarChart = true),
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: isMobile ? 5 : 8,
                      vertical: isMobile ? 3 : 5,
                    ),
                    decoration: BoxDecoration(
                      color: isBarChart
                          ? accent.withValues(alpha: 0.15)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Icon(
                      Icons.bar_chart,
                      size: isMobile ? 14 : 16,
                      color:
                          isBarChart ? accent : MarketColors.textMuted(context),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(width: isMobile ? 4 : 6),
        // Add / Compare Indices Button (Anchored Popover on desktop; Sheet on mobile)
        CompositedTransformTarget(
          link: _popoverLink,
          child: OverlayPortal(
            controller: _popoverController,
            overlayChildBuilder: (context) {
              return Stack(
                children: [
                  Positioned.fill(
                    child: Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (_) => _togglePopover(),
                    ),
                  ),
                  Positioned(
                    child: CompositedTransformFollower(
                      link: _popoverLink,
                      showWhenUnlinked: false,
                      offset: const Offset(0, 36),
                      targetAnchor: Alignment.bottomRight,
                      followerAnchor: Alignment.topRight,
                      child: AnimatedBuilder(
                        animation: _popoverAnimationController,
                        builder: (context, child) {
                          final scale = CurvedAnimation(
                            parent: _popoverAnimationController,
                            curve: Curves.easeOutCubic,
                          ).value;
                          final opacity = CurvedAnimation(
                            parent: _popoverAnimationController,
                            curve: Curves.easeOutCubic,
                          ).value;
                          return Transform.scale(
                            scale: scale,
                            alignment: Alignment.topRight,
                            child: Opacity(
                              opacity: opacity,
                              child: child,
                            ),
                          );
                        },
                        child: Material(
                          color: Colors.transparent,
                          child: Container(
                            width: 280,
                            constraints: const BoxConstraints(maxHeight: 400),
                            decoration: BoxDecoration(
                              color: MarketColors.cardSurface(context),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: MarketColors.borderDefault(context),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: context.shadow(0.2),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: StatefulBuilder(
                              builder: (context, setPopoverState) {
                                final source =
                                    _compareRegion == IndicesRegion.global
                                        ? marketProvider.globalIndicesData
                                        : marketProvider.allIndicesData;
                                final filteredIndices = source
                                    .where((data) =>
                                        data.indexSymbol.toLowerCase().contains(
                                            _popoverSearchQuery
                                                .toLowerCase()) ||
                                        (data.indexName?.toLowerCase().contains(
                                                _popoverSearchQuery
                                                    .toLowerCase()) ??
                                            false))
                                    .toList();

                                return Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                          16, 12, 16, 8),
                                      child: Text(
                                        'Compare Indices',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurface,
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                          12, 0, 12, 8),
                                      child: MarketRegionToggle(
                                        value: _compareRegion,
                                        onChanged: (region) {
                                          setPopoverState(() {
                                            _compareRegion = region;
                                          });
                                          setState(() {});
                                          if (region == IndicesRegion.global &&
                                              marketProvider
                                                  .globalIndicesData.isEmpty) {
                                            marketProvider
                                                .loadGlobalIndicesData();
                                          }
                                        },
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 4),
                                      child: TextField(
                                        onChanged: (value) {
                                          setPopoverState(() {
                                            _popoverSearchQuery = value;
                                          });
                                        },
                                        controller:
                                            TextEditingController.fromValue(
                                          TextEditingValue(
                                            text: _popoverSearchQuery,
                                            selection: TextSelection.collapsed(
                                                offset:
                                                    _popoverSearchQuery.length),
                                          ),
                                        ),
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurface,
                                        ),
                                        decoration: InputDecoration(
                                          hintText: 'Search indices...',
                                          hintStyle: TextStyle(
                                            fontSize: 12,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurface
                                                .withValues(alpha: 0.4),
                                          ),
                                          prefixIcon: Icon(
                                            Icons.search,
                                            size: 16,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurface
                                                .withValues(alpha: 0.5),
                                          ),
                                          suffixIcon: _popoverSearchQuery
                                                  .isNotEmpty
                                              ? IconButton(
                                                  icon: const Icon(Icons.clear,
                                                      size: 14),
                                                  padding: EdgeInsets.zero,
                                                  constraints:
                                                      const BoxConstraints(),
                                                  onPressed: () {
                                                    setPopoverState(() {
                                                      _popoverSearchQuery = '';
                                                    });
                                                  },
                                                )
                                              : null,
                                          isDense: true,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                  horizontal: 8, vertical: 8),
                                          filled: true,
                                          fillColor:
                                              MarketColors.cardSurface(context),
                                          border: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            borderSide: BorderSide(
                                              color: MarketColors.borderDefault(
                                                  context),
                                            ),
                                          ),
                                          enabledBorder: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            borderSide: BorderSide(
                                              color: MarketColors.borderDefault(
                                                  context),
                                            ),
                                          ),
                                          focusedBorder: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            borderSide:
                                                BorderSide(color: accent),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    const Divider(height: 1),
                                    Flexible(
                                      child: filteredIndices.isEmpty
                                          ? Padding(
                                              padding:
                                                  const EdgeInsets.all(24.0),
                                              child: Text(
                                                _compareRegion ==
                                                        IndicesRegion.global
                                                    ? 'No global indices found'
                                                    : 'No indices found',
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .onSurface
                                                      .withValues(alpha: 0.5),
                                                ),
                                              ),
                                            )
                                          : ListView.builder(
                                              shrinkWrap: true,
                                              padding: EdgeInsets.zero,
                                              itemCount: filteredIndices.length,
                                              itemBuilder: (context, index) {
                                                final data =
                                                    filteredIndices[index];
                                                final isSelected =
                                                    selectedIndicesForChart
                                                        .contains(
                                                            data.indexSymbol);
                                                final title = data.indexName
                                                            ?.isNotEmpty ==
                                                        true
                                                    ? data.indexName!
                                                    : data.indexSymbol;
                                                return CheckboxListTile(
                                                  title: Text(
                                                    title,
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      color: Theme.of(context)
                                                          .colorScheme
                                                          .onSurface,
                                                    ),
                                                  ),
                                                  subtitle: data.suspended
                                                      ? Text(
                                                          'Suspended',
                                                          style: TextStyle(
                                                            fontSize: 10,
                                                            color: MarketColors
                                                                .textMuted(
                                                                    context),
                                                          ),
                                                        )
                                                      : (data.indexName !=
                                                                  null &&
                                                              data.indexName !=
                                                                  data.indexSymbol
                                                          ? Text(
                                                              data.indexSymbol,
                                                              style: TextStyle(
                                                                fontSize: 10,
                                                                color: MarketColors
                                                                    .textMuted(
                                                                        context),
                                                              ),
                                                            )
                                                          : null),
                                                  value: isSelected,
                                                  activeColor: accent,
                                                  checkColor: Theme.of(context)
                                                      .colorScheme
                                                      .surface,
                                                  dense: true,
                                                  visualDensity:
                                                      VisualDensity.compact,
                                                  onChanged: (bool? value) {
                                                    setPopoverState(() {
                                                      if (value == true) {
                                                        if (selectedIndicesForChart
                                                                .length <
                                                            5) {
                                                          selectedIndicesForChart
                                                              .add(data
                                                                  .indexSymbol);
                                                        }
                                                      } else {
                                                        if (selectedIndicesForChart
                                                                .length >
                                                            1) {
                                                          selectedIndicesForChart
                                                              .remove(data
                                                                  .indexSymbol);
                                                        }
                                                      }
                                                    });
                                                    setState(() {});
                                                  },
                                                );
                                              },
                                            ),
                                    ),
                                    const Divider(height: 1),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 8),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.end,
                                        children: [
                                          TextButton(
                                            onPressed: () {
                                              _togglePopover();
                                              _loadHistoricalData();
                                            },
                                            child: Text(
                                              'Done',
                                              style: TextStyle(
                                                color: accent,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
            child: Tooltip(
              message: 'Compare Indices',
              child: InkWell(
                onTap: () {
                  if (isMobile) {
                    _showCompareIndicesBottomSheet(
                      context,
                      marketProvider,
                    );
                  } else {
                    _togglePopover();
                  }
                },
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: EdgeInsets.all(isMobile ? 4 : 5),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.3),
                      width: 1,
                    ),
                  ),
                  child: RotationTransition(
                    turns: Tween<double>(begin: 0.0, end: 0.125)
                        .animate(_popoverAnimationController),
                    child: Icon(
                      Icons.add,
                      color: accent,
                      size: isMobile ? 14 : 16,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ResponsiveRow extends StatelessWidget {
  final Widget left;
  final Widget right;
  final int leftFlex;
  final int rightFlex;
  final bool isMobile;

  const _ResponsiveRow({
    required this.left,
    required this.right,
    required this.isMobile,
    this.leftFlex = 1,
    this.rightFlex = 1,
  });

  @override
  Widget build(BuildContext context) {
    if (isMobile) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        // Keep the comparison chart on mobile; only the small index-card
        // sparklines are removed. Stack the chart before Top Movers so the
        // dashboard remains the same market surface at every breakpoint.
        children: [
          left,
          const SizedBox(height: 12),
          right,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: leftFlex, child: left),
        const SizedBox(width: 16),
        Expanded(flex: rightFlex, child: right),
      ],
    );
  }
}

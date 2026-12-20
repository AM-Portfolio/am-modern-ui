import 'dart:async';

import 'package:am_market_ui/features/watchlists/data/watchlist_api_client.dart';
import 'package:am_common/am_common.dart';
import 'package:flutter/foundation.dart';

import '../../../data/paper_market_client.dart';
import '../../../data/quote_models.dart';
import '../../../data/watchlist_models.dart';

const kNifty50Id = 'nifty-50';
const kDefaultWatchlistPageSize = 15;
const kPaperFnoSourceId = 'fno';

/// F&O roots are sourced from the same configured universe as market-data.
/// Keep this small allowlist here only as the UI fallback until the shared
/// config endpoint is exposed to the client; arbitrary portfolio symbols must
/// not silently enable derivative subscriptions.
const List<String> kPaperFnoUnderlyings = [
  'NIFTY 50',
  'NIFTY BANK',
  'SENSEX',
  'NIFTY FIN SERVICES',
  'HDFCBANK',
  'RELIANCE',
  'WIPRO',
  'INFY',
];
const Set<String> kPaperFnoIndexUnderlyings = {
  'NIFTY 50',
  'NIFTY BANK',
  'SENSEX',
  'NIFTY FIN SERVICES',
};

class WatchlistSource {
  const WatchlistSource({required this.id, required this.name});
  final String id;
  final String name;
}

class WatchlistController extends ChangeNotifier {
  WatchlistController({
    required this.onSelectSymbol,
    this.onFnoSelected,
    this.onFnoQuoteSelected,
    this.onFnoTradeRequested,
    PaperMarketClient? client,
    WatchlistApiClient? watchlistApi,
  })  : _client = client ?? PaperMarketClient(),
        _watchlistApi = watchlistApi ?? WatchlistApiClient();

  final ValueChanged<String> onSelectSymbol;
  final ValueChanged<String>? onFnoSelected;
  final void Function(String symbol, double? change, double? changePercent)?
      onFnoQuoteSelected;
  final void Function(String symbol, String side)? onFnoTradeRequested;
  final PaperMarketClient _client;
  final WatchlistApiClient _watchlistApi;

  static const List<WatchlistSource> defaultIndexSources = [
    WatchlistSource(id: kNifty50Id, name: 'Nifty 50'),
    WatchlistSource(id: 'index:NIFTY BANK', name: 'Nifty Bank'),
    WatchlistSource(id: 'index:NIFTY IT', name: 'Nifty IT'),
    WatchlistSource(id: 'index:NIFTY NEXT 50', name: 'Nifty Next 50'),
    WatchlistSource(id: 'index:NIFTY 100', name: 'Nifty 100'),
    WatchlistSource(id: 'index:NIFTY 500', name: 'Nifty 500'),
    WatchlistSource(id: 'index:NIFTY MIDCAP 100', name: 'Nifty Midcap 100'),
  ];

  static final List<WatchlistSource> defaultFnoSources = [
    WatchlistSource(id: kPaperFnoSourceId, name: 'F&O'),
  ];

  // Render the static F&O group immediately. `loadSources()` runs in the
  // background and may wait on the authenticated watchlist request; the menu
  // must not hide configured F&O roots while that request is pending.
  final List<WatchlistSource> sources = [
    ...defaultIndexSources,
    ...defaultFnoSources,
  ];
  String selectedSourceId = kNifty50Id;
  List<WatchlistStock> allRows = [];
  int pageIndex = 0;
  int _pageSize = kDefaultWatchlistPageSize;
  String? hoveredSymbol;
  String? expandedDepthSymbol;
  String? actionSymbol;
  QuoteDetail? depthQuote;
  bool depthLoading = false;
  bool refreshing = false;
  int _quoteGen = 0;
  int? _inflightPage;
  bool loadingList = false;
  String? listError;
  bool quotesUnavailable = false;
  bool _disposed = false;

  int get pageSize => _pageSize;

  void setPageSize(int size) {
    if (size <= 0 || size == _pageSize) return;
    _pageSize = size;
    pageIndex = 0;
    _notify();
    unawaited(refreshVisibleQuotes());
  }

  bool get isNifty => selectedSourceId == kNifty50Id;
  bool get isIndex =>
      selectedSourceId == kNifty50Id || selectedSourceId.startsWith('index:');

  bool get isFno => selectedSourceId == kPaperFnoSourceId;

  bool get pageNeedsQuoteSpinner {
    final page = pageRows;
    return page.isNotEmpty && page.every((r) => r.ltp <= 0);
  }

  int get pageCount {
    if (allRows.isEmpty) return 1;
    return ((allRows.length - 1) ~/ _pageSize) + 1;
  }

  List<WatchlistStock> get pageRows {
    if (allRows.isEmpty) return const [];
    final start = pageIndex * _pageSize;
    if (start >= allRows.length) return const [];
    final end = (start + _pageSize).clamp(0, allRows.length);
    return allRows.sublist(start, end);
  }

  /// Applies a live QuoteChange without rebuilding, reordering, or dropping
  /// rows. Invalid/missing day-change fields never become a fabricated zero.
  void applyLiveQuotes(Map<String, QuoteChange> updates) {
    if (updates.isEmpty || allRows.isEmpty) return;
    final bySymbol = <String, QuoteChange>{};
    for (final entry in updates.entries) {
      bySymbol[_liveKey(entry.key)] = entry.value;
    }
    var changed = false;
    for (var i = 0; i < allRows.length; i++) {
      final row = allRows[i];
      final update = bySymbol[_liveKey(row.symbol)];
      if (update == null) continue;
      final ltp = update.lastPrice;
      final dayChange = update.change;
      final dayPercent = update.changePercent;
      final validLtp = ltp != null && ltp.isFinite && ltp > 0;
      final validChange = dayChange != null && dayChange.isFinite;
      final validPercent = dayPercent != null && dayPercent.isFinite;
      if (!validLtp && !validChange && !validPercent) continue;
      allRows[i] = row.copyWith(
        ltp: validLtp ? ltp : null,
        change: validChange ? dayChange : null,
        changePercent: validPercent ? dayPercent : null,
        changeUnavailable: !(validChange && validPercent),
      );
      changed = true;
    }
    if (changed) _notify();
  }

  String _liveKey(String raw) {
    var value = raw.trim().toUpperCase();
    final separator = value.lastIndexOf('|');
    if (separator >= 0) value = value.substring(separator + 1);
    final colon = value.lastIndexOf(':');
    if (colon >= 0) value = value.substring(colon + 1);
    return value;
  }

  WatchlistSource get selectedSource => sources.firstWhere(
        (s) => s.id == selectedSourceId,
        orElse: () => sources.first,
      );

  PaperMarketClient get client => _client;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> bootstrap() async {
    unawaited(loadSources());
    await selectSource(kNifty50Id);
  }

  Future<void> loadSources() async {
    try {
      final lists = await _watchlistApi.getWatchlists();
      if (_disposed) return;
      final currentCustom = sources
          .where((s) =>
              s.id.startsWith('index:') &&
              !defaultIndexSources.any((d) => d.id == s.id))
          .toList();
      sources
        ..clear()
        ..addAll(defaultIndexSources)
        ..addAll(defaultFnoSources)
        ..addAll(currentCustom);
      for (final w in lists) {
        if (w.id.isEmpty) continue;
        sources.add(WatchlistSource(id: w.id, name: w.name));
      }
      _notify();
    } catch (_) {
      if (_disposed) return;
      sources
        ..clear()
        ..addAll(defaultIndexSources)
        ..addAll(defaultFnoSources);
      _notify();
    }
  }

  Future<void> selectIndexSource(String symbol) async {
    final cleanSym = symbol.replaceAll('index:', '').trim();
    final sourceId =
        cleanSym.toUpperCase() == 'NIFTY 50' ? kNifty50Id : 'index:$cleanSym';
    if (!sources.any((s) => s.id == sourceId)) {
      sources.add(WatchlistSource(id: sourceId, name: cleanSym));
    }
    await selectSource(sourceId);
  }

  Future<void> selectSource(String id) async {
    _quoteGen++;
    _inflightPage = null;
    selectedSourceId = id;
    allRows = [];
    pageIndex = 0;
    loadingList = true;
    listError = null;
    hoveredSymbol = null;
    expandedDepthSymbol = null;
    actionSymbol = null;
    depthQuote = null;
    refreshing = false;
    quotesUnavailable = false;
    _notify();

    try {
      if (id == kPaperFnoSourceId) {
        // F&O is a normal top-level source. Show its configured underlyings
        // in the watchlist; selecting a row opens that underlying's FoPage.
        allRows = kPaperFnoUnderlyings
            .map((symbol) => _client.stockFromSymbol(symbol))
            .toList(growable: false);
        loadingList = false;
        _notify();
        await refreshVisibleQuotes();
        return;
      }
      List<WatchlistStock> rows;
      if (id == kNifty50Id || id.startsWith('index:')) {
        final symbol = id == kNifty50Id ? 'NIFTY 50' : id.substring(6);
        rows = await _client.fetchIndexConstituents(symbol);
        if (rows.isEmpty && id == kNifty50Id) {
          throw Exception('Could not load Nifty 50 constituents');
        }
      } else {
        final items = await _watchlistApi.getWatchlistItems(id);
        rows = items
            .map((i) => _client.stockFromSymbol(i.symbol))
            .where((s) => s.symbol.isNotEmpty)
            .toList();
      }
      if (_disposed) return;
      allRows = rows;
      loadingList = false;
      listError = null;
      pageIndex = 0;
      _notify();
      await refreshVisibleQuotes();
    } catch (e) {
      if (_disposed) return;
      allRows = [];
      loadingList = false;
      listError = e.toString();
      _notify();
    }
  }

  Future<void> refreshVisibleQuotes({bool forceRefresh = false}) async {
    final currentPageIndex = pageIndex;
    final page = pageRows;
    if (page.isEmpty) return;
    if (_inflightPage == currentPageIndex) return;

    final gen = ++_quoteGen;
    _inflightPage = currentPageIndex;
    refreshing = true;
    quotesUnavailable = false;
    _notify();

    try {
      // Compile all stocks on the page and execute strictly ONE batch request:
      final enriched = await _client.enrichQuotes(
        List.of(page),
        forceRefresh: forceRefresh,
      );
      if (_disposed || gen != _quoteGen) {
        if (_inflightPage == currentPageIndex) _inflightPage = null;
        return;
      }
      final bySymbol = {for (final r in enriched) r.symbol: r};
      allRows = [
        for (final r in allRows) mergeQuoteRow(r, bySymbol[r.symbol]),
      ];
    } catch (_) {
      // Silent catch or handled by quotesUnavailable
    } finally {
      if (!_disposed && gen == _quoteGen) {
        _inflightPage = null;
        refreshing = false;
        final visible = pageRows;
        quotesUnavailable =
            visible.isNotEmpty && visible.every((r) => r.ltp <= 0);
        _notify();
      }
    }
  }

  WatchlistStock mergeQuoteRow(WatchlistStock current, WatchlistStock? next) {
    if (next == null) return current;
    if (next.ltp <= 0 && current.ltp > 0) return current;
    return next;
  }

  Future<void> setPage(int index) async {
    final clamped = index.clamp(0, pageCount - 1);
    if (clamped == pageIndex) return;
    pageIndex = clamped;
    expandedDepthSymbol = null;
    depthQuote = null;
    refreshing = pageRows.every((r) => r.ltp <= 0) && pageRows.isNotEmpty;
    quotesUnavailable = false;
    _notify();
    await refreshVisibleQuotes();
  }

  Future<void> addSymbol(String raw) async {
    final symbol = raw.trim().toUpperCase();
    if (symbol.isEmpty) return;

    WatchlistStock? existing;
    for (final r in allRows) {
      if (r.symbol == symbol) {
        existing = r;
        break;
      }
    }
    if (existing != null) {
      onSelectSymbol(symbol);
      final idx = allRows.indexWhere((r) => r.symbol == symbol);
      if (idx >= 0) await setPage(idx ~/ _pageSize);
      return;
    }

    final docs = await _client.search(symbol, limit: 1);
    WatchlistStock row;
    if (docs != null && docs.isNotEmpty) {
      final match = docs.firstWhere(
        (d) => (d.key?.symbol ?? '').toUpperCase() == symbol,
        orElse: () => docs.first,
      );
      row = _client.stockFromDocument(match);
      if (row.symbol.isEmpty) {
        row = _client.stockFromSymbol(symbol);
      }
    } else {
      row = _client.stockFromSymbol(symbol);
    }

    if (!isNifty) {
      try {
        await _watchlistApi.addStock(selectedSourceId, row.symbol);
      } catch (_) {
        // Still show in session if persist fails.
      }
    }

    allRows.insert(0, row);
    pageIndex = 0;
    _notify();
    onSelectSymbol(row.symbol);
    await refreshVisibleQuotes();
  }

  void remove(String symbol) {
    allRows.removeWhere((r) => r.symbol == symbol);
    if (hoveredSymbol == symbol) hoveredSymbol = null;
    if (actionSymbol == symbol) actionSymbol = null;
    if (expandedDepthSymbol == symbol) {
      expandedDepthSymbol = null;
      depthQuote = null;
    }
    if (pageIndex >= pageCount) {
      pageIndex = (pageCount - 1).clamp(0, 9999);
    }
    _notify();
    if (!isNifty) {
      unawaited(_watchlistApi.removeStock(selectedSourceId, symbol));
    }
  }

  Future<void> onCardTap(WatchlistStock stock) async {
    actionSymbol = stock.symbol;
    _notify();
    if (isFno) {
      onFnoQuoteSelected?.call(stock.symbol, stock.change, stock.changePercent);
      onFnoSelected?.call(stock.symbol);
      return;
    }
    onSelectSymbol(stock.symbol);
    if (expandedDepthSymbol == stock.symbol) {
      closeDepth();
      return;
    }
    await openDepth(stock);
  }

  void requestFnoTrade(String symbol, String side) {
    if (!isFno) return;
    final normalizedSide = side.toUpperCase() == 'SELL' ? 'SELL' : 'BUY';
    final match = allRows.where(
      (row) => row.symbol.toUpperCase() == symbol.trim().toUpperCase(),
    );
    if (match.isNotEmpty) {
      final stock = match.first;
      onFnoQuoteSelected?.call(stock.symbol, stock.change, stock.changePercent);
    }
    onFnoTradeRequested?.call(symbol, normalizedSide);
  }

  void closeDepth() {
    expandedDepthSymbol = null;
    depthQuote = null;
    depthLoading = false;
    _notify();
  }

  Future<void> openDepth(WatchlistStock stock) async {
    expandedDepthSymbol = stock.symbol;
    depthQuote = null;
    depthLoading = true;
    _notify();
    final detail = await _client.fetchQuoteDetail(
      stock.symbol,
      name: stock.name,
      exchange: stock.exchange,
    );
    if (_disposed) return;
    if (expandedDepthSymbol != stock.symbol) return;
    depthQuote = detail;
    depthLoading = false;
    _notify();
  }

  Future<void> pullToRefresh() async {
    await refreshVisibleQuotes(forceRefresh: true);
  }

  void setHoveredSymbol(String? symbol) {
    hoveredSymbol = symbol;
    _notify();
  }
}

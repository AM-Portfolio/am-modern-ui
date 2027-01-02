import 'dart:async';

import 'package:am_market_ui/features/watchlists/data/watchlist_api_client.dart';
import 'package:am_common/am_common.dart';
import 'package:flutter/foundation.dart';

import '../../../data/paper_market_client.dart';
import '../../../data/quote_models.dart';
import '../../../data/watchlist_models.dart';

const kNifty50Id = 'nifty-50';
const kDefaultWatchlistPageSize = 15;

/// Toggle mode for the Paper List pane.
/// In [equity] mode, the list shows normal equity indices & user watchlists.
/// In [fno] mode, the list filters to F&O-enabled index sources and routes
/// every row selection to the F&O view (Option Chain / Futures / Margin).
enum PaperListMode { equity, fno }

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
    this.onFnoFutureTradeRequested,
    PaperMarketClient? client,
    WatchlistApiClient? watchlistApi,
  })  : _client = client ?? PaperMarketClient(),
        _watchlistApi = watchlistApi ?? WatchlistApiClient();

  final ValueChanged<String> onSelectSymbol;
  final ValueChanged<String>? onFnoSelected;
  final void Function(String symbol, double? change, double? changePercent)?
      onFnoQuoteSelected;
  final void Function(String symbol, String side)? onFnoTradeRequested;
  final void Function(WatchlistStock stock, String side)?
      onFnoFutureTradeRequested;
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

  static const List<WatchlistSource> defaultFnoIndexSources = [
    WatchlistSource(id: kNifty50Id, name: 'Nifty 50'),
    WatchlistSource(id: 'index:NIFTY BANK', name: 'Nifty Bank'),
    WatchlistSource(id: 'index:SENSEX', name: 'SENSEX'),
    WatchlistSource(id: 'index:NIFTY FIN SERVICES', name: 'FIN NIFTY'),
  ];

  static const Set<String> _fnoAllowedAliases = {
    'NIFTY 50',
    'NIFTY BANK',
    'SENSEX',
    'NIFTY FIN SERVICES',
    'FIN NIFTY',
  };

  final List<WatchlistSource> sources = [
    ...defaultIndexSources,
  ];
  PaperListMode mode = PaperListMode.equity;
  String selectedSourceId = kNifty50Id;
  List<WatchlistStock> allRows = [];
  Map<String, List<WatchlistStock>> _futuresByUnderlying = {};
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

  bool get isFno => mode == PaperListMode.fno;

  /// Sources exposed in the dropdown for the current [mode].
  /// In [PaperListMode.fno], only the four F&O index aliases are shown.
  List<WatchlistSource> get visibleSources {
    if (!isFno) return sources;
    final filtered = sources.where(_isFnoAllowedSource).toList();
    // Ensure all four canonical F&O index sources exist in the dropdown.
    for (final fallback in defaultFnoIndexSources) {
      final exists = filtered.any(
        (s) =>
            s.id == fallback.id ||
            _normalizeSourceAlias(s) == _normalizeSourceAlias(fallback),
      );
      if (!exists) filtered.add(fallback);
    }
    return filtered;
  }

  String _normalizeSourceAlias(WatchlistSource source) {
    final raw = source.id == kNifty50Id
        ? 'NIFTY 50'
        : source.id.startsWith('index:')
            ? source.id.substring(6)
            : source.name;
    return raw.trim().toUpperCase();
  }

  bool _isFnoAllowedSource(WatchlistSource source) {
    return _fnoAllowedAliases.contains(_normalizeSourceAlias(source)) ||
        _fnoAllowedAliases.contains(source.name.trim().toUpperCase());
  }

  bool get pageNeedsQuoteSpinner {
    final page = isFno ? displayRows : pageRows;
    if (isFno) {
      final futs = page
          .where((r) => r.kind == PaperWatchlistRowKind.fnoFuture)
          .toList();
      return futs.isNotEmpty && futs.every((r) => r.ltp <= 0);
    }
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

  /// Rows rendered by the list widget.
  /// In [PaperListMode.equity], returns [pageRows] unchanged.
  /// In [PaperListMode.fno], expands each underlying in [pageRows] into
  /// `[fnoOptions, fut1, fut2, fut3]` while keeping pagination unit = underlyings.
  List<WatchlistStock> get displayRows {
    final underlyings = pageRows;
    if (!isFno) return underlyings;
    final out = <WatchlistStock>[];
    for (final u in underlyings) {
      final key = u.symbol.trim().toUpperCase();
      out.add(WatchlistStock(
        symbol: u.symbol,
        name: u.name,
        exchange: u.exchange,
        ltp: 0,
        change: 0,
        changePercent: 0,
        changeUnavailable: true,
        kind: PaperWatchlistRowKind.fnoOptions,
        underlyingSymbol: u.symbol,
      ));
      final futs = _futuresByUnderlying[key];
      if (futs != null && futs.isNotEmpty) {
        out.addAll(futs);
      }
    }
    return out;
  }

  /// Applies a live QuoteChange without rebuilding, reordering, or dropping
  /// rows. Invalid/missing day-change fields never become a fabricated zero.
  void applyLiveQuotes(Map<String, QuoteChange> updates) {
    if (updates.isEmpty) return;
    if (allRows.isEmpty && _futuresByUnderlying.isEmpty) return;
    final bySymbol = <String, QuoteChange>{};
    final byExactKey = <String, QuoteChange>{};
    for (final entry in updates.entries) {
      final rawUpper = entry.key.trim().toUpperCase();
      byExactKey[rawUpper] = entry.value;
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
    if (_futuresByUnderlying.isNotEmpty) {
      for (final entry in _futuresByUnderlying.entries) {
        final list = entry.value;
        for (var i = 0; i < list.length; i++) {
          final fut = list[i];
          final instKey = (fut.instrumentKey ?? '').trim().toUpperCase();
          final update = (instKey.isNotEmpty ? byExactKey[instKey] : null) ??
              bySymbol[_liveKey(fut.symbol)];
          if (update == null) continue;
          final ltp = update.lastPrice;
          final dayChange = update.change;
          final dayPercent = update.changePercent;
          final validLtp = ltp != null && ltp.isFinite && ltp > 0;
          final validChange = dayChange != null && dayChange.isFinite;
          final validPercent = dayPercent != null && dayPercent.isFinite;
          if (!validLtp && !validChange && !validPercent) continue;
          list[i] = fut.copyWith(
            ltp: validLtp ? ltp : null,
            change: validChange ? dayChange : null,
            changePercent: validPercent ? dayPercent : null,
            changeUnavailable: !(validChange && validPercent),
          );
          changed = true;
        }
      }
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

  WatchlistSource get selectedSource {
    final list = visibleSources;
    return list.firstWhere(
      (s) => s.id == selectedSourceId,
      orElse: () => list.isNotEmpty ? list.first : sources.first,
    );
  }

  PaperMarketClient get client => _client;

  @override
  void dispose() {
    _disposed = true;
    _futuresByUnderlying = {};
    expandedDepthSymbol = null;
    depthQuote = null;
    depthLoading = false;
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
        ..addAll(defaultIndexSources);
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

  /// Switches between [PaperListMode.equity] and [PaperListMode.fno].
  /// Preserves internal symbol names for API/WebSocket calls.
  Future<void> setMode(PaperListMode nextMode) async {
    if (nextMode == mode) return;
    mode = nextMode;
    if (isFno) {
      // Close equity depth panel when entering F&O mode.
      expandedDepthSymbol = null;
      depthQuote = null;
      depthLoading = false;
      final allowed = visibleSources;
      if (!allowed.any((s) => s.id == selectedSourceId)) {
        await selectSource(kNifty50Id);
        return;
      }
      final indexSym = _fnoIndexSymbolFor(selectedSourceId);
      if (indexSym != null) {
        _prependIndexIfMissing(indexSym);
        pageIndex = 0;
        _notify();
        await refreshVisibleQuotes();
        return;
      }
      _notify();
      return;
    }

    // Returning to equity mode: drop synthetic F&O rows and stale depth state.
    _futuresByUnderlying = {};
    expandedDepthSymbol = null;
    depthQuote = null;
    depthLoading = false;
    final indexSym = _fnoIndexSymbolFor(selectedSourceId);
    if (indexSym != null) {
      allRows = allRows
          .where((r) => r.symbol.trim().toUpperCase() != indexSym)
          .toList();
      if (pageIndex >= pageCount) {
        pageIndex = (pageCount - 1).clamp(0, 9999);
      }
    }
    _notify();
  }

  String? _fnoIndexSymbolFor(String sourceId) {
    if (sourceId == kNifty50Id) return 'NIFTY 50';
    if (sourceId.startsWith('index:')) {
      final sym = sourceId.substring(6).trim().toUpperCase();
      if (kPaperFnoIndexUnderlyings.contains(sym)) return sym;
    }
    return null;
  }

  void _prependIndexIfMissing(String indexSymbol) {
    final alreadyPresent =
        allRows.any((r) => r.symbol.trim().toUpperCase() == indexSymbol);
    if (!alreadyPresent) {
      allRows = [_client.stockFromSymbol(indexSymbol), ...allRows];
    }
  }

  Future<void> selectSource(String id) async {
    _quoteGen++;
    _inflightPage = null;
    selectedSourceId = id;
    allRows = [];
    _futuresByUnderlying = {};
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
      // In F&O mode with an F&O index selected, prepend the index itself above
      // its constituent stocks so the index itself is directly selectable.
      if (isFno) {
        final indexSym = _fnoIndexSymbolFor(id);
        if (indexSym != null) {
          _prependIndexIfMissing(indexSym);
        }
      }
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
      if (isFno) {
        // 1 batched POST /v1/instruments/search for all visible underlyings
        final underlyingSymbols =
            page.map((r) => r.symbol.trim().toUpperCase()).toList();
        final fetchedFutures =
            await _client.fetchMonthlyFuturesBatch(underlyingSymbols);
        if (_disposed || gen != _quoteGen) {
          if (_inflightPage == currentPageIndex) _inflightPage = null;
          return;
        }
        final allFuts = <WatchlistStock>[];
        for (final entry in fetchedFutures.entries) {
          _futuresByUnderlying[entry.key] = List.of(entry.value);
          allFuts.addAll(entry.value);
        }
        _notify();

        if (allFuts.isNotEmpty) {
          // 1 batched GET /v1/market-data/quotes?symbols=... for all contracts
          final hydrated = await _client.fetchFnoFutureQuotesBatch(allFuts);
          if (_disposed || gen != _quoteGen) {
            if (_inflightPage == currentPageIndex) _inflightPage = null;
            return;
          }
          if (hydrated.isNotEmpty) {
            for (final entry in _futuresByUnderlying.entries) {
              _futuresByUnderlying[entry.key] = [
                for (final fut in entry.value)
                  (fut.instrumentKey != null &&
                          hydrated.containsKey(fut.instrumentKey!))
                      ? hydrated[fut.instrumentKey!]!
                      : fut,
              ];
            }
          }
        }
      } else {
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
      }
    } catch (_) {
      // Silent catch or handled by quotesUnavailable
    } finally {
      if (!_disposed && gen == _quoteGen) {
        _inflightPage = null;
        refreshing = false;
        if (isFno) {
          final visibleFuts = displayRows
              .where((r) => r.kind == PaperWatchlistRowKind.fnoFuture)
              .toList();
          quotesUnavailable =
              visibleFuts.isNotEmpty && visibleFuts.every((r) => r.ltp <= 0);
        } else {
          final visible = pageRows;
          quotesUnavailable =
              visible.isNotEmpty && visible.every((r) => r.ltp <= 0);
        }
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

  Future<void> onCardTap(
    WatchlistStock stock, {
    bool notifyFnoSelected = true,
  }) async {
    actionSymbol = stock.rowKey;
    _notify();
    if (stock.kind == PaperWatchlistRowKind.fnoOptions) {
      final underlying = stock.underlyingSymbol ?? stock.symbol;
      closeDepth();
      onFnoSelected?.call(underlying);
      return;
    }
    if (stock.kind == PaperWatchlistRowKind.fnoFuture) {
      final underlying = (stock.underlyingSymbol ?? stock.symbol).trim();
      if (notifyFnoSelected && underlying.isNotEmpty) {
        onFnoSelected?.call(underlying);
      }
      if (expandedDepthSymbol == stock.rowKey) {
        closeDepth();
        return;
      }
      await openDepth(stock);
      return;
    }
    if (isFno) {
      onFnoQuoteSelected?.call(stock.symbol, stock.change, stock.changePercent);
      onFnoSelected?.call(stock.symbol);
    } else {
      onSelectSymbol(stock.symbol);
    }
    if (expandedDepthSymbol == stock.rowKey) {
      closeDepth();
      return;
    }
    await openDepth(stock);
  }

  void requestFnoFutureTrade(WatchlistStock stock, String side) {
    final normalizedSide = side.toUpperCase() == 'SELL' ? 'SELL' : 'BUY';
    actionSymbol = stock.rowKey;
    _notify();
    final underlying = (stock.underlyingSymbol ?? stock.symbol).trim();
    if (underlying.isNotEmpty) {
      onFnoQuoteSelected?.call(underlying, stock.change, stock.changePercent);
      onFnoSelected?.call(underlying);
    }
    onFnoFutureTradeRequested?.call(stock, normalizedSide);
  }

  void requestFnoTrade(String symbol, String side) {
    if (!isFno) return;
    final normalizedSide = side.toUpperCase() == 'SELL' ? 'SELL' : 'BUY';
    final match = allRows.where(
      (row) => row.symbol.toUpperCase() == symbol.trim().toUpperCase(),
    );
    if (match.isNotEmpty) {
      final stock = match.first;
      if (stock.kind == PaperWatchlistRowKind.fnoFuture) {
        requestFnoFutureTrade(stock, normalizedSide);
        return;
      }
      final underlying = (stock.underlyingSymbol ?? stock.symbol).trim();
      onFnoQuoteSelected?.call(underlying, stock.change, stock.changePercent);
      onFnoTradeRequested?.call(underlying, normalizedSide);
      return;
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
    final key = stock.rowKey;
    expandedDepthSymbol = key;
    depthQuote = null;
    depthLoading = true;
    _notify();
    final detail = await _client.fetchQuoteDetail(
      stock.symbol,
      name: stock.kind == PaperWatchlistRowKind.fnoFuture
          ? stock.displayLabel
          : stock.name,
      exchange: stock.exchange,
      instrumentKey: stock.kind == PaperWatchlistRowKind.fnoFuture
          ? stock.instrumentKey
          : null,
    );
    if (_disposed) return;
    if (expandedDepthSymbol != key) return;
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

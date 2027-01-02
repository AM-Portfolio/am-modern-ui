import 'package:am_design_system/am_design_system.dart';
import 'package:am_market_ui/features/f_o/presentation/pages/fo_page.dart';
import 'package:am_market_ui/features/f_o/presentation/pages/option_chain_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/oms_models.dart';
import '../../data/watchlist_models.dart';
import '../../providers/paper_oms_providers.dart';
import '../paper_oms_cubit.dart';
import '../paper_oms_state.dart';
import '../widgets/paper_analyser_pane.dart';
import '../widgets/paper_fno_mobile_depth_panel.dart';
import '../widgets/paper_order_ticket.dart';
import '../widgets/paper_order_ticket_sheet.dart';
import '../widgets/paper_orders_pane.dart';
import '../widgets/paper_positions_pnl_pane.dart';
import '../widgets/paper_watchlist_pane.dart';

enum _TicketPlacement {
  floatTopRight,
  floatBottomNearWatchlist,
  free,
}

enum _MidTab { overview, orders, positions }

class PaperDeskScreen extends StatefulWidget {
  const PaperDeskScreen({super.key});

  /// Registers the standalone F&O Buy/Sell bridge so clicking B/S on
  /// `/app/market/futures-options` works even before Paper Trading is opened.
  static void registerStandaloneFnoOrderBridge() {
    FnoPaperOrderBridge.onOrder = _PaperDeskScreenState._openStandaloneFnoOrder;
  }

  @override
  State<PaperDeskScreen> createState() => _PaperDeskScreenState();
}

class _PaperDeskScreenState extends State<PaperDeskScreen> {
  static const _ticketWidth = 340.0;
  static const _wideBreakpoint = 1100.0;
  static const _watchlistWidth = 420.0;

  String _symbol = '';
  String? _fnoUnderlying;
  String? _fnoOrderSide;
  double? _fnoFallbackChange;
  double? _fnoFallbackChangePercent;
  PaperOrderContract? _ticketContract;
  String _side = 'BUY';
  _MidTab _midTab = _MidTab.orders;
  bool _orderOpen = false;
  String? _ticketInitialQty;
  _TicketPlacement _placement = _TicketPlacement.floatTopRight;
  Offset _ticketOffset = Offset.zero;
  Size _deskSize = Size.zero;

  /// Narrow layout: show Desk (FA / orders) without Watchlist|Desk tabs.
  final _narrowTabs = GlobalKey<_NarrowDeskBodyState>();
  bool _narrowShowDesk = false;

  @override
  void initState() {
    super.initState();
    // Register the standalone F&O Buy/Sell bridge so clicking B/S on the
    // standalone F&O page reuses PaperOrderTicketSheet / PaperOrderTicket.
    PaperDeskScreen.registerStandaloneFnoOrderBridge();
  }

  static Future<void> _openStandaloneFnoOrder(
    BuildContext context,
    FnoOrderSelection selection,
    String side,
  ) async {
    // Standalone /app/market/futures-options has no ancestor
    // BlocProvider<PaperOmsCubit> and no active watcher keeping the
    // autoDispose cubit provider alive. Keep a subscription alive while the
    // sheet is open so Riverpod does not dispose the cubit mid-flight.
    final container = ProviderScope.containerOf(context, listen: false);
    final sub = container.listen<AsyncValue<PaperOmsCubit>>(
      paperOmsCubitProvider,
      (_, __) {},
    );
    try {
      final cubit = await container.read(paperOmsCubitProvider.future);
      if (!context.mounted) return;
      final contract = PaperOrderContract.option(
        instrumentKey: selection.instrumentKey,
        initialPrice: selection.ltp,
        initialChange: selection.change,
        initialChangePercent: selection.changePercent,
        underlyingLtp: selection.underlyingLtp,
        underlying: selection.underlying,
        expiry: selection.expiry,
        strike: selection.strike.toString(),
        optionType: selection.optionType,
        lotSize: selection.lotSize,
      );
      await showPaperOrderTicketSheet(
        context: context,
        symbol: selection.instrumentKey,
        side: side.toUpperCase() == 'SELL' ? 'SELL' : 'BUY',
        initialQuantity: '1',
        contract: contract,
        cubit: cubit,
        onSymbolChanged: (_) {},
        onSideChanged: (_) {},
      );
    } catch (e) {
      if (context.mounted) {
        AmTopNotificationBanner.show(
          context,
          message: 'Could not open order ticket: $e',
          type: AmNotificationType.error,
        );
      }
    } finally {
      sub.close();
    }
  }

  bool get _hasSymbol => _symbol.trim().isNotEmpty;

  bool get _hasOverviewTarget => _fnoUnderlying != null || _hasSymbol;

  void _closeOverview() {
    setState(() {
      _symbol = '';
      _fnoUnderlying = null;
      _fnoOrderSide = null;
      _fnoInitialFutureContract = null;
      _midTab = _MidTab.orders;
    });
  }

  bool _isWide(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= _wideBreakpoint;

  void _selectSymbol(String symbol) {
    final sym = symbol.trim().toUpperCase();
    if (sym.isEmpty) return;
    setState(() {
      _symbol = sym;
      _fnoUnderlying = null;
      _fnoOrderSide = null;
      _midTab = _MidTab.overview;
    });
  }

  void _onFnoQuoteSelected(
    String underlying,
    double? change,
    double? changePercent,
  ) {
    final value = underlying.trim().toUpperCase();
    if (value.isEmpty) return;
    _fnoFallbackChange = change;
    _fnoFallbackChangePercent = changePercent;
  }

  int _fnoInitialTabIndex = 0;
  Map<String, dynamic>? _fnoInitialFutureContract;

  void _openFno(
    String underlying, {
    String? orderSide,
    int initialTabIndex = 0,
    Map<String, dynamic>? initialFutureContract,
  }) {
    final value = underlying.trim().toUpperCase();
    if (value.isEmpty) return;
    setState(() {
      _fnoUnderlying = value;
      _fnoOrderSide = orderSide?.toUpperCase();
      _fnoInitialTabIndex = initialTabIndex;
      _fnoInitialFutureContract = initialFutureContract;
      _midTab = _MidTab.overview;
      _narrowShowDesk = true;
    });
    _narrowTabs.currentState?.showDesk();
  }

  void _openFundamentalAnalysis([String? symbol]) {
    final sym = (symbol ?? _symbol).trim().toUpperCase();
    if (sym.isEmpty) return;
    setState(() {
      _symbol = sym;
      _midTab = _MidTab.overview;
      _orderOpen = false;
      _narrowShowDesk = true;
    });
    _narrowTabs.currentState?.showDesk();
  }

  void _buySell(String symbol, String side,
      {String? quantity, PaperOrderContract? contract}) {
    final sym = symbol.trim().toUpperCase();
    if (sym.isEmpty) return;
    final nextSide = side.toUpperCase() == 'SELL' ? 'SELL' : 'BUY';

    if (!_isWide(context)) {
      setState(() {
        _symbol = sym;
        _side = nextSide;
        _ticketInitialQty = quantity;
        _ticketContract = contract;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        showPaperOrderTicketSheet(
          context: context,
          symbol: sym,
          side: nextSide,
          initialQuantity: quantity,
          contract: contract,
          onSymbolChanged: (s) {
            final next = s.trim().toUpperCase();
            if (next.isEmpty) return;
            setState(() => _symbol = next);
          },
          onSideChanged: (s) => setState(() => _side = s),
          onOrderPlaced: _onOrderPlaced,
        );
      });
      return;
    }

    setState(() {
      _symbol = sym;
      _side = nextSide;
      _ticketInitialQty = quantity;
      _ticketContract = contract;
      _orderOpen = true;
      if (_ticketOffset == Offset.zero && _deskSize != Size.zero) {
        _placement = _TicketPlacement.floatTopRight;
        _ticketOffset = _snapTopRight(_deskSize);
      } else if (_deskSize != Size.zero &&
          _placement == _TicketPlacement.floatTopRight) {
        _ticketOffset = _snapTopRight(_deskSize);
      }
    });
  }

  PaperOrderContract _optionContract(FnoOrderSelection selection) =>
      PaperOrderContract.option(
        instrumentKey: selection.instrumentKey,
        initialPrice: selection.ltp,
        initialChange: selection.change,
        initialChangePercent: selection.changePercent,
        underlyingLtp: selection.underlyingLtp,
        underlying: selection.underlying,
        expiry: selection.expiry,
        strike: selection.strike.toString(),
        optionType: selection.optionType,
        lotSize: selection.lotSize,
      );

  void _fnoBuy(FnoOrderSelection selection) => _buySell(
        selection.instrumentKey,
        'BUY',
        quantity: '1',
        contract: _optionContract(selection),
      );

  void _fnoSell(FnoOrderSelection selection) => _buySell(
        selection.instrumentKey,
        'SELL',
        quantity: '1',
        contract: _optionContract(selection),
      );

  PaperOrderContract? _futureContract(Map<String, dynamic> contract) {
    final key = (contract['instrument_key'] ?? contract['instrumentKey'])
        ?.toString()
        .trim();
    final underlying = (_fnoUnderlying ?? '').trim();
    final expiryValue = contract['expiry_ms'] ?? contract['expiry'];
    String? expiry;
    if (expiryValue is num && expiryValue > 0) {
      expiry = DateTime.fromMillisecondsSinceEpoch(
        expiryValue.toInt(),
        isUtc: true,
      ).toIso8601String().substring(0, 10);
    } else if (expiryValue != null) {
      expiry = expiryValue.toString().trim();
    }
    final lotRaw = contract['lot_size'] ?? contract['lotSize'];
    final lotSize = lotRaw is num ? lotRaw.toInt() : int.tryParse('$lotRaw');
    if (key == null ||
        key.isEmpty ||
        underlying.isEmpty ||
        expiry == null ||
        expiry.isEmpty ||
        lotSize == null ||
        lotSize < 1) {
      return null;
    }
    return PaperOrderContract.future(
      instrumentKey: key,
      underlying: underlying,
      expiry: expiry,
      lotSize: lotSize,
    );
  }

  void _futureBuy(Map<String, dynamic> contract) {
    final orderContract = _futureContract(contract);
    if (orderContract == null) return;
    _buySell(
      orderContract.instrumentKey!,
      'BUY',
      quantity: '1',
      contract: orderContract,
    );
  }

  void _futureSell(Map<String, dynamic> contract) {
    final orderContract = _futureContract(contract);
    if (orderContract == null) return;
    _buySell(
      orderContract.instrumentKey!,
      'SELL',
      quantity: '1',
      contract: orderContract,
    );
  }

  void _openFutureFromWatchlist(WatchlistStock stock, String side) {
    final underlying =
        (stock.underlyingSymbol ?? stock.symbol).trim().toUpperCase();
    if (underlying.isEmpty) return;
    final normalizedSide = side.toUpperCase() == 'SELL' ? 'SELL' : 'BUY';
    final key = stock.instrumentKey?.trim();
    final expiry = stock.expiry?.trim();
    final lotSize = stock.lotSize;
    final initialContract = <String, dynamic>{
      if (key != null && key.isNotEmpty) 'instrument_key': key,
      'trading_symbol': stock.symbol,
      if (expiry != null && expiry.isNotEmpty) 'expiry': expiry,
      if (lotSize != null && lotSize > 0) 'lot_size': lotSize,
      'ltp': stock.ltp,
    };
    _openFno(
      underlying,
      orderSide: normalizedSide,
      initialTabIndex: 1,
      initialFutureContract: initialContract,
    );

    if (key == null ||
        key.isEmpty ||
        expiry == null ||
        expiry.isEmpty ||
        lotSize == null ||
        lotSize < 1) {
      return;
    }

    final contract = PaperOrderContract.future(
      instrumentKey: key,
      initialPrice: stock.ltp,
      underlying: underlying,
      expiry: expiry,
      lotSize: lotSize,
    );
    _buySell(
      key,
      normalizedSide,
      quantity: '1',
      contract: contract,
    );
  }

  void _reorderOrder(OmsOrder order) {
    _buySell(order.symbol, order.side, quantity: order.quantity);
  }

  void _closeOrderPopup() {
    setState(() => _orderOpen = false);
  }

  void _cycleFloat() {
    if (!_orderOpen || !_hasSymbol) return;
    setState(() {
      switch (_placement) {
        case _TicketPlacement.floatTopRight:
          _placement = _TicketPlacement.floatBottomNearWatchlist;
          _ticketOffset = _snapBottomNearWatchlist(_deskSize);
        case _TicketPlacement.floatBottomNearWatchlist:
          _placement = _TicketPlacement.floatTopRight;
          _ticketOffset = _snapTopRight(_deskSize);
        case _TicketPlacement.free:
          _placement = _TicketPlacement.floatTopRight;
          _ticketOffset = _snapTopRight(_deskSize);
      }
    });
  }

  Offset _snapTopRight(Size size) {
    if (size.width <= 0 || size.height <= 0) return const Offset(12, 12);
    return Offset(
      (size.width - _ticketWidth - 12).clamp(0, size.width),
      12,
    );
  }

  Offset _snapBottomNearWatchlist(Size size) {
    if (size.width <= 0 || size.height <= 0) return const Offset(12, 12);
    const ticketApproxHeight = 520.0;
    final left = 12.0;
    final top =
        (size.height - ticketApproxHeight - 12).clamp(12.0, size.height);
    return Offset(left.clamp(0, _watchlistWidth), top);
  }

  Offset _clampOffset(Offset raw, Size size) {
    if (size.width <= 0 || size.height <= 0) return raw;
    const minVisible = 48.0;
    final maxX = (size.width - minVisible).clamp(0.0, size.width);
    final maxY = (size.height - minVisible).clamp(0.0, size.height);
    return Offset(
      raw.dx.clamp(0.0, maxX),
      raw.dy.clamp(0.0, maxY),
    );
  }

  void _onHeaderDragUpdate(DragUpdateDetails details) {
    setState(() {
      _placement = _TicketPlacement.free;
      _ticketOffset = _clampOffset(_ticketOffset + details.delta, _deskSize);
    });
  }

  void _onOrderPlaced() {
    setState(() {
      _midTab = _MidTab.orders;
      _narrowShowDesk = true;
    });
    _narrowTabs.currentState?.showDesk();
  }

  void _openPositionsDesk() {
    setState(() {
      _midTab = _MidTab.positions;
      _narrowShowDesk = true;
    });
    _narrowTabs.currentState?.showDesk();
  }

  Widget _ticket({required bool floating}) {
    return PaperOrderTicket(
      symbol: _symbol,
      side: _side,
      initialQuantity: _ticketInitialQty,
      contract: _ticketContract,
      onSymbolChanged: (s) {
        final sym = s.trim().toUpperCase();
        if (sym.isEmpty) return;
        setState(() => _symbol = sym);
      },
      onSideChanged: (s) => setState(() => _side = s),
      onOrderPlaced: _onOrderPlaced,
      floating: floating,
      onToggleFloat: floating ? _cycleFloat : null,
      onCloseFloat: floating ? _closeOrderPopup : null,
      onHeaderDragUpdate: floating ? _onHeaderDragUpdate : null,
    );
  }

  Widget _framed(Widget child) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: context.colors.divider),
        borderRadius: BorderRadius.circular(8),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: child,
      ),
    );
  }

  Widget _midPane(BuildContext context, {VoidCallback? onBack}) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: colors.surface,
          child: Row(
            children: [
              if (onBack != null)
                IconButton(
                  tooltip: 'Back to watchlist',
                  onPressed: onBack,
                  icon: const Icon(Icons.arrow_back),
                  visualDensity: VisualDensity.compact,
                ),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final t in <(_MidTab, String)>[
                        if (_hasOverviewTarget) (_MidTab.overview, 'Overview'),
                        (_MidTab.orders, 'Orders'),
                        (_MidTab.positions, 'Positions'),
                      ])
                        _MidTabChip(
                          label: t.$2,
                          selected: _midTab == t.$1,
                          onTap: () => setState(() => _midTab = t.$1),
                          onClose:
                              t.$1 == _MidTab.overview ? _closeOverview : null,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: colors.divider),
        Expanded(child: _midBody(context)),
      ],
    );
  }

  Widget _midBody(BuildContext context) {
    switch (_midTab) {
      case _MidTab.overview:
        if (_fnoUnderlying != null) {
          return FoPage(
            key: ValueKey('paper-fno-$_fnoUnderlying-$_fnoInitialTabIndex'),
            initialSymbol: _fnoUnderlying,
            initialTabIndex: _fnoInitialTabIndex,
            initialFutureContract: _fnoInitialFutureContract,
            embed: true,
            showFullPageInEmbed: true,
            paperOrderSide: _fnoOrderSide,
            fallbackChange: _fnoFallbackChange,
            fallbackChangePercent: _fnoFallbackChangePercent,
            mobileHeaderFooter: PaperFnoMobileDepthPanel(
              symbol: _fnoUnderlying!,
            ),
            onFnoBuy: _fnoBuy,
            onFnoSell: _fnoSell,
            onFutureBuy: _futureBuy,
            onFutureSell: _futureSell,
          );
        }
        if (!_hasSymbol) {
          return PaperOrdersPane(onReorder: _reorderOrder);
        }
        return PaperAnalyserPane(symbol: _symbol);
      case _MidTab.orders:
        return PaperOrdersPane(onReorder: _reorderOrder);
      case _MidTab.positions:
        return const PaperPositionsPnlPane();
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<PaperOmsCubit, PaperOmsState>(
      listenWhen: (p, c) => c.toast != null && c.toast != p.toast,
      listener: (context, state) {
        final toast = state.toast;
        if (toast == null) return;
        AmTopNotificationBanner.show(
          context,
          message: toast,
          type: state.error != null
              ? AmNotificationType.error
              : AmNotificationType.info,
        );
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= _wideBreakpoint;
          if (!wide) {
            return _NarrowDeskBody(
              key: _narrowTabs,
              symbol: _symbol,
              hasSymbol: _hasSymbol,
              midTab: _midTab,
              showDesk: _narrowShowDesk,
              onShowDeskChanged: (v) => setState(() => _narrowShowDesk = v),
              onOpenPositions: _openPositionsDesk,
              onSelectSymbol: _selectSymbol,
              onBuySell: _buySell,
              onOpenFundamentals: _openFundamentalAnalysis,
              onFnoSelected: _openFno,
              onOpenFno: _openFno,
              onFnoQuoteSelected: _onFnoQuoteSelected,
              onFnoTradeRequested: (symbol, side) =>
                  _openFno(symbol, orderSide: side),
              onFnoFutureTradeRequested: _openFutureFromWatchlist,
              midTabBar: (ctx) => _midPane(
                ctx,
                onBack: () => setState(() => _narrowShowDesk = false),
              ),
            );
          }

          return Column(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: LayoutBuilder(
                    builder: (context, deskConstraints) {
                      final deskSize = Size(
                        deskConstraints.maxWidth,
                        deskConstraints.maxHeight,
                      );
                      if (deskSize != _deskSize) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (!mounted) return;
                          setState(() {
                            _deskSize = deskSize;
                            if (!_orderOpen) return;
                            if (_placement == _TicketPlacement.floatTopRight) {
                              _ticketOffset = _snapTopRight(deskSize);
                            } else if (_placement ==
                                _TicketPlacement.floatBottomNearWatchlist) {
                              _ticketOffset =
                                  _snapBottomNearWatchlist(deskSize);
                            } else if (_placement == _TicketPlacement.free) {
                              _ticketOffset =
                                  _clampOffset(_ticketOffset, deskSize);
                            }
                          });
                        });
                      }

                      return Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SizedBox(
                                width: _watchlistWidth,
                                child: _framed(
                                  PaperWatchlistPane(
                                    selectedSymbol: _symbol,
                                    onSelectSymbol: _selectSymbol,
                                    onBuySell: _buySell,
                                    onFnoSelected: _openFno,
                                    onOpenFno: _openFno,
                                    onFnoQuoteSelected: _onFnoQuoteSelected,
                                    onFnoTradeRequested: (symbol, side) =>
                                        _openFno(symbol, orderSide: side),
                                    onFnoFutureTradeRequested:
                                        _openFutureFromWatchlist,
                                    onOpenFundamentals:
                                        _openFundamentalAnalysis,
                                    showSearch: false,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 6,
                                child: Center(
                                  child: Container(
                                    width: 2,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      color: context.colors.divider,
                                      borderRadius: BorderRadius.circular(1),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: _framed(_midPane(context)),
                              ),
                            ],
                          ),
                          if (_orderOpen && _hasSymbol)
                            Positioned(
                              left: _ticketOffset.dx,
                              top: _ticketOffset.dy,
                              width: _ticketWidth,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxHeight: (deskSize.height * 0.92)
                                      .clamp(320.0, deskSize.height),
                                ),
                                child: Material(
                                  elevation: 12,
                                  borderRadius: BorderRadius.circular(10),
                                  clipBehavior: Clip.antiAlias,
                                  color: context.colors.scaffoldBackground,
                                  child: _ticket(floating: true),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

enum _NarrowSurface { watchlist }

/// Narrow: Watchlist | Positions always reachable; desk mid-pane opens for FA/orders.
class _NarrowDeskBody extends StatefulWidget {
  const _NarrowDeskBody({
    super.key,
    required this.symbol,
    required this.hasSymbol,
    required this.midTab,
    required this.showDesk,
    required this.onShowDeskChanged,
    required this.onOpenPositions,
    required this.onSelectSymbol,
    required this.onBuySell,
    required this.onOpenFundamentals,
    required this.onFnoSelected,
    this.onOpenFno,
    this.onFnoQuoteSelected,
    required this.onFnoTradeRequested,
    this.onFnoFutureTradeRequested,
    required this.midTabBar,
  });

  final String symbol;
  final bool hasSymbol;
  final _MidTab midTab;
  final bool showDesk;
  final ValueChanged<bool> onShowDeskChanged;
  final VoidCallback onOpenPositions;
  final ValueChanged<String> onSelectSymbol;
  final void Function(String symbol, String side) onBuySell;
  final ValueChanged<String> onOpenFundamentals;
  final ValueChanged<String> onFnoSelected;
  final ValueChanged<String>? onOpenFno;
  final void Function(String symbol, double? change, double? changePercent)?
      onFnoQuoteSelected;
  final void Function(String symbol, String side) onFnoTradeRequested;
  final void Function(WatchlistStock stock, String side)?
      onFnoFutureTradeRequested;
  final Widget Function(BuildContext context) midTabBar;

  @override
  State<_NarrowDeskBody> createState() => _NarrowDeskBodyState();
}

class _NarrowDeskBodyState extends State<_NarrowDeskBody> {
  _NarrowSurface _surface = _NarrowSurface.watchlist;

  void showDesk() {
    widget.onShowDeskChanged(true);
  }

  @override
  Widget build(BuildContext context) {
    final showOverview = widget.midTab == _MidTab.overview;
    final colors = context.colors;
    final accent = ModuleColors.market;

    Widget body;
    if (widget.showDesk) {
      body = widget.midTabBar(context);
    } else {
      body = PaperWatchlistPane(
        selectedSymbol: widget.symbol,
        onSelectSymbol: widget.onSelectSymbol,
        onBuySell: widget.onBuySell,
        onFnoSelected: widget.onFnoSelected,
        onOpenFno: widget.onOpenFno,
        onFnoQuoteSelected: widget.onFnoQuoteSelected,
        onFnoTradeRequested: widget.onFnoTradeRequested,
        onFnoFutureTradeRequested: widget.onFnoFutureTradeRequested,
        onOpenFundamentals: widget.onOpenFundamentals,
        compactChrome: true,
        showSearch: false,
      );
    }

    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              body,
              if (widget.hasSymbol)
                Offstage(
                  offstage: true,
                  child: TickerMode(
                    enabled: !showOverview || !widget.showDesk,
                    child: SizedBox(
                      width: MediaQuery.sizeOf(context).width,
                      height: MediaQuery.sizeOf(context).height,
                      child: PaperAnalyserPane(symbol: widget.symbol),
                    ),
                  ),
                ),
            ],
          ),
        ),
        _PaperWatchlistBottomClearance(
          // Keep the Paper sub-navigation mounted while the desk tabs are
          // open, so users can always return to the watchlist.
          enabled: true,
          child: Material(
            color: colors.surface,
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: _NarrowSurfaceChip(
                      label: 'Watchlist',
                      selected: !widget.showDesk &&
                          _surface == _NarrowSurface.watchlist,
                      accent: accent,
                      onTap: () => setState(() {
                        _surface = _NarrowSurface.watchlist;
                        widget.onShowDeskChanged(false);
                      }),
                    ),
                  ),
                  Expanded(
                    child: _NarrowSurfaceChip(
                      label: 'Positions',
                      selected:
                          widget.showDesk && widget.midTab == _MidTab.positions,
                      accent: accent,
                      onTap: widget.onOpenPositions,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PaperWatchlistBottomClearance extends StatelessWidget {
  const _PaperWatchlistBottomClearance({
    required this.enabled,
    required this.child,
  });

  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final nav = enabled ? GlobalBottomNavScope.maybeOf(context) : null;
    if (nav == null || nav.animation == null) return child;

    return AnimatedBuilder(
      animation: Listenable.merge([nav.animation, nav.searchOpen]),
      builder: (context, _) => AnimatedPadding(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: EdgeInsets.only(bottom: nav.visibleHeight),
        child: child,
      ),
    );
  }
}

class _NarrowSurfaceChip extends StatelessWidget {
  const _NarrowSurfaceChip({
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: colors.divider),
            bottom: BorderSide(
              color: selected ? accent : Colors.transparent,
              width: 2.5,
            ),
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? accent : colors.textSecondary,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

class _MidTabChip extends StatelessWidget {
  const _MidTabChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.onClose,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // Paper lives under Market — match sidebar / Equity Insider cyan.
    final accent = ModuleColorProvider.maybeOf(context) ?? ModuleColors.market;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? accent : colors.surface.withValues(alpha: 0),
              width: 2.5,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: selected ? accent : colors.textSecondary,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
            ),
            if (onClose != null) ...[
              const SizedBox(width: 6),
              InkWell(
                onTap: onClose,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(
                    Icons.close,
                    size: 14,
                    color: selected ? accent : colors.textSecondary,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

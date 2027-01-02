import 'dart:async';

import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../data/paper_market_client.dart';
import '../../../data/quote_models.dart';
import '../../paper_oms_cubit.dart';
import '../../../data/oms_models.dart';

class OrderTicketController extends ChangeNotifier {
  static const _favoritePrefKey = 'paper_order_type_favorite';
  static const _istOffset = Duration(hours: 5, minutes: 30);

  /// Indian equity market hours (including pre-open): Mon–Fri, 09:00–15:30 IST.
  @visibleForTesting
  static bool isWithinIndianMarketHours([DateTime? now]) {
    final ist = (now ?? DateTime.now()).toUtc().add(_istOffset);
    if (ist.weekday == DateTime.saturday || ist.weekday == DateTime.sunday) {
      return false;
    }
    final minutes = ist.hour * 60 + ist.minute;
    const openMinutes = 9 * 60; // 09:00 IST
    const closeMinutes = 15 * 60 + 30; // 15:30 IST
    return minutes >= openMinutes && minutes < closeMinutes;
  }

  OrderTicketController() {
    qty.addListener(_onQuantityChanged);
  }

  final _client = PaperMarketClient();
  final qty = TextEditingController(text: '1');
  final limit = TextEditingController();
  final target = TextEditingController();
  final stop = TextEditingController();
  final trail = TextEditingController(text: '5');
  final trigger = TextEditingController();

  String side = 'BUY';
  String orderType = 'MARKET';
  String entryType = 'LIMIT';
  String productMode = 'Investing';
  String exchange = 'NSE';
  bool useLimit = true;
  bool useTarget = true;
  bool useStop = true;
  bool showTrigger = false;
  bool bookProfitsOpen = true;
  bool lockQuantity = false;
  bool quoteLoading = false;
  bool localSubmitting = false;
  QuoteDetail? quote;
  String displayName = '';

  ValueChanged<String>? onSideChanged;
  VoidCallback? onOrderPlaced;

  String _lastSyncedSymbol = '';
  bool _disposed = false;
  bool _favoriteLoaded = false;
  OmsOrder? editOrder;
  PaperOrderContract? contract;
  double? availableBalance;
  double? heldEquityQty;

  static const _indexUnderlyings = {
    'NIFTY',
    'BANKNIFTY',
    'NIFTYBANK',
    'FINNIFTY',
    'MIDCPNIFTY',
  };

  bool get isDerivative => contract != null;
  String get ticketDisplayName {
    final selectedContract = contract;
    if (selectedContract == null) return displayName;

    final parsedExpiry = DateTime.tryParse(selectedContract.expiry);
    final expiryLabel = parsedExpiry != null
        ? DateFormat('d MMM').format(parsedExpiry)
        : selectedContract.expiry;
    final underlyingSymbol = selectedContract.underlying.trim().toUpperCase();
    final underlying = switch (underlyingSymbol) {
      'NIFTY' => 'NIFTY 50',
      'BANKNIFTY' || 'NIFTYBANK' => 'NIFTY BANK',
      'FINNIFTY' => 'NIFTY FIN',
      'MIDCPNIFTY' => 'NIFTY MIDCAP',
      _ => underlyingSymbol,
    };
    if (selectedContract.instrumentType == 'OPTION') {
      final parsedStrike = double.tryParse(selectedContract.strike ?? '');
      final strike =
          parsedStrike != null && parsedStrike == parsedStrike.roundToDouble()
              ? parsedStrike.toInt().toString()
              : selectedContract.strike ?? '';
      final optionSide =
          selectedContract.optionType?.toUpperCase() == 'PE' ? 'Put' : 'Call';
      return '$underlying $expiryLabel $strike $optionSide'.trim();
    }
    return '$underlying $expiryLabel Future'.trim();
  }

  String? get underlyingSpotLabel {
    final spot = contract?.underlyingLtp ?? 0;
    if (spot <= 0) return null;
    return 'Spot ₹${NumberFormat('#,##0.00').format(spot)}';
  }

  String? get optionSideLabel => switch (contract?.optionType?.toUpperCase()) {
        'CE' => 'CALL · CE',
        'PE' => 'PUT · PE',
        _ => null,
      };
  int get contractLotSize => contract?.lotSize ?? 1;
  int get lotCount => int.tryParse(qty.text.trim()) ?? 0;
  int get totalUnits =>
      lotCount < 1 ? 0 : (isDerivative ? lotCount * contractLotSize : lotCount);
  double get effectiveOrderPrice {
    final usesLimit = orderType == 'LIMIT' ||
        (orderType == 'SUPER' && useLimit && entryType == 'LIMIT');
    if (usesLimit) {
      final parsed = double.tryParse(limit.text.trim());
      if (parsed != null && parsed > 0) return parsed;
    }
    return quote?.ltp ?? 0;
  }

  double get estimatedPremium => (quote?.ltp ?? 0) * contractLotSize * lotCount;
  bool get isDerivativeSell => isDerivative && side == 'SELL';
  bool get isEquitySellOverHeld {
    if (isDerivative || side != 'SELL') return false;
    final held = heldEquityQty;
    if (held == null || held <= 0) return false;
    return lotCount > held;
  }
  double get requiredCash => effectiveOrderPrice * totalUnits;
  double get _marginRate {
    final underlying = contract?.underlying.trim().toUpperCase() ?? '';
    // Phase 1 paper margin: 10% SPAN + 2% exposure for index, 15% + 5% for stock.
    return _indexUnderlyings.contains(underlying) ? 0.12 : 0.20;
  }

  double get requiredMargin {
    if (!isDerivativeSell || totalUnits <= 0) return 0;
    final underlyingSpot = contract?.underlyingLtp ?? 0;
    final spot = underlyingSpot > 0 ? underlyingSpot : (quote?.ltp ?? 0);
    return spot * totalUnits * _marginRate;
  }

  double get premiumCredit =>
      isDerivativeSell ? effectiveOrderPrice * totalUnits : 0;
  double get requiredAmount =>
      isDerivativeSell ? requiredMargin : (side == 'BUY' ? requiredCash : 0);

  double shortfallFor(double? available) {
    if (available == null) return 0;
    final diff = requiredAmount - available;
    return diff > 0 ? diff : 0;
  }

  bool hasInsufficientBalance(double? available) =>
      shortfallFor(available) > 0;

  String? get omsQuantity {
    final parsed = int.tryParse(qty.text.trim());
    if (parsed == null || parsed < 1) return null;
    return '${isDerivative ? parsed * contractLotSize : parsed}';
  }

  void _onQuantityChanged() {
    if (!_disposed) notifyListeners();
  }

  String get ctaLabel {
    final isBuy = side == 'BUY';
    if (orderType == 'MARKET') {
      return isBuy ? 'Buy at market' : 'Sell at market';
    }
    return isBuy ? 'Place buy' : 'Place sell';
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void init({
    required bool compact,
    required String side,
    required String symbol,
    String? initialQuantity,
    PaperOrderContract? contract,
    bool lockQuantity = false,
  }) {
    _lastSyncedSymbol = symbol.trim().toUpperCase();
    this.side = side.toUpperCase() == 'SELL' ? 'SELL' : 'BUY';
    displayName = symbol;
    this.contract = contract;
    this.lockQuantity = lockQuantity;
    bookProfitsOpen = !compact;
    orderType = 'MARKET';
    if (compact) {
      useLimit = false;
      entryType = 'MARKET';
    }
    if (initialQuantity != null && initialQuantity.trim().isNotEmpty) {
      qty.text = initialQuantity.trim();
    }
    if (symbol.trim().isNotEmpty) {
      loadQuote(symbol);
    }
  }

  void initEdit({required OmsOrder order, required bool compact}) {
    editOrder = order;
    _lastSyncedSymbol = order.symbol.toUpperCase();
    side = order.side;
    displayName = order.symbol;
    orderType = order.orderType;
    qty.text = order.quantity;
    limit.text = order.limitPrice ?? '';
    if (order.orderType == 'SUPER') {
      useLimit =
          order.limitPrice != null && order.limitPrice!.trim().isNotEmpty;
      entryType = useLimit ? 'LIMIT' : 'MARKET';
    }
    bookProfitsOpen = !compact;
    loadQuote(order.symbol);
  }

  Future<void> loadFavorite(BuildContext context) async {
    if (_favoriteLoaded || _disposed) return;
    _favoriteLoaded = true;
    var fav = 'MARKET';
    try {
      final local = await SharedPreferences.getInstance();
      fav = (local.getString(_favoritePrefKey) ?? fav).toUpperCase();
    } catch (_) {}
    if (!context.mounted || _disposed) return;
    try {
      final remote = context
          .read<PaperOmsCubit>()
          .state
          .orderTypeFavorite
          .trim()
          .toUpperCase();
      if (remote.isNotEmpty) fav = remote;
    } catch (_) {}
    if (_disposed) return;
    orderType = fav;
    if (orderType == 'SUPER') {
      useLimit = true;
      entryType = 'LIMIT';
    } else if (orderType == 'MARKET') {
      useLimit = false;
      entryType = 'MARKET';
    }
    notifyListeners();
  }

  void syncFromWidget({
    required String symbol,
    required String side,
    PaperOrderContract? contract,
    String? initialQuantity,
  }) {
    final sym = symbol.trim().toUpperCase();
    if (sym.isNotEmpty && sym != _lastSyncedSymbol) {
      _lastSyncedSymbol = sym;
      loadQuote(symbol);
    }
    final oldContract = this.contract;
    if (oldContract?.instrumentKey != contract?.instrumentKey ||
        oldContract?.instrumentType != contract?.instrumentType ||
        oldContract?.optionType != contract?.optionType) {
      this.contract = contract;
      qty.text = initialQuantity?.trim().isNotEmpty == true
          ? initialQuantity!.trim()
          : '1';
      limit.clear();
      seedPricesFromLtp(force: true);
      notifyListeners();
    }
    final next = side.toUpperCase() == 'SELL' ? 'SELL' : 'BUY';
    if (next != this.side) {
      this.side = next;
      notifyListeners();
    }
  }

  void disposeControllers() {
    qty.removeListener(_onQuantityChanged);
    qty.dispose();
    limit.dispose();
    target.dispose();
    stop.dispose();
    trail.dispose();
    trigger.dispose();
  }

  Future<void> loadQuote(String symbol) async {
    final sym = symbol.trim().toUpperCase();
    if (sym.isEmpty) return;
    quoteLoading = true;
    displayName = sym;
    notifyListeners();
    final detail = await _client.fetchQuoteDetail(
      sym,
      name: displayName,
      exchange: exchange,
      forceRefresh: false,
    );
    if (_disposed) return;
    final chainPrice = contract?.initialPrice ?? 0;
    final quoteLtp = detail != null && detail.ltp > 0 ? detail.ltp : chainPrice;
    final initialChange = contract?.initialChange ?? 0;
    final initialChangePct = contract?.initialChangePercent ?? 0;
    final previousClose = detail?.previousClose;
    final quoteChange = previousClose != null && previousClose > 0
        ? quoteLtp - previousClose
        : initialChange;
    final quoteChangePct = previousClose != null && previousClose > 0
        ? quoteChange / previousClose * 100
        : initialChangePct;
    quote = detail != null && detail.ltp > 0
        ? QuoteDetail(
            symbol: detail.symbol,
            name: detail.name,
            exchange: detail.exchange,
            ltp: detail.ltp,
            change: quoteChange,
            changePercent: quoteChangePct,
            open: detail.open,
            high: detail.high,
            low: detail.low,
            previousClose: detail.previousClose,
            volume: detail.volume,
            marketDepthLive: detail.marketDepthLive,
            quoteTimestamp: detail.quoteTimestamp,
            quoteTradeDate: detail.quoteTradeDate,
            buyDepth: detail.buyDepth,
            sellDepth: detail.sellDepth,
          )
        : chainPrice > 0
            ? QuoteDetail(
                symbol: sym,
                name: displayName,
                exchange: 'NSE',
                ltp: chainPrice,
                change: quoteChange,
                changePercent: quoteChangePct,
                previousClose: previousClose,
                buyDepth: const [],
                sellDepth: const [],
              )
            : detail;
    quoteLoading = false;
    if (detail?.name != null && detail!.name!.isNotEmpty) {
      displayName = detail.name!;
    }
    exchange = 'NSE';
    seedPricesFromLtp(force: true);
    notifyListeners();
  }

  void seedPricesFromLtp({required bool force}) {
    final ltp = quote?.ltp ?? 0;
    if (ltp <= 0) return;
    final fmt = ltp.toStringAsFixed(2);
    if (force || limit.text.trim().isEmpty) limit.text = fmt;
    if (force || target.text.trim().isEmpty) {
      target.text = (ltp * 1.025).toStringAsFixed(2);
    }
    if (force || stop.text.trim().isEmpty) {
      stop.text = (ltp * 0.975).toStringAsFixed(2);
    }
  }

  void setSide(String nextSide) {
    side = nextSide;
    onSideChanged?.call(nextSide);
    notifyListeners();
  }

  void setOrderType(String type, {BuildContext? context}) {
    orderType = type;
    if (type == 'SUPER') {
      useLimit = true;
      entryType = 'LIMIT';
      seedPricesFromLtp(force: false);
    } else if (type == 'LIMIT') {
      seedPricesFromLtp(force: false);
    } else if (type == 'MARKET') {
      useLimit = false;
      entryType = 'MARKET';
    }
    notifyListeners();
    unawaited(_persistFavorite(type, context: context));
  }

  Future<void> _persistFavorite(String type, {BuildContext? context}) async {
    try {
      final local = await SharedPreferences.getInstance();
      await local.setString(_favoritePrefKey, type);
    } catch (_) {}
    if (context == null || !context.mounted) return;
    try {
      await context.read<PaperOmsCubit>().saveOrderTypeFavorite(type);
    } catch (_) {}
  }

  void bump(TextEditingController c, double delta) {
    final cur = double.tryParse(c.text.trim()) ?? 0;
    c.text = (cur + delta).clamp(0.0, 1e9).toStringAsFixed(2);
    notifyListeners();
  }

  void bumpQty(int delta) {
    if (lockQuantity) return;
    final cur = int.tryParse(qty.text.trim()) ?? 1;
    qty.text = '${(cur + delta).clamp(1, 1000000)}';
    notifyListeners();
  }

  void setExchange(String ex) {
    exchange = ex;
    notifyListeners();
  }

  void setProductMode(String mode) {
    productMode = mode;
    notifyListeners();
  }

  void setUseLimit(bool v) {
    useLimit = v;
    entryType = v ? 'LIMIT' : 'MARKET';
    notifyListeners();
  }

  void setUseTarget(bool v) {
    useTarget = v;
    notifyListeners();
  }

  void setUseStop(bool v) {
    useStop = v;
    notifyListeners();
  }

  void toggleShowTrigger() {
    showTrigger = !showTrigger;
    notifyListeners();
  }

  void setShowTrigger(bool v) {
    showTrigger = v;
    notifyListeners();
  }

  void toggleBookProfitsOpen() {
    bookProfitsOpen = !bookProfitsOpen;
    notifyListeners();
  }

  Future<void> submit(
    BuildContext context, {
    required String symbol,
    double? availableBalance,
  }) async {
    final sym = symbol.trim().toUpperCase();
    final submittedQuantity = omsQuantity;
    if (sym.isEmpty || submittedQuantity == null) {
      AmTopNotificationBanner.show(
        context,
        type: AmNotificationType.warning,
        message: isDerivative
            ? 'Enter a whole number of lots'
            : 'Select a symbol and enter quantity',
      );
      return;
    }
    if ((orderType == 'MARKET' || orderType == 'LIMIT') &&
        !isWithinIndianMarketHours()) {
      final typeLabel = orderType == 'LIMIT' ? 'Limit' : 'Market';
      AmTopNotificationBanner.show(
        context,
        type: AmNotificationType.warning,
        message:
            'Market is closed. $typeLabel orders are allowed Mon–Fri, 9:00 AM – 3:30 PM IST.',
      );
      return;
    }
    if (localSubmitting) return;

    localSubmitting = true;
    notifyListeners();
    try {
      var ltp = quote?.ltp ?? 0;
      if (ltp <= 0) {
        // A zero watchlist value can be a cache miss. Ask Market Data to recover
        // a current quote before rejecting a paper order for lack of a price.
        ltp = await _client.fetchLiveLtp(sym, forceRefresh: true);
        if (!context.mounted) return;
        if (ltp > 0) {
          quote = QuoteDetail(
            symbol: sym,
            name: displayName,
            exchange: quote?.exchange ?? 'NSE',
            ltp: ltp,
            change: quote?.change ?? 0,
            changePercent: quote?.changePercent ?? 0,
            open: quote?.open,
            high: quote?.high,
            low: quote?.low,
            previousClose: quote?.previousClose,
            volume: quote?.volume,
            buyDepth: quote?.buyDepth ?? const [],
            sellDepth: quote?.sellDepth ?? const [],
          );
          notifyListeners();
        }
      }
      if (ltp <= 0) {
        AmTopNotificationBanner.show(
          context,
          type: AmNotificationType.error,
          message: 'Live quote unavailable — try again',
        );
        return;
      }

      final needsLimit = orderType == 'LIMIT' ||
          (orderType == 'SUPER' && useLimit && entryType == 'LIMIT');
      String? targetPrice;
      String? stopLoss;
      if (orderType == 'SUPER') {
        if (useTarget && target.text.trim().isNotEmpty) {
          targetPrice = target.text.trim();
        }
        if (useStop && stop.text.trim().isNotEmpty) {
          stopLoss = stop.text.trim();
        }
        if (targetPrice == null && stopLoss == null) {
          AmTopNotificationBanner.show(
            context,
            type: AmNotificationType.warning,
            message: 'Enable Target and/or Stop Loss for SUPER',
          );
          return;
        }
      }

      if (editOrder != null) {
        final order = await context.read<PaperOmsCubit>().editOrder(
              order: editOrder!,
              limitPrice: needsLimit ? limit.text.trim() : null,
              quantity: qty.text.trim(),
            );
        if (order != null) onOrderPlaced?.call();
        return;
      }

      final available = availableBalance ?? this.availableBalance;
      if (available != null) {
        final fmt = NumberFormat('#,##0.00');
        if (side == 'BUY' && requiredCash > available) {
          AmTopNotificationBanner.show(
            context,
            type: AmNotificationType.error,
            message:
                'Insufficient balance — need ₹${fmt.format(requiredCash)}, available ₹${fmt.format(available)}',
          );
          return;
        }
        if (isDerivativeSell && requiredMargin > available) {
          AmTopNotificationBanner.show(
            context,
            type: AmNotificationType.error,
            message:
                'Insufficient margin — need ₹${fmt.format(requiredMargin)}, available ₹${fmt.format(available)}',
          );
          return;
        }
      }
      final order = await context.read<PaperOmsCubit>().placeOrder(
            symbol: sym,
            side: side,
            orderType: orderType,
            quantity: submittedQuantity,
            limitPrice: needsLimit ? limit.text.trim() : null,
            targetPrice: targetPrice,
            stopLoss: stopLoss,
            trailJump: orderType == 'TRAIL' ? trail.text.trim() : null,
            entryType:
                orderType == 'SUPER' ? (useLimit ? 'LIMIT' : 'MARKET') : null,
            triggerPrice: showTrigger && trigger.text.trim().isNotEmpty
                ? trigger.text.trim()
                : null,
            contract: contract,
          );
      if (order != null && !order.isRejected) {
        onOrderPlaced?.call();
      }
    } finally {
      localSubmitting = false;
      notifyListeners();
    }
  }
}

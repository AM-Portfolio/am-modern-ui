import 'price_update_model.dart';

/// STOMP destination for per-symbol price relay from am-gateway Kafka relay.
String stockTopicDestination(String symbol) => '/topic/stock/$symbol';

/// Maps gateway `/topic/stock/{symbol}` payload ([EquityPrice] JSON) to [QuoteChange].
QuoteChange quoteChangeFromEquityPriceJson(Map<String, dynamic> json) {
  final ohlcv = json['ohlcv'] as Map<String, dynamic>?;
  final lastPrice = _toDouble(json['lastPrice']);
  final previousClose = _toDouble(json['previousClose']);

  var change = _toDouble(json['change']);
  var changePercent = _toDouble(json['changePercent']);

  if (change == null &&
      lastPrice != null &&
      previousClose != null &&
      previousClose != 0) {
    change = _round2(lastPrice - previousClose);
  }
  if (changePercent == null &&
      change != null &&
      previousClose != null &&
      previousClose != 0) {
    changePercent = _round2((change / previousClose) * 100);
  }

  return QuoteChange(
    lastPrice: lastPrice,
    open: _toDouble(ohlcv?['open']),
    high: _toDouble(ohlcv?['high']),
    low: _toDouble(ohlcv?['low']),
    close: _toDouble(ohlcv?['close']),
    previousClose: previousClose,
    change: change,
    changePercent: changePercent,
    instrumentKey: json['instrumentKey']?.toString(),
    segment: json['segment']?.toString(),
    expiry: json['expiry']?.toString(),
    strike: _toDouble(json['strike']),
    optionType: json['optionType']?.toString(),
    oi: _toDouble(json['oi']),
    previousOi: _toDouble(json['previousOi']),
    volume: _toDouble(json['volume'] ?? json['vtt']),
    averagePrice: _toDouble(json['averagePrice'] ?? json['atp']),
    totalBuyQuantity: _toDouble(json['totalBuyQuantity'] ?? json['tbq']),
    totalSellQuantity: _toDouble(json['totalSellQuantity'] ?? json['tsq']),
    marketDepth: json['marketDepth'] is Map
        ? Map<String, dynamic>.from(json['marketDepth'] as Map)
        : null,
    greeks: json['greeks'] is Map
        ? Map<String, dynamic>.from(json['greeks'] as Map)
        : null,
    quoteTimestamp: json['quoteTimestamp']?.toString(),
    live: json['live'] is bool ? json['live'] as bool : null,
    source: json['source']?.toString(),
  );
}

double? _toDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString());
}

double _round2(double value) => (value * 100).roundToDouble() / 100;

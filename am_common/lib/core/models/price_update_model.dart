import 'package:json_annotation/json_annotation.dart';

part 'price_update_model.g.dart';

@JsonSerializable()
class MarketDataUpdate {
  final int? timestamp;
  final Map<String, QuoteChange>? quotes;

  MarketDataUpdate({this.timestamp, this.quotes});

  factory MarketDataUpdate.fromJson(Map<String, dynamic> json) =>
      _$MarketDataUpdateFromJson(json);

  Map<String, dynamic> toJson() => _$MarketDataUpdateToJson(this);
}

@JsonSerializable()
class QuoteChange {
  final double? lastPrice;
  final double? open;
  final double? high;
  final double? low;
  final double? close;
  final double? previousClose;
  final double? change;
  final double? changePercent;
  // Optional derivative metadata. Equity/index payloads remain unchanged.
  final String? instrumentKey;
  final String? segment;
  final String? expiry;
  final double? strike;
  final String? optionType;
  final double? oi;
  final double? previousOi;
  final double? volume;
  final double? averagePrice;
  final double? totalBuyQuantity;
  final double? totalSellQuantity;
  final Map<String, dynamic>? marketDepth;
  final Map<String, dynamic>? greeks;
  final String? quoteTimestamp;
  final bool? live;
  final String? source;

  QuoteChange({
    this.lastPrice,
    this.open,
    this.high,
    this.low,
    this.close,
    this.previousClose,
    this.change,
    this.changePercent,
    this.instrumentKey,
    this.segment,
    this.expiry,
    this.strike,
    this.optionType,
    this.oi,
    this.previousOi,
    this.volume,
    this.averagePrice,
    this.totalBuyQuantity,
    this.totalSellQuantity,
    this.marketDepth,
    this.greeks,
    this.quoteTimestamp,
    this.live,
    this.source,
  });

  factory QuoteChange.fromJson(Map<String, dynamic> json) =>
      _$QuoteChangeFromJson(json);

  Map<String, dynamic> toJson() => _$QuoteChangeToJson(this);
}

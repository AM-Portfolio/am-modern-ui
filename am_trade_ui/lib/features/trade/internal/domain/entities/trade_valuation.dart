import 'trade_controller_entities.dart';

class TradeValuation {
  const TradeValuation({
    required this.currentPrice,
    this.profitLoss,
    this.profitLossPercentage,
    this.todayProfitLoss,
    this.todayProfitLossPercentage,
    this.unrealizedBasis,
    this.quoteTimestamp,
    this.priceStale = false,
  });

  final double currentPrice;
  final double? profitLoss;
  final double? profitLossPercentage;
  final double? todayProfitLoss;
  final double? todayProfitLossPercentage;
  final String? unrealizedBasis;
  final DateTime? quoteTimestamp;
  final bool priceStale;

  TradeDetails applyTo(TradeDetails trade) => trade.copyWith(
        currentPrice: currentPrice,
        metrics: (trade.metrics ?? const TradeMetrics()).copyWith(
          profitLoss: profitLoss,
          profitLossPercentage: profitLossPercentage,
          todayProfitLoss: todayProfitLoss,
          todayProfitLossPercentage: todayProfitLossPercentage,
          unrealizedBasis: unrealizedBasis,
        ),
      );
}

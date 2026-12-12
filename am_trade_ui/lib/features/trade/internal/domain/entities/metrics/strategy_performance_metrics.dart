class StrategyPerformanceMetrics {
  final String strategyName;
  final double totalProfitLoss;
  final double winRate;
  final double sharpeRatio;
  final double? profitFactor;
  final double? expectancy;
  final double? maxDrawdown;

  StrategyPerformanceMetrics({
    required this.strategyName,
    required this.totalProfitLoss,
    required this.winRate,
    required this.sharpeRatio,
    this.profitFactor,
    this.expectancy,
    this.maxDrawdown,
  });
}

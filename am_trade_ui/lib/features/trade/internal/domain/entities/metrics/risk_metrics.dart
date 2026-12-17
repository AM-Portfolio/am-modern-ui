class RiskMetrics {
  final double maxDrawdown;
  final double? maxDrawdownPercentage;
  final double sharpeRatio;
  final double sortinoRatio;
  final double? calmarRatio;
  final double? valueAtRisk;
  final double probabilityOfRuin;
  final double? averagePositionSize;
  final double? largestPositionSize;
  final int? consecutiveLossesToRuin;

  RiskMetrics({
    required this.maxDrawdown,
    this.maxDrawdownPercentage,
    required this.sharpeRatio,
    required this.sortinoRatio,
    this.calmarRatio,
    this.valueAtRisk,
    required this.probabilityOfRuin,
    this.averagePositionSize,
    this.largestPositionSize,
    this.consecutiveLossesToRuin,
  });
}

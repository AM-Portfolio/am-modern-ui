import 'package:json_annotation/json_annotation.dart';

/// Types of metrics for trade analysis
@JsonEnum(fieldRename: FieldRename.screamingSnake)
enum MetricTypes {
  performance,
  risk,
  distribution,
  timing,
  pattern,
  strategy,
  profitLoss,
  winRate,
  riskReward,
  drawdown,
  sharpeRatio,
}

/// Extension for MetricTypes enum
extension MetricTypesExtension on MetricTypes {
  String get wireName {
    switch (this) {
      case MetricTypes.performance:
        return 'PERFORMANCE';
      case MetricTypes.risk:
        return 'RISK';
      case MetricTypes.distribution:
        return 'DISTRIBUTION';
      case MetricTypes.timing:
        return 'TIMING';
      case MetricTypes.pattern:
        return 'PATTERN';
      case MetricTypes.strategy:
        return 'STRATEGY';
      case MetricTypes.profitLoss:
        return 'PROFIT_LOSS';
      case MetricTypes.winRate:
        return 'WIN_RATE';
      case MetricTypes.riskReward:
        return 'RISK_REWARD';
      case MetricTypes.drawdown:
        return 'DRAWDOWN';
      case MetricTypes.sharpeRatio:
        return 'SHARPE_RATIO';
    }
  }

  String get displayName {
    switch (this) {
      case MetricTypes.performance:
        return 'Performance';
      case MetricTypes.risk:
        return 'Risk';
      case MetricTypes.distribution:
        return 'Distribution';
      case MetricTypes.timing:
        return 'Timing';
      case MetricTypes.pattern:
        return 'Pattern';
      case MetricTypes.strategy:
        return 'Strategy';
      case MetricTypes.profitLoss:
        return 'Profit/Loss';
      case MetricTypes.winRate:
        return 'Win Rate';
      case MetricTypes.riskReward:
        return 'Risk/Reward';
      case MetricTypes.drawdown:
        return 'Drawdown';
      case MetricTypes.sharpeRatio:
        return 'Sharpe Ratio';
    }
  }
}

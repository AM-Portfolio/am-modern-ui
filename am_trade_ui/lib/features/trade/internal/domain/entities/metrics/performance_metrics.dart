class PerformanceMetrics {
  final double? totalProfitLoss;
  final double? totalProfitLossPercentage;
  final double winRate;
  final double profitFactor;
  final double expectancy;
  final double annualizedReturn;
  final double? yearToDateReturn;
  final double averageWinningTrade;
  final double averageLosingTrade;
  final double largestWinningTrade;
  final double largestLosingTrade;
  final double winLossRatio;
  final double maxDrawdown;
  final int longestWinningStreak;
  final int longestLosingStreak;
  final double returnOnCapital;
  final double tradesPerDay;
  final double? returnStandardDeviation;
  final double? profitConsistency;
  final int? currentStreak;
  final String? bestDayDate;
  final String? worstDayDate;
  final double? bestDayProfit;
  final double? worstDayLoss;
  final double? averageHoldingTimeMinutes;
  final int? winningTradesCount;
  final int? losingTradesCount;
  final int? eligibleTradesCount;

  PerformanceMetrics({
    this.totalProfitLoss,
    this.totalProfitLossPercentage,
    required this.winRate,
    required this.profitFactor,
    required this.expectancy,
    required this.annualizedReturn,
    this.yearToDateReturn,
    required this.averageWinningTrade,
    required this.averageLosingTrade,
    required this.largestWinningTrade,
    required this.largestLosingTrade,
    required this.winLossRatio,
    required this.maxDrawdown,
    required this.longestWinningStreak,
    required this.longestLosingStreak,
    required this.returnOnCapital,
    required this.tradesPerDay,
    this.returnStandardDeviation,
    this.profitConsistency,
    this.currentStreak,
    this.bestDayDate,
    this.worstDayDate,
    this.bestDayProfit,
    this.worstDayLoss,
    this.averageHoldingTimeMinutes,
    this.winningTradesCount,
    this.losingTradesCount,
    this.eligibleTradesCount,
  });
}

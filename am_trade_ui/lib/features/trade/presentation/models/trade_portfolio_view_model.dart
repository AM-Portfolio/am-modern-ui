import '../../internal/domain/entities/trade_portfolio.dart';

/// View model for trade portfolio presentation
class TradePortfolioViewModel {
  const TradePortfolioViewModel({
    required this.id,
    required this.name,
    this.ownerId,
    this.totalValue = 0.0,
    this.totalGainLoss = 0.0,
    this.totalGainLossPercentage = 0.0,
    this.holdingsCount = 0,
    this.description,
    this.lastUpdated,
    this.isPaper = false,
    this.familyMemberId,
    this.familyMemberName,
    this.isLiveSummaryLoading = false,
    // Trade metrics
    this.totalTrades = 0,
    this.netProfitLoss,
    this.netProfitLossPercentage,
    this.winRate,
    this.winningTrades = 0,
    this.losingTrades = 0,
    this.openPositions = 0,
  });

  /// Factory from domain entity
  factory TradePortfolioViewModel.fromEntity(TradePortfolio entity) =>
      TradePortfolioViewModel(
        id: entity.id,
        name: entity.name,
        ownerId: entity.ownerId,
        familyMemberId: entity.familyMemberId,
        familyMemberName: entity.familyMemberName,
        // Current holdings value is independent from realized P&L. A closed
        // portfolio has current value 0 even when it has historical returns.
        totalValue: entity.totalValue ?? 0.0,
        totalGainLoss: entity.totalGainLoss ?? 0.0,
        totalGainLossPercentage: entity.totalGainLossPercentage ?? 0.0,
        holdingsCount: entity.holdingsCount,
        description: entity.description,
        lastUpdated: entity.lastUpdated,
        isPaper: false,
        // Trade metrics
        totalTrades: entity.totalTrades,
        netProfitLoss: entity.netProfitLoss,
        netProfitLossPercentage: entity.netProfitLossPercentage,
        winRate: entity.winRate,
        winningTrades: entity.winningTrades,
        losingTrades: entity.losingTrades,
        openPositions: entity.openPositions,
      );

  final String id;
  final String name;
  final String? ownerId;
  final double totalValue;
  final double totalGainLoss;
  final double totalGainLossPercentage;
  final int holdingsCount;
  final String? description;
  final DateTime? lastUpdated;
  final bool isPaper;
  final String? familyMemberId;
  final String? familyMemberName;
  final bool isLiveSummaryLoading;

  // Trade metrics
  final int totalTrades;
  final double? netProfitLoss;
  final double? netProfitLossPercentage;
  final double? winRate;
  final int winningTrades;
  final int losingTrades;
  final int openPositions;

  /// Computed properties for UI
  String get displayName => name;
  bool get hasTradeHistory => totalTrades > 0;
  bool get hasOpenHoldings => hasTradeHistory
      ? openPositions > 0
      : openPositions > 0 || holdingsCount > 0;
  double get currentPortfolioValue =>
      hasTradeHistory && !hasOpenHoldings ? 0 : totalValue;
  double get currentUnrealizedPnl => hasOpenHoldings ? totalGainLoss : 0;

  String get displayValue => isLiveSummaryLoading
      ? '…'
      : '₹${currentPortfolioValue.toStringAsFixed(2)}';
  String get displayGainLoss => isLiveSummaryLoading
      ? '…'
      : '₹${currentUnrealizedPnl.toStringAsFixed(2)}';
  String get displayGainLossPercentage => isLiveSummaryLoading
      ? '…'
      : '${(hasOpenHoldings ? totalGainLossPercentage : 0.0).toStringAsFixed(2)}%';
  String get displayHoldingsCount => '$holdingsCount holdings';
  bool get isProfit =>
      (hasOpenHoldings ? totalGainLoss : (netProfitLoss ?? totalGainLoss)) > 0;
  String get displayLivePnl =>
      hasOpenHoldings ? displayGainLoss : 'No open trades/holdings';

  // Trade metrics computed properties
  String get displayTotalTrades => '$totalTrades';

  /// Broker demat books have no trade ledger — show holdings count instead of "0".
  bool get showHoldingsInsteadOfTrades => totalTrades <= 0 && holdingsCount > 0;

  String get activityMetricLabel =>
      showHoldingsInsteadOfTrades ? 'Holdings' : 'Trades';

  String get displayActivityMetric =>
      showHoldingsInsteadOfTrades ? '$holdingsCount' : displayTotalTrades;

  /// True when at least one closed trade contributed to realized metrics.
  bool get hasClosedTradeSignal =>
      winningTrades + losingTrades > 0 ||
      (netProfitLoss != null && netProfitLoss != 0);

  /// Realized P&L — "—" when the book has no closed trades (mail/open-only).
  String get displayNetProfitLoss => hasClosedTradeSignal
      ? '₹${(netProfitLoss ?? 0.0).toStringAsFixed(2)}'
      : '—';
  String get displayNetProfitLossPercentage => hasClosedTradeSignal
      ? '${(netProfitLossPercentage ?? 0.0).toStringAsFixed(2)}%'
      : '—';
  String get displayWinRate => isLiveSummaryLoading && !hasClosedTradeSignal
      ? '…'
      : '${((winRate ?? 0.0) * 100).toStringAsFixed(1)}%';
  String get displayOpenPositions => '$openPositions';
  String get displayWinLossRecord => '$winningTrades W / $losingTrades L';
  bool get isTradeProfit => (netProfitLoss ?? 0.0) >= 0;

  static List<TradePortfolioViewModel> fromEntityList(
          List<TradePortfolio> entities) =>
      entities.map(TradePortfolioViewModel.fromEntity).toList();

  /// Creates a copy of this view model with the specified fields replaced.
  ///
  /// Used by the portfolio aggregation layer to overlay live Unrealized P&L
  /// data from am-portfolio on top of the Realized metrics from am-trade-management.
  ///
  /// **Important:** `netProfitLoss` is intentionally NOT
  /// overrideable via this method. It is a Realized metric that must never
  /// be confused with Unrealized (live) portfolio values.
  TradePortfolioViewModel copyWith({
    String? name,
    double? totalValue,
    double? totalGainLoss,
    double? totalGainLossPercentage,
    int? holdingsCount,
    DateTime? lastUpdated,
    double? winRate,
    bool? isPaper,
    String? familyMemberId,
    String? familyMemberName,
    bool clearFamilyMember = false,
    bool? isLiveSummaryLoading,
  }) =>
      TradePortfolioViewModel(
        id: id,
        name: name ?? this.name,
        ownerId: ownerId,
        familyMemberId:
            clearFamilyMember ? null : familyMemberId ?? this.familyMemberId,
        familyMemberName: clearFamilyMember
            ? null
            : familyMemberName ?? this.familyMemberName,
        totalValue: totalValue ?? this.totalValue,
        totalGainLoss: totalGainLoss ?? this.totalGainLoss,
        totalGainLossPercentage:
            totalGainLossPercentage ?? this.totalGainLossPercentage,
        holdingsCount: holdingsCount ?? this.holdingsCount,
        description: description,
        lastUpdated: lastUpdated ?? this.lastUpdated,
        totalTrades: totalTrades,
        netProfitLoss: netProfitLoss,
        netProfitLossPercentage: netProfitLossPercentage,
        winRate: winRate ?? this.winRate,
        winningTrades: winningTrades,
        losingTrades: losingTrades,
        openPositions: openPositions,
        isPaper: isPaper ?? this.isPaper,
        isLiveSummaryLoading: isLiveSummaryLoading ?? this.isLiveSummaryLoading,
      );
}

/// View model for portfolio list
class TradePortfolioListViewModel {
  const TradePortfolioListViewModel(
      {required this.portfolios, this.totalCount = 0});

  /// Factory from domain entity
  factory TradePortfolioListViewModel.fromEntity(TradePortfolioList entity) =>
      TradePortfolioListViewModel(
        portfolios: TradePortfolioViewModel.fromEntityList(entity.portfolios),
        totalCount: entity.totalCount,
      );

  factory TradePortfolioListViewModel.empty() =>
      TradePortfolioListViewModel(portfolios: []);

  final List<TradePortfolioViewModel> portfolios;
  final int totalCount;

  /// Computed properties
  int get displayCount => portfolios.length;
  String get displayTotal => '$totalCount portfolios';
}

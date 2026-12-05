import '../dtos/portfolio_holdings_dto.dart';
import '../dtos/broker_holding_dto.dart';
import '../../domain/entities/portfolio_holding.dart';

/// Mapper to convert between API models and domain entities
/// This provides isolation between external API structure and internal business logic
class PortfolioHoldingsMapper {
  /// Convert API response to domain entity
  static PortfolioHoldings fromApiModel(
    PortfolioHoldingsDto apiModel,
  ) {
    final holdings = apiModel.equityHoldings.map(_mapEquityHolding).toList();
    final asOf = _parseAsOf(apiModel.asOf);

    return PortfolioHoldings(
      holdings: holdings,
      lastUpdated: asOf ?? DateTime.now(),
      asOf: asOf,
      priceFreshness: apiModel.priceFreshness ?? 'AS_OF',
      priceSource: apiModel.priceSource,
      sessionDate: apiModel.sessionDate,
    );
  }

  /// Convert domain entity to API model (for updates/requests)
  static PortfolioHoldingsDto toApiModel(PortfolioHoldings domainModel) {
    final apiHoldings = domainModel.holdings
        .map(_mapToApiEquityHolding)
        .toList();

    return PortfolioHoldingsDto(equityHoldings: apiHoldings);
  }

  static DateTime? _parseAsOf(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  /// Map individual equity holding from API to domain
  static PortfolioHolding _mapEquityHolding(EquityHoldingDto apiHolding) {
    // Map broker holdings
    final brokerHoldings = apiHolding.brokerPortfolios
        .map(
          (apiBroker) => BrokerHolding(
            brokerId: apiBroker.brokerType,
            brokerName: _formatBrokerName(apiBroker.brokerType),
            quantity: apiBroker.quantity,
            avgPrice: apiHolding.hasInvestmentCost &&
                    apiHolding.investmentCost > 0 &&
                    apiHolding.quantity > 0
                ? apiHolding.investmentCost / apiHolding.quantity
                : 0.0,
            investedAmount: apiHolding.hasInvestmentCost &&
                    apiHolding.investmentCost > 0 &&
                    apiHolding.quantity > 0
                ? (apiBroker.quantity / apiHolding.quantity) *
                      apiHolding.investmentCost
                : 0.0,
            lastUpdated: DateTime.now(),
          ),
        )
        .toList();

    final rawDisplayName = apiHolding.name.trim().isNotEmpty
        ? apiHolding.name.trim()
        : _extractCompanyName(apiHolding.symbol);
    final displayName = cleanCompanyDisplayName(rawDisplayName);

    return PortfolioHolding(
      id: apiHolding.isin,
      // Never surface INF* scheme ISINs in the Symbol column — use scheme label.
      symbol: displayHoldingSymbol(
        symbol: apiHolding.symbol,
        name: displayName,
        assetClass: apiHolding.assetClass,
      ),
      name: displayName,
      companyName: displayName,
      sector: apiHolding.sector,
      industry: apiHolding.industry,
      quantity: apiHolding.quantity,
      avgPrice: apiHolding.hasInvestmentCost &&
              apiHolding.investmentCost > 0 &&
              apiHolding.quantity > 0
          ? apiHolding.investmentCost / apiHolding.quantity
          : 0.0,
      currentPrice: apiHolding.currentPrice,
      investedAmount:
          apiHolding.hasInvestmentCost && apiHolding.investmentCost > 0
              ? apiHolding.investmentCost
              : 0.0,
      currentValue: apiHolding.currentValue,
      todayChange: _dayAbs(apiHolding),
      todayChangePercentage: _dayPct(apiHolding),
      hasTodayChange: _hasDay(apiHolding),
      totalGainLoss: apiHolding.hasGainLoss ? apiHolding.gainLoss : 0.0,
      totalGainLossPercentage:
          apiHolding.hasGainLoss ? apiHolding.gainLossPercentage : 0.0,
      portfolioWeight: apiHolding.weightInPortfolio,
      assetClass: apiHolding.assetClass,
      brokerHoldings: brokerHoldings,
    );
  }

  /// Map domain entity back to API model
  static EquityHoldingDto _mapToApiEquityHolding(
    PortfolioHolding domainHolding,
  ) {
    final apiBrokers = domainHolding.brokerHoldings
        .map(
          (broker) => BrokerHoldingDto(
            brokerType: broker.brokerName,
            quantity: broker.quantity,
          ),
        )
        .toList();

    return EquityHoldingDto(
      isin: domainHolding.id,
      symbol: domainHolding.symbol,
      name: domainHolding.name,
      sector: domainHolding.sector,
      industry: domainHolding.industry,
      marketCap:
          'Unknown', // Default value since not available in simplified model
      quantity: domainHolding.quantity,
      investmentCost: domainHolding.investedAmount,
      currentValue: domainHolding.currentValue,
      weightInPortfolio: domainHolding.portfolioWeight,
      gainLoss: domainHolding.totalGainLoss,
      gainLossPercentage: domainHolding.totalGainLossPercentage,
      todayGainLoss: domainHolding.todayChange,
      todayGainLossPercentage: domainHolding.todayChangePercentage,
      currentPrice: domainHolding.currentPrice,
      percentageChange: domainHolding.todayChangePercentage,
      assetClass: domainHolding.assetClass,
      brokerPortfolios: apiBrokers,
    );
  }

  static bool _hasDay(EquityHoldingDto h) {
    if (h.hasTodayGainLoss) return true;
    return h.percentageChange != 0;
  }

  static double _dayAbs(EquityHoldingDto h) {
    if (h.hasTodayGainLoss) return h.todayGainLoss;
    return 0.0;
  }

  /// A supplied daily percentage wins, including an explicit 0. Only when it is
  /// absent does the generic [EquityHoldingDto.percentageChange] stand in.
  static double _dayPct(EquityHoldingDto h) => h.hasTodayGainLossPercentage
      ? h.todayGainLossPercentage
      : h.percentageChange;

  /// Helper to extract company name from symbol or other sources
  static String _extractCompanyName(String symbol) {
    // This could be enhanced with a mapping service or API call
    // For now, return symbol as placeholder
    return symbol;
  }

  /// Equity/ETF keep trading tickers. MF rows with INF* ISINs get a scheme label.
  static String displayHoldingSymbol({
    required String symbol,
    required String name,
    String? assetClass,
  }) {
    final raw = symbol.trim();
    final scheme = name.trim();
    final cls = (assetClass ?? '').trim().toUpperCase().replaceAll(
          RegExp(r'[\s-]+'),
          '_',
        );
    final isMfClass = cls == 'MF' || cls.contains('MUTUAL');
    final looksLikeIsin =
        RegExp(r'^INF[A-Z0-9]{8,10}$').hasMatch(raw.toUpperCase());
    if ((looksLikeIsin || isMfClass) && scheme.isNotEmpty && !_looksLikeIsin(scheme)) {
      return _schemeSymbolLabel(scheme);
    }
    return raw.isNotEmpty ? raw : scheme;
  }

  static bool _looksLikeIsin(String value) =>
      RegExp(r'^INF[A-Z0-9]{8,10}$').hasMatch(value.trim().toUpperCase());

  /// "Quant Small Cap Fund" → "Quant Small Cap" for the Symbol column.
  static String _schemeSymbolLabel(String name) {
    final cleaned = name
        .replaceAll(
          RegExp(
            r'\s+(fund of funds|fof|fund)\s*$',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return cleaned.isNotEmpty ? cleaned : name.trim();
  }

  /// Helper to format broker names consistently
  static String _formatBrokerName(String brokerType) {
    // Standardize broker names for UI display
    switch (brokerType.toLowerCase()) {
      case 'zerodha':
      case 'ZERODHA':
        return 'Zerodha';
      case 'upstox':
      case 'UPSTOX':
        return 'Upstox';
      case 'grow':
      case 'groww':
      case 'GROWW':
        return 'Groww';
      case 'angelone':
      case 'ANGELONE':
      case 'angel one':
        return 'Angel One';
      default:
        return brokerType;
    }
  }

  /// Strips CDSL/NSDL corporate-action and share-class suffixes from company names.
  static String cleanCompanyDisplayName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return trimmed;
    final cleaned = trimmed
        .replaceAll(RegExp(r'\s*#.*$'), '')
        .replaceAll(
          RegExp(
            r'\s*[-–]?\s*\b(?:NEW\s+)?EQUITY\s+SHARES\b.*$',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(
          RegExp(
            r'\s*\b(?:OF\s+)?(?:FACE\s+VALUE|FV|AFTER\s+SUB[-\s]?DIVISION)\b.*$',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(RegExp(r'[\s,\-–]+$'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return cleaned.isNotEmpty ? cleaned : trimmed;
  }

  /// Create empty portfolio for error states
  static PortfolioHoldings createEmpty() => PortfolioHoldings.empty();

  /// Validation helper
  static bool isValidApiResponse(PortfolioHoldingsDto? apiModel) =>
      apiModel != null && apiModel.equityHoldings.isNotEmpty;
}

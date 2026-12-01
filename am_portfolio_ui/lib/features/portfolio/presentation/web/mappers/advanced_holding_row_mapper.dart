import 'package:am_design_system/am_design_system.dart';

import '../../../internal/data/mappers/portfolio_holdings_mapper.dart';
import '../../../internal/domain/entities/portfolio_holding.dart';

/// Maps portfolio domain holdings → design-system [AdvancedHoldingRow].
List<AdvancedHoldingRow> mapPortfolioHoldingsToAdvancedRows(
  Iterable<PortfolioHolding> holdings,
) {
  final items = holdings.toList();
  final totalValue = items.fold<double>(
    0,
    (sum, h) => sum + (h.currentValue > 0 ? h.currentValue : 0),
  );
  final anyWeight = items.any((h) => h.portfolioWeight > 0);

  return items.map((h) {
    final company = h.companyName.isNotEmpty ? h.companyName : h.name;
    final weight = anyWeight
        ? h.portfolioWeight
        : (totalValue > 0 && h.currentValue > 0
            ? (h.currentValue / totalValue) * 100
            : 0.0);
    return AdvancedHoldingRow(
      id: h.id,
      symbol: PortfolioHoldingsMapper.displayHoldingSymbol(
        symbol: h.symbol,
        name: company,
        assetClass: h.assetClass,
      ),
      companyName: company,
      sector: h.sector.isEmpty ? null : h.sector,
      industry: h.industry.isEmpty ? null : h.industry,
      brokerLabel: h.primaryBroker?.brokerName,
      assetClass: h.assetClass.isEmpty ? null : h.assetClass,
      quantity: h.quantity,
      avgPrice: h.avgPrice,
      currentPrice: h.currentPrice,
      investedAmount: h.investedAmount,
      currentValue: h.currentValue,
      totalGainLoss: h.totalGainLoss,
      totalGainLossPercentage: h.totalGainLossPercentage,
      todayChange: h.todayChange,
      todayChangePercentage: h.todayChangePercentage,
      hasTodayChange: h.hasTodayChange,
      // Portfolio API nulls gainLoss when cost unknown — P&L tracks cost basis.
      hasOverallPnL: h.hasCostBasis,
      portfolioWeight: weight,
    );
  }).toList();
}

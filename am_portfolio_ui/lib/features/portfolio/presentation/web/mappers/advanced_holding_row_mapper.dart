import 'package:am_design_system/am_design_system.dart';

import '../../../internal/data/mappers/portfolio_holdings_mapper.dart';
import '../../../internal/domain/entities/portfolio_holding.dart';
import '../../models/heatmap_asset_filter.dart';

/// Listed ETFs arrive as `MUTUAL_FUND_DEMAT` from demat imports, so the tag
/// is derived from the instrument instead of the raw asset class.
String? _rowAssetClass(PortfolioHolding h, String company) {
  final isEtf = HeatmapAssetFilterX.isEtfTile(
    name: company,
    displayName: h.name,
    symbol: h.symbol,
    sector: h.sector,
    assetClass: h.assetClass,
  );
  if (isEtf) return 'ETF';
  return h.assetClass.isEmpty ? null : h.assetClass;
}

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
    final rawCompany = h.companyName.isNotEmpty ? h.companyName : h.name;
    final company = PortfolioHoldingsMapper.cleanCompanyDisplayName(rawCompany);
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
      assetClass: _rowAssetClass(h, company),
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
      portfolioWeight: weight,
    );
  }).toList();
}

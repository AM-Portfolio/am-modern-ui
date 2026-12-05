import 'package:am_design_system/am_design_system.dart';

import '../../models/trade_holding_view_model.dart';

/// Maps trade holdings → design-system [AdvancedHoldingRow] for DS template.
List<AdvancedHoldingRow> mapTradeHoldingsToAdvancedRows(
  Iterable<TradeHoldingViewModel> holdings,
) {
  final items = holdings.toList();
  final totalValue = items.fold<double>(0, (sum, h) {
    final value = _rowValue(h);
    return sum + (value > 0 ? value : 0);
  });

  return items.map((h) {
    final value = _rowValue(h);
    // The 1D column shows the percentage, so its availability follows the
    // percentage alone. An amount without a percentage must not render as a
    // measured flat day, and an explicit 0% must still render as +0.00%.
    final hasToday = h.todayProfitLossPercentage != null;
    return AdvancedHoldingRow(
      id: h.tradeId,
      symbol: h.symbol,
      companyName: h.companyName,
      sector: h.sector,
      industry: h.industry,
      exchange: h.exchange,
      brokerLabel: h.broker,
      quantity: (h.quantity ?? 0).toDouble(),
      avgPrice: h.avgPrice ?? h.entryPrice ?? 0,
      currentPrice: h.currentPrice ?? 0,
      investedAmount: h.entryTotalValue ??
          ((h.quantity ?? 0) * (h.avgPrice ?? h.entryPrice ?? 0)),
      currentValue: value,
      totalGainLoss: h.profitLoss ?? 0,
      totalGainLossPercentage: h.profitLossPercentage ?? 0,
      hasProfitLoss: h.profitLoss != null,
      hasProfitLossPercentage: h.profitLossPercentage != null,
      todayChange: h.todayProfitLoss ?? 0,
      todayChangePercentage: h.todayProfitLossPercentage ?? 0,
      hasTodayChange: hasToday,
      portfolioWeight:
          totalValue > 0 && value > 0 ? (value / totalValue) * 100 : 0,
    );
  }).toList();
}

double _rowValue(TradeHoldingViewModel h) {
  final direct = h.currentValue;
  if (direct != null && direct > 0) return direct;
  final notes = h.notes;
  if (notes != null && notes.isNotEmpty) {
    final match = RegExp(r'currentValue=([\d.]+)').firstMatch(notes);
    if (match != null) {
      final parsed = double.tryParse(match.group(1)!);
      if (parsed != null && parsed > 0) return parsed;
    }
  }
  final qty = h.quantity ?? 0;
  final px = h.currentPrice ?? 0;
  if (qty > 0 && px > 0) return qty * px;
  return 0;
}

import 'package:am_trade_ui/features/trade/internal/data/datasources/trade_remote_data_source.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('missing cost leaves overall P&L unknown', () {
    final holding = TradeRemoteDataSourceImpl.mapPortfolioHolding({
      'symbol': 'TEST',
      'quantity': 2,
      'currentValue': 250,
      'todayGainLoss': 4,
    }, 'book', 0)!;

    expect(holding.entryInfo.totalValue, isNull);
    expect(holding.metrics?.profitLoss, isNull);
    expect(holding.metrics?.profitLossPercentage, isNull);
    expect(holding.metrics?.todayProfitLoss, 4);
  });

  test('known cost fills missing P&L using fractional units', () {
    final holding = TradeRemoteDataSourceImpl.mapPortfolioHolding({
      'symbol': 'TEST',
      'quantity': 2.5,
      'averageBuyingPrice': 100,
      'currentValue': 300,
    }, 'book', 0)!;

    expect(holding.entryInfo.totalValue, 250);
    expect(holding.metrics?.profitLoss, 50);
    expect(holding.metrics?.profitLossPercentage, 20);
  });
}

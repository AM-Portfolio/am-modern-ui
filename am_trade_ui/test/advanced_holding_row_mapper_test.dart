import 'package:am_trade_ui/features/trade/presentation/holdings/mappers/advanced_holding_row_mapper.dart';
import 'package:am_trade_ui/features/trade/presentation/models/trade_holding_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('mapTradeHoldingsToAdvancedRows', () {
    test('maps 1D and computes weight from row values', () {
      final rows = mapTradeHoldingsToAdvancedRows([
        const TradeHoldingViewModel(
          tradeId: '1',
          portfolioId: 'z',
          symbol: 'ARE&M',
          companyName: 'Amara Raja',
          quantity: 20,
          currentPrice: 1880,
          currentValue: 37600,
          todayProfitLoss: 311.75,
          todayProfitLossPercentage: 0.3,
        ),
        const TradeHoldingViewModel(
          tradeId: '2',
          portfolioId: 'z',
          symbol: 'CAMS',
          companyName: 'CAMS',
          quantity: 45,
          currentPrice: 2532.6,
          currentValue: 113967,
          todayProfitLoss: -626,
          todayProfitLossPercentage: -1.64,
        ),
      ]);

      expect(rows, hasLength(2));
      expect(rows[0].hasTodayChange, isTrue);
      expect(rows[0].todayChangePercentage, 0.3);
      expect(rows[0].displayTodayChangePercentage, '+0.30%');
      expect(rows[0].portfolioWeight, closeTo(24.8, 0.2));
      expect(rows[1].hasTodayChange, isTrue);
      expect(rows[1].displayTodayChangePercentage, '-1.64%');
      expect(
        rows[0].portfolioWeight + rows[1].portfolioWeight,
        closeTo(100, 0.1),
      );
    });

    test('missing 1D shows em dash not +0.00%', () {
      final rows = mapTradeHoldingsToAdvancedRows([
        const TradeHoldingViewModel(
          tradeId: '1',
          portfolioId: 'z',
          symbol: 'TCS',
          companyName: 'TCS',
          quantity: 10,
          currentPrice: 100,
          currentValue: 1000,
        ),
      ]);
      expect(rows.single.hasTodayChange, isFalse);
      expect(rows.single.displayTodayChangePercentage, '—');
      expect(rows.single.portfolioWeight, closeTo(100, 0.01));
    });

    test('unknown cost keeps avg dash; API overall PnL still displays', () {
      final unknown = mapTradeHoldingsToAdvancedRows([
        const TradeHoldingViewModel(
          tradeId: '1',
          portfolioId: 'z',
          symbol: 'ADANIPORTS',
          companyName: 'Adani Ports',
          quantity: 20,
          currentPrice: 1855.5,
          currentValue: 37110,
          todayProfitLossPercentage: -2.7,
        ),
      ]);
      expect(unknown.single.hasCostBasis, isFalse);
      expect(unknown.single.hasOverallPnL, isFalse);
      expect(unknown.single.displayAvgPrice, '—');
      expect(unknown.single.displayProfitLoss, '—');

      final importMark = mapTradeHoldingsToAdvancedRows([
        const TradeHoldingViewModel(
          tradeId: '2',
          portfolioId: 'z',
          symbol: 'RELIANCE',
          companyName: 'Reliance',
          quantity: 10,
          currentPrice: 1400,
          currentValue: 14000,
          profitLoss: 500,
          profitLossPercentage: 3.7,
          unrealizedBasis: 'IMPORT_MARK',
        ),
      ]);
      expect(importMark.single.hasCostBasis, isFalse);
      expect(importMark.single.hasOverallPnL, isTrue);
      expect(importMark.single.displayAvgPrice, '—');
      expect(importMark.single.displayProfitLoss, isNot('—'));
      expect(importMark.single.canDisplayOverallPnL, isTrue);
    });

    test('known cost shows avg and PnL', () {
      final rows = mapTradeHoldingsToAdvancedRows([
        const TradeHoldingViewModel(
          tradeId: '1',
          portfolioId: 'z',
          symbol: 'TCS',
          companyName: 'TCS',
          quantity: 2,
          avgPrice: 3000,
          entryPrice: 3000,
          entryTotalValue: 6000,
          currentPrice: 3200,
          currentValue: 6400,
          profitLoss: 400,
          profitLossPercentage: 6.67,
        ),
      ]);
      expect(rows.single.hasCostBasis, isTrue);
      expect(rows.single.hasOverallPnL, isTrue);
      expect(rows.single.displayAvgPrice, isNot('—'));
      expect(rows.single.displayProfitLoss, isNot('—'));
    });
  });
}

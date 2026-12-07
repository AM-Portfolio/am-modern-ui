import 'package:am_trade_ui/features/trade/internal/data/dtos/trade_holding_dto.dart';
import 'package:am_trade_ui/features/trade/internal/data/mappers/trade_holding_mapper.dart';
import 'package:am_trade_ui/features/trade/presentation/holdings/mappers/advanced_holding_row_mapper.dart';
import 'package:am_trade_ui/features/trade/presentation/models/trade_holding_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('mapTradeHoldingsToAdvancedRows', () {
    test('displays API P&L measured from an import mark without a cost basis',
        () {
      final response = TradeHoldingsDto.fromJson({
        'content': [
          {
            'tradeId': 'trade-1',
            'portfolioId': 'book',
            'symbol': 'INFY',
            'currentPrice': 100,
            'entryInfo': {'quantity': 2},
            'importMarkPrice': 80,
            'metrics': {
              'profitLoss': 40,
              'profitLossPercentage': 25,
              'unrealizedBasis': 'IMPORT_MARK',
            },
          },
        ],
      });
      final holdings = TradeHoldingsViewModel.fromEntity(
        TradeHoldingMapper.fromListDto(response, 'book'),
      );
      final row = mapTradeHoldingsToAdvancedRows(holdings.holdings).single;

      expect(row.hasCostBasis, isFalse);
      expect(row.displayAvgPrice, '—');
      expect(row.displayInvestedAmount, '—');
      expect(row.displayCurrentPrice, '₹100.00');
      expect(row.displayProfitLoss, '+₹40.00');
      expect(row.displayProfitLossPercentage, '+25.00%');
    });

    test('displays an explicit zero P&L and leaves a missing percentage blank',
        () {
      final rows = mapTradeHoldingsToAdvancedRows([
        const TradeHoldingViewModel(
          tradeId: '1',
          portfolioId: 'book',
          symbol: 'INFY',
          companyName: 'INFY',
          profitLoss: 0,
        ),
      ]);

      expect(rows.single.displayProfitLoss, '+₹0.00');
      expect(rows.single.displayProfitLossPercentage, '—');
    });

    test('known cost does not turn absent P&L into a measured zero', () {
      final rows = mapTradeHoldingsToAdvancedRows([
        const TradeHoldingViewModel(
          tradeId: '1',
          portfolioId: 'book',
          symbol: 'INFY',
          companyName: 'INFY',
          quantity: 2,
          avgPrice: 80,
        ),
      ]);

      expect(rows.single.hasCostBasis, isTrue);
      expect(rows.single.displayCurrentPrice, '—');
      expect(rows.single.displayProfitLoss, '—');
      expect(rows.single.displayProfitLossPercentage, '—');
    });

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

    test('1D amount without a percentage shows em dash not +0.00%', () {
      final rows = mapTradeHoldingsToAdvancedRows([
        const TradeHoldingViewModel(
          tradeId: '1',
          portfolioId: 'z',
          symbol: 'TCS',
          companyName: 'TCS',
          quantity: 10,
          currentPrice: 100,
          currentValue: 1000,
          todayProfitLoss: 25,
        ),
      ]);
      expect(rows.single.hasTodayChange, isFalse);
      expect(rows.single.displayTodayChangePercentage, '—');
    });

    test('explicit 0% 1D still displays as +0.00%', () {
      final rows = mapTradeHoldingsToAdvancedRows([
        const TradeHoldingViewModel(
          tradeId: '1',
          portfolioId: 'z',
          symbol: 'TCS',
          companyName: 'TCS',
          quantity: 10,
          currentPrice: 100,
          currentValue: 1000,
          todayProfitLoss: 0,
          todayProfitLossPercentage: 0,
        ),
      ]);
      expect(rows.single.hasTodayChange, isTrue);
      expect(rows.single.displayTodayChangePercentage, '+0.00%');
    });
  });
}

import 'package:am_design_system/shared/widgets/holdings/advanced/advanced_holding_row.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AdvancedHoldingRow overall PnL display', () {
    test('unknown cost without overall PnL shows dashes', () {
      const row = AdvancedHoldingRow(
        id: '1',
        symbol: 'ADANIPORTS',
        companyName: 'Adani Ports',
        quantity: 20,
        currentPrice: 1855.5,
        currentValue: 37110,
        todayChangePercentage: -2.7,
        hasTodayChange: true,
      );
      expect(row.hasCostBasis, isFalse);
      expect(row.canDisplayOverallPnL, isFalse);
      expect(row.displayAvgPrice, '—');
      expect(row.displayProfitLoss, '—');
      expect(row.displayProfitLossPercentage, '—');
      expect(row.displayTodayChangePercentage, '-2.70%');
    });

    test('IMPORT_MARK overall PnL shows without avg', () {
      const row = AdvancedHoldingRow(
        id: '2',
        symbol: 'RELIANCE',
        companyName: 'Reliance',
        quantity: 10,
        currentPrice: 1400,
        currentValue: 14000,
        totalGainLoss: 500,
        totalGainLossPercentage: 3.7,
        hasOverallPnL: true,
      );
      expect(row.hasCostBasis, isFalse);
      expect(row.canDisplayOverallPnL, isTrue);
      expect(row.displayAvgPrice, '—');
      expect(row.displayProfitLoss, isNot('—'));
      expect(row.displayProfitLossPercentage, '+3.70%');
    });

    test('known cost shows avg and PnL', () {
      const row = AdvancedHoldingRow(
        id: '3',
        symbol: 'TCS',
        companyName: 'TCS',
        quantity: 2,
        avgPrice: 3000,
        investedAmount: 6000,
        currentPrice: 3200,
        currentValue: 6400,
        totalGainLoss: 400,
        totalGainLossPercentage: 6.67,
        hasOverallPnL: true,
      );
      expect(row.hasCostBasis, isTrue);
      expect(row.displayAvgPrice, isNot('—'));
      expect(row.displayProfitLoss, isNot('—'));
    });
  });
}

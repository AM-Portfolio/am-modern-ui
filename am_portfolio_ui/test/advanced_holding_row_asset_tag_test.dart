import 'package:am_design_system/am_design_system.dart';
import 'package:am_portfolio_ui/features/portfolio/internal/domain/entities/portfolio_holding.dart';
import 'package:am_portfolio_ui/features/portfolio/presentation/web/mappers/advanced_holding_row_mapper.dart';
import 'package:flutter_test/flutter_test.dart';

PortfolioHolding _holding({
  required String symbol,
  required String name,
  required String sector,
  String assetClass = 'MUTUAL_FUND_DEMAT',
}) {
  return PortfolioHolding(
    id: symbol,
    symbol: symbol,
    name: name,
    companyName: name,
    sector: sector,
    industry: '',
    quantity: 10,
    avgPrice: 100,
    currentPrice: 110,
    investedAmount: 1000,
    currentValue: 1100,
    todayChange: 1,
    todayChangePercentage: 0.5,
    totalGainLoss: 100,
    totalGainLossPercentage: 10,
    portfolioWeight: 1,
    assetClass: assetClass,
  );
}

AdvancedHoldingRow _mapOne(PortfolioHolding h) =>
    mapPortfolioHoldingsToAdvancedRows([h]).single;

void main() {
  group('All Assets tag', () {
    test('open-end mutual fund demat row shows MF', () {
      final row = _mapOne(_holding(
        symbol: 'NIPPON INDIA LARGE CAP FUN',
        name: 'NIPPON INDIA LARGE CAP FUND DIRECT PLAN GROWTH',
        sector: 'Mutual Funds',
      ));

      expect(row.showAssetClassChip, isTrue);
      expect(row.displayAssetClass, 'MF');
    });

    test('ETF imported as mutual fund demat shows ETF', () {
      final row = _mapOne(_holding(
        symbol: 'NIPPON INDIA MUTUAL FUND - PER',
        name: 'Nippon India Mutual Fund - Per',
        sector: 'Exchange Traded Funds (ETFs)',
      ));

      expect(row.displayAssetClass, 'ETF');
    });

    test('listed ETF ticker with EQUITY class still shows ETF', () {
      final row = _mapOne(_holding(
        symbol: 'NIFTYBEES',
        name: 'NIPPON INDIA ETF NIFTY 50 BEES',
        sector: 'Exchange Traded Funds (ETFs)',
        assetClass: 'EQUITY',
      ));

      expect(row.showAssetClassChip, isTrue);
      expect(row.displayAssetClass, 'ETF');
    });

    test('plain equity has no tag', () {
      final row = _mapOne(_holding(
        symbol: 'TCS',
        name: 'TATA CONSULTANCY SERVICES LTD',
        sector: 'Information Technology',
        assetClass: 'EQUITY',
      ));

      expect(row.showAssetClassChip, isFalse);
    });

    test('other asset classes keep their title-case tag', () {
      final row = _mapOne(_holding(
        symbol: 'GOI2030',
        name: 'Government Bond 2030',
        sector: 'Government',
        assetClass: 'BONDS',
      ));

      expect(row.displayAssetClass, 'Bonds');
    });
  });

  group('AdvancedHoldingRow.displayAssetClass', () {
    String tag(String assetClass) => AdvancedHoldingRow(
          id: 'x',
          symbol: 'X',
          companyName: 'X',
          assetClass: assetClass,
        ).displayAssetClass;

    test('every mutual fund variant is short MF', () {
      expect(tag('MUTUAL_FUND'), 'MF');
      expect(tag('MUTUAL_FUND_DEMAT'), 'MF');
      expect(tag('Mutual_fund_demat'), 'MF');
      expect(tag('mutual fund folio'), 'MF');
    });

    test('ETF stays uppercase', () {
      expect(tag('etf'), 'ETF');
    });
  });
}

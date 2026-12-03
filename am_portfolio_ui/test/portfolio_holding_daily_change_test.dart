import 'package:am_portfolio_ui/features/portfolio/internal/data/dtos/portfolio_holdings_dto.dart';
import 'package:am_portfolio_ui/features/portfolio/internal/data/mappers/portfolio_holdings_mapper.dart';
import 'package:am_portfolio_ui/features/portfolio/internal/data/models/hive/portfolio_holding_hive_model.dart';
import 'package:am_portfolio_ui/features/portfolio/internal/domain/entities/portfolio_holding.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _holdingJson(Map<String, dynamic> daily) => {
      'isin': 'INE000A01010',
      'symbol': 'TCS',
      'name': 'TCS',
      'quantity': 1,
      'currentValue': 1000,
      'currentPrice': 1000,
      ...daily,
    };

PortfolioHolding _mapOne(Map<String, dynamic> daily) {
  final dto = PortfolioHoldingsDto(
    equityHoldings: [EquityHoldingDto.fromJson(_holdingJson(daily))],
  );
  return PortfolioHoldingsMapper.fromApiModel(dto).holdings.single;
}

PortfolioHolding _holding({required bool hasTodayChange}) => PortfolioHolding(
      id: 'i',
      symbol: 'TCS',
      name: 'TCS',
      companyName: 'TCS',
      sector: '',
      industry: '',
      quantity: 1,
      avgPrice: 0,
      currentPrice: 1000,
      investedAmount: 0,
      currentValue: 1000,
      todayChange: 0,
      todayChangePercentage: 0,
      hasTodayChange: hasTodayChange,
      totalGainLoss: 0,
      totalGainLossPercentage: 0,
      portfolioWeight: 0,
    );

void main() {
  group('daily percentage mapping', () {
    test('keeps an explicitly supplied 0% over percentageChange', () {
      final holding = _mapOne({
        'todayGainLoss': 0,
        'todayGainLossPercentage': 0,
        'percentageChange': 2,
      });
      expect(holding.todayChangePercentage, 0);
      expect(holding.hasTodayChange, isTrue);
    });

    test('uses percentageChange when the daily percentage is absent', () {
      final holding = _mapOne({'todayGainLoss': 5, 'percentageChange': 2});
      expect(holding.todayChangePercentage, 2);
    });

    test('prefers a supplied non-zero daily percentage', () {
      final holding = _mapOne({
        'todayGainLoss': 5,
        'todayGainLossPercentage': 0.5,
        'percentageChange': 2,
      });
      expect(holding.todayChangePercentage, 0.5);
    });
  });

  group('Hive daily-data availability', () {
    test('keeps a known flat day through a round trip', () {
      final restored =
          PortfolioHoldingHiveModel.fromDomain(_holding(hasTodayChange: true))
              .toDomain();
      expect(restored.hasTodayChange, isTrue);
      expect(restored.todayChange, 0);
    });

    test('keeps unknown daily data unknown through a round trip', () {
      final restored =
          PortfolioHoldingHiveModel.fromDomain(_holding(hasTodayChange: false))
              .toDomain();
      expect(restored.hasTodayChange, isFalse);
    });

    test('records written before the field existed infer it from values', () {
      PortfolioHoldingHiveModel legacy({
        required double change,
        required double pct,
      }) =>
          PortfolioHoldingHiveModel(
            id: 'i',
            symbol: 'TCS',
            companyName: 'TCS',
            sector: '',
            industry: '',
            quantity: 1,
            avgPrice: 0,
            currentPrice: 1000,
            investedAmount: 0,
            currentValue: 1000,
            todayChange: change,
            todayChangePercentage: pct,
            totalGainLoss: 0,
            totalGainLossPercentage: 0,
            portfolioWeight: 0,
            brokerHoldings: const [],
          );
      expect(legacy(change: 5, pct: 0.5).toDomain().hasTodayChange, isTrue);
      expect(legacy(change: 0, pct: 0).toDomain().hasTodayChange, isFalse);
    });
  });
}

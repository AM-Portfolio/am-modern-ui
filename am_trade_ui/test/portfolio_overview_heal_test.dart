import 'package:am_trade_ui/features/trade/internal/data/datasources/portfolio_overview_data_source.dart';
import 'package:am_trade_ui/features/trade/internal/data/dtos/portfolio_summary_response_dto.dart';
import 'package:am_trade_ui/features/trade/internal/data/dtos/trade_portfolio_dto.dart';
import 'package:am_trade_ui/features/trade/internal/domain/entities/trade_controller_entities.dart';
import 'package:am_trade_ui/features/trade/internal/domain/entities/trade_holding.dart';
import 'package:am_trade_ui/features/trade/internal/domain/entities/trade_portfolio.dart';
import 'package:am_trade_ui/features/trade/internal/domain/enums/trade_directions.dart';
import 'package:am_trade_ui/features/trade/internal/domain/enums/trade_statuses.dart';
import 'package:am_trade_ui/features/trade/presentation/models/trade_portfolio_view_model.dart';
import 'package:am_trade_ui/features/trade/providers/portfolio_overview_providers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('normalizePortfolioSummaryJson', () {
    test('promotes todayGainLoss when totalGainLoss is explicit 0', () {
      final json = normalizePortfolioSummaryJson({
        'currentValue': 1.327250463E7,
        'costBasisComplete': false,
        'totalGainLoss': 0.0,
        'totalGainLossPercentage': 0.0,
        'todayChange': 0.0,
        'todayGainLoss': -43247.89,
        'todayGainLossPercentage': -0.32,
        'totalAssets': 32,
        'gainersCount': 0,
      });
      expect(json['totalValue'], closeTo(13272504.63, 0.01));
      expect(json['todayChange'], closeTo(-43247.89, 0.01));
      expect(json['totalGainLoss'], closeTo(-43247.89, 0.01));
      expect(json['totalGainLossPercentage'], closeTo(-0.32, 0.01));

      final dto = PortfolioSummaryResponseDto.fromJson(json);
      const realized = TradePortfolioViewModel(
        id: 'z',
        name: 'Zerodha',
        totalValue: 0,
        totalTrades: 0,
      );
      final merged = mergeTradePortfolioWithLiveSummary(realized, dto);
      expect(merged.totalValue, closeTo(13272504.63, 0.01));
      expect(merged.totalGainLoss, closeTo(-43247.89, 0.01));
      expect(merged.totalGainLossPercentage, closeTo(-0.32, 0.01));
    });

    test('does not keep the overall percentage next to a promoted 1D amount',
        () {
      final json = normalizePortfolioSummaryJson({
        'currentValue': 100000.0,
        'totalGainLoss': 0.0,
        'totalGainLossPercentage': 0.0,
        'todayGainLoss': 100.0,
        'totalAssets': 3,
      });
      expect(json['totalGainLoss'], 100.0);
      expect(json['totalGainLossPercentage'], isNull);
    });

    test('promotes todayGainLoss when overall fields are absent', () {
      final json = normalizePortfolioSummaryJson({
        'currentValue': 100000.0,
        'todayGainLoss': -500.0,
        'todayGainLossPercentage': -0.5,
        'totalAssets': 3,
      });
      expect(json['totalGainLoss'], -500.0);
      expect(json['totalGainLossPercentage'], -0.5);
    });
  });

  group('closed portfolio current value', () {
    test('does not use realized P&L as current portfolio value', () {
      final card = TradePortfolioViewModel.fromEntity(
        const TradePortfolio(
          id: 'closed',
          name: 'Closed history',
          totalValue: 0,
          totalTrades: 2,
          netProfitLoss: 300,
        ),
      );

      expect(card.totalValue, 0);
      expect(card.displayValue, '₹0.00');
    });

    test('prefers explicit zero metrics over stale currentCapital', () {
      final dto = TradePortfolioDto.fromJson({
        'portfolioId': 'closed',
        'name': 'Closed history',
        'currentCapital': 5000,
        // A caller may already have flattened this percentage-point metric.
        'winRate': 67.76,
        'metrics': {'totalValue': 0, 'winRate': 67.76},
      });

      expect(dto.totalValue, 0);
      expect(dto.winRate, closeTo(0.6776, 0.00001));
    });

    test('closed losing book uses realized result for profitability', () {
      const card = TradePortfolioViewModel(
        id: 'closed-loss',
        name: 'Closed loss',
        totalValue: 0,
        totalGainLoss: 0,
        totalGainLossPercentage: 8.5,
        totalTrades: 4,
        netProfitLoss: -1200,
        openPositions: 0,
      );

      expect(card.isProfit, isFalse);
      expect(card.displayGainLossPercentage, '0.00%');
    });

    test(
        'live zero replaces stale realized value when there are no open holdings',
        () {
      const realized = TradePortfolioViewModel(
        id: 'closed',
        name: 'Closed history',
        totalValue: 5000,
        totalGainLoss: 250,
        totalTrades: 4,
        netProfitLoss: 250,
        winningTrades: 3,
        losingTrades: 1,
        openPositions: 0,
      );
      const live = PortfolioSummaryResponseDto(
        // Stale positive values must not win over the explicit empty holdings count.
        totalValue: 5000,
        totalGainLoss: 25,
        totalAssets: 0,
      );

      final merged = mergeTradePortfolioWithLiveSummary(realized, live);

      expect(merged.totalValue, 0);
      expect(merged.totalGainLoss, 0);
      expect(merged.displayLivePnl, 'No open trades/holdings');
      expect(merged.displayNetProfitLoss, '₹250.00');
    });

    test(
        'keeps live and realized metrics distinct for a portfolio with open holdings',
        () {
      const realized = TradePortfolioViewModel(
        id: 'open',
        name: 'Open portfolio',
        totalValue: 1000,
        totalGainLoss: 0,
        totalTrades: 2,
        winningTrades: 1,
        losingTrades: 1,
        openPositions: 1,
      );
      const live = PortfolioSummaryResponseDto(
        totalValue: 1200,
        totalGainLoss: 40,
        totalAssets: 1,
      );

      final merged = mergeTradePortfolioWithLiveSummary(realized, live);

      expect(merged.totalValue, 1200);
      expect(merged.displayLivePnl, '₹40.00');
    });
  });

  group('needsPortfolioCardHeal', () {
    test('true when totalValue is 0 even with no trades (broker demat)', () {
      const card = TradePortfolioViewModel(
        id: 'zerodha-id',
        name: 'Zerodha',
        totalValue: 0,
        totalTrades: 0,
      );
      expect(needsPortfolioCardHeal(card), isTrue);
    });

    test('true when trades exist but live P&L flat', () {
      const card = TradePortfolioViewModel(
        id: 'demo-id',
        name: 'Demo',
        totalValue: 1000,
        totalTrades: 10,
        totalGainLoss: 0,
        winRate: 0,
        openPositions: 1,
      );
      expect(needsPortfolioCardHeal(card), isTrue);
    });

    test('false when a closed-trade 0% win rate is the only flat metric', () {
      const card = TradePortfolioViewModel(
        id: 'losses',
        name: 'Losses',
        totalValue: 5000,
        totalTrades: 3,
        losingTrades: 3,
        winRate: 0,
        totalGainLoss: -300,
      );
      expect(needsPortfolioCardHeal(card), isFalse);
    });

    test('false for closed history even when current value and P&L are zero',
        () {
      const card = TradePortfolioViewModel(
        id: 'closed-zero',
        name: 'Closed history',
        totalValue: 0,
        totalGainLoss: 0,
        totalTrades: 10,
        openPositions: 0,
      );
      expect(needsPortfolioCardHeal(card), isFalse);
    });

    test('false when value and live metrics already present', () {
      const card = TradePortfolioViewModel(
        id: 'ok',
        name: 'Ok',
        totalValue: 5000,
        totalTrades: 0,
        totalGainLoss: 12,
      );
      expect(needsPortfolioCardHeal(card), isFalse);
    });

    test('true when value healed but Live P&L still flat (demat)', () {
      const card = TradePortfolioViewModel(
        id: 'zerodha-id',
        name: 'Zerodha',
        totalValue: 13600000,
        totalTrades: 0,
        totalGainLoss: 0,
      );
      expect(needsPortfolioCardHeal(card), isTrue);
    });
  });

  group('healLivePnlFromTradeHoldings', () {
    test('sets totalValue from notes currentValue for tradeCount=0 book', () {
      const card = TradePortfolioViewModel(
        id: 'zerodha-id',
        name: 'Zerodha',
        totalValue: 0,
        totalTrades: 0,
      );
      final holdings = TradeHoldings(
        userId: 'u1',
        portfolioId: 'zerodha-id',
        content: [
          TradeDetails(
            tradeId: 'h1',
            portfolioId: 'zerodha-id',
            instrumentInfo: InstrumentInfo.empty(),
            status: TradeStatuses.open,
            tradePositionType: TradeDirections.long,
            entryInfo: const EntryExitInfo(quantity: 10),
            currentPrice: 100,
            notes: 'currentValue=11500.5',
          ),
          TradeDetails(
            tradeId: 'h2',
            portfolioId: 'zerodha-id',
            instrumentInfo: InstrumentInfo.empty(),
            status: TradeStatuses.open,
            tradePositionType: TradeDirections.long,
            entryInfo: const EntryExitInfo(quantity: 5),
            currentPrice: 200,
            notes: 'currentValue=2500',
          ),
        ],
      );

      final healed = healLivePnlFromTradeHoldings(card, holdings);
      expect(healed.totalValue, closeTo(14000.5, 0.01));
      expect(healed.totalTrades, 0);
    });

    test('sets totalValue from LTP×qty when notes missing', () {
      const card = TradePortfolioViewModel(
        id: 'z',
        name: 'Zerodha',
        totalValue: 0,
        totalTrades: 0,
      );
      final holdings = TradeHoldings(
        userId: 'u1',
        portfolioId: 'z',
        content: [
          TradeDetails(
            tradeId: 'h1',
            portfolioId: 'z',
            instrumentInfo: InstrumentInfo.empty(),
            status: TradeStatuses.open,
            tradePositionType: TradeDirections.long,
            entryInfo: const EntryExitInfo(quantity: 10),
            currentPrice: 50,
          ),
        ],
      );

      final healed = healLivePnlFromTradeHoldings(card, holdings);
      expect(healed.totalValue, 500);
    });

    test('heals live P&L from metrics without inventing trade count', () {
      const card = TradePortfolioViewModel(
        id: 'z',
        name: 'Zerodha',
        totalValue: 1000,
        totalTrades: 0,
        totalGainLoss: 0,
      );
      final holdings = TradeHoldings(
        userId: 'u1',
        portfolioId: 'z',
        content: [
          TradeDetails(
            tradeId: 'h1',
            portfolioId: 'z',
            instrumentInfo: InstrumentInfo.empty(),
            status: TradeStatuses.open,
            tradePositionType: TradeDirections.long,
            entryInfo: const EntryExitInfo(quantity: 1),
            metrics: const TradeMetrics(profitLoss: 25, todayProfitLoss: 5),
          ),
        ],
      );

      final healed = healLivePnlFromTradeHoldings(card, holdings);
      expect(healed.totalGainLoss, 25);
      expect(healed.totalTrades, 0);
    });

    test('uses 1D when overall P&L is flat zero', () {
      const card = TradePortfolioViewModel(
        id: 'z',
        name: 'Zerodha',
        totalValue: 100000,
        totalGainLoss: 0,
      );
      final holdings = TradeHoldings(
        userId: 'u1',
        portfolioId: 'z',
        content: [
          TradeDetails(
            tradeId: 'h1',
            portfolioId: 'z',
            instrumentInfo: InstrumentInfo.empty(),
            status: TradeStatuses.open,
            tradePositionType: TradeDirections.long,
            entryInfo: const EntryExitInfo(quantity: 10),
            notes: 'currentValue=100000',
            metrics: const TradeMetrics(
              profitLoss: 0,
              todayProfitLoss: -432.5,
              todayProfitLossPercentage: -0.43,
            ),
          ),
        ],
      );
      final healed = healLivePnlFromTradeHoldings(card, holdings);
      expect(healed.totalGainLoss, closeTo(-432.5, 0.01));
    });

    test('keeps a measured 0% closed-trade win rate', () {
      const card = TradePortfolioViewModel(
        id: 'z',
        name: 'Zerodha',
        totalValue: 1000,
        totalTrades: 3,
        losingTrades: 3,
        winRate: 0,
        totalGainLoss: 0,
      );
      final holdings = TradeHoldings(
        userId: 'u1',
        portfolioId: 'z',
        content: [
          TradeDetails(
            tradeId: 'h1',
            portfolioId: 'z',
            instrumentInfo: InstrumentInfo.empty(),
            status: TradeStatuses.open,
            tradePositionType: TradeDirections.long,
            entryInfo: const EntryExitInfo(quantity: 1),
            metrics: const TradeMetrics(profitLoss: 25, todayProfitLoss: 5),
          ),
        ],
      );
      final healed = healLivePnlFromTradeHoldings(card, holdings);
      expect(healed.winRate, 0);
    });
  });

  group('healLivePnlFromHoldingOverlays', () {
    test('fills Live P&L from overlay todayChange when card PnL is flat', () {
      const card = TradePortfolioViewModel(
        id: 'z',
        name: 'Zerodha',
        totalValue: 100000,
        totalTrades: 0,
        totalGainLoss: 0,
      );
      final healed = healLivePnlFromHoldingOverlays(card, {
        'TCS': const PortfolioHoldingDayOverlay(
          todayChange: -500,
          todayChangePercentage: -0.5,
          currentValue: 50000,
        ),
        'RELIANCE': const PortfolioHoldingDayOverlay(
          todayChange: -200,
          currentValue: 50000,
        ),
      });
      expect(healed.totalGainLoss, -700);
      expect(healed.totalGainLossPercentage, closeTo(-0.7, 0.01));
    });

    test('derives day PnL from percentage when absolute missing', () {
      const card = TradePortfolioViewModel(
        id: 'z',
        name: 'Zerodha',
        totalValue: 1000,
        totalGainLoss: 0,
      );
      final healed = healLivePnlFromHoldingOverlays(card, {
        'X': const PortfolioHoldingDayOverlay(
          todayChangePercentage: -1.0,
          currentValue: 1000,
        ),
      });
      expect(healed.totalGainLoss, closeTo(-10, 0.01));
    });

    test('keeps a measured 0% closed-trade win rate', () {
      const card = TradePortfolioViewModel(
        id: 'z',
        name: 'Zerodha',
        totalValue: 1000,
        totalTrades: 3,
        losingTrades: 3,
        winRate: 0,
        totalGainLoss: 0,
      );
      final healed = healLivePnlFromHoldingOverlays(card, {
        'X': const PortfolioHoldingDayOverlay(
          todayChange: 25,
          currentValue: 1000,
        ),
      });
      expect(healed.winRate, 0);
      expect(healed.totalGainLoss, 25);
    });

    test('falls back to holdings win rate when there are no closed trades', () {
      const card = TradePortfolioViewModel(
        id: 'z',
        name: 'Zerodha',
        totalValue: 1000,
        totalGainLoss: 0,
      );
      final healed = healLivePnlFromHoldingOverlays(card, {
        'X': const PortfolioHoldingDayOverlay(
          todayChange: 25,
          currentValue: 1000,
        ),
      });
      expect(healed.winRate, 1);
    });
  });

  group('holdingRowCurrentValue', () {
    test('prefers notes over LTP×qty', () {
      final trade = TradeDetails(
        tradeId: 'h1',
        portfolioId: 'z',
        instrumentInfo: InstrumentInfo.empty(),
        status: TradeStatuses.open,
        tradePositionType: TradeDirections.long,
        entryInfo: const EntryExitInfo(quantity: 10),
        currentPrice: 100,
        notes: 'currentValue=42',
      );
      expect(holdingRowCurrentValue(trade), 42);
    });
  });

  group('activity metric for demat books', () {
    test('shows Holdings when trades are 0 but holdingsCount set', () {
      const card = TradePortfolioViewModel(
        id: 'z',
        name: 'Zerodha',
        totalTrades: 0,
        holdingsCount: 32,
      );
      expect(card.showHoldingsInsteadOfTrades, isTrue);
      expect(card.activityMetricLabel, 'Holdings');
      expect(card.displayActivityMetric, '32');
    });
  });

  group('preferLiveMetric', () {
    test('keeps positive live value', () {
      expect(
        preferLiveMetric(live: 100, realized: 50, hasOpenBook: false),
        100,
      );
    });

    test('does not clobber realized when live is 0 and book is open', () {
      expect(
        preferLiveMetric(live: 0, realized: 50, hasOpenBook: true),
        50,
      );
    });
  });
}

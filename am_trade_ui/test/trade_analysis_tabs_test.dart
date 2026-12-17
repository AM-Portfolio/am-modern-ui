import 'package:am_design_system/am_design_system.dart';
import 'package:am_trade_ui/features/trade/internal/data/dtos/metrics/metrics_dtos.dart';
import 'package:am_trade_ui/features/trade/internal/domain/entities/metrics/metrics_filter_request.dart';
import 'package:am_trade_ui/features/trade/internal/domain/entities/metrics/performance_metrics.dart';
import 'package:am_trade_ui/features/trade/internal/domain/entities/metrics/risk_metrics.dart';
import 'package:am_trade_ui/features/trade/internal/domain/entities/metrics/strategy_performance_metrics.dart';
import 'package:am_trade_ui/features/trade/internal/domain/entities/metrics/trade_distribution_metrics.dart';
import 'package:am_trade_ui/features/trade/internal/domain/entities/metrics/trade_metrics_response.dart';
import 'package:am_trade_ui/features/trade/internal/domain/entities/metrics/trade_pattern_metrics.dart';
import 'package:am_trade_ui/features/trade/internal/domain/entities/metrics/trade_timing_metrics.dart';
import 'package:am_trade_ui/features/trade/internal/domain/enums/metric_types.dart';
import 'package:am_trade_ui/features/trade/internal/domain/repositories/trade_metrics_repository.dart';
import 'package:am_trade_ui/features/trade/internal/domain/usecases/get_metric_types.dart';
import 'package:am_trade_ui/features/trade/internal/domain/usecases/get_trade_metrics.dart';
import 'package:am_trade_ui/features/trade/presentation/analysis/models/analysis_csv_exporter.dart';
import 'package:am_trade_ui/features/trade/presentation/analysis/tabs/overview_analysis_tab.dart';
import 'package:am_trade_ui/features/trade/presentation/analysis/tabs/risk_analysis_tab.dart';
import 'package:am_trade_ui/features/trade/presentation/analysis/trade_analysis_page.dart';
import 'package:am_trade_ui/features/trade/presentation/metrics/cubit/trade_metrics_cubit.dart';
import 'package:am_trade_ui/features/trade/providers/trade_metrics_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

TradeMetricsResponse _sampleResponse({
  int closedCount = 6,
  int excludedOpenCount = 4,
}) {
  return TradeMetricsResponse(
    portfolioIds: const ['p-realized'],
    startDate: DateTime(2026, 1, 1),
    endDate: DateTime(2026, 12, 1),
    totalTradesCount: closedCount,
    performanceMetrics: PerformanceMetrics(
      totalProfitLoss: closedCount == 0 ? 0.0 : 42500.50,
      totalProfitLossPercentage: closedCount == 0 ? 0.0 : 18.4,
      winRate: closedCount == 0 ? 0.0 : 66.7,
      profitFactor: closedCount == 0 ? 0.0 : 2.35,
      expectancy: closedCount == 0 ? 0.0 : 7083.42,
      annualizedReturn: closedCount == 0 ? 0.0 : 24.5,
      yearToDateReturn: closedCount == 0 ? 0.0 : 18.4,
      averageWinningTrade: closedCount == 0 ? 0.0 : 14500.0,
      averageLosingTrade: closedCount == 0 ? 0.0 : -7750.0,
      largestWinningTrade: closedCount == 0 ? 0.0 : 24000.0,
      largestLosingTrade: closedCount == 0 ? 0.0 : -9200.0,
      winLossRatio: closedCount == 0 ? 0.0 : 1.87,
      maxDrawdown: closedCount == 0 ? 0.0 : 5.4,
      longestWinningStreak: closedCount == 0 ? 0 : 3,
      longestLosingStreak: closedCount == 0 ? 0 : 1,
      returnOnCapital: closedCount == 0 ? 0.0 : 18.4,
      tradesPerDay: closedCount == 0 ? 0.0 : 1.5,
      returnStandardDeviation: closedCount == 0 ? 0.0 : 1.9,
      profitConsistency: closedCount == 0 ? 0.0 : 75.0,
      currentStreak: closedCount == 0 ? 0 : 2,
      bestDayDate: closedCount == 0 ? null : '2026-11-18',
      worstDayDate: closedCount == 0 ? null : '2026-11-10',
      bestDayProfit: closedCount == 0 ? null : 24000.0,
      worstDayLoss: closedCount == 0 ? null : -9200.0,
      averageHoldingTimeMinutes: closedCount == 0 ? null : 185.0,
      winningTradesCount: closedCount == 0 ? 0 : 4,
      losingTradesCount: closedCount == 0 ? 0 : 2,
      eligibleTradesCount: closedCount,
    ),
    riskMetrics: RiskMetrics(
      maxDrawdown: closedCount == 0 ? 0.0 : 5400.0,
      maxDrawdownPercentage: closedCount == 0 ? 0.0 : 5.4,
      sharpeRatio: closedCount == 0 ? 0.0 : 1.82,
      sortinoRatio: closedCount == 0 ? 0.0 : 2.45,
      calmarRatio: closedCount == 0 ? 0.0 : 4.54,
      valueAtRisk: closedCount == 0 ? null : 8100.0,
      probabilityOfRuin: closedCount == 0 ? 0.0 : 2.1,
      averagePositionSize: closedCount == 0 ? 0.0 : 115000.0,
      largestPositionSize: closedCount == 0 ? 0.0 : 210000.0,
      consecutiveLossesToRuin: closedCount == 0 ? 0 : 12,
    ),
    distributionMetrics: TradeDistributionMetrics(
      tradesByDay: closedCount == 0 ? {} : {'MONDAY': 3, 'TUESDAY': 3},
      profitByDay: closedCount == 0 ? {} : {'MONDAY': 29000.0, 'TUESDAY': 13500.50},
      tradesByHour: const {},
      profitByHour: const {},
      tradeCountByAssetClass: closedCount == 0 ? {} : {'EQUITY': 4, 'OPTIONS': 2},
      profitByAssetClass:
          closedCount == 0 ? {} : {'EQUITY': 30500.50, 'OPTIONS': 12000.0},
      winRateByAssetClass:
          closedCount == 0 ? {} : {'EQUITY': 75.0, 'OPTIONS': 50.0},
      tradeCountByStrategy:
          closedCount == 0 ? {} : {'Breakout': 4, 'Mean Reversion': 2},
      profitByStrategy:
          closedCount == 0 ? {} : {'Breakout': 34000.50, 'Mean Reversion': 8500.0},
      winRateByStrategy:
          closedCount == 0 ? {} : {'Breakout': 75.0, 'Mean Reversion': 50.0},
      tradesByDuration:
          closedCount == 0 ? {} : {'Intraday (1-4h)': 4, 'Swing (>1d)': 2},
      profitByDuration:
          closedCount == 0 ? {} : {'Intraday (1-4h)': 28000.0, 'Swing (>1d)': 14500.5},
      winRateByDuration:
          closedCount == 0 ? {} : {'Intraday (1-4h)': 75.0, 'Swing (>1d)': 50.0},
      tradesByPositionSize:
          closedCount == 0 ? {} : {'1L - 2L': 4, '50k - 1L': 2},
      profitByPositionSize:
          closedCount == 0 ? {} : {'1L - 2L': 31000.5, '50k - 1L': 11500.0},
      winRateByPositionSize:
          closedCount == 0 ? {} : {'1L - 2L': 75.0, '50k - 1L': 50.0},
      tradesBySession:
          closedCount == 0 ? {} : {'MORNING': 4, 'MID_DAY': 2},
      profitBySession:
          closedCount == 0 ? {} : {'MORNING': 31000.0, 'MID_DAY': 11500.5},
      winRateBySession:
          closedCount == 0 ? {} : {'MORNING': 75.0, 'MID_DAY': 50.0},
      openOrMissingPnlCount: excludedOpenCount,
      activeTradingDaysCount: closedCount == 0 ? 0 : 4,
      avgPnlPerActiveDay: closedCount == 0 ? null : 10625.12,
      tradingStyleHint: closedCount == 0
          ? null
          : const TradingStyleHint(
              style: 'INTRADAY',
              confidencePercent: 84,
              basis: 'avg_hold_minutes',
              sampleSize: 6,
            ),
    ),
    timingMetrics: TradeTimingMetrics(
      entryTimingScore: 78.0,
      exitTimingScore: 74.0,
      earlyEntries: const {},
      optimalEntries: const {},
    ),
    patternMetrics: TradePatternMetrics(
      emotionalControlScore: 80.0,
      disciplineScore: 85.0,
      patternConsistencyScore: 77.0,
      patternFrequency: const {},
    ),
    strategyMetrics: closedCount == 0
        ? {}
        : {
            'Breakout': StrategyPerformanceMetrics(
              strategyName: 'Breakout',
              totalProfitLoss: 34000.50,
              winRate: 75.0,
              sharpeRatio: 2.1,
              profitFactor: 2.8,
              expectancy: 8500.12,
              maxDrawdown: 3.1,
            ),
          },
    groupedMetrics: const {},
    metadata: {
      'excludedOpenTradesCount': excludedOpenCount,
      'realizedOnly': true,
    },
  );
}

Widget _wrapForTest(Widget child, {ThemeData? theme}) {
  return ProviderScope(
    child: MaterialApp(
      theme: theme ?? AppTheme.skyBlueTheme,
      themeAnimationDuration: Duration.zero,
      home: ModuleColorProvider(
        module: ModuleType.trade,
        child: Scaffold(
          body: SizedBox.expand(child: child),
        ),
      ),
    ),
  );
}

class _FakeMetricsRepo implements TradeMetricsRepository {
  final List<MetricsFilterRequest> requests = [];

  @override
  Future<TradeMetricsResponse> getMetrics(MetricsFilterRequest filter) async {
    requests.add(filter);
    return _sampleResponse();
  }

  @override
  Future<List<MetricTypes>> getMetricTypes() async => const [
        MetricTypes.performance,
        MetricTypes.risk,
        MetricTypes.distribution,
        MetricTypes.strategy,
        MetricTypes.timing,
      ];
}

void main() {
  test('DTOs map expanded performance, risk, distribution, strategy, and strategy filter cleanly', () {
    final req = MetricsFilterRequest(
      portfolioIds: const ['p1'],
      endDate: DateTime(2026, 12, 9),
      startDate: DateTime(2026, 1, 1),
      metricTypes: const [
        MetricTypes.performance,
        MetricTypes.risk,
        MetricTypes.distribution,
        MetricTypes.strategy,
        MetricTypes.timing,
      ],
    );
    final reqJson = MetricsFilterRequestDto.fromEntity(req).toJson();
    expect(
      reqJson['metricTypes'],
      ['PERFORMANCE', 'RISK', 'DISTRIBUTION', 'STRATEGY', 'TIMING'],
    );

    final respDto = TradeMetricsResponseDto.fromJson({
      'portfolioIds': ['p1'],
      'startDate': '2026-01-01T00:00:00',
      'endDate': '2026-12-09T00:00:00',
      'totalTradesCount': 2,
      'performanceMetrics': {
        'totalProfitLoss': 1500.0,
        'totalProfitLossPercentage': 12.5,
        'winRate': 50.0,
        'profitFactor': 2.0,
        'expectancy': 750.0,
        'annualizedReturn': 30.0,
        'yearToDateReturn': 12.5,
        'averageWinningTrade': 2500.0,
        'averageLosingTrade': -1000.0,
        'largestWinningTrade': 2500.0,
        'largestLosingTrade': -1000.0,
        'winLossRatio': 2.5,
        'maxDrawdown': 4.0,
        'longestWinningStreak': 1,
        'longestLosingStreak': 1,
        'returnOnCapital': 12.5,
        'tradesPerDay': 1.0,
        'returnStandardDeviation': 2.4,
        'profitConsistency': 68.0,
        'currentStreak': -1,
        'bestDayDate': '2026-11-10',
        'worstDayDate': '2026-11-12',
        'bestDayProfit': 2500.0,
        'worstDayLoss': -1000.0,
      },
      'riskMetrics': {
        'maxDrawdown': 4.0,
        'sharpeRatio': 1.5,
        'sortinoRatio': 2.2,
        'calmarRatio': 7.5,
        'valueAtRisk': 900.0,
        'probabilityOfRuin': 3.5,
        'averagePositionSize': 12000.0,
        'largestPositionSize': 15000.0,
        'consecutiveLossesToRuin': 8,
      },
      'distributionMetrics': {
        'tradeCountByAssetClass': {'EQUITY': 2},
        'profitByAssetClass': {'EQUITY': 1500.0},
        'winRateByAssetClass': {'EQUITY': 50.0},
        'tradesByDuration': {'Intraday': 2},
        'profitByDuration': {'Intraday': 1500.0},
        'winRateByDuration': {'Intraday': 50.0},
        'tradesByPositionSize': {'Small': 2},
        'profitByPositionSize': {'Small': 1500.0},
        'winRateByPositionSize': {'Small': 50.0},
      },
      'strategyMetrics': {
        'Momentum': {
          'strategyName': 'Momentum',
          'totalProfitLoss': 1500.0,
          'winRate': 50.0,
          'sharpeRatio': 1.5,
          'profitFactor': 2.0,
          'expectancy': 750.0,
          'maxDrawdown': 4.0,
        },
      },
    });

    final entity = respDto.toEntity();
    expect(entity.performanceMetrics.profitConsistency, 68.0);
    expect(entity.performanceMetrics.currentStreak, -1);
    expect(entity.performanceMetrics.bestDayDate, '2026-11-10');
    expect(entity.riskMetrics.calmarRatio, 7.5);
    expect(entity.riskMetrics.averagePositionSize, 12000.0);
    expect(entity.riskMetrics.largestPositionSize, 15000.0);
    expect(entity.riskMetrics.consecutiveLossesToRuin, 8);
    expect(entity.distributionMetrics.profitByAssetClass['EQUITY'], 1500.0);
    expect(entity.distributionMetrics.tradesByDuration['Intraday'], 2);
    expect(entity.distributionMetrics.winRateByPositionSize['Small'], 50.0);
    expect(entity.strategyMetrics['Momentum']?.profitFactor, 2.0);
  });

  test('AnalysisCsvExporter writes realized scope, open exclusion count, and breakdowns', () {
    final csv = AnalysisCsvExporter.buildSummaryCsv(
      response: _sampleResponse(),
      portfolioId: 'p-realized',
      rangeLabel: 'All time',
    );
    expect(csv, contains('Scope,Closed Trades,6,Excluded Open: 4'));
    expect(csv, contains('Performance,Total Realized P&L,42500.50'));
    expect(csv, contains('Risk,Max Drawdown (Currency),5400.00'));
    expect(csv, contains('Risk,Max Drawdown %,5.40'));
    expect(csv, contains('Risk,Calmar Ratio,4.54'));
    expect(csv, contains('Strategy,Breakout,34000.50'));
    expect(csv, contains('Asset Class,EQUITY,30500.50'));
  });

  testWidgets('OverviewAnalysisTab renders KPIs, realized badge, excluded open badge, and empty state',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrapForTest(
        OverviewAnalysisTab(
          response: _sampleResponse(),
          rangeLabel: 'All time',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('6 closed trades analyzed (realized only)'), findsOneWidget);
    expect(find.text('4 open / unsold excluded'), findsOneWidget);
    expect(find.text('Net Realized P&L'), findsOneWidget);
    expect(find.text('Win Rate'), findsOneWidget);
    expect(find.text('Performance by Asset Class'), findsOneWidget);
    expect(find.text('Strategy Attribution'), findsOneWidget);
    expect(find.text('Breakout'), findsOneWidget);

    await tester.pumpWidget(
      _wrapForTest(
        OverviewAnalysisTab(
          response: _sampleResponse(closedCount: 0, excludedOpenCount: 3),
          rangeLabel: 'All time',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No closed trades to analyze yet'), findsOneWidget);
    expect(find.textContaining('3 open / unsold positions were excluded'), findsOneWidget);
  });

  testWidgets('OverviewAnalysisTab renders glassmorphic benchmarks & streaks cleanly on mobile dark/light themes',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      await tester.pumpWidget(
        _wrapForTest(
          OverviewAnalysisTab(
            response: _sampleResponse(),
            rangeLabel: 'All time',
          ),
          theme: theme,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Net Realized P&L'), findsOneWidget);
      expect(find.text('Win Rate'), findsOneWidget);
      expect(find.text('Profit Factor'), findsOneWidget);
      expect(find.text('Expectancy'), findsOneWidget);
      expect(find.text('Hold & Cadence'), findsOneWidget);
      expect(find.text('Win / Loss Payoff Profile'), findsOneWidget);
      expect(find.text('Streaks & Daily Benchmarks'), findsOneWidget);
      expect(find.text('Best Trading Day'), findsOneWidget);
      expect(find.text('Worst Trading Day'), findsOneWidget);
      expect(find.text('Avg P&L / Active Day'), findsOneWidget);
      expect(find.text('Best Win Streak'), findsOneWidget);
      expect(find.text('Max Loss Streak'), findsOneWidget);
      expect(find.text('Current Streak'), findsOneWidget);
      expect(find.text('2 wins'), findsOneWidget);
    }
  });

  testWidgets('Risk analysis uses the applied theme accent without a module provider',
      (tester) async {
    final theme = AppTheme.lightTheme.copyWith(primaryColor: Colors.teal);
    final response = _sampleResponse();
    response.distributionMetrics.profitByDuration['Swing (>1d)'] = -14500.5;
    await tester.pumpWidget(ProviderScope(child: MaterialApp(
      theme: theme,
      home: Scaffold(body: RiskAnalysisTab(response: response)),
    )));
    await tester.pumpAndSettle();
    final calmar = tester.widget<Text>(find.text('4.54'));
    expect(calmar.style?.color, theme.primaryColor);
    // Loss values and both positive/negative result charts follow the accent too.
    final drawdown = tester.widget<Text>(find.text('-\u20b95,400.00'));
    expect(drawdown.style?.color, theme.primaryColor);
    expect(find.byType(LinearProgressIndicator), findsNWidgets(2));
    for (final bar in tester.widgetList<LinearProgressIndicator>(find.byType(LinearProgressIndicator))) {
      expect(bar.color, theme.primaryColor);
    }
    final profit = tester.widget<Text>(find.text('+\u20b928,000.00'));
    expect(profit.style?.color, theme.primaryColor);
    final loss = tester.widget<Text>(find.text('-\u20b914,500.50'));
    expect(loss.style?.color, theme.primaryColor);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Risk analysis explains metrics and fits desktop and mobile themes',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final width in [1680.0, 1280.0, 900.0, 390.0]) {
      tester.view.physicalSize = Size(width, 1000);
      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        await tester.pumpWidget(_wrapForTest(
          RiskAnalysisTab(response: _sampleResponse()),
          theme: theme,
        ));
        await tester.pumpAndSettle();
        expect(find.text('Estimated daily loss threshold - losses can exceed this'),
            findsOneWidget);
        expect(find.text('Return relative to maximum drawdown'), findsOneWidget);
        expect(tester.takeException(), isNull);
        if (width >= 720) {
          await tester.ensureVisible(find.text('1L - 2L'));
          await tester.tap(find.text('1L - 2L'));
          await tester.pumpAndSettle();
          expect(find.text('4 trades  /  75% win rate'), findsWidgets);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('1L - 2L'));
          await tester.pumpAndSettle();
        }
        if (width >= 720) {
          final capital = tester.getTopLeft(find.text('Capital Preservation & Tail Risk'));
          final sizing = tester.getTopLeft(find.text('Performance by Position Size'));
          final duration = tester.getTopLeft(find.text('Performance by Holding Duration'));
          // Header icons may differ in width; both cards occupy the left half.
          expect(sizing.dx, lessThan(width / 2));
          expect(capital.dx, lessThan(width / 2));
          expect(sizing.dy, greaterThan(capital.dy));
          expect(duration.dx, greaterThan(sizing.dx));
        }
      }
    }
  });

  testWidgets('RiskAnalysisTab renders drawdown, ratios, duration & sizing cards cleanly on mobile',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrapForTest(
        RiskAnalysisTab(
          response: _sampleResponse(),
          rangeLabel: 'All time',
        ),
        theme: AppTheme.darkTheme,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Max Drawdown'), findsOneWidget);
    expect(find.text('-₹5,400.00'), findsOneWidget);
    expect(find.text('Sharpe Ratio'), findsOneWidget);
    expect(find.text('Profit Consistency'), findsOneWidget);
    expect(find.text('Capital Sizing'), findsOneWidget);
    expect(find.text('Performance by Holding Duration'), findsOneWidget);
    expect(find.text('Performance by Position Size'), findsOneWidget);
    expect(find.text('4 open / unsold excluded'), findsOneWidget);

    // Null VaR renders '—' instead of misleading ₹0.00
    final nullVarResp = _sampleResponse();
    final noVarResp = TradeMetricsResponse(
      portfolioIds: nullVarResp.portfolioIds,
      startDate: nullVarResp.startDate,
      endDate: nullVarResp.endDate,
      totalTradesCount: nullVarResp.totalTradesCount,
      performanceMetrics: nullVarResp.performanceMetrics,
      riskMetrics: RiskMetrics(
        maxDrawdown: 250.0,
        maxDrawdownPercentage: 2.5,
        sharpeRatio: 1.2,
        sortinoRatio: 1.5,
        calmarRatio: 1.0,
        valueAtRisk: null,
        probabilityOfRuin: 100.0,
        averagePositionSize: 10000.0,
        largestPositionSize: 10000.0,
        consecutiveLossesToRuin: 0,
      ),
      distributionMetrics: nullVarResp.distributionMetrics,
      timingMetrics: nullVarResp.timingMetrics,
      patternMetrics: nullVarResp.patternMetrics,
      strategyMetrics: nullVarResp.strategyMetrics,
      groupedMetrics: nullVarResp.groupedMetrics,
      metadata: nullVarResp.metadata,
    );
    await tester.pumpWidget(
      _wrapForTest(
        RiskAnalysisTab(
          response: noVarResp,
          rangeLabel: 'All time',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('-₹250.00'), findsOneWidget);
    expect(find.text('100.00%'), findsOneWidget);
    expect(find.textContaining('VaR —'), findsOneWidget);
  });

  testWidgets(
      'TradeAnalysisPage uses design-system CustomDropdown and AppButton with matching height/radius on mobile',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repo = _FakeMetricsRepo();
    final cubit = TradeMetricsCubit(
      getTradeMetrics: GetTradeMetrics(repo),
      getMetricTypes: GetMetricTypes(repo),
    );
    addTearDown(cubit.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tradeMetricsCubitProvider.overrideWith((ref) async => cubit),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          themeAnimationDuration: Duration.zero,
          home: ModuleColorProvider(
            module: ModuleType.trade,
            child: Scaffold(
              body: TradeAnalysisPage(
                portfolioId: 'p-realized',
                portfolioName: 'Zerodha',
                embedded: true,
                mobilePortfolioPicker: SharedPortfolioSelector<String>(
                  currentPortfolioId: 'p-realized',
                  currentPortfolioName: 'Zerodha',
                  portfolios: const ['p-realized'],
                  idExtractor: (id) => id,
                  nameExtractor: (_) => 'Zerodha',
                  onPortfolioSelected: (_, __) {},
                  dense: true,
                  accentColor: ModuleColors.trade,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Both filter dropdowns use design-system CustomDropdown<String> and Apply uses AppButton.
    final dropdownFinder = find.byType(CustomDropdown<String>);
    final applyFinder = find.byType(AppButton);
    expect(dropdownFinder, findsNWidgets(2));
    expect(applyFinder, findsOneWidget);

    final styleSize = tester.getSize(dropdownFinder.at(0));
    final dateSize = tester.getSize(dropdownFinder.at(1));
    final applySize = tester.getSize(applyFinder);
    expect(styleSize.height, 40.0);
    expect(dateSize.height, 40.0);
    expect(applySize.height, 40.0);

    // Date dropdown opens presets from design-system CustomDropdown overlay.
    await tester.tap(dropdownFinder.at(1));
    await tester.pumpAndSettle();
    expect(find.text('Last 7 days'), findsOneWidget);
    expect(find.text('Custom range…'), findsOneWidget);

    await tester.tap(find.text('Last 7 days'));
    await tester.pumpAndSettle();
    await tester.tap(applyFinder);
    await tester.pumpAndSettle();

    expect(repo.requests.length, greaterThanOrEqualTo(2));
  });
}

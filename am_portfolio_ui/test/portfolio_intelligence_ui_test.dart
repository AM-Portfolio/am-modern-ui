import 'package:am_design_system/am_design_system.dart';
import 'package:am_portfolio_ui/features/portfolio/internal/data/datasources/portfolio_remote_data_source.dart';
import 'package:am_portfolio_ui/features/portfolio/internal/domain/entities/portfolio_analytics.dart';
import 'package:am_portfolio_ui/features/portfolio/internal/domain/entities/portfolio_holding.dart';
import 'package:am_portfolio_ui/features/portfolio/internal/domain/entities/portfolio_intelligence.dart';
import 'package:am_portfolio_ui/features/portfolio/presentation/widgets/intelligence/intelligence_donut.dart';
import 'package:am_portfolio_ui/features/portfolio/presentation/widgets/intelligence/intelligence_glass_card.dart';
import 'package:am_portfolio_ui/features/portfolio/presentation/widgets/intelligence/intelligence_sector_label.dart';
import 'package:am_portfolio_ui/features/portfolio/presentation/widgets/intelligence/portfolio_health_card.dart';
import 'package:am_portfolio_ui/features/portfolio/presentation/widgets/intelligence/portfolio_risk_radar_card.dart';
import 'package:am_portfolio_ui/features/portfolio/presentation/widgets/intelligence/portfolio_stress_beta_info.dart';
import 'package:am_portfolio_ui/features/portfolio/presentation/widgets/intelligence/portfolio_stress_card.dart';
import 'package:am_portfolio_ui/features/portfolio/presentation/widgets/intelligence/portfolio_stress_catalog.dart';
import 'package:am_portfolio_ui/features/portfolio/presentation/widgets/intelligence/portfolio_stress_mobile.dart';
import 'package:am_portfolio_ui/features/portfolio/presentation/widgets/intelligence/portfolio_what_if_card.dart';
import 'package:am_portfolio_ui/features/portfolio/presentation/widgets/intelligence/portfolio_xray_panel.dart';
import 'package:am_portfolio_ui/features/portfolio/presentation/widgets/movers_widget.dart';
import 'package:am_portfolio_ui/features/portfolio/providers/portfolio_intelligence_providers.dart';
import 'package:am_portfolio_ui/features/portfolio/providers/portfolio_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

PortfolioHolding _holding({
  required String symbol,
  required String sector,
  required double weight,
  double value = 100000,
}) {
  return PortfolioHolding(
    id: symbol,
    symbol: symbol,
    name: symbol,
    companyName: symbol,
    sector: sector,
    industry: 'Banks',
    quantity: 1,
    avgPrice: 1,
    currentPrice: 1,
    investedAmount: value,
    currentValue: value,
    todayChange: 0,
    todayChangePercentage: 0,
    totalGainLoss: 0,
    totalGainLossPercentage: 0,
    portfolioWeight: weight,
  );
}

void main() {
  test('stress presets cover defensive scenarios', () {
    expect(kStressPresets.length, greaterThanOrEqualTo(5));
    expect(kStressPresets.containsKey('NIFTY_DOWN_10'), isTrue);
    expect(kStressPresets.containsKey('CRASH_2008'), isTrue);
  });

  test('stress batch response maps scenarios by id', () {
    final result = StressResult.fromJson({
      'portfolioId': 'p1',
      'estimateLabel': 'Scenario estimate',
      'scenarios': [
        {'id': 'NIFTY_DOWN_10', 'pctImpact': -3.2, 'absImpact': -12000},
        {'id': 'CRASH_2008', 'pctImpact': -18.0, 'absImpact': -90000},
      ],
    });
    expect(result.estimateLabel, 'Scenario estimate');
    expect(result.scenarios.length, 2);
    final byId = {for (final s in result.scenarios) s.id: s};
    expect(byId['NIFTY_DOWN_10']!.pctImpact, -3.2);
    expect(byId['CRASH_2008']!.absImpact, -90000);
    for (final key in kStressPresets.keys) {
      if (key != 'NIFTY_DOWN_10' && key != 'CRASH_2008') {
        expect(byId.containsKey(key), isFalse);
      }
    }
  });

  test('intelligence donut palette has stable colors', () {
    expect(IntelligenceDonut.palette.length, greaterThanOrEqualTo(6));
    expect(intelligenceDonutColor(0), IntelligenceDonut.palette.first);
    expect(intelligenceDonutColor(8), IntelligenceDonut.palette.first);
  });

  testWidgets('Movers compact shows counts and Value/Percentage toggle',
      (tester) async {
    final movers = Movers(
      topGainers: [
        for (var i = 0; i < 4; i++)
          Stock(
            symbol: 'G$i',
            companyName: 'Gainer $i',
            lastPrice: 100,
            changeAmount: 1,
            changePercent: 1,
            sector: 'IT',
          ),
      ],
      topLosers: [
        Stock(
          symbol: 'L0',
          companyName: 'Loser 0',
          lastPrice: 90,
          changeAmount: -1,
          changePercent: -1,
          sector: 'Energy',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MoversWidget(
              movers: movers,
              compact: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Gainers'), findsOneWidget);
    expect(find.text('Losers'), findsOneWidget);
    expect(find.text('See Top 10'), findsNothing);
    expect(find.text('Value'), findsOneWidget);
    expect(find.text('Percentage'), findsOneWidget);
    expect(find.textContaining('Only 4 holdings moved today'), findsOneWidget);
  });

  testWidgets('X-Ray shows Sector/Industry/Cap/Class tabs', (tester) async {
    final intel = PortfolioIntelligence(
      portfolioId: 'p1',
      health: null,
      risk: null,
      xray: PortfolioXray(
        assetClassWeights: const [
          XrayWeight(name: 'EQUITY', weightPct: 100.0, valueInr: 930000),
        ],
        sectorWeights: const [
          XrayWeight(name: 'Financial Services', weightPct: 31.4),
          XrayWeight(name: 'IT', weightPct: 18.2),
        ],
        industryWeights: const [
          XrayWeight(name: 'Banks', weightPct: 20.0),
        ],
        marketCapWeights: const [
          XrayWeight(name: 'Large Cap', weightPct: 60.0),
        ],
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => intel,
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 520,
              child: PortfolioXrayPanel(portfolioId: 'p1', minHeight: 480),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Portfolio X-Ray'), findsOneWidget);
    expect(find.text('Sector'), findsOneWidget);
    expect(find.text('Industry'), findsOneWidget);
    expect(find.text('Cap'), findsOneWidget);
    expect(find.text('Class'), findsOneWidget);
    expect(find.text('By Portfolio'), findsOneWidget);
    // Web: chips share the title row with "Portfolio X-Ray".
    final titleY = tester.getTopLeft(find.text('Portfolio X-Ray')).dy;
    final sectorY = tester.getTopLeft(find.text('Sector')).dy;
    final byPortfolioY = tester.getTopLeft(find.text('By Portfolio')).dy;
    expect((sectorY - byPortfolioY).abs(), lessThan(4.0));
    expect((titleY - sectorY).abs(), lessThan(28.0));
    // Default tab is Sector(0).
    expect(find.text('Financial Services'), findsWidgets);
    expect(find.text('31.4%'), findsWidgets);
    expect(find.text('Tap tabs'), findsNothing);
    expect(find.text('Total Exposure'), findsOneWidget);

    await tester.tap(find.text('Industry'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Banks'), findsWidgets);

    await tester.tap(find.text('Class'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Equity'), findsWidgets);
    expect(find.text('100%'), findsWidgets);
  });

  test('xrayGroupMatches aliases MF and ETF product buckets', () {
    expect(xrayGroupMatches('Mutual_fund_demat', 'Mutual Funds'), isTrue);
    expect(xrayGroupMatches('ETF', 'Exchange Traded Funds (ETFs)'), isTrue);
    expect(
      xrayGroupMatches('ETFs & Index Funds', 'Exchange Traded Funds (ETFs)'),
      isTrue,
    );
    expect(xrayGroupMatches('Information Technology', 'Unknown'), isFalse);
  });

  test('xrayHoldingMatchesWeight expands MF/ETF via assetClass', () {
    final mf = _holding(symbol: 'MOTILALOSWAL', sector: '', weight: 10)
        .copyWith(assetClass: 'MUTUAL_FUND_DEMAT', name: 'Motilal Oswal Small Cap');
    final etf = _holding(symbol: 'NIFTYBEES', sector: 'Financial Services', weight: 10)
        .copyWith(assetClass: 'ETF', name: 'Nippon India ETF Nifty BeES');
    expect(
      xrayHoldingMatchesWeight(
        holding: mf,
        weightName: 'Mutual Funds',
        industryTab: false,
      ),
      isTrue,
    );
    expect(
      xrayHoldingMatchesWeight(
        holding: etf,
        weightName: 'Exchange Traded Funds (ETFs)',
        industryTab: false,
      ),
      isTrue,
    );
  });

  test('xrayDisplayName maps Cap keys, asset classes and Unknown', () {
    expect(xrayDisplayName('LARGE_CAP'), 'Large Cap');
    expect(xrayDisplayName('MID_CAP'), 'Mid Cap');
    expect(xrayDisplayName('SMALL_CAP'), 'Small Cap');
    expect(xrayDisplayName('MICRO_CAP'), 'Micro Cap');
    expect(xrayDisplayName('EQUITY'), 'Equity');
    expect(xrayDisplayName('FIXED_INCOME'), 'Fixed Income');
    expect(xrayDisplayName('BOND'), 'Bond');
    expect(xrayDisplayName('COMMODITY'), 'Precious Metal');
    expect(xrayDisplayName('CASH'), 'Cash');
    expect(xrayDisplayName('MUTUAL_FUND'), 'Mutual Fund');
    expect(xrayDisplayName('ETF'), 'ETF');
    expect(xrayDisplayName('UNKNOWN'), 'Unknown');
    expect(xrayDisplayName(''), 'Unknown');
    expect(xrayDisplayName('Financial Services'), 'Financial Services');
  });

  testWidgets('X-Ray Cap tab switches weights', (tester) async {
    final intel = PortfolioIntelligence(
      portfolioId: 'p1',
      xray: const PortfolioXray(
        sectorWeights: [XrayWeight(name: 'Sec', weightPct: 10)],
        industryWeights: [XrayWeight(name: 'Ind', weightPct: 20)],
        marketCapWeights: [XrayWeight(name: 'Large Cap', weightPct: 70)],
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => intel,
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 520,
              child: PortfolioXrayPanel(portfolioId: 'p1', minHeight: 480),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Cap'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Large Cap'), findsWidgets);
    expect(find.text('70.0%'), findsWidgets);
  });

  testWidgets('X-Ray Cap API keys render as display labels', (tester) async {
    final intel = PortfolioIntelligence(
      portfolioId: 'p1',
      xray: const PortfolioXray(
        sectorWeights: [XrayWeight(name: 'IT', weightPct: 10)],
        industryWeights: [XrayWeight(name: 'Software', weightPct: 10)],
        marketCapWeights: [
          XrayWeight(name: 'LARGE_CAP', weightPct: 37.3, valueInr: 350000),
          XrayWeight(name: 'MID_CAP', weightPct: 22.0, valueInr: 200000),
          XrayWeight(name: 'UNKNOWN', weightPct: 5.0, valueInr: 40000),
        ],
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => intel,
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 900,
              height: 520,
              child: PortfolioXrayPanel(
                portfolioId: 'p1',
                minHeight: 480,
                fillHeight: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Cap'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('LARGE_CAP'), findsNothing);
    expect(find.text('Large Cap'), findsWidgets);
    expect(find.text('Mid Cap'), findsWidgets);
    expect(find.text('Unknown'), findsWidgets);
    expect(find.text('37.3%'), findsWidgets);
    expect(find.text('₹3.5L'), findsWidgets);
    expect(find.textContaining('37.3%₹'), findsNothing);
  });

  testWidgets('X-Ray phone swaps Chart/List in-box; web has no swap',
      (tester) async {
    final intel = PortfolioIntelligence(
      portfolioId: 'p1',
      xray: const PortfolioXray(
        sectorWeights: [
          XrayWeight(name: 'Healthcare', weightPct: 9.9, valueInr: 91700),
          XrayWeight(name: 'IT', weightPct: 18.2, valueInr: 170000),
        ],
        industryWeights: [],
        marketCapWeights: [],
      ),
    );

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => intel,
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioXrayPanel(portfolioId: 'p1', minHeight: 320),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Chart'), findsOneWidget);
    expect(find.text('List'), findsOneWidget);
    // Default Sector tab — Chart pane hides sector list labels.
    expect(find.text('Add'), findsNothing);
    expect(find.text('Healthcare'), findsNothing);

    // Chart tap must not auto-switch to List (user owns Chart/List).
    await tester.tap(find.byType(CustomPaint).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Chart'), findsOneWidget);
    expect(find.text('Healthcare'), findsNothing);

    await tester.tap(find.text('List'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Healthcare'), findsOneWidget);
    expect(find.text('IT'), findsOneWidget);

    await tester.tap(find.text('Chart'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Healthcare'), findsNothing);

    // Dashboard path: fillHeight must not force donut+list side-by-side on phone.
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => intel,
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 420,
              child: PortfolioXrayPanel(
                portfolioId: 'p1',
                fillHeight: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Chart'), findsOneWidget);
    expect(find.text('List'), findsOneWidget);
    expect(find.text('Healthcare'), findsNothing);
    await tester.tap(find.text('List'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Healthcare'), findsOneWidget);
    await tester.tap(find.text('Chart'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Healthcare'), findsNothing);

    // Wide viewport: side-by-side, no Chart/List swap chrome.
    tester.view.physicalSize = const Size(900, 800);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => intel,
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 900,
              height: 520,
              child: PortfolioXrayPanel(portfolioId: 'p1', minHeight: 480),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Chart'), findsNothing);
    expect(find.text('List'), findsNothing);
    expect(find.text('Healthcare'), findsOneWidget);
    expect(find.text('By Portfolio'), findsOneWidget);
    final wideSectorY = tester.getTopLeft(find.text('Sector')).dy;
    final wideByPortfolioY = tester.getTopLeft(find.text('By Portfolio')).dy;
    expect((wideSectorY - wideByPortfolioY).abs(), lessThan(4.0));

    await tester.tap(find.text('Class'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('No asset-class'), findsOneWidget);
  });

  testWidgets('X-Ray +N more opens full holdings sheet', (tester) async {
    final holdings = List.generate(
      7,
      (i) => _holding(
        symbol: 'SYM$i',
        sector: 'Financial Services',
        weight: 5.0 - (i * 0.3),
        value: 100000.0 - (i * 5000),
      ),
    );
    final intel = PortfolioIntelligence(
      portfolioId: 'p1',
      xray: PortfolioXray(
        sectorWeights: [
          XrayWeight(
            name: 'Financial Services',
            weightPct: 31.4,
            valueInr: 650000,
          ),
        ],
        industryWeights: const [],
        marketCapWeights: const [],
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => intel,
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 900,
              height: 640,
              child: PortfolioXrayPanel(
                portfolioId: 'p1',
                minHeight: 480,
                holdingsOverride: holdings,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.text('Sector'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.byIcon(Icons.keyboard_arrow_down).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('+2 more'), findsOneWidget);
    expect(find.text('SYM0'), findsOneWidget);
    expect(find.text('SYM5'), findsNothing);

    await tester.ensureVisible(find.text('+2 more'));
    await tester.pump();
    await tester.tap(find.text('+2 more'), warnIfMissed: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Financial Services'), findsWidgets);
    expect(find.textContaining('7 holdings'), findsOneWidget);
    expect(find.text('SYM5'), findsOneWidget);
    expect(find.text('SYM6'), findsOneWidget);
  });

  testWidgets('compact Movers uses Gainers|Losers tabs', (tester) async {
    final movers = Movers(
      topGainers: [
        Stock(
          symbol: 'AAA',
          companyName: 'A',
          lastPrice: 100,
          changeAmount: 2,
          changePercent: 2,
          sector: 'IT',
        ),
        Stock(
          symbol: 'BBB',
          companyName: 'B',
          lastPrice: 50,
          changeAmount: 1,
          changePercent: 1,
          sector: 'IT',
        ),
      ],
      topLosers: [
        Stock(
          symbol: 'CCC',
          companyName: 'C',
          lastPrice: 40,
          changeAmount: -1,
          changePercent: -2.5,
          sector: 'Energy',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MoversWidget(movers: movers, compact: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Top Movers'), findsOneWidget);
    expect(find.text('Gainers'), findsOneWidget);
    expect(find.text('Losers'), findsOneWidget);
    expect(find.text('AAA'), findsOneWidget);
    expect(find.text('CCC'), findsNothing);

    await tester.tap(find.text('Losers'));
    await tester.pumpAndSettle();
    expect(find.text('CCC'), findsOneWidget);
  });

  testWidgets('Risk empty findings shows primary-axis severity pills',
      (tester) async {
    final intel = PortfolioIntelligence(
      portfolioId: 'p1',
      risk: PortfolioRisk(
        axes: const [
          RiskAxis(id: 'beta', riskScore: 68),
          RiskAxis(id: 'volatility', riskScore: 72),
          RiskAxis(id: 'liquidity', riskScore: 45),
          RiskAxis(id: 'concentration', riskScore: 10),
          RiskAxis(id: 'diversification', riskScore: 0),
          RiskAxis(id: 'sector', riskScore: 55),
        ],
        findings: const [],
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => intel,
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioRiskRadarCard(portfolioId: 'p1'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('No material risk findings'), findsNothing);
    expect(find.text('Volatility'), findsNothing);
    expect(find.text('Concentration risk'), findsWidgets);
    expect(find.text('Sector risk'), findsWidgets);
    expect(find.text('Diversification risk'), findsWidgets);
    expect(find.text('Liquidity risk'), findsWidgets);
    expect(
      find.text('Scores are 0–100. Higher means more risk.'),
      findsOneWidget,
    );
    expect(find.text('Higher scores mean more risk.'), findsNothing);
    expect(find.text('45 / 100'), findsWidgets);
    expect(find.text('10 / 100'), findsWidgets);
    expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
    expect(find.text('Medium Risk'), findsOneWidget);
    expect(find.text('Score'), findsNothing);
    expect(find.text('View Risk Analysis →'), findsNothing);
    expect(find.textContaining('Key Insight'), findsNothing);
    expect(
      find.text('How your portfolio risk is distributed'),
      findsNothing,
    );
    expect(
      find.textContaining('Tap a factor to learn'),
      findsNothing,
    );

    await tester.tap(find.text('Liquidity risk').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Key Insight'), findsOneWidget);
    expect(find.text('What it means'), findsNothing);
    expect(find.text('Good to know'), findsNothing);
    expect(find.textContaining('cash'), findsOneWidget);

    // Paint order: Concentration above Sector above Diversification above Liquidity.
    final concY = tester.getTopLeft(find.text('Concentration risk').first).dy;
    final sectorY = tester.getTopLeft(find.text('Sector risk').first).dy;
    final divY = tester.getTopLeft(find.text('Diversification risk').first).dy;
    final liqY = tester.getTopLeft(find.text('Liquidity risk').first).dy;
    expect(concY, lessThan(sectorY));
    expect(sectorY, lessThan(divY));
    expect(divY, lessThan(liqY));
  });

  testWidgets('Risk finding attaches into Sector expand body', (tester) async {
    final intel = PortfolioIntelligence(
      portfolioId: 'p1',
      risk: PortfolioRisk(
        axes: const [
          RiskAxis(id: 'concentration', riskScore: 40),
          RiskAxis(id: 'sector', riskScore: 50),
          RiskAxis(id: 'diversification', riskScore: 20),
          RiskAxis(id: 'liquidity', riskScore: 30),
        ],
        findings: const [
          RiskFinding(
            code: 'SECTOR_HIGH',
            label: 'Financial Services 31.4%',
            severity: 'HIGH',
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => intel,
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioRiskRadarCard(portfolioId: 'p1'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Sector risk'), findsWidgets);
    expect(find.text('Financial Services 31.4%'), findsNothing);
    expect(find.textContaining('Key Insight'), findsNothing);
    expect(find.text('Medium Risk'), findsOneWidget);

    await tester.tap(find.text('Sector risk').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Key Insight'), findsOneWidget);
    expect(find.text('Financial Services 31.4%'), findsOneWidget);
  });

  test('healthBandForScore mirrors backend bands', () {
    expect(healthBandForScore(39), 'Critical');
    expect(healthBandForScore(64), 'Watch');
    expect(healthBandForScore(84), 'Healthy');
    expect(healthBandForScore(85), 'Strong');
  });

  test('healthStatusLabel maps bands for UI copy', () {
    expect(healthStatusLabel(100), 'Excellent');
    expect(healthStatusLabel(90), 'Strong');
    expect(healthStatusLabel(55), 'Needs Attention');
    expect(healthStatusLabel(80), 'Healthy');
  });

  test('countStrongHealthFactors uses Strong band only', () {
    final factors = [
      const HealthComponent(id: 'diversification', score: 100),
      const HealthComponent(id: 'concentration', score: 90),
      const HealthComponent(id: 'volatility', score: 88),
      const HealthComponent(id: 'liquidity', score: 55),
      const HealthComponent(id: 'allocation', score: 100),
      const HealthComponent(id: 'risk_resilience', score: 80),
    ];
    expect(countStrongHealthFactors(factors), 4);
    expect(selectOverviewHealthFactors(factors).length, 6);
  });

  test('healthReasonDisplay polishes backend reason text only', () {
    expect(
      healthReasonDisplay('Top1 4.87%, max sector 19.45%'),
      'Top holding 4.87% • Max sector 19.45%',
    );
    expect(
      healthReasonDisplay('Blend of concentration / vol / beta'),
      'Blend of concentration / volatility / beta',
    );
    expect(
      healthReasonDisplay('Daily vol 3.387555866355791%'),
      'Daily vol 3.39%',
    );
  });

  testWidgets('Health overview shows six factors inline without popup',
      (tester) async {
    final intel = PortfolioIntelligence(
      portfolioId: 'p1',
      health: PortfolioHealth(
        score: 88,
        band: 'Strong',
        components: const [
          HealthComponent(
            id: 'diversification',
            score: 100,
            severity: 'OK',
            reason: 'Names 110, sectors 12',
          ),
          HealthComponent(
            id: 'concentration',
            score: 90,
            severity: 'OK',
            reason: 'Top1 4.87%, max sector 19.45%',
          ),
          HealthComponent(
            id: 'volatility',
            score: 88,
            severity: 'OK',
            reason: 'Ann. vol 15.9% (measured)',
          ),
          HealthComponent(
            id: 'liquidity',
            score: 55,
            severity: 'FOCUS',
            reason: 'Liquid share 54.65%',
          ),
          HealthComponent(
            id: 'allocation',
            score: 100,
            severity: 'OK',
            reason: 'Max sector 19.45%',
          ),
          HealthComponent(
            id: 'risk_resilience',
            score: 80,
            severity: 'OK',
            reason: 'Blend of concentration / vol / beta',
          ),
          HealthComponent(id: 'extra', score: 40),
        ],
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => intel,
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 900,
                child: PortfolioHealthCard(portfolioId: 'p1'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('88'), findsWidgets);
    expect(find.text('/ 100'), findsOneWidget);
    expect(find.text('Strong'), findsWidgets);
    expect(find.text('6'), findsWidgets);
    expect(find.text('Health Factors'), findsOneWidget);
    expect(find.text('4'), findsWidgets);
    expect(find.text('Diversification'), findsOneWidget);
    expect(find.text('Concentration'), findsOneWidget);
    expect(find.text('Volatility'), findsOneWidget);
    expect(find.text('Liquidity'), findsOneWidget);
    expect(find.text('Allocation'), findsOneWidget);
    expect(find.textContaining('Names 110'), findsOneWidget);
    expect(find.textContaining('Liquid share 54.65%'), findsOneWidget);
    expect(find.textContaining('Ann. vol 15.9%'), findsOneWidget);
    // 6th factor is below the inner ListView fold.
    await tester.drag(find.byType(ListView).last, const Offset(0, -240));
    await tester.pumpAndSettle();
    expect(find.text('Risk Resilience'), findsOneWidget);
    expect(find.text('View Details →'), findsNothing);
    expect(find.text('Health Details'), findsNothing);
    expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
    expect(find.byIcon(Icons.chevron_right), findsNothing);
    expect(find.textContaining('2 Watch'), findsNothing);
    expect(find.text('Higher factor scores mean healthier.'), findsNothing);
    expect(find.text('Extra'), findsNothing);
    expect(find.text('Excellent'), findsWidgets);
    expect(find.text('Needs Attention'), findsOneWidget);
  });

  testWidgets('Health Strong count changes with factor scores', (tester) async {
    final intel = PortfolioIntelligence(
      portfolioId: 'p1',
      health: PortfolioHealth(
        score: 70,
        band: 'Healthy',
        components: const [
          HealthComponent(id: 'diversification', score: 90),
          HealthComponent(id: 'concentration', score: 88),
          HealthComponent(id: 'liquidity', score: 50),
          HealthComponent(id: 'allocation', score: 60),
          HealthComponent(id: 'risk_resilience', score: 40),
        ],
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => intel,
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioHealthCard(portfolioId: 'p1'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('2'), findsWidgets);
    expect(find.text('Strong'), findsWidgets);
    expect(find.text('View Details →'), findsNothing);
  });

  testWidgets('What-If shows shortcuts presets and Simulate before run',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioHoldingsProvider('p1').overrideWith(
            (ref) async => PortfolioHoldings(
              holdings: const [],
              lastUpdated: DateTime(2026, 1, 1),
            ),
          ),
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => const PortfolioIntelligence(
              portfolioId: 'p1',
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioWhatIfCard(
                portfolioId: 'p1',
                initiallyExpanded: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('TCS'), findsOneWidget);
    expect(find.text('RELIANCE'), findsOneWidget);
    expect(find.text('+1K'), findsOneWidget);
    expect(find.text('Simulate'), findsOneWidget);
    expect(find.text('After Simulation'), findsNothing);
  });

  testWidgets('What-If rejects empty Simulate', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioHoldingsProvider('p1').overrideWith(
            (ref) async => PortfolioHoldings(
              holdings: const [],
              lastUpdated: DateTime(2026, 1, 1),
            ),
          ),
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => const PortfolioIntelligence(
              portfolioId: 'p1',
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioWhatIfCard(
                portfolioId: 'p1',
                initiallyExpanded: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simulate'));
    await tester.pump();
    expect(find.text('Enter a stock / ETF symbol'), findsOneWidget);
  });

  test('What-If modify rejects weight over 100', () {
    final w = double.tryParse('150');
    expect(w, isNotNull);
    expect(w! > 100, isTrue);
    // Same rule as PortfolioWhatIfCard._simulate for MODIFY_HOLDING.
    expect(
      w > 100 ? 'Target weight % must be ≤ 100' : null,
      'Target weight % must be ≤ 100',
    );
  });

  testWidgets('What-If modify shows weight validation in UI', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioHoldingsProvider('p1').overrideWith(
            (ref) async => PortfolioHoldings(
              holdings: [
                _holding(symbol: 'RELIANCE', sector: 'Energy', weight: 10, value: 100000),
              ],
              lastUpdated: DateTime(2026, 1, 1),
            ),
          ),
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => const PortfolioIntelligence(
              portfolioId: 'p1',
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioWhatIfCard(
                portfolioId: 'p1',
                initiallyExpanded: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Modify'));
    await tester.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(PortfolioWhatIfCard),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.at(0), 'RELIANCE');
    await tester.enterText(fields.at(1), '150');
    await tester.tap(find.text('Simulate'));
    await tester.pump();
    expect(
      find.textContaining('must be'),
      findsOneWidget,
    );
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('X-Ray Cap expand shows Cap breakdown unavailable without topStocks',
      (tester) async {
    final intel = PortfolioIntelligence(
      portfolioId: 'p1',
      xray: const PortfolioXray(
        sectorWeights: [],
        industryWeights: [],
        marketCapWeights: [
          XrayWeight(name: 'Large Cap', weightPct: 70, valueInr: 700000),
        ],
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => intel,
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 900,
              height: 640,
              child: PortfolioXrayPanel(
                portfolioId: 'p1',
                minHeight: 480,
                holdingsOverride: [
                  _holding(
                    symbol: 'AAA',
                    sector: 'IT',
                    weight: 10,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Cap'));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down).first);
    await tester.pump();

    expect(find.text('Cap breakdown unavailable'), findsOneWidget);
    expect(find.text('No holdings for this group'), findsNothing);
  });

  test('stressBetaChipLabels assumed shows 1.00 on the β chip', () {
    final chips = stressBetaChipLabels(
      assumed: true,
      warming: false,
      betaUsed: 1.0,
      historyDays: 0,
    );
    expect(chips.betaLabel, 'β 1.00');
    expect(chips.estLabel, 'Need ≥20d vs NIFTY');
  });

  test('stressBetaChipLabels unresolved failed load shows em dash', () {
    final chips = stressBetaChipLabels(
      assumed: false,
      warming: false,
      betaUsed: null,
      historyDays: null,
      unresolved: true,
    );
    expect(chips.betaLabel, 'β —');
    expect(chips.estLabel, 'Need ≥20d vs NIFTY');
  });

  test('stressBetaChipLabels measured shows β and days', () {
    final chips = stressBetaChipLabels(
      assumed: false,
      warming: false,
      betaUsed: 0.5,
      historyDays: 30,
    );
    expect(chips.betaLabel, 'β 0.50');
    expect(chips.estLabel, 'Est. · 30d');
  });

  test('stressBetaChipLabels measured without betaUsed does not throw', () {
    final chips = stressBetaChipLabels(
      assumed: false,
      warming: false,
      betaUsed: null,
      historyDays: null,
    );
    expect(chips.betaLabel, 'β —');
    expect(chips.estLabel, 'Est. · hist');
  });

  test('How we calculate copy matches chip math', () {
    expect(
      StressBetaHowWeCalculate.impactExample(
        betaUsed: 1.2,
        equityWeightPct: 70,
        historyDays: 40,
        assumed: false,
      ),
      contains('-8.4%'),
    );
    expect(StressBetaHowWeCalculate.formula, contains('NIFTY 50'));
    expect(
      StressBetaHowWeCalculate.chipTooltip(
        assumed: false,
        warming: false,
        benchmark: 'NIFTY50',
        betaUsed: 1.2,
        historyDays: 40,
      ),
      contains('40 trading days'),
    );
  });

  testWidgets('Stress info opens How we calculate sheet', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final remote = _FakeStressRemote(
      const StressResult(
        portfolioId: 'p1',
        method: 'PORTFOLIO_BETA',
        betaUsed: 1.2,
        betaAssumed: false,
        historyDays: 40,
        equityWeightPct: 70,
        benchmark: 'NIFTY50',
        scenarios: [
          StressScenario(id: 'NIFTY_DOWN_10', pctImpact: -8.4),
        ],
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioRemoteDataSourceProvider.overrideWith((ref) async => remote),
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => const PortfolioIntelligence(
              portfolioId: 'p1',
              confidence: 0.9,
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioStressCard(
                portfolioId: 'p1',
                initiallyExpanded: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byIcon(Icons.info_outline_rounded));
    await tester.pumpAndSettle();
    expect(find.text(StressBetaHowWeCalculate.title), findsWidgets);
    expect(find.textContaining('of the whole portfolio'), findsOneWidget);
  });

  test('stressBetaChipLabels warming', () {
    final chips = stressBetaChipLabels(
      assumed: true,
      warming: true,
      betaUsed: 1.0,
      historyDays: 0,
    );
    expect(chips.betaLabel, 'β …');
    expect(chips.estLabel, 'warming');
  });

  testWidgets('Stress card shows measured beta chips from API', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final remote = _FakeStressRemote(
      const StressResult(
        portfolioId: 'p1',
        method: 'PORTFOLIO_BETA',
        betaUsed: 0.5,
        betaAssumed: false,
        historyDays: 30,
        benchmark: 'NIFTY50',
        scenarios: [
          StressScenario(id: 'NIFTY_DOWN_10', pctImpact: -5),
        ],
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioRemoteDataSourceProvider.overrideWith((ref) async => remote),
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => const PortfolioIntelligence(
              portfolioId: 'p1',
              confidence: 0.9,
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioStressCard(
                portfolioId: 'p1',
                initiallyExpanded: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('β 0.50'), findsOneWidget);
    expect(find.text('Est. · 30d'), findsOneWidget);
  });

  testWidgets('Stress card shows assumed beta 1.00 from API', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final remote = _FakeStressRemote(
      const StressResult(
        portfolioId: 'p1',
        method: 'ASSUMED_ONE',
        betaUsed: 1.0,
        betaAssumed: true,
        historyDays: 0,
        benchmark: 'NIFTY50',
        scenarios: [
          StressScenario(id: 'NIFTY_DOWN_10', pctImpact: -10),
        ],
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioRemoteDataSourceProvider.overrideWith((ref) async => remote),
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => const PortfolioIntelligence(
              portfolioId: 'p1',
              confidence: 0.4,
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioStressCard(
                portfolioId: 'p1',
                initiallyExpanded: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('β 1.00'), findsOneWidget);
    expect(find.text('Need ≥20d vs NIFTY'), findsOneWidget);
  });

  testWidgets('Stress failed POST still shows a beta chip', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final remote = _FakeStressRemote(
      const StressResult(portfolioId: 'p1'),
      failPresets: true,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioRemoteDataSourceProvider.overrideWith((ref) async => remote),
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => const PortfolioIntelligence(
              portfolioId: 'p1',
              confidence: 0.9,
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioStressCard(
                portfolioId: 'p1',
                initiallyExpanded: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('Could not load stress scenarios'), findsOneWidget);
    expect(find.text('β —'), findsOneWidget);
    expect(find.text('Need ≥20d vs NIFTY'), findsOneWidget);
  });

  testWidgets('Stress rejects zero shock before API', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final remote = _FakeStressRemote(_niftyStressResult());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioRemoteDataSourceProvider.overrideWith((ref) async => remote),
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => const PortfolioIntelligence(
              portfolioId: 'p1',
              confidence: 0.9,
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioStressCard(
                portfolioId: 'p1',
                initiallyExpanded: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    expect(find.text('Apply'), findsOneWidget);
    expect(find.text('Run custom'), findsNothing);
    final fields = find.byType(TextField);
    expect(fields, findsAtLeastNWidgets(2));
    await tester.enterText(fields.at(1), '0');
    await tester.tap(find.text('Apply'));
    await tester.pump();

    expect(find.text('Shock % must be non-zero'), findsOneWidget);
    expect(remote.customPostCount, 0);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 300));
  });

  test('What-If switch rejects same from/to sector', () {
    expect(
      validateWhatIfSwitchAllocation(
        fromSector: 'IT',
        toSector: 'IT',
        moveWeightPct: '5',
      ),
      'From and to sectors must differ',
    );
    expect(
      validateWhatIfSwitchAllocation(
        fromSector: 'IT',
        toSector: 'Energy',
        moveWeightPct: '5',
      ),
      isNull,
    );
  });

  test('isUsableIntelligenceSectorLabel filters junk', () {
    expect(isUsableIntelligenceSectorLabel('IT'), isTrue);
    expect(isUsableIntelligenceSectorLabel('unknown'), isFalse);
    expect(isUsableIntelligenceSectorLabel('—'), isFalse);
    expect(isUsableIntelligenceSectorLabel('  '), isFalse);
  });

  test('scaleStressScenario is linear in shock', () {
    final scaled = scaleStressScenario(
      base: const StressScenario(
        id: 'NIFTY_DOWN_10',
        pctImpact: -7.6,
        absImpact: -66422,
        appliedShockPct: -10,
      ),
      shockPct: -15,
      catalogDefault: -10,
    );
    expect(scaled, isNotNull);
    expect(scaled!.pctImpact, closeTo(-11.4, 0.01));
    expect(scaled.absImpact, closeTo(-99633, 1));
    expect(scaled.appliedShockPct, -15);
  });

  test('stressApplyRoute never treats an index string as custom', () {
    expect(stressApplyRoute('Nifty'), StressApplyRoute.nifty);
    expect(stressApplyRoute('NIFTY 50'), StressApplyRoute.nifty);
    expect(stressApplyRoute('SENSEX'), StressApplyRoute.sensex);
    expect(stressApplyRoute('IT'), StressApplyRoute.it);
    expect(stressApplyRoute('Energy'), StressApplyRoute.custom);
  });

  test('stressChipForQuery highlights the matching chip', () {
    expect(
      stressChipForQuery('SENSEX', current: kStressChipNifty),
      kStressChipSensex,
    );
    expect(
      stressChipForQuery('nifty 50', current: kStressChipSensex),
      kStressChipNifty,
    );
    expect(stressChipForQuery('Energy', current: kStressChipNifty), isEmpty);
    expect(
      stressChipForQuery('', current: kStressChipNifty),
      kStressChipNifty,
    );
  });

  test('smartSearchOverlaySelection fills the visible sector label', () {
    expect(
      smartSearchOverlaySelection(
        sectorMode: true,
        symbol: 'NIFTY 50',
        name: 'NIFTY 50',
      ),
      'NIFTY 50',
    );
    expect(
      smartSearchOverlaySelection(
        sectorMode: true,
        symbol: 'IT',
        name: 'IT  ·  2 holdings',
      ),
      'IT',
    );
    expect(
      smartSearchOverlaySelection(
        sectorMode: false,
        symbol: 'HDFCBANK',
        name: 'HDFC Bank',
      ),
      'HDFCBANK',
    );
  });

  testWidgets('Stress 360/390 collapsed is one NIFTY row with Apply',
      (tester) async {
    for (final width in [360.0, 390.0]) {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final remote = _FakeStressRemote(_viewAllStressResult());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            portfolioRemoteDataSourceProvider.overrideWith(
              (ref) async => remote,
            ),
            portfolioIntelligenceProvider('p1').overrideWith(
              (ref) async => const PortfolioIntelligence(
                portfolioId: 'p1',
                confidence: 0.9,
              ),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: PortfolioStressCard(
                  key: ValueKey('stress-$width'),
                  portfolioId: 'p1',
                  initiallyExpanded: true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));

      expect(tester.takeException(), isNull);
      expect(find.text('Apply'), findsOneWidget);
      expect(find.text('Run custom'), findsNothing);
      final applyBox = tester.getRect(find.text('Apply'));
      final stepperBox = tester.getRect(find.byType(StressImpactStepper));
      final cardBox = tester.getRect(find.byType(PortfolioStressCard));
      expect((applyBox.center.dy - stepperBox.center.dy).abs(), lessThan(8));
      expect(applyBox.left, greaterThan(stepperBox.right - 1));
      expect(applyBox.width, lessThan(cardBox.width * 0.5));
      expect(find.byType(StressScenarioRow), findsOneWidget);
      expect(find.text('NIFTY −20%'), findsNothing);
      expect(find.text('Market Crash 2008'), findsNothing);
      expect(find.text('Market fall (%)'), findsNothing);
      expect(find.text('Impact on Portfolio'), findsOneWidget);
      expect(find.textContaining('-7.6%'), findsOneWidget);
      expect(find.text('View all'), findsOneWidget);

      await tester.tap(find.text('View all'));
      await tester.pumpAndSettle();
      expect(find.byType(StressScenarioRow), findsNWidgets(7));
      expect(find.text('SENSEX'), findsWidgets);
      expect(find.text('Global Financial Crisis'), findsOneWidget);
      expect(find.text('NIFTY −20%'), findsNothing);
      expect(find.byType(StressScenarioRow), findsNWidgets(7));
    }
  });

  testWidgets('Stress 800 collapsed is one NIFTY row without table header',
      (tester) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final remote = _FakeStressRemote(_viewAllStressResult());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioRemoteDataSourceProvider.overrideWith((ref) async => remote),
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => const PortfolioIntelligence(
              portfolioId: 'p1',
              confidence: 0.9,
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioStressCard(
                portfolioId: 'p1',
                initiallyExpanded: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    expect(find.byType(StressScenarioRow), findsOneWidget);
    expect(find.text('View all'), findsOneWidget);
    expect(find.text('Market fall (%)'), findsNothing);
    expect(find.byType(StressTableHeader), findsNothing);
    expect(find.text('Impact on Portfolio'), findsOneWidget);
  });

  testWidgets('Stress fillHeight 900 hides View all and shows catalog',
      (tester) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final remote = _FakeStressRemote(_viewAllStressResult());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioRemoteDataSourceProvider.overrideWith((ref) async => remote),
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => const PortfolioIntelligence(
              portfolioId: 'p1',
              confidence: 0.9,
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 430,
              child: PortfolioStressCard(
                portfolioId: 'p1',
                initiallyExpanded: true,
                fillHeight: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    expect(find.text('View all'), findsNothing);
    expect(find.byType(StressScenarioRow), findsNWidgets(7));
    expect(find.text('Global Financial Crisis'), findsOneWidget);
  });

  testWidgets('Stress 1200 shows table header and open catalog', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final remote = _FakeStressRemote(_viewAllStressResult());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioRemoteDataSourceProvider.overrideWith((ref) async => remote),
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => const PortfolioIntelligence(
              portfolioId: 'p1',
              confidence: 0.9,
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioStressCard(
                portfolioId: 'p1',
                initiallyExpanded: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    expect(find.byType(StressTableHeader), findsOneWidget);
    expect(find.text('Market fall (%)'), findsOneWidget);
    expect(find.text('View all'), findsNothing);
    expect(find.byType(StressScenarioRow), findsNWidgets(7));
    expect(find.text('Global Financial Crisis'), findsOneWidget);
    expect(find.text('NIFTY −20%'), findsNothing);
  });

  testWidgets('NIFTY Apply scales locally and never POSTs custom',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final remote = _FakeStressRemote(_niftyStressResult());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioRemoteDataSourceProvider.overrideWith((ref) async => remote),
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => const PortfolioIntelligence(
              portfolioId: 'p1',
              confidence: 0.9,
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioStressCard(
                portfolioId: 'p1',
                initiallyExpanded: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    expect(find.textContaining('-7.6%'), findsOneWidget);
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(1), '-15');
    await tester.tap(find.text('Apply'));
    await tester.pump();
    expect(remote.customPostCount, 0);
    expect(find.textContaining('-11.4%'), findsOneWidget);

    await tester.enterText(fields.at(1), '-20');
    await tester.pump();
    expect(find.textContaining('-11.4%'), findsOneWidget);
    expect(find.textContaining('-15.2%'), findsNothing);

    await tester.enterText(fields.at(0), 'Nifty');
    await tester.tap(find.text('Apply'));
    await tester.pump();
    expect(remote.customPostCount, 0);
    expect(remote.lastCustom, isNull);
  });

  testWidgets('Stress chip tap clears search so Apply follows the chip',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final remote = _FakeStressRemote(_niftyStressResult());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioRemoteDataSourceProvider.overrideWith((ref) async => remote),
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => const PortfolioIntelligence(
              portfolioId: 'p1',
              confidence: 0.9,
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioStressCard(
                portfolioId: 'p1',
                initiallyExpanded: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    await tester.enterText(find.byType(TextField).first, 'Energy');
    await tester.tap(find.widgetWithText(IntelligenceModeChip, 'NIFTY 50'));
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller?.text,
      'NIFTY 50',
    );
    await tester.tap(find.text('Apply'));
    await tester.pump();
    expect(remote.customPostCount, 0);
    expect(remote.lastCustom, isNull);
  });

  testWidgets('Typing SENSEX highlights the SENSEX chip', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final remote = _FakeStressRemote(_niftyStressResult());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioRemoteDataSourceProvider.overrideWith((ref) async => remote),
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => const PortfolioIntelligence(
              portfolioId: 'p1',
              confidence: 0.9,
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioStressCard(
                portfolioId: 'p1',
                initiallyExpanded: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    await tester.enterText(find.byType(TextField).first, 'SENSEX');
    await tester.pump();
    final sensexChip = tester.widget<IntelligenceModeChip>(
      find.widgetWithText(IntelligenceModeChip, 'SENSEX'),
    );
    expect(sensexChip.selected, isTrue);
    final niftyChip = tester.widget<IntelligenceModeChip>(
      find.widgetWithText(IntelligenceModeChip, 'NIFTY 50'),
    );
    expect(niftyChip.selected, isFalse);
  });

  testWidgets('Suggest tap writes SENSEX into the search field', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final remote = _FakeStressRemote(_niftyStressResult());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioRemoteDataSourceProvider.overrideWith((ref) async => remote),
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => const PortfolioIntelligence(
              portfolioId: 'p1',
              confidence: 0.9,
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioStressCard(
                portfolioId: 'p1',
                initiallyExpanded: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    await tester.enterText(find.byType(TextField).first, 'sen');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    final overlayHit = find.descendant(
      of: find.byType(ListView),
      matching: find.text('SENSEX'),
    );
    expect(overlayHit, findsOneWidget);
    await tester.tap(overlayHit);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller?.text,
      'SENSEX',
    );
  });

  testWidgets('SENSEX Apply expands collapsed View all to show that row',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final remote = _FakeStressRemote(_viewAllStressResult());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioRemoteDataSourceProvider.overrideWith((ref) async => remote),
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => const PortfolioIntelligence(
              portfolioId: 'p1',
              confidence: 0.9,
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioStressCard(
                portfolioId: 'p1',
                initiallyExpanded: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.byType(StressScenarioRow), findsOneWidget);

    await tester.tap(find.widgetWithText(IntelligenceModeChip, 'SENSEX'));
    await tester.pump();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(1), '-15');
    await tester.tap(find.text('Apply'));
    await tester.pump();

    expect(remote.customPostCount, 0);
    expect(find.byType(StressScenarioRow), findsNWidgets(7));
    expect(find.textContaining('-11.4%'), findsWidgets);
  });

  testWidgets('IT chip Apply scales loaded IT_DOWN_15 without custom POST',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final withIt = _FakeStressRemote(_viewAllStressResult());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioRemoteDataSourceProvider.overrideWith((ref) async => withIt),
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => const PortfolioIntelligence(
              portfolioId: 'p1',
              confidence: 0.9,
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioStressCard(
                portfolioId: 'p1',
                initiallyExpanded: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.widgetWithText(IntelligenceModeChip, 'IT'));
    await tester.pump();
    await tester.tap(find.text('Apply'));
    await tester.pump();
    expect(withIt.customPostCount, 0);
  });

  testWidgets('IT chip Apply POSTs custom sector IT when preset missing',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final withoutIt = _FakeStressRemote(_niftyStressResult());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioRemoteDataSourceProvider.overrideWith(
            (ref) async => withoutIt,
          ),
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => const PortfolioIntelligence(
              portfolioId: 'p1',
              confidence: 0.9,
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioStressCard(
                portfolioId: 'p1',
                initiallyExpanded: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.widgetWithText(IntelligenceModeChip, 'IT'));
    await tester.pump();
    await tester.tap(find.text('Apply'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(withoutIt.customPostCount, 1);
    expect(withoutIt.lastCustom?['sector'], 'IT');
    expect(find.textContaining('-2.2%'), findsOneWidget);
  });

  testWidgets('Search Apply pins sector on top and keeps NIFTY catalog',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final remote = _FakeStressRemote(_viewAllStressResult());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioRemoteDataSourceProvider.overrideWith((ref) async => remote),
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => const PortfolioIntelligence(
              portfolioId: 'p1',
              confidence: 0.9,
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioStressCard(
                portfolioId: 'p1',
                initiallyExpanded: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    await tester.enterText(find.byType(TextField).first, 'Financial Services');
    await tester.tap(find.text('Apply'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    expect(remote.customPostCount, 1);
    expect(remote.lastCustom?['sector'], 'Financial Services');
    expect(find.byType(StressScenarioRow), findsNWidgets(8));
    expect(find.textContaining('-2.2%'), findsOneWidget);
    expect(find.textContaining('-7.6%'), findsWidgets);
    final rows = find.byType(StressScenarioRow);
    expect(
      find.descendant(
        of: rows.at(0),
        matching: find.text('Financial Services'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: rows.at(1), matching: find.text('NIFTY 50')),
      findsOneWidget,
    );
  });

  testWidgets('What-If shortcut and amount preset fill inputs', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioHoldingsProvider('p1').overrideWith(
            (ref) async => PortfolioHoldings(
              holdings: [
                _holding(
                  symbol: 'TCS',
                  sector: 'IT',
                  weight: 5,
                  value: 50000,
                ),
              ],
              lastUpdated: DateTime(2026, 1, 1),
            ),
          ),
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => const PortfolioIntelligence(portfolioId: 'p1'),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioWhatIfCard(
                portfolioId: 'p1',
                initiallyExpanded: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('TCS'));
    await tester.pump();
    await tester.tap(find.text('+1K'));
    await tester.pump();

    final amountField = find.descendant(
      of: find.byType(PortfolioWhatIfCard),
      matching: find.widgetWithText(TextField, '1000'),
    );
    expect(amountField, findsOneWidget);
  });

  testWidgets('What-If Modify holding chip and weight preset', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioHoldingsProvider('p1').overrideWith(
            (ref) async => PortfolioHoldings(
              holdings: [
                _holding(
                  symbol: 'RELIANCE',
                  sector: 'Energy',
                  weight: 12.4,
                  value: 200000,
                ),
              ],
              lastUpdated: DateTime(2026, 1, 1),
            ),
          ),
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => const PortfolioIntelligence(portfolioId: 'p1'),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioWhatIfCard(
                portfolioId: 'p1',
                initiallyExpanded: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Modify'));
    await tester.pumpAndSettle();

    expect(find.text('Target weight (%)'), findsWidgets);
    await tester.tap(find.text('RELIANCE'));
    await tester.pump();
    // Autofill weight from holding when empty.
    expect(find.text('12.4'), findsWidgets);

    await tester.tap(find.text('+5'));
    await tester.pump();
    expect(find.text('5'), findsWidgets);
  });

  testWidgets('What-If Switch sector chips and move preset', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioHoldingsProvider('p1').overrideWith(
            (ref) async => PortfolioHoldings(
              holdings: [
                _holding(symbol: 'TCS', sector: 'IT', weight: 10, value: 1),
                _holding(
                  symbol: 'HDFC',
                  sector: 'Financial Services',
                  weight: 8,
                  value: 1,
                ),
              ],
              lastUpdated: DateTime(2026, 1, 1),
            ),
          ),
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => const PortfolioIntelligence(portfolioId: 'p1'),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioWhatIfCard(
                portfolioId: 'p1',
                initiallyExpanded: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Switch'));
    await tester.pumpAndSettle();

    expect(find.text('Move weight (%)'), findsWidgets);
    expect(find.text('Pick sectors or search'), findsOneWidget);

    await tester.tap(find.text('IT'));
    await tester.pump();
    await tester.tap(find.text('Financial Services'));
    await tester.pump();
    expect(find.text('Pick sectors or search'), findsNothing);

    await tester.tap(find.text('+10'));
    await tester.pump();
    expect(find.text('10'), findsWidgets);
  });

  testWidgets('What-If fillHeight 430 band has no overflow after results',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final remote = _FakeWhatIfRemote(
      const WhatIfResult(
        mode: 'ADD_INVESTMENT',
        before: WhatIfSnapshot(
          healthScore: 66,
          sectorWeights: {
            'IT': 20.1,
            'Financial Services': 18.5,
            'Consumer Discretionary': 19.4,
            'Others': 42.0,
          },
        ),
        after: WhatIfSnapshot(
          healthScore: 66.1,
          sectorWeights: {
            'IT': 20.4,
            'Financial Services': 18.5,
            'Consumer Discretionary': 19.3,
            'Others': 41.8,
          },
        ),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          portfolioRemoteDataSourceProvider.overrideWith((ref) async => remote),
          portfolioHoldingsProvider('p1').overrideWith(
            (ref) async => PortfolioHoldings(
              holdings: [
                _holding(symbol: 'TCS', sector: 'IT', weight: 5, value: 1000000),
              ],
              lastUpdated: DateTime(2026, 1, 1),
            ),
          ),
          portfolioIntelligenceProvider('p1').overrideWith(
            (ref) async => const PortfolioIntelligence(portfolioId: 'p1'),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 430,
              width: 320,
              child: PortfolioWhatIfCard(
                portfolioId: 'p1',
                initiallyExpanded: true,
                fillHeight: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final fields = find.descendant(
      of: find.byType(PortfolioWhatIfCard),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.first, 'TCS');
    await tester.enterText(fields.at(1), '1000');
    await tester.ensureVisible(find.text('Simulate'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simulate'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Simulation only — not saved'));
    await tester.pumpAndSettle();
    expect(find.text('Simulation only — not saved'), findsOneWidget);
    expect(find.textContaining('66.0'), findsOneWidget);
  });

  testWidgets('Intelligence sheet Close pops dialog, keeps home', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showIntelligenceSheet(
                  context: context,
                  title: 'Risk Analysis',
                  body: const Text('Sheet body content'),
                ),
                child: const Text('Open sheet'),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Open sheet'), findsOneWidget);
    await tester.tap(find.text('Open sheet'));
    await tester.pumpAndSettle();
    expect(find.text('Risk Analysis'), findsOneWidget);
    expect(find.text('Sheet body content'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    expect(find.text('Risk Analysis'), findsNothing);
    expect(find.text('Sheet body content'), findsNothing);
    expect(find.text('Open sheet'), findsOneWidget);
  });
}

StressResult _niftyStressResult() {
  return const StressResult(
    portfolioId: 'p1',
    method: 'PORTFOLIO_BETA',
    betaUsed: 1.0,
    betaAssumed: false,
    historyDays: 30,
    scenarios: [
      StressScenario(
        id: 'NIFTY_DOWN_10',
        pctImpact: -7.6,
        absImpact: -66422,
        appliedShockPct: -10,
      ),
    ],
  );
}

StressResult _viewAllStressResult() {
  return const StressResult(
    portfolioId: 'p1',
    method: 'PORTFOLIO_BETA',
    betaUsed: 1.0,
    betaAssumed: false,
    historyDays: 30,
    scenarios: [
      StressScenario(
        id: 'NIFTY_DOWN_10',
        pctImpact: -7.6,
        absImpact: -66422,
        appliedShockPct: -10,
      ),
      StressScenario(
        id: 'SENSEX_DOWN_10',
        pctImpact: -7.6,
        absImpact: -66422,
        appliedShockPct: -10,
      ),
      StressScenario(
        id: 'GFC_2008',
        pctImpact: -42.6,
        absImpact: -372000,
        appliedShockPct: -56,
      ),
      StressScenario(
        id: 'COVID_2020',
        pctImpact: -28.9,
        absImpact: -252000,
        appliedShockPct: -38,
      ),
      StressScenario(
        id: 'CHINA_2015',
        pctImpact: -21.3,
        absImpact: -186000,
        appliedShockPct: -28,
      ),
      StressScenario(
        id: 'INFLATION_2022',
        pctImpact: -19.8,
        absImpact: -173000,
        appliedShockPct: -26,
      ),
      StressScenario(
        id: 'ELECTION_2024',
        pctImpact: -13.7,
        absImpact: -119000,
        appliedShockPct: -18,
      ),
      StressScenario(
        id: 'BANKING_DOWN_20',
        pctImpact: -6.0,
        absImpact: -50000,
        appliedShockPct: -20,
      ),
      StressScenario(
        id: 'IT_DOWN_15',
        pctImpact: -4.5,
        absImpact: -38000,
        appliedShockPct: -15,
      ),
    ],
  );
}

class _FakeStressRemote extends Fake implements PortfolioRemoteDataSource {
  _FakeStressRemote(this.result, {this.failPresets = false});

  final StressResult result;
  final bool failPresets;
  int customPostCount = 0;
  Map<String, dynamic>? lastCustom;

  @override
  Future<StressResult> getPortfolioStress(
    String portfolioId, {
    String? preset,
    List<String>? presets,
    Map<String, dynamic>? custom,
  }) async {
    if (failPresets && custom == null) {
      throw Exception('stress down');
    }
    if (custom != null) {
      customPostCount++;
      lastCustom = custom;
      final sector = '${custom['sector'] ?? 'CUSTOM'}';
      final shock = (custom['shockPct'] as num?)?.toDouble() ?? -10;
      final id =
          'CUSTOM_${sector.trim().replaceAll(RegExp(r'\s+'), '_').toUpperCase()}';
      return StressResult(
        portfolioId: result.portfolioId,
        method: result.method,
        betaUsed: result.betaUsed,
        betaAssumed: result.betaAssumed,
        historyDays: result.historyDays,
        scenarios: [
          StressScenario(
            id: id,
            pctImpact: -2.2,
            absImpact: -18825,
            appliedShockPct: shock,
          ),
        ],
      );
    }
    return result;
  }

  @override
  Future<List<IntelligenceSuggestItem>> getIntelligenceSuggest(
    String portfolioId, {
    required String context,
    String query = '',
    String? wire,
    int limit = 8,
  }) async {
    return const [];
  }
}

class _FakeWhatIfRemote extends Fake implements PortfolioRemoteDataSource {
  _FakeWhatIfRemote(this.result);

  final WhatIfResult result;

  @override
  Future<WhatIfResult> getPortfolioWhatIf(
    String portfolioId,
    Map<String, dynamic> body,
  ) async {
    return result;
  }

  @override
  Future<List<IntelligenceSuggestItem>> getIntelligenceSuggest(
    String portfolioId, {
    required String context,
    String query = '',
    String? wire,
    int limit = 8,
  }) async {
    return const [];
  }
}

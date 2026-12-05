import 'package:am_design_system/am_design_system.dart';
import 'package:am_portfolio_ui/features/portfolio/internal/data/dtos/cas_dto.dart';
import 'package:am_portfolio_ui/features/portfolio/internal/domain/entities/portfolio_holding.dart';
import 'package:am_portfolio_ui/features/portfolio/internal/domain/entities/portfolio_intelligence.dart';
import 'package:am_portfolio_ui/features/portfolio/presentation/web/pages/portfolio_holdings_web_page.dart';
import 'package:am_portfolio_ui/features/portfolio/presentation/widgets/intelligence/portfolio_xray_panel.dart';
import 'package:am_portfolio_ui/features/portfolio/presentation/widgets/intelligence/xray_holdings_overlay_sheet.dart';
import 'package:am_portfolio_ui/features/portfolio/providers/cas_providers.dart';
import 'package:am_portfolio_ui/features/portfolio/providers/portfolio_intelligence_providers.dart';
import 'package:am_portfolio_ui/features/portfolio/providers/portfolio_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

PortfolioHolding _holding({
  required String symbol,
  required double value,
  required double weight,
  double invested = 0,
  double gainLoss = 0,
  double gainLossPct = 0,
  double todayPct = 0,
  bool hasToday = true,
  String sector = 'Consumer Discretionary',
  String industry = 'Retail',
}) {
  return PortfolioHolding(
    id: symbol,
    symbol: symbol,
    name: '$symbol Ltd',
    companyName: '$symbol Limited',
    sector: sector,
    industry: industry,
    quantity: 10,
    avgPrice: invested > 0 ? invested / 10 : 0,
    currentPrice: value / 10,
    investedAmount: invested,
    currentValue: value,
    totalGainLoss: gainLoss,
    totalGainLossPercentage: gainLossPct,
    todayChange: value * (todayPct / 100),
    todayChangePercentage: todayPct,
    hasTodayChange: hasToday,
    portfolioWeight: weight,
  );
}

void main() {
  testWidgets(
    'Scoped overlay covers portfolio content pane without blocking sidebar nav',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var sidebarHoldingsTapped = 0;
      final controller = ScopedContentOverlayController();
      addTearDown(controller.dispose);

      final holdings = List.generate(
        8,
        (i) => _holding(
          symbol: 'SYM$i',
          value: 100000.0 - (i * 5000),
          weight: 5.0 - (i * 0.4),
          invested: 80000.0,
          gainLoss: 20000.0 - (i * 5000),
          gainLossPct: 25.0 - (i * 5.0),
        ),
      );
      const intel = PortfolioIntelligence(
        portfolioId: 'p1',
        xray: PortfolioXray(
          sectorWeights: [
            XrayWeight(
              name: 'Consumer Discretionary',
              weightPct: 24.0,
              valueInr: 620000,
            ),
          ],
          industryWeights: [],
          marketCapWeights: [],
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
            theme: ThemeData.dark(),
            home: UnifiedSidebarScaffold(
              title: 'Portfolio',
              contentOverlayController: controller,
              items: [
                SecondarySidebarItem(
                  title: 'Overview',
                  icon: Icons.dashboard_outlined,
                  isSelected: true,
                  onTap: () {},
                ),
                SecondarySidebarItem(
                  title: 'Holdings',
                  icon: Icons.pie_chart,
                  isSelected: false,
                  onTap: () {
                    controller.dismiss();
                    sidebarHoldingsTapped++;
                  },
                ),
              ],
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: PortfolioXrayPanel(
                  portfolioId: 'p1',
                  minHeight: 480,
                  // ignore: deprecated_member_use_from_same_package
                  holdingsOverride: holdings,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.text('Consumer Discretionary'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.ensureVisible(find.text('+3 more'));
      await tester.pump();
      await tester.tap(find.text('+3 more'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // Overlay should be mounted inside the content pane with the popup visible.
      expect(controller.isShowing, isTrue);
      expect(find.byType(XrayHoldingsDrilldownSheet), findsOneWidget);
      expect(find.textContaining('8 holdings'), findsOneWidget);
      expect(find.text('SYM7'), findsOneWidget);

      // Left sidebar nav item remains uncovered and clickable.
      await tester.tap(find.text('Holdings'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(sidebarHoldingsTapped, 1);
      expect(controller.isShowing, isFalse);
      expect(find.byType(XrayHoldingsDrilldownSheet), findsNothing);
    },
  );

  testWidgets(
    'X-Ray popup caps at 20 per page, paginates, sorts by header click, filters, and closes via Esc/Close',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 860);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // 25 holdings: STOCK00 has lowest weight (0.5%) & highest value? Make values reversed from weights
      // so sorting by % GRP vs Value vs Symbol changes the visible first row!
      final holdings = List.generate(
        25,
        (i) {
          final idx = i.toString().padLeft(2, '0');
          return _holding(
            symbol: 'STK$idx',
            // Highest weight on STK00 (25.0%), lowest weight on STK24 (1.0%)
            weight: 25.0 - i,
            // Lowest current value on STK00 (10k), highest on STK24 (250k)
            value: 10000.0 * (i + 1),
            invested: 50000.0,
            gainLoss: i.isEven ? 15000.0 : -12000.0,
            gainLossPct: i.isEven ? 30.0 : -24.0,
            todayPct: (i - 10) * 0.5,
          );
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () => showXrayHoldingsDrilldown(
                      context: context,
                      portfolioId: 'p1',
                      weight: const XrayWeight(
                        name: 'Consumer Discretionary',
                        weightPct: 100,
                        valueInr: 3250000,
                      ),
                      tab: 0,
                      color: Colors.amber,
                      groupPct: 100,
                      initialHoldings: holdings,
                      hasHoldingsOverride: true,
                    ),
                    child: const Text('Open X-Ray'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open X-Ray'));
      await tester.pumpAndSettle();

      // Page 1 shows 20 of 25 sorted by % GRP descending (STK00 first, STK24 on page 2).
      expect(find.text('1–20 of 25'), findsOneWidget);
      expect(find.text('1 / 2'), findsOneWidget);
      expect(find.text('STK00'), findsOneWidget);
      expect(find.text('STK24'), findsNothing);

      // Navigate to page 2 -> shows remaining 5 items including STK24.
      await tester.tap(find.byTooltip('Next'));
      await tester.pumpAndSettle();
      expect(find.text('21–25 of 25'), findsOneWidget);
      expect(find.text('2 / 2'), findsOneWidget);
      expect(find.text('STK24'), findsOneWidget);

      // Return to page 1 and sort by Value ascending (first tap sorts ascending -> STK00) then descending (STK24 first!).
      await tester.tap(find.byTooltip('Previous'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Value'));
      await tester.pumpAndSettle();
      expect(find.text('STK00'), findsOneWidget);

      await tester.tap(find.text('Value'));
      await tester.pumpAndSettle();
      expect(find.text('STK24'), findsOneWidget);

      // Profit filter reduces 25 items to 13 even-indexed holdings (0, 2, ..., 24).
      await tester.tap(find.text('Profit'));
      await tester.pumpAndSettle();
      expect(find.text('1–13 of 13'), findsOneWidget);

      // Search filters to single matching row.
      await tester.enterText(find.byType(TextField), 'STK24');
      await tester.pumpAndSettle();
      expect(find.text('1–1 of 1'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ListView),
          matching: find.text('STK24'),
        ),
        findsOneWidget,
      );

      // Close button dismisses popup cleanly.
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(XrayHoldingsDrilldownSheet), findsNothing);
    },
  );

  testWidgets(
    'X-Ray zero-cost popup hides cost/PnL columns and supports Esc dismiss',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final holdings = List.generate(
        6,
        (i) => _holding(
          symbol: 'CAS$i',
          value: 40000.0 + (i * 1000),
          weight: 5.0,
          invested: 0,
        ),
      );
      final controller = ScopedContentOverlayController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: ThemeData.light(),
            home: ScopedContentOverlayHost(
              controller: controller,
              child: Scaffold(
                body: Builder(
                  builder: (context) => ElevatedButton(
                    onPressed: () => showXrayHoldingsDrilldown(
                      context: context,
                      portfolioId: 'cas1',
                      weight: const XrayWeight(
                        name: 'IT',
                        weightPct: 30,
                        valueInr: 255000,
                      ),
                      tab: 1, // Industry tab keeps Sector column visible
                      color: Colors.teal,
                      groupPct: 30,
                      initialHoldings: holdings,
                      hasHoldingsOverride: true,
                    ),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Avg Price'), findsNothing);
      expect(find.text('P&L %'), findsNothing);
      expect(find.text('Profit'), findsNothing);
      expect(find.text('% GRP'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(controller.isShowing, isFalse);
      expect(find.byType(XrayHoldingsDrilldownSheet), findsNothing);
    },
  );

  testWidgets(
    'PortfolioHoldingsWebPage does not display Mutual fund folios panel at top',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            portfolioHoldingsProvider('p1').overrideWith(
              (ref) async => PortfolioHoldings(
                holdings: const [],
                lastUpdated: DateTime(2026, 12, 4),
              ),
            ),
            casFoliosProvider('p1').overrideWith(
              (ref) async => const [
                CasMfFolioDto(
                  folio: '12345',
                  amcName: 'HDFC Mutual Fund',
                  holdings: [],
                ),
              ],
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: PortfolioHoldingsWebPage(
                portfolioId: 'p1',
                portfolioName: 'Zerodha',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Mutual fund folios'), findsNothing);
      expect(find.text('No holdings found'), findsOneWidget);
    },
  );
}

import 'package:am_design_system/am_design_system.dart';
import 'package:am_portfolio_ui/features/portfolio/presentation/widgets/portfolio_metric_card.dart';
import 'package:am_trade_ui/features/trade/presentation/components/mobile/trade_portfolio_mobile_header.dart';
import 'package:am_trade_ui/features/trade/presentation/components/templates/trade_portfolio_discovery_template.dart';
import 'package:am_trade_ui/features/trade/presentation/models/trade_portfolio_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const closed = TradePortfolioViewModel(
    id: 'closed-import',
    name: 'Closed import',
    totalTrades: 185,
    totalValue: 10000000,
    netProfitLoss: -231631.70,
  );
  const open = TradePortfolioViewModel(
    id: 'active',
    name: 'Active portfolio',
    totalTrades: 10,
    openPositions: 1,
    winningTrades: 3,
    totalValue: 1000,
    netProfitLoss: 50,
  );

  Future<void> render(WidgetTester tester, double width,
      List<TradePortfolioViewModel> portfolios) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.darkTheme,
      home: Scaffold(
        body: TradePortfolioDiscoveryTemplate(
          portfolios: portfolios,
          isLoading: false,
          isWebView: width >= 600,
          onPortfolioSelected: (_) {},
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('web summary ignores a closed import beside an active book',
      (tester) async {
    await render(tester, 1440, [closed, open]);
    final metrics = {
      for (final card in tester.widgetList<PortfolioMetricCard>(
        find.byType(PortfolioMetricCard),
      ))
        card.title: card.value,
    };
    expect(metrics['Total Value'], '₹1,000.00');
    expect(metrics['Realized P&L'], '+₹50.00');
    expect(metrics['Total Trades'], '10');
    expect(find.text('Closed import'), findsOneWidget);
  });

  testWidgets('mobile shows no realized summary for a closed-only import',
      (tester) async {
    await render(tester, 390, [closed]);
    final headerFinder = find.byType(TradePortfolioMobileHeader);
    final header = tester.widget<TradePortfolioMobileHeader>(headerFinder);
    expect(header.totalValue, 0);
    expect(header.hasRealizedHistory, isFalse);
    expect(find.descendant(of: headerFinder, matching: find.text('—')),
        findsOneWidget);
    expect(find.text('Closed import'), findsOneWidget);
    expect(find.text('No open trades/holdings'), findsOneWidget);
  });

  testWidgets('web shows zero value and no realized P&L for a closed-only import',
      (tester) async {
    await render(tester, 1440, [closed]);
    final metrics = {
      for (final card in tester.widgetList<PortfolioMetricCard>(
        find.byType(PortfolioMetricCard),
      ))
        card.title: card.value,
    };
    expect(metrics['Total Value'], '₹0.00');
    expect(metrics['Realized P&L'], '—');
    expect(find.text('No open trades/holdings'), findsOneWidget);
  });
}

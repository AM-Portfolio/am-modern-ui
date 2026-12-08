import 'package:am_design_system/am_design_system.dart';
import 'package:am_market_common/models/top_mover_stock.dart';
import 'package:am_market_common/providers/market_provider.dart';
import 'package:am_market_ui/features/dashboard/presentation/pages/user_dashboard_page.dart';
import 'package:am_market_ui/features/dashboard/presentation/widgets/top_movers_widget_v2.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  test(
      'live ranking moves sign flips and admits an entrant outside the top five',
      () {
    TopMoverStock stock(String symbol, double percent) => TopMoverStock(
          symbol: symbol,
          companyName: symbol,
          lastPrice: 100,
          change: percent,
          changePercent: percent,
          volume: 0,
        );
    final initial = [
      for (var i = 1; i <= 6; i++) stock('STOCK$i', (7 - i).toDouble()),
      stock('NEGATIVE', -2),
      stock('FLAT', 0),
    ];
    expect(rankDashboardMovers(initial).gainers.map((row) => row.symbol),
        ['STOCK1', 'STOCK2', 'STOCK3', 'STOCK4', 'STOCK5']);

    final updated = rankDashboardMovers([
      stock('STOCK1', -4),
      ...initial.skip(1),
    ]);
    expect(updated.gainers.map((row) => row.symbol),
        ['STOCK2', 'STOCK3', 'STOCK4', 'STOCK5', 'STOCK6']);
    expect(updated.losers.map((row) => row.symbol), ['STOCK1', 'NEGATIVE']);
  });

  testWidgets('market adapter forwards the selected mover symbol',
      (tester) async {
    final selected = <String>[];

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => MarketProvider(),
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: SizedBox(
              width: 760,
              height: 520,
              child: TopMoversWidgetV2(
                gainers: [
                  TopMoverStock(
                    symbol: ' tatatest ',
                    companyName: 'Tata Test',
                    lastPrice: 100,
                    change: 5,
                    changePercent: 5,
                    volume: 1000,
                  ),
                ],
                losers: [
                  TopMoverStock(
                    symbol: 'ONCGTEST',
                    companyName: 'ONCG Test',
                    lastPrice: 200,
                    change: -2,
                    changePercent: -2,
                    volume: 1000,
                  ),
                ],
                onSymbolTap: selected.add,
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text(' tatatest '));
    await tester.tap(find.text('ONCGTEST'));

    expect(selected, [' tatatest ', 'ONCGTEST']);
  });

  testWidgets('missing live baseline is rendered as pending instead of zero',
      (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => MarketProvider(),
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: SizedBox(
              width: 760,
              height: 520,
              child: TopMoversWidgetV2(
                gainers: [
                  TopMoverStock(
                    symbol: 'TCS',
                    companyName: 'Tata Consultancy Services',
                    lastPrice: 2450,
                    change: 0,
                    changePercent: 0,
                    changeUnavailable: true,
                    volume: 1000,
                  ),
                ],
                losers: const [],
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('—'), findsOneWidget);
    expect(find.text('+0.00%'), findsNothing);
  });
}

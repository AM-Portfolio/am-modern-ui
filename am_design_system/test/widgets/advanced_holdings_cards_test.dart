import 'package:am_design_system/am_design_system.dart';
import 'package:am_design_system/shared/widgets/holdings/advanced/advanced_holdings_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget wrap(Widget child) {
    return MaterialApp(
      theme: AppTheme.darkTheme,
      home: Scaffold(body: SizedBox(width: 1000, height: 700, child: child)),
    );
  }

  testWidgets('AdvancedHoldingsCards renders positive, negative, zero, and unavailable 1D states',
      (tester) async {   
    final rows = [
      const AdvancedHoldingRow(
        id: '1',
        symbol: 'JIOFIN',
        companyName: 'JIO FINANCIAL SERVICES LTD',
        sector: 'Financial Services',
        quantity: 20,
        currentPrice: 210.62,
        currentValue: 4212.40,
        todayChangePercentage: 0.03,
        hasTodayChange: true,
      ),
      const AdvancedHoldingRow(
        id: '2',
        symbol: 'UCOBANK',
        companyName: 'UCO BANK',
        sector: 'Financial Services',
        quantity: 50,
        currentPrice: 23.22,
        currentValue: 1161.00,
        todayChangePercentage: -0.56,
        hasTodayChange: true,
      ),
      const AdvancedHoldingRow(
        id: '3',
        symbol: 'ZEROHOLD',
        companyName: 'ZERO CHANGE CORP',
        sector: 'Industrials',
        quantity: 10,
        currentPrice: 100.0,
        currentValue: 1000.0,
        todayChangePercentage: 0.0,
        hasTodayChange: true,
      ),
      const AdvancedHoldingRow(
        id: '4',
        symbol: 'NODATA',
        companyName: 'UNAVAILABLE DATA LTD',
        sector: 'Services',
        quantity: 5,
        currentPrice: 50.0,
        currentValue: 250.0,
        hasTodayChange: false,
      ),
    ];

    await tester.pumpWidget(
      wrap(
        AdvancedHoldingsCards(
          holdings: rows,
          isDarkChrome: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('JIOFIN'), findsOneWidget);
    expect(find.text('Total Value'), findsNWidgets(4));
    expect(find.text('+0.03%'), findsOneWidget);
    expect(find.text('-0.56%'), findsOneWidget);
    expect(find.text('+0.00%'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_drop_up_rounded), findsOneWidget);
    expect(find.byIcon(Icons.arrow_drop_down_rounded), findsOneWidget);
  });
}

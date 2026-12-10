import 'package:am_design_system/am_design_system.dart';
import 'package:am_market_common/models/market_data.dart';
import 'package:am_market_common/providers/market_provider.dart';
import 'package:am_market_ui/features/market/widgets/index_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('keeps the complete change string, including closing bracket',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(180, 120));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final provider = MarketProvider();
    addTearDown(provider.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<MarketProvider>.value(
        value: provider,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: SizedBox(
              width: 148,
              height: 68,
              child: IndexCard(
                data: StockIndicesMarketData(
                  indexSymbol: 'NIFTY 50',
                  lastPrice: 25963.35,
                  change: 28,
                  pChange: 0.11,
                  stocks: const [],
                ),
                isSelected: false,
                onTap: () {},
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('+28 (+0.11%)'), findsOneWidget);
  });
}

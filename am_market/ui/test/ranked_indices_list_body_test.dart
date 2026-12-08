import 'package:am_design_system/am_design_system.dart';
import 'package:am_market_common/models/market_data.dart';
import 'package:am_market_ui/core/styles/market_theme_extension.dart';
import 'package:am_market_ui/features/market/widgets/ranked_index_helpers.dart';
import 'package:am_market_ui/features/market/widgets/ranked_index_row.dart';
import 'package:am_market_ui/features/market/widgets/ranked_indices_list_body.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  StockIndicesMarketData indexData(
    String symbol, {
    required double lastPrice,
    required double change,
    required double pChange,
    bool hasChangeData = true,
  }) {
    return StockIndicesMarketData(
      indexSymbol: symbol,
      indexName: symbol,
      lastPrice: lastPrice,
      change: change,
      pChange: pChange,
      stocks: const [],
      hasChangeData: hasChangeData,
    );
  }

  testWidgets('mobile RankedIndicesListBody uses AmRankedMarketOverview facelift',
      (tester) async {
    tester.view.physicalSize = const Size(375, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    StockIndicesMarketData? selected;
    final theme = AppTheme.darkTheme.copyWith(
      extensions: <ThemeExtension<dynamic>>[
        AppColorsTheme.dark,
        MarketThemeExtension.dark(),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: theme,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(375, 760),
              disableAnimations: true,
            ),
            child: Scaffold(
              body: SizedBox(
                width: 375,
                height: 700,
                child: RankedIndicesListBody(
                  filter: IndicesListFilter.indian,
                  onFilterChanged: (_) {},
                  timeframe: '1D',
                  indian: [
                    indexData('NIFTY 100',
                        lastPrice: 26804.0, change: 587.20, pChange: 2.24),
                    indexData('NIFTY AUTO',
                        lastPrice: 28086.65, change: -654.35, pChange: -2.28),
                  ],
                  global: const [],
                  availableIndices: null,
                  selectedSymbol: 'NIFTY 100',
                  clockLabel: '14:51 IST',
                  onIndexSelected: (data) => selected = data,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(AmRankedMarketOverview), findsOneWidget);
    expect(find.byType(RankedIndexRow), findsNothing);
    expect(find.textContaining('1 Advances'), findsOneWidget);
    expect(find.textContaining('1 Declines'), findsOneWidget);
    expect(find.text('14:51 IST'), findsOneWidget);
    expect(find.text('26,804.00'), findsOneWidget);
    expect(find.text('(+587.20)'), findsOneWidget);

    await tester.tap(find.text('NIFTY AUTO'));
    await tester.pump();
    expect(selected?.indexSymbol, 'NIFTY AUTO');
  });

  test('toRankedMarketItem marks invalid movement honestly', () {
    final pending = toRankedMarketItem(
      indexData(
        'DOW',
        lastPrice: 0,
        change: 0,
        pChange: 0,
        hasChangeData: false,
      ),
    );
    expect(pending.hasMovement, isFalse);
  });
}

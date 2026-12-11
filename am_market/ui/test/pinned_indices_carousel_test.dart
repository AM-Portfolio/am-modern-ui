import 'package:am_design_system/am_design_system.dart';
import 'package:am_market_common/models/market_data.dart';
import 'package:am_market_common/providers/market_provider.dart';
import 'package:am_market_ui/features/market/widgets/pinned_indices_grid.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _MarketProvider extends MarketProvider {
  final requests = <List<String>>[];

  @override
  Future<void> ensureIndexSparklines(
    List<String> symbols, {
    String range = '1W',
  }) async {
    requests.add(symbols);
  }
}

Widget _dashboard(_MarketProvider provider,
    {required bool reduceMotion, required ValueChanged<String> onSelect}) {
  return ChangeNotifierProvider<MarketProvider>.value(
    value: provider,
    child: MaterialApp(
      theme: AppTheme.darkTheme,
      home: Builder(builder: (context) {
        return MediaQuery(
          data:
              MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
          child: Scaffold(
            body: PinnedIndicesGrid(
              indices: List.generate(
                20,
                (i) => StockIndicesMarketData(
                  indexSymbol: 'INDEX $i',
                  lastPrice: 100,
                  change: 1,
                  pChange: 1,
                  stocks: const [],
                ),
              ),
              selectedIndexSymbol: 'INDEX 0',
              onIndexSelected: (item) => onSelect(item.indexSymbol),
            ),
          ),
        );
      }),
    ),
  );
}

void main() {
  testWidgets(
      'desktop reaches later indices and fetches only nearby sparklines',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final provider = _MarketProvider();
    addTearDown(provider.dispose);
    String? selected;
    await tester.pumpWidget(_dashboard(provider,
        reduceMotion: true, onSelect: (symbol) => selected = symbol));
    await tester.pump();
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scroll.position.pixels, 0);
    expect(provider.requests.single.length, lessThan(12));
    await tester.drag(find.byType(ListView), const Offset(-200, 0),
        kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    final forward = scroll.position.pixels;
    expect(forward, greaterThan(0));
    await tester.drag(find.byType(ListView), const Offset(150, 0),
        kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(scroll.position.pixels, lessThan(forward));
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(provider.requests.last, contains('INDEX 19'));
    await tester.tap(find.text('INDEX 19'));
    expect(selected, 'INDEX 19');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('desktop advances automatically when motion is enabled',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final provider = _MarketProvider();
    addTearDown(provider.dispose);
    await tester.pumpWidget(
        _dashboard(provider, reduceMotion: false, onSelect: (_) {}));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scroll.position.pixels, greaterThan(0));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('mobile strip advances automatically when motion is enabled',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final provider = _MarketProvider();
    addTearDown(provider.dispose);

    await tester.pumpWidget(
        _dashboard(provider, reduceMotion: false, onSelect: (_) {}));
    // Advance in frame-sized steps because the ticker intentionally ignores
    // long gaps (for example when a tab is backgrounded).
    for (var i = 0; i < 180; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }

    final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scroll.position.pixels, greaterThan(0));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

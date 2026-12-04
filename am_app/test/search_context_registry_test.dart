import 'package:flutter_test/flutter_test.dart';

import 'package:am_app/features/search/search_context.dart';
import 'package:am_app/features/search/search_context_registry.dart';
import 'package:am_app/features/search/search_inventory.dart';

void main() {
  group('SearchContextResolver', () {
    test('resolves baskets from portfolio tab', () {
      expect(
        SearchContextResolver.fromLocation('/app/portfolio/p1/baskets'),
        SearchContext.baskets,
      );
    });

    test('resolves equity insider, F&O, and paper market tabs', () {
      expect(
        SearchContextResolver.fromLocation('/app/market/equity-insider'),
        SearchContext.equityInsider,
      );
      expect(
        SearchContextResolver.fromLocation('/app/market/futures-options'),
        SearchContext.fo,
      );
      expect(
        SearchContextResolver.fromLocation('/app/market/paper'),
        SearchContext.paper,
      );
    });

    test('resolves chart market tab and legacy chart paths', () {
      expect(
        SearchContextResolver.fromLocation('/app/market/chart'),
        SearchContext.chart,
      );
      expect(
        SearchContextResolver.fromLocation(
          '/app/market/chart?symbol=NIFTY%2050',
        ),
        SearchContext.chart,
      );
      expect(
        SearchContextResolver.fromLocation('/app/chart/workspace'),
        SearchContext.chart,
      );
    });

    test('resolves portfolio, trade, dashboard', () {
      expect(
        SearchContextResolver.fromLocation('/app/portfolio/p1/holdings'),
        SearchContext.portfolio,
      );
      expect(
        SearchContextResolver.fromLocation('/app/trade/p1/orders'),
        SearchContext.trade,
      );
      expect(
        SearchContextResolver.fromLocation('/app/dashboard'),
        SearchContext.dashboard,
      );
    });

    test('discovery contexts match Baskets / EI / F&O / Chart / Paper', () {
      expect(
        SearchContextResolver.isDiscoveryContext(SearchContext.baskets),
        isTrue,
      );
      expect(
        SearchContextResolver.isDiscoveryContext(SearchContext.equityInsider),
        isTrue,
      );
      expect(
        SearchContextResolver.isDiscoveryContext(SearchContext.fo),
        isTrue,
      );
      expect(
        SearchContextResolver.isDiscoveryContext(SearchContext.chart),
        isTrue,
      );
      expect(
        SearchContextResolver.isDiscoveryContext(SearchContext.paper),
        isTrue,
      );
      expect(
        SearchContextResolver.isDiscoveryContext(SearchContext.trade),
        isFalse,
      );
    });
  });

  group('SearchContextRegistry', () {
    test('boosts baskets category highest in baskets context', () {
      final copy = SearchContextRegistry.copyFor(SearchContext.baskets);
      expect(copy.bannerTitle, contains('Baskets'));
      expect(
        SearchContextRegistry.boost(SearchContext.baskets, 'Baskets'),
        greaterThan(
          SearchContextRegistry.boost(SearchContext.baskets, 'Market'),
        ),
      );
    });

    test('boosts Market first for Equity Insider and F&O', () {
      expect(
        SearchContextRegistry.boost(SearchContext.equityInsider, 'Market'),
        greaterThan(
          SearchContextRegistry.boost(SearchContext.equityInsider, 'Action'),
        ),
      );
      expect(
        SearchContextRegistry.boost(SearchContext.fo, 'Market'),
        greaterThan(SearchContextRegistry.boost(SearchContext.fo, 'Trade')),
      );
    });

    test('chart context banner and Market boost', () {
      final copy = SearchContextRegistry.copyFor(SearchContext.chart);
      expect(copy.bannerTitle, 'Searching in Chart');
      expect(
        SearchContextRegistry.boost(SearchContext.chart, 'Market'),
        greaterThan(SearchContextRegistry.boost(SearchContext.chart, 'Action')),
      );
      expect(
        SearchContextRegistry.hintFor(SearchContext.chart),
        'Search chart symbols…',
      );
    });

    test('hintFor baskets matches product copy', () {
      expect(
        SearchContextRegistry.hintFor(SearchContext.baskets),
        'Search ETFs & baskets',
      );
      expect(
        SearchContextRegistry.hintFor(SearchContext.equityInsider),
        'Search a stock…',
      );
      expect(
        SearchContextRegistry.hintFor(SearchContext.fo),
        'Search indices & contracts…',
      );
    });

    test('paperOrders boosts Orders category first', () {
      final copy = SearchContextRegistry.copyFor(SearchContext.paperOrders);
      expect(copy.bannerTitle, 'Searching in Orders');
      expect(
        SearchContextRegistry.boost(SearchContext.paperOrders, 'Orders'),
        greaterThan(
          SearchContextRegistry.boost(SearchContext.paperOrders, 'Market'),
        ),
      );
      expect(
        SearchContextRegistry.hintFor(SearchContext.paperOrders),
        'Search orders & symbols…',
      );
    });
  });

  group('SearchInventory', () {
    test('documents removed discovery surfaces', () {
      expect(SearchInventory.removedDiscoverySurfaces, isNotEmpty);
      expect(
        SearchInventory.removedDiscoverySurfaces,
        containsAll([
          'heatmap_explorer.TextFieldGo',
          'heatmap_explorer.indexChips',
          'watchlists_page.SearchWatchlists',
          'ipo_filter_toolbar.SearchBox',
          'equity_insider_hero.ChangeStockCapsule',
          'fo_header_card.searchIcon',
          'paper_watchlist_web.SmartSearchAnchor',
          'paper_watchlist_mobile.SmartSearchAnchor',
          'chart_workspace_page.SmartSearchAnchor',
        ]),
      );
      expect(
        SearchInventory.keptSpecializedSurfaces,
        containsAll([
          'trade.InstrumentCard',
          'watchlist_detail.SearchStocksFilter',
        ]),
      );
      expect(
        SearchInventory.keptSpecializedSurfaces,
        isNot(contains('heatmap_symbol_go')),
      );
    });
  });
}

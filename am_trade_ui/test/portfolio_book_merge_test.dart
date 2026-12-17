import 'package:am_portfolio_ui/features/portfolio/internal/domain/entities/portfolio_list.dart';
import 'package:am_trade_ui/features/trade/internal/data/dtos/trade_portfolio_dto.dart';
import 'package:am_trade_ui/features/trade/internal/data/portfolio_book_merge.dart';
import 'package:am_trade_ui/features/trade/presentation/models/visible_trade_portfolios.dart';
import 'package:am_trade_ui/features/trade/presentation/models/trade_portfolio_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('trade portfolio book merge', () {
    test('includePaper is set on the by-owner uri', () {
      expect(
        withIncludePaper(
          'https://am-dev.asrax.in/trade/v1/portfolio-summary/by-owner',
        ),
        'https://am-dev.asrax.in/trade/v1/portfolio-summary/by-owner?includePaper=true',
      );
    });

    test('portfolio list keeps broker, email, and paper and drops deleted', () {
      final books = parsePortfolioServiceBooks([
        {
          'portfolioId': 'broker-1',
          'portfolioName': 'MCP-UC-A-Broker',
          'kind': 'BROKER',
        },
        {
          'id': 'email-1',
          'name': 'MCP-UC-B-Email',
          'kind': 'EMAIL',
        },
        {
          'portfolioId': 'paper-1',
          'portfolioName': 'Paper OMS test',
          'kind': 'PAPER',
        },
        {
          'portfolioId': 'gone',
          'portfolioName': 'Removed',
          'kind': 'DELETED',
        },
        {'portfolioId': 'all', 'portfolioName': 'All Portfolios'},
      ]);

      expect(books.map((book) => book.portfolioId),
          ['broker-1', 'email-1', 'paper-1']);
      expect(books.map((book) => book.name), [
        'MCP-UC-A-Broker',
        'MCP-UC-B-Email',
        'Paper OMS test',
      ]);
    });

    test('portfolio service books preserve family ownership', () {
      final books = parsePortfolioServiceBooks([
        {
          'portfolioId': 'family-book',
          'portfolioName': 'Dhan',
          'familyMemberId': 'member-1',
          'familyMemberName': 'Sam Member',
        },
      ]);

      expect(books.single.familyMemberId, 'member-1');
      expect(books.single.familyMemberName, 'Sam Member');
    });

    test('Demo shell stays visible when holdings are empty or kind is absent', () {
      final books = parsePortfolioServiceBooks([
        {
          'portfolioId': 'personal-demo-id',
          'portfolioName': 'Demo Portfolio',
          'hasHoldings': false,
        },
      ]);

      final merged = mergePortfolioBooks(
        const TradePortfolioListDto(portfolios: []),
        books,
      );

      expect(merged.portfolios, hasLength(1));
      expect(merged.portfolios.single.portfolioId, 'personal-demo-id');
      expect(merged.portfolios.single.name, 'Demo Portfolio');
    });

    test('portfolio list hides explicitly empty non-Demo books', () {
      final books = parsePortfolioServiceBooks([
        {
          'portfolioId': 'closed-import',
          'portfolioName': '2 sources',
          'kind': 'BROKER',
          'hasHoldings': false,
        },
        {
          'portfolioId': 'live-book',
          'portfolioName': 'Dhan',
          'kind': 'BROKER',
          'hasHoldings': true,
        },
        {
          'portfolioId': 'legacy-book',
          'portfolioName': 'Legacy response',
          'kind': 'BROKER',
        },
      ]);

      expect(books.map((book) => book.portfolioId), ['live-book', 'legacy-book']);
    });

    test('trade metrics win when the same id is on both lists', () {
      const trade = TradePortfolioListDto(
        portfolios: [
          TradePortfolioDto(
            portfolioId: 'paper-1',
            name: 'Paper OMS test',
            totalTrades: 1,
            netProfitLoss: 11.8,
          ),
        ],
      );
      final merged = mergePortfolioBooks(trade, [
        const TradePortfolioDto(portfolioId: 'paper-1', name: 'Paper'),
        const TradePortfolioDto(
          portfolioId: 'broker-1',
          name: 'MCP-UC-A-Broker',
        ),
      ]);

      expect(merged.portfolios, hasLength(2));
      expect(merged.portfolios.first.totalTrades, 1);
      expect(merged.portfolios.first.name, 'Paper OMS test');
      expect(merged.portfolios.last.portfolioId, 'broker-1');
      expect(merged.totalCount, 2);
    });

    test('empty imported shell is excluded even if its trade summary is present', () {
      const trade = TradePortfolioListDto(portfolios: [
        TradePortfolioDto(
          portfolioId: 'trade-generated-id',
          name: '2 sources',
          totalTrades: 12,
          openPositions: 3,
          netProfitLoss: 1200,
        ),
      ]);

      final shellBooks = parsePortfolioServiceBooks([
        {
          'portfolioId': 'portfolio-service-id',
          'portfolioName': '2 sources',
          'kind': 'BROKER',
          'hasHoldings': false,
        },
      ]);
      final merged = mergePortfolioBooks(trade, shellBooks);

      expect(merged.portfolios.map((row) => row.portfolioId), ['trade-generated-id']);
      expect(merged.portfolios.first.totalTrades, 12);
    });

    test('same imported book IDs from two services merge by source name', () {
      const trade = TradePortfolioListDto(portfolios: [
        TradePortfolioDto(
          portfolioId: 'trade-remapped-id',
          name: ' 2   sources ',
          totalTrades: 12,
          openPositions: 3,
          netProfitLoss: 1200,
        ),
      ]);

      final merged = mergePortfolioBooks(trade, const [
        TradePortfolioDto(
          portfolioId: 'portfolio-source-id',
          name: '2 sources',
          holdingsCount: 3,
        ),
      ]);

      expect(merged.portfolios, hasLength(1));
      expect(merged.portfolios.single.portfolioId, 'trade-remapped-id');
      expect(merged.portfolios.single.totalTrades, 12);
    });

    test('a closed upload replaces Demo and keeps its trade history', () {
      const demo = TradePortfolioDto(
        portfolioId: 'demo',
        name: 'Demo Portfolio',
      );
      const imported = TradePortfolioDto(
        portfolioId: 'imported-book',
        name: 'Imported book',
        totalTrades: 185,
        openPositions: 0,
        netProfitLoss: -231631.70,
      );
      final merged = mergePortfolioBooks(
        const TradePortfolioListDto(portfolios: [demo, imported]),
        const [demo],
      );

      expect(merged.portfolios, [imported]);
      expect(merged.totalCount, 1);
    });

    test('shared demo trade id collapses onto personal DEMO shell id', () {
      const trade = TradePortfolioListDto(
        portfolios: [
          TradePortfolioDto(
            portfolioId: 'shared-template-id',
            name: 'Demo Portfolio',
            totalTrades: 89,
            netProfitLoss: 66589.54,
          ),
        ],
      );
      final merged = mergePortfolioBooks(trade, [
        const TradePortfolioDto(
          portfolioId: 'personal-demo-id',
          name: 'Demo Portfolio',
          holdingsCount: 89,
        ),
      ]);

      expect(merged.portfolios, hasLength(1));
      expect(merged.portfolios.single.portfolioId, 'personal-demo-id');
      expect(merged.portfolios.single.totalTrades, 89);
      expect(merged.portfolios.single.name, 'Demo Portfolio');
    });

    test('same personal demo id on trade and shell stays one card', () {
      const trade = TradePortfolioListDto(
        portfolios: [
          TradePortfolioDto(
            portfolioId: 'personal-demo-id',
            name: 'Demo Portfolio',
            totalTrades: 89,
          ),
        ],
      );
      final merged = mergePortfolioBooks(trade, [
        const TradePortfolioDto(
          portfolioId: 'personal-demo-id',
          name: 'Demo Portfolio',
          holdingsCount: 89,
        ),
      ]);

      expect(merged.portfolios, hasLength(1));
      expect(merged.portfolios.single.totalTrades, 89);
    });

    test('canonical and legacy demo rows collapse to one row in either order',
        () {
      const canonical = TradePortfolioDto(
        portfolioId: 'personal-demo-id',
        name: 'Demo Portfolio',
        totalTrades: 89,
      );
      const legacy = TradePortfolioDto(
        portfolioId: 'shared-template-id',
        name: 'Demo Portfolio',
        totalTrades: 12,
      );
      const shell = TradePortfolioDto(
        portfolioId: 'personal-demo-id',
        name: 'Demo Portfolio',
        holdingsCount: 89,
      );

      for (final rows in [
        [canonical, legacy],
        [legacy, canonical],
      ]) {
        final merged = mergePortfolioBooks(
          TradePortfolioListDto(portfolios: rows),
          [shell],
        );

        expect(merged.portfolios, hasLength(1));
        expect(merged.portfolios.single.portfolioId, 'personal-demo-id');
        expect(merged.portfolios.single.totalTrades, 89);
      }
    });
  });

  group('visible trade portfolios', () {
    test('shell paper book and the open url stay visible before trade rows',
        () {
      final visible = mergeVisibleTradePortfolios(
        trade: const [],
        shell: const [
          PortfolioItem(
            portfolioId: 'c9311ca1-c8b3-419f-9382-749a39d292b1',
            portfolioName: 'Paper',
          ),
          PortfolioItem(
            portfolioId: 'broker-1',
            portfolioName: 'MCP-UC-A-Broker',
          ),
        ],
        selectedId: 'c9311ca1-c8b3-419f-9382-749a39d292b1',
        selectedName: 'Paper',
      );

      expect(visible.map((book) => book.id), [
        'c9311ca1-c8b3-419f-9382-749a39d292b1',
        'broker-1',
      ]);
      expect(visible.first.name, 'Paper');
    });

    test('trade family ownership overrides missing shell metadata', () {
      final visible = mergeVisibleTradePortfolios(
        trade: const [
          TradePortfolioViewModel(
            id: 'family-book',
            name: 'Dhan',
            familyMemberId: 'member-1',
            familyMemberName: 'Sam Member',
          ),
        ],
      );

      expect(visible.single.familyMemberId, 'member-1');
      expect(visible.single.familyMemberName, 'Sam Member');
    });
  });
}

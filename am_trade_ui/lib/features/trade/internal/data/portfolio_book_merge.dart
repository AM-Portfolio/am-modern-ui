import 'dtos/trade_portfolio_dto.dart';

const _demoDisplayName = 'Demo Portfolio';

bool isDemoBookName(String? name) {
  final n = name?.trim().toLowerCase() ?? '';
  return n == _demoDisplayName.toLowerCase();
}

/// Trade `GET /v1/portfolio-summary/by-owner` hides PAPER books unless asked.
String withIncludePaper(String uri) {
  final parsed = Uri.parse(uri);
  return parsed.replace(
    queryParameters: {
      ...parsed.queryParameters,
      'includePaper': 'true',
    },
  ).toString();
}

/// Books from portfolio `GET /v1/portfolios/list` (broker, email, paper).
/// `DELETED` rows and the aggregate `all` id are not trade books.
List<TradePortfolioDto> parsePortfolioServiceBooks(dynamic data) {
  final List<dynamic> items;
  if (data is List) {
    items = data;
  } else if (data is Map && data['portfolios'] is List) {
    items = data['portfolios'] as List;
  } else {
    return const [];
  }

  final books = <TradePortfolioDto>[];
  for (final raw in items) {
    if (raw is! Map) continue;
    final map = Map<String, dynamic>.from(raw);
    final kind = (map['kind'] as String?)?.toUpperCase();
    if (kind == 'DELETED') continue;
    final id = (map['portfolioId'] ?? map['id'])?.toString() ?? '';
    if (id.isEmpty || id == 'all') continue;
    final name = (map['portfolioName'] ?? map['name'])?.toString() ?? id;
    // The portfolio service knows about live holdings even when no Trade row
    // exists for that source. Suppress an explicitly empty non-Demo shell, while
    // keeping rows from older API responses where hasHoldings is absent.
    if (map['hasHoldings'] == false &&
        kind != 'DEMO' &&
        !isDemoBookName(name)) {
      continue;
    }
    books.add(
      TradePortfolioDto(
        portfolioId: id,
        name: name,
        ownerId: map['ownerId']?.toString(),
        familyMemberId: map['familyMemberId']?.toString(),
        familyMemberName: map['familyMemberName']?.toString(),
        description: map['description']?.toString(),
      ),
    );
  }
  return books;
}

/// Trade summary rows keep their metrics. Portfolio-only books are appended.
///
/// Deploy-skew safety: if trade still emits a Demo book under a different id than
/// the personal DEMO shell from `/list`, remap trade metrics onto the shell id and
/// drop the orphan trade Demo row (no general same-name collapse).
TradePortfolioListDto mergePortfolioBooks(
  TradePortfolioListDto trade,
  List<TradePortfolioDto> books,
) {
  final hasUserPortfolio = [...trade.portfolios, ...books].any(
    (book) => !isDemoBookName(book.name) &&
        (book.name ?? '').trim().toLowerCase() != 'paper',
  );
  if (hasUserPortfolio) {
    final tradeRows = trade.portfolios
        .where((book) => !isDemoBookName(book.name))
        .toList();
    return _appendPortfolioBooks(
      TradePortfolioListDto(portfolios: tradeRows, totalCount: tradeRows.length),
      books.where((book) => !isDemoBookName(book.name)).toList(),
    );
  }

  TradePortfolioDto? shellDemo;
  for (final book in books) {
    if (isDemoBookName(book.name)) {
      shellDemo = book;
      break;
    }
  }

  var tradeRows = trade.portfolios;
  if (shellDemo != null) {
    final personalId = shellDemo.portfolioId;
    // Trade may already carry the canonical personal Demo row. Detect it before
    // remapping so a legacy Demo row cannot add a second row with the same id,
    // whichever order the two arrive in.
    final hasCanonicalDemo = tradeRows.any(
      (row) => isDemoBookName(row.name) && row.portfolioId == personalId,
    );
    final remapped = <TradePortfolioDto>[];
    final seenDemo = <String>{};
    for (final row in tradeRows) {
      if (isDemoBookName(row.name) && row.portfolioId != personalId) {
        if (hasCanonicalDemo) continue;
        if (!seenDemo.add(personalId)) continue;
        remapped.add(
          TradePortfolioDto(
            portfolioId: personalId,
            name: row.name ?? _demoDisplayName,
            ownerId: row.ownerId ?? shellDemo.ownerId,
            familyMemberId: row.familyMemberId ?? shellDemo.familyMemberId,
            familyMemberName:
                row.familyMemberName ?? shellDemo.familyMemberName,
            totalValue: row.totalValue ?? shellDemo.totalValue,
            totalGainLoss: row.totalGainLoss ?? shellDemo.totalGainLoss,
            totalGainLossPercentage: row.totalGainLossPercentage ??
                shellDemo.totalGainLossPercentage,
            holdingsCount: row.holdingsCount ?? shellDemo.holdingsCount,
            description: row.description ?? shellDemo.description,
            lastUpdated: row.lastUpdated ?? shellDemo.lastUpdated,
            totalTrades: row.totalTrades,
            netProfitLoss: row.netProfitLoss,
            netProfitLossPercentage: row.netProfitLossPercentage,
            winRate: row.winRate,
            winningTrades: row.winningTrades,
            losingTrades: row.losingTrades,
            openPositions: row.openPositions,
          ),
        );
      } else {
        remapped.add(row);
      }
    }
    tradeRows = remapped;
  }

  return _appendPortfolioBooks(
    identical(tradeRows, trade.portfolios)
        ? trade
        : TradePortfolioListDto(
            portfolios: tradeRows, totalCount: tradeRows.length),
    books,
  );
}

TradePortfolioListDto _appendPortfolioBooks(
  TradePortfolioListDto trade,
  List<TradePortfolioDto> books,
) {
  final tradeRows = trade.portfolios;
  final seen = tradeRows.map((book) => book.portfolioId).toSet();
  // Imported portfolio events can be remapped to an existing Trade ID by the
  // Trade consumer while am-portfolio still exposes the source ID. The Trade
  // row is authoritative for that cross-service same-name collision.
  final tradeNames = tradeRows
      .map((book) => _normalizedBookName(book.name))
      .where((name) => name.isNotEmpty)
      .toSet();
  final added = [
    for (final book in books)
      if (seen.add(book.portfolioId) &&
          !tradeNames.contains(_normalizedBookName(book.name)))
        book,
  ];
  if (added.isEmpty) return trade;
  final portfolios = [...tradeRows, ...added];
  return TradePortfolioListDto(
    portfolios: portfolios,
    totalCount: portfolios.length,
  );
}

String _normalizedBookName(String? name) =>
    (name ?? '').trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

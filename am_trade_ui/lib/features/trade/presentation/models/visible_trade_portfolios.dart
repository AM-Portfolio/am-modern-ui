import 'package:am_portfolio_ui/features/portfolio/internal/domain/entities/portfolio_list.dart';

import '../../internal/data/portfolio_book_merge.dart';
import 'trade_portfolio_view_model.dart';

/// Trade summary rows keep their metrics. Portfolio-shell books (paper,
/// broker, email) fill anything the trade API has not returned yet, and the
/// portfolio open in the URL stays visible while those calls are in flight.
List<TradePortfolioViewModel> mergeVisibleTradePortfolios({
  required List<TradePortfolioViewModel> trade,
  List<PortfolioItem> shell = const [],
  String? selectedId,
  String? selectedName,
}) {
  final seen = <String>{};
  final out = <TradePortfolioViewModel>[];
  final shellById = {
    for (final book in shell) book.portfolioId: book,
  };

  void add(TradePortfolioViewModel book) {
    if (book.id.isEmpty || book.id == 'all' || !seen.add(book.id)) return;
    out.add(book);
  }

  for (final book in trade) {
    final shellBook = shellById[book.id];
    add(
      book.copyWith(
        familyMemberId: book.familyMemberId ?? shellBook?.familyMemberId,
        familyMemberName: book.familyMemberName ?? shellBook?.familyMemberName,
      ),
    );
  }
  for (final book in shell) {
    add(
      TradePortfolioViewModel(
        id: book.portfolioId,
        name: book.portfolioName,
        familyMemberId: book.familyMemberId,
        familyMemberName: book.familyMemberName,
      ),
    );
  }
  final hasUserPortfolio = out.any((book) =>
      !isDemoBookName(book.name) &&
      book.name.trim().toLowerCase() != 'paper' &&
      !book.isPaper);
  if (selectedId != null &&
      selectedId.isNotEmpty &&
      !(hasUserPortfolio && isDemoBookName(selectedName)) &&
      !seen.contains(selectedId)) {
    add(
      TradePortfolioViewModel(
        id: selectedId,
        name: (selectedName == null || selectedName.isEmpty)
            ? 'Portfolio'
            : selectedName,
      ),
    );
  }
  if (hasUserPortfolio) {
    out.removeWhere((book) => isDemoBookName(book.name));
  }
  return out;
}

/// Whether a live portfolio STOMP tick may mutate the loaded book.
///
/// Null/`portfolioId` mismatches used to paint the previous dropdown book's
/// NAV onto the newly selected book (Priyanshu Total Balance + Manjeet count).
bool acceptsPortfolioSocketUpdate({
  required String? incomingPortfolioId,
  required String activePortfolioId,
  String? loadingPortfolioId,
  String? subscribedPortfolioId,
  String? loadedPortfolioId,
}) {
  if (loadingPortfolioId != null &&
      loadingPortfolioId != activePortfolioId) {
    return false;
  }
  final incomingId = incomingPortfolioId?.trim();
  if (incomingId == null || incomingId.isEmpty) {
    return false;
  }
  if (incomingId != activePortfolioId) {
    return false;
  }
  if (subscribedPortfolioId != null &&
      incomingId != subscribedPortfolioId) {
    return false;
  }
  if (loadedPortfolioId != null && incomingId != loadedPortfolioId) {
    return false;
  }
  return true;
}

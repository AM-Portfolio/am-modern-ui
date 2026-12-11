import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../internal/data/datasources/portfolio_overview_data_source.dart';
import '../internal/data/dtos/portfolio_summary_response_dto.dart';
import '../internal/domain/entities/trade_controller_entities.dart';
import '../internal/domain/entities/trade_holding.dart';
import '../presentation/models/trade_portfolio_view_model.dart';
import 'portfolio_bridge_providers.dart';
import 'trade_internal_providers.dart';

export 'portfolio_bridge_providers.dart';

// ============================================================================
// Public Providers (for UI consumption)
// ============================================================================

/// Fetches the live Unrealized P&L summary for a single portfolio from
/// am-portfolio. Returns null if the portfolio has no data or if the request
/// fails — callers must handle null safely.
///
/// This is a FutureProvider.family keyed by portfolioId (the UUID that
/// am-portfolio uses as its document _id).
///
/// **Why family?** Each portfolio card needs an independent live summary.
/// Riverpod caches each (portfolioId) separately so we don't re-fetch
/// when the user scrolls.
final portfolioLiveSummaryProvider = FutureProvider.autoDispose
    .family<PortfolioSummaryResponseDto?, String>((ref, portfolioId) async {
  if (portfolioId.isEmpty) return null;

  final dataSource =
      await ref.watch(portfolioOverviewDataSourceProvider.future);

  // The data source itself never throws — it returns null on errors.
  return dataSource.getPortfolioSummary(portfolioId);
});

/// Shows realized portfolio data as soon as it arrives and enriches each card
/// independently with live summary data.
final enrichedTradePortfoliosProvider =
    StreamProvider.autoDispose<List<TradePortfolioViewModel>>((ref) async* {
  final portfolioList = ref.watch(tradePortfoliosStreamProvider);
  final realized = portfolioList.asData?.value ??
      await ref.watch(tradePortfoliosStreamProvider.future).timeout(
            const Duration(seconds: 20),
            onTimeout: () =>
                throw Exception('Timed out loading trade portfolios'),
          );
  if (!ref.mounted) return;

  if (realized.isEmpty) {
    yield const [];
    return;
  }

  final cards = [
    for (final card in realized) card.copyWith(isLiveSummaryLoading: true),
  ];
  yield List.unmodifiable(cards);
  if (!ref.mounted) return;

  final updates = Stream.fromFutures([
    for (var i = 0; i < realized.length; i++)
      _loadLivePortfolio(ref, realized[i])
          .then((card) => (index: i, card: card)),
  ]);

  await for (final update in updates) {
    if (!ref.mounted) return;
    cards[update.index] = update.card;
    yield List.unmodifiable(cards);
  }
});

Future<TradePortfolioViewModel> _loadLivePortfolio(
  Ref ref,
  TradePortfolioViewModel card,
) async {
  try {
    final summary = await ref
        .watch(portfolioLiveSummaryProvider(card.id).future)
        // Do not hold the portfolio discovery screen for a slow downstream
        // summary service; the realized card remains usable as a fallback.
        .timeout(const Duration(seconds: 5));
    if (summary != null)
      return mergeTradePortfolioWithLiveSummary(card, summary);
  } catch (_) {
    // Try the separate holdings read when the summary call fails.
  }
  if (ref.mounted && needsPortfolioCardHeal(card)) {
    try {
      final source = await ref.read(portfolioOverviewDataSourceProvider.future);
      if (!ref.mounted) return card;
      final overlays = await source
          .getHoldingDayOverlays(card.id)
          .timeout(const Duration(seconds: 4));
      return healLivePnlFromHoldingOverlays(card, overlays);
    } catch (_) {
      // Keep the realized summary when Portfolio is unavailable.
    }
  }
  return card;
}

// ============================================================================
// Merge Logic (pure function — no side effects, easy to unit test)
// ============================================================================

/// True when discovery card still needs holdings heal (flat value and/or P&L).
/// Broker demat books often have [TradePortfolioViewModel.totalTrades] == 0 —
/// do **not** require trades>0 or we skip Live P&L/1D after value alone heals.
bool needsPortfolioCardHeal(TradePortfolioViewModel p) {
  // Closed trade books have no live holdings to heal. Avoid extra summary and
  // overlay requests for a realized-only card.
  if (p.hasTradeHistory && !p.hasOpenHoldings) return false;
  if (p.totalValue <= 0) return true;
  if (p.totalGainLoss == 0) return true;
  // A closed-trade 0% is a measurement, not a gap; only a book with no closed
  // trades yet can still gain a live win rate.
  if ((p.winRate ?? 0) == 0 && p.totalTrades > 0 && !_hasClosedTrades(p)) {
    return true;
  }
  return false;
}

bool _hasClosedTrades(TradePortfolioViewModel p) =>
    p.winningTrades + p.losingTrades > 0;

/// Merges a realized TradePortfolioViewModel with an optional live summary.
///
/// **Rules:**
/// - For a book with a trade ledger, Trade's open-position count is authoritative.
///   Portfolio's asset snapshot can contain stale/closed rows and must not make
///   a fully closed trade book look like current capital.
/// - For a portfolio-only book, Portfolio's current asset count/value remains
///   the source of truth.
/// - `totalGainLoss` / `%`: same positive-prefer rule.
/// - `netProfitLoss`: ALWAYS kept from trade (realized).
/// - `winRate`: (winningTrades + gainersCount) / (totalTrades + totalAssets)
///
/// When `liveSummary` is null, the realized-only view model is returned unchanged.
TradePortfolioViewModel mergeTradePortfolioWithLiveSummary(
  TradePortfolioViewModel realized,
  PortfolioSummaryResponseDto? liveSummary,
) {
  if (liveSummary == null) {
    return realized;
  }

  // Closed win rate when there are closed trades; else live gainers / assets.
  // Never dilute closed W/L with (trades + assets) — that forced 0% on mail books.
  final closedCount = realized.winningTrades + realized.losingTrades;
  double? overallWinRate = realized.winRate;
  if (closedCount > 0) {
    overallWinRate = realized.winRate;
  } else if ((liveSummary.totalAssets ?? 0) > 0 &&
      liveSummary.gainersCount != null) {
    overallWinRate = liveSummary.gainersCount! / liveSummary.totalAssets!;
  }

  final hasTradeLedger = realized.totalTrades > 0;
  final hasOpenBook = hasTradeLedger
      ? realized.openPositions > 0
      : realized.openPositions > 0 || (liveSummary.totalAssets ?? 0) > 0;
  final confirmedEmptyBook = hasTradeLedger
      ? realized.openPositions <= 0
      : liveSummary.totalAssets == 0;

  // Do not let a flat overall 0 mask a non-zero 1D move (mail books often
  // persist totalGainLoss=0 while todayGainLoss is real).
  final liveGain = _firstNonZeroOrNull(
    liveSummary.totalGainLoss,
    liveSummary.todayChange,
  );
  final liveGainPct = _firstNonZeroOrNull(
    liveSummary.totalGainLossPercentage,
    liveSummary.todayChangePercentage,
  );

  final assets = liveSummary.totalAssets;
  return realized.copyWith(
    totalValue: confirmedEmptyBook
        ? 0
        : preferLiveMetric(
            live: liveSummary.totalValue,
            realized: realized.totalValue,
            hasOpenBook: hasOpenBook,
          ),
    totalGainLoss: confirmedEmptyBook
        ? 0
        : preferLiveMetric(
            live: liveGain,
            realized: realized.totalGainLoss,
            hasOpenBook: hasOpenBook,
          ),
    totalGainLossPercentage: confirmedEmptyBook
        ? 0
        : preferLiveMetric(
            live: liveGainPct,
            realized: realized.totalGainLossPercentage,
            hasOpenBook: hasOpenBook,
          ),
    winRate: overallWinRate,
    holdingsCount: confirmedEmptyBook
        ? 0
        : (assets != null && assets > 0)
            ? assets
            : (realized.holdingsCount > 0 ? realized.holdingsCount : null),
  );
}

/// Prefer non-null live metrics (including losses). Only fall back to realized
/// when live is missing or a flat 0 while realized still has a signal.
double preferLiveMetric({
  required double? live,
  required double realized,
  required bool hasOpenBook,
}) {
  if (live == null) return realized;
  if (live != 0) return live;
  if (hasOpenBook && realized != 0) return realized;
  return live;
}

/// First non-zero wins; else first non-null (may be 0); else null.
double? _firstNonZeroOrNull(double? primary, double? fallback) {
  if (primary != null && primary != 0) return primary;
  if (fallback != null && fallback != 0) return fallback;
  return primary ?? fallback;
}

/// Apply day P&L / value from am-portfolio holding overlays onto a flat card.
TradePortfolioViewModel healLivePnlFromHoldingOverlays(
  TradePortfolioViewModel card,
  Map<String, PortfolioHoldingDayOverlay> overlays,
) {
  if (overlays.isEmpty) return card;

  var daySum = 0.0;
  var valueSum = 0.0;
  var hasDay = false;
  var hasValue = false;
  var winners = 0;
  var scored = 0;

  for (final overlay in overlays.values) {
    final value = overlay.currentValue;
    if (value != null && value > 0) {
      hasValue = true;
      valueSum += value;
    }
    var day = overlay.todayChange;
    if (day == null &&
        value != null &&
        value > 0 &&
        overlay.todayChangePercentage != null) {
      day = value * overlay.todayChangePercentage! / 100.0;
    }
    if (day != null) {
      hasDay = true;
      daySum += day;
      scored++;
      if (day > 0) winners++;
    }
  }

  final healedValue =
      card.totalValue <= 0 && hasValue ? valueSum : card.totalValue;
  final live = hasDay ? daySum : null;
  final pct =
      live != null && healedValue > 0 ? (live / healedValue) * 100 : null;
  final liveWin = scored > 0 ? winners / scored : null;

  return card.copyWith(
    totalValue: card.totalValue <= 0 && hasValue ? valueSum : null,
    totalGainLoss: card.totalGainLoss == 0 && live != null ? live : null,
    totalGainLossPercentage:
        card.totalGainLoss == 0 && pct != null ? pct : null,
    // Keep a measured closed-trade win rate (including 0%); the holdings
    // based rate is only a fallback for books with no closed trades.
    winRate:
        (card.winRate ?? 0) == 0 && !_hasClosedTrades(card) && liveWin != null
            ? liveWin
            : null,
    holdingsCount:
        card.holdingsCount <= 0 && overlays.isNotEmpty ? overlays.length : null,
  );
}

/// Holding row value: notes `currentValue=` from portfolio fallback, else LTP×qty.
double? holdingRowCurrentValue(TradeDetails trade) {
  final notes = trade.notes;
  if (notes != null && notes.isNotEmpty) {
    final match = RegExp(r'currentValue=([\d.]+)').firstMatch(notes);
    if (match != null) {
      final parsed = double.tryParse(match.group(1)!);
      if (parsed != null && parsed > 0) return parsed;
    }
  }
  final price = trade.currentPrice;
  final qty = trade.entryInfo.quantity;
  if (price != null && price > 0 && qty != null && qty > 0) {
    return price * qty;
  }
  return null;
}

/// Sum Trade holdings enrich metrics onto the discovery card Live P&L / Value / Win %.
TradePortfolioViewModel healLivePnlFromTradeHoldings(
  TradePortfolioViewModel card,
  TradeHoldings holdings,
) {
  var daySum = 0.0;
  var overallSum = 0.0;
  var valueSum = 0.0;
  var hasDay = false;
  var hasOverall = false;
  var hasValue = false;
  var scored = 0;
  var winners = 0;

  for (final trade in holdings.content) {
    final rowValue = holdingRowCurrentValue(trade);
    if (rowValue != null && rowValue > 0) {
      hasValue = true;
      valueSum += rowValue;
    }
    final metrics = trade.metrics;
    if (metrics == null) continue;
    final day = metrics.todayProfitLoss;
    if (day != null) {
      hasDay = true;
      daySum += day;
    }
    final overall = metrics.profitLoss;
    if (overall != null) {
      hasOverall = true;
      overallSum += overall;
    }
    final signal = overall ?? day;
    if (signal != null) {
      scored++;
      if (signal > 0) winners++;
    }
  }

  // Prefer non-zero overall; else 1D (flat overall must not mask session P&L).
  final dayOnly = hasDay ? daySum : null;
  final live = (hasOverall && overallSum != 0)
      ? overallSum
      : (dayOnly ?? (hasOverall ? overallSum : null));
  final liveWinRate = scored > 0 ? winners / scored : null;

  final healedValue =
      card.totalValue <= 0 && hasValue ? valueSum : card.totalValue;
  final pctBase = live ?? dayOnly;
  final pct =
      pctBase != null && healedValue > 0 ? (pctBase / healedValue) * 100 : null;

  final holdingRows = holdings.content.length;
  return card.copyWith(
    totalValue: card.totalValue <= 0 && hasValue ? valueSum : null,
    totalGainLoss: card.totalGainLoss == 0 && live != null
        ? live
        : (card.totalGainLoss == 0 && dayOnly != null ? dayOnly : null),
    totalGainLossPercentage:
        card.totalGainLoss == 0 && pct != null ? pct : null,
    winRate: (card.winRate ?? 0) == 0 &&
            !_hasClosedTrades(card) &&
            liveWinRate != null
        ? liveWinRate
        : null,
    holdingsCount:
        card.holdingsCount <= 0 && holdingRows > 0 ? holdingRows : null,
  );
}

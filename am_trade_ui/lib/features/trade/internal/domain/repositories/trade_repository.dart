import '../entities/calendar_latest_activity.dart';
import '../entities/trade_calendar.dart';
import '../entities/trade_controller_entities.dart';
import '../entities/trade_holding.dart';
import '../entities/trade_portfolio.dart';
import '../entities/trade_summary.dart';
import '../entities/trade_valuation.dart';

/// Repository interface for trade data operations
abstract class TradeRepository {
  /// Get list of portfolios for trading
  Future<TradePortfolioList> getTradePortfolios();

  /// Get holdings for a specific trade portfolio
  Future<TradeHoldings> getTradeHoldings(String portfolioId);

  Future<Map<String, TradeValuation>> getOpenTradeValuations(
    Iterable<TradeDetails> trades,
  );

  /// Get summary/analysis for a specific trade portfolio
  Future<TradeSummary> getTradeSummary(String portfolioId);

  /// Latest trade year/month for calendar default open; null when no trades.
  Future<CalendarLatestActivity?> getCalendarLatestActivity(String portfolioId);

  /// Get calendar analytics by month for a specific trade portfolio
  Future<TradeCalendar> getTradeCalendarByMonth(
    String portfolioId, {
    required int year,
    required int month,
  });

  /// Get calendar analytics by day for a specific trade portfolio
  Future<TradeCalendar> getTradeCalendarByDay(String portfolioId,
      {required DateTime date});

  /// Get calendar analytics by date range for a specific trade portfolio
  Future<TradeCalendar> getTradeCalendarByDateRange(
    String portfolioId, {
    required DateTime startDate,
    required DateTime endDate,
  });

  /// Get calendar analytics by quarter for a specific trade portfolio
  Future<TradeCalendar> getTradeCalendarByQuarter(
    String portfolioId, {
    required int year,
    required int quarter,
  });

  /// Get calendar analytics by financial year for a specific trade portfolio
  Future<TradeCalendar> getTradeCalendarByFinancialYear(
    String portfolioId, {
    required int financialYear,
  });

  /// Get calendar analytics for a specific trade portfolio (legacy - delegates to getTradeCalendarByMonth)
  @Deprecated('Use getTradeCalendarByMonth instead')
  Future<TradeCalendar> getTradeCalendar(String portfolioId,
      {int? year, int? month});

  /// Get portfolios stream for real-time updates
  Stream<TradePortfolioList> watchTradePortfolios();

  /// Get holdings stream for real-time updates
  Stream<TradeHoldings> watchTradeHoldings(String portfolioId);

  /// Get summary stream for real-time updates
  Stream<TradeSummary> watchTradeSummary(String portfolioId);

  /// Get calendar stream for real-time updates
  Stream<TradeCalendar> watchTradeCalendar(String portfolioId);

  /// Delete trade by ID
  Future<void> deleteTrade(String tradeId);

  /// Update cached portfolio name and description locally to bypass backend cache
  void updateCachedPortfolio(
      String portfolioId, String name, String? description);

  /// Remove cached portfolio locally to bypass backend cache
  void removeCachedPortfolio(String portfolioId);

  /// Add a newly created portfolio to the local cache immediately
  void addCachedPortfolio(TradePortfolio portfolio);
}

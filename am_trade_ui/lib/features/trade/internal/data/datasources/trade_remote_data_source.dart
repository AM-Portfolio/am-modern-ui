import 'dart:async';
import 'dart:math' as math;

import 'package:am_common/am_common.dart';
import '../dtos/calendar_latest_activity_dto.dart';
import '../dtos/trade_calendar_dto.dart';
import '../dtos/trade_controller_dtos.dart';
import '../dtos/trade_holding_dto.dart';
import '../dtos/trade_portfolio_dto.dart';
import '../portfolio_book_merge.dart';
import '../dtos/trade_portfolio_summary_dto.dart';
import '../../domain/entities/trade_valuation.dart';
import '../../domain/enums/trade_directions.dart';
import '../../domain/enums/trade_statuses.dart';
import 'trade_mock_data_helper.dart';

/// Abstract data source for trade data
abstract class TradeRemoteDataSource {
  /// Get trade portfolios from remote API
  Future<TradePortfolioListDto> getTradePortfolios();
  void forgetInFlightPortfolioLists();

  /// Get trade holdings from remote API
  Future<TradeHoldingsDto> getTradeHoldings(String portfolioId,
      {bool includeLivePrices = true});

  Future<Map<String, TradeValuation>> getOpenTradeValuations(List<String> tradeIds);

  /// Get trade summary from remote API
  Future<TradePortfolioSummaryDto> getTradeSummary(String portfolioId);

  /// Latest trade activity for calendar default open; null when 204 / no trades.
  Future<CalendarLatestActivityDto?> getCalendarLatestActivity(
      String portfolioId);

  /// Get trade calendar by month from remote API
  Future<TradeCalendarDto> getTradeCalendarByMonth(
    String portfolioId, {
    required int year,
    required int month,
  });

  /// Get trade calendar by day from remote API
  Future<TradeCalendarDto> getTradeCalendarByDay(String portfolioId,
      {required DateTime date});

  /// Get trade calendar by date range from remote API
  Future<TradeCalendarDto> getTradeCalendarByDateRange(
    String portfolioId, {
    required DateTime startDate,
    required DateTime endDate,
  });

  /// Get trade calendar by quarter from remote API
  Future<TradeCalendarDto> getTradeCalendarByQuarter(
    String portfolioId, {
    required int year,
    required int quarter,
  });

  /// Get trade calendar by financial year from remote API
  Future<TradeCalendarDto> getTradeCalendarByFinancialYear(
    String portfolioId, {
    required int financialYear,
  });

  /// Get trade calendar from remote API (legacy - delegates to getTradeCalendarByMonth)
  @Deprecated('Use getTradeCalendarByMonth instead')
  Future<TradeCalendarDto> getTradeCalendar(String portfolioId,
      {int? year, int? month});

  /// Delete trade by ID
  Future<void> deleteTrade(String tradeId);
}

/// Concrete implementation of trade remote data source
class TradeRemoteDataSourceImpl implements TradeRemoteDataSource {
  const TradeRemoteDataSourceImpl({
    required ApiClient apiClient,
    required TradeApiConfig tradeConfig,
    PortfolioApiConfig? portfolioConfig,
    bool useMockData = false,
  })  : _apiClient = apiClient,
        _tradeConfig = tradeConfig,
        _portfolioConfig = portfolioConfig,
        _useMockData = useMockData;

  final ApiClient _apiClient;
  final TradeApiConfig _tradeConfig;
  final PortfolioApiConfig? _portfolioConfig;

  String get _tradeListUri => withIncludePaper(
        _buildUri(_tradeConfig.baseUrl, _tradeConfig.portfolioListResource),
      );

  @override
  void forgetInFlightPortfolioLists() {
    _apiClient.forgetInFlightGet(_tradeListUri);
    final portfolio = _portfolioConfig;
    if (portfolio != null && portfolio.baseUrl.isNotEmpty) {
      _apiClient.forgetInFlightGet(
        _buildUri(portfolio.baseUrl, '/v1/portfolios/list'),
      );
    }
  }

  /// Only when config says so — never inject mock-pf-001 against dig/prod just because kDebugMode.
  final bool _useMockData;

  /// Broker and email books live on the portfolio list, not the trade summary.
  /// A failed portfolio call leaves the trade rows in place.
  Future<List<TradePortfolioDto>> _loadPortfolioServiceBooks() async {
    final portfolio = _portfolioConfig;
    if (portfolio == null || portfolio.baseUrl.isEmpty) return const [];
    try {
      final uri = _buildUri(portfolio.baseUrl, '/v1/portfolios/list');
      return await _apiClient.get<List<TradePortfolioDto>>(
        uri,
        parser: parsePortfolioServiceBooks,
      );
    } catch (e) {
      AppLogger.warning(
        'Portfolio list unavailable; trade books only',
        tag: 'TradeRemoteDataSource',
        error: e,
      );
      return const [];
    }
  }

  /// Helper to safely build URI avoiding double slashes
  String _buildUri(String baseUrl, String resource) {
    final cleanBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final cleanResource = resource.startsWith('/') ? resource : '/$resource';
    return '$cleanBase$cleanResource';
  }

  /// Shared calendar parser — never throws on null / sparse rows.
  TradeCalendarDto _parseTradeCalendarResponse(dynamic data) {
    if (data == null) return const TradeCalendarDto(portfolioTrades: {});

    if (data is List) {
      if (data.isEmpty) return const TradeCalendarDto(portfolioTrades: {});
      final portfolioTrades = <String, List<TradeDetailsDto>>{};
      for (final item in data) {
        if (item is! Map) continue;
        try {
          final tradeJson = Map<String, dynamic>.from(item);
          final pid = tradeJson['customPortfolioId'] as String? ??
              tradeJson['portfolioId'] as String?;
          if (pid == null || pid.isEmpty) continue;
          final trade = TradeDetailsDto.fromJson(tradeJson);
          portfolioTrades.putIfAbsent(pid, () => []).add(trade);
        } catch (_) {
          // Skip bad row.
        }
      }
      return TradeCalendarDto(portfolioTrades: portfolioTrades);
    }

    if (data is Map) {
      final json = Map<String, dynamic>.from(data);
      if (json.isEmpty) return const TradeCalendarDto(portfolioTrades: {});
      return TradeCalendarDto.fromJson(json);
    }

    return const TradeCalendarDto(portfolioTrades: {});
  }

  @override
  Future<TradePortfolioListDto> getTradePortfolios() async {
    AppLogger.methodEntry('getTradePortfolios',
        tag: 'TradeRemoteDataSource', params: {});

    final books = _loadPortfolioServiceBooks();
    try {
      // Trade API: GET /v1/portfolio-summary/by-owner — owner from JWT (UserContext).
      // includePaper keeps PAPER books (Paper OMS test) so Calendar and Analysis
      // can use that trade id. Do not append userId: /by-owner/{id} is a
      // different fallback endpoint (single summary).
      final response = await _apiClient.get<TradePortfolioListDto>(
        _tradeListUri,
        parser: (data) {
          if (data is List) {
            return TradePortfolioListDto(
              portfolios: data.map((item) {
                final json = item as Map<String, dynamic>;
                final enriched = Map<String, dynamic>.from(json);
                final metrics = json['metrics'];
                if (metrics is Map<String, dynamic>) {
                  // Only copy non-null values from metrics to avoid overwriting
                  // top-level fields (e.g., totalValue) with explicit nulls.
                  metrics.forEach((key, value) {
                    // DTO normalizes the backend percentage-point value (67.76)
                    // to a ratio. Do not shadow that conversion with a flat copy.
                    if (value != null && key != 'winRate') {
                      enriched[key] = value;
                    }
                  });
                }
                // Map currentCapital → totalValue as a fallback when metrics.totalValue was null
                if (enriched['totalValue'] == null &&
                    enriched['currentCapital'] != null) {
                  enriched['totalValue'] = enriched['currentCapital'];
                }
                return TradePortfolioDto.fromJson(enriched);
              }).toList(),
              totalCount: data.length,
            );
          }
          return TradePortfolioListDto.fromJson(data! as Map<String, dynamic>);
        },
      );

      final merged = mergePortfolioBooks(response, await books);

      AppLogger.info('Trade portfolios fetched successfully from API',
          tag: 'TradeRemoteDataSource');
      AppLogger.methodExit('getTradePortfolios',
          tag: 'TradeRemoteDataSource', result: 'success');

      return merged;
    } catch (e) {
      AppLogger.error(
        'Failed to fetch trade portfolios',
        tag: 'TradeRemoteDataSource',
        error: e,
        stackTrace: StackTrace.current,
      );

      final availableBooks = await books;
      if (availableBooks.isNotEmpty) {
        return mergePortfolioBooks(
          const TradePortfolioListDto(portfolios: []),
          availableBooks,
        );
      }

      if (_useMockData) {
        try {
          AppLogger.info('Loading mock trade portfolios',
              tag: 'TradeRemoteDataSource');
          return await TradeMockDataHelper.getMockTradePortfolios();
        } catch (mockError) {
          AppLogger.error('Failed to load mock data',
              tag: 'TradeRemoteDataSource', error: mockError);
          rethrow;
        }
      } else {
        rethrow;
      }
    }
  }

  @override
  Future<Map<String, TradeValuation>> getOpenTradeValuations(List<String> tradeIds) async {
    final cleanIds = tradeIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
    if (cleanIds.isEmpty) return const {};

    const maxBatchSize = 200;
    const maxConcurrentBatches = 3;
    const totalTimeout = Duration(seconds: 35);
    final deadline = DateTime.now().add(totalTimeout);

    final batches = <List<String>>[
      for (var start = 0; start < cleanIds.length; start += maxBatchSize)
        cleanIds.sublist(start, math.min(start + maxBatchSize, cleanIds.length)),
    ];

    final combined = <String, TradeValuation>{};
    Object? lastError;
    var anyBatchSucceeded = false;
    var nextBatchIndex = 0;

    Future<void> runWorker() async {
      while (nextBatchIndex < batches.length) {
        final batch = batches[nextBatchIndex++];
        final remaining = deadline.difference(DateTime.now());
        if (remaining <= Duration.zero) {
          lastError ??= TimeoutException(
            'Valuations deadline (${totalTimeout.inSeconds}s) exceeded',
          );
          return;
        }
        try {
          final batchResult = await _apiClient.post<Map<String, TradeValuation>>(
            _buildUri(_tradeConfig.baseUrl, 'v2/trades/valuations'),
            body: {'tradeIds': batch},
            timeout: remaining,
            parser: (data) {
              final valuations = <String, TradeValuation>{};
              if (data is! List) return valuations;
              for (final row in data.whereType<Map<String, dynamic>>()) {
                final id = row['tradeId'];
                final price = _asDoubleOrNull(row['currentPrice']);
                if (id is! String || price == null || !price.isFinite || price <= 0) {
                  continue;
                }
                final rawTimestamp = row['quoteTimestamp'];
                valuations[id] = TradeValuation(
                  currentPrice: price,
                  profitLoss: _asDoubleOrNull(row['profitLoss']),
                  profitLossPercentage:
                      _asDoubleOrNull(row['profitLossPercentage']),
                  todayProfitLoss: _asDoubleOrNull(row['todayProfitLoss']),
                  todayProfitLossPercentage:
                      _asDoubleOrNull(row['todayProfitLossPercentage']),
                  unrealizedBasis: row['unrealizedBasis'] as String?,
                  quoteTimestamp: rawTimestamp is String
                      ? DateTime.tryParse(rawTimestamp)
                      : null,
                  priceStale: row['priceStale'] == true,
                );
              }
              return valuations;
            },
          );
          combined.addAll(batchResult);
          anyBatchSucceeded = true;
        } catch (e) {
          lastError = e;
          AppLogger.warning(
            'Valuations batch failed (${batch.length} ids): ${e.runtimeType}',
            tag: 'TradeRemoteDataSource',
          );
        }
      }
    }

    final workerCount = math.min(maxConcurrentBatches, batches.length);
    await Future.wait([for (var i = 0; i < workerCount; i++) runWorker()]);

    if (!anyBatchSucceeded && lastError != null) {
      throw lastError!;
    }
    return combined;
  }

  @override
  Future<TradeHoldingsDto> getTradeHoldings(String portfolioId,
      {bool includeLivePrices = true}) async {
    AppLogger.methodEntry(
      'getTradeHoldings',
      tag: 'TradeRemoteDataSource',
      params: {'portfolioId': portfolioId},
    );

    try {
      final baseUri =
          _buildUri(_tradeConfig.baseUrl, _tradeConfig.holdingsResource);
      final uri = '$baseUri/${Uri.encodeComponent(portfolioId)}';
      const pageSize = 250;
      const maxConcurrentPages = 4;
      Future<TradeHoldingsDto> loadPage(int page) =>
          _apiClient.get<TradeHoldingsDto>(
            uri,
            queryParams: {
              'page': '$page',
              'size': '$pageSize',
              'includeLivePrices': '$includeLivePrices',
            },
            parser: (data) =>
                TradeHoldingsDto.fromJson(data as Map<String, dynamic>),
          );

      final firstPage = await loadPage(0);
      final allTrades = [...firstPage.content];
      // Holdings aggregates and trade search both require the complete set.
      // Fetch remaining pages in bounded parallel chunks instead of sequentially.
      if (!firstPage.last && firstPage.number + 1 < firstPage.totalPages) {
        var lastSeenPage = firstPage.number;
        final remaining = [
          for (var p = firstPage.number + 1; p < firstPage.totalPages; p++) p,
        ];
        for (var i = 0; i < remaining.length; i += maxConcurrentPages) {
          final chunk = remaining.sublist(
            i,
            math.min(i + maxConcurrentPages, remaining.length),
          );
          final pages = await Future.wait(chunk.map(loadPage));
          var reachedLast = false;
          for (final next in pages) {
            if (next.number <= lastSeenPage) {
              throw StateError(
                  'Trade holdings response did not advance the page');
            }
            allTrades.addAll(next.content);
            lastSeenPage = next.number;
            if (next.last) {
              reachedLast = true;
              break;
            }
          }
          if (reachedLast) break;
        }
      }
      final response = TradeHoldingsDto(
        content: allTrades,
        totalElements: allTrades.length,
        totalPages: 1,
        size: allTrades.length,
        numberOfElements: allTrades.length,
        empty: allTrades.isEmpty,
      );

      // Demo / broker portfolios often have holdings in am-portfolio but no
      // trade-execution rows. Fall back so Trade → Holdings stays in sync.
      if (response.empty || response.content.isEmpty) {
        final fromPortfolio = await _holdingsFromPortfolioApi(portfolioId);
        if (fromPortfolio != null && !fromPortfolio.empty) {
          AppLogger.info(
            'Trade holdings empty — using portfolio holdings fallback '
            '(${fromPortfolio.totalElements} rows) for $portfolioId',
            tag: 'TradeRemoteDataSource',
          );
          AppLogger.methodExit('getTradeHoldings',
              tag: 'TradeRemoteDataSource',
              result: 'success_portfolio_fallback');
          return fromPortfolio;
        }
      }

      AppLogger.info('Trade holdings fetched successfully from API',
          tag: 'TradeRemoteDataSource');
      AppLogger.methodExit('getTradeHoldings',
          tag: 'TradeRemoteDataSource', result: 'success');

      return response;
    } catch (e) {
      AppLogger.error(
        'Failed to fetch trade holdings',
        tag: 'TradeRemoteDataSource',
        error: e,
        stackTrace: StackTrace.current,
      );

      try {
        final fromPortfolio = await _holdingsFromPortfolioApi(portfolioId);
        if (fromPortfolio != null && !fromPortfolio.empty) {
          AppLogger.info(
            'Trade holdings API failed — using portfolio holdings fallback',
            tag: 'TradeRemoteDataSource',
          );
          return fromPortfolio;
        }
      } catch (_) {}

      if (_useMockData) {
        try {
          AppLogger.info('Loading mock trade holdings',
              tag: 'TradeRemoteDataSource');
          return await TradeMockDataHelper.getMockTradeHoldings();
        } catch (mockError) {
          AppLogger.error('Failed to load mock data',
              tag: 'TradeRemoteDataSource', error: mockError);
          rethrow;
        }
      } else {
        rethrow;
      }
    }
  }

  /// GET {portfolioBase}/v1/portfolios/holdings?portfolioId=… and map to trade holdings shape.
  Future<TradeHoldingsDto?> _holdingsFromPortfolioApi(
      String portfolioId) async {
    final portfolio = _portfolioConfig;
    if (portfolio == null || portfolio.baseUrl.isEmpty) {
      return null;
    }
    final baseUri = _buildUri(portfolio.baseUrl, portfolio.holdingsResource);
    final fullUri = portfolioId.isEmpty || portfolioId == 'all'
        ? baseUri
        : '$baseUri?portfolioId=$portfolioId';

    return _apiClient.get<TradeHoldingsDto>(
      fullUri,
      parser: (data) {
        if (data is! Map) {
          return const TradeHoldingsDto(empty: true);
        }
        final equities = (data['equityHoldings'] as List?) ?? const [];
        final list = <TradeDetailsDto>[];
        for (var i = 0; i < equities.length; i++) {
          final raw = equities[i];
          if (raw is! Map) continue;
          final json = Map<String, dynamic>.from(raw);
          final symbol = (json['symbol'] as String?)?.trim() ?? '';
          if (symbol.isEmpty) continue;
          final qty = _asDoubleOrNull(json['quantity']) ?? 0;
          final reportedCost = _asDoubleOrNull(json['investmentCost']) ?? 0;
          final reportedAvg = _asDoubleOrNull(json['averageBuyingPrice']) ?? 0;
          final currentPrice = _asDoubleOrNull(json['currentPrice']) ?? 0;
          final currentValue = _asDoubleOrNull(json['currentValue']) ??
              (currentPrice > 0 && qty > 0 ? currentPrice * qty : null);
          final investment = reportedCost > 0
              ? reportedCost
              : (reportedAvg > 0 && qty > 0 ? reportedAvg * qty : 0.0);
          final gainLoss = _asDoubleOrNull(json['gainLoss']) ??
              (investment > 0 && currentValue != null
                  ? currentValue - investment
                  : null);
          final gainLossPct = _asDoubleOrNull(json['gainLossPercentage']) ??
              (investment > 0 && gainLoss != null
                  ? gainLoss / investment * 100
                  : null);
          final todayGain = _asDoubleOrNull(json['todayGainLoss']);
          final todayGainPct =
              _asDoubleOrNull(json['todayGainLossPercentage']) ??
                  _asDoubleOrNull(json['percentageChange']);
          // Unknown cost must stay null — never invent avgPrice=0 from investmentCost=0.
          final avgPrice =
              (investment > 0 && qty > 0) ? investment / qty : null;
          final name = (json['name'] as String?)?.trim();
          final isin = (json['isin'] as String?)?.trim();
          final hasToday = json['todayGainLoss'] != null ||
              json['todayGainLossPercentage'] != null ||
              json['percentageChange'] != null;

          list.add(TradeDetailsDto(
            tradeId: 'demo-holding-$portfolioId-$symbol-$i',
            portfolioId: portfolioId,
            symbol: symbol,
            instrumentInfo: InstrumentInfoDto(
              symbol: symbol,
              isin: isin?.isEmpty == true ? null : isin,
              description: (name != null && name.isNotEmpty) ? name : symbol,
            ),
            status: TradeStatuses.open,
            tradePositionType: TradeDirections.long,
            entryInfo: EntryExitInfoDto(
              price: avgPrice,
              quantity: qty.round(),
              totalValue: investment > 0 ? investment : null,
            ),
            currentPrice: currentPrice > 0 ? currentPrice : null,
            metrics: TradeMetricsDto(
              // Keep overall and 1D distinct — discovery heal sums todayProfitLoss
              // for Live P&L/1D and profitLoss for overall when cost is known.
              profitLoss: gainLoss,
              profitLossPercentage: gainLossPct,
              todayProfitLoss: hasToday ? todayGain : null,
              todayProfitLossPercentage: hasToday ? todayGainPct : null,
            ),
            notes: currentValue != null && currentValue > 0
                ? 'currentValue=$currentValue'
                : null,
          ));
        }
        return TradeHoldingsDto(
          content: list,
          totalElements: list.length,
          totalPages: 1,
          last: true,
          first: true,
          size: list.isNotEmpty ? list.length : 50,
          numberOfElements: list.length,
          empty: list.isEmpty,
          pageable: const PageableDto(
              pageNumber: 0, pageSize: 50, paged: false, unpaged: true),
        );
      },
    );
  }

  static double? _asDoubleOrNull(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  @override
  Future<TradePortfolioSummaryDto> getTradeSummary(String portfolioId) async {
    AppLogger.methodEntry(
      'getTradeSummary',
      tag: 'TradeRemoteDataSource',
      params: {'portfolioId': portfolioId},
    );

    try {
      // Trade API Spec: GET /v1/portfolio-summary/{portfolioId}
      final baseUri = _buildUri(
          _tradeConfig.baseUrl, _tradeConfig.portfolioSummaryResource);
      final fullUri = '$baseUri/$portfolioId';

      final response = await _apiClient.get<TradePortfolioSummaryDto>(
        fullUri,
        parser: (data) =>
            TradePortfolioSummaryDto.fromJson(data! as Map<String, dynamic>),
      );

      AppLogger.info('Trade summary fetched successfully from API',
          tag: 'TradeRemoteDataSource');
      AppLogger.methodExit('getTradeSummary',
          tag: 'TradeRemoteDataSource', result: 'success');

      return response;
    } catch (e) {
      AppLogger.error(
        'Failed to fetch trade summary',
        tag: 'TradeRemoteDataSource',
        error: e,
        stackTrace: StackTrace.current,
      );

      if (_useMockData) {
        try {
          AppLogger.info('Loading mock trade summary',
              tag: 'TradeRemoteDataSource');
          return await TradeMockDataHelper.getMockTradeSummary();
        } catch (mockError) {
          AppLogger.error('Failed to load mock data',
              tag: 'TradeRemoteDataSource', error: mockError);
          rethrow;
        }
      } else {
        rethrow;
      }
    }
  }

  @override
  Future<CalendarLatestActivityDto?> getCalendarLatestActivity(
      String portfolioId) async {
    AppLogger.methodEntry(
      'getCalendarLatestActivity',
      tag: 'TradeRemoteDataSource',
      params: {'portfolioId': portfolioId},
    );

    try {
      final baseUri =
          _buildUri(_tradeConfig.baseUrl, 'v1/trades/calendar/latest-activity');
      final fullUri =
          portfolioId == 'all' ? baseUri : '$baseUri?portfolioId=$portfolioId';

      final response = await _apiClient.get<CalendarLatestActivityDto?>(
        fullUri,
        parser: (data) {
          if (data == null) return null;
          if (data is! Map<String, dynamic>) return null;
          if (data.isEmpty) return null;
          return CalendarLatestActivityDto.fromJson(data);
        },
      );

      AppLogger.methodExit(
        'getCalendarLatestActivity',
        tag: 'TradeRemoteDataSource',
        result:
            response == null ? 'empty' : '${response.year}-${response.month}',
      );
      return response;
    } catch (e, stackTrace) {
      AppLogger.error(
        'Failed to fetch calendar latest activity',
        tag: 'TradeRemoteDataSource',
        error: e,
        stackTrace: stackTrace,
      );
      if (_useMockData) {
        final now = DateTime.now();
        return CalendarLatestActivityDto(
          lastTradeDate: now,
          year: now.year,
          month: now.month,
        );
      }
      rethrow;
    }
  }

  @override
  Future<TradeCalendarDto> getTradeCalendarByMonth(
    String portfolioId, {
    required int year,
    required int month,
  }) async {
    AppLogger.methodEntry(
      'getTradeCalendarByMonth',
      tag: 'TradeRemoteDataSource',
      params: {'portfolioId': portfolioId, 'year': year, 'month': month},
    );

    try {
      var resource = _tradeConfig.calendarMonthResource;

      String fullUri;
      if (resource.contains('{portfolioId}')) {
        fullUri =
            '${_buildUri(_tradeConfig.baseUrl, resource.replaceAll('{portfolioId}', portfolioId))}?year=$year&month=$month';
      } else {
        fullUri = portfolioId == 'all'
            ? '${_buildUri(_tradeConfig.baseUrl, resource)}?year=$year&month=$month'
            : '${_buildUri(_tradeConfig.baseUrl, resource)}?portfolioId=$portfolioId&year=$year&month=$month';
      }

      AppLogger.info('Fetching calendar for year=$year, month=$month',
          tag: 'TradeRemoteDataSource');

      final response = await _apiClient.get<TradeCalendarDto>(
        '$fullUri&includeLivePrices=false',
        parser: _parseTradeCalendarResponse,
      );

      AppLogger.info('Trade calendar by month fetched successfully from API',
          tag: 'TradeRemoteDataSource');
      AppLogger.methodExit('getTradeCalendarByMonth',
          tag: 'TradeRemoteDataSource', result: 'success');

      return response;
    } catch (e) {
      AppLogger.error(
        'Failed to fetch trade calendar by month',
        tag: 'TradeRemoteDataSource',
        error: e,
        stackTrace: StackTrace.current,
      );

      if (_useMockData) {
        try {
          AppLogger.info('Loading mock trade calendar',
              tag: 'TradeRemoteDataSource');
          return await TradeMockDataHelper.getMockTradeCalendar();
        } catch (mockError) {
          AppLogger.error('Failed to load mock data',
              tag: 'TradeRemoteDataSource', error: mockError);
          rethrow;
        }
      } else {
        rethrow;
      }
    }
  }

  @override
  Future<TradeCalendarDto> getTradeCalendarByDay(String portfolioId,
      {required DateTime date}) async {
    AppLogger.methodEntry(
      'getTradeCalendarByDay',
      tag: 'TradeRemoteDataSource',
      params: {'portfolioId': portfolioId, 'date': date.toIso8601String()},
    );

    try {
      // Trade API Spec: GET /v1/trades/calendar/day?date={date}&portfolioId={id}
      final formattedDate =
          '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

      var resource = _tradeConfig.calendarDayResource;
      String fullUri;
      if (resource.contains('{portfolioId}')) {
        fullUri =
            '${_buildUri(_tradeConfig.baseUrl, resource.replaceAll('{portfolioId}', portfolioId))}?date=$formattedDate';
      } else {
        fullUri = portfolioId == 'all'
            ? '${_buildUri(_tradeConfig.baseUrl, resource)}?date=$formattedDate'
            : '${_buildUri(_tradeConfig.baseUrl, resource)}?date=$formattedDate&portfolioId=$portfolioId';
      }

      AppLogger.info('Fetching calendar for date=$formattedDate',
          tag: 'TradeRemoteDataSource');

      final response = await _apiClient.get<TradeCalendarDto>(
        '$fullUri&includeLivePrices=false',
        parser: _parseTradeCalendarResponse,
      );

      AppLogger.info('Trade calendar by day fetched successfully from API',
          tag: 'TradeRemoteDataSource');
      AppLogger.methodExit('getTradeCalendarByDay',
          tag: 'TradeRemoteDataSource', result: 'success');

      return response;
    } catch (e) {
      AppLogger.error(
        'Failed to fetch trade calendar by day',
        tag: 'TradeRemoteDataSource',
        error: e,
        stackTrace: StackTrace.current,
      );

      if (_useMockData) {
        try {
          AppLogger.info('Loading mock trade calendar by day',
              tag: 'TradeRemoteDataSource');
          return await TradeMockDataHelper.getMockTradeCalendarByDay();
        } catch (mockError) {
          AppLogger.error('Failed to load mock data',
              tag: 'TradeRemoteDataSource', error: mockError);
          rethrow;
        }
      } else {
        rethrow;
      }
    }
  }

  @override
  Future<TradeCalendarDto> getTradeCalendarByDateRange(
    String portfolioId, {
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    AppLogger.methodEntry(
      'getTradeCalendarByDateRange',
      tag: 'TradeRemoteDataSource',
      params: {
        'portfolioId': portfolioId,
        'startDate': startDate.toIso8601String(),
        'endDate': endDate.toIso8601String(),
      },
    );

    try {
      // Trade API Spec: GET /v1/trades/calendar/custom?portfolioId={id}&startDate={start}&endDate={end}&page=0&size=50
      final formattedStartDate =
          '${startDate.year}-${startDate.month.toString().padLeft(2, '0')}-${startDate.day.toString().padLeft(2, '0')}';
      final formattedEndDate =
          '${endDate.year}-${endDate.month.toString().padLeft(2, '0')}-${endDate.day.toString().padLeft(2, '0')}';

      // Using generic resource if available or hardcoded for now, but using _buildUri
      // "v1/trades/calendar/custom"
      final fullUri = portfolioId == 'all'
          ? '${_buildUri(_tradeConfig.baseUrl, 'v1/trades/calendar/custom')}?startDate=$formattedStartDate&endDate=$formattedEndDate&page=0&size=50&includeLivePrices=false'
          : '${_buildUri(_tradeConfig.baseUrl, 'v1/trades/calendar/custom')}?portfolioId=$portfolioId&startDate=$formattedStartDate&endDate=$formattedEndDate&page=0&size=50&includeLivePrices=false';

      AppLogger.info(
        'Fetching calendar for date range=$formattedStartDate to $formattedEndDate',
        tag: 'TradeRemoteDataSource',
      );

      final response = await _apiClient.get<TradeCalendarDto>(
        fullUri,
        parser: _parseTradeCalendarResponse,
      );

      AppLogger.info(
          'Trade calendar by date range fetched successfully from API',
          tag: 'TradeRemoteDataSource');
      AppLogger.methodExit('getTradeCalendarByDateRange',
          tag: 'TradeRemoteDataSource', result: 'success');

      return response;
    } catch (e) {
      AppLogger.error(
        'Failed to fetch trade calendar by date range',
        tag: 'TradeRemoteDataSource',
        error: e,
        stackTrace: StackTrace.current,
      );

      if (_useMockData) {
        try {
          AppLogger.info('Loading mock trade calendar by date range',
              tag: 'TradeRemoteDataSource');
          return await TradeMockDataHelper.getMockTradeCalendarByDateRange();
        } catch (mockError) {
          AppLogger.error('Failed to load mock data',
              tag: 'TradeRemoteDataSource', error: mockError);
          rethrow;
        }
      } else {
        rethrow;
      }
    }
  }

  @override
  Future<TradeCalendarDto> getTradeCalendarByQuarter(
    String portfolioId, {
    required int year,
    required int quarter,
  }) async {
    AppLogger.methodEntry(
      'getTradeCalendarByQuarter',
      tag: 'TradeRemoteDataSource',
      params: {'portfolioId': portfolioId, 'year': year, 'quarter': quarter},
    );

    try {
      // Trade API Spec: GET /v1/trades/calendar/quarter?portfolioId={id}&year={year}&quarter={quarter}
      var resource = _tradeConfig.calendarQuarterResource;
      String fullUri;
      if (resource.contains('{portfolioId}')) {
        fullUri =
            '${_buildUri(_tradeConfig.baseUrl, resource.replaceAll('{portfolioId}', portfolioId))}?year=$year&quarter=$quarter';
      } else {
        fullUri = portfolioId == 'all'
            ? '${_buildUri(_tradeConfig.baseUrl, resource)}?year=$year&quarter=$quarter'
            : '${_buildUri(_tradeConfig.baseUrl, resource)}?portfolioId=$portfolioId&year=$year&quarter=$quarter';
      }

      AppLogger.info('Fetching calendar for year=$year, quarter=$quarter',
          tag: 'TradeRemoteDataSource');

      final response = await _apiClient.get<TradeCalendarDto>(
        fullUri,
        parser: _parseTradeCalendarResponse,
      );

      AppLogger.info('Trade calendar by quarter fetched successfully from API',
          tag: 'TradeRemoteDataSource');
      AppLogger.methodExit('getTradeCalendarByQuarter',
          tag: 'TradeRemoteDataSource', result: 'success');

      return response;
    } catch (e) {
      AppLogger.error(
        'Failed to fetch trade calendar by quarter',
        tag: 'TradeRemoteDataSource',
        error: e,
        stackTrace: StackTrace.current,
      );

      if (_useMockData) {
        try {
          AppLogger.info('Loading mock trade calendar',
              tag: 'TradeRemoteDataSource');
          return await TradeMockDataHelper.getMockTradeCalendar();
        } catch (mockError) {
          AppLogger.error('Failed to load mock data',
              tag: 'TradeRemoteDataSource', error: mockError);
          rethrow;
        }
      } else {
        rethrow;
      }
    }
  }

  @override
  Future<TradeCalendarDto> getTradeCalendarByFinancialYear(
    String portfolioId, {
    required int financialYear,
  }) async {
    AppLogger.methodEntry(
      'getTradeCalendarByFinancialYear',
      tag: 'TradeRemoteDataSource',
      params: {'portfolioId': portfolioId, 'financialYear': financialYear},
    );

    try {
      // Trade API Spec: GET /v1/trades/calendar/financial-year?portfolioId={id}&financialYear={year}
      var resource = _tradeConfig.calendarFinancialYearResource;
      String fullUri;
      if (resource.contains('{portfolioId}')) {
        fullUri =
            '${_buildUri(_tradeConfig.baseUrl, resource.replaceAll('{portfolioId}', portfolioId))}?financialYear=$financialYear';
      } else {
        fullUri = portfolioId == 'all'
            ? '${_buildUri(_tradeConfig.baseUrl, resource)}?financialYear=$financialYear'
            : '${_buildUri(_tradeConfig.baseUrl, resource)}?portfolioId=$portfolioId&financialYear=$financialYear';
      }

      AppLogger.info('Fetching calendar for financial year=$financialYear',
          tag: 'TradeRemoteDataSource');

      final response = await _apiClient.get<TradeCalendarDto>(
        fullUri,
        parser: _parseTradeCalendarResponse,
      );

      AppLogger.info(
          'Trade calendar by financial year fetched successfully from API',
          tag: 'TradeRemoteDataSource');
      AppLogger.methodExit('getTradeCalendarByFinancialYear',
          tag: 'TradeRemoteDataSource', result: 'success');

      return response;
    } catch (e) {
      AppLogger.error(
        'Failed to fetch trade calendar by financial year',
        tag: 'TradeRemoteDataSource',
        error: e,
        stackTrace: StackTrace.current,
      );

      if (_useMockData) {
        try {
          AppLogger.info('Loading mock trade calendar',
              tag: 'TradeRemoteDataSource');
          return await TradeMockDataHelper.getMockTradeCalendar();
        } catch (mockError) {
          AppLogger.error('Failed to load mock data',
              tag: 'TradeRemoteDataSource', error: mockError);
          rethrow;
        }
      } else {
        rethrow;
      }
    }
  }

  @override
  Future<TradeCalendarDto> getTradeCalendar(String portfolioId,
      {int? year, int? month}) async {
    // Legacy method - delegates to getTradeCalendarByMonth
    final now = DateTime.now();
    final targetYear = year ?? now.year;
    final targetMonth = month ?? now.month;

    return getTradeCalendarByMonth(portfolioId,
        year: targetYear, month: targetMonth);
  }

  @override
  Future<void> deleteTrade(String tradeId) async {
    AppLogger.methodEntry('deleteTrade',
        tag: 'TradeRemoteDataSource', params: {'tradeId': tradeId});

    try {
      final baseUri = _buildUri(_tradeConfig.baseUrl, '/details/$tradeId');
      await _apiClient.delete<void>(
        baseUri,
        parser: (_) {}, // No content expected
      );
      AppLogger.info('Trade deleted successfully',
          tag: 'TradeRemoteDataSource');
    } catch (e) {
      AppLogger.error('Failed to delete trade',
          tag: 'TradeRemoteDataSource', error: e);
      rethrow;
    }
  }
}

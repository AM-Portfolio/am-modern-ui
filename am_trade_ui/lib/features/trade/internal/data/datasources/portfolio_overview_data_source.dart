import 'package:am_common/am_common.dart';

import '../dtos/portfolio_summary_response_dto.dart';

/// Day P&L overlay from am-portfolio holdings (symbol → day move / value).
class PortfolioHoldingDayOverlay {
  const PortfolioHoldingDayOverlay({
    this.todayChange,
    this.todayChangePercentage,
    this.currentValue,
    this.currentPrice,
  });

  final double? todayChange;
  final double? todayChangePercentage;
  final double? currentValue;
  final double? currentPrice;
}

/// Normalize am-portfolio V1 summary JSON → Trade DTO field names.
///
/// Cost-incomplete demat books often send `totalGainLoss: 0` / omit overall while
/// `todayGainLoss` is real. Plain `??=` leaves the zero and Live P&L stays ₹0.
Map<String, dynamic> normalizePortfolioSummaryJson(Map<String, dynamic> raw) {
  final json = Map<String, dynamic>.from(raw);

  final value = _jsonNum(json['totalValue']) ?? _jsonNum(json['currentValue']);
  if (value != null) json['totalValue'] = value;

  final day = _jsonNum(json['todayGainLoss']) ?? _jsonNum(json['todayChange']);
  final dayPct = _jsonNum(json['todayGainLossPercentage']) ??
      _jsonNum(json['todayChangePercentage']);
  final overall = _jsonNum(json['totalGainLoss']) ?? _jsonNum(json['gainLoss']);
  final overallPct = _jsonNum(json['totalGainLossPercentage']) ??
      _jsonNum(json['gainLossPercentage']);

  if (day != null) json['todayChange'] = day;
  if (dayPct != null) json['todayChangePercentage'] = dayPct;

  // Card Live P&L: non-zero overall wins; else promote non-zero 1D.
  if (overall != null && overall != 0) {
    json['totalGainLoss'] = overall;
    if (overallPct != null) json['totalGainLossPercentage'] = overallPct;
  } else if (day != null && day != 0) {
    json['totalGainLoss'] = day;
    // Always replace: a retained overall percentage belongs to the overall
    // metric, not to the 1D amount promoted into its place.
    json['totalGainLossPercentage'] = dayPct;
  } else {
    if (overall != null) {
      json['totalGainLoss'] = overall;
    } else if (day != null) {
      json['totalGainLoss'] = day;
    }
    final pct = overallPct ?? dayPct;
    if (pct != null) json['totalGainLossPercentage'] = pct;
  }

  json['investedValue'] ??= json['investmentValue'];
  return json;
}

double? _jsonNum(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString());
}

/// Abstract contract for fetching live portfolio summary data from am-portfolio.
abstract class PortfolioOverviewDataSource {
  /// Live summary for a single portfolio UUID. Null on miss/error.
  Future<PortfolioSummaryResponseDto?> getPortfolioSummary(String portfolioId);

  /// Per-symbol day P&L / value from Portfolio holdings — used when Trade
  /// enrich leaves todayProfitLoss null (missing previousClose on dig quotes).
  Future<Map<String, PortfolioHoldingDayOverlay>> getHoldingDayOverlays(
    String portfolioId,
  );
}

/// Concrete implementation that calls the am-portfolio REST API.
class PortfolioOverviewDataSourceImpl implements PortfolioOverviewDataSource {
  PortfolioOverviewDataSourceImpl({
    required ApiClient apiClient,
    required PortfolioApiConfig portfolioConfig,
  })  : _apiClient = apiClient,
        _portfolioConfig = portfolioConfig;

  final ApiClient _apiClient;
  final PortfolioApiConfig _portfolioConfig;
  // Summary healing and card overlays read the same rows in quick succession.
  final _recentHoldings =
      <String, ({DateTime loadedAt, List<Map<String, dynamic>> rows})>{};

  String _buildUri(String baseUrl, String resource) {
    final cleanBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final cleanResource = resource.startsWith('/') ? resource : '/$resource';
    return '$cleanBase$cleanResource';
  }

  @override
  Future<PortfolioSummaryResponseDto?> getPortfolioSummary(
      String portfolioId) async {
    AppLogger.methodEntry(
      'getPortfolioSummary',
      tag: 'PortfolioOverviewDataSource',
      params: {'portfolioId': portfolioId},
    );

    try {
      final summaryResource = _portfolioConfig.summaryResource;
      final fullUri =
          '${_buildUri(_portfolioConfig.baseUrl, summaryResource)}?portfolioId=$portfolioId';

      var response = await _apiClient.get<PortfolioSummaryResponseDto?>(
        fullUri,
        // Summary + nested work can exceed 5s on dig; short timeout left P&L null.
        timeout: const Duration(seconds: 15),
        parser: (data) {
          if (data == null) return null;
          if (data is! Map) return null;
          final json = normalizePortfolioSummaryJson(
            Map<String, dynamic>.from(data),
          );
          return PortfolioSummaryResponseDto.fromJson(json);
        },
      );

      // Mail/demat books often have value but P&L stuck at 0 (no cost basis).
      // Heal value and/or P&L from Portfolio holdings (1D + overall when present).
      final needsValueHeal = response == null ||
          response.totalValue == null ||
          response.totalValue! <= 0;
      final needsPnlHeal = response == null ||
          (!_hasNonZero(response.totalGainLoss) &&
              !_hasNonZero(response.todayChange));
      if (needsValueHeal || needsPnlHeal) {
        final healed = await _summaryFromHoldings(portfolioId);
        if (healed != null) {
          response = PortfolioSummaryResponseDto(
            totalValue: needsValueHeal
                ? healed.totalValue
                : response?.totalValue ?? healed.totalValue,
            totalGainLoss: needsPnlHeal
                ? healed.totalGainLoss
                : response?.totalGainLoss ?? healed.totalGainLoss,
            totalGainLossPercentage: needsPnlHeal
                ? healed.totalGainLossPercentage
                : response?.totalGainLossPercentage ??
                    healed.totalGainLossPercentage,
            todayChange: needsPnlHeal
                ? healed.todayChange
                : response?.todayChange ?? healed.todayChange,
            todayChangePercentage: needsPnlHeal
                ? healed.todayChangePercentage
                : response?.todayChangePercentage ??
                    healed.todayChangePercentage,
            investedValue: response?.investedValue ?? healed.investedValue,
            totalAssets: response?.totalAssets ?? healed.totalAssets,
            gainersCount: response?.gainersCount ?? healed.gainersCount,
          );
        }
      }

      // Promote 1D → Live P&L when overall unrealized is still flat.
      if (response != null &&
          !_hasNonZero(response.totalGainLoss) &&
          _hasNonZero(response.todayChange)) {
        response = response.copyWith(
          totalGainLoss: response.todayChange,
          totalGainLossPercentage: response.todayChangePercentage,
        );
      }

      AppLogger.info(
        'Portfolio summary fetched: totalValue=${response?.totalValue}, '
        'totalGainLoss=${response?.totalGainLoss}',
        tag: 'PortfolioOverviewDataSource',
      );
      AppLogger.methodExit(
        'getPortfolioSummary',
        tag: 'PortfolioOverviewDataSource',
        result: response != null ? 'success' : 'null_response',
      );

      return response;
    } catch (e) {
      AppLogger.error(
        'Failed to fetch portfolio summary for portfolioId=$portfolioId '
        '— trade card will show realized data only',
        tag: 'PortfolioOverviewDataSource',
        error: e,
        stackTrace: StackTrace.current,
      );
      return null;
    }
  }

  @override
  Future<Map<String, PortfolioHoldingDayOverlay>> getHoldingDayOverlays(
    String portfolioId,
  ) async {
    if (portfolioId.isEmpty) return const {};
    try {
      final rows = await _fetchEquityHoldings(portfolioId);
      final out = <String, PortfolioHoldingDayOverlay>{};
      for (final row in rows) {
        final symbol = (row['symbol'] as String?)?.trim();
        if (symbol == null || symbol.isEmpty) continue;
        final key = symbol.toUpperCase();
        out[key] = PortfolioHoldingDayOverlay(
          todayChange: _asDouble(row['todayGainLoss'] ?? row['todayChange']),
          todayChangePercentage: _asDouble(
            row['todayGainLossPercentage'] ??
                row['todayChangePercentage'] ??
                row['percentageChange'],
          ),
          currentValue: _asDouble(row['currentValue']),
          currentPrice: _asDouble(row['currentPrice']),
        );
      }
      return out;
    } catch (e) {
      AppLogger.error(
        'Portfolio holdings day overlay failed for $portfolioId: $e',
        tag: 'PortfolioOverviewDataSource',
        error: e,
      );
      return const {};
    }
  }

  Future<PortfolioSummaryResponseDto?> _summaryFromHoldings(
    String portfolioId,
  ) async {
    final rows = await _fetchEquityHoldings(portfolioId);
    if (rows.isEmpty) return null;

    var totalValue = 0.0;
    var todayChange = 0.0;
    var overallPnl = 0.0;
    var gainers = 0;
    var hasToday = false;
    var hasOverall = false;
    for (final row in rows) {
      final value = _asDouble(row['currentValue']) ?? 0;
      totalValue += value;

      var day = _asDouble(row['todayGainLoss'] ?? row['todayChange']);
      // Some rows only send 1D % — derive absolute when value is known.
      if (day == null && value > 0) {
        final pct = _asDouble(
          row['todayGainLossPercentage'] ??
              row['todayChangePercentage'] ??
              row['percentageChange'],
        );
        if (pct != null) {
          day = value * pct / 100.0;
        }
      }
      if (day != null) {
        hasToday = true;
        todayChange += day;
        if (day > 0) gainers++;
      }

      // Overall when Portfolio computed gainLoss (cost or import mark).
      // Do not require hasGainLoss — that flag is not always serialized.
      final overall = _asDouble(row['gainLoss'] ?? row['totalGainLoss']);
      if (overall != null) {
        hasOverall = true;
        overallPnl += overall;
      }
    }
    if (totalValue <= 0) return null;

    // Card "Live P&L": non-zero overall wins; else 1D (flat overall must not
    // mask a real session move on cost-incomplete demat books).
    final livePnl = (hasOverall && overallPnl != 0)
        ? overallPnl
        : (hasToday ? todayChange : (hasOverall ? overallPnl : null));
    final livePct =
        livePnl != null && totalValue > 0 ? (livePnl / totalValue) * 100 : null;
    final todayPct =
        hasToday && totalValue > 0 ? (todayChange / totalValue) * 100 : null;

    return PortfolioSummaryResponseDto(
      totalValue: totalValue,
      totalGainLoss: livePnl,
      totalGainLossPercentage: livePct,
      todayChange: hasToday ? todayChange : null,
      todayChangePercentage: todayPct,
      totalAssets: rows.length,
      gainersCount: gainers,
    );
  }

  static bool _hasNonZero(double? value) => value != null && value != 0;

  Future<List<Map<String, dynamic>>> _fetchEquityHoldings(
    String portfolioId,
  ) async {
    final cached = _recentHoldings[portfolioId];
    if (cached != null &&
        DateTime.now().difference(cached.loadedAt) <
            const Duration(seconds: 3)) {
      return cached.rows;
    }
    final holdingsResource = _portfolioConfig.holdingsResource;
    final fullUri =
        '${_buildUri(_portfolioConfig.baseUrl, holdingsResource)}?portfolioId=$portfolioId';
    final parsed = await _apiClient.get<List<Map<String, dynamic>>>(
      fullUri,
      timeout: const Duration(seconds: 12),
      parser: (data) {
        if (data == null) return <Map<String, dynamic>>[];
        final json = data as Map<String, dynamic>;
        final list = json['equityHoldings'] as List? ??
            json['holdings'] as List? ??
            const [];
        return list
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      },
    );
    final now = DateTime.now();
    _recentHoldings.removeWhere(
      (_, entry) =>
          now.difference(entry.loadedAt) >= const Duration(seconds: 3),
    );
    if (_recentHoldings.length >= 50) {
      _recentHoldings.remove(_recentHoldings.keys.first);
    }
    _recentHoldings[portfolioId] = (loadedAt: now, rows: parsed);
    return parsed;
  }

  static double? _asDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }
}

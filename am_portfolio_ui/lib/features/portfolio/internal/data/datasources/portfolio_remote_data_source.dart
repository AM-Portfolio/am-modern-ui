import 'package:am_design_system/am_design_system.dart';
import 'package:am_library/am_library.dart';
import 'package:am_common/core/config/config_service.dart';
import 'package:am_common/core/config/app_config.dart';
import 'package:am_common/am_common.dart';
import 'package:am_portfolio_ui/core/constants/portfolio_endpoints.dart';
import '../dtos/accounts_hub_dto.dart';
import '../dtos/cas_dto.dart';
import '../dtos/nps_dto.dart';
import '../dtos/portfolio_analytics_request_dto.dart';
import '../dtos/portfolio_analytics_response_dto.dart';
import '../dtos/portfolio_holdings_dto.dart';
import '../dtos/portfolio_intraday_dto.dart';
import '../dtos/portfolio_list_dto.dart';
import '../dtos/portfolio_snapshot_dto.dart';
import '../dtos/portfolio_summary_dto.dart';
import '../dtos/portfolio_create_request_dto.dart';
import '../dtos/portfolio_update_request_dto.dart';
import '../mappers/portfolio_analytics_mapper.dart';
import '../mappers/portfolio_mapper.dart';
import '../../domain/entities/heatmap_lookthrough.dart';
import '../../domain/entities/portfolio_intelligence.dart';
import 'portfolio_mock_data_helper.dart';

/// Abstract data source for portfolio data
abstract class PortfolioRemoteDataSource {
  /// Get portfolio holdings from remote API (legacy - uses default portfolio)
  Future<PortfolioHoldingsDto> getPortfolioHoldings();

  /// Get portfolio holdings from remote API for specific portfolio
  Future<PortfolioHoldingsDto> getPortfolioHoldingsById(
    String portfolioId,
  );

  /// Get portfolio summary from remote API (legacy - uses default portfolio)
  Future<PortfolioSummaryDto> getPortfolioSummary([String? interval]);

  /// Get portfolio summary from remote API for specific portfolio
  Future<PortfolioSummaryDto> getPortfolioSummaryById(
    String portfolioId, [
    String? interval,
  ]);

  /// Get portfolio analytics from remote API
  Future<PortfolioAnalyticsResponseDto> getPortfolioAnalytics(
    String portfolioId,
    PortfolioAnalyticsRequestDto request,
  );

  /// Portfolio Intelligence (Health + Risk + X-Ray).
  /// Optional [nav] skips a second overview call on the server for X-Ray align.
  Future<PortfolioIntelligence> getPortfolioIntelligence(
    String portfolioId, {
    double? nav,
  });

  /// Heatmap fund/ETF lookthrough (fund → sector → stock).
  Future<HeatmapLookthrough> getHeatmapLookthrough(
    String portfolioId, {
    required String schemeIsin,
    double? schemeValue,
  });

  /// Stress scenario estimates
  Future<StressResult> getPortfolioStress(
    String portfolioId, {
    String? preset,
    List<String>? presets,
    Map<String, dynamic>? custom,
  });

  /// Context-aware typeahead (backend).
  Future<List<IntelligenceSuggestItem>> getIntelligenceSuggest(
    String portfolioId, {
    required String context,
    String query = '',
    String? wire,
    int limit = 8,
  });

  /// What-If simulation (stateless)
  Future<WhatIfResult> getPortfolioWhatIf(
    String portfolioId,
    Map<String, dynamic> body,
  );

  /// Replace bonds / commodities / cash holdings on a portfolio.
  ///
  /// [assetClass] wire values: `bonds` | `commodities` | `cash`.
  Future<void> replaceAssetClassList(
    String portfolioId,
    String assetClass,
    List<Map<String, dynamic>> items, {
    String? className,
  });

  /// Get portfolios list from remote API
  Future<PortfolioListDto> getPortfoliosList();

  /// Create a new portfolio
  Future<PortfolioItemDto> createPortfolio(PortfolioCreateRequestDto request);

  /// Update an existing portfolio
  Future<PortfolioItemDto> updatePortfolio(
    String portfolioId,
    PortfolioUpdateRequestDto request,
  );

  /// Delete a portfolio
  Future<void> deletePortfolio(String portfolioId, {bool deleteTrades = false});

  /// Get historical snapshot data for chart rendering
  /// [portfolioId] null or 'all' -> calls /v1/portfolios/history
  /// [portfolioId] set -> calls /v1/portfolios/{id}/history
  Future<List<PortfolioSnapshotDto>> getPortfolioHistory(
    String? portfolioId,
    String timeFrame,
  );

  /// Get intraday data for 1D chart
  Future<List<PortfolioIntradayDto>> getPortfolioIntraday(
    String? portfolioId,
  );

  /// Latest CDSL CAS import meta (null when none).
  Future<CasDocumentMetaDto?> getLatestCas();

  /// Dashboard accounts hub (identity + demat + NPS + portfolio amounts).
  Future<AccountsHubDto> getAccountsHub();

  /// Demat + MF account directory from latest CAS.
  Future<List<DematAccountDto>> getCasAccounts();

  /// MF folio groups for a portfolio (CAS Mutual Funds / CDSL CAS).
  Future<List<CasMfFolioDto>> getCasFolios(String portfolioId);

  /// Latest NPS import meta (null when none).
  Future<NpsDocumentMetaDto?> getLatestNps();

  /// NPS scheme lines for a portfolio (statement + live NAV).
  Future<List<NpsSchemeLineDto>> getNpsSchemes(String portfolioId);
}

/// Concrete implementation of portfolio remote data source
///
/// Handles API calls for portfolio operations following clean architecture principles
class PortfolioRemoteDataSourceImpl implements PortfolioRemoteDataSource {
  const PortfolioRemoteDataSourceImpl({
    required ApiClient apiClient,
    bool useMockData = false,
  }) : _apiClient = apiClient,
       _useMockData = useMockData;

  final ApiClient _apiClient;
  final bool _useMockData;


  // Use localized endpoints
  String get _baseUrl => PortfolioEndpoints.baseUrl;
  String get _tradeBaseUrl => ConfigService.config.api.trade.baseUrl;

  /// Helper to safely build URI avoiding double slashes
  ({String id, String? persona}) _allScope(String portfolioId) {
    if (portfolioId.startsWith('all|')) {
      final persona = portfolioId.substring(4).trim();
      return (id: 'all', persona: persona.isEmpty ? null : persona);
    }
    return (id: portfolioId, persona: null);
  }

  String _withPersona(String uri, String? persona) {
    if (persona == null || persona.isEmpty) return uri;
    final sep = uri.contains('?') ? '&' : '?';
    return '$uri${sep}persona=${Uri.encodeQueryComponent(persona)}';
  }

  String _buildUri(String baseUrl, String resource) {
    // Ensure baseUrl is clean
    final cleanBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;

    // Ensure resource starts with /
    var cleanResource = resource.startsWith('/') ? resource : '/$resource';

    return '$cleanBase$cleanResource';
  }

  @override
  Future<PortfolioHoldingsDto> getPortfolioHoldings() async {
    CommonLogger.methodEntry(
      'getPortfolioHoldings',
      tag: 'PortfolioRemoteDataSource',
    );

    try {
      CommonLogger.debug(
        'API request prepared for portfolio holdings',
        tag: 'PortfolioRemoteDataSource',
      );

      // Construct full URI from portfolio config without userId query parameter
      final baseUri = _buildUri(_baseUrl, PortfolioEndpoints.holdings);
      final fullUri = baseUri;

      // Use ApiClient for consistent error handling and logging
      final holdingsResponse = await _apiClient.get<PortfolioHoldingsDto>(
        fullUri,
        parser: (data) => PortfolioMapper.portfolioHoldingsFromJson(
          data! as Map<String, dynamic>,
        ),
      );

      CommonLogger.info(
        'Portfolio holdings fetched successfully from API',
        tag: 'PortfolioRemoteDataSource',
      );
      CommonLogger.methodExit(
        'getPortfolioHoldings',
        tag: 'PortfolioRemoteDataSource',
        metadata: {'status': 'success'},
      );

      return holdingsResponse;
    } catch (e) {
      CommonLogger.error(
        'Failed to fetch portfolio holdings',
        tag: 'PortfolioRemoteDataSource',
        error: e,
        stackTrace: StackTrace.current,
      );
      CommonLogger.methodExit(
        'getPortfolioHoldings',
        tag: 'PortfolioRemoteDataSource',
        metadata: {'status': 'error'},
      );

      // Fallback to mock data when API is unavailable
      if (!_useMockData) {
        rethrow;
      }
      try {
        CommonLogger.info(
          'Loading mock portfolio holdings',
          tag: 'PortfolioRemoteDataSource',
        );
        return await PortfolioMockDataHelper.getMockPortfolioHoldings();
      } catch (mockError) {
        CommonLogger.error(
          'Failed to load mock data',
          tag: 'PortfolioRemoteDataSource',
          error: mockError,
        );
        rethrow;
      }
    }
  }

  @override
  Future<PortfolioHoldingsDto> getPortfolioHoldingsById(
    String portfolioId,
  ) async {
    CommonLogger.methodEntry(
      'getPortfolioHoldingsById',
      tag: 'PortfolioRemoteDataSource',
      metadata: {
        'portfolioId': portfolioId,
      },
    );

    try {
      CommonLogger.debug(
        'API request prepared for portfolio holdings with portfolioId query param',
        tag: 'PortfolioRemoteDataSource',
      );

      // Construct full URI from portfolio config with portfolioId query parameter
      final baseUri = _buildUri(_baseUrl, PortfolioEndpoints.holdings);
      final scope = _allScope(portfolioId);
      final fullUri = _withPersona(
        scope.id == 'all' ? baseUri : '$baseUri?portfolioId=${scope.id}',
        scope.persona,
      );

      // Use ApiClient for consistent error handling and logging
      final holdingsResponse = await _apiClient.get<PortfolioHoldingsDto>(
        fullUri,
        parser: (data) => PortfolioMapper.portfolioHoldingsFromJson(
          data! as Map<String, dynamic>,
        ),
      );

      CommonLogger.info(
        'Portfolio holdings fetched successfully from API',
        tag: 'PortfolioRemoteDataSource',
      );
      CommonLogger.methodExit(
        'getPortfolioHoldingsById',
        tag: 'PortfolioRemoteDataSource',
        metadata: {'status': 'success'},
      );

      return holdingsResponse;
    } catch (e) {
      CommonLogger.error(
        'Failed to fetch portfolio holdings by ID from API. Attempting mock fallback.',
        tag: 'PortfolioRemoteDataSource',
        error: e,
        stackTrace: StackTrace.current,
      );

      if (e is TypeError) {
        CommonLogger.error(
          'Parsing error in portfolio response. Check if DTO fields match API JSON.',
          tag: 'PortfolioRemoteDataSource',
          error: e,
        );
        // Log the raw data keys to help identify the missing or wrong type field
        try {
          final baseUri = _buildUri(_baseUrl, PortfolioEndpoints.holdings);
          final fullUri = '$baseUri?&portfolioId=$portfolioId';
          CommonLogger.debug(
            'Failed JSON structure keys: ${e.toString()}',
            tag: 'PortfolioRemoteDataSource',
          );
        } catch (_) {}
      }
      CommonLogger.methodExit(
        'getPortfolioHoldingsById',
        tag: 'PortfolioRemoteDataSource',
        metadata: {'status': 'error'},
      );

      // Fallback to mock data when API is unavailable
      if (!_useMockData) {
        rethrow;
      }
      try {
        CommonLogger.info(
          'Loading mock portfolio holdings',
          tag: 'PortfolioRemoteDataSource',
        );
        return await PortfolioMockDataHelper.getMockPortfolioHoldings();
      } catch (mockError) {
        CommonLogger.error(
          'Failed to load mock data',
          tag: 'PortfolioRemoteDataSource',
          error: mockError,
        );
        rethrow;
      }
    }
  }

  @override
  Future<PortfolioSummaryDto> getPortfolioSummary([String? interval]) async {
    CommonLogger.methodEntry(
      'getPortfolioSummary',
      tag: 'PortfolioRemoteDataSource',
    );

    try {
      CommonLogger.debug(
        'API request prepared for portfolio summary',
        tag: 'PortfolioRemoteDataSource',
      );

      // Construct full URI from portfolio config without userId query parameter
      final baseUri = _buildUri(_baseUrl, PortfolioEndpoints.summary);
      final fullUri = interval != null ? '$baseUri?interval=$interval' : baseUri;

      // Use ApiClient for consistent error handling and logging
      final summaryResponse = await _apiClient.get<PortfolioSummaryDto>(
        fullUri,
        parser: (data) => PortfolioMapper.portfolioSummaryFromJson(
          data! as Map<String, dynamic>,
        ),
      );

      CommonLogger.info(
        'Portfolio summary fetched successfully from API',
        tag: 'PortfolioRemoteDataSource',
      );
      CommonLogger.methodExit(
        'getPortfolioSummary',
        tag: 'PortfolioRemoteDataSource',
        metadata: {'status': 'success'},
      );

      return summaryResponse;
    } catch (e) {
      CommonLogger.error(
        'Failed to fetch portfolio summary',
        tag: 'PortfolioRemoteDataSource',
        error: e,
        stackTrace: StackTrace.current,
      );
      CommonLogger.methodExit(
        'getPortfolioSummary',
        tag: 'PortfolioRemoteDataSource',
        metadata: {'status': 'error'},
      );

      // Fallback to mock data when API is unavailable
      if (!_useMockData) {
        rethrow;
      }
      try {
        CommonLogger.info(
          'Loading mock portfolio summary',
          tag: 'PortfolioRemoteDataSource',
        );
        return await PortfolioMockDataHelper.getMockPortfolioSummary();
      } catch (mockError) {
        CommonLogger.error(
          'Failed to load mock data',
          tag: 'PortfolioRemoteDataSource',
          error: mockError,
        );
        rethrow;
      }
    }
  }

  @override
  Future<PortfolioSummaryDto> getPortfolioSummaryById(
    String portfolioId, [
    String? interval,
  ]) async {
    CommonLogger.methodEntry(
      'getPortfolioSummaryById',
      tag: 'PortfolioRemoteDataSource',
      metadata: {
        'portfolioId': portfolioId,
      },
    );

    try {
      CommonLogger.debug(
        'API request prepared for portfolio summary with portfolioId query param',
        tag: 'PortfolioRemoteDataSource',
      );

      // Construct full URI from portfolio config with portfolioId query parameter
      final baseUri = _buildUri(_baseUrl, PortfolioEndpoints.summary);
      final scope = _allScope(portfolioId);
      var fullUri = scope.id == 'all'
          ? baseUri
          : '$baseUri?portfolioId=${scope.id}';
      fullUri = _withPersona(fullUri, scope.persona);
      if (interval != null) {
        fullUri += (fullUri.contains('?') ? '&' : '?') + 'interval=$interval';
      }

      // Use ApiClient for consistent error handling and logging
      final summaryResponse = await _apiClient.get<PortfolioSummaryDto>(
        fullUri,
        parser: (data) => PortfolioMapper.portfolioSummaryFromJson(
          data! as Map<String, dynamic>,
        ),
      );

      CommonLogger.info(
        'Portfolio summary fetched successfully from API',
        tag: 'PortfolioRemoteDataSource',
      );
      CommonLogger.methodExit(
        'getPortfolioSummaryById',
        tag: 'PortfolioRemoteDataSource',
        metadata: {'status': 'success'},
      );

      return summaryResponse;
    } catch (e) {
      CommonLogger.error(
        'Failed to fetch portfolio summary by ID',
        tag: 'PortfolioRemoteDataSource',
        error: e,
        stackTrace: StackTrace.current,
      );
      CommonLogger.methodExit(
        'getPortfolioSummaryById',
        tag: 'PortfolioRemoteDataSource',
        metadata: {'status': 'error'},
      );

      // Fallback to mock data when API is unavailable
      if (!_useMockData) {
        rethrow;
      }
      try {
        CommonLogger.info(
          'Loading mock portfolio summary',
          tag: 'PortfolioRemoteDataSource',
        );
        return await PortfolioMockDataHelper.getMockPortfolioSummary();
      } catch (mockError) {
        CommonLogger.error(
          'Failed to load mock data',
          tag: 'PortfolioRemoteDataSource',
          error: mockError,
        );
        rethrow;
      }
    }
  }

  @override
  Future<PortfolioAnalyticsResponseDto> getPortfolioAnalytics(
    String portfolioId,
    PortfolioAnalyticsRequestDto request,
  ) async {
    CommonLogger.methodEntry(
      'getPortfolioAnalytics',
      tag: 'PortfolioRemoteDataSource',
      metadata: {'portfolioId': portfolioId},
    );

    try {
      CommonLogger.debug(
        'API request prepared for portfolio analytics',
        tag: 'PortfolioRemoteDataSource',
      );

      // Construct full URI for analytics endpoint
      final scope = _allScope(portfolioId);
      final baseUri = _withPersona(
        _buildUri(
          _baseUrl,
          PortfolioEndpoints.advancedAnalytics(scope.id),
        ),
        scope.persona,
      );

      // Use ApiClient for consistent error handling and logging with POST request
      final analyticsResponse = await _apiClient.post<PortfolioAnalyticsResponseDto>(
        baseUri,
        body: request.toJson(),
        parser: (data) {
          final rawData = data! as Map<String, dynamic>;

          // Log raw API response for debugging
          CommonLogger.debug(
            '🔍 Raw API response keys: ${rawData.keys.toList()}',
            tag: 'PortfolioRemoteDataSource',
          );

          // Check if sectorAllocation exists in raw response
          if (rawData.containsKey('analytics')) {
            final analytics = rawData['analytics'] as Map<String, dynamic>?;
            if (analytics?.containsKey('sectorAllocation') == true) {
              final sectorAllocation =
                  analytics!['sectorAllocation'] as Map<String, dynamic>?;
              CommonLogger.debug(
                '🔍 Raw sectorAllocation keys: ${sectorAllocation?.keys.toList()}',
                tag: 'PortfolioRemoteDataSource',
              );
              if (sectorAllocation?.containsKey('sectorWeights') == true) {
                final sectorWeights = sectorAllocation!['sectorWeights'];
                CommonLogger.debug(
                  '🔍 Raw sectorWeights type: ${sectorWeights.runtimeType}, content: $sectorWeights',
                  tag: 'PortfolioRemoteDataSource',
                );
              } else {
                CommonLogger.debug(
                  '🔍 sectorWeights field is missing from raw sectorAllocation',
                  tag: 'PortfolioRemoteDataSource',
                );
              }
            } else {
              CommonLogger.debug(
                '🔍 sectorAllocation field is missing from raw analytics',
                tag: 'PortfolioRemoteDataSource',
              );
            }
          } else {
            CommonLogger.debug(
              '🔍 analytics field is missing from raw response',
              tag: 'PortfolioRemoteDataSource',
            );
          }

          try {
            return PortfolioAnalyticsMapper.responseFromJson(rawData);
          } catch (e) {
            CommonLogger.error(
              '🔍 PortfolioAnalyticsMapper.responseFromJson failed - Raw data: ${rawData.toString()}',
              tag: 'PortfolioRemoteDataSource',
              error: e,
              stackTrace: StackTrace.current,
            );
            rethrow;
          }
        },
      );

      CommonLogger.info(
        'Portfolio analytics fetched successfully from API for $portfolioId',
        tag: 'PortfolioRemoteDataSource',
      );
      CommonLogger.methodExit(
        'getPortfolioAnalytics',
        tag: 'PortfolioRemoteDataSource',
        metadata: {'status': 'success'},
      );

      return analyticsResponse;
    } catch (e) {
      CommonLogger.error(
        'Failed to fetch portfolio analytics',
        tag: 'PortfolioRemoteDataSource',
        error: e,
        stackTrace: StackTrace.current,
      );
      CommonLogger.methodExit(
        'getPortfolioAnalytics',
        tag: 'PortfolioRemoteDataSource',
        metadata: {'status': 'error'},
      );

      // Fallback to mock data when API is unavailable
      if (!_useMockData) {
        rethrow;
      }
      try {
        CommonLogger.info(
          'Loading mock portfolio analytics',
          tag: 'PortfolioRemoteDataSource',
        );
        return await PortfolioMockDataHelper.getMockPortfolioAnalytics();
      } catch (mockError) {
        CommonLogger.error(
          'Failed to load mock data',
          tag: 'PortfolioRemoteDataSource',
          error: mockError,
        );
        rethrow;
      }
    }
  }

  @override
  Future<HeatmapLookthrough> getHeatmapLookthrough(
    String portfolioId, {
    required String schemeIsin,
    double? schemeValue,
  }) async {
    final scope = _allScope(portfolioId);
    final query = <String, String>{
      'schemeIsin': schemeIsin,
      if (schemeValue != null) 'schemeValue': schemeValue.toString(),
    };
    final baseUri = _buildUri(
      _baseUrl,
      PortfolioEndpoints.heatmapLookthrough(scope.id),
    );
    final withQuery = Uri.parse(baseUri).replace(queryParameters: {
      ...Uri.parse(baseUri).queryParameters,
      ...query,
    }).toString();
    final fullUri = _withPersona(withQuery, scope.persona);
    return _apiClient.get<HeatmapLookthrough>(
      fullUri,
      parser: (data) => HeatmapLookthrough.fromJson(
        Map<String, dynamic>.from(data! as Map),
      ),
    );
  }

  @override
  Future<PortfolioIntelligence> getPortfolioIntelligence(
    String portfolioId, {
    double? nav,
  }) async {
    CommonLogger.methodEntry(
      'getPortfolioIntelligence',
      tag: 'PortfolioRemoteDataSource',
      metadata: {'portfolioId': portfolioId, 'nav': nav},
    );

    try {
      final scope = _allScope(portfolioId);
      final baseUri = _buildUri(
        _baseUrl,
        PortfolioEndpoints.intelligence(scope.id),
      );
      var fullUri = _withPersona(baseUri, scope.persona);
      if (nav != null && nav > 0) {
        final sep = fullUri.contains('?') ? '&' : '?';
        fullUri = '$fullUri${sep}nav=${nav.toStringAsFixed(2)}';
      }
      final result = await _apiClient.post<PortfolioIntelligence>(
        fullUri,
        body: <String, dynamic>{},
        parser: (data) => PortfolioIntelligence.fromJson(
          Map<String, dynamic>.from(data! as Map),
        ),
      );
      CommonLogger.methodExit(
        'getPortfolioIntelligence',
        tag: 'PortfolioRemoteDataSource',
        metadata: {'status': 'success'},
      );
      return result;
    } catch (e) {
      CommonLogger.error(
        'Failed to fetch portfolio intelligence',
        tag: 'PortfolioRemoteDataSource',
        error: e,
        stackTrace: StackTrace.current,
      );
      CommonLogger.methodExit(
        'getPortfolioIntelligence',
        tag: 'PortfolioRemoteDataSource',
        metadata: {'status': 'error'},
      );
      rethrow;
    }
  }

  @override
  Future<StressResult> getPortfolioStress(
    String portfolioId, {
    String? preset,
    List<String>? presets,
    Map<String, dynamic>? custom,
  }) async {
    CommonLogger.methodEntry(
      'getPortfolioStress',
      tag: 'PortfolioRemoteDataSource',
      metadata: {
        'portfolioId': portfolioId,
        'preset': preset,
        'presets': presets?.length,
      },
    );

    try {
      final scope = _allScope(portfolioId);
      final baseUri = _buildUri(
        _baseUrl,
        PortfolioEndpoints.stress(scope.id),
      );
      final fullUri = _withPersona(baseUri, scope.persona);
      final body = <String, dynamic>{};
      if (custom != null) {
        body['custom'] = custom;
      } else if (presets != null && presets.isNotEmpty) {
        body['presets'] = presets;
      } else if (preset != null) {
        body['preset'] = preset;
      }
      final result = await _apiClient.post<StressResult>(
        fullUri,
        body: body,
        parser: (data) =>
            StressResult.fromJson(Map<String, dynamic>.from(data! as Map)),
      );
      CommonLogger.methodExit(
        'getPortfolioStress',
        tag: 'PortfolioRemoteDataSource',
        metadata: {'status': 'success'},
      );
      return result;
    } catch (e) {
      CommonLogger.error(
        'Failed to fetch portfolio stress',
        tag: 'PortfolioRemoteDataSource',
        error: e,
        stackTrace: StackTrace.current,
      );
      CommonLogger.methodExit(
        'getPortfolioStress',
        tag: 'PortfolioRemoteDataSource',
        metadata: {'status': 'error'},
      );
      rethrow;
    }
  }

  @override
  Future<List<IntelligenceSuggestItem>> getIntelligenceSuggest(
    String portfolioId, {
    required String context,
    String query = '',
    String? wire,
    int limit = 8,
  }) async {
    final params = <String, String>{
      'context': context,
      'q': query,
      'limit': '$limit',
    };
    if (wire != null && wire.trim().isNotEmpty) {
      params['wire'] = wire.trim();
    }
    final scope = _allScope(portfolioId);
    final base = _buildUri(
      _baseUrl,
      PortfolioEndpoints.suggest(scope.id),
    );
    final qs = params.entries
        .map((e) =>
            '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');
    final baseUri = _withPersona('$base?$qs', scope.persona);
    final result = await _apiClient.get<Map<String, dynamic>>(
      baseUri,
      parser: (data) => Map<String, dynamic>.from(data! as Map),
    );
    final raw = result['suggestions'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => IntelligenceSuggestItem.fromJson(Map<String, dynamic>.from(e)))
        .where((e) => e.label.trim().isNotEmpty)
        .toList();
  }

  @override
  Future<WhatIfResult> getPortfolioWhatIf(
    String portfolioId,
    Map<String, dynamic> body,
  ) async {
    CommonLogger.methodEntry(
      'getPortfolioWhatIf',
      tag: 'PortfolioRemoteDataSource',
      metadata: {'portfolioId': portfolioId, 'mode': body['mode']},
    );

    try {
      final scope = _allScope(portfolioId);
      final baseUri = _buildUri(
        _baseUrl,
        PortfolioEndpoints.whatIf(scope.id),
      );
      final fullUri = _withPersona(baseUri, scope.persona);
      final result = await _apiClient.post<WhatIfResult>(
        fullUri,
        body: body,
        parser: (data) =>
            WhatIfResult.fromJson(Map<String, dynamic>.from(data! as Map)),
      );
      CommonLogger.methodExit(
        'getPortfolioWhatIf',
        tag: 'PortfolioRemoteDataSource',
        metadata: {'status': 'success'},
      );
      return result;
    } catch (e) {
      CommonLogger.error(
        'Failed to fetch portfolio what-if',
        tag: 'PortfolioRemoteDataSource',
        error: e,
        stackTrace: StackTrace.current,
      );
      CommonLogger.methodExit(
        'getPortfolioWhatIf',
        tag: 'PortfolioRemoteDataSource',
        metadata: {'status': 'error'},
      );
      rethrow;
    }
  }

  @override
  Future<void> replaceAssetClassList(
    String portfolioId,
    String assetClass,
    List<Map<String, dynamic>> items, {
    String? className,
  }) async {
    CommonLogger.methodEntry(
      'replaceAssetClassList',
      tag: 'PortfolioRemoteDataSource',
      metadata: {
        'portfolioId': portfolioId,
        'assetClass': assetClass,
        'itemCount': items.length,
      },
    );

    try {
      final baseUri = _buildUri(
        _baseUrl,
        PortfolioEndpoints.assetClass(portfolioId, assetClass),
      );
      final body = <String, dynamic>{'items': items};
      if (className != null && className.isNotEmpty) {
        body['className'] = className;
      }
      
      await _apiClient.put<void>(
        baseUri,
        body: body,
        parser: (_) {},
      );
      CommonLogger.methodExit(
        'replaceAssetClassList',
        tag: 'PortfolioRemoteDataSource',
        metadata: {'status': 'success'},
      );
    } catch (e) {
      CommonLogger.error(
        'Failed to replace asset-class list',
        tag: 'PortfolioRemoteDataSource',
        error: e,
        stackTrace: StackTrace.current,
      );
      CommonLogger.methodExit(
        'replaceAssetClassList',
        tag: 'PortfolioRemoteDataSource',
        metadata: {'status': 'error'},
      );
      rethrow;
    }
  }

  @override
  Future<PortfolioListDto> getPortfoliosList() async {
    CommonLogger.methodEntry(
      'getPortfoliosList',
      tag: 'PortfolioRemoteDataSource',
    );

    try {
      CommonLogger.debug(
        'API request prepared for portfolios list',
        tag: 'PortfolioRemoteDataSource',
      );

      // Construct full URI from portfolio config without userId query parameter
      final baseUri = _buildUri(_baseUrl, PortfolioEndpoints.list);
      final fullUri = baseUri;

      // Use ApiClient for consistent error handling and logging
      final listResponse = await _apiClient.get<PortfolioListDto>(
        fullUri,
        parser: (data) {
          // Defensive parsing: Handle both List and String responses
          if (data == null) {
            CommonLogger.warning(
              'Portfolio list response is null, returning empty list',
              tag: 'PortfolioRemoteDataSource',
            );
            return PortfolioListDto(portfolios: []);
          }

          // If backend returns a string (error message), log it and return empty list
          if (data is String) {
            CommonLogger.warning(
              'Portfolio list API returned a String instead of List: "$data"',
              tag: 'PortfolioRemoteDataSource',
            );
            // Return empty portfolio list instead of crashing
            return PortfolioListDto(portfolios: []);
          }

          // If it's a Map (unexpected but possible), check if it contains an error message
          if (data is Map<String, dynamic>) {
            if (data.containsKey('error') || data.containsKey('message')) {
              final errorMsg = data['error'] ?? data['message'];
              CommonLogger.warning(
                'Portfolio list API returned error message: "$errorMsg"',
                tag: 'PortfolioRemoteDataSource',
              );
              return PortfolioListDto(portfolios: []);
            }
          }

          // Normal case: data is a List
          if (data is! List) {
            CommonLogger.error(
              'Portfolio list API returned unexpected type: ${data.runtimeType}',
              tag: 'PortfolioRemoteDataSource',
            );
            return PortfolioListDto(portfolios: []);
          }

          return PortfolioMapper.portfolioListFromJson(data as List<dynamic>);
        },
      );

      CommonLogger.info(
        'Portfolios list fetched successfully from API (${listResponse.portfolios.length} portfolios)',
        tag: 'PortfolioRemoteDataSource',
      );
      CommonLogger.methodExit(
        'getPortfoliosList',
        tag: 'PortfolioRemoteDataSource',
        metadata: {'status': 'success'},
      );

      return listResponse;
    } catch (e) {
      // Backend used to return 404 for users with zero portfolios — treat as empty list
      // so the UI shows "No portfolios" / upload CTAs instead of a technical error screen.
      if (e is ApiException && e.statusCode == 404) {
        CommonLogger.info(
          'Portfolios list 404 treated as empty list',
          tag: 'PortfolioRemoteDataSource',
        );
        return PortfolioListDto(portfolios: []);
      }
      CommonLogger.error(
        'Failed to fetch portfolios list',
        tag: 'PortfolioRemoteDataSource',
        error: e,
        stackTrace: StackTrace.current,
      );
      CommonLogger.methodExit(
        'getPortfoliosList',
        tag: 'PortfolioRemoteDataSource',
        metadata: {'status': 'error'},
      );

      // Fallback to mock data when API is unavailable
      if (!_useMockData) {
        rethrow;
      }
      try {
        CommonLogger.info(
          'Loading mock portfolios list',
          tag: 'PortfolioRemoteDataSource',
        );
        return await PortfolioMockDataHelper.getMockPortfolioList();
      } catch (mockError) {
        CommonLogger.error(
          'Failed to load mock data',
          tag: 'PortfolioRemoteDataSource',
          error: mockError,
        );
        rethrow;
      }
    }
  }

  @override
  Future<PortfolioItemDto> createPortfolio(
    PortfolioCreateRequestDto request,
  ) async {
    CommonLogger.methodEntry(
      'createPortfolio',
      tag: 'PortfolioRemoteDataSource',
    );

    try {
      final baseUri = _buildUri(
        _tradeBaseUrl,
        '/v1/portfolios',
      ); // POST to /v1/portfolios

      final response = await _apiClient.post<PortfolioItemDto>(
        baseUri,
        body: request.toJson(),
        parser: (data) =>
            PortfolioItemDto.fromJson(data! as Map<String, dynamic>),
      );

      CommonLogger.info(
        'Portfolio created successfully',
        tag: 'PortfolioRemoteDataSource',
      );

      return response;
    } catch (e) {
      CommonLogger.error(
        'Failed to create portfolio',
        tag: 'PortfolioRemoteDataSource',
        error: e,
      );
      // Fallback to mock data when API is unavailable
      if (!_useMockData) {
        rethrow;
      }
      return PortfolioItemDto(
        portfolioId: 'mock-id',
        portfolioName: request.name,
      );
    }
  }

  @override
  Future<PortfolioItemDto> updatePortfolio(
    String portfolioId,
    PortfolioUpdateRequestDto request,
  ) async {
    CommonLogger.methodEntry(
      'updatePortfolio',
      tag: 'PortfolioRemoteDataSource',
      metadata: {'portfolioId': portfolioId},
    );

    try {
      final baseUri = _buildUri(
        _tradeBaseUrl,
        '/v1/portfolios/$portfolioId',
      ); // PUT to /v1/portfolios/{id}

      final response = await _apiClient.put<PortfolioItemDto>(
        baseUri,
        body: request.toJson(),
        parser: (data) =>
            PortfolioItemDto.fromJson(data! as Map<String, dynamic>),
      );

      CommonLogger.info(
        'Portfolio updated successfully',
        tag: 'PortfolioRemoteDataSource',
      );

      return response;
    } catch (e) {
      CommonLogger.error(
        'Failed to update portfolio',
        tag: 'PortfolioRemoteDataSource',
        error: e,
      );
      if (!_useMockData) {
        rethrow;
      }
      return PortfolioItemDto(
        portfolioId: portfolioId,
        portfolioName: request.name,
      );
    }
  }

  @override
  Future<void> deletePortfolio(
    String portfolioId, {
    bool deleteTrades = false,
  }) async {
    CommonLogger.methodEntry(
      'deletePortfolio',
      tag: 'PortfolioRemoteDataSource',
      metadata: {'portfolioId': portfolioId, 'deleteTrades': deleteTrades},
    );

    final encodedId = Uri.encodeComponent(portfolioId);
    final isBrokerId = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
      caseSensitive: false,
    ).hasMatch(portfolioId);
    // The broker endpoint accepts UUIDs. Older imports can use a Trade ID
    // derived from a label, so send those directly to Trade.
    var deletedOnPortfolio = false;
    if (isBrokerId) {
      try {
        final portfolioUri = _buildUri(_baseUrl, '/v1/portfolios/$encodedId');
        await _apiClient.delete<void>(
          portfolioUri,
          parser: (_) {},
        );
        deletedOnPortfolio = true;
        CommonLogger.info(
          'Portfolio $portfolioId deleted via am-portfolio API',
          tag: 'PortfolioRemoteDataSource',
        );
      } on ApiException catch (e) {
        if (e.statusCode != 404) {
          CommonLogger.error(
            'Failed to delete portfolio via am-portfolio',
            tag: 'PortfolioRemoteDataSource',
            error: e,
          );
          if (!_useMockData) {
            rethrow;
          }
          return;
        }
        CommonLogger.info(
          'Portfolio $portfolioId not in am-portfolio (404); trade delete will run',
          tag: 'PortfolioRemoteDataSource',
        );
      } catch (e) {
        CommonLogger.error(
          'Failed to delete portfolio via am-portfolio',
          tag: 'PortfolioRemoteDataSource',
          error: e,
        );
        if (!_useMockData) {
          rethrow;
        }
        return;
      }
    }

    try {
      final tradeUri = _buildUri(
        _tradeBaseUrl,
        isBrokerId ? '/v1/portfolios/$encodedId' : '/v1/portfolios',
      );
      await _apiClient.delete<void>(
        tradeUri,
        queryParams: {
          if (!isBrokerId) 'portfolioId': portfolioId,
          'deleteTrades': deleteTrades.toString(),
        },
        parser: (_) {},
      );
      CommonLogger.info(
        'Portfolio $portfolioId deleted via trade API'
        '${deletedOnPortfolio ? ' (dual-DB clear)' : ' (trade-only / Paper)'}',
        tag: 'PortfolioRemoteDataSource',
      );
    } on ApiException catch (e) {
      // 404 on trade is fine when the book was portfolio-only.
      if (e.statusCode == 404 && deletedOnPortfolio) {
        CommonLogger.info(
          'Portfolio $portfolioId already absent from trade (OK after portfolio delete)',
          tag: 'PortfolioRemoteDataSource',
        );
        return;
      }
      if (deletedOnPortfolio) {
        // Portfolio Mongo already gone; trade clear may still arrive via Kafka.
        CommonLogger.warning(
          'Trade delete after portfolio delete failed for $portfolioId '
          '(status=${e.statusCode}); Kafka DELETE fan-out may still clear trade',
          tag: 'PortfolioRemoteDataSource',
          error: e,
        );
        return;
      }
      CommonLogger.error(
        'Failed to delete portfolio via trade',
        tag: 'PortfolioRemoteDataSource',
        error: e,
      );
      if (!_useMockData) {
        rethrow;
      }
    } catch (e) {
      if (deletedOnPortfolio) {
        CommonLogger.warning(
          'Trade delete after portfolio delete failed for $portfolioId; '
          'Kafka DELETE fan-out may still clear trade',
          tag: 'PortfolioRemoteDataSource',
          error: e,
        );
        return;
      }
      CommonLogger.error(
        'Failed to delete portfolio via trade',
        tag: 'PortfolioRemoteDataSource',
        error: e,
      );
      if (!_useMockData) {
        rethrow;
      }
    }

    // Trade can treat a downstream Portfolio 404 as an idempotent success.
    // Check the same list that supplies broker cards before reporting success.
    if (isBrokerId && !deletedOnPortfolio && !_useMockData) {
      final uri = _buildUri(_baseUrl, PortfolioEndpoints.list);
      final stillListed = await _apiClient.get<bool>(
        uri,
        parser: (data) {
          if (data is! List) {
            throw StateError('Could not verify portfolio deletion.');
          }
          return data.any((row) {
            if (row is! Map) {
              throw StateError('Could not verify portfolio deletion.');
            }
            return (row['portfolioId'] ?? row['id'])?.toString() ==
                portfolioId;
          });
        },
      );
      if (stillListed) {
        throw StateError('The portfolio is still listed after deletion.');
      }
    }
  }

  @override
  Future<List<PortfolioSnapshotDto>> getPortfolioHistory(
    String? portfolioId,
    String timeFrame,
  ) async {
    CommonLogger.methodEntry('getPortfolioHistory',
        tag: 'PortfolioRemoteDataSource');
    try {
      final String path = (portfolioId == null || portfolioId == 'all')
          ? '/v1/portfolios/history'
          : '/v1/portfolios/$portfolioId/history';
      final String uri = _buildUri(_baseUrl, '$path?timeFrame=$timeFrame');

      final response = await _apiClient.get<List<dynamic>>(
        uri,
        parser: (data) => data! as List<dynamic>,
      );

      final result = response
          .map((e) => PortfolioSnapshotDto.fromJson(e as Map<String, dynamic>))
          .toList();

      CommonLogger.info(
        'Portfolio history fetched successfully',
        tag: 'PortfolioRemoteDataSource',
      );
      return result;
    } catch (e) {
      CommonLogger.error('Failed to fetch portfolio history',
          tag: 'PortfolioRemoteDataSource', error: e);
      rethrow;
    }
  }

  @override
  Future<List<PortfolioIntradayDto>> getPortfolioIntraday(
    String? portfolioId,
  ) async {
    CommonLogger.methodEntry('getPortfolioIntraday',
        tag: 'PortfolioRemoteDataSource');
    try {
      final String path = (portfolioId == null || portfolioId == 'all')
          ? '/v1/portfolios/intraday'
          : '/v1/portfolios/$portfolioId/intraday';
      final String uri = _buildUri(_baseUrl, path);

      final response = await _apiClient.get<List<dynamic>>(
        uri,
        parser: (data) => data! as List<dynamic>,
      );

      final result = response
          .map((e) => PortfolioIntradayDto.fromJson(e as Map<String, dynamic>))
          .toList();

      CommonLogger.info(
        'Portfolio intraday fetched successfully',
        tag: 'PortfolioRemoteDataSource',
      );
      return result;
    } catch (e) {
      CommonLogger.error('Failed to fetch portfolio intraday',
          tag: 'PortfolioRemoteDataSource', error: e);
      rethrow;
    }
  }

  @override
  Future<CasDocumentMetaDto?> getLatestCas() async {
    try {
      final uri = _buildUri(_baseUrl, PortfolioEndpoints.casLatest);
      final data = await _apiClient.get<Map<String, dynamic>>(
        uri,
        parser: (raw) => Map<String, dynamic>.from(raw as Map),
      );
      return CasDocumentMetaDto.fromJson(data);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<AccountsHubDto> getAccountsHub() async {
    final uri = _buildUri(_baseUrl, PortfolioEndpoints.accountsHub);
    final data = await _apiClient.get<Map<String, dynamic>>(
      uri,
      parser: (raw) => Map<String, dynamic>.from(raw as Map),
    );
    return AccountsHubDto.fromJson(data);
  }

  @override
  Future<List<DematAccountDto>> getCasAccounts() async {
    try {
      final uri = _buildUri(_baseUrl, PortfolioEndpoints.casAccounts);
      final data = await _apiClient.get<List<dynamic>>(
        uri,
        parser: (raw) => raw as List<dynamic>,
      );
      return data
          .whereType<Map>()
          .map((e) => DematAccountDto.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<List<CasMfFolioDto>> getCasFolios(String portfolioId) async {
    try {
      final uri = _buildUri(_baseUrl, PortfolioEndpoints.casFolios(portfolioId));
      final data = await _apiClient.get<List<dynamic>>(
        uri,
        parser: (raw) => raw as List<dynamic>,
      );
      return data
          .whereType<Map>()
          .map((e) => CasMfFolioDto.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<NpsDocumentMetaDto?> getLatestNps() async {
    try {
      final uri = _buildUri(_baseUrl, PortfolioEndpoints.npsLatest);
      final data = await _apiClient.get<Map<String, dynamic>>(
        uri,
        parser: (raw) => Map<String, dynamic>.from(raw as Map),
      );
      return NpsDocumentMetaDto.fromJson(data);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<NpsSchemeLineDto>> getNpsSchemes(String portfolioId) async {
    try {
      final uri = _buildUri(_baseUrl, PortfolioEndpoints.npsSchemes(portfolioId));
      final data = await _apiClient.get<List<dynamic>>(
        uri,
        parser: (raw) => raw as List<dynamic>,
      );
      return data
          .whereType<Map>()
          .map((e) => NpsSchemeLineDto.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return const [];
    }
  }
}

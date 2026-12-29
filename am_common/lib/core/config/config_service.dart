import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:am_library/am_library.dart';
import '../feature_flags/feature_flag_config.dart';
import '../telemetry/boot_trace.dart';
import 'app_config.dart';

/// Loads web config: [config.template.json] defaults, then [config.{env}.json],
/// then [config.json] (env selector locally, domain override in Kubernetes),
/// then optional gitignored [config.local.json] (like `.env`).
class ConfigService {
  static AppConfig? _config;
  static const _envFromDefine = String.fromEnvironment('AM_ENV');
  static const _domainFromDefine = String.fromEnvironment('AM_DOMAIN');
  static const _googleClientIdFromDefine = String.fromEnvironment(
    'AM_GOOGLE_CLIENT_ID',
  );
  static const _googleIosClientIdFromDefine = String.fromEnvironment(
    'AM_GOOGLE_IOS_CLIENT_ID',
  );
  static const _growthbookClientKeyFromDefine = String.fromEnvironment(
    'AM_GROWTHBOOK_CLIENT_KEY',
  );

  /// No baked env host. Prefer same-tab host on web until Helm/config loads.
  static String _domain = _bootstrapDomain();
  static String _resolvedEnv = _envFromDefine;

  /// Active env label from AM_ENV / config.json — always `dev`|`preprod`|`prod`.
  static String get resolvedEnv {
    if (_resolvedEnv.isNotEmpty) return _normalizeEnvLabel(_resolvedEnv);
    return _inferEnvFromHost(_resolveApiHost());
  }

  static String _normalizeEnvLabel(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'development':
      case 'local':
        return 'local';
      case 'dev':
        return 'dev';
      case 'preprod':
      case 'staging':
        return 'preprod';
      case 'production':
      case 'prod':
        return 'prod';
      case 'default':
      case '':
        return _inferEnvFromHost(_resolveApiHost());
      default:
        return _inferEnvFromHost(_resolveApiHost());
    }
  }

  /// Infer env from hostname when config.json / AM_ENV omitted.
  static String _inferEnvFromHost(String host) {
    final h = host.toLowerCase();
    if (h.contains('preprod') || h.contains('munish')) return 'preprod';
    if (h.contains('dev') ||
        h == 'localhost' ||
        h == '127.0.0.1' ||
        h.isEmpty) {
      return 'dev';
    }
    return 'prod';
  }

  static Map<String, String> _services = {};
  static String _googleClientId = '';
  static String _googleIosClientId = '';
  static FeatureFlagConfig _growthbook = FeatureFlagConfig.disabled;

  static FeatureFlagConfig get growthbook => _growthbook;
  /// Cluster: browser host (am-dev / am-preprod / am.asrax.in). Localhost → empty.
  /// Native (Android/iOS): [Uri.base] is `file:///` — no host.
  static String _bootstrapDomain() {
    final host = Uri.base.host;
    if (host.isNotEmpty &&
        host != 'localhost' &&
        host != '127.0.0.1' &&
        !host.endsWith('.local')) {
      return host;
    }
    return '';
  }

  /// [Uri.origin] only exists for http/https (throws on `file:///`).
  static String? _httpOrigin() {
    final uri = Uri.base;
    if (uri.scheme != 'http' && uri.scheme != 'https') return null;
    try {
      final origin = uri.origin;
      return origin.isNotEmpty ? origin : null;
    } catch (_) {
      return null;
    }
  }

  /// Mobile/desktop have no browser origin. Domain must come from AM_DOMAIN
  /// (dart-define / .env) — no hardcoded env hosts in the binary.
  static String _nativeFallbackDomain() => _domainFromDefine;

  static String _resolveApiHost() {
    if (_domain.isNotEmpty) return _domain;
    final boot = _bootstrapDomain();
    if (boot.isNotEmpty) return boot;
    if (_domainFromDefine.isNotEmpty) return _domainFromDefine;
    if (!kIsWeb) return _nativeFallbackDomain();
    return '';
  }

  static String get domain {
    final host = _resolveApiHost();
    return host.isNotEmpty ? host : _domain;
  }

  /// Per-service URL override (localhost or full gateway path).
  static String? override(String key) => _services[key];

  static AppConfig get config {
    if (_config == null) {
      return _buildConfig();
    }
    return _config!;
  }

  /// URL path the `config*.json` files are served under (web). Apps sharing a
  /// host with another app pass their own prefix, e.g. `/auth-ui/`.
  static String _assetBase = '/';

  static Future<void> initialize({String assetBase = '/'}) async {
    if (_config != null) return;
    _assetBase = assetBase;

    BootTrace.instance.mark('config_start');
    final merged = await _loadMergedConfig();
    _applyMergedConfig(merged);
    _config = _buildConfig();
    BootTrace.instance.mark('config_done');
  }

  static Future<Map<String, dynamic>> _loadMergedConfig() async {
    // Native apps cannot fetch /config*.json from file:/// — skip that path.
    if (!kIsWeb && _httpOrigin() == null) {
      return <String, dynamic>{
        'domain': _nativeFallbackDomain(),
        'services': <String, dynamic>{},
      };
    }

    // Essential files: a slow network (prod can take 2–10 s for a tiny file)
    // must not silently drop them — that left Google Sign-In with no client ID.
    final parallel = await Future.wait([
      _fetchJson('/config.template.json', essential: true),
      _fetchJson('/config.json', essential: true),
    ]);

    var merged = parallel[0] ??
        <String, dynamic>{
          'domain': _domain,
          'services': <String, dynamic>{},
        };

    final bootstrap = parallel[1];
    // Runtime Helm/bootstrap `env` wins over compile-time AM_ENV so one image
    // can load config.dev.json / config.preprod.json per namespace.
    final bootstrapEnv = bootstrap?['env'] as String?;
    final rawEnv = (bootstrapEnv != null && bootstrapEnv.isNotEmpty)
        ? bootstrapEnv
        : (_envFromDefine.isNotEmpty ? _envFromDefine : null);
    if (rawEnv != null && rawEnv.isNotEmpty) {
      _resolvedEnv = _normalizeEnvLabel(rawEnv);
      final envConfig =
          await _fetchJson('/config.$_resolvedEnv.json', essential: true);
      if (envConfig != null) {
        merged = _deepMerge(merged, envConfig);
      } else {
        AppLogger.warning(
          'config.$_resolvedEnv.json not found — using template only',
          tag: 'ConfigService',
        );
      }
    }
    if (bootstrap != null) {
      merged = _deepMerge(merged, bootstrap);
    }

    // Local web: `config.json` is usually am-dev and has no Helm `env`.
    // If AM_ENV is dart-defined (prod/dev/preprod), re-apply config.{env}.json
    // so localhost can hit that env without overwriting committed config.json.
    final bootstrapHasEnv = bootstrapEnv != null && bootstrapEnv.isNotEmpty;
    final explicitRemoteEnv = !bootstrapHasEnv &&
        _envFromDefine.isNotEmpty &&
        _resolvedEnv.isNotEmpty &&
        _resolvedEnv != 'local';
    if (explicitRemoteEnv) {
      final envConfig =
          await _fetchJson('/config.$_resolvedEnv.json', essential: true);
      if (envConfig != null) {
        merged = _deepMerge(merged, envConfig);
      }
    }

    // Gitignored overlay, like `.env`. 404 is ignored.
    // Keeps machine-specific Google client IDs / local service ports.
    // When AM_ENV is explicitly prod/dev/preprod, do not let the overlay
    // override `domain` — that defeated `run:app:prod` and pointed at preprod.
    final localOverlay = await _fetchJson('/config.local.json');
    if (localOverlay != null) {
      final overlay = Map<String, dynamic>.from(localOverlay);
      if (explicitRemoteEnv) {
        overlay.remove('domain');
      }
      merged = _deepMerge(merged, overlay);
    }

    return merged;
  }

  static void _applyMergedConfig(Map<String, dynamic> json) {
    // Priority: Helm/config.json domain → local AM_DOMAIN (.env) → browser host.
    // Never keep a compile-time host over runtime Helm config.
    final jsonDomain = json['domain'] as String?;
    if (jsonDomain != null && jsonDomain.isNotEmpty) {
      _domain = jsonDomain;
    } else if (_domainFromDefine.isNotEmpty) {
      _domain = _domainFromDefine;
    } else if (_domain.isEmpty) {
      _domain = _bootstrapDomain();
    }
    if (_domain.isEmpty && !kIsWeb) {
      _domain = _nativeFallbackDomain();
    }

    final raw = json['services'] as Map<String, dynamic>? ??
        json['overrides'] as Map<String, dynamic>? ??
        {};
    _services = raw.map(
      (k, v) => MapEntry(k, v?.toString() ?? ''),
    )..removeWhere((_, v) => v.isEmpty);

    // Extract Google Sign-In Web Client ID dynamically (config JSON first,
    // then AM_GOOGLE_CLIENT_ID dart-define). Never bake a product client ID
    // into source — Helm / config.*.json / .env supply it per environment.
    final google = json['google'] as Map<String, dynamic>?;
    if (google != null) {
      _googleClientId = google['webClientId']?.toString() ??
          google['clientId']?.toString() ??
          '';
      _googleIosClientId = google['iosClientId']?.toString() ?? '';
    } else if (json['googleWebClientId'] != null) {
      _googleClientId = json['googleWebClientId'].toString();
      _googleIosClientId = json['googleIosClientId']?.toString() ?? '';
    }
    if (_googleClientId.isEmpty && _googleClientIdFromDefine.isNotEmpty) {
      _googleClientId = _googleClientIdFromDefine;
    }
    if (_googleIosClientId.isEmpty &&
        _googleIosClientIdFromDefine.isNotEmpty) {
      _googleIosClientId = _googleIosClientIdFromDefine;
    }

    final growthbookJson = json['growthbook'];
    _growthbook = FeatureFlagConfig.fromJson(
      growthbookJson is Map<String, dynamic> ? growthbookJson : null,
    );
    if (_growthbook.clientKey.isEmpty &&
        _growthbookClientKeyFromDefine.isNotEmpty) {
      final host = _growthbook.apiHost.isNotEmpty
          ? _growthbook.apiHost
          : 'https://growthbook.asrax.in/gbapi';
      _growthbook = FeatureFlagConfig(
        enabled: true,
        apiHost: host,
        clientKey: _growthbookClientKeyFromDefine,
      );
    }

    final envLabel = resolvedEnv;
    if (_services.isEmpty) {
      AppLogger.info(
        'Config resolved: env=$envLabel, domain=$_domain (gateway paths)',
        tag: 'ConfigService',
      );
    } else {
      AppLogger.info(
        'Config resolved: env=$envLabel, domain=$_domain, ${_services.length} local service URL(s)',
        tag: 'ConfigService',
      );
    }
  }

  /// Timeout for optional files (e.g. gitignored `config.local.json`).
  static const _optionalFetchTimeout = Duration(milliseconds: 1500);

  /// Timeout for essential config files; prod can be slow under load.
  static const _essentialFetchTimeout = Duration(seconds: 12);

  /// Fetches a JSON config file. [essential] files get a long timeout and one
  /// retry when the request times out or fails (a non-200 answer is final).
  static Future<Map<String, dynamic>?> _fetchJson(
    String path, {
    bool essential = false,
  }) async {
    final attempts = essential ? 2 : 1;
    for (var attempt = 1; attempt <= attempts; attempt++) {
      final result = await _fetchJsonOnce(
        path,
        timeout: essential ? _essentialFetchTimeout : _optionalFetchTimeout,
      );
      if (result.completed) return result.json;
    }
    return null;
  }

  /// One attempt. `completed` is false only when the request itself failed
  /// (timeout / network error), which is the case worth retrying.
  static Future<({bool completed, Map<String, dynamic>? json})> _fetchJsonOnce(
    String path, {
    required Duration timeout,
  }) async {
    final fetchSw = Stopwatch()..start();
    try {
      final uri = Uri.base
          .resolve('$_assetBase${path.substring(1)}')
          .replace(
        queryParameters: {
          'cb': DateTime.now().millisecondsSinceEpoch.toString(),
        },
      );
      final res = await http.get(uri).timeout(timeout);
      fetchSw.stop();
      BootTrace.instance.mark(
        'config_fetch_done',
        meta: {
          'path': path,
          'status': res.statusCode,
          'ms': fetchSw.elapsedMilliseconds,
        },
      );
      if (res.statusCode == 200) {
        final body = res.body.trimLeft();
        // Flutter web-server returns index.html (200) for missing paths.
        if (body.startsWith('<')) return (completed: true, json: null);
        return (
          completed: true,
          json: jsonDecode(res.body) as Map<String, dynamic>,
        );
      }
      return (completed: true, json: null);
    } catch (e) {
      fetchSw.stop();
      BootTrace.instance.mark(
        'config_fetch_done',
        meta: {
          'path': path,
          'error': e.toString(),
          'ms': fetchSw.elapsedMilliseconds,
        },
      );
      // Optional file — normal in CI or when template is bundled only
      return (completed: false, json: null);
    }
  }

  static Map<String, dynamic> _deepMerge(
    Map<String, dynamic> base,
    Map<String, dynamic> overlay,
  ) {
    final result = Map<String, dynamic>.from(base);
    for (final entry in overlay.entries) {
      if (entry.key.startsWith('_')) continue;
      final value = entry.value;
      final existing = result[entry.key];
      if (value is Map<String, dynamic> && existing is Map<String, dynamic>) {
        result[entry.key] = _deepMerge(existing, value);
      } else {
        result[entry.key] = value;
      }
    }
    return result;
  }

  static AppConfig _buildConfig() {
    final host = _resolveApiHost();
    final api = host.isNotEmpty ? 'https://$host' : (_httpOrigin() ?? '');
    final wsScheme = api.startsWith('https') ? 'wss' : 'ws';
    final ws = host.isNotEmpty
        ? '$wsScheme://$host'
        : (api.isNotEmpty ? api.replaceFirst(RegExp(r'^http'), 'ws') : '');

    final authUrl =
        _services['auth'] ?? _services['identity'] ?? '$api/identity';
    final usersUrl = _services['users'] ?? '$api/users';
    final portfolioUrl = _services['portfolio'] ?? '$api/portfolio';
    final marketUrl = _services['market'] ?? '$api/market';
    final tradesUrl = _services['trade'] ?? _services['trades'] ?? '$api/trade';
    // OMS has its own ingress routes at the host root (`/v1/wallets` and
    // `/v1/orders`). Do not reuse the Java trade gateway prefix here:
    // `/trade/v1/wallets` is routed to the Java service, which has no OMS
    // wallet controller and responds with a 500 static-resource error.
    // Deployments with a separate OMS host can still provide `services.oms`.
    final omsUrl = _services['oms'] ??
        '$api';
    final analysisUrl = _services['analysis'] ?? '$api/analysis';
    final newsUrl = _services['news'] ?? '$api/news';
    final gmailUrl = _services['gmail'] ?? '$api/gmail';
    final cloudinaryUrl = _services['cloudinary'] ?? '$api/cloudinary';
    final marketWsUrl =
        _services['marketWs'] ?? '$ws/market/ws/market-data-stream';

    return AppConfig(
      google: GoogleConfig(
        webClientId: _googleClientId.isNotEmpty
            ? _googleClientId
            : _googleClientIdFromDefine,
        iosClientId: _googleIosClientId.isNotEmpty
            ? _googleIosClientId
            : _googleIosClientIdFromDefine,
      ),
      environment: Environment.production,
      api: ApiConfig(
        baseUrl: analysisUrl,
        timeout: 30000,
        useMockData: false,
        auth: AuthApiConfig(
          baseUrl: authUrl,
          loginEndpoint: '/v1/tokens',
          logoutEndpoint: '/v1/auth/logout',
          refreshTokenEndpoint: '/v1/auth/refresh',
          googleLoginEndpoint: '/v1/auth/google/token',
        ),
        user: UserApiConfig(
          baseUrl: usersUrl,
          registerEndpoint: '/v1/auth/register',
          forgotPasswordEndpoint: '/v1/auth/request-reset',
          resetPasswordEndpoint: '/v1/auth/confirm-reset',
        ),
        portfolio: PortfolioApiConfig(
          baseUrl: portfolioUrl,
          holdingsResource: '/v1/portfolios/holdings',
          summaryResource: '/v1/portfolios/summary',
          transactionsResource: '/v1/portfolios/transactions',
        ),
        trade: TradeApiConfig(
          baseUrl: tradesUrl,
          portfolioListResource: '/v1/portfolio-summary/by-owner',
          portfolioSummaryResource: '/v1/portfolio-summary',
          holdingsResource: '/v2/trades/details/portfolio',
          tradeDetailsResource: '/v1/trades/details',
          calendarMonthResource: '/v1/trades/calendar/month',
          calendarDayResource: '/v1/trades/calendar/day',
          calendarQuarterResource: '/v1/trades/calendar/quarter',
          calendarFinancialYearResource: '/v1/trades/calendar/financial-year',
          searchResource: '/v1/trades/search',
        ),
        marketData: MarketDataConfig(
          baseUrl: marketUrl,
          wsUrl: marketWsUrl,
          connectEndpoint: '/v1/market-data/stream/connect',
        ),
        oms: OmsApiConfig(baseUrl: omsUrl),
        analysis: AnalysisApiConfig(baseUrl: analysisUrl),
        news: NewsApiConfig(baseUrl: newsUrl, connectTimeoutMs: 20000),
        cloudinary: CloudinaryApiConfig(baseUrl: cloudinaryUrl),
        gmail: GmailApiConfig(
          baseUrl: gmailUrl,
          statusEndpoint: '/v1/gmail/status',
          connectEndpoint: '/v1/gmail/connect',
          extractEndpoint: '/v1/gmail/extract',
        ),
      ),
    );
  }
}

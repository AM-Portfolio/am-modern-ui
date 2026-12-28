import 'config_service.dart';

/// Central domain registry.
///
/// Cluster: host from Helm-mounted config.json (via [ConfigService]).
/// Local: `.env` dart-defines and/or config.{env}.json `domain` / `services`.
/// No environment host is hardcoded here (native falls back via [ConfigService]).
class EnvDomains {
  static String get _domain => ConfigService.domain;

  /// [Uri.origin] throws for `file:///` (Android/iOS).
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

  static String get apiBase {
    if (_domain.isNotEmpty) return 'https://$_domain';
    final origin = _httpOrigin();
    if (origin != null && !origin.contains('://localhost')) return origin;
    return origin ?? '';
  }

  static String get wsBase {
    if (_domain.isNotEmpty) return 'wss://$_domain';
    final origin = _httpOrigin();
    if (origin == null) return '';
    if (origin.startsWith('https://')) {
      return 'wss://${Uri.base.host}${Uri.base.hasPort ? ':${Uri.base.port}' : ''}';
    }
    if (origin.startsWith('http://')) {
      return 'ws://${Uri.base.host}${Uri.base.hasPort ? ':${Uri.base.port}' : ''}';
    }
    return '';
  }

  // Service Base URLs (respecting overrides for Local Dev)
  static String get auth =>
      ConfigService.override('auth') ??
      ConfigService.override('identity') ??
      '$apiBase/identity';
  /// The MCP server AI tools connect to, or null where there is none.
  static String? get mcpUrl => ConfigService.override('mcp') ?? mcpUrlFor(_domain);

  /// `am.asrax.in` -> `mcp.asrax.in`, `am-dev.asrax.in` -> `mcp-dev.asrax.in`.
  static String? mcpUrlFor(String domain) =>
      RegExp(r'^am[.-].*asrax\.in$').hasMatch(domain)
          ? 'https://mcp${domain.substring(2)}/mcp'
          : null;

  // am-notification serves /notifications at the host root.
  static String get notification =>
      ConfigService.override('notification') ?? apiBase;
  static String get users =>
      ConfigService.override('users') ?? '$apiBase/users';
  static String get portfolio =>
      ConfigService.override('portfolio') ?? '$apiBase/portfolio';
  static String get market =>
      ConfigService.override('market') ?? '$apiBase/market';
  static String get trades =>
      ConfigService.override('trade') ??
      ConfigService.override('trades') ??
      '$apiBase/trade';
  static String get analysis =>
      ConfigService.override('analysis') ?? '$apiBase/analysis';
  static String get docs =>
      ConfigService.override('docs') ?? '$apiBase/doc/processor';
  static String get gmail =>
      ConfigService.override('gmail') ?? '$apiBase/gmail';
  static String get etf => ConfigService.override('etf') ?? '$apiBase/api/etf';
  static String get subscription =>
      ConfigService.override('subscription') ?? '$apiBase/subscriptions';
  static String get logging =>
      ConfigService.override('logging') ?? '$apiBase/logging';
  static String get ai => ConfigService.override('ai') ?? '$apiBase/ai';
  static String get news => ConfigService.override('news') ?? '$apiBase/news';
  /// Dig/Contabo ingress is `/v1/user-platform` (no strip). Paths are
  /// `v1/user-platform/...` on this base — same pattern as AI sessions.
  static String get userPlatform =>
      ConfigService.override('userPlatform') ?? apiBase;


  /// Mutual-fund BFF. Dig uses Traefik `/router/am/mf` (not `/mutual-fund`).
  ///
  /// Local `run:app:dev` may inject [AM_MF_PROXY_BASE] (CORS-aware proxy on
  /// 127.0.0.1) so Flutter web can call dig with Authorization without browser
  /// preflight failures against api-gateway.
  static String get mutualFund {
    const proxy = String.fromEnvironment('AM_MF_PROXY_BASE');
    if (proxy.isNotEmpty) return proxy;
    return ConfigService.override('mutualFund') ?? '$apiBase/router/am/mf';
  }

  // WebSocket — all real-time UI uses am-gateway STOMP
  static String get wsStream =>
      ConfigService.override('wsStream') ?? '$wsBase/gateway/v1/streams';

  /// Deprecated: use [wsStream].
  @Deprecated(
      'Use wsStream via AmStompClient instead of direct am-market WebSocket')
  static String get marketWs =>
      ConfigService.override('marketWs') ??
      '$wsBase/market/ws/market-data-stream';
}

/// URL paths and tab slug helpers for [GoRouter] navigation.
class AppRoutes {
  AppRoutes._();

  static const login = '/login';
  static const register = '/register';
  static const forgotPassword = '/forgot-password';
  static const resetPassword = '/reset-password';
  static const verifyEmail = '/verify-email';

  static const dashboard = '/app/dashboard';
  static const users = '/app/users';
  static const portfolio = '/app/portfolio';
  static const mutualFunds = '/app/mutual-funds';
  static const trade = '/app/trade';
  static const tradeDiscovery = '/app/trade/portfolios';
  static const paper = '/app/paper';
  static const market = '/app/market';
  static const aiChat = '/app/ai-chat';
  static const lab = '/app/lab';
  static const analysis = '/app/analysis';
  static const docIntel = '/app/doc-intel';
  static const profile = '/app/profile';
  static const preferences = '/app/preferences';
  static const privacyPolicy = '/app/privacy-policy';
  static const termsOfService = '/app/terms-of-service';
  static const subscription = '/app/subscription';
  static const referral = '/app/referral';
  static const support = '/app/support';
  static const supportNew = '/app/support/new';
  static String supportIssue(String id) => '/app/support/$id';
  static const deleteAccount = '/delete-account';
  static const chartCompare = '/app/chart/compare';
  static const chartWorkspace = '/app/chart/workspace';
  static const appLock = '/app-lock';
  static const scanWebLogin = '/app/scan-web-login';
  static const scanWebLoginConfirm = '/app/scan-web-login/confirm';
  static const activeSessions = '/app/active-sessions';

  /// Legal pages must be readable without login (Play Store / App Store reviewers).
  static const publicLegalRoutes = {
    privacyPolicy,
    termsOfService,
  };

  static bool isPublicLegalRoute(String location) =>
      publicLegalRoutes.contains(normalizePath(location));

  /// Guest-browsable Market paths (excludes Paper desk).
  static bool isPublicMarketRoute(String location) {
    final path = normalizePath(location);
    if (path == market) return true;
    if (!path.startsWith('$market/')) return false;
    final rest = path.substring(market.length + 1);
    final slug = rest.split('/').first;
    return slug.isNotEmpty && slug != 'paper' && slug != 'chart';
  }

  /// Any route guests may open without a session.
  static bool isPublicBrowseRoute(String location) =>
      isPublicLegalRoute(location) || isPublicMarketRoute(location);

  /// Guest landing when opening `/`.
  static String get publicMarketLanding => marketPath('all-indices');

  /// Bounce gated Paper/Chart deep links to Market with an auth prompt query.
  static String marketAuthPromptPath({
    required String auth,
    String? symbol,
    String? tf,
  }) {
    final params = <String, String>{
      'auth': auth,
      if (symbol != null && symbol.isNotEmpty) 'symbol': symbol,
      if (tf != null && tf.isNotEmpty) 'tf': tf,
    };
    return Uri(
      path: marketPath('all-indices'),
      queryParameters: params,
    ).toString();
  }

  /// Profile deep-link that pulses the Subscription row in Account.
  static String profileHighlightSubscription() =>
      '$profile?highlight=subscription';

  static const docIntelTabs = [
    'mailbox',
    'upload',
    // Legacy slugs still accepted in URLs
    'doc-processor',
    'email-extractor',
  ];

  static const portfolioTabs = [
    'overview',
    'holdings',
    'analysis',
    'heatmap',
    'baskets',
  ];

  /// Focused portfolio flows (own URL, no Overview/Holdings left rail).
  static const portfolioFocusedSlugs = [
    'add-asset-class',
  ];

  static const tradeTabs = [
    'portfolios',
    'holdings',
    'calendar',
    'trades',
    'journal',
    'analysis',
    'unified',
    'templates',
  ];

  /// Legacy trade hub slugs that still appear in bookmarks / share URLs.
  static const tradeTabAliases = {
    'report': 'analysis',
    'metrics': 'analysis',
    'market-analysis': 'analysis',
  };

  /// Focused trade flows (own URL; not in primary swipe slug list).
  static const tradeFocusedSlugs = [
    'add-trade',
  ];

  static const marketStaticSlugs = {
    'Paper': 'paper',
    'All Indices': 'all-indices',
    'Streamer': 'streamer',
    'Instrument Explorer': 'instrument-explorer',
    'Security Explorer': 'security-explorer',
    'ETF Explorer': 'etf-explorer',
    'Price Test': 'price-test',
    'Heatmap': 'market-analysis',
    'Market Analysis': 'market-analysis',
    'Chart': 'chart',
    'Admin Dashboard': 'admin',
    'Developer Dashboard': 'developer-dashboard',
    'Dashboard': 'dashboard',
    'Heatmap Explorer': 'heatmap-explorer',
    'Equity Insider': 'equity-insider',
    'Futures & Options': 'futures-options',
    'IPO Center': 'ipo-center',
    'Watch List': 'watch-list',
  };

  static bool isPortfolioTab(String slug) => portfolioTabs.contains(slug);

  static bool isPortfolioFocusedSlug(String slug) =>
      portfolioFocusedSlugs.contains(slug);

  /// Normal tab or focused flow under `/app/portfolio/{id}/…`.
  static bool isPortfolioRouteSlug(String slug) =>
      isPortfolioTab(slug) || isPortfolioFocusedSlug(slug);

  static bool isTradeTab(String slug) =>
      tradeTabs.contains(slug) ||
      tradeTabAliases.containsKey(slug) ||
      tradeFocusedSlugs.contains(slug);

  static String normalizeTradeTab(String tab) => tradeTabAliases[tab] ?? tab;

  static String portfolioTab(int index) =>
      portfolioTabs[index.clamp(0, portfolioTabs.length - 1)];

  static int portfolioTabIndex(String tab) {
    final index = portfolioTabs.indexOf(tab);
    return index >= 0 ? index : 0;
  }

  static String tradeTab(int index) =>
      tradeTabs[index.clamp(0, tradeTabs.length - 1)];

  static int tradeTabIndex(String tab) {
    final index = tradeTabs.indexOf(normalizeTradeTab(tab));
    return index >= 0 ? index : 0;
  }

  static String marketSlugForTitle(String title) {
    return marketStaticSlugs[title] ??
        title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
  }

  static String marketTitleForSlug(String slug,
      {List<String> dynamicTitles = const []}) {
    for (final entry in marketStaticSlugs.entries) {
      if (entry.value == slug) return entry.key;
    }
    for (final title in dynamicTitles) {
      if (marketSlugForTitle(title) == slug) return title;
    }
    return 'All Indices';
  }

  static int marketTabIndexForSlug(
    String slug, {
    required List<String> itemTitles,
  }) {
    for (var i = 0; i < itemTitles.length; i++) {
      if (marketSlugForTitle(itemTitles[i]) == slug) return i;
    }
    return 0;
  }

  /// Canonical 3-segment portfolio path.
  static String portfolioPath(String portfolioId, [String tab = 'overview']) =>
      '/app/portfolio/$portfolioId/$tab';

  /// Canonical 3-segment trade path (except discovery).
  static String tradePath(String portfolioId, [String tab = 'portfolios']) =>
      '/app/trade/$portfolioId/$tab';

  static String marketPath([String tab = 'all-indices']) => '/app/market/$tab';

  static String docIntelPath([String tab = 'mailbox']) => '$docIntel/$tab';

  static bool isDocIntelTab(String slug) => docIntelTabs.contains(slug);

  /// Legacy 2-segment tab-only paths (redirected to 3-segment after portfolio load).
  static String portfolioLegacyTabPath(String tab) => '/app/portfolio/$tab';

  static String tradeLegacyTabPath(String tab) => '/app/trade/$tab';

  static const Map<String, String> navTitleToDefaultPath = {
    'Dashboard': dashboard,
    'Portfolio': '/app/portfolio/overview',
    'Mutual Funds': mutualFunds,
    'Trade': tradeDiscovery,
    // Legacy session title — Paper is now a Market tab.
    'Paper': '/app/market/paper',
    'Market': '/app/market/dashboard',
    'AI Chat': aiChat,
    'Lab': lab,
    'Analysis': analysis,
    'Doc Intel': '${AppRoutes.docIntel}/mailbox',
    'Profile': profile,
    'Subscription': subscription,
  };

  static String mutualFundsSchemePath(String isin) =>
      '$mutualFunds/schemes/${Uri.encodeComponent(isin)}';

  static String mutualFundsInvestPath(String isin) =>
      '$mutualFunds/invest/${Uri.encodeComponent(isin)}';

  static String mutualFundsOrderPath(String orderId) =>
      '$mutualFunds/orders/${Uri.encodeComponent(orderId)}';

  static String? pathForNavTitle(String title) => navTitleToDefaultPath[title];

  static String chartComparePath({
    required String context,
    required String tf,
    required List<String> series,
  }) {
    final symbol = series.isNotEmpty ? series.first : 'NIFTY 50';
    return chartWorkspacePath(symbol: symbol, tf: tf);
  }

  static String chartWorkspacePath({
    required String symbol,
    String tf = '1D',
  }) {
    return '${marketPath('chart')}?symbol=${Uri.encodeComponent(symbol)}&tf=${Uri.encodeComponent(tf)}';
  }

  static String activeNavTitleForLocation(String location) {
    if (location.startsWith(portfolio)) return 'Portfolio';
    if (location.startsWith(mutualFunds)) return 'Mutual Funds';
    if (location.startsWith(trade)) return 'Trade';
    // Legacy /app/paper redirects to Market; keep Market highlighted.
    if (location.startsWith(paper)) return 'Market';
    if (location.startsWith(market)) return 'Market';
    if (location.startsWith(chartWorkspace) ||
        location.startsWith(chartCompare) ||
        location.startsWith('/app/chart')) {
      return 'Market';
    }
    if (location.startsWith(aiChat)) return 'AI Chat';
    if (location.startsWith(lab)) return 'Lab';
    if (location.startsWith(analysis)) return 'Analysis';
    // Doc Intel is opened from Dashboard / Portfolio — keep Dashboard highlighted.
    if (location.startsWith(docIntel)) return 'Dashboard';
    if (location.startsWith(profile) ||
        location.startsWith(privacyPolicy) ||
        location.startsWith(termsOfService) ||
        location.startsWith(subscription) ||
        location.startsWith(referral) ||
        location.startsWith(support)) {
      return 'Profile';
    }
    return 'Dashboard';
  }

  static bool isAuthenticatedAppRoute(String location) =>
      location.startsWith('/app') || location.startsWith(deleteAccount);

  /// Public auth pages that must survive cold start / refresh without a session.
  static const publicAuthRoutes = {
    login,
    register,
    forgotPassword,
    resetPassword,
    verifyEmail,
    appLock,
  };

  /// Strip a trailing slash (except root) so `/reset-password/` matches allowlists.
  static String normalizePath(String path) {
    if (path.isEmpty) return '/';
    if (path.length > 1 && path.endsWith('/')) {
      return path.substring(0, path.length - 1);
    }
    return path;
  }

  static bool isPublicAuthRoute(String location) =>
      publicAuthRoutes.contains(normalizePath(location));
}

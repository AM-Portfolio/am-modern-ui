part of 'app_shell.dart';

/// Global nav titles, accents, swipe, and streaming-tab coordination.
mixin ShellNav on State<AppShell> {
  // Satisfied by [ShellBottomNavChrome] on the same State.
  void _showBottomNavWithIdleHide();
  ValueNotifier<bool> get _mobileSearchOpen;

  String get _currentLocation => GoRouterState.of(context).matchedLocation;

  String get _activeNavItem {
    final location = GoRouterState.of(context).matchedLocation;
    return AppRoutes.activeNavTitleForLocation(location);
  }

  List<SidebarItem> _sidebarItemsFor({required bool isAdmin}) => [
    const SidebarItem(title: 'Dashboard', icon: Icons.dashboard_rounded),
    const SidebarItem(
      title: 'Portfolio',
      icon: Icons.account_balance_wallet_rounded,
    ),
    const SidebarItem(title: 'Trade', icon: Icons.swap_horiz_rounded),
    const SidebarItem(title: 'Market', icon: Icons.show_chart_rounded),
    if (_showMutualFunds)
      const SidebarItem(title: 'Mutual Funds', icon: Icons.savings_outlined),
    const SidebarItem(title: 'AI Chat', icon: Icons.auto_awesome_rounded),
    if (isAdmin)
      const SidebarItem(title: 'Analysis', icon: Icons.analytics_outlined),
  ];

  bool get _showMutualFunds {
    if (!kIsWeb || !GetIt.instance.isRegistered<common.FeatureFlagService>()) {
      return false;
    }
    final flags = GetIt.instance<common.FeatureFlagService>();
    return flags.isOn(common.FeatureFlagKeys.mutualFundsEnabled) &&
        flags.isOn(
          common.FeatureFlagKeys.mutualFundsStandaloneNavigationEnabled,
        );
  }

  Color _moduleAccentFor(String title) {
    switch (title.toLowerCase()) {
      case 'dashboard':
        return ModuleColors.dashboard;
      case 'portfolio':
        return ModuleColors.portfolio;
      case 'trade':
        return ModuleColors.trade;
      case 'market':
        return ModuleColors.market;
      case 'mutual funds':
        return ModuleColors.mutualFund;
      case 'ai chat':
        return ModuleColors.aiChat;
      case 'analysis':
      case 'doc intel':
        return ModuleColors.analytics;
      default:
        return ModuleColors.dashboard;
    }
  }

  ModuleType _moduleTypeFor(String title) {
    switch (title.toLowerCase()) {
      case 'dashboard':
        return ModuleType.dashboard;
      case 'portfolio':
        return ModuleType.portfolio;
      case 'trade':
        return ModuleType.trade;
      case 'market':
        return ModuleType.market;
      case 'analysis':
      case 'doc intel':
        return ModuleType.admin;
      case 'ai chat':
        return ModuleType.dashboard;
      default:
        return ModuleType.other;
    }
  }

  void _applyStreamingTabCoordinator(String tabTitle) {
    if (!GetIt.instance.isRegistered<common.AmStompClient>()) return;
    if (tabTitle.isEmpty) return;
    common.StreamingTabCoordinator(GetIt.instance<common.AmStompClient>())
        .onTabSelected(tabTitle);
  }

  /// Clear fullscreen search / dialog routes that can leave an invisible
  /// hit barrier after long Flutter-web sessions.
  void _dismissTransientShellUi() {
    try {
      if (_mobileSearchOpen.value) {
        _mobileSearchOpen.value = false;
      }
    } catch (_) {}
    try {
      final nav = Navigator.of(context, rootNavigator: true);
      nav.popUntil((route) => route is! PopupRoute);
    } catch (_) {}
    GlobalBottomNavVisibility.suppressChromeTapReveal = false;
  }

  void _onGlobalNavigate(String title, String userId) {
    if (title == 'Mutual Funds' && _showMutualFunds) {
      common.navigateToExternal(
        '${common.ConfigService.override('mfUi') ?? 'https://mf-dev.asrax.in'}/app/mutual-funds/',
      );
      return;
    }
    var path = AppRoutes.pathForNavTitle(title);
    if (path == null) return;

    _dismissTransientShellUi();

    // Trade: land on last concrete portfolio when known (not empty discovery).
    if (title == 'Trade') {
      final sticky = _resolveSwipePortfolioId();
      if (sticky != null && sticky != 'all') {
        path = AppRoutes.tradePath(sticky, 'portfolios');
      }
    }

    ProductTelemetry.instance.featureAction(
      'global_nav',
      tag: 'shell',
      metadata: {'title': title},
    );
    _showBottomNavWithIdleHide();
    context.go(path);
    _coordinateStreamingAfterNavigation(title);
    common.SessionPersistenceService.instance.patch(
      userId,
      (s) => s.copyWith(globalNav: title, clearBasket: title != 'Portfolio'),
    );
  }

  void _coordinateStreamingAfterNavigation(String title) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _activeNavItem != title) return;
      try {
        _applyStreamingTabCoordinator(title);
      } catch (error) {
        common.AppLogger.warning('Streaming coordination failed: $error');
      }
    });
  }

  String? _resolveSwipePortfolioId() {
    final fromUrl = ShareUrlBuilder.portfolioIdFromLocation(_currentLocation);
    if (fromUrl != null &&
        fromUrl.isNotEmpty &&
        fromUrl != 'all' &&
        !_isDevMockPortfolioId(fromUrl)) {
      return fromUrl;
    }
    final scopeId = context.selectedPortfolioId;
    if (scopeId != null &&
        scopeId.isNotEmpty &&
        scopeId != 'all' &&
        !_isDevMockPortfolioId(scopeId)) {
      return scopeId;
    }
    final cached =
        common.SessionPersistenceService.instance.cached?.portfolioId;
    if (cached != null &&
        cached.isNotEmpty &&
        cached != 'all' &&
        !_isDevMockPortfolioId(cached)) {
      return cached;
    }
    return null;
  }

  void _goSwipePath(String path, String userId) {
    _showBottomNavWithIdleHide();
    final navTitle = AppRoutes.activeNavTitleForLocation(path);
    context.go(path);
    _coordinateStreamingAfterNavigation(navTitle);
    common.SessionPersistenceService.instance.patch(
      userId,
      (s) =>
          s.copyWith(globalNav: navTitle, clearBasket: navTitle != 'Portfolio'),
    );
  }

  void _onCrossSectionNext(String userId) {
    // Doc Intel is a shortcut destination (not in the swipe sequence).
    if (_currentLocation.startsWith(AppRoutes.docIntel)) return;
    final next = CrossModuleSectionSequence.nextPath(
      _currentLocation,
      portfolioId: _resolveSwipePortfolioId(),
    );
    if (next == null) return;
    _goSwipePath(next, userId);
  }

  void _onCrossSectionPrevious(String userId) {
    if (_currentLocation.startsWith(AppRoutes.docIntel)) return;
    final prev = CrossModuleSectionSequence.previousPath(
      _currentLocation,
      portfolioId: _resolveSwipePortfolioId(),
    );
    if (prev == null) return;
    _goSwipePath(prev, userId);
  }

  StreamSubscription<bool>? _marketGateSubscription;

  Future<void> _startMarketStreamingGate() async {
    if (!GetIt.instance.isRegistered<common.MarketStreamingGate>()) return;
    final gate = GetIt.instance<common.MarketStreamingGate>();
    await gate.start();
    _marketGateSubscription?.cancel();
    _marketGateSubscription = gate.isOpenStream.listen((open) {
      if (!mounted) return;
      if (open) {
        _applyStreamingTabCoordinator(_activeNavItem);
      } else {
        _applyStreamingTabCoordinator(_activeNavItem);
      }
    });
  }

  void _resetMarketStreamingGate() {
    _marketGateSubscription?.cancel();
    _marketGateSubscription = null;
    if (GetIt.instance.isRegistered<common.MarketStreamingGate>()) {
      GetIt.instance<common.MarketStreamingGate>().reset();
    }
  }

  Future<void> _syncFeatureFlagAttributes(String userId) async {
    if (!GetIt.instance.isRegistered<common.FeatureFlagService>()) return;
    await GetIt.instance<common.FeatureFlagService>().updateAttributes({
      'id': userId,
      'platform': common.featureFlagPlatform(),
      'environment': common.ConfigService.resolvedEnv,
    });
  }

  Future<void> _clearFeatureFlagAttributes() async {
    if (!GetIt.instance.isRegistered<common.FeatureFlagService>()) return;
    await GetIt.instance<common.FeatureFlagService>().updateAttributes({
      'platform': common.featureFlagPlatform(),
      'environment': common.ConfigService.resolvedEnv,
    });
  }
}

import 'dart:async';

import 'package:am_market_ui/core/providers/view_mode_provider.dart'
    as view_mode;
import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';
import 'package:am_auth_ui/am_auth_ui.dart';
import 'package:am_market_common/providers/market_provider.dart';
import 'package:go_router/go_router.dart';

import 'package:am_market_ui/features/etf/etf_explorer_page.dart';
import 'package:am_market_ui/features/instrument/instrument_explorer_page.dart';

import 'package:am_market_ui/features/security/security_explorer_page.dart';
import 'package:am_market_dev/am_market_dev.dart';
import 'package:am_market_ui/features/watchlists/presentation/pages/watchlists_page.dart';
import 'package:am_market_ui/features/market/widgets/all_indices_page.dart';
import 'package:provider/provider.dart' hide Consumer;
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Provider;

import 'package:am_market_ui/features/market_analysis/presentation/widgets/market_index_detail_view.dart';
import 'package:am_market_ui/features/ipo/screens/ipo_center_host.dart';

import 'package:am_market_ui/shared/widgets/mode_toggle_widget.dart';
import 'user_dashboard_page.dart';
import 'package:am_market_ui/features/market_analysis/presentation/widgets/heatmap_explorer_view.dart';
import 'package:am_common/am_common.dart';
import 'package:am_market_ui/features/equity_insider/presentation/pages/equity_insider_page.dart';
import 'package:am_market_ui/features/equity_insider/providers/equity_insider_provider.dart';
import 'package:am_market_ui/features/f_o/presentation/pages/fo_page.dart';
import 'package:am_market_ui/shared/widgets/market_stream_surface_scope.dart';

/// Market feature page with Swipe Navigation
class MarketPage extends StatelessWidget {
  const MarketPage({
    required this.userId,
    super.key,
    this.initialTab = 'all-indices',
    this.onTabChanged,
    this.onBack,
    this.paperDesk,
    this.chartDesk,
  });

  final String userId;
  final String initialTab;
  final ValueChanged<String>? onTabChanged;
  final VoidCallback? onBack;

  /// Host-injected paper trading desk (avoids am_market_ui → am_paper_ui cycle).
  final Widget? paperDesk;

  /// Host-injected chart terminal (avoids am_market_ui → am_chart_ui cycle).
  final Widget? chartDesk;

  @override
  Widget build(BuildContext context) {
    CommonLogger.methodEntry('build', tag: 'MarketPage');

    final authState = context.watch<AuthCubit>().state;
    final isAdmin = authState is Authenticated && authState.user.isAdmin;
    final tab = _effectiveMarketTab(initialTab, isAdmin: isAdmin);

    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) {
            CommonLogger.info(
              'Initializing MarketProvider for MarketPage',
              tag: 'MarketPage',
            );
            final provider = MarketProvider();
            // Trigger initial load
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (provider.availableIndices == null) {
                provider.loadIndices();
              }
            });
            return provider;
          },
        ),
        ChangeNotifierProvider(
          create: (_) => view_mode.ViewModeProvider(lockToUserMode: !isAdmin),
        ),
      ],
      child: MarketContent(
        userId: userId,
        initialTab: tab,
        isAdmin: isAdmin,
        onTabChanged: onTabChanged,
        onBack: onBack,
        paperDesk: paperDesk,
        chartDesk: chartDesk,
      ),
    );
  }
}

String _effectiveMarketTab(String tab, {required bool isAdmin}) {
  if (isAdmin) return tab;
  const developerOnly = {
    'streamer',
    'price-test',
    'admin',
    'developer-dashboard',
    'instrument-explorer',
    'security-explorer',
    'etf-explorer',
  };
  if (developerOnly.contains(tab)) return 'dashboard';
  return tab;
}

class MarketContent extends ConsumerStatefulWidget {
  const MarketContent({
    required this.userId,
    super.key,
    this.initialTab = 'all-indices',
    this.isAdmin = false,
    this.onTabChanged,
    this.onBack,
    this.paperDesk,
    this.chartDesk,
  });

  final String userId;
  final String initialTab;
  final bool isAdmin;
  final ValueChanged<String>? onTabChanged;
  final VoidCallback? onBack;
  final Widget? paperDesk;
  final Widget? chartDesk;

  @override
  ConsumerState<MarketContent> createState() => _MarketContentState();
}

class _MarketContentState extends ConsumerState<MarketContent> {
  late SwipeNavigationController _swipeController;
  final ValueNotifier<bool> _dashboardActiveNotifier =
      ValueNotifier<bool>(true);
  final GlobalKey<EquityInsiderPageState> _equityInsiderKey =
      GlobalKey<EquityInsiderPageState>();
  final GlobalKey<FoPageState> _foPageKey = GlobalKey<FoPageState>();
  String? _lastNavigationTitle;

  void _openEquityInsiderForSymbol(String rawSymbol) {
    final symbol = rawSymbol.trim().toUpperCase();
    if (symbol.isEmpty) return;

    final items = _swipeController.items;
    final index = _indexForSlug('equity-insider', items);
    if (items.isEmpty ||
        index >= items.length ||
        _slugForTitle(items[index].title) != 'equity-insider') {
      return;
    }

    // Seed shared state before changing surfaces so a cold Equity Insider
    // page cannot resolve its unrelated default symbol first.
    ref.read(equityInsiderActiveSymbolProvider.notifier).state = symbol;
    final provider = context.read<MarketProvider>();
    provider.selectIndex('Equity Insider');

    if (_swipeController.currentIndex != index) {
      _swipeController.navigateTo(index);
    }

    // Reuse the established Watch List handoff for a page that is not yet
    // mounted, while updating immediately when it is already mounted.
    final pageState = _equityInsiderKey.currentState;
    if (pageState != null) {
      pageState.navigateToSymbol(symbol);
      return;
    }
    Future.delayed(const Duration(milliseconds: 100), () {
      if (mounted) _equityInsiderKey.currentState?.navigateToSymbol(symbol);
    });
  }

  static const _staticTitleToSlug = {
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

  String _slugForTitle(String title) {
    return _staticTitleToSlug[title] ??
        title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
  }

  int _indexForSlug(String slug, List<NavigationItem> items) {
    for (var i = 0; i < items.length; i++) {
      if (_slugForTitle(items[i].title) == slug) return i;
    }
    return 0;
  }

  void _syncTabFromUrl({bool notify = false, bool? isMobile}) {
    final items = _swipeController.items;
    if (items.isEmpty) return;
    var tab = widget.initialTab;
    final mobile = isMobile ?? MediaQuery.sizeOf(context).width < 1100;
    // Web has no All Indices secondary tab — land on Dashboard instead.
    if (!mobile && tab == 'all-indices') {
      tab = 'dashboard';
    }
    final index = _indexForSlug(tab, items);
    if (_swipeController.currentIndex != index) {
      _swipeController.navigateTo(index);
    }
    if (notify) {
      widget.onTabChanged?.call(_slugForTitle(items[index].title));
    }
  }

  void _notifyTabChanged() {
    final items = _swipeController.items;
    if (items.isEmpty) return;
    final title = items[_swipeController.currentIndex].title;
    widget.onTabChanged?.call(_slugForTitle(title));
  }

  String _streamSurfaceForTitle(String title) {
    switch (title) {
      case 'Dashboard':
        return MarketProvider.dashboardSurface;
      case 'All Indices':
        return MarketProvider.allIndicesSurface;
      case 'Equity Insider':
        return MarketProvider.equityInsiderSurface;
      case 'Watch List':
      case 'Watchlist':
        return MarketProvider.watchListSurface;
      case 'Paper':
        return MarketProvider.paperSurface;
      case 'Chart':
        return MarketProvider.chartSurface;
      case 'Futures & Options':
        return MarketProvider.futuresOptionsSurface;
      default:
        return 'market.inactive:${_slugForTitle(title)}';
    }
  }

  Widget _streamScope(Widget child, String surface, MarketProvider provider) {
    return MarketStreamSurfaceScope(
      onSymbolsChanged: (instruments) =>
          unawaited(provider.setSurfaceInstruments(surface, instruments)),
      child: child,
    );
  }

  @override
  void initState() {
    super.initState();
    _initializeSwipeController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncTabFromUrl(notify: false);
      _bindPriceService();
      final provider = context.read<MarketProvider>();
      final title = _swipeController.currentItem.title;
      if (title == 'Futures & Options') {
        _resetFuturesOptionsTabAfterMount();
      }
      unawaited(provider.activateSurface(_streamSurfaceForTitle(title)));
      _maybePromptAuthFromQuery();
    });
  }

  bool _authPromptHandled = false;

  /// Deep-link bounce: /app/market/...?auth=paper|chart opens Login / Cancel once.
  void _maybePromptAuthFromQuery() {
    if (_authPromptHandled || !mounted) return;
    final uri = GoRouterState.of(context).uri;
    final auth = uri.queryParameters['auth'];
    if (auth != 'paper' && auth != 'chart') return;
    _authPromptHandled = true;

    final symbol = uri.queryParameters['symbol'];
    final tf = uri.queryParameters['tf'];
    final redirectPath = auth == 'paper'
        ? '/app/market/paper'
        : () {
            final params = <String, String>{
              if (symbol != null && symbol.isNotEmpty) 'symbol': symbol,
              if (tf != null && tf.isNotEmpty) 'tf': tf,
            };
            return Uri(
              path: '/app/market/chart',
              queryParameters: params.isEmpty ? null : params,
            ).toString();
          }();

    // Strip the one-shot query so Cancel leaves a clean Market URL.
    final clean = Uri(
      path: uri.path.isEmpty ? '/app/market/all-indices' : uri.path,
    ).toString();
    context.go(clean);

    unawaited(
      showLoginRequiredDialog(
        context,
        redirectPath: redirectPath,
        title: auth == 'paper'
            ? 'Sign in to use Paper trading'
            : 'Sign in to open Chart',
        message: auth == 'paper'
            ? 'Paper trading requires an account. Cancel to keep browsing Market.'
            : 'The chart terminal requires an account. Cancel to keep browsing Market.',
      ),
    );
  }

  Future<void> _bindPriceService() async {
    if (!mounted) return;
    try {
      final service = await ref.read(priceServiceProvider.future);
      if (!mounted) return;
      context.read<MarketProvider>().setPriceService(service);
    } catch (e) {
      AppLogger.warning('MarketPage: Failed to bind PriceService', error: e);
    }
  }

  void _initializeSwipeController() {
    // Avoid MediaQuery in initState (InheritedWidget not ready yet).
    // First build() recalculates includeAllIndices from width.
    // Seed from URL slug so remount after context.go lands on the right tab
    // (mobile keeps All Indices so itemsChanged alone never syncs).
    final items = _buildNavigationItems(
      context.read<MarketProvider>(),
      context.read<view_mode.ViewModeProvider>(),
      includeAllIndices: true,
    );
    _swipeController = SwipeNavigationController(
      items: items,
      initialIndex: _indexForSlug(widget.initialTab, items),
    );
    _dashboardActiveNotifier.value =
        _isDashboardItem(_swipeController.currentItem);

    _swipeController.addListener(() {
      if (!mounted) return;
      final currentTitle = _swipeController.currentItem.title;
      _dashboardActiveNotifier.value =
          _isDashboardItem(_swipeController.currentItem);

      final enteredFuturesOptions = currentTitle == 'Futures & Options' &&
          _lastNavigationTitle != currentTitle;
      _lastNavigationTitle = currentTitle;

      if (enteredFuturesOptions) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _foPageKey.currentState?.resetToOptionChain();
        });
      }

      // Guests cannot land on Paper via swipe — bounce back + dialog.
      if (currentTitle == 'Paper') {
        final auth = context.read<AuthCubit>().state;
        if (auth is! Authenticated) {
          final prev = _swipeController.currentIndex > 0
              ? _swipeController.currentIndex - 1
              : 0;
          // Prefer Dashboard / All Indices over staying on Paper.
          final items = _swipeController.items;
          var bounce = 0;
          for (var i = 0; i < items.length; i++) {
            if (items[i].title == 'Dashboard' ||
                items[i].title == 'All Indices') {
              bounce = i;
              break;
            }
          }
          if (bounce == _swipeController.currentIndex) bounce = prev;
          _swipeController.navigateTo(bounce);
          unawaited(
            showLoginRequiredDialog(
              context,
              redirectPath: '/app/market/paper',
              title: 'Sign in to use Paper trading',
              message:
                  'Paper trading requires an account. Cancel to keep browsing Market.',
            ),
          );
          return;
        }
      }

      setState(() {});

      final provider = context.read<MarketProvider>();
      if (provider.selectedIndex != currentTitle) {
        provider.selectIndex(currentTitle);
      }
      unawaited(provider.activateSurface(_streamSurfaceForTitle(currentTitle)));
      _notifyTabChanged();
    });
  }

  // Navigation labels can be decorated by a shell (for example with
  // whitespace or a translated casing). Use the same slug normalization as
  // URL navigation so dashboard tickers do not depend on an exact label.
  bool _isDashboardItem(NavigationItem item) =>
      _slugForTitle(item.title) == 'dashboard';

  @override
  void dispose() {
    _dashboardActiveNotifier.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(MarketContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _syncTabFromUrl(notify: false);
        if (_swipeController.currentItem.title == 'Futures & Options') {
          _resetFuturesOptionsTabAfterMount();
        }
      });
    }
  }

  void _resetFuturesOptionsTabAfterMount() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _foPageKey.currentState?.resetToOptionChain();
      });
    });
  }

  /// Pages are not wrapped for vertical edge nav — section changes are
  /// left/right only via [SwipeablePageView].
  Widget _wrapPage(Widget page) => page;

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<PriceService>>(priceServiceProvider,
        (previous, next) {
      next.whenData((service) {
        if (!context.mounted) return;
        context.read<MarketProvider>().setPriceService(service);
      });
    });

    final isIpoEnabled = ref.watch(ipoPageEnabledProvider);

    return Consumer2<MarketProvider, view_mode.ViewModeProvider>(
      builder: (context, provider, viewModeProvider, _) {
        final isMobile = MediaQuery.sizeOf(context).width < 1100;
        // Update controller items when provider updates (e.g. indices loaded)
        final newItems = _buildNavigationItems(
          provider,
          viewModeProvider,
          includeAllIndices: isMobile,
          isIpoEnabled: isIpoEnabled,
        );
        final itemsChanged = _hasItemsChanged(newItems);
        if (itemsChanged) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _swipeController.updateItems(newItems);
              _syncTabFromUrl(notify: false, isMobile: isMobile);
            }
          });
        }

        final selectedTitle = _swipeController.items.isEmpty
            ? ''
            : _swipeController
                .items[_swipeController.currentIndex.clamp(
                0,
                _swipeController.items.length - 1,
              )]
                .title;
        // Market Analysis / Heatmap: use Global Search from shell only.
        final hideSearchPin = selectedTitle == 'Heatmap' ||
            selectedTitle == 'Market Analysis' ||
            selectedTitle == 'Heatmap Explorer';

        return UnifiedSidebarScaffold(
          module: ModuleType.market,
          onBackToGlobal: widget.onBack,
          showModuleBottomNavigation: false,
          // Portfolio-style: pills at top, no Market Data title / grid AppBar.
          showAppBarOnMobile: false,
          // Keep pills always visible so users can switch sections without
          // relying on hidden scroll chrome.
          autoHideMobileTabsOnScroll: false,
          showMobileMenuButton: false,
          enableMobileSearch: !hideSearchPin,
          sections: _buildSidebarSections(
            provider,
            viewModeProvider,
            includeAllIndices: isMobile,
            isIpoEnabled: isIpoEnabled,
          ),
          body: _swipeController.items.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : SwipeablePageView(
                  key: const PageStorageKey('market_page_info'),
                  scrollDirection: Axis.horizontal,
                  controller: _swipeController,
                  showIndicator: false,
                ),
        );
      },
    );
  }

  bool _hasItemsChanged(List<NavigationItem> newItems) {
    if (_swipeController.items.length != newItems.length) return true;
    // Simple check on titles or structure
    for (var i = 0; i < newItems.length; i++) {
      if (_swipeController.items[i].title != newItems[i].title) return true;
    }
    return false;
  }

  List<SecondarySidebarSection> _buildSidebarSections(
    MarketProvider provider,
    view_mode.ViewModeProvider viewModeProvider, {
    required bool includeAllIndices,
    bool isIpoEnabled = false,
  }) {
    // If User mode, show simplified navigation
    if (viewModeProvider.isUserMode) {
      return _buildUserModeSections(
        provider,
        includeAllIndices: includeAllIndices,
        isIpoEnabled: isIpoEnabled,
      );
    }

    final accentColor = ModuleColors.market;
    final currentIndex = _swipeController.currentIndex;

    var sidebarIdx = 0;
    final mainItems = <SecondarySidebarItem>[
      if (includeAllIndices)
        _createSidebarItem(
          sidebarIdx++,
          'All Indices',
          Icons.dashboard_rounded,
          'Market Overview',
        ),
      _createSidebarItem(
        sidebarIdx++,
        'Streamer',
        Icons.waves_rounded,
        'Real-time data',
      ),
      _createSidebarItem(
        sidebarIdx++,
        'Instrument Explorer',
        Icons.manage_search_rounded,
        'Search instruments',
      ),
      _createSidebarItem(
        sidebarIdx++,
        'Security Explorer',
        Icons.security_rounded,
        'Security details',
      ),
      _createSidebarItem(
        sidebarIdx++,
        'ETF Explorer',
        Icons.dashboard_customize_rounded,
        'ETF insights',
      ),
      _createSidebarItem(
        sidebarIdx++,
        'Price Test',
        Icons.price_check_rounded,
        'Price validation',
      ),
      _createSidebarItem(
        sidebarIdx++,
        'Heatmap',
        Icons.analytics_rounded,
        'Detailed charts',
      ),
      if (widget.chartDesk != null)
        _createSidebarItem(
          sidebarIdx++,
          'Chart',
          Icons.show_chart_rounded,
          'Advanced chart terminal',
        ),
      _createSidebarItem(
        sidebarIdx++,
        'Equity Insider',
        Icons.insights_rounded,
        'Fundamental analysis',
      ),
      _createSidebarItem(
        sidebarIdx++,
        'Futures & Options',
        Icons.candlestick_chart_rounded,
        'F&O contracts & chain',
      ),
      if (isIpoEnabled)
        _createSidebarItem(
          sidebarIdx++,
          'IPO Center',
          Icons.new_releases_rounded,
          'Upcoming & listed IPOs',
        ),
      if (widget.paperDesk != null)
        _createSidebarItem(
          sidebarIdx++,
          'Paper',
          Icons.science_outlined,
          'Paper trading desk',
        ),
    ];

    // Dynamic Indices
    final indexItems = <SecondarySidebarItem>[];
    if (provider.availableIndices != null) {
      var baseIndex = sidebarIdx;
      for (final indexName in provider.availableIndices!.broad.take(5)) {
        final i = baseIndex;
        indexItems.add(
          SecondarySidebarItem(
            title: indexName,
            icon: Icons.trending_up_rounded,
            subtitle: 'Live Index Data',
            isSelected: currentIndex == i,
            accentColor: accentColor,
            onTap: () {
              // Listener calls _notifyTabChanged → onTabChanged(slug).
              _swipeController.navigateTo(i);
              provider.selectIndex(indexName);
            },
          ),
        );
        baseIndex++;
      }
      sidebarIdx = baseIndex;
    }

    final adminIndex = sidebarIdx++;
    final developerIndex = sidebarIdx++;

    final adminItem = SecondarySidebarItem(
      title: 'Admin Dashboard',
      icon: Icons.admin_panel_settings_rounded,
      isSelected: currentIndex == adminIndex,
      accentColor: const Color(0xFFFF6B6B),
      onTap: () {
        _swipeController.navigateTo(adminIndex.toInt());
        provider.selectIndex('Admin Dashboard');
      },
    );

    final developerItem = SecondarySidebarItem(
      title: 'Developer Dashboard',
      icon: Icons.developer_mode_rounded,
      isSelected: currentIndex == developerIndex,
      accentColor: Colors.deepPurple,
      onTap: () {
        _swipeController.navigateTo(developerIndex.toInt());
        provider.selectIndex('Developer Dashboard');
      },
    );

    // Add mode toggle as first section (admin only)
    final sections = <SecondarySidebarSection>[
      if (widget.isAdmin)
        SecondarySidebarSection(
          title: '',
          items: const [],
          customWidget: const ModeToggleWidget(),
        ),
      SecondarySidebarSection(title: 'Data', items: mainItems),
      if (indexItems.isNotEmpty)
        SecondarySidebarSection(title: 'Major Indices', items: indexItems),
      SecondarySidebarSection(
          title: 'System Tools', items: [adminItem, developerItem]),
    ];

    return sections;
  }

  // User Mode - All Indices first on mobile only; web starts at Paper/Dashboard
  List<SecondarySidebarSection> _buildUserModeSections(
    MarketProvider provider, {
    required bool includeAllIndices,
    bool isIpoEnabled = false,
  }) {
    final hasPaper = widget.paperDesk != null;
    final hasChart = widget.chartDesk != null;
    var i = 0;
    final userItems = <SecondarySidebarItem>[
      if (includeAllIndices)
        _createSidebarItem(
          i++,
          'All Indices',
          Icons.grid_view_rounded,
          'Market Overview',
        ),
      _createSidebarItem(i++, 'Dashboard', Icons.home_rounded, 'Overview'),
      if (hasPaper)
        _createSidebarItem(
            i++, 'Paper', Icons.science_outlined, 'Paper trading desk'),
      _createSidebarItem(
          i++, 'Market Analysis', Icons.analytics_rounded, 'Detailed charts'),
      if (hasChart)
        _createSidebarItem(
          i++,
          'Chart',
          Icons.show_chart_rounded,
          'Advanced chart terminal',
        ),
      _createSidebarItem(i++, 'Equity Insider', Icons.insights_rounded,
          'Fundamental analysis'),
      _createSidebarItem(i++, 'Futures & Options',
          Icons.candlestick_chart_rounded, 'F&O contracts & chain'),
      if (isIpoEnabled)
        _createSidebarItem(i++, 'IPO Center', Icons.new_releases_rounded,
            'Upcoming & listed IPOs'),
      _createSidebarItem(
          i++, 'Watch List', Icons.star_border_rounded, 'Custom tracking'),
    ];

    return [
      if (widget.isAdmin)
        SecondarySidebarSection(
          title: '',
          items: const [],
          customWidget: const ModeToggleWidget(),
        ),
      SecondarySidebarSection(title: 'Navigation', items: userItems),
    ];
  }

  static String? _shortTitleFor(String title) {
    switch (title) {
      case 'All Indices':
        return 'Indices';
      case 'Market Analysis':
      case 'Heatmap':
        return 'Analysis';
      case 'Heatmap Explorer':
        return 'Explorer';
      case 'Equity Insider':
        return 'Insider';
      case 'Futures & Options':
        return 'F&O';
      case 'IPO Center':
        return 'IPO';
      case 'Watch List':
        return 'Watchlist';
      case 'Instrument Explorer':
        return 'Instruments';
      case 'Security Explorer':
        return 'Security';
      case 'ETF Explorer':
        return 'ETF';
      default:
        return null;
    }
  }

  SecondarySidebarItem _createSidebarItem(
    int index,
    String title,
    IconData icon,
    String subtitle,
  ) =>
      SecondarySidebarItem(
        title: title,
        shortTitle: _shortTitleFor(title),
        icon: icon,
        subtitle: subtitle,
        isSelected: _swipeController.currentIndex == index,
        accentColor: ModuleColors.market,
        onTap: () {
          if (title == 'Equity Insider') {
            _equityInsiderKey.currentState?.resetToLanding();
          } else if (title == 'Futures & Options' || title == 'F&O') {
            _foPageKey.currentState?.resetToOptionChain();
          }
          _swipeController.navigateTo(index);
          context.read<MarketProvider>().selectIndex(title);
          // URL sync comes from the swipe controller listener (_notifyTabChanged).
        },
      );

  List<NavigationItem> _buildNavigationItems(
    MarketProvider provider,
    view_mode.ViewModeProvider viewModeProvider, {
    required bool includeAllIndices,
    bool isIpoEnabled = false,
  }) {
    // If User mode, show only user pages
    if (viewModeProvider.isUserMode) {
      return _buildUserModeNavigationItems(
        provider,
        includeAllIndices: includeAllIndices,
        isIpoEnabled: isIpoEnabled,
      );
    }

    // Developer mode - show all items
    final accentColor = ModuleColors.market;
    Widget wrap(Widget page) => _wrapPage(page);

    final items = <NavigationItem>[
      if (includeAllIndices)
        NavigationItem(
          title: 'All Indices',
          subtitle: 'Market Overview',
          icon: Icons.dashboard_rounded,
          page: wrap(const AllIndicesPage()),
          accentColor: accentColor,
        ),
      NavigationItem(
        title: 'Streamer',
        subtitle: 'Real-time data',
        icon: Icons.waves_rounded,
        page: wrap(const StreamerPage()),
        accentColor: accentColor,
      ),
      NavigationItem(
        title: 'Instrument Explorer',
        subtitle: 'Search instruments',
        icon: Icons.manage_search_rounded,
        page: wrap(const InstrumentExplorerPage()),
        accentColor: accentColor,
      ),
      NavigationItem(
        title: 'Security Explorer',
        subtitle: 'Security details',
        icon: Icons.security_rounded,
        page: wrap(const SecurityExplorerPage()),
        accentColor: accentColor,
      ),
      NavigationItem(
        title: 'ETF Explorer',
        subtitle: 'ETF insights',
        icon: Icons.dashboard_customize_rounded,
        page: wrap(const EtfExplorerPage()),
        accentColor: accentColor,
      ),
      NavigationItem(
        title: 'Price Test',
        subtitle: 'Price validation',
        icon: Icons.price_check_rounded,
        page: wrap(const PriceTestPage()),
        accentColor: accentColor,
      ),
      NavigationItem(
        title: 'Heatmap',
        subtitle: 'Detailed charts',
        icon: Icons.analytics_rounded,
        page: wrap(HeatmapExplorerView(
          onStockSelected: _openEquityInsiderForSymbol,
        )),
        accentColor: accentColor,
      ),
      if (widget.chartDesk != null)
        NavigationItem(
          title: 'Chart',
          subtitle: 'Advanced chart terminal',
          icon: Icons.show_chart_rounded,
          page: _streamScope(
            widget.chartDesk!,
            MarketProvider.chartSurface,
            provider,
          ),
          accentColor: accentColor,
        ),
      NavigationItem(
        title: 'Equity Insider',
        subtitle: 'Fundamental analysis',
        icon: Icons.insights_rounded,
        page: wrap(EquityInsiderPage(key: _equityInsiderKey)),
        accentColor: accentColor,
      ),
      NavigationItem(
        title: 'Futures & Options',
        subtitle: 'Futures and Options',
        icon: Icons.candlestick_chart_rounded,
        page: _streamScope(
          wrap(FoPage(key: _foPageKey)),
          MarketProvider.futuresOptionsSurface,
          provider,
        ),
        accentColor: accentColor,
      ),
      if (isIpoEnabled)
        NavigationItem(
          title: 'IPO Center',
          subtitle: 'Upcoming & listed IPOs',
          icon: Icons.new_releases_rounded,
          page: wrap(const IpoCenterHost()),
          accentColor: accentColor,
        ),
    ];

    final paperDesk = widget.paperDesk;
    if (paperDesk != null) {
      items.add(
        NavigationItem(
          title: 'Paper',
          subtitle: 'Paper trading desk',
          icon: Icons.science_outlined,
          page: _streamScope(
            paperDesk,
            MarketProvider.paperSurface,
            provider,
          ),
          accentColor: accentColor,
        ),
      );
    }

    // Dynamic Indices
    if (provider.availableIndices != null) {
      for (final indexName in provider.availableIndices!.broad.take(5)) {
        items.add(
          NavigationItem(
            title: indexName,
            subtitle: 'Live Index Data',
            icon: Icons.trending_up_rounded,
            page: wrap(MarketIndexDetailView(
              provider: provider,
              indexSymbol: indexName,
              onStockSelected: _openEquityInsiderForSymbol,
            )),
            accentColor: accentColor,
          ),
        );
      }
    }

    // Admin
    items.add(
      NavigationItem(
        title: 'Admin Dashboard',
        subtitle: 'System Tools',
        icon: Icons.admin_panel_settings_rounded,
        page: wrap(const AdminDashboardPage()),
        accentColor: const Color(0xFFFF6B6B),
      ),
    );

    items.add(
      NavigationItem(
        title: 'Developer Dashboard',
        subtitle: 'Dev Tools & Scheduler',
        icon: Icons.developer_mode_rounded,
        page: wrap(const DeveloperDashboard()),
        accentColor: Colors.deepPurple,
      ),
    );

    return items;
  }

  List<NavigationItem> _buildUserModeNavigationItems(
    MarketProvider provider, {
    required bool includeAllIndices,
    bool isIpoEnabled = false,
  }) {
    final accentColor = ModuleColors.market;
    final paperDesk = widget.paperDesk;
    final chartDesk = widget.chartDesk;
    Widget wrap(Widget page) => _wrapPage(page);

    return [
      if (includeAllIndices)
        NavigationItem(
          title: 'All Indices',
          subtitle: 'Market Overview',
          icon: Icons.grid_view_rounded,
          page: wrap(const AllIndicesPage()),
          accentColor: accentColor,
        ),
      NavigationItem(
        title: 'Dashboard',
        subtitle: 'Overview',
        icon: Icons.home_rounded,
        page: wrap(Builder(
          builder: (context) => AnimatedBuilder(
            animation: _swipeController,
            child: UserDashboardPage(
              activeListenable: _dashboardActiveNotifier,
              onTopMoverSelected: _openEquityInsiderForSymbol,
              onStockSelected: _openEquityInsiderForSymbol,
            ),
            builder: (context, child) {
              final index = _swipeController.currentIndex;
              final items = _swipeController.items;
              return TickerMode(
                enabled: index >= 0 &&
                    index < items.length &&
                    _isDashboardItem(items[index]),
                child: child!,
              );
            },
          ),
        )),
        accentColor: accentColor,
      ),
      if (paperDesk != null)
        NavigationItem(
          title: 'Paper',
          subtitle: 'Paper trading desk',
          icon: Icons.science_outlined,
          // Do not wrap — desk owns its scroll/layout.
          page: _streamScope(
            paperDesk,
            MarketProvider.paperSurface,
            provider,
          ),
          accentColor: accentColor,
        ),
      NavigationItem(
        title: 'Heatmap',
        subtitle: 'Heatmap & Details',
        icon: Icons.analytics_rounded,
        page: wrap(HeatmapExplorerView(
          onStockSelected: _openEquityInsiderForSymbol,
        )),
        accentColor: accentColor,
      ),
      if (chartDesk != null)
        NavigationItem(
          title: 'Chart',
          subtitle: 'Advanced chart terminal',
          icon: Icons.show_chart_rounded,
          page: _streamScope(
            chartDesk,
            MarketProvider.chartSurface,
            provider,
          ),
          accentColor: accentColor,
        ),
      NavigationItem(
        title: 'Equity Insider',
        subtitle: 'Fundamental analysis',
        icon: Icons.insights_rounded,
        page: wrap(EquityInsiderPage(key: _equityInsiderKey)),
        accentColor: accentColor,
      ),
      NavigationItem(
        title: 'Futures & Options',
        subtitle: 'F&O contracts & chain',
        icon: Icons.candlestick_chart_rounded,
        page: _streamScope(
          wrap(FoPage(key: _foPageKey)),
          MarketProvider.futuresOptionsSurface,
          provider,
        ),
        accentColor: accentColor,
      ),
      if (isIpoEnabled)
        NavigationItem(
          title: 'IPO Center',
          subtitle: 'Upcoming & listed IPOs',
          icon: Icons.new_releases_rounded,
          page: wrap(const IpoCenterHost()),
          accentColor: accentColor,
        ),
      NavigationItem(
        title: 'Watch List',
        subtitle: 'Custom tracking',
        icon: Icons.star_border_rounded,
        page: wrap(WatchlistsPage(
          onStockSelected: (symbol) {
            final items = _swipeController.items;
            final index = _indexForSlug('equity-insider', items);
            _swipeController.navigateTo(index);
            // Delay slightly to ensure page is built if it was not in view
            Future.delayed(const Duration(milliseconds: 100), () {
              _equityInsiderKey.currentState?.navigateToSymbol(symbol);
            });
          },
        )),
        accentColor: accentColor,
      ),
    ];
  }
}

import 'package:am_design_system/am_design_system.dart';
import 'package:am_market_ui/features/f_o/presentation/pages/futures_view.dart';
import 'package:am_market_ui/features/f_o/presentation/pages/margin_calculator_view.dart';
import 'package:am_market_ui/features/f_o/presentation/pages/option_chain_view.dart';
import 'package:am_market_ui/features/f_o/presentation/widgets/fo_empty_landing_view.dart';
import 'package:am_market_ui/features/f_o/presentation/widgets/fo_header_card.dart';
import 'package:am_market_ui/features/f_o/presentation/widgets/fo_expiry_picker.dart';
import 'package:am_market_ui/features/f_o/providers/fo_provider.dart';
import 'package:am_market_ui/features/f_o/providers/option_chain_provider.dart';
import 'package:am_market_ui/features/f_o/providers/futures_provider.dart';
import 'package:am_market_ui/features/market/widgets/market_colors.dart';
import 'package:am_common/am_common.dart';
import 'package:am_market_ui/shared/widgets/market_stream_surface_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Which F&O body to show when [FoPage.embed] is true (chart bottom chips).
enum FoEmbedSection { optionChain, futures, margin }

class FoPage extends ConsumerStatefulWidget {
  const FoPage({
    super.key,
    this.initialSymbol,
    this.embed = false,
    this.showFullPageInEmbed = false,
    this.paperOrderSide,
    this.fallbackChange,
    this.fallbackChangePercent,
    this.mobileHeaderFooter,
    this.embedSection = FoEmbedSection.optionChain,
    this.initialTabIndex = 0,
    this.initialFutureContract,
    this.onFnoBuy,
    this.onFnoSell,
    this.onFutureBuy,
    this.onFutureSell,
  });

  /// When set (e.g. chart terminal), selects this F&O underlier on open.
  final String? initialSymbol;

  /// Compact embed for chart bottom panel (no outer Scaffold, no symbol tile).
  final bool embed;

  /// Renders the regular F&O header, section tabs, and selected section inside
  /// a constrained host pane without adding a nested Scaffold.
  final bool showFullPageInEmbed;

  /// In Paper Trading, a watchlist B/S shortcut sets the order side and the
  /// user chooses the exact CE/PE contract from the chain.
  final String? paperOrderSide;
  final double? fallbackChange;
  final double? fallbackChangePercent;

  /// Optional mobile-only widget rendered inside [FoHeaderCard] beneath the
  /// summary metrics row (used by Paper Trading for expandable market depth).
  final Widget? mobileHeaderFooter;

  /// Chart bottom: which of the three main F&O sections to show.
  final FoEmbedSection embedSection;
  final int initialTabIndex;
  final Map<String, dynamic>? initialFutureContract;
  final ValueChanged<FnoOrderSelection>? onFnoBuy;
  final ValueChanged<FnoOrderSelection>? onFnoSell;
  final ValueChanged<Map<String, dynamic>>? onFutureBuy;
  final ValueChanged<Map<String, dynamic>>? onFutureSell;

  @override
  ConsumerState<FoPage> createState() => FoPageState();
}

class FoPageState extends ConsumerState<FoPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final GlobalKey<OptionChainViewState> _optionChainKey =
      GlobalKey<OptionChainViewState>();
  String? _lastPublishedStreamKey;

  static bool _isIndexUnderlying(String symbol) => const {
        'NIFTY',
        'NIFTY 50',
        'BANKNIFTY',
        'NIFTY BANK',
        'FINNIFTY',
        'NIFTY FIN SERVICES',
        'SENSEX',
      }.contains(symbol.toUpperCase());

  static String _spotStreamSymbol(String symbol) => switch (symbol) {
        'NIFTY' => 'NIFTY 50',
        'BANKNIFTY' => 'NIFTY BANK',
        'FINNIFTY' => 'NIFTY FIN SERVICES',
        _ => symbol,
      };

  static Set<String> _optionContractKeys(Map<String, dynamic>? chain) {
    final keys = <String>{};
    final strikes = chain?['strikes'];
    if (strikes is! List) return keys;
    for (final strike in strikes) {
      if (strike is! Map) continue;
      for (final side in const ['call', 'put']) {
        final contract = strike[side];
        if (contract is! Map) continue;
        final rawKey = (contract['instrumentKey'] ?? contract['instrument_key'])
            ?.toString()
            .trim()
            .toUpperCase();
        if (rawKey != null && rawKey.contains('_FO|')) keys.add(rawKey);
      }
    }
    return keys;
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 2),
    );
    final initial = widget.initialSymbol?.trim().toUpperCase();
    if (initial != null && initial.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _activateInitialSymbol(initial);
      });
    }
  }

  void _activateInitialSymbol(String symbol) {
    ref.read(recentlyViewedFoSymbolsProvider.notifier).add(symbol);
    ref.read(foSelectedExpiryProvider.notifier).state = null;
    ref.read(selectedFutureContractProvider.notifier).state =
        widget.initialFutureContract;
    ref.read(futuresShowAllUnderlyingsProvider.notifier).state = false;
    ref.read(futuresExpiryFilterProvider.notifier).state = 'All';
    ref.read(foActiveSymbolProvider.notifier).state = symbol;
    final targetTab = widget.initialTabIndex.clamp(0, 2);
    if (_tabController.index != targetTab) {
      _tabController.index = targetTab;
    }
  }

  /// Called by the parent market navigator whenever it enters F&O. The page is
  /// retained by that navigator, so [DefaultTabController.initialIndex] alone
  /// would otherwise retain the last tab the user visited.
  void resetToOptionChain() {
    if (_tabController.index != 0) {
      _tabController.index = 0;
    }
    _optionChainKey.currentState?.resetToSpotPosition();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant FoPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.initialSymbol?.trim().toUpperCase();
    final prev = oldWidget.initialSymbol?.trim().toUpperCase();
    if (next != null && next.isNotEmpty && next != prev) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || widget.initialSymbol?.trim().toUpperCase() != next) {
          return;
        }
        _activateInitialSymbol(next);
      });
      resetToOptionChain();
    } else if (widget.paperOrderSide != null &&
        widget.paperOrderSide != oldWidget.paperOrderSide) {
      // A watchlist BUY/SELL shortcut may be selected while this embedded page
      // already has the same key. Reassert its paper-selected underlying in
      // case another retained market F&O surface updated the shared provider.
      if (next != null && next.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted ||
              widget.paperOrderSide == null ||
              widget.initialSymbol?.trim().toUpperCase() != next) {
            return;
          }
          ref.read(foActiveSymbolProvider.notifier).state = next;
        });
      }
      resetToOptionChain();
    }
  }

  void _onSymbolSelected(String symbol) {
    ref.read(recentlyViewedFoSymbolsProvider.notifier).add(symbol);
    ref.read(foSelectedExpiryProvider.notifier).state = null;
    ref.read(selectedFutureContractProvider.notifier).state = null;
    ref.read(futuresShowAllUnderlyingsProvider.notifier).state = false;
    ref.read(futuresExpiryFilterProvider.notifier).state = 'All';
    ref.read(foActiveSymbolProvider.notifier).state = symbol;
    resetToOptionChain();
  }

  void _onBackToLanding() {
    ref.read(foActiveSymbolProvider.notifier).state = null;
    ref.read(foSelectedExpiryProvider.notifier).state = null;
    ref.read(selectedFutureContractProvider.notifier).state = null;
    ref.read(futuresShowAllUnderlyingsProvider.notifier).state = false;
    ref.read(futuresExpiryFilterProvider.notifier).state = 'All';
    if (_tabController.index != 0) {
      _tabController.animateTo(0);
    }
    _optionChainKey.currentState?.resetToSpotPosition();
  }

  @override
  Widget build(BuildContext context) {
    final activeSymbol = ref.watch(foActiveSymbolProvider);
    final normalizedSymbol = activeSymbol?.trim().toUpperCase() ?? '';
    final chainData = ref.watch(optionChainProvider).asData?.value;
    final streamInstruments = <MarketStreamInstrument>[
      if (normalizedSymbol.isNotEmpty)
        MarketStreamInstrument(
          symbol: _spotStreamSymbol(normalizedSymbol),
          isIndexSymbol: _isIndexUnderlying(normalizedSymbol),
        ),
      ..._optionContractKeys(chainData).map((key) => MarketStreamInstrument(
            symbol: key,
            isIndexSymbol: false,
            isDerivative: true,
          )),
    ];
    final streamKey = streamInstruments.map((item) => item.symbol).join(',');
    if (streamKey != _lastPublishedStreamKey) {
      _lastPublishedStreamKey = streamKey;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        MarketStreamSurfaceScope.publish(context, streamInstruments);
      });
    }
    final colors = context.colors;
    final marketCyan = ModuleColors.market;
    final scaffoldBg = colors.scaffoldBackground;

    final body = activeSymbol == null
        ? FoEmptyLandingView(onSelected: _onSymbolSelected)
        : widget.embed
            ? widget.showFullPageInEmbed
                ? LayoutBuilder(
                    builder: (context, constraints) => _buildTabDetailView(
                      activeSymbol,
                      colors,
                      availableWidth: constraints.maxWidth,
                      embedded: true,
                    ),
                  )
                : _buildEmbedDetailView()
            : _buildTabDetailView(activeSymbol, colors);

    if (widget.embed) {
      // The full-page Paper embed sits inside the Market PageView. It must
      // paint an opaque surface so neighbouring retained pages (including the
      // standalone F&O page) cannot bleed through the option chain.
      return ColoredBox(
        color: widget.showFullPageInEmbed
            ? colors.scaffoldBackground
            : Colors.transparent,
        child: body,
      );
    }

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              scaffoldBg,
              Color.alphaBlend(marketCyan.withValues(alpha: 0.05), scaffoldBg),
              colors.surface,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            stops: const [0.0, 0.5, 1.0],
          ),
        ),
        child: SafeArea(top: false, child: body),
      ),
    );
  }

  /// Full Market F&O page — header + TabBar for Option Chain / Futures / Margin.
  Widget _buildTabDetailView(
    String symbol,
    AppColorsTheme colors, {
    double? availableWidth,
    bool embedded = false,
  }) {
    final width = availableWidth ?? MediaQuery.sizeOf(context).width;
    final isMobile = width < AmBreakpoints.mobile;
    final bottomInset = embedded ? 0.0 : MediaQuery.paddingOf(context).bottom;
    final chainData =
        isMobile ? ref.watch(liveOptionChainProvider).asData?.value : null;
    final expiries = (chainData?['expiries'] as List<dynamic>?)
            ?.map((expiry) => expiry.toString())
            .toList() ??
        const <String>[];
    final selectedExpiry = ref.watch(foSelectedExpiryProvider);
    final responseExpiry = chainData?['expiry']?.toString() ?? '';
    final activeExpiry =
        selectedExpiry != null && expiries.contains(selectedExpiry)
            ? selectedExpiry
            : responseExpiry;

    final headerCard = FoHeaderCard(
      symbol: symbol,
      onBack: _onBackToLanding,
      fallbackChange: widget.fallbackChange,
      fallbackChangePercent: widget.fallbackChangePercent,
      mobileFooter: widget.mobileHeaderFooter,
    );

    final paperOrderHint = widget.paperOrderSide == null
        ? null
        : Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Text(
              '${widget.paperOrderSide!.toUpperCase()} paper order: choose a CALL or PUT premium (LTP) in the chain below to pick that exact strike and open its order ticket.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.textSecondary,
                  ),
            ),
          );

    final tabBar = Builder(
      builder: (tabContext) {
        final tabs = TabBar(
          controller: _tabController,
          isScrollable: !isMobile,
          tabAlignment: isMobile ? null : TabAlignment.start,
          indicatorColor: ModuleColors.market,
          indicatorWeight: isMobile ? 2 : 2.5,
          dividerHeight: isMobile ? 0.5 : 1,
          labelColor: colors.textPrimary,
          unselectedLabelColor: colors.textSecondary,
          labelPadding: EdgeInsets.symmetric(
            horizontal: isMobile ? 10 : 16,
          ),
          labelStyle: TextStyle(
            fontSize: isMobile ? 12.5 : 14,
            fontWeight: FontWeight.w600,
            height: 1.1,
          ),
          unselectedLabelStyle: TextStyle(
            fontSize: isMobile ? 12.5 : 14,
            fontWeight: FontWeight.w500,
            height: 1.1,
          ),
          tabs: [
            for (final title in const [
              'Option Chain',
              'Futures Contracts',
              'Margin Calculator',
            ])
              Tab(
                height: isMobile ? 36 : 46,
                child: isMobile
                    ? FittedBox(fit: BoxFit.scaleDown, child: Text(title))
                    : Text(title),
              ),
          ],
        );
        if (!isMobile) return tabs;
        return Row(
          children: [
            Expanded(child: tabs),
            SizedBox(
              width: 82,
              child: AnimatedBuilder(
                animation: _tabController,
                builder: (context, child) => child!.withSubmarineReveal(
                  visible: _tabController.index == 0,
                  height: 36,
                  accentColor: ModuleColors.market,
                ),
                child: FoExpiryPicker(
                  expiries: expiries,
                  activeExpiry: activeExpiry,
                  compact: true,
                  onSelected: (expiry) => ref
                      .read(foSelectedExpiryProvider.notifier)
                      .state = expiry,
                ),
              ),
            ),
          ],
        );
      },
    );

    final activeTabBody = Padding(
      padding: EdgeInsets.only(bottom: isMobile ? bottomInset : 0),
      child: AnimatedBuilder(
        animation: _tabController,
        builder: (context, _) => _buildActiveTab(
          isMobile,
          availableWidth: width,
        ),
      ),
    );

    if (isMobile) {
      return NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                headerCard,
                if (paperOrderHint != null) ...[
                  paperOrderHint,
                  const SizedBox(height: AppSpacing.xs),
                ],
                const SizedBox(height: AppSpacing.xs),
                tabBar,
              ],
            ),
          ),
        ],
        body: activeTabBody,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        headerCard,
        if (paperOrderHint != null) ...[
          paperOrderHint,
          const SizedBox(height: AppSpacing.xs),
        ],
        const SizedBox(height: AppSpacing.xs),
        tabBar,
        Expanded(child: activeTabBody),
      ],
    );
  }

  Widget _buildActiveTab(bool isMobile, {double? availableWidth}) {
    switch (_tabController.index) {
      case 1:
        return KeyedSubtree(
          key: const ValueKey('futures-tab'),
          child: FuturesView(
            onFutureBuy: widget.onFutureBuy,
            onFutureSell: widget.onFutureSell,
          ),
        );
      case 2:
        return const KeyedSubtree(
          key: ValueKey('margin-tab'),
          child: MarginCalculatorView(),
        );
      case 0:
      default:
        final effectiveBuy = widget.onFnoBuy ??
            (FnoPaperOrderBridge.onOrder == null
                ? null
                : (selection) =>
                    FnoPaperOrderBridge.onOrder!(context, selection, 'BUY'));
        final effectiveSell = widget.onFnoSell ??
            (FnoPaperOrderBridge.onOrder == null
                ? null
                : (selection) =>
                    FnoPaperOrderBridge.onOrder!(context, selection, 'SELL'));
        return KeyedSubtree(
          key: const ValueKey('option-chain-tab'),
          child: OptionChainView(
            key: _optionChainKey,
            showExpiryInToolbar: !isMobile,
            layoutWidth: availableWidth,
            paperTradingActions: effectiveBuy != null || effectiveSell != null,
            onBuy: effectiveBuy,
            onSell: effectiveSell,
          ),
        );
    }
  }

  /// Chart bottom embed — no symbol tile; body only for the selected main tag.
  Widget _buildEmbedDetailView() {
    final activeSymbol = ref.watch(foActiveSymbolProvider) ?? '';
    final chainData = ref.watch(liveOptionChainProvider).asData?.value;
    final liveQuotes = ref.watch(priceStreamProvider).asData?.value ??
        const <String, QuoteChange>{};
    final spotQuote = _findSpotQuote(activeSymbol, liveQuotes);
    final activeContract = ref.watch(activeFutureContractWithQuoteProvider);

    final chainLtp = _positiveNum(chainData?['underlyingLtp']);
    final spotLtp = _positiveNum(spotQuote?.lastPrice);
    final contractLtp = _positiveNum(activeContract?['ltp']);
    final ltp = spotLtp ?? chainLtp ?? contractLtp;

    final chainChange = _readNum(chainData, const [
      'underlyingChange',
      'change',
    ]);
    final chainPChange = _readNum(chainData, const [
      'underlyingPChange',
      'pChange',
    ]);
    final contractChange = _readNum(activeContract, const ['change']);
    final contractPChange = _readNum(activeContract, const ['pChange']);
    final prevClose = _positiveNum(spotQuote?.previousClose) ??
        _positiveNum(chainData?['previousClose']) ??
        _positiveNum(chainData?['underlyingPreviousClose']) ??
        _positiveNum(activeContract?['previousClose']);
    final derivedChange =
        (ltp != null && prevClose != null) ? ltp - prevClose : null;
    final derivedPChange = (derivedChange != null && prevClose != null)
        ? (derivedChange / prevClose) * 100
        : null;

    final change =
        spotQuote?.change ?? chainChange ?? contractChange ?? derivedChange;
    final pChange = spotQuote?.changePercent ??
        chainPChange ??
        contractPChange ??
        derivedPChange;

    final isPositive = (change ?? 0) >= 0;
    final deltaColor = isPositive
        ? MarketColors.positive(context)
        : MarketColors.negative(context);
    final inr = NumberFormat('#,##,##0.00', 'en_IN');

    final child = switch (widget.embedSection) {
      FoEmbedSection.optionChain => OptionChainView(
          onBuy: widget.onFnoBuy,
          onSell: widget.onFnoSell,
        ),
      FoEmbedSection.futures => FuturesView(
          onFutureBuy: widget.onFutureBuy,
          onFutureSell: widget.onFutureSell,
        ),
      FoEmbedSection.margin => const MarginCalculatorView(),
    };

    if (ltp == null && change == null) return child;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xxs,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                ltp == null ? '—' : '₹${inr.format(ltp)}',
                style: context.text.sectionTitle(compact: true).copyWith(
                      color: context.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
              ),
              if (change != null) ...[
                const SizedBox(width: AppSpacing.sm),
                Icon(
                  isPositive ? Icons.arrow_upward : Icons.arrow_downward,
                  size: AppTypeScale.sm,
                  color: deltaColor,
                ),
                const SizedBox(width: AppSpacing.xxs),
                Text(
                  _formatChange(change, pChange),
                  style: context.text.label(compact: true).copyWith(
                        color: deltaColor,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
            ],
          ),
        ),
        Expanded(child: child),
      ],
    );
  }

  static QuoteChange? _findSpotQuote(
    String activeSymbol,
    Map<String, QuoteChange> quotes,
  ) {
    final symbol = activeSymbol.trim().toUpperCase();
    final aliases = switch (symbol) {
      'NIFTY' || 'NIFTY 50' => const ['NIFTY 50', 'NIFTY'],
      'BANKNIFTY' || 'NIFTY BANK' => const ['NIFTY BANK', 'BANKNIFTY'],
      'FINNIFTY' || 'NIFTY FIN SERVICES' || 'NIFTY FIN SERVICE' => const [
          'NIFTY FIN SERVICES',
          'NIFTY FIN SERVICE',
          'FINNIFTY',
        ],
      _ => [symbol],
    };
    for (final alias in aliases) {
      final quote = quotes[alias];
      if (quote != null) return quote;
    }
    return null;
  }

  static double? _positiveNum(dynamic raw) {
    if (raw is! num) return null;
    final v = raw.toDouble();
    return v > 0 ? v : null;
  }

  static double? _readNum(Map<String, dynamic>? data, List<String> keys) {
    if (data == null) return null;
    for (final key in keys) {
      if (!data.containsKey(key) || data[key] == null) continue;
      final raw = data[key];
      if (raw is num) return raw.toDouble();
    }
    return null;
  }

  static String _formatChange(double change, double? pChange) {
    final sign = change > 0 ? '+' : '';
    final amount = '$sign${change.toStringAsFixed(2)}';
    if (pChange == null) return amount;
    final pSign = pChange > 0 ? '+' : '';
    return '$amount ($pSign${pChange.toStringAsFixed(2)}%)';
  }
}

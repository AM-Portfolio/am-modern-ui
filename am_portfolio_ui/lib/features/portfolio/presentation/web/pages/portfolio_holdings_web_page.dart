import 'package:am_common/am_common.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:am_news_ui/am_news_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../internal/domain/entities/portfolio_holding.dart';
import '../../../providers/portfolio_providers.dart';
import '../../models/heatmap_asset_filter.dart';
import '../mappers/advanced_holding_row_mapper.dart';
import '../widgets/cas_asset_class_filter.dart';
import '../widgets/nps_status_banner.dart';

/// Portfolio Holdings tab — advanced DS template + portfolio holdings API.
///
/// News scrolls after the holdings list (aligned with main's news surface).
class PortfolioHoldingsWebPage extends ConsumerStatefulWidget {
  const PortfolioHoldingsWebPage({
    required this.portfolioId,
    super.key,
    this.portfolioName,
  });

  final String portfolioId;
  final String? portfolioName;

  @override
  ConsumerState<PortfolioHoldingsWebPage> createState() =>
      _PortfolioHoldingsWebPageState();
}

class _PortfolioHoldingsWebPageState
    extends ConsumerState<PortfolioHoldingsWebPage> {
  String? _assetClassFilter;
  bool _npsDefaultApplied = false;

  @override
  void didUpdateWidget(covariant PortfolioHoldingsWebPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.portfolioId != oldWidget.portfolioId) {
      _assetClassFilter = null;
      _npsDefaultApplied = false;
    }
  }

  static bool _looksLikeNpsPortfolio(String? name, String? id) {
    final n = (name ?? '').toLowerCase();
    if (n.contains('nps')) return true;
    final i = (id ?? '').toLowerCase();
    return i.contains('nps');
  }

  static bool _isNpsHolding(PortfolioHolding h) {
    return h.assetClass.toLowerCase() == 'nps';
  }

  static bool _matchesAssetFilter(PortfolioHolding h, String want) {
    if (_isNpsHolding(h)) return false;
    final cls = h.assetClass.toLowerCase();
    final company = h.companyName.isNotEmpty ? h.companyName : h.name;
    final isEtf = HeatmapAssetFilterX.isEtfTile(
      name: company,
      displayName: h.name,
      symbol: h.symbol,
      sector: h.sector,
      assetClass: h.assetClass,
    );
    switch (want) {
      case 'etf':
        return isEtf;
      case 'mutual_fund':
      case 'mutual_fund_demat':
      case 'mutual_fund_folio':
        return !isEtf &&
            (cls == 'mutual_fund_demat' ||
                cls == 'mutual_fund_folio' ||
                cls == 'mutual_fund' ||
                cls == 'mf');
      case 'equity':
        return !isEtf && (cls.isEmpty || cls == 'equity');
      case 'debt':
        return cls == 'debt' || cls == 'bond' || cls == 'bonds';
      default:
        return cls == want;
    }
  }

  @override
  Widget build(BuildContext context) {
    final shellId = context.selectedPortfolioId;
    final activePortfolioId = widget.portfolioId.isNotEmpty
        ? widget.portfolioId
        : (shellId != null && shellId.isNotEmpty ? shellId : widget.portfolioId);
    final filterKey = ref.watch(familyPortfolioFilterProvider);
    final requestPortfolioId = activePortfolioId == 'all'
        ? scopedAllPortfolioId(activePortfolioId, filterKey)
        : activePortfolioId;
    final holdingsAsync =
        ref.watch(portfolioHoldingsProvider(requestPortfolioId));
    String symbolQuery = '';
    try {
      symbolQuery =
          GoRouterState.of(context).uri.queryParameters['q']?.trim() ?? '';
    } catch (_) {}

    final selectedName =
        context.selectedPortfolioName ?? widget.portfolioName;
    if (!_npsDefaultApplied &&
        _looksLikeNpsPortfolio(selectedName, activePortfolioId)) {
      _npsDefaultApplied = true;
      _assetClassFilter = 'nps';
    }

    final assetFilter = CasAssetClassFilter(
      value: _assetClassFilter,
      compact: true,
      onChanged: (v) => setState(() => _assetClassFilter = v),
    );

    return holdingsAsync.when(
      loading: () => AdvancedHoldingsTemplate(
        holdings: const [],
        isLoading: true,
        accentColor: ModuleColors.portfolio,
        showPnlStatusFilter: false,
        leadingControls: assetFilter,
      ),
      error: (err, _) => AdvancedHoldingsTemplate(
        holdings: const [],
        isLoading: false,
        errorMessage: err.toString(),
        accentColor: ModuleColors.portfolio,
        showPnlStatusFilter: false,
        leadingControls: assetFilter,
        onRefresh: () =>
            ref.invalidate(portfolioHoldingsProvider(requestPortfolioId)),
      ),
      data: (portfolioHoldings) {
        var visible = visibleHoldingsForCostPolicy(portfolioHoldings.holdings);
        if (_assetClassFilter == 'nps') {
          visible = visible.where(_isNpsHolding).toList();
        } else if (_assetClassFilter != null) {
          final want = _assetClassFilter!.toLowerCase();
          visible =
              visible.where((h) => _matchesAssetFilter(h, want)).toList();
        } else {
          // All / default: exclude NPS rows (NPS chip owns that view).
          visible = visible.where((h) => !_isNpsHolding(h)).toList();
        }
        final rows = mapPortfolioHoldingsToAdvancedRows(visible);
        final symbols = [
          for (final h in visible) h.symbol,
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const NpsStatusBanner(),
            Expanded(
              child: AdvancedHoldingsTemplate(
                holdings: rows,
                isLoading: false,
                accentColor: ModuleColors.portfolio,
                priceFreshnessLabel: portfolioHoldings.priceLabel,
                viewOnly: true,
                showPnlStatusFilter: false,
                leadingControls: assetFilter,
                showCostColumns:
                    showHoldingsCostColumns(portfolioHoldings.holdings),
                initialSearchQuery: symbolQuery,
                onRefresh: () => ref
                    .invalidate(portfolioHoldingsProvider(requestPortfolioId)),
              ),
            ),
            HoldingsNewsSection(
              symbols: symbols,
              surface: NewsUiSurface.portfolioHoldings,
            ),
          ],
        );
      },
    );
  }
}

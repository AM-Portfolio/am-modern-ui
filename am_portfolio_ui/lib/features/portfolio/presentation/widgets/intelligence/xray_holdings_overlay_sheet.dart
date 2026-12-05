import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../internal/domain/entities/portfolio_holding.dart';
import '../../../internal/domain/entities/portfolio_intelligence.dart';
import '../../../providers/portfolio_providers.dart';
import '../../web/mappers/advanced_holding_row_mapper.dart';
import 'intelligence_currency.dart';
import 'xray_display_name.dart';

const List<String> _xrayCategoryLabels = <String>[
  'Sector',
  'Industry',
  'Cap',
  'Class',
  'By Portfolio',
];

String _categoryLabelForTab(int tab) =>
    (tab >= 0 && tab < _xrayCategoryLabels.length)
        ? _xrayCategoryLabels[tab]
        : 'Sector';

/// Opens a full-pane sortable/filterable holdings drill-down for an X-Ray slice.
///
/// Inside [UnifiedSidebarScaffold] (desktop/tablet) this mounts inside
/// [ScopedContentOverlayHost] so navigation rails & sidebars remain uncovered
/// and interactive. Outside the scaffold (e.g. Dashboard / standalone tests) it
/// opens a wide adaptive dialog, and on phones it opens a tall bottom sheet.
void showXrayHoldingsDrilldown({
  required BuildContext context,
  required String portfolioId,
  required XrayWeight weight,
  required int tab,
  required Color color,
  required double groupPct,
  required List<PortfolioHolding> initialHoldings,
  List<PortfolioHolding> Function(List<PortfolioHolding> all)?
      filterLiveHoldings,
  bool hasHoldingsOverride = false,
  Color? accentColor,
}) {
  final width = MediaQuery.sizeOf(context).width;
  final isPhone = width < 600;
  final scopedHost = ScopedContentOverlayHost.maybeOf(context);

  if (scopedHost != null && !isPhone) {
    scopedHost.show(
      (overlayContext) => Padding(
        padding: const EdgeInsets.all(14),
        child: XrayHoldingsDrilldownSheet(
          portfolioId: portfolioId,
          weight: weight,
          tab: tab,
          color: color,
          groupPct: groupPct,
          initialHoldings: initialHoldings,
          filterLiveHoldings: filterLiveHoldings,
          hasHoldingsOverride: hasHoldingsOverride,
          accentColor: accentColor,
          isPhone: false,
          onClose: scopedHost.dismiss,
        ),
      ),
    );
    return;
  }

  if (isPhone) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (routeContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.94,
        minChildSize: 0.6,
        maxChildSize: 0.98,
        builder: (_, _) => XrayHoldingsDrilldownSheet(
          portfolioId: portfolioId,
          weight: weight,
          tab: tab,
          color: color,
          groupPct: groupPct,
          initialHoldings: initialHoldings,
          filterLiveHoldings: filterLiveHoldings,
          hasHoldingsOverride: hasHoldingsOverride,
          accentColor: accentColor,
          isPhone: true,
          onClose: () => Navigator.of(routeContext).pop(),
        ),
      ),
    );
    return;
  }

  showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.black.withValues(alpha: 0.58),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (routeContext, _, _) {
      final size = MediaQuery.sizeOf(routeContext);
      return SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: (size.width * 0.94).clamp(640.0, 1180.0),
              maxHeight: (size.height * 0.96).clamp(440.0, 920.0),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: XrayHoldingsDrilldownSheet(
                  portfolioId: portfolioId,
                  weight: weight,
                  tab: tab,
                  color: color,
                  groupPct: groupPct,
                  initialHoldings: initialHoldings,
                  filterLiveHoldings: filterLiveHoldings,
                  hasHoldingsOverride: hasHoldingsOverride,
                  accentColor: accentColor,
                  isPhone: false,
                  onClose: () => Navigator.of(routeContext).pop(),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Interactive holdings workspace for a clicked X-Ray slice (`+N more`).
class XrayHoldingsDrilldownSheet extends ConsumerWidget {
  const XrayHoldingsDrilldownSheet({
    required this.portfolioId,
    required this.weight,
    required this.tab,
    required this.color,
    required this.groupPct,
    required this.initialHoldings,
    required this.onClose,
    super.key,
    this.filterLiveHoldings,
    this.hasHoldingsOverride = false,
    this.accentColor,
    this.isPhone = false,
  });

  final String portfolioId;
  final XrayWeight weight;
  final int tab;
  final Color color;
  final double groupPct;
  final List<PortfolioHolding> initialHoldings;
  final List<PortfolioHolding> Function(List<PortfolioHolding> all)?
      filterLiveHoldings;
  final bool hasHoldingsOverride;
  final Color? accentColor;
  final bool isPhone;
  final VoidCallback onClose;

  List<PortfolioHolding> _resolveHoldings(WidgetRef ref) {
    if (hasHoldingsOverride ||
        filterLiveHoldings == null ||
        portfolioId.isEmpty) {
      return initialHoldings;
    }
    final live = ref.watch(portfolioHoldingsProvider(portfolioId)).asData?.value;
    if (live == null) return initialHoldings;
    final filtered = filterLiveHoldings!(live.holdings);
    return filtered.isEmpty && initialHoldings.isNotEmpty
        ? initialHoldings
        : filtered;
  }

  String _routePortfolioId(BuildContext context) {
    try {
      final param = GoRouterState.of(context).pathParameters['portfolioId'];
      if (param != null && param.isNotEmpty) return param;
    } catch (_) {}
    if (portfolioId.startsWith('all|') || portfolioId.isEmpty) return 'all';
    return portfolioId;
  }

  void _openHoldingsRoute(BuildContext context, {String? symbolQuery}) {
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    final pid = Uri.encodeComponent(_routePortfolioId(context));
    final path = symbolQuery != null && symbolQuery.isNotEmpty
        ? '/app/portfolio/$pid/holdings?q=${Uri.encodeComponent(symbolQuery)}'
        : '/app/portfolio/$pid/holdings';
    onClose();
    router.go(path);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors =
        Theme.of(context).extension<AppColorsTheme>() ?? AppColorsTheme.dark;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = accentColor ?? ModuleColors.portfolio;

    final holdings = _resolveHoldings(ref);
    final showCost = showHoldingsCostColumns(holdings);
    final bucketTotal = holdings.fold<double>(
      0,
      (sum, h) => sum + (h.currentValue > 0 ? h.currentValue : 0),
    );
    final bucketInvested = holdings.fold<double>(
      0,
      (sum, h) => sum + (h.investedAmount > 0 ? h.investedAmount : 0),
    );
    final bucketPnl = holdings.fold<double>(
      0,
      (sum, h) => sum + h.totalGainLoss,
    );
    final bucketPnlPct =
        bucketInvested > 0 ? (bucketPnl / bucketInvested) * 100 : null;

    final baseRows = mapPortfolioHoldingsToAdvancedRows(holdings);
    final rows = [
      for (var i = 0; i < holdings.length; i++)
        baseRows[i].copyWith(
          groupWeight: _computeGroupWeight(
            holding: holdings[i],
            groupPct: groupPct,
            bucketTotal: bucketTotal,
          ),
        ),
    ];

    final hasRouter = GoRouter.maybeOf(context) != null;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [
                  colors.cardSurface,
                  Color.lerp(colors.scaffoldBackground, color, 0.04) ??
                      colors.scaffoldBackground,
                ]
              : [
                  colors.cardSurface,
                  colors.surface,
                ],
        ),
        borderRadius: BorderRadius.circular(isPhone ? 20 : 18),
        border: Border.all(
          color: color.withValues(alpha: isDark ? 0.35 : 0.28),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.48 : 0.14),
            blurRadius: 28,
            spreadRadius: -4,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ShortPopupHeader(
            label: xrayDisplayName(weight.name),
            categoryLabel: _categoryLabelForTab(tab),
            sliceColor: color,
            accent: accent,
            holdingsCount: holdings.length,
            weightPct: weight.weightPct,
            valueInr: weight.valueInr ?? bucketTotal,
            bucketPnl: showCost && bucketInvested > 0 ? bucketPnl : null,
            bucketPnlPct: showCost ? bucketPnlPct : null,
            onViewAllHoldings:
                hasRouter ? () => _openHoldingsRoute(context) : null,
            onClose: onClose,
          ),
          Divider(height: 1, color: colors.border.withValues(alpha: 0.7)),
          Expanded(
            child: AdvancedHoldingsTemplate(
              holdings: rows,
              isLoading: false,
              itemsPerPage: 20,
              accentColor: accent,
              groupAccentColor: color,
              viewOnly: true,
              showCostColumns: showCost,
              showPnlStatusFilter: showCost,
              showSectorColumn: tab != 0,
              showGroupWeightColumn: true,
              initialSortColumnIndex: 11,
              initialSortAscending: false,
              initialViewMode: isPhone ? 'card' : 'table',
              onRowTap: hasRouter
                  ? (row) => _openHoldingsRoute(
                        context,
                        symbolQuery: row.displaySymbol,
                      )
                  : null,
              onSymbolTap: hasRouter
                  ? (sym) => _openHoldingsRoute(context, symbolQuery: sym)
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  static double _computeGroupWeight({
    required PortfolioHolding holding,
    required double groupPct,
    required double bucketTotal,
  }) {
    if (groupPct > 0 && holding.portfolioWeight > 0) {
      return (holding.portfolioWeight / groupPct) * 100.0;
    }
    if (bucketTotal > 0 && holding.currentValue > 0) {
      return (holding.currentValue / bucketTotal) * 100.0;
    }
    return 0.0;
  }
}

class _ShortPopupHeader extends StatelessWidget {
  const _ShortPopupHeader({
    required this.label,
    required this.categoryLabel,
    required this.sliceColor,
    required this.accent,
    required this.holdingsCount,
    required this.weightPct,
    required this.valueInr,
    required this.onClose,
    this.bucketPnl,
    this.bucketPnlPct,
    this.onViewAllHoldings,
  });

  final String label;
  final String categoryLabel;
  final Color sliceColor;
  final Color accent;
  final int holdingsCount;
  final double weightPct;
  final double? valueInr;
  final double? bucketPnl;
  final double? bucketPnlPct;
  final VoidCallback? onViewAllHoldings;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors =
        Theme.of(context).extension<AppColorsTheme>() ?? AppColorsTheme.dark;
    final inrFull = valueInr == null
        ? null
        : NumberFormat.currency(
            locale: 'en_IN',
            symbol: '₹',
            decimalDigits: 0,
          ).format(valueInr);
    final hasPnl = bucketPnl != null;
    final pnlPos = (bucketPnl ?? 0) >= 0;
    final pnlColor =
        pnlPos ? context.marketPositive : context.marketNegative;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: sliceColor.withValues(alpha: 0.05),
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: sliceColor,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: sliceColor.withValues(alpha: 0.45),
                  blurRadius: 6,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: sliceColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: sliceColor.withValues(alpha: 0.3)),
            ),
            child: Text(
              categoryLabel,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: sliceColor,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Tooltip(
                    message: inrFull ?? '',
                    child: Text(
                      '$holdingsCount holdings · ${weightPct.toStringAsFixed(1)}% · ${formatIntelligenceCompactInr(valueInr)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ),
                if (hasPnl && MediaQuery.sizeOf(context).width >= 600) ...[
                  const SizedBox(width: 10),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: pnlColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${pnlPos ? '+' : ''}${formatIntelligenceCompactInr(bucketPnl)}${bucketPnlPct != null ? ' (${pnlPos ? '+' : ''}${bucketPnlPct!.toStringAsFixed(1)}%)' : ''}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: pnlColor,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (onViewAllHoldings != null) ...[
            TextButton.icon(
              onPressed: onViewAllHoldings,
              icon: Icon(Icons.open_in_new_rounded, size: 14, color: accent),
              label: Text(
                'Holdings',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: accent,
                ),
              ),
              style: TextButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            const SizedBox(width: 4),
          ],
          IconButton(
            tooltip: 'Close',
            onPressed: onClose,
            icon: Icon(
              Icons.close_rounded,
              size: 20,
              color: colors.textSecondary,
            ),
            style: IconButton.styleFrom(
              padding: const EdgeInsets.all(6),
              minimumSize: const Size(32, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ],
      ),
    );
  }
}

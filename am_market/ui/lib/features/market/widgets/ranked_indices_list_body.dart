import 'package:flutter/material.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:am_market_common/models/available_indices.dart';
import 'package:am_market_common/models/market_data.dart';
import 'package:am_market_ui/features/market/widgets/indices_advances_header.dart';
import 'package:am_market_ui/features/market/widgets/market_colors.dart';
import 'package:am_market_ui/features/market/widgets/ranked_index_helpers.dart';

/// Shared ranked indices list (filter + TF dropdown + advances + divergent overview).
class RankedIndicesListBody extends StatelessWidget {
  const RankedIndicesListBody({
    super.key,
    required this.filter,
    required this.onFilterChanged,
    required this.timeframe,
    required this.indian,
    required this.global,
    required this.availableIndices,
    required this.selectedSymbol,
    required this.onIndexSelected,
    this.scrollController,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 0),
    this.clockLabel,
    this.bottomReserve,
  });

  final IndicesListFilter filter;
  final ValueChanged<IndicesListFilter> onFilterChanged;
  final String timeframe;
  final List<StockIndicesMarketData> indian;
  final List<StockIndicesMarketData> global;
  final AvailableIndices? availableIndices;
  final String? selectedSymbol;
  final ValueChanged<StockIndicesMarketData> onIndexSelected;
  final ScrollController? scrollController;
  final EdgeInsetsGeometry padding;
  final String? clockLabel;
  final double? bottomReserve;

  @override
  Widget build(BuildContext context) {
    final sorted = rankedSortedIndices(
      indian: indian,
      global: global,
      filter: filter,
      timeframe: timeframe,
    );

    var advances = 0;
    var declines = 0;
    for (final d in sorted) {
      if (!d.hasValidPrice || !d.hasChangeData || !d.pChange.isFinite) continue;
      final p = rankedDisplayPChange(d);
      if (p > 0) advances++;
      if (p < 0) declines++;
    }

    final resolvedPadding = padding.resolve(Directionality.of(context));
    final listBottom = bottomReserve ??
        (PlatformConstants.globalBottomNavReserve(context) + AppSpacing.sm);
    final items = sorted.map(toRankedMarketItem).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: padding,
          child: Row(
            children: [
              Expanded(
                child: IndicesListFilterToggle(
                  value: filter,
                  onChanged: onFilterChanged,
                ),
              ),
              const SizedBox(width: 8),
              const GlobalTimeFrameBar(
                variant: GlobalTimeFrameVariant.dropdown,
                dropdownWidth: 72,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: padding,
          child: IndicesAdvancesHeader(
            advances: advances,
            declines: declines,
            clockLabel: clockLabel,
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: sorted.isEmpty
              ? Center(
                  child: Text(
                    filter == IndicesListFilter.global
                        ? 'No global indices available'
                        : 'No indices available',
                    style: TextStyle(
                      fontSize: 13,
                      color: MarketColors.textMuted(context),
                    ),
                  ),
                )
              : AmRankedMarketOverview(
                  items: items,
                  selectedId: selectedSymbol,
                  revealGeneration: filter.index,
                  scrollController: scrollController,
                  listPadding: EdgeInsets.fromLTRB(
                    (resolvedPadding.left - 8).clamp(0.0, 24.0),
                    0,
                    (resolvedPadding.right - 8).clamp(0.0, 24.0),
                    listBottom,
                  ),
                  onItemSelected: (item) {
                    final selected = sorted.firstWhere(
                      (data) => data.indexSymbol == item.id,
                    );
                    onIndexSelected(selected);
                  },
                ),
        ),
      ],
    );
  }
}

import 'package:am_design_system/am_design_system.dart';
import 'package:am_market_common/models/indices_region.dart';
import 'package:am_market_common/models/market_data.dart';
import 'package:am_market_ui/features/market/widgets/market_colors.dart';
import 'package:am_market_ui/features/market/widgets/market_region_toggle.dart';
import 'package:flutter/material.dart';

/// Compact desktop/tablet overview for all Indian or global indices.
class AllIndicesDrawer extends StatefulWidget {
  const AllIndicesDrawer({
    required this.indices,
    required this.globalIndices,
    required this.region,
    required this.onRegionChanged,
    required this.selectedIndexSymbol,
    required this.onIndexSelected,
    required this.onClose,
    super.key,
  });

  final List<StockIndicesMarketData> indices;
  final List<StockIndicesMarketData> globalIndices;
  final IndicesRegion region;
  final ValueChanged<IndicesRegion> onRegionChanged;
  final String selectedIndexSymbol;
  final ValueChanged<StockIndicesMarketData> onIndexSelected;
  final VoidCallback onClose;

  @override
  State<AllIndicesDrawer> createState() => _AllIndicesDrawerState();
}

class _AllIndicesDrawerState extends State<AllIndicesDrawer> {
  int _revealGeneration = 0;

  @override
  void didUpdateWidget(covariant AllIndicesDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.region != widget.region) _revealGeneration++;
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.region == IndicesRegion.global
        ? widget.globalIndices
        : widget.indices;
    final items = active.map(_toRankedItem).toList(growable: false);

    return Container(
      width: 560,
      height: double.infinity,
      decoration: BoxDecoration(
        color: MarketColors.drawerBg(context),
        border: Border(
          left: BorderSide(
            color: MarketColors.borderDefault(context),
            width: MarketColors.borderWidth(context),
          ),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'All Indices',
                style: TextStyle(
                  fontSize: 24,
                  color: MarketColors.textPrimary(context),
                  fontWeight: FontWeight.w700,
                ),
              ),
              IconButton(
                tooltip: 'Close all indices',
                icon: const Icon(Icons.close_rounded, size: 20),
                color: MarketColors.textMuted(context),
                onPressed: widget.onClose,
              ),
            ],
          ),
          const SizedBox(height: 10),
          MarketRegionToggle(
            value: widget.region,
            onChanged: widget.onRegionChanged,
          ),
          const SizedBox(height: 12),
          Expanded(
            child: active.isEmpty
                ? Center(
                    child: Text(
                      widget.region == IndicesRegion.global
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
                    selectedId: widget.selectedIndexSymbol,
                    revealGeneration: _revealGeneration,
                    onItemSelected: (item) {
                      final selected = active.firstWhere(
                        (data) => data.indexSymbol == item.id,
                      );
                      widget.onIndexSelected(selected);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  AmRankedMarketItem _toRankedItem(StockIndicesMarketData data) {
    final name = data.indexName?.trim();
    return AmRankedMarketItem(
      id: data.indexSymbol,
      label: name == null || name.isEmpty ? data.indexSymbol : name,
      lastPrice: data.lastPrice,
      valueChange: data.change,
      percentageChange: data.pChange,
      hasMovement: data.hasValidPrice &&
          data.hasChangeData &&
          data.change.isFinite &&
          data.pChange.isFinite,
    );
  }
}

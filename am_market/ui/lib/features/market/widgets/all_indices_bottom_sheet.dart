import 'package:am_design_system/am_design_system.dart';
import 'package:am_market_common/models/indices_region.dart';
import 'package:am_market_common/models/market_data.dart';
import 'package:am_market_ui/features/market/widgets/market_colors.dart';
import 'package:am_market_ui/features/market/widgets/market_region_toggle.dart';
import 'package:flutter/material.dart';

class AllIndicesBottomSheet extends StatefulWidget {
  const AllIndicesBottomSheet({
    required this.scrollController,
    required this.indices,
    required this.globalIndices,
    required this.selectedIndexSymbol,
    required this.onIndexSelected,
    this.onNeedGlobal,
    super.key,
  });

  final ScrollController scrollController;
  final List<StockIndicesMarketData> indices;
  final List<StockIndicesMarketData> globalIndices;
  final String selectedIndexSymbol;
  final ValueChanged<StockIndicesMarketData> onIndexSelected;
  final VoidCallback? onNeedGlobal;

  @override
  State<AllIndicesBottomSheet> createState() => _AllIndicesBottomSheetState();
}

class _AllIndicesBottomSheetState extends State<AllIndicesBottomSheet> {
  IndicesRegion _region = IndicesRegion.indian;
  int _revealGeneration = 0;

  @override
  Widget build(BuildContext context) {
    final active =
        _region == IndicesRegion.global ? widget.globalIndices : widget.indices;
    final items = active.map(_toRankedItem).toList(growable: false);

    return Container(
      decoration: BoxDecoration(
        color: MarketColors.drawerBg(context),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(20),
          topRight: Radius.circular(20),
        ),
        border: Border(
          top: BorderSide(
            color: MarketColors.borderDefault(context),
            width: MarketColors.borderWidth(context),
          ),
        ),
      ),
      child: Column(
        children: [
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 10, bottom: 8),
              width: 36,
              height: 3,
              decoration: BoxDecoration(
                color: MarketColors.borderDefault(context),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'All Indices',
                  style: TextStyle(
                    fontSize: 20,
                    color: MarketColors.textPrimary(context),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                IconButton(
                  tooltip: 'Close all indices',
                  icon: const Icon(Icons.close_rounded, size: 20),
                  color: MarketColors.textMuted(context),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: MarketRegionToggle(
              value: _region,
              onChanged: (region) {
                setState(() {
                  _region = region;
                  _revealGeneration++;
                });
                if (region == IndicesRegion.global) {
                  widget.onNeedGlobal?.call();
                }
              },
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: active.isEmpty
                  ? Center(
                      child: Text(
                        _region == IndicesRegion.global
                            ? 'No global indices available'
                            : 'No indices available',
                        style: TextStyle(
                          color: MarketColors.textMuted(context),
                        ),
                      ),
                    )
                  : AmRankedMarketOverview(
                      items: items,
                      selectedId: widget.selectedIndexSymbol,
                      revealGeneration: _revealGeneration,
                      scrollController: widget.scrollController,
                      onItemSelected: (item) {
                        final selected = active.firstWhere(
                          (data) => data.indexSymbol == item.id,
                        );
                        widget.onIndexSelected(selected);
                      },
                    ),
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

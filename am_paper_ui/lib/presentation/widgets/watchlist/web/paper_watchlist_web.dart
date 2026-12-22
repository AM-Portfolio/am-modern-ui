import 'package:am_design_system/am_design_system.dart';
import 'package:am_market_ui/am_market_ui.dart';
import 'package:flutter/material.dart';

import '../common/watchlist_atoms.dart';
import '../common/watchlist_list_body.dart';
import '../watchlist_controller.dart';

class PaperWatchlistWeb extends StatefulWidget {
  const PaperWatchlistWeb({
    super.key,
    required this.controller,
    required this.selectedSymbol,
    required this.onSelectSymbol,
    required this.onBuySell,
    this.onOpenFundamentals,
    this.onOpenFno,
    this.showSearch = true,
  });

  final WatchlistController controller;
  final String selectedSymbol;
  final ValueChanged<String> onSelectSymbol;
  final WatchlistSideCallback onBuySell;
  final ValueChanged<String>? onOpenFundamentals;
  final ValueChanged<String>? onOpenFno;
  final bool showSearch;

  @override
  State<PaperWatchlistWeb> createState() => _PaperWatchlistWebState();
}

class _PaperWatchlistWebState extends State<PaperWatchlistWeb> {
  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final controller = widget.controller;
    final pageRows = controller.pageRows;

    return Material(
      color: colors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Row(
              children: [
                Text(
                  'Paper List',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(width: 10),
                CustomRollingSwitch(
                  value: controller.mode == PaperListMode.fno,
                  textOff: 'Equity',
                  textOn: 'F&O',
                  iconOff: Icons.show_chart,
                  iconOn: Icons.candlestick_chart,
                  colorOn: ModuleColors.market,
                  colorOff: ModuleColors.market.withValues(alpha: 0.22),
                  textOffColor: context.colors.textPrimary,
                  width: 96,
                  height: 30,
                  textSize: 12,
                  onChanged: (isFno) => controller.setMode(
                    isFno ? PaperListMode.fno : PaperListMode.equity,
                  ),
                ),
                const Spacer(),
                if (controller.refreshing || controller.loadingList)
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: ModuleColors.market,
                    ),
                  )
                else
                  IconButton(
                    tooltip: 'Refresh quotes',
                    iconSize: 18,
                    visualDensity: VisualDensity.compact,
                    onPressed: pageRows.isEmpty || controller.refreshing
                        ? null
                        : () => controller.refreshVisibleQuotes(
                              forceRefresh: true,
                            ),
                    icon: Icon(Icons.refresh, color: colors.textSecondary),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: WatchlistSourceDropdown(
              selected: controller.selectedSource,
              sources: List.of(controller.visibleSources),
              onSelected: (id) => controller.selectSource(id),
              onCreateWatchlist: () async {
                final sym = widget.selectedSymbol.isNotEmpty
                    ? widget.selectedSymbol
                    : (pageRows.isNotEmpty
                        ? pageRows.first.symbol
                        : 'NIFTY 50');
                final saved = await AddToWatchlistPopup.show(context, sym);
                if (saved == true) {
                  await controller.loadSources();
                  await controller.refreshVisibleQuotes();
                }
              },
            ),
          ),
          if (controller.pageCount > 1) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: WatchlistPageChips(
                pageCount: controller.pageCount,
                pageIndex: controller.pageIndex,
                onSelect: controller.setPage,
              ),
            ),
          ],
          if (controller.quotesUnavailable &&
              !controller.loadingList &&
              !controller.refreshing) ...[
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'Quotes unavailable — tap refresh',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.textSecondary,
                    ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Divider(height: 1, color: colors.divider),
          WatchlistListBody(
            controller: controller,
            selectedSymbol: widget.selectedSymbol,
            compact: false,
            onBuySell: widget.onBuySell,
            onOpenFundamentals: widget.onOpenFundamentals,
            onOpenFno: widget.onOpenFno,
            onSelectSymbol: widget.onSelectSymbol,
          ),
          WatchlistPaginationFooter(controller: controller),
        ],
      ),
    );
  }
}

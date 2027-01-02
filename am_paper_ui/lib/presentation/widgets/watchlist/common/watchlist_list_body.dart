import 'dart:async';

import 'package:am_design_system/am_design_system.dart';
import 'package:am_market_ui/am_market_ui.dart';
import 'package:flutter/material.dart';

import '../../../../data/watchlist_models.dart';
import '../watchlist_controller.dart';
import 'watchlist_atoms.dart';

typedef WatchlistSideCallback = void Function(String symbol, String side);

class WatchlistListBody extends StatelessWidget {
  const WatchlistListBody({
    super.key,
    required this.controller,
    required this.selectedSymbol,
    required this.compact,
    required this.onBuySell,
    this.onOpenFundamentals,
    this.onOpenFno,
    required this.onSelectSymbol,
  });

  final WatchlistController controller;
  final String selectedSymbol;
  final bool compact;
  final WatchlistSideCallback onBuySell;
  final ValueChanged<String>? onOpenFundamentals;
  final ValueChanged<String>? onOpenFno;
  final ValueChanged<String> onSelectSymbol;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final pageRows = controller.displayRows;

    return Expanded(
      child: RefreshIndicator(
        color: ModuleColors.market,
        onRefresh: controller.pullToRefresh,
        child: controller.loadingList
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: 120),
                  Center(child: CircularProgressIndicator()),
                ],
              )
            : controller.listError != null
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      SizedBox(
                        height: 200,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  controller.listError!,
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(
                                        color: colors.statusError,
                                      ),
                                ),
                                const SizedBox(height: 12),
                                TextButton(
                                  onPressed: () => controller.selectSource(
                                      controller.selectedSourceId),
                                  child: const Text('Retry'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : pageRows.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          SizedBox(
                            height: 200,
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  controller.isNifty
                                      ? 'No Nifty 50 stocks loaded'
                                      : 'Search by symbol or name to add stocks',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(
                                        color: colors.textSecondary,
                                      ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      )
                    : ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        itemCount: pageRows.length,
                        itemBuilder: (context, index) {
                          final stock = pageRows[index];
                          final rowKey = stock.rowKey;
                          final isFnoOptions =
                              stock.kind == PaperWatchlistRowKind.fnoOptions;
                          final isGroupStart = index > 0 && isFnoOptions;
                          final selected = stock.kind ==
                                  PaperWatchlistRowKind.equity &&
                              stock.symbol == selectedSymbol.toUpperCase();
                          final hovered =
                              !compact && controller.hoveredSymbol == rowKey;
                          final expanded = !isFnoOptions &&
                              controller.expandedDepthSymbol == rowKey;
                          final isFnoFuture =
                              stock.kind == PaperWatchlistRowKind.fnoFuture;
                          final showActions = controller.isFno
                              ? (compact
                                  ? (isFnoFuture &&
                                      controller.actionSymbol == rowKey)
                                  : hovered)
                              : (compact
                                  ? controller.actionSymbol == rowKey
                                  : hovered);
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (index > 0)
                                Divider(
                                  height: isGroupStart ? 6 : 1,
                                  thickness: isGroupStart ? 2 : 1,
                                  color: isGroupStart
                                      ? colors.border
                                      : colors.divider,
                                ),
                              WatchlistRow(
                                stock: stock,
                                selected: selected ||
                                    controller.actionSymbol == rowKey,
                                showActions: showActions,
                                depthExpanded: expanded,
                                enableHover: !compact,
                                actionsEnabled: true,
                                derivativeOnly: controller.isFno,
                                showFnoBadge: false,
                                showRemove: false,
                                onHover: (h) => controller.setHoveredSymbol(
                                  h ? rowKey : null,
                                ),
                                onTap: () {
                                  unawaited(
                                    controller.onCardTap(
                                      stock,
                                      notifyFnoSelected:
                                          !(compact && isFnoFuture),
                                    ),
                                  );
                                },
                                onBuy: () {
                                  if (stock.kind ==
                                      PaperWatchlistRowKind.fnoFuture) {
                                    controller.requestFnoFutureTrade(
                                        stock, 'BUY');
                                  } else if (controller.isFno) {
                                    controller.requestFnoTrade(
                                        stock.symbol, 'BUY');
                                  } else {
                                    onBuySell(stock.symbol, 'BUY');
                                  }
                                },
                                onSell: () {
                                  if (stock.kind ==
                                      PaperWatchlistRowKind.fnoFuture) {
                                    controller.requestFnoFutureTrade(
                                        stock, 'SELL');
                                  } else if (controller.isFno) {
                                    controller.requestFnoTrade(
                                        stock.symbol, 'SELL');
                                  } else {
                                    onBuySell(stock.symbol, 'SELL');
                                  }
                                },
                                onFundamentals: () {
                                  final cb = onOpenFundamentals;
                                  if (cb != null) {
                                    cb(stock.symbol);
                                  } else {
                                    onSelectSymbol(stock.symbol);
                                  }
                                },
                                onOpenFno: onOpenFno == null
                                    ? null
                                    : () {
                                        final target = stock.kind ==
                                                PaperWatchlistRowKind.fnoFuture
                                            ? (stock.underlyingSymbol ??
                                                stock.symbol)
                                            : stock.symbol;
                                        onOpenFno!(target);
                                      },
                                onAddToWatchlist: () async {
                                  final saved = await AddToWatchlistPopup.show(
                                      context, stock.symbol);
                                  if (saved == true) {
                                    await controller.loadSources();
                                    await controller.refreshVisibleQuotes();
                                  }
                                },
                                onRemove: () => controller.remove(stock.symbol),
                              ),
                              AnimatedCrossFade(
                                firstChild: const SizedBox.shrink(),
                                secondChild: WatchlistDepthExpandPanel(
                                  loading: controller.depthLoading && expanded,
                                  quote:
                                      expanded ? controller.depthQuote : null,
                                ),
                                crossFadeState: expanded
                                    ? CrossFadeState.showSecond
                                    : CrossFadeState.showFirst,
                                duration: const Duration(milliseconds: 200),
                              ),
                            ],
                          );
                        },
                      ),
      ),
    );
  }
}

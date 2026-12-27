import 'package:am_design_system/am_design_system.dart';
import 'package:am_market_ui/features/watchlists/presentation/widgets/market_watchlist_star.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../data/quote_models.dart';
import '../../../../data/watchlist_models.dart';
import '../watchlist_controller.dart';

/// Watchlist interactive chrome — Market accent (brand themes sync via ModuleColors).
Color _watchlistAccent(BuildContext context) => ModuleColors.market;

class WatchlistSourceDropdown extends StatelessWidget {
  const WatchlistSourceDropdown({
    super.key,
    required this.selected,
    required this.sources,
    required this.onSelected,
    this.onBrowseAllIndices,
    this.onCreateWatchlist,
  });

  final WatchlistSource selected;
  final List<WatchlistSource> sources;
  final ValueChanged<String> onSelected;
  final VoidCallback? onBrowseAllIndices;
  final VoidCallback? onCreateWatchlist;

  @override
  Widget build(BuildContext context) {
    final accent = _watchlistAccent(context);
    final isIndex =
        selected.id == 'nifty-50' || selected.id.startsWith('index:');
    final indexSources = sources
        .where((source) =>
            source.id == 'nifty-50' || source.id.startsWith('index:'))
        .toList();
    final otherSources = sources
        .where((source) =>
            source.id != 'nifty-50' && !source.id.startsWith('index:'))
        .toList();
    return PopupMenuButton<String>(
      tooltip: 'Choose watchlist or index',
      onSelected: (val) {
        if (val == '__all_indices__') {
          onBrowseAllIndices?.call();
        } else if (val == '__create_watchlist__') {
          onCreateWatchlist?.call();
        } else {
          onSelected(val);
        }
      },
      offset: const Offset(0, 40),
      itemBuilder: (context) => [
        for (final s in indexSources)
          PopupMenuItem(
            value: s.id,
            child: Row(
              children: [
                Icon(
                  s.id == 'nifty-50' || s.id.startsWith('index:')
                      ? Icons.auto_graph
                      : Icons.bookmark,
                  size: 16,
                  color: s.id == selected.id ? accent : null,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.name,
                    style: TextStyle(
                      fontWeight: s.id == selected.id
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: s.id == selected.id ? accent : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
        for (final s in otherSources)
          PopupMenuItem(
            value: s.id,
            child: Row(
              children: [
                Icon(Icons.bookmark,
                    size: 16, color: s.id == selected.id ? accent : null),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.name,
                    style: TextStyle(
                      fontWeight: s.id == selected.id
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: s.id == selected.id ? accent : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (onBrowseAllIndices != null) ...[
          const PopupMenuDivider(),
          PopupMenuItem(
            value: '__all_indices__',
            child: Row(
              children: [
                Icon(Icons.dashboard_customize_outlined,
                    size: 16, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Browse All Indices…',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (onCreateWatchlist != null) ...[
          const PopupMenuDivider(),
          PopupMenuItem(
            value: '__create_watchlist__',
            child: Row(
              children: [
                Icon(Icons.add_circle_outline, size: 16, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Create New Watchlist…',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: accent.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          children: [
            Icon(isIndex ? Icons.auto_graph : Icons.bookmark,
                size: 18, color: accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                selected.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
            Icon(Icons.arrow_drop_down, color: accent),
          ],
        ),
      ),
    );
  }
}

class WatchlistPageChips extends StatelessWidget {
  const WatchlistPageChips({
    super.key,
    required this.pageCount,
    required this.pageIndex,
    required this.onSelect,
  });

  final int pageCount;
  final int pageIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = _watchlistAccent(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < pageCount; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            InkWell(
              onTap: () => onSelect(i),
              borderRadius: BorderRadius.circular(6),
              child: Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: i == pageIndex ? accent : colors.border,
                  ),
                ),
                child: Text(
                  '${i + 1}',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: i == pageIndex ? accent : colors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class WatchlistPaginationFooter extends StatelessWidget {
  const WatchlistPaginationFooter({
    super.key,
    required this.controller,
  });

  final WatchlistController controller;

  @override
  Widget build(BuildContext context) {
    if (controller.allRows.isEmpty) return const SizedBox.shrink();
    final colors = context.colors;
    final totalItems = controller.allRows.length;
    final totalPages = controller.pageCount;
    final page = controller.pageIndex;
    final accent = _watchlistAccent(context);
    final labelStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
          color: colors.textSecondary,
        );

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.divider)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        children: [
          Text(
            '${page + 1}/$totalPages · $totalItems',
            style: labelStyle?.copyWith(fontWeight: FontWeight.w600),
          ),
          const Spacer(),
          Text('Rows', style: labelStyle),
          const SizedBox(width: 4),
          for (final size in const [15, 25, 50]) ...[
            InkWell(
              onTap: () => controller.setPageSize(size),
              borderRadius: BorderRadius.circular(4),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  color: controller.pageSize == size
                      ? accent.withValues(alpha: 0.15)
                      : Colors.transparent,
                  border: Border.all(
                    color: controller.pageSize == size ? accent : colors.border,
                  ),
                ),
                child: Text(
                  '$size',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: controller.pageSize == size
                        ? FontWeight.w700
                        : FontWeight.normal,
                    color: controller.pageSize == size
                        ? accent
                        : colors.textSecondary,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(width: 4),
          IconButton(
            iconSize: 18,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
            icon: const Icon(Icons.chevron_left),
            onPressed: page > 0 ? () => controller.setPage(page - 1) : null,
          ),
          IconButton(
            iconSize: 18,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
            icon: const Icon(Icons.chevron_right),
            onPressed: page < totalPages - 1
                ? () => controller.setPage(page + 1)
                : null,
          ),
        ],
      ),
    );
  }
}

class WatchlistRow extends StatelessWidget {
  const WatchlistRow({
    super.key,
    required this.stock,
    required this.selected,
    required this.showActions,
    required this.depthExpanded,
    required this.enableHover,
    this.actionsEnabled = true,
    this.derivativeOnly = false,
    this.showFnoBadge = false,
    this.showRemove = true,
    required this.onHover,
    required this.onTap,
    required this.onBuy,
    required this.onSell,
    required this.onFundamentals,
    this.onOpenFno,
    this.onAddToWatchlist,
    required this.onRemove,
  });

  final WatchlistStock stock;
  final bool selected;
  final bool showActions;
  final bool depthExpanded;
  final bool enableHover;
  final bool actionsEnabled;
  final bool derivativeOnly;
  final bool showFnoBadge;
  final bool showRemove;
  final ValueChanged<bool> onHover;
  final VoidCallback onTap;
  final VoidCallback onBuy;
  final VoidCallback onSell;
  final VoidCallback onFundamentals;
  final VoidCallback? onOpenFno;
  final VoidCallback? onAddToWatchlist;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final priceColor = stock.isNegative
        ? colors.marketNegativeIndicator
        : stock.isPositive
            ? colors.marketPositiveIndicator
            : colors.textPrimary;
    final fmt = NumberFormat('#,##0.00');
    final isFnoOptions = stock.kind == PaperWatchlistRowKind.fnoOptions;

    final row = Material(
      color: selected || depthExpanded
          ? ModuleColors.market.withValues(alpha: 0.08)
          : colors.surface,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            stock.displayLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                Theme.of(context).textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                          ),
                        ),
                        if (showFnoBadge) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  ModuleColors.market.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: Text(
                              'F&O',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                    color: ModuleColors.market,
                                  ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      stock.exchange,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colors.textSecondary,
                          ),
                    ),
                  ],
                ),
              ),
              if (showRemove && actionsEnabled && enableHover)
                SizedBox(
                  width: 144,
                  child: AnimatedOpacity(
                    opacity: showActions ? 1 : 0,
                    duration: const Duration(milliseconds: 160),
                    curve: Curves.easeOut,
                    child: IgnorePointer(
                      ignoring: !showActions,
                      child: WatchlistActionToolbar(
                        symbol: stock.symbol,
                        onBuy: onBuy,
                        onSell: onSell,
                        onFundamentals: onFundamentals,
                        onOpenFno: onOpenFno,
                        onAddToWatchlist: onAddToWatchlist,
                        derivativeOnly: derivativeOnly,
                        showBuySell: !isFnoOptions,
                      ),
                    ),
                  ),
                )
              else if (actionsEnabled && showActions) ...[
                WatchlistActionToolbar(
                  symbol: stock.symbol,
                  onBuy: onBuy,
                  onSell: onSell,
                  onFundamentals: onFundamentals,
                  onOpenFno: onOpenFno,
                  onAddToWatchlist: onAddToWatchlist,
                  derivativeOnly: derivativeOnly,
                  showBuySell: !isFnoOptions,
                ),
                const SizedBox(width: 8),
              ],
              if (!isFnoOptions)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          stock.ltp > 0 ? fmt.format(stock.ltp) : '—',
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: priceColor,
                                    fontWeight: FontWeight.w600,
                                  ),
                        ),
                        if (stock.ltp > 0) ...[
                          const SizedBox(width: 4),
                          Icon(
                            stock.isNegative
                                ? Icons.arrow_drop_down
                                : Icons.arrow_drop_up,
                            size: 18,
                            color: priceColor,
                          ),
                        ],
                      ],
                    ),
                    Text(
                      stock.ltp > 0 && !stock.changeUnavailable
                          ? '${fmt.format(stock.change)} (${stock.changePercent.toStringAsFixed(2)}%)'
                          : stock.ltp > 0
                              ? '—'
                              : '',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: priceColor,
                          ),
                    ),
                  ],
                ),
              if (showRemove && actionsEnabled && enableHover)
                SizedBox(
                  width: 28,
                  child: AnimatedOpacity(
                    opacity: showActions ? 1 : 0,
                    duration: const Duration(milliseconds: 160),
                    curve: Curves.easeOut,
                    child: IgnorePointer(
                      ignoring: !showActions,
                      child: IconButton(
                        tooltip: 'Remove',
                        iconSize: 18,
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        onPressed: onRemove,
                        icon: Icon(Icons.close, color: colors.textSecondary),
                      ),
                    ),
                  ),
                )
              else if (showRemove && actionsEnabled && showActions)
                IconButton(
                  tooltip: 'Remove',
                  iconSize: 18,
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 28, minHeight: 28),
                  onPressed: onRemove,
                  icon: Icon(Icons.close, color: colors.textSecondary),
                ),
            ],
          ),
        ),
      ),
    );

    if (!enableHover) return row;
    return MouseRegion(
      onEnter: (_) => onHover(true),
      onExit: (_) => onHover(false),
      child: row,
    );
  }
}

class WatchlistActionToolbar extends StatelessWidget {
  const WatchlistActionToolbar({
    super.key,
    required this.symbol,
    required this.onBuy,
    required this.onSell,
    required this.onFundamentals,
    this.onOpenFno,
    this.onAddToWatchlist,
    this.derivativeOnly = false,
    this.showBuySell = true,
  });

  final String symbol;
  final VoidCallback onBuy;
  final VoidCallback onSell;
  final VoidCallback onFundamentals;
  final VoidCallback? onOpenFno;
  final VoidCallback? onAddToWatchlist;
  final bool derivativeOnly;
  final bool showBuySell;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showBuySell) ...[
          WatchlistSq(
            label: 'B',
            bg: _watchlistAccent(context),
            onTap: onBuy,
          ),
          const SizedBox(width: 4),
          WatchlistSq(
            label: 'S',
            bg: colors.marketNegativeIndicator,
            onTap: onSell,
          ),
        ],
        if (derivativeOnly) ...[
          if (onOpenFno != null) ...[
            if (showBuySell) const SizedBox(width: 2),
            // Redirect to standalone F&O page in the same slot as Equity's FA icon.
            IconButton(
              tooltip: 'Open F&O page',
              iconSize: 18,
              visualDensity: VisualDensity.compact,
              onPressed: onOpenFno,
              icon: Icon(
                Icons.open_in_new,
                color: _watchlistAccent(context),
              ),
            ),
          ],
          const SizedBox(width: 2),
          MarketWatchlistStar(
            symbol: symbol,
            onTap: onAddToWatchlist,
          ),
        ] else ...[
          const SizedBox(width: 2),
          IconButton(
            tooltip: 'Fundamental analysis',
            iconSize: 18,
            visualDensity: VisualDensity.compact,
            onPressed: onFundamentals,
            icon: Icon(
              Icons.analytics_outlined,
              color: _watchlistAccent(context),
            ),
          ),
          const SizedBox(width: 2),
          MarketWatchlistStar(
            symbol: symbol,
            onTap: onAddToWatchlist,
          ),
        ],
      ],
    );
  }
}

class WatchlistDepthExpandPanel extends StatelessWidget {
  const WatchlistDepthExpandPanel({
    super.key,
    required this.loading,
    required this.quote,
  });

  final bool loading;
  final QuoteDetail? quote;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fmt = NumberFormat('#,##0.00');

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      decoration: BoxDecoration(
        color: colors.scaffoldBackground,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.divider),
      ),
      child: loading
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: ModuleColors.market,
                  ),
                ),
              ),
            )
          : quote == null
              ? Text(
                  'Unable to load quote',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.textSecondary,
                      ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Market depth',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 8),
                    WatchlistDepthPressureBar(quote: quote!),
                    const SizedBox(height: 8),
                    WatchlistDepthTable(quote: quote!, fmt: fmt),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Divider(height: 1, color: colors.divider),
                    ),
                    _WatchlistStatGrid(
                      rows: [
                        [
                          WatchlistStat(
                            label: 'LTP',
                            value:
                                quote!.ltp > 0 ? fmt.format(quote!.ltp) : '—',
                          ),
                          WatchlistStat(
                            label: 'Change',
                            value: quote!.ltp > 0
                                ? '${quote!.change >= 0 ? '+' : ''}${fmt.format(quote!.change)}'
                                : '—',
                            valueColor: quote!.ltp > 0
                                ? (quote!.isPositive
                                    ? colors.marketPositiveIndicator
                                    : quote!.isNegative
                                        ? colors.marketNegativeIndicator
                                        : null)
                                : null,
                          ),
                          WatchlistStat(
                            label: 'Change %',
                            value: quote!.ltp > 0
                                ? '${quote!.changePercent >= 0 ? '+' : ''}${quote!.changePercent.toStringAsFixed(2)}%'
                                : '—',
                            valueColor: quote!.ltp > 0
                                ? (quote!.isPositive
                                    ? colors.marketPositiveIndicator
                                    : quote!.isNegative
                                        ? colors.marketNegativeIndicator
                                        : null)
                                : null,
                          ),
                        ],
                        [
                          WatchlistStat(
                            label: 'Open',
                            value: quote!.open != null
                                ? fmt.format(quote!.open)
                                : '—',
                          ),
                          WatchlistStat(
                            label: 'High',
                            value: quote!.high != null
                                ? fmt.format(quote!.high)
                                : '—',
                          ),
                          WatchlistStat(
                            label: 'Low',
                            value: quote!.low != null
                                ? fmt.format(quote!.low)
                                : '—',
                          ),
                        ],
                        [
                          WatchlistStat(
                            label: 'Prev close',
                            value: quote!.previousClose != null
                                ? fmt.format(quote!.previousClose)
                                : '—',
                          ),
                          WatchlistStat(
                            label: 'Vol traded',
                            value: quote!.volume != null && quote!.volume! > 0
                                ? NumberFormat.compact().format(quote!.volume)
                                : '—',
                          ),
                          WatchlistStat(
                            label: 'Exchange',
                            value: quote!.exchange.isNotEmpty
                                ? quote!.exchange
                                : '—',
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    WatchlistLtpRangeBar(
                      low: quote!.low,
                      high: quote!.high,
                      ltp: quote!.ltp,
                      fmt: fmt,
                    ),
                  ],
                ),
    );
  }
}

class _WatchlistStatGrid extends StatelessWidget {
  const _WatchlistStatGrid({required this.rows});

  final List<List<Widget>> rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          Row(
            children: [
              for (var j = 0; j < rows[i].length; j++) ...[
                if (j > 0) const SizedBox(width: 12),
                Expanded(child: rows[i][j]),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class WatchlistStat extends StatelessWidget {
  const WatchlistStat({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: colors.textSecondary,
              ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: valueColor,
              ),
        ),
      ],
    );
  }
}

/// Bid vs ask book pressure (qty / orders) as a proportional bar.
class WatchlistDepthPressureBar extends StatelessWidget {
  const WatchlistDepthPressureBar({super.key, required this.quote});

  final QuoteDetail quote;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final buyQty = quote.totalBuyQty;
    final sellQty = quote.totalSellQty;
    final buyOrders = quote.totalBuyOrders;
    final sellOrders = quote.totalSellOrders;
    final totalQty = buyQty + sellQty;
    final buyFrac = totalQty > 0 ? buyQty / totalQty : 0.5;

    final hasOrders = buyOrders > 0 || sellOrders > 0;
    final meta = hasOrders
        ? 'Buy $buyQty ($buyOrders ord) · Sell $sellQty ($sellOrders ord)'
        : 'Buy $buyQty · Sell $sellQty';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'Book',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colors.textSecondary,
                  ),
            ),
            const Spacer(),
            Flexible(
              child: Text(
                meta,
                textAlign: TextAlign.end,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colors.textSecondary,
                    ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: SizedBox(
            height: 6,
            child: Row(
              children: [
                Expanded(
                  flex: (buyFrac * 1000).round().clamp(1, 999),
                  child: ColoredBox(color: colors.marketPositiveIndicator),
                ),
                Expanded(
                  flex: ((1 - buyFrac) * 1000).round().clamp(1, 999),
                  child: ColoredBox(color: colors.marketNegativeIndicator),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Day range: Low ──●── High with LTP as the marker.
class WatchlistLtpRangeBar extends StatelessWidget {
  const WatchlistLtpRangeBar({
    super.key,
    required this.low,
    required this.high,
    required this.ltp,
    required this.fmt,
  });

  final double? low;
  final double? high;
  final double ltp;
  final NumberFormat fmt;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final lo = low;
    final hi = high;
    final hasRange = lo != null && hi != null && hi > lo && ltp > 0;
    final t = hasRange ? ((ltp - lo) / (hi - lo)).clamp(0.0, 1.0) : 0.5;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'Day range',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colors.textSecondary,
                  ),
            ),
            const Spacer(),
            Text(
              hasRange ? 'LTP ${fmt.format(ltp)}' : 'Range unavailable',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            final markerX = hasRange ? t * w : w * 0.5;
            return SizedBox(
              height: 18,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 7,
                    child: Container(
                      height: 4,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(2),
                        gradient: LinearGradient(
                          colors: [
                            colors.marketPositiveIndicator.withValues(
                              alpha: 0.35,
                            ),
                            ModuleColors.market.withValues(alpha: 0.55),
                            colors.marketNegativeIndicator.withValues(
                              alpha: 0.35,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: (markerX - 6).clamp(0.0, w - 12),
                    top: 2,
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: ModuleColors.market,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: colors.actionPrimaryFg.withValues(alpha: 0.35),
                          width: 1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: ModuleColors.market.withValues(
                              alpha: 0.35,
                            ),
                            blurRadius: 4,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Text(
              'Min ${lo != null ? fmt.format(lo) : '—'}',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colors.textSecondary,
                  ),
            ),
            const Spacer(),
            Text(
              'Max ${hi != null ? fmt.format(hi) : '—'}',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colors.textSecondary,
                  ),
            ),
          ],
        ),
      ],
    );
  }
}

class WatchlistDepthTable extends StatelessWidget {
  const WatchlistDepthTable({
    super.key,
    required this.quote,
    required this.fmt,
  });

  final QuoteDetail quote;
  final NumberFormat fmt;
  static const _rowCount = 5;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final rows = _rowCount;
    var maxQty = 1;
    for (final e in quote.buyDepth) {
      if (e.quantity > maxQty) maxQty = e.quantity;
    }
    for (final e in quote.sellDepth) {
      if (e.quantity > maxQty) maxQty = e.quantity;
    }

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Bid qty',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colors.textSecondary,
                    ),
              ),
            ),
            Expanded(
              child: Text(
                'Bid',
                textAlign: TextAlign.end,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colors.marketPositiveIndicator,
                    ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Ask',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colors.marketNegativeIndicator,
                    ),
              ),
            ),
            Expanded(
              child: Text(
                'Ask qty',
                textAlign: TextAlign.end,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colors.textSecondary,
                    ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        for (var i = 0; i < rows; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Expanded(
                  child: _DepthQtyCell(
                    quantity: i < quote.buyDepth.length
                        ? quote.buyDepth[i].quantity
                        : 0,
                    orders: i < quote.buyDepth.length
                        ? quote.buyDepth[i].orders
                        : null,
                    maxQuantity: maxQty,
                    barColor: colors.marketPositiveIndicator,
                    alignEnd: false,
                  ),
                ),
                Expanded(
                  child: Text(
                    i < quote.buyDepth.length
                        ? fmt.format(quote.buyDepth[i].price)
                        : fmt.format(0),
                    textAlign: TextAlign.end,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.marketPositiveIndicator,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    i < quote.sellDepth.length
                        ? fmt.format(quote.sellDepth[i].price)
                        : fmt.format(0),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.marketNegativeIndicator,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
                Expanded(
                  child: _DepthQtyCell(
                    quantity: i < quote.sellDepth.length
                        ? quote.sellDepth[i].quantity
                        : 0,
                    orders: i < quote.sellDepth.length
                        ? quote.sellDepth[i].orders
                        : null,
                    maxQuantity: maxQty,
                    barColor: colors.marketNegativeIndicator,
                    alignEnd: true,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _DepthQtyCell extends StatelessWidget {
  const _DepthQtyCell({
    required this.quantity,
    required this.orders,
    required this.maxQuantity,
    required this.barColor,
    required this.alignEnd,
  });

  final int quantity;
  final int? orders;
  final int maxQuantity;
  final Color barColor;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final frac =
        maxQuantity > 0 ? (quantity / maxQuantity).clamp(0.0, 1.0) : 0.0;
    final label =
        orders != null && orders! > 0 ? '$quantity ($orders)' : '$quantity';

    return SizedBox(
      height: 20,
      child: Stack(
        children: [
          Positioned.fill(
            child: FractionallySizedBox(
              alignment:
                  alignEnd ? Alignment.centerRight : Alignment.centerLeft,
              widthFactor: frac,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: barColor.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
          Align(
            alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

class WatchlistSq extends StatelessWidget {
  const WatchlistSq({
    super.key,
    required this.label,
    required this.bg,
    required this.onTap,
  });

  final String label;
  final Color bg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          width: 28,
          height: 28,
          child: Center(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: context.colors.actionPrimaryFg,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
        ),
      ),
    );
  }
}

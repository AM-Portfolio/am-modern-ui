import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../../core/theme/color_extensions.dart';
import 'advanced_holding_row.dart';

/// Table layout for [AdvancedHoldingsTemplate].
class AdvancedHoldingsTable extends StatelessWidget {
  const AdvancedHoldingsTable({
    required this.holdings,
    required this.accent,
    required this.onSort,
    super.key,
    this.sortColumnIndex,
    this.sortAscending = true,
    this.onRowTap,
    this.onSymbolTap,
    this.showCostColumns = true,
    this.showSectorColumn = true,
    this.showGroupWeightColumn = false,
    this.groupAccentColor,
  });

  final List<AdvancedHoldingRow> holdings;
  final int? sortColumnIndex;
  final bool sortAscending;
  final Color accent;
  final void Function(int columnIndex, bool ascending) onSort;
  final ValueChanged<AdvancedHoldingRow>? onRowTap;
  final ValueChanged<String>? onSymbolTap;
  final bool showCostColumns;
  final bool showSectorColumn;
  final bool showGroupWeightColumn;
  final Color? groupAccentColor;

  @override
  Widget build(BuildContext context) {
    // Fade only — slideY left a persistent blank band under the header.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(context),
        const Divider(height: 1),
        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.zero,
            itemCount: holdings.length,
            itemBuilder: (context, index) =>
                _buildRow(context, holdings[index], index),
          ),
        ),
      ],
    ).animate().fadeIn(duration: 300.ms);
  }

  Widget _buildHeader(BuildContext context) => Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 16,
          vertical: showGroupWeightColumn ? 9 : 12,
        ),
        child: Row(
          children: [
            _headerCell(context, 'Symbol', 2, 0),
            _headerCell(context, 'Company', 2, 1),
            if (showSectorColumn) _headerCell(context, 'Sector', 1, 2),
            _headerCell(context, 'Qty', 1, 3, isNumeric: true),
            if (showCostColumns)
              _headerCell(context, 'Avg Price', 1, 4, isNumeric: true),
            _headerCell(context, 'LTP', 1, 5, isNumeric: true),
            _headerCell(context, 'Value', 1, 6, isNumeric: true),
            if (showCostColumns) ...[
              _headerCell(context, 'P&L', 1, 7, isNumeric: true),
              _headerCell(context, 'P&L %', 1, 8, isNumeric: true),
            ],
            _headerCell(context, '1D %', 1, 9, isNumeric: true),
            if (showGroupWeightColumn)
              _headerCell(context, '% GRP', 1, 11, isNumeric: true),
            _headerCell(
              context,
              showGroupWeightColumn ? '% PF' : 'Weight',
              1,
              10,
              isNumeric: true,
            ),
          ],
        ),
      );

  Widget _headerCell(
    BuildContext context,
    String label,
    int flex,
    int columnIndex, {
    bool isNumeric = false,
  }) {
    final isSorted = sortColumnIndex == columnIndex;
    final theme = Theme.of(context);
    return Expanded(
      flex: flex,
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: () => onSort(columnIndex, isSorted ? !sortAscending : true),
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
          child: Row(
            mainAxisAlignment:
                isNumeric ? MainAxisAlignment.end : MainAxisAlignment.start,
            children: [
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: isSorted
                        ? accent
                        : theme.colorScheme.onSurface.withValues(alpha: 0.8),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isSorted) ...[
                const SizedBox(width: 2),
                Icon(
                  sortAscending ? Icons.arrow_upward : Icons.arrow_downward,
                  size: 14,
                  color: accent,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRow(
    BuildContext context,
    AdvancedHoldingRow holding,
    int index,
  ) {
    final isPositive = holding.isProfit;
    final theme = Theme.of(context);

    return InkWell(
      onTap: onRowTap != null ? () => onRowTap!(holding) : null,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: 16,
          vertical: showGroupWeightColumn ? 6 : 12,
        ),
        decoration: BoxDecoration(
          color: index.isEven
              ? theme.colorScheme.surface
              : theme.colorScheme.surfaceContainerHighest
                  .withValues(alpha: 0.3),
          border: Border(
            bottom: BorderSide(
              color: theme.dividerColor.withValues(alpha: 0.5),
            ),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: InkWell(
                onTap: onSymbolTap != null
                    ? () => onSymbolTap!(holding.displaySymbol)
                    : null,
                child: _symbolCell(context, holding),
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                holding.hasDistinctCompanyName
                    ? holding.displayCompanyName
                    : '—',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13),
              ),
            ),
            if (showSectorColumn)
              Expanded(
                child: Text(
                  holding.displaySector,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            Expanded(
              child: Text(
                holding.displayQuantity,
                textAlign: TextAlign.right,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13),
              ),
            ),
            if (showCostColumns)
              Expanded(
                child: Text(
                  holding.displayAvgPrice,
                  textAlign: TextAlign.right,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            Expanded(
              child: Text(
                holding.displayCurrentPrice,
                textAlign: TextAlign.right,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13),
              ),
            ),
            Expanded(
              child: Text(
                holding.displayCurrentValue,
                textAlign: TextAlign.right,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13),
              ),
            ),
            if (showCostColumns) ...[
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child:
                      _pnlCell(context, holding.displayProfitLoss, isPositive),
                ),
              ),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: _pnlPctCell(
                    context,
                    holding.displayProfitLossPercentage,
                    isPositive,
                  ),
                ),
              ),
            ],
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: holding.hasTodayChange
                    ? _pnlPctCell(
                        context,
                        holding.displayTodayChangePercentage,
                        holding.isTodayUp,
                      )
                    : Text(
                        holding.displayTodayChangePercentage,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.45),
                        ),
                      ),
              ),
            ),
            if (showGroupWeightColumn)
              Expanded(
                child: _groupWeightCell(context, holding),
              ),
            Expanded(
              child: Text(
                holding.displayWeight,
                textAlign: TextAlign.right,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _groupWeightCell(BuildContext context, AdvancedHoldingRow holding) {
    final tint = groupAccentColor ?? accent;
    final pct = (holding.groupWeight ?? 0).clamp(0.0, 100.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          holding.displayGroupWeight,
          textAlign: TextAlign.right,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: tint,
          ),
        ),
        const SizedBox(height: 3),
        SizedBox(
          width: 44,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: (pct / 100).clamp(0.0, 1.0),
              minHeight: 3,
              backgroundColor: tint.withValues(alpha: 0.14),
              color: tint,
            ),
          ),
        ),
      ],
    );
  }

  Widget _symbolCell(BuildContext context, AdvancedHoldingRow holding) {
    final badgeSize = showGroupWeightColumn ? 26.0 : 32.0;
    return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: badgeSize,
            height: badgeSize,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  accent.withValues(alpha: 0.8),
                  accent.withValues(alpha: 0.4),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Center(
              child: Text(
                holding.displaySymbol.length >= 2
                    ? holding.displaySymbol.substring(0, 2).toUpperCase()
                    : '•',
                style: TextStyle(
                  color: context.colors.actionPrimaryFg,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  holding.displaySymbol,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                  overflow: TextOverflow.ellipsis,
                ),
                if (holding.showAssetClassChip)
                  Text(
                    holding.displayAssetClass,
                    style: TextStyle(
                      fontSize: 10,
                      color: accent.withValues(alpha: 0.9),
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
        ],
      );
  }

  Widget _pnlCell(BuildContext context, String value, bool isPositive) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isPositive ? Icons.trending_up : Icons.trending_down,
            size: 14,
            color: isPositive ? context.marketPositive : context.marketNegative,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isPositive
                    ? context.marketPositive
                    : context.marketNegative,
              ),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          ),
        ],
      );

  Widget _pnlPctCell(BuildContext context, String value, bool isPositive) {
    final color = isPositive ? context.marketPositive : context.marketNegative;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        value,
        style: TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 11,
          color: color,
        ),
      ),
    );
  }
}

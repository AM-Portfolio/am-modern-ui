import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../journal_providers.dart';
import '../../journal/utils/journal_this_trade.dart';
import '../../models/trade_holding_view_model.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:am_common/am_common.dart';

class TradeHoldingsAdvancedTemplate extends ConsumerStatefulWidget {
  const TradeHoldingsAdvancedTemplate({
    required this.holdings,
    required this.isLoading,
    super.key,
    this.errorMessage,
    this.onHoldingSelected,
    this.onSymbolTap,
    this.onRefresh,
    this.itemsPerPage = 20,
    this.accentColor,
    this.priceFreshnessLabel,
    this.embedded = false,
    this.listFooter,
  });

  final List<TradeHoldingViewModel> holdings;
  final bool isLoading;
  final String? errorMessage;
  final Function(TradeHoldingViewModel)? onHoldingSelected;
  final Function(String symbol)? onSymbolTap;
  final VoidCallback? onRefresh;
  final int itemsPerPage;
  final Color? accentColor;
  /// Collection-level Live / As-of label from portfolio holdings (Phase F).
  final String? priceFreshnessLabel;
  /// Portfolio Holdings embed: view-only (no expand / edit).
  final bool embedded;

  /// Appended after pagination inside the holdings scroll (e.g. News).
  final Widget? listFooter;

  @override
  ConsumerState<TradeHoldingsAdvancedTemplate> createState() =>
      _TradeHoldingsAdvancedTemplateState();
}

class _TradeHoldingsAdvancedTemplateState
    extends ConsumerState<TradeHoldingsAdvancedTemplate>
    with TickerProviderStateMixin {
  int _currentPage = 0;
  int? _sortColumnIndex;
  bool _sortAscending = true;
  List<TradeHoldingViewModel> _sortedHoldings = [];
  late AnimationController _refreshController;
  late final ScrollController _hScroll;
  String _viewMode = 'table';
  String _filterStatus = 'all';
  String _searchQuery = '';

  /// Room for Entry / Current / Value / P&L without the amounts colliding.
  static const double _minTableWidth = 1340;
  static const EdgeInsets _cellPad = EdgeInsets.symmetric(horizontal: 8);

  Color get _accent =>
      widget.accentColor ??
      ModuleColorProvider.maybeOf(context) ??
      ModuleColors.trade;

  @override
  void initState() {
    super.initState();
    _sortedHoldings = List.from(widget.holdings);
    _refreshController = AnimationController(duration: const Duration(milliseconds: 1500), vsync: this);
    _hScroll = ScrollController();
  }

  @override
  void dispose() {
    _hScroll.dispose();
    _refreshController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(TradeHoldingsAdvancedTemplate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.holdings != oldWidget.holdings) {
      _sortedHoldings = List.from(widget.holdings);
      if (_sortColumnIndex != null) {
        _sort(_sortColumnIndex!, _sortAscending);
      }
    }
  }

  int get _totalPages => (_filteredHoldings.length / widget.itemsPerPage).ceil();

  List<TradeHoldingViewModel> get _filteredHoldings => _sortedHoldings.where((holding) {
    if (_filterStatus == 'profit' && !holding.isProfit) return false;
    if (_filterStatus == 'loss' && holding.isProfit) return false;
    
    if (_searchQuery.isNotEmpty) {
      final query = _searchQuery.toLowerCase();
      if (!holding.displaySymbol.toLowerCase().contains(query) &&
          !holding.displayCompanyName.toLowerCase().contains(query)) {
        return false;
      }
    }
    return true;
  }).toList();

  List<TradeHoldingViewModel> get _paginatedHoldings {
    final startIndex = _currentPage * widget.itemsPerPage;
    final endIndex = (startIndex + widget.itemsPerPage).clamp(0, _filteredHoldings.length);
    return _filteredHoldings.sublist(startIndex, endIndex);
  }

  void _sort(int columnIndex, bool ascending) {
    setState(() {
      _sortColumnIndex = columnIndex;
      _sortAscending = ascending;

      _sortedHoldings.sort((a, b) {
        int result;
        switch (columnIndex) {
          case 0: // Symbol
            result = a.displaySymbol.compareTo(b.displaySymbol);
            break;
          case 1: // Company
            result = a.displayCompanyName.compareTo(b.displayCompanyName);
            break;
          case 2: // Status
            result = a.displayStatus.compareTo(b.displayStatus);
            break;
          case 3: // Quantity
            result = (a.quantity ?? 0).compareTo(b.quantity ?? 0);
            break;
          case 4: // Entry Price
            result = (a.entryPrice ?? 0).compareTo(b.entryPrice ?? 0);
            break;
          case 5: // Current Price
            result = (a.currentPrice ?? 0).compareTo(b.currentPrice ?? 0);
            break;
          case 6: // Current Value
            result = (a.currentValue ?? 0).compareTo(b.currentValue ?? 0);
            break;
          case 7: // P&L
            result = (a.profitLoss ?? 0).compareTo(b.profitLoss ?? 0);
            break;
          case 8: // P&L %
            result = (a.profitLossPercentage ?? 0).compareTo(b.profitLossPercentage ?? 0);
            break;
          case 9: // R:R Ratio
            result = (a.riskRewardRatio ?? 0).compareTo(b.riskRewardRatio ?? 0);
            break;
          case 10: // 1D P&L
            result = (a.todayProfitLoss ?? 0).compareTo(b.todayProfitLoss ?? 0);
            break;
          default:
            result = 0;
        }
        return ascending ? result : -result;
      });
    });
  }

  void _goToPage(int page) {
    setState(() {
      _currentPage = page.clamp(0, (_totalPages - 1).clamp(0, _totalPages));
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (widget.errorMessage != null) {
      return _buildErrorState();
    }

    if (widget.holdings.isEmpty) {
      return _buildEmptyState();
    }

    return Column(
      children: [
        // Header with Controls
        _buildControlsHeader(),
        const SizedBox(height: 8),
        // Main content (rows + pagination + optional footer scroll together)
        Expanded(child: _viewMode == 'table' ? _buildAdvancedTableView() : _buildAdvancedCardView()),
      ],
    );
  }

  Widget _buildErrorState() => Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.error_outline,
          size: 48,
          color: context.statusError,
        ).animate().shake(hz: 2, offset: const Offset(4, 0)).fadeIn(duration: 300.ms),
        const SizedBox(height: 16),
        Text(
          widget.errorMessage!,
          style: TextStyle(color: context.statusError, fontSize: 14),
          textAlign: TextAlign.center,
        ),
        if (widget.onRefresh != null) ...[
          const SizedBox(height: AppSpacing.md),
          AppButton(
            text: 'Retry',
            icon: Icons.refresh_rounded,
            type: AppButtonType.primary,
            backgroundColor: _accent,
            textColor: context.colors.actionPrimaryFg,
            height: 40,
            onPressed: () {
              _refreshController.forward(from: 0);
              widget.onRefresh?.call();
            },
          ),
        ],
      ],
    ),
  );

  Widget _buildEmptyState() {
    final colors = context.colors;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.inbox_outlined,
            size: 64,
            color: colors.textTertiary,
          ).animate().fadeIn(duration: 600.ms).scale(begin: const Offset(0.8, 0.8)),
          const SizedBox(height: AppSpacing.md),
          Text(
            'No holdings found',
            style: context.text.sectionTitle(compact: true).copyWith(
                  color: colors.textSecondary,
                ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Your holdings will appear here',
            style: context.text.caption().copyWith(color: colors.textTertiary),
          ),
        ],
      ),
    );
  }

  Widget _buildControlsHeader() {
    final colors = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.divider)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          // Filter Pills with View Mode Toggle integrated
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _buildFilterPill('all', 'All', _accent),
                  _buildFilterPill('profit', 'Profit', context.marketPositive),
                  _buildFilterPill('loss', 'Loss', context.marketNegative),
                  const SizedBox(width: 4),
                  Container(
                    decoration: BoxDecoration(
                      color: context.isDark
                          ? colors.cardSurface.withValues(alpha: 0.7)
                          : _accent.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _accent.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildViewModeButton('table', Icons.table_chart, 'Table'),
                        _buildViewModeButton('card', Icons.dashboard, 'Card'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 240, minWidth: 96),
              child: SizedBox(
                height: 36,
                child: TextField(
                  onChanged: (value) => setState(() {
                    _searchQuery = value;
                    _currentPage = 0; // Reset pagination on search
                  }),
                  decoration: InputDecoration(
                    hintText: 'Search symbol or company...',
                    hintStyle: context.text.caption().copyWith(
                          color: colors.textTertiary,
                        ),
                    prefixIcon: Icon(
                      Icons.search,
                      size: 16,
                      color: colors.textTertiary,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: 0,
                      horizontal: 16,
                    ),
                    filled: true,
                    fillColor: colors.cardSurface.withValues(alpha: 0.65),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: colors.border, width: 1),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: colors.border, width: 1),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: _accent, width: 1.5),
                    ),
                  ),
                  style: context.text.caption().copyWith(
                        color: colors.textPrimary,
                      ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 240, minWidth: 96),
            child: SizedBox(
              height: 36,
              child: TextField(
            onChanged: (value) => setState(() {
              _searchQuery = value;
              _currentPage = 0; // Reset pagination on search
            }),
            decoration: InputDecoration(
              hintText: 'Search symbol or company...',
              hintStyle: TextStyle(fontSize: 13, color: Colors.grey.withOpacity(0.6)),
              prefixIcon: Icon(Icons.search, size: 16, color: Colors.grey.withOpacity(0.6)),
              contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
              filled: true,
              fillColor: Colors.grey.withOpacity(0.08),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: Colors.grey.withOpacity(0.2), width: 1),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: Colors.grey.withOpacity(0.2), width: 1),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: _accent, width: 1.5),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            onPressed: () {
              _refreshController.forward(from: 0);
              widget.onRefresh?.call();
            },
            icon: RotationTransition(
              turns: _refreshController,
              child: Icon(Icons.refresh, color: colors.textSecondary),
            ),
            tooltip: 'Refresh',
          ),
        ],
      ),
    );
  }

  Widget _buildViewModeButton(String mode, IconData icon, String label) {
    final colors = context.colors;
    final selected = _viewMode == mode;
    final isDark = context.isDark;
    return InkWell(
      onTap: () => setState(() => _viewMode = mode),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? _accent.withValues(alpha: isDark ? 0.28 : 0.15)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: selected
              ? Border.all(color: _accent.withValues(alpha: 0.55))
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? _accent : colors.textSecondary,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: selected ? _accent : colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterPill(String value, String label, Color? color) {
    final colors = context.colors;
    final selected = _filterStatus == value;
    final accent = color ?? _accent;
    final isDark = context.isDark;
    return InkWell(
      onTap: () => setState(() => _filterStatus = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          // Never use solid white / grey.shade100 — reads as broken chrome on
          // dark trade surfaces even when ThemeData.brightness is light.
          color: selected
              ? accent.withValues(alpha: isDark ? 0.22 : 0.15)
              : colors.cardSurface.withValues(alpha: isDark ? 0.55 : 0.75),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? accent : colors.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: selected ? accent : colors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildAdvancedTableView() {
    final rowCount = _paginatedHoldings.length;
    final showEntryPrice = widget.holdings.any((holding) => (holding.entryPrice ?? 0) > 0);
    // rows + pagination + optional news footer
    final trailing = 1 + (widget.listFooter != null ? 1 : 0);
    return LayoutBuilder(
      builder: (context, constraints) {
        final tableWidth = constraints.maxWidth < _minTableWidth
            ? _minTableWidth
            : constraints.maxWidth;
        return Scrollbar(
          controller: _hScroll,
          thumbVisibility: tableWidth > constraints.maxWidth,
          notificationPredicate: (n) => n.metrics.axis == Axis.horizontal,
          child: SingleChildScrollView(
            controller: _hScroll,
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: tableWidth,
              height: constraints.maxHeight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildCustomTableHeader(showEntryPrice),
                  const Divider(height: 1),
                  Expanded(
                    child: ListView.builder(
                      itemCount: rowCount + trailing,
                      itemBuilder: (context, index) {
                        if (index < rowCount) {
                          return _buildCustomTableRow(
                            _paginatedHoldings[index],
                            index,
                            showEntryPrice,
                          );
                        }
                        if (index == rowCount) {
                          return _buildFooter();
                        }
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                          child: widget.listFooter!,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ).animate().fadeIn(duration: 300.ms).slideY(begin: 0.05, end: 0);
  }

  Widget _tableCell({
    required int flex,
    required Widget child,
    bool numeric = false,
  }) {
    return Expanded(
      flex: flex,
      child: Padding(
        padding: _cellPad,
        child: numeric
            ? Align(alignment: Alignment.centerRight, child: child)
            : child,
      ),
    );
  }

  Widget _buildCustomTableHeader(bool showEntryPrice) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Row(
      children: [
        _buildHeaderCell('Symbol', 2, 0),
        _buildHeaderCell('Company', 2, 1),
        _buildHeaderCell('Status', 1, 2),
        _buildHeaderCell('Quantity', 1, 3, isNumeric: true),
        if (showEntryPrice) _buildHeaderCell('Entry Price', 2, 4, isNumeric: true),
        _buildHeaderCell('Current Price', 2, 5, isNumeric: true),
        _buildHeaderCell('Current Value', 2, 6, isNumeric: true),
        _buildHeaderCell('1D P&L', 2, 10, isNumeric: true),
        _buildHeaderCell('Overall P&L', 2, 7, isNumeric: true),
        _buildHeaderCell('P&L %', 1, 8, isNumeric: true),
        _buildHeaderCell('R:R Ratio', 1, 9, isNumeric: true),
      ],
    ),
  );

  Widget _buildHeaderCell(String label, int flex, int columnIndex, {bool isNumeric = false}) {
    final isSorted = _sortColumnIndex == columnIndex;
    final theme = Theme.of(context);
    
    return Expanded(
      flex: flex,
      child: Padding(
        padding: _cellPad,
        child: InkWell(
          onTap: () => _sort(columnIndex, isSorted ? !_sortAscending : true),
          child: Row(
            mainAxisAlignment: isNumeric ? MainAxisAlignment.end : MainAxisAlignment.start,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 2,
                  softWrap: true,
                  textAlign: isNumeric ? TextAlign.right : TextAlign.left,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: theme.colorScheme.onSurface.withOpacity(0.8)),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isSorted)
                Icon(
                  _sortAscending ? Icons.arrow_upward : Icons.arrow_downward,
                  size: 14,
                  color: _accent,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCustomTableRow(TradeHoldingViewModel holding, int index, bool showEntryPrice) {
    final isPositive = holding.isProfit;
    final theme = Theme.of(context);

    return InkWell(
      onTap: widget.embedded || widget.onHoldingSelected == null
          ? null
          : () => widget.onHoldingSelected!(holding),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: index.isEven ? theme.colorScheme.surface : theme.colorScheme.surfaceContainerHighest.withOpacity(0.3),
          border: Border(bottom: BorderSide(color: theme.dividerColor.withOpacity(0.5))),
        ),
        child: Row(
          children: [
            _tableCell(
              flex: 2,
              child: InkWell(
                onTap: widget.onSymbolTap != null ? () => widget.onSymbolTap!(holding.displaySymbol) : null,
                child: _buildSymbolCell(holding),
              ),
            ),
            _tableCell(
              flex: 2,
              child: Text(
                holding.displayCompanyName,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: const TextStyle(fontSize: 13),
              ),
            ),
            _tableCell(
              flex: 1,
              child: Align(
                alignment: Alignment.centerLeft,
                child: _buildStatusBadge(holding.displayStatus),
              ),
            ),
            _tableCell(
              flex: 1,
              numeric: true,
              child: Text(
                holding.displayQuantity,
                textAlign: TextAlign.right,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: const TextStyle(fontSize: 13),
              ),
            ),
            if (showEntryPrice) _tableCell(
              flex: 2,
              numeric: true,
              child: Text(
                holding.displayEntryPrice,
                textAlign: TextAlign.right,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: const TextStyle(fontSize: 13),
              ),
            ),
            _tableCell(
              flex: 2,
              numeric: true,
              child: Text(
                holding.displayCurrentPrice,
                textAlign: TextAlign.right,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: const TextStyle(fontSize: 13),
              ),
            ),
            _tableCell(
              flex: 2,
              numeric: true,
              child: Text(
                holding.displayCurrentValue,
                textAlign: TextAlign.right,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: const TextStyle(fontSize: 13),
              ),
            ),
            _tableCell(
              flex: 2,
              numeric: true,
              child: _buildPnLCell(holding.displayTodayProfitLoss, holding.isTodayProfit),
            ),
            _tableCell(
              flex: 2,
              numeric: true,
              child: _buildPnLCell(holding.displayProfitLoss, isPositive),
            ),
            _tableCell(
              flex: 1,
              numeric: true,
              child: _buildPnLPercentageCell(
                holding.displayProfitLossPercentage,
                isPositive,
              ),
            ),
            _tableCell(
              flex: 1,
              numeric: true,
              child: Text(
                holding.displayRiskRewardRatio,
                textAlign: TextAlign.right,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: const TextStyle(fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSymbolCell(TradeHoldingViewModel holding) => Row(
    children: [
      Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [_accent.withValues(alpha: 0.85), _accent.withValues(alpha: 0.45)],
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
        child: Text(
          holding.displaySymbol,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    ],
  );

  Widget _buildStatusBadge(String status) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: _getStatusColor(status).withOpacity(0.1),
      borderRadius: BorderRadius.circular(4),
      border: Border.all(color: _getStatusColor(status).withOpacity(0.3)),
    ),
    child: Text(
      status,
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _getStatusColor(status)),
    ),
  );

  Widget _buildPnLCell(String value, bool isPositive) => Row(
    mainAxisAlignment: MainAxisAlignment.end,
    children: [
      Icon(
        isPositive ? Icons.trending_up : Icons.trending_down,
        size: 14,
        color: isPositive ? context.marketPositive : context.marketNegative,
      ),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          value,
          textAlign: TextAlign.right,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13,
            color: isPositive ? context.marketPositive : context.marketNegative,
          ),
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
        ),
      ),
    ],
  );

  Widget _buildPnLPercentageCell(String value, bool isPositive) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: (isPositive ? context.marketPositive : context.marketNegative).withOpacity(0.1),
      borderRadius: BorderRadius.circular(3),
    ),
    child: Text(
      value,
      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: isPositive ? context.marketPositive : context.marketNegative),
    ),
  );

  Widget _buildAdvancedCardView() => LayoutBuilder(
    builder: (context, constraints) {
      const spacing = 16.0;
      const maxCardWidth = 360.0;
      final usable = constraints.maxWidth - 24;
      var crossAxisCount = (usable / (maxCardWidth + spacing)).floor();
      if (crossAxisCount < 1) crossAxisCount = 1;
      final cardWidth =
          (usable - spacing * (crossAxisCount - 1)) / crossAxisCount;

      return ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
        children: [
          Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: [
              for (var i = 0; i < _paginatedHoldings.length; i++)
                SizedBox(
                  width: cardWidth,
                  child: _buildAdvancedHoldingCard(_paginatedHoldings[i], i),
                ),
            ],
          ),
          const SizedBox(height: 8),
          _buildFooter(),
          if (widget.listFooter != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: widget.listFooter!,
            ),
        ],
      );
    },
  ).animate().fadeIn(duration: 300.ms);

  Widget _buildAdvancedHoldingCard(TradeHoldingViewModel holding, int index) {
    final isPositive = holding.isProfit;
    final pnlColor = isPositive ? context.marketPositive : context.marketNegative;
    final theme = context.colors;
    final titleColor = context.textPrimary;
    final muted = context.textSecondary;
    final cardSurface = theme.cardSurface;
    final cardBorder = theme.border;
    final avatarLetter = holding.displaySymbol.isNotEmpty
        ? holding.displaySymbol.substring(0, 1).toUpperCase()
        : '?';
    final currentPriceColor = _accent;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: widget.embedded || widget.onHoldingSelected == null
            ? null
            : () => widget.onHoldingSelected!(holding),
        borderRadius: AppRadii.card,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          decoration: BoxDecoration(
            color: cardSurface,
            borderRadius: AppRadii.card,
            border: Border.all(
              color: cardBorder,
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: context.shadow(context.isDark ? 0.35 : 0.08),
                blurRadius: context.isDark ? 12 : 8,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.sm,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: AppComponentSizes.iconButtonSize,
                      height: AppComponentSizes.iconButtonSize,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _accent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                      ),
                      child: Text(
                        avatarLetter,
                        style: TextStyle(
                          color: _accent,
                          fontWeight: FontWeight.bold,
                          fontSize: AppTypeScale.lg,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            holding.displaySymbol,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: AppTypeScale.md,
                              color: titleColor,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (holding.hasDistinctCompanyName) ...[
                            const SizedBox(height: AppSpacing.xxs),
                            Text(
                              holding.displayCompanyName,
                              style: TextStyle(
                                color: muted,
                                fontSize: AppTypeScale.sm,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                          if (widget.priceFreshnessLabel != null &&
                              widget.priceFreshnessLabel!.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.xxs),
                            Text(
                              widget.priceFreshnessLabel!,
                              style: TextStyle(
                                color: muted,
                                fontSize: AppTypeScale.xs,
                                fontWeight: FontWeight.w500,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      holding.displayCurrentValue,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: AppTypeScale.lg,
                        color: titleColor,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Tooltip(
                      message: 'Total P&L %',
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: AppSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          color: pnlColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(AppRadii.xs),
                          border: Border.all(
                            color: pnlColor.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          holding.displayProfitLossPercentage,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: AppTypeScale.sm,
                            color: pnlColor,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, thickness: 1, color: theme.divider),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _buildQuickMetric(
                        'Entry',
                        holding.displayEntryPrice,
                        titleColor,
                      ),
                    ),
                    _buildMetricDivider(theme.divider),
                    Expanded(
                      child: _buildQuickMetric(
                        'Current',
                        holding.displayCurrentPrice,
                        currentPriceColor,
                      ),
                    ),
                    _buildMetricDivider(theme.divider),
                    Expanded(
                      child: _buildQuickMetric(
                        'Qty',
                        holding.displayQuantity,
                        titleColor,
                      ),
                    ),
                    _buildMetricDivider(theme.divider),
                    Expanded(
                      child: _buildQuickMetric(
                        'P&L',
                        holding.displayProfitLoss,
                        pnlColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ).animate().fadeIn(delay: (index * 40).ms, duration: 400.ms);
  }

  Widget _buildMetricDivider(Color color) {
    return Container(
      width: 1,
      height: AppSpacing.xl,
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
      color: color,
    );
  }

  Widget _buildQuickMetric(String label, String value, Color color) {
    final muted = context.textSecondary;
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            color: muted,
            fontSize: AppTypeScale.xs,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: AppTypeScale.sm,
            color: color,
          ),
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  Widget _buildFooter() {
    final colors = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          top: BorderSide(color: colors.divider),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Showing ${_currentPage * widget.itemsPerPage + 1}-${(_currentPage * widget.itemsPerPage + _paginatedHoldings.length).clamp(0, _filteredHoldings.length)} of ${_filteredHoldings.length} holdings',
            style: TextStyle(
              fontSize: 12,
              color: colors.textSecondary,
            ),
          ),
          if (_totalPages > 1) _buildAdvancedPaginationControls(),
        ],
      ),
    );
  }

  Widget _buildAdvancedPaginationControls() {
    final colors = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: const Icon(Icons.chevron_left),
          onPressed:
              _currentPage > 0 ? () => _goToPage(_currentPage - 1) : null,
          tooltip: 'Previous page',
          splashRadius: 20,
        ),
        const SizedBox(width: 4),
        ...List.generate(_totalPages.clamp(0, 5), (index) {
          int pageNumber;
          if (_totalPages <= 5) {
            pageNumber = index;
          } else if (_currentPage < 3) {
            pageNumber = index;
          } else if (_currentPage > _totalPages - 4) {
            pageNumber = _totalPages - 5 + index;
          } else {
            pageNumber = _currentPage - 2 + index;
          }

        if (pageNumber < 0 || pageNumber >= _totalPages) return const SizedBox.shrink();

          final isCurrentPage = pageNumber == _currentPage;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3.0),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              decoration: BoxDecoration(
                color: isCurrentPage ? _accent : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: isCurrentPage ? _accent : colors.border,
                ),
              ),
              child: InkWell(
                onTap: () => _goToPage(pageNumber),
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: Text(
                    '${pageNumber + 1}',
                    style: TextStyle(
                      fontSize: 12,
                      color: isCurrentPage
                          ? colors.actionPrimaryFg
                          : colors.textSecondary,
                      fontWeight:
                          isCurrentPage ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
        const SizedBox(width: 4),
        IconButton(
          icon: const Icon(Icons.chevron_right),
          onPressed: _currentPage < _totalPages - 1
              ? () => _goToPage(_currentPage + 1)
              : null,
          tooltip: 'Next page',
          splashRadius: 20,
        ),
      ],
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toUpperCase()) {
      case 'WIN':
      case 'CLOSED':
        return context.marketPositive;
      case 'LOSS':
        return context.marketNegative;
      case 'ACTIVE':
      case 'OPEN':
        return _accent;
      case 'BREAKEVEN':
        return context.statusWarning;
      default:
        return context.statusNeutral;
    }
  }
}

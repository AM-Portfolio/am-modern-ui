import 'package:am_common/am_common.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:am_market_ui/am_market_ui.dart';
import 'package:am_news_ui/am_news_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../providers/trade_internal_providers.dart';
import '../journal/pages/journal_web_page.dart';
import '../models/trade_holding_view_model.dart';
import '../trades/widgets/trade_detail_widgets/trade_detail_summary.dart';

/// Unified workspace combining trade list, strategy summary, chart, journal,
/// and symbol news for a selected portfolio.
class TradeUnifiedViewPage extends ConsumerStatefulWidget {
  const TradeUnifiedViewPage({this.portfolioId, super.key});

  final String? portfolioId;

  @override
  ConsumerState<TradeUnifiedViewPage> createState() =>
      _TradeUnifiedViewPageState();
}

class _TradeUnifiedViewPageState extends ConsumerState<TradeUnifiedViewPage>
    with TickerProviderStateMixin {
  late final TabController _tabController;
  String? _selectedTradeId;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this, initialIndex: 1);
  }

  @override
  void didUpdateWidget(TradeUnifiedViewPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.portfolioId != widget.portfolioId) {
      _selectedTradeId = null;
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String _newsSymbol(String raw) {
    final t = raw.trim().toUpperCase();
    if (t.isEmpty) return '';
    return t.contains(':') ? t.split(':').last : t;
  }

  String _formatSignedCurrency(double? value, String currencySymbol) {
    if (value == null) return '—';
    final absFormatted = value.abs().toStringAsFixed(2);
    return value >= 0
        ? '+$currencySymbol$absFormatted'
        : '-$currencySymbol$absFormatted';
  }

  @override
  Widget build(BuildContext context) {
    final portfolioId = widget.portfolioId;
    final colors = context.colors;
    final accent = ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade;

    if (portfolioId == null || portfolioId.isEmpty || portfolioId == 'all') {
      return Scaffold(
        backgroundColor: colors.scaffoldBackground,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.view_quilt_outlined,
                  size: 48,
                  color: colors.textTertiary,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Select a Trade Portfolio',
                  style: context.text.sectionTitle().copyWith(
                        color: colors.textPrimary,
                      ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Choose a portfolio to inspect trades, charts, and journal notes in one view.',
                  textAlign: TextAlign.center,
                  style: context.text.body().copyWith(
                        color: colors.textSecondary,
                      ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final holdingsAsync = ref.watch(tradeHoldingsStreamProvider(portfolioId));
    final currency = ref.watch(userCurrencyProvider);

    return holdingsAsync.when(
      loading: () => Scaffold(
        backgroundColor: colors.scaffoldBackground,
        body: Center(child: CircularProgressIndicator(color: accent)),
      ),
      error: (err, _) => Scaffold(
        backgroundColor: colors.scaffoldBackground,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline, size: 42, color: colors.statusError),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Unable to load trades',
                  style: context.text.sectionTitle().copyWith(
                        color: colors.textPrimary,
                      ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '$err',
                  textAlign: TextAlign.center,
                  style: context.text.caption().copyWith(
                        color: colors.textSecondary,
                      ),
                ),
                const SizedBox(height: AppSpacing.md),
                AppButton(
                  text: 'Retry',
                  icon: Icons.refresh_rounded,
                  type: AppButtonType.secondary,
                  isOutlined: true,
                  textColor: accent,
                  height: 40,
                  onPressed: () =>
                      ref.invalidate(tradeHoldingsStreamProvider(portfolioId)),
                ),
              ],
            ),
          ),
        ),
      ),
      data: (tradeHoldings) {
        final holdings = tradeHoldings.holdings;
        if (holdings.isEmpty) {
          return Scaffold(
            backgroundColor: colors.scaffoldBackground,
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.list_alt_outlined,
                      size: 48,
                      color: colors.textTertiary,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'No trades recorded yet',
                      style: context.text.sectionTitle().copyWith(
                            color: colors.textPrimary,
                          ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Add a trade in this portfolio to explore its unified view.',
                      style: context.text.body().copyWith(
                            color: colors.textSecondary,
                          ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final selectedHolding = _selectedTradeId == null
            ? holdings.first
            : holdings.cast<TradeHoldingViewModel?>().firstWhere(
                  (h) => h?.tradeId == _selectedTradeId,
                  orElse: () => holdings.first,
                )!;
        final activeSymbol = selectedHolding.symbol;
        final newsSymbol = _newsSymbol(activeSymbol);
        final onAccent =
            ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
                ? Colors.white
                : Colors.black87;
        final pnlColor = (selectedHolding.profitLoss ?? 0) >= 0
            ? colors.marketPositiveIndicator
            : colors.marketNegativeIndicator;
        final dateFmt = DateFormat('MMM d, yyyy • hh:mm a');

        return Scaffold(
          backgroundColor: colors.scaffoldBackground,
          body: Row(
            children: [
              // Left Sidebar: Real Portfolio Trades
              Container(
                width: 300,
                decoration: BoxDecoration(
                  color: colors.surface,
                  border: Border(
                    right: BorderSide(
                      color: colors.border.withValues(alpha: 0.45),
                    ),
                  ),
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Row(
                        children: [
                          Text(
                            'Trades',
                            style: context.text.sectionTitle().copyWith(
                                  color: colors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm,
                              vertical: AppSpacing.xxs,
                            ),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(AppRadii.sm),
                            ),
                            child: Text(
                              '${holdings.length}',
                              style: context.text.caption().copyWith(
                                    color: accent,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 1,
                      color: colors.border.withValues(alpha: 0.3),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: holdings.length,
                        itemBuilder: (context, index) {
                          final holding = holdings[index];
                          final isSelected =
                              holding.tradeId == selectedHolding.tradeId;
                          final isPositive = (holding.profitLoss ?? 0) >= 0;
                          final rowColor = isPositive
                              ? colors.marketPositiveIndicator
                              : colors.marketNegativeIndicator;
                          final subtitle = holding.entryTimestamp != null
                              ? dateFmt.format(holding.entryTimestamp!)
                              : holding.displayStatus;

                          return ListTile(
                            selected: isSelected,
                            selectedTileColor: accent.withValues(alpha: 0.1),
                            leading: CircleAvatar(
                              backgroundColor: rowColor.withValues(alpha: 0.12),
                              child: Icon(
                                isPositive
                                    ? Icons.arrow_upward
                                    : Icons.arrow_downward,
                                color: rowColor,
                                size: 16,
                              ),
                            ),
                            title: Text(
                              holding.displaySymbol,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.label().copyWith(
                                    color: colors.textPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                            subtitle: Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.caption().copyWith(
                                    color: colors.textSecondary,
                                  ),
                            ),
                            trailing: Text(
                              _formatSignedCurrency(
                                holding.profitLoss,
                                currency.symbol,
                              ),
                              style: context.text.label().copyWith(
                                    color: holding.profitLoss != null
                                        ? rowColor
                                        : colors.textSecondary,
                                    fontWeight: FontWeight.bold,
                                  ),
                            ),
                            onTap: () {
                              setState(() => _selectedTradeId = holding.tradeId);
                              ref
                                  .read(marketAnalysisSymbolProvider.notifier)
                                  .updateSymbol(holding.symbol);
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),

              // Main Content Area
              Expanded(
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.sm + AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        border: Border(
                          bottom: BorderSide(
                            color: colors.border.withValues(alpha: 0.45),
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              selectedHolding.displaySymbol,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.pageTitle().copyWith(
                                    color: colors.textPrimary,
                                    fontWeight: FontWeight.bold,
                                  ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          _buildStatChip(
                            context,
                            'Net P&L',
                            _formatSignedCurrency(
                              selectedHolding.profitLoss,
                              currency.symbol,
                            ),
                            selectedHolding.profitLoss != null
                                ? pnlColor
                                : colors.textSecondary,
                          ),
                          const SizedBox(width: AppSpacing.sm + AppSpacing.xs),
                          _buildStatChip(
                            context,
                            'Return',
                            selectedHolding.displayProfitLossPercentage,
                            selectedHolding.profitLossPercentage != null
                                ? pnlColor
                                : colors.textSecondary,
                          ),
                          const Spacer(),
                          Container(
                            height: 36,
                            decoration: BoxDecoration(
                              color: colors.cardSurface,
                              borderRadius:
                                  BorderRadius.circular(AppRadii.sm),
                              border: Border.all(
                                color: colors.border.withValues(alpha: 0.35),
                              ),
                            ),
                            child: TabBar(
                              controller: _tabController,
                              isScrollable: true,
                              dividerColor: Colors.transparent,
                              indicatorSize: TabBarIndicatorSize.tab,
                              indicator: BoxDecoration(
                                color: accent,
                                borderRadius:
                                    BorderRadius.circular(AppRadii.sm),
                              ),
                              labelColor: onAccent,
                              unselectedLabelColor: colors.textSecondary,
                              tabs: const [
                                Tab(text: 'Stats & Strategy'),
                                Tab(text: 'Chart'),
                                Tab(text: 'Journal & Notes'),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: TabBarView(
                        controller: _tabController,
                        physics: const NeverScrollableScrollPhysics(),
                        children: [
                          _buildStatsTab(context, selectedHolding),
                          TradingViewChartWidget(
                            config: ChartConfig(symbol: activeSymbol),
                          ),
                          JournalWebPage(portfolioId: portfolioId),
                        ],
                      ),
                    ),
                    if (newsSymbol.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.md,
                          0,
                          AppSpacing.md,
                          AppSpacing.sm + AppSpacing.xs,
                        ),
                        child: SymbolNewsSection(
                          symbol: newsSymbol,
                          surface: NewsUiSurface.tradeUnified,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ).animate().fadeIn(duration: 400.ms);
      },
    );
  }

  Widget _buildStatsTab(BuildContext context, TradeHoldingViewModel holding) {
    final colors = context.colors;
    final details = <(String, String)>[
      if (holding.strategy != null && holding.strategy!.trim().isNotEmpty)
        ('Strategy', holding.strategy!),
      if (holding.broker != null && holding.broker!.trim().isNotEmpty)
        ('Broker', holding.broker!),
      if (holding.marketSegment != null &&
          holding.marketSegment!.trim().isNotEmpty)
        ('Segment', holding.marketSegment!),
      if (holding.entryReason != null && holding.entryReason!.trim().isNotEmpty)
        ('Entry Reason', holding.entryReason!),
      if (holding.exitReason != null && holding.exitReason!.trim().isNotEmpty)
        ('Exit Reason', holding.exitReason!),
      if (holding.notes != null && holding.notes!.trim().isNotEmpty)
        ('Notes', holding.notes!),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TradeDetailSummary(trade: holding),
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: colors.cardSurface,
              borderRadius: AppRadii.card,
              border: Border.all(color: colors.border.withValues(alpha: 0.45)),
            ),
            child: details.isEmpty
                ? Text(
                    'No strategy details or trade notes recorded for ${holding.displaySymbol}.',
                    style: context.text.body().copyWith(
                          color: colors.textSecondary,
                        ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: details
                        .map(
                          (entry) => Padding(
                            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 120,
                                  child: Text(
                                    entry.$1,
                                    style: context.text.label().copyWith(
                                          color: colors.textSecondary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    entry.$2,
                                    style: context.text.body().copyWith(
                                          color: colors.textPrimary,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                        .toList(),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatChip(
      BuildContext context, String label, String value, Color color) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + AppSpacing.xs,
        vertical: AppSpacing.xs + AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: context.text.caption().copyWith(color: colors.textSecondary),
          ),
          const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
          Text(
            value,
            style: context.text.label().copyWith(
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
          ),
        ],
      ),
    );
  }
}

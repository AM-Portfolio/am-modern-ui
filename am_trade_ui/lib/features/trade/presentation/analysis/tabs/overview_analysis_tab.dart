import 'package:am_common/am_common.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../internal/domain/entities/metrics/performance_metrics.dart';
import '../../../internal/domain/entities/metrics/strategy_performance_metrics.dart';
import '../../../internal/domain/entities/metrics/trade_distribution_metrics.dart';
import '../../../internal/domain/entities/metrics/trade_metrics_response.dart';
import '../widgets/analysis_shared_widgets.dart';

/// Executive realized-performance overview tab: hero net P&L, KPI glass grid,
/// win/loss payoff profile, daily benchmarks & streaks, and asset/strategy
/// attribution breakdowns.
class OverviewAnalysisTab extends ConsumerWidget {
  final TradeMetricsResponse response;
  final String? rangeLabel;
  final VoidCallback? onResetFilters;

  const OverviewAnalysisTab({
    super.key,
    required this.response,
    this.rangeLabel,
    this.onResetFilters,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currency = ref.watch(userCurrencyProvider);
    final perf = response.performanceMetrics;
    final dist = response.distributionMetrics;
    final excludedOpen = readIntMetadata(
      response.metadata,
      'excludedOpenTradesCount',
      fallback: dist.openOrMissingPnlCount,
    );
    final closedCount = perf.eligibleTradesCount ?? response.totalTradesCount;

    if (closedCount <= 0) {
      return RealizedEmptyAnalysisState(
        excludedOpenCount: excludedOpen,
        rangeLabel: rangeLabel,
        onResetFilters: onResetFilters,
      );
    }

    final totalPnl = perf.totalProfitLoss ?? 0.0;
    final totalPct = perf.totalProfitLossPercentage ?? perf.returnOnCapital;
    final totalPnlColor =
        totalPnl >= 0 ? context.statusSuccess : context.statusError;
    final winCount = perf.winningTradesCount ?? 0;
    final lossCount = perf.losingTradesCount ?? 0;
    final styleHint = dist.tradingStyleHint;
    final styleText = styleHint == null
        ? null
        : '${styleHint.style} (${styleHint.confidencePercent.toStringAsFixed(0)}%)';

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 720;
        final wideBenchmarks = constraints.maxWidth >= 960;
        final sectionGap = compact ? AppSpacing.md : AppSpacing.md + 4;

        return SingleChildScrollView(
          padding: EdgeInsets.only(
            bottom: compact ? AppSpacing.xxl + AppSpacing.md : AppSpacing.xl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RealizedScopePill(
                closedCount: closedCount,
                excludedOpenCount: excludedOpen,
                styleLabel: styleText,
                compact: compact,
              ),
              const SizedBox(height: AppSpacing.md),
              _HeroOverviewCard(
                perf: perf,
                dist: dist,
                currency: currency,
                totalPnl: totalPnl,
                totalPct: totalPct,
                totalPnlColor: totalPnlColor,
                winCount: winCount,
                lossCount: lossCount,
                rangeLabel: rangeLabel,
                compact: compact,
              ),
              SizedBox(height: sectionGap),
              _buildKpiGrid(
                context: context,
                compact: compact,
                currency: currency,
                perf: perf,
                dist: dist,
                winCount: winCount,
                lossCount: lossCount,
              ),
              SizedBox(height: sectionGap),
              if (compact) ...[
                _WinLossComparisonCard(
                  perf: perf,
                  winCount: winCount,
                  lossCount: lossCount,
                  currency: currency,
                  compact: compact,
                ),
                SizedBox(height: sectionGap),
                _ExtremesAndStreaksCard(
                  perf: perf,
                  dist: dist,
                  currency: currency,
                  compact: compact,
                  wideRow: false,
                ),
              ] else
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _WinLossComparisonCard(
                          perf: perf,
                          winCount: winCount,
                          lossCount: lossCount,
                          currency: currency,
                          compact: compact,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: _ExtremesAndStreaksCard(
                          perf: perf,
                          dist: dist,
                          currency: currency,
                          compact: compact,
                          wideRow: wideBenchmarks,
                        ),
                      ),
                    ],
                  ),
                ),
              SizedBox(height: sectionGap),
              if (compact) ...[
                AnalysisBreakdownCard(
                  title: 'Performance by Asset Class',
                  subtitle:
                      'Realized P&L and win rate across traded instruments',
                  headerIcon: Icons.donut_large_rounded,
                  infoTooltip:
                      'Shows which instrument classes contribute most to your net realized P&L.',
                  rows: _buildAssetRows(dist),
                  currency: currency,
                  compact: compact,
                ),
                SizedBox(height: sectionGap),
                AnalysisBreakdownCard(
                  title: 'Strategy Attribution',
                  subtitle:
                      'Closed trade performance grouped by tagged strategy',
                  headerIcon: Icons.route_rounded,
                  infoTooltip:
                      'Groups closed trades by journal/trade strategy tag to highlight your strongest edge.',
                  rows: _buildStrategyRows(response.strategyMetrics, dist),
                  currency: currency,
                  compact: compact,
                ),
              ] else
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: AnalysisBreakdownCard(
                          title: 'Performance by Asset Class',
                          subtitle:
                              'Realized P&L and win rate across traded instruments',
                          headerIcon: Icons.donut_large_rounded,
                          infoTooltip:
                              'Shows which instrument classes contribute most to your net realized P&L.',
                          rows: _buildAssetRows(dist),
                          currency: currency,
                          compact: compact,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: AnalysisBreakdownCard(
                          title: 'Strategy Attribution',
                          subtitle:
                              'Closed trade performance grouped by tagged strategy',
                          headerIcon: Icons.route_rounded,
                          infoTooltip:
                              'Groups closed trades by journal/trade strategy tag to highlight your strongest edge.',
                          rows: _buildStrategyRows(
                              response.strategyMetrics, dist),
                          currency: currency,
                          compact: compact,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildKpiGrid({
    required BuildContext context,
    required bool compact,
    required CurrencyConfig currency,
    required PerformanceMetrics perf,
    required TradeDistributionMetrics dist,
    required int winCount,
    required int lossCount,
  }) {
    final winColor =
        perf.winRate >= 50 ? context.statusSuccess : context.statusWarning;
    final pfColor = perf.profitFactor >= 1.5
        ? context.statusSuccess
        : (perf.profitFactor >= 1.0
            ? context.statusWarning
            : context.statusError);
    final expColor =
        perf.expectancy >= 0 ? context.statusSuccess : context.statusError;

    final cards = [
      AnalysisKpiCard(
        label: 'Win Rate',
        value: formatSignedPercent(perf.winRate),
        subtitle: '$winCount won · $lossCount lost',
        infoTooltip:
            'Percentage of closed trades that finished with a positive realized P&L.',
        icon: Icons.pie_chart_outline_rounded,
        accentColor: winColor,
        valueColor:
            perf.winRate >= 50 ? context.statusSuccess : context.statusError,
        compact: compact,
      ),
      AnalysisKpiCard(
        label: 'Profit Factor',
        value:
            perf.profitFactor.isInfinite ? '∞' : formatRatio(perf.profitFactor),
        subtitle: 'Payoff ${formatRatio(perf.winLossRatio)}x W/L',
        infoTooltip:
            'Gross profits divided by gross losses. Above 1.5 indicates a healthy positive edge.',
        icon: Icons.trending_up_rounded,
        accentColor: pfColor,
        valueColor: pfColor,
        compact: compact,
      ),
      AnalysisKpiCard(
        label: 'Expectancy',
        value: formatSignedMoney(perf.expectancy, currency: currency),
        subtitle: 'Avg realized P&L / trade',
        infoTooltip:
            'Average expected profit or loss per closed trade across your sample.',
        icon: Icons.bolt_rounded,
        accentColor: expColor,
        valueColor: expColor,
        compact: compact,
      ),
      AnalysisKpiCard(
        label: 'Hold & Cadence',
        value: formatDurationFromMinutes(perf.averageHoldingTimeMinutes),
        subtitle:
            '${dist.activeTradingDaysCount} active days · ${formatRatio(perf.tradesPerDay, decimals: 1)}/day',
        infoTooltip:
            'Average trade holding duration paired with your daily execution cadence.',
        icon: Icons.schedule_rounded,
        compact: compact,
      ),
    ];

    if (compact) {
      return Column(
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: cards[0]),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: cards[1]),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: cards[2]),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: cards[3]),
              ],
            ),
          ),
        ],
      );
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: cards[0]),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: cards[1]),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: cards[2]),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: cards[3]),
        ],
      ),
    );
  }

  List<BreakdownBucketRow> _buildAssetRows(TradeDistributionMetrics dist) {
    final keys = <String>{
      ...dist.tradeCountByAssetClass.keys,
      ...dist.profitByAssetClass.keys,
    };
    final rows = keys.map((k) {
      return BreakdownBucketRow(
        label: k,
        count: dist.tradeCountByAssetClass[k] ?? 0,
        pnl: dist.profitByAssetClass[k] ?? 0.0,
        winRate: dist.winRateByAssetClass[k],
      );
    }).toList();
    rows.sort((a, b) => b.pnl.compareTo(a.pnl));
    return rows;
  }

  List<BreakdownBucketRow> _buildStrategyRows(
    Map<String, StrategyPerformanceMetrics> strategyMetrics,
    TradeDistributionMetrics dist,
  ) {
    if (strategyMetrics.isNotEmpty) {
      final rows = strategyMetrics.entries.map((entry) {
        final s = entry.value;
        final name = s.strategyName.isEmpty ? entry.key : s.strategyName;
        final count = dist.tradeCountByStrategy[name] ??
            dist.tradeCountByStrategy[entry.key] ??
            0;
        final pfLabel = s.profitFactor != null && s.profitFactor!.isFinite
            ? 'PF ${s.profitFactor!.toStringAsFixed(2)}'
            : null;
        return BreakdownBucketRow(
          label: name,
          count: count,
          pnl: s.totalProfitLoss,
          winRate: s.winRate,
          secondaryLabel: pfLabel,
        );
      }).toList();
      rows.sort((a, b) => b.pnl.compareTo(a.pnl));
      return rows;
    }

    final keys = <String>{
      ...dist.tradeCountByStrategy.keys,
      ...dist.profitByStrategy.keys,
    };
    final rows = keys.map((k) {
      return BreakdownBucketRow(
        label: k,
        count: dist.tradeCountByStrategy[k] ?? 0,
        pnl: dist.profitByStrategy[k] ?? 0.0,
        winRate: dist.winRateByStrategy[k],
      );
    }).toList();
    rows.sort((a, b) => b.pnl.compareTo(a.pnl));
    return rows;
  }
}

/// Executive hero glass card surfacing Net Realized P&L, return percentages,
/// and active-day cadence without text truncation on narrow mobile screens.
class _HeroOverviewCard extends StatelessWidget {
  final PerformanceMetrics perf;
  final TradeDistributionMetrics dist;
  final CurrencyConfig currency;
  final double totalPnl;
  final double totalPct;
  final Color totalPnlColor;
  final int winCount;
  final int lossCount;
  final String? rangeLabel;
  final bool compact;

  const _HeroOverviewCard({
    required this.perf,
    required this.dist,
    required this.currency,
    required this.totalPnl,
    required this.totalPct,
    required this.totalPnlColor,
    required this.winCount,
    required this.lossCount,
    required this.rangeLabel,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final statusLabel = totalPnl > 0
        ? 'Net Profit'
        : (totalPnl < 0 ? 'Net Drawdown' : 'Break-even');
    final statusIcon = totalPnl >= 0
        ? Icons.arrow_upward_rounded
        : Icons.arrow_downward_rounded;

    final leftColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: totalPnlColor.withValues(alpha: 0.14),
                    borderRadius: AppRadii.button,
                    border: Border.all(
                        color: totalPnlColor.withValues(alpha: 0.28)),
                  ),
                  child: Icon(
                    Icons.account_balance_wallet_outlined,
                    size: 16,
                    color: totalPnlColor,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  'Net Realized P&L',
                  style: context.text.label(compact: compact).copyWith(
                        color: colors.textSecondary,
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(width: AppSpacing.xxs),
                const AnalysisInfoTip(
                  message:
                      'Total closed-trade profit or loss for the active portfolio, holding style, and date range.',
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: 3,
              ),
              decoration: BoxDecoration(
                color: totalPnlColor.withValues(alpha: 0.14),
                borderRadius: AppRadii.chip,
                border:
                    Border.all(color: totalPnlColor.withValues(alpha: 0.28)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(statusIcon, size: 12, color: totalPnlColor),
                  const SizedBox(width: 3),
                  Text(
                    statusLabel,
                    style: context.text.caption(compact: compact).copyWith(
                          color: totalPnlColor,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm + 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            formatSignedMoney(totalPnl, currency: currency),
            style: context.text.heroTitle(compact: compact).copyWith(
              color: totalPnlColor,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm + 2),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            _HeroStatChip(
              label: 'ROI',
              value: formatSignedPercent(totalPct, showSign: true),
              valueColor:
                  totalPct >= 0 ? context.statusSuccess : context.statusError,
              compact: compact,
            ),
            _HeroStatChip(
              label: 'Annualized',
              value: formatSignedPercent(perf.annualizedReturn, showSign: true),
              valueColor: perf.annualizedReturn >= 0
                  ? context.statusSuccess
                  : context.statusError,
              compact: compact,
            ),
            if (rangeLabel != null && rangeLabel!.isNotEmpty)
              _HeroStatChip(
                label: 'Window',
                value: rangeLabel!,
                valueColor: colors.textPrimary,
                compact: compact,
              ),
          ],
        ),
      ],
    );

    final rightSummary = AnalysisGlassSurface(
      isNested: true,
      borderRadius: AppRadii.input,
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: compact ? AppSpacing.sm + 2 : AppSpacing.md,
      ),
      child: Row(
        mainAxisSize: compact ? MainAxisSize.max : MainAxisSize.min,
        children: [
          _SummaryStatItem(
            label: 'Closed Win/Loss',
            value: '$winCount W · $lossCount L',
            color: colors.textPrimary,
            compact: compact,
          ),
          Container(
            width: 1,
            height: 28,
            margin: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            color: colors.divider,
          ),
          _SummaryStatItem(
            label: 'Active Days',
            value: '${dist.activeTradingDaysCount}',
            color: colors.statusInfo,
            compact: compact,
          ),
          Container(
            width: 1,
            height: 28,
            margin: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            color: colors.divider,
          ),
          _SummaryStatItem(
            label: 'Avg / Day',
            value: formatSignedMoney(
              dist.avgPnlPerActiveDay,
              currency: currency,
            ),
            color: (dist.avgPnlPerActiveDay ?? 0) >= 0
                ? context.statusSuccess
                : context.statusError,
            compact: compact,
          ),
        ],
      ),
    );

    return AnalysisGlassSurface(
      accentTint: totalPnlColor,
      glow: true,
      padding: EdgeInsets.all(compact ? AppSpacing.md : AppSpacing.lg),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                leftColumn,
                const SizedBox(height: AppSpacing.md),
                rightSummary,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: leftColumn),
                const SizedBox(width: AppSpacing.lg),
                rightSummary,
              ],
            ),
    );
  }
}

class _HeroStatChip extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;
  final bool compact;

  const _HeroStatChip({
    required this.label,
    required this.value,
    required this.valueColor,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AnalysisGlassSurface(
      isNested: true,
      borderRadius: AppRadii.chip,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: 5,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label ',
            style: context.text.caption(compact: compact).copyWith(
                  color: colors.textSecondary,
                ),
          ),
          Text(
            value,
            style: context.text.caption(compact: compact).copyWith(
              color: valueColor,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryStatItem extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final bool compact;

  const _SummaryStatItem({
    required this.label,
    required this.value,
    required this.color,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Flexible(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.caption(compact: compact).copyWith(
                  color: colors.textSecondary,
                ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: context.text.label(compact: compact).copyWith(
                color: color,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WinLossComparisonCard extends StatelessWidget {
  final PerformanceMetrics perf;
  final int winCount;
  final int lossCount;
  final CurrencyConfig currency;
  final bool compact;

  const _WinLossComparisonCard({
    required this.perf,
    required this.winCount,
    required this.lossCount,
    required this.currency,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hasChartData = (winCount + lossCount) > 0;
    final avgWin = perf.averageWinningTrade.abs();
    final avgLoss = perf.averageLosingTrade.abs();
    final payoffTotal = avgWin + avgLoss;
    final avgWinShare = payoffTotal > 0 ? (avgWin / payoffTotal) : 0.5;
    final accent = ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade;

    return AnalysisGlassSurface(
      padding: EdgeInsets.all(compact ? AppSpacing.md : AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: compact ? 36 : 42,
                height: compact ? 36 : 42,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: AppRadii.input,
                  border: Border.all(color: accent.withValues(alpha: 0.24)),
                ),
                child: Icon(
                  Icons.balance_rounded,
                  size: compact ? 18 : 22,
                  color: accent,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            'Win / Loss Payoff Profile',
                            style: context.text
                                .sectionTitle(compact: compact)
                                .copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        const AnalysisInfoTip(
                          message:
                              'Compares your winning vs losing trade frequency and average rupee payoff asymmetry.',
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Win/Loss payoff ratio ${formatRatio(perf.winLossRatio)}x',
                      style: context.text.caption(compact: compact).copyWith(
                            color: colors.textSecondary,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: compact ? 108 : 152,
                height: compact ? 108 : 152,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (hasChartData)
                      PieChart(
                        PieChartData(
                          sectionsSpace: 3,
                          centerSpaceRadius: compact ? 34 : 48,
                          sections: [
                            PieChartSectionData(
                              value: winCount.toDouble(),
                              color: context.statusSuccess,
                              radius: compact ? 14 : 20,
                              title: '',
                            ),
                            PieChartSectionData(
                              value: lossCount.toDouble(),
                              color: context.statusError,
                              radius: compact ? 14 : 20,
                              title: '',
                            ),
                          ],
                        ),
                      ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          hasChartData
                              ? formatSignedPercent(perf.winRate, decimals: 0)
                              : '—',
                          style: (compact
                                  ? context.text.sectionTitle(compact: true)
                                  : context.text.pageTitle(compact: false))
                              .copyWith(
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Text(
                          'W / L Split',
                          style: context.text.caption(compact: true).copyWith(
                                color: colors.textSecondary,
                              ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _PayoffStatTile(
                      label: 'Avg Win ($winCount)',
                      value: formatSignedMoney(avgWin, currency: currency),
                      color: context.statusSuccess,
                      compact: compact,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    _PayoffStatTile(
                      label: 'Avg Loss ($lossCount)',
                      value: formatSignedMoney(-avgLoss, currency: currency),
                      color: context.statusError,
                      compact: compact,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    _PayoffStatTile(
                      label: 'Largest Win',
                      value: formatSignedMoney(
                        perf.largestWinningTrade.abs(),
                        currency: currency,
                      ),
                      color: context.statusSuccess,
                      compact: compact,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    _PayoffStatTile(
                      label: 'Largest Loss',
                      value: formatSignedMoney(
                        -perf.largestLosingTrade.abs(),
                        currency: currency,
                      ),
                      color: context.statusError,
                      compact: compact,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (payoffTotal > 0) ...[
            const SizedBox(height: AppSpacing.md),
            AnalysisGlassSurface(
              isNested: true,
              borderRadius: AppRadii.input,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm + 4,
                vertical: AppSpacing.sm + 2,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Avg Win vs Avg Loss Balance',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.caption(compact: compact).copyWith(
                                color: colors.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        '${(avgWinShare * 100).toStringAsFixed(0)}% / ${((1 - avgWinShare) * 100).toStringAsFixed(0)}%',
                        style: context.text.caption(compact: compact).copyWith(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs + 2),
                  ClipRRect(
                    borderRadius: AppRadii.chip,
                    child: SizedBox(
                      height: 8,
                      child: Row(
                        children: [
                          Expanded(
                            flex: (avgWinShare * 1000).round().clamp(1, 999),
                            child: Container(color: context.statusSuccess),
                          ),
                          const SizedBox(width: 2),
                          Expanded(
                            flex: ((1 - avgWinShare) * 1000)
                                .round()
                                .clamp(1, 999),
                            child: Container(color: context.statusError),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PayoffStatTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final bool compact;

  const _PayoffStatTile({
    required this.label,
    required this.value,
    required this.color,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AnalysisGlassSurface(
      isNested: true,
      accentTint: color,
      borderRadius: AppRadii.input,
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: compact ? 6 : 8,
      ),
      child: Row(
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: AppSpacing.xs + 2),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.caption(compact: compact).copyWith(
                    color: colors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Text(
            value,
            style: context.text.label(compact: compact).copyWith(
              color: color,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExtremesAndStreaksCard extends StatelessWidget {
  final PerformanceMetrics perf;
  final TradeDistributionMetrics dist;
  final CurrencyConfig currency;
  final bool compact;
  final bool wideRow;

  const _ExtremesAndStreaksCard({
    required this.perf,
    required this.dist,
    required this.currency,
    required this.compact,
    required this.wideRow,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final currentStreak = perf.currentStreak ?? 0;
    final currentStreakLabel = currentStreak > 0
        ? '$currentStreak win${currentStreak == 1 ? '' : 's'}'
        : (currentStreak < 0
            ? '${currentStreak.abs()} loss${currentStreak == -1 ? '' : 'es'}'
            : '0');
    final currentStreakColor = currentStreak > 0
        ? context.statusSuccess
        : (currentStreak < 0 ? context.statusError : colors.textPrimary);

    final bestDay = _BenchmarkTile(
          label: 'Best Trading Day',
          detail: _formatTradingDay(perf.bestDayDate),
          value: perf.bestDayProfit == null
              ? '—'
              : formatSignedMoney(perf.bestDayProfit, currency: currency),
          valueColor: context.statusSuccess,
          icon: Icons.emoji_events_outlined,
          compact: compact,
        );
        final worstDay = _BenchmarkTile(
          label: 'Worst Trading Day',
          detail: _formatTradingDay(perf.worstDayDate),
          value: perf.worstDayLoss == null
              ? '—'
              : formatSignedMoney(-perf.worstDayLoss!.abs(),
                  currency: currency),
          valueColor: context.statusError,
          icon: Icons.trending_down_rounded,
          compact: compact,
        );
        final avgActiveDay = _BenchmarkTile(
          label: 'Avg P&L / Active Day',
          detail: '${dist.activeTradingDaysCount} active days',
          value: formatSignedMoney(dist.avgPnlPerActiveDay, currency: currency),
          valueColor: (dist.avgPnlPerActiveDay ?? 0) >= 0
              ? context.statusSuccess
              : context.statusError,
          tileColor: colors.statusInfo,
          icon: Icons.calendar_month_outlined,
          compact: compact,
          horizontal: !wideRow,
        );

        final bestWinStreak = _StreakTile(
          label: 'Best Win Streak',
          value: '${perf.longestWinningStreak}',
          detail: 'Longest win run',
          color: context.statusSuccess,
          icon: Icons.trending_up_rounded,
          compact: compact,
        );
        final maxLossStreak = _StreakTile(
          label: 'Max Loss Streak',
          value: '${perf.longestLosingStreak}',
          detail: 'Longest loss run',
          color: context.statusError,
          icon: Icons.trending_down_rounded,
          compact: compact,
        );
        final currentStreakTile = _StreakTile(
          label: 'Current Streak',
          value: currentStreakLabel,
          detail: 'Latest active run',
          color: currentStreakColor,
          tileColor: colors.statusInfo,
          icon: Icons.layers_outlined,
          compact: compact,
          horizontal: !wideRow,
        );

        return AnalysisGlassSurface(
          padding: EdgeInsets.all(compact ? AppSpacing.md : AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: compact ? 36 : 42,
                    height: compact ? 36 : 42,
                    decoration: BoxDecoration(
                      color: colors.statusInfo.withValues(alpha: 0.14),
                      borderRadius: AppRadii.input,
                      border: Border.all(
                        color: colors.statusInfo.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Icon(
                      Icons.bar_chart_rounded,
                      color: colors.statusInfo,
                      size: compact ? 20 : 22,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                'Streaks & Daily Benchmarks',
                                style: context.text
                                    .sectionTitle(compact: compact)
                                    .copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            const AnalysisInfoTip(
                              message:
                                  'Daily results use realized P&L per trading day. Streaks count consecutive closed trades.',
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Trading highlights and consecutive runs',
                          style:
                              context.text.caption(compact: compact).copyWith(
                                    color: colors.textSecondary,
                                  ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              if (wideRow)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: bestDay),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(child: worstDay),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(child: avgActiveDay),
                    ],
                  ),
                )
              else ...[
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: bestDay),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(child: worstDay),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                avgActiveDay,
              ],
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                child: Divider(
                  height: 1,
                  color: colors.divider.withValues(alpha: 0.7),
                ),
              ),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      'Trading Streaks',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text
                          .label(compact: compact)
                          .copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Flexible(
                    child: Text(
                      '· Closed trades',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.caption(compact: compact).copyWith(
                            color: colors.textSecondary,
                          ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              if (wideRow)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: bestWinStreak),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(child: maxLossStreak),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(child: currentStreakTile),
                    ],
                  ),
                )
              else ...[
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: bestWinStreak),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(child: maxLossStreak),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                currentStreakTile,
              ],
            ],
          ),
    );
  }
}

class _BenchmarkTile extends StatelessWidget {
  final String label;
  final String detail;
  final String value;
  final Color valueColor;
  final Color? tileColor;
  final IconData icon;
  final bool compact;
  final bool horizontal;

  const _BenchmarkTile({
    required this.label,
    required this.detail,
    required this.value,
    required this.valueColor,
    this.tileColor,
    required this.icon,
    required this.compact,
    this.horizontal = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accentColor = tileColor ?? valueColor;
    final iconBox = Container(
      width: compact ? 32 : 36,
      height: compact ? 32 : 36,
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.14),
        borderRadius: AppRadii.input,
        border: Border.all(color: accentColor.withValues(alpha: 0.25)),
      ),
      child: Icon(icon, size: compact ? 16 : 18, color: accentColor),
    );

    if (horizontal) {
      return AnalysisGlassSurface(
        isNested: true,
        accentTint: accentColor,
        borderRadius: AppRadii.input,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? AppSpacing.sm + 4 : AppSpacing.md,
          vertical: AppSpacing.sm + 4,
        ),
        child: Row(
          children: [
            iconBox,
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.label(compact: compact).copyWith(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.caption(compact: compact).copyWith(
                          color: colors.textSecondary,
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              value,
              style: context.text.label(compact: false).copyWith(
                color: valueColor,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      );
    }

    return AnalysisGlassSurface(
      isNested: true,
      accentTint: accentColor,
      borderRadius: AppRadii.input,
      padding: EdgeInsets.all(compact ? AppSpacing.sm + 2 : AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              iconBox,
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.label(compact: compact).copyWith(
                            color: colors.textPrimary,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                          ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      detail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.caption(compact: compact).copyWith(
                            color: colors.textSecondary,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: (compact
                      ? context.text.sectionTitle(compact: true)
                      : context.text.pageTitle(compact: false))
                  .copyWith(
                color: valueColor,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StreakTile extends StatelessWidget {
  final String label;
  final String value;
  final String detail;
  final Color color;
  final Color? tileColor;
  final IconData icon;
  final bool compact;
  final bool horizontal;

  const _StreakTile({
    required this.label,
    required this.value,
    required this.detail,
    required this.color,
    this.tileColor,
    required this.icon,
    required this.compact,
    this.horizontal = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accentColor = tileColor ?? color;
    final iconBox = Container(
      width: compact ? 32 : 36,
      height: compact ? 32 : 36,
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.14),
        borderRadius: AppRadii.input,
        border: Border.all(color: accentColor.withValues(alpha: 0.25)),
      ),
      child: Icon(icon, size: compact ? 16 : 18, color: accentColor),
    );

    final badge = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: AppRadii.chip,
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: (compact
                ? context.text.label(compact: false)
                : context.text.sectionTitle(compact: true))
            .copyWith(
          color: color,
          fontWeight: FontWeight.w800,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );

    if (horizontal) {
      return AnalysisGlassSurface(
        isNested: true,
        accentTint: accentColor,
        borderRadius: AppRadii.input,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? AppSpacing.sm + 4 : AppSpacing.md,
          vertical: AppSpacing.sm + 4,
        ),
        child: Row(
          children: [
            iconBox,
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.label(compact: compact).copyWith(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.caption(compact: compact).copyWith(
                          color: colors.textSecondary,
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            badge,
          ],
        ),
      );
    }

    return AnalysisGlassSurface(
      isNested: true,
      accentTint: accentColor,
      borderRadius: AppRadii.input,
      padding: EdgeInsets.all(compact ? AppSpacing.sm + 2 : AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              iconBox,
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.label(compact: compact).copyWith(
                            color: colors.textPrimary,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                          ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      detail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.caption(compact: compact).copyWith(
                            color: colors.textSecondary,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          badge,
        ],
      ),
    );
  }
}

String _formatTradingDay(String? raw) {
  if (raw == null || raw.trim().isEmpty) return 'No realized day recorded';
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return raw;
  return DateFormat('EEE, d MMM yyyy').format(parsed.toLocal());
}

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

/// Executive realized-performance overview tab: net P&L, ROI, expectancy,
/// win/loss distribution, best/worst days, streaks, and strategy/asset breakdowns.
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
    final compact = MediaQuery.sizeOf(context).width < 720;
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

    return SingleChildScrollView(
      padding: EdgeInsets.only(bottom: compact ? AppSpacing.lg : AppSpacing.xl),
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
          _buildKpiGrid(
            context: context,
            compact: compact,
            currency: currency,
            perf: perf,
            dist: dist,
            totalPnl: totalPnl,
            totalPct: totalPct,
            totalPnlColor: totalPnlColor,
            winCount: winCount,
            lossCount: lossCount,
          ),
          const SizedBox(height: AppSpacing.md),
          if (compact) ...[
            _WinLossComparisonCard(
              perf: perf,
              winCount: winCount,
              lossCount: lossCount,
              currency: currency,
              compact: compact,
            ),
            const SizedBox(height: AppSpacing.md),
            _ExtremesAndStreaksCard(
              perf: perf,
              dist: dist,
              currency: currency,
              compact: compact,
            ),
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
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
                  ),
                ),
              ],
            ),
          const SizedBox(height: AppSpacing.md),
          if (compact) ...[
            AnalysisBreakdownCard(
              title: 'Performance by Asset Class',
              subtitle: 'Realized P&L and win rate across traded instruments',
              rows: _buildAssetRows(dist),
              currency: currency,
              compact: compact,
            ),
            const SizedBox(height: AppSpacing.md),
            AnalysisBreakdownCard(
              title: 'Strategy Attribution',
              subtitle: 'Closed trade performance grouped by tagged strategy',
              rows: _buildStrategyRows(response.strategyMetrics, dist),
              currency: currency,
              compact: compact,
            ),
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: AnalysisBreakdownCard(
                    title: 'Performance by Asset Class',
                    subtitle:
                        'Realized P&L and win rate across traded instruments',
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
                    rows: _buildStrategyRows(response.strategyMetrics, dist),
                    currency: currency,
                    compact: compact,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildKpiGrid({
    required BuildContext context,
    required bool compact,
    required CurrencyConfig currency,
    required PerformanceMetrics perf,
    required TradeDistributionMetrics dist,
    required double totalPnl,
    required double totalPct,
    required Color totalPnlColor,
    required int winCount,
    required int lossCount,
  }) {
    final cards = [
      AnalysisKpiCard(
        label: 'Net Realized P&L',
        value: formatSignedMoney(totalPnl, currency: currency),
        subtitle:
            'ROI ${formatSignedPercent(totalPct, showSign: true)} · Ann ${formatSignedPercent(perf.annualizedReturn, showSign: true)}',
        icon: Icons.account_balance_wallet_outlined,
        accentColor: totalPnlColor,
        valueColor: totalPnlColor,
        compact: compact,
      ),
      AnalysisKpiCard(
        label: 'Win Rate',
        value: formatSignedPercent(perf.winRate),
        subtitle: '$winCount won · $lossCount lost',
        icon: Icons.pie_chart_outline_rounded,
        accentColor:
            perf.winRate >= 50 ? context.statusSuccess : context.statusWarning,
        valueColor:
            perf.winRate >= 50 ? context.statusSuccess : context.statusError,
        compact: compact,
      ),
      AnalysisKpiCard(
        label: 'Profit Factor & Expectancy',
        value:
            perf.profitFactor.isInfinite ? '∞' : formatRatio(perf.profitFactor),
        subtitle:
            'Exp ${formatSignedMoney(perf.expectancy, currency: currency)} / trade',
        icon: Icons.trending_up_rounded,
        accentColor: perf.profitFactor >= 1.5
            ? context.statusSuccess
            : (perf.profitFactor >= 1.0
                ? context.statusWarning
                : context.statusError),
        compact: compact,
      ),
      AnalysisKpiCard(
        label: 'Hold & Cadence',
        value: formatDurationFromMinutes(perf.averageHoldingTimeMinutes),
        subtitle:
            '${dist.activeTradingDaysCount} active days · ${formatRatio(perf.tradesPerDay, decimals: 1)} trades/day',
        icon: Icons.schedule_rounded,
        compact: compact,
      ),
    ];

    if (compact) {
      return Column(
        children: [
          Row(
            children: [
              Expanded(child: cards[0]),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: cards[1]),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(child: cards[2]),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: cards[3]),
            ],
          ),
        ],
      );
    }

    return Row(
      children: [
        Expanded(child: cards[0]),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: cards[1]),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: cards[2]),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: cards[3]),
      ],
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

    return AppCard(
      padding: EdgeInsets.all(compact ? AppSpacing.md : AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Win / Loss Payoff Profile',
            style: context.text.sectionTitle(compact: compact),
          ),
          const SizedBox(height: 2),
          Text(
            'Payoff asymmetry across closed trades (Win/Loss ratio ${formatRatio(perf.winLossRatio)})',
            style: context.text.caption(compact: compact).copyWith(
                  color: colors.textSecondary,
                ),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              SizedBox(
                width: 112,
                height: 112,
                child: hasChartData
                    ? PieChart(
                        PieChartData(
                          sectionsSpace: 2,
                          centerSpaceRadius: 34,
                          sections: [
                            PieChartSectionData(
                              value: winCount.toDouble(),
                              color: context.statusSuccess,
                              radius: 16,
                              title: '',
                            ),
                            PieChartSectionData(
                              value: lossCount.toDouble(),
                              color: context.statusError,
                              radius: 16,
                              title: '',
                            ),
                          ],
                        ),
                      )
                    : Center(
                        child: Text(
                          '—',
                          style: context.text.bodyMuted(compact: compact),
                        ),
                      ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _PayoffStatRow(
                      label: 'Avg Win ($winCount)',
                      value: formatSignedMoney(avgWin, currency: currency),
                      color: context.statusSuccess,
                      compact: compact,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    _PayoffStatRow(
                      label: 'Avg Loss ($lossCount)',
                      value: formatSignedMoney(-avgLoss, currency: currency),
                      color: context.statusError,
                      compact: compact,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    _PayoffStatRow(
                      label: 'Largest Win',
                      value: formatSignedMoney(
                        perf.largestWinningTrade.abs(),
                        currency: currency,
                      ),
                      color: context.statusSuccess,
                      compact: compact,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    _PayoffStatRow(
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
        ],
      ),
    );
  }
}

class _PayoffStatRow extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final bool compact;

  const _PayoffStatRow({
    required this.label,
    required this.value,
    required this.color,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: context.text.caption(compact: compact).copyWith(
                  color: context.colors.textSecondary,
                ),
          ),
        ),
        Text(
          value,
          style: context.text.label(compact: compact).copyWith(
            color: color,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _ExtremesAndStreaksCard extends StatelessWidget {
  final PerformanceMetrics perf;
  final TradeDistributionMetrics dist;
  final CurrencyConfig currency;
  final bool compact;

  const _ExtremesAndStreaksCard({
    required this.perf,
    required this.dist,
    required this.currency,
    required this.compact,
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

    return AppCard(
      padding: EdgeInsets.all(compact ? AppSpacing.md : AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Streaks & Daily Benchmarks',
            style: context.text.sectionTitle(compact: compact),
          ),
          const SizedBox(height: 2),
          Text(
            'Daily realized P&L and consecutive trade runs',
            style: context.text.caption(compact: compact).copyWith(
                  color: colors.textSecondary,
                ),
          ),
          const SizedBox(height: AppSpacing.md),
          _BenchmarkLine(
            label: 'Best Trading Day',
            detail: _formatTradingDay(perf.bestDayDate),
            value: perf.bestDayProfit == null
                ? '—'
                : formatSignedMoney(perf.bestDayProfit, currency: currency),
            valueColor: context.statusSuccess,
            icon: Icons.trending_up_rounded,
            compact: compact,
          ),
          const SizedBox(height: AppSpacing.xs),
          _BenchmarkLine(
            label: 'Worst Trading Day',
            detail: _formatTradingDay(perf.worstDayDate),
            value: perf.worstDayLoss == null
                ? '—'
                : formatSignedMoney(-perf.worstDayLoss!.abs(),
                    currency: currency),
            valueColor: context.statusError,
            icon: Icons.trending_down_rounded,
            compact: compact,
          ),
          const SizedBox(height: AppSpacing.xs),
          _BenchmarkLine(
            label: 'Avg P&L / Active Day',
            detail: '${dist.activeTradingDaysCount} active days',
            value:
                formatSignedMoney(dist.avgPnlPerActiveDay, currency: currency),
            valueColor: (dist.avgPnlPerActiveDay ?? 0) >= 0
                ? context.statusSuccess
                : context.statusError,
            icon: Icons.calendar_month_outlined,
            compact: compact,
          ),
          const Divider(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: _StreakChip(
                  label: 'Best Win Streak',
                  value: '${perf.longestWinningStreak}',
                  detail: 'consecutive wins',
                  color: context.statusSuccess,
                  compact: compact,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: _StreakChip(
                  label: 'Max Loss Streak',
                  value: '${perf.longestLosingStreak}',
                  detail: 'consecutive losses',
                  color: context.statusError,
                  compact: compact,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: _StreakChip(
                  label: 'Current Streak',
                  value: currentStreakLabel,
                  detail: 'latest run',
                  color: currentStreakColor,
                  compact: compact,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BenchmarkLine extends StatelessWidget {
  final String label;
  final String detail;
  final String value;
  final Color valueColor;
  final IconData icon;
  final bool compact;

  const _BenchmarkLine({
    required this.label,
    required this.detail,
    required this.value,
    required this.valueColor,
    required this.icon,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: valueColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(AppRadii.sm),
          ),
          child: Icon(icon, size: 16, color: valueColor),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: context.text.label(compact: compact).copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(height: 2),
              Text(
                detail,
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
          style: context.text.label(compact: compact).copyWith(
            color: valueColor,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _StreakChip extends StatelessWidget {
  final String label;
  final String value;
  final String detail;
  final Color color;
  final bool compact;

  const _StreakChip({
    required this.label,
    required this.value,
    required this.detail,
    required this.color,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.caption(compact: true).copyWith(
                  color: colors.textSecondary,
                ),
          ),
          const SizedBox(height: 2),
          Text(
            detail,
            style: context.text.caption(compact: true).copyWith(
                  color: colors.textSecondary,
                ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: context.text.label(compact: compact).copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
          ),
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

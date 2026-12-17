import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:am_design_system/am_design_system.dart';

import '../../../internal/domain/entities/metrics/performance_metrics.dart';
import '../../../internal/domain/entities/metrics/trade_distribution_metrics.dart';
import '../models/timing_bucket.dart';
import 'timing_kpi_math.dart';

/// Five Timing KPI cards: Total P&L, Avg P&L, Win Rate, Best Session, Avg Hold.
/// Total / Avg / Win Rate come from distribution session maps (Timing universe).
class TimingKpiRow extends StatelessWidget {
  const TimingKpiRow({
    super.key,
    required this.performance,
    required this.distribution,
    required this.totalTradesCount,
    this.avgBasis = TimingAvgBasis.perTrade,
    this.compact = false,
  });

  final PerformanceMetrics? performance;
  final TradeDistributionMetrics? distribution;
  final int? totalTradesCount;
  final TimingAvgBasis avgBasis;

  /// Mobile Metrics: 2-column grid, last card full width.
  final bool compact;

  static final _inr = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );

  @override
  Widget build(BuildContext context) {
    final perf = performance;
    final dist = distribution;

    final totalPnl = timingTotalPnl(dist);
    final totalPct = perf?.totalProfitLossPercentage;
    final avgPnl = timingAvgPnlForBasis(dist, avgBasis);
    final winRate = timingWinRate(dist);
    final wins = perf?.winningTradesCount;
    final losses = perf?.losingTradesCount;

    String? bestLabel;
    String? bestSub;
    if (dist != null) {
      final sessions = buildTimingBuckets(
        trades: dist.tradesBySession,
        profit: dist.profitBySession,
        winRate: dist.winRateBySession,
        avgPnl: dist.avgPnlBySession,
        avgPnlPerActiveDay: dist.avgPnlPerActiveDayBySession,
        eligible: dist.eligibleTradesBySession,
        activeTradingDays: dist.activeTradingDaysBySession,
        labelFor: formatSessionLabel,
        includeZeroTradeBuckets: true,
        orderedKeys: kSessionKeys,
        avgBasis: avgBasis,
      );
      final ranked = qualifyingForRank(sessions);
      if (ranked.isNotEmpty) {
        final best = sortByAvgPnlDesc(ranked).first;
        bestLabel = best.label;
        final basisHint =
            avgBasis == TimingAvgBasis.perActiveDay ? '/ day' : '/ trade';
        bestSub =
            '${best.avgPnl >= 0 ? '+' : ''}${_inr.format(best.avgPnl)} avg$basisHint';
      } else if (dist.bestSessionKey != null &&
          avgBasis == TimingAvgBasis.perTrade) {
        bestLabel = formatSessionLabel(dist.bestSessionKey!);
        final avg = dist.bestSessionAvgPnl;
        if (avg != null) {
          bestSub = '${avg >= 0 ? '+' : ''}${_inr.format(avg)} avg / trade';
        }
      }
    }

    final holdMinutes = perf?.averageHoldingTimeMinutes;

    final pnlSparklineData = dist?.profitByMonth.values.toList() ?? [];
    final avgPnlSparklineData = avgBasis == TimingAvgBasis.perActiveDay
        ? (dist?.avgPnlPerActiveDayByMonth.values.toList() ?? [])
        : (dist?.avgPnlByMonth.values.toList() ?? []);
    final sessionAvgPnlData = avgBasis == TimingAvgBasis.perActiveDay
        ? (dist?.avgPnlPerActiveDayBySession.values.toList() ?? [])
        : (dist?.avgPnlBySession.values.toList() ?? []);

    final totalColorSign = totalPnl ?? sparklineSeriesSign(pnlSparklineData);
    final avgColorSign = avgPnl ?? sparklineSeriesSign(avgPnlSparklineData);

    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns = constraints.maxWidth >= 320;
        final compactCards = constraints.maxWidth < 520;
        final wide = constraints.maxWidth >= 900;
        final cards = [
          _KpiCard(
            title: 'Total P&L',
            compact: compactCards,
            value: totalPnl == null ? '—' : _signedInr(totalPnl),
            subtitle: totalPct == null
                ? null
                : '${totalPct >= 0 ? '↑' : '↓'} ${totalPct.abs().toStringAsFixed(1)}%',
            valueColor: totalPnl == null
                ? null
                : (totalPnl >= 0
                    ? context.statusSuccess
                    : context.statusError),
            subtitleColor: totalPct == null
                ? null
                : (totalPct >= 0
                    ? context.statusSuccess
                    : context.statusError),
            sparkline: pnlSparklineData.isEmpty
                ? null
                : AmSparklineChart(
                    data: pnlSparklineData,
                    color: totalColorSign >= 0
                        ? context.statusSuccess
                        : context.statusError,
                  ),
          ),
          _KpiCard(
            title: timingAvgKpiTitle(avgBasis),
            compact: compactCards,
            value: avgPnl == null ? '—' : _signedInr(avgPnl),
            subtitle: avgBasis == TimingAvgBasis.perActiveDay &&
                    dist != null &&
                    dist.activeTradingDaysCount > 0
                ? '${dist.activeTradingDaysCount} active days'
                : null,
            valueColor: avgPnl == null
                ? null
                : (avgPnl >= 0
                    ? context.statusSuccess
                    : context.statusError),
            sparkline: avgPnlSparklineData.isEmpty
                ? null
                : AmSparklineChart(
                    data: avgPnlSparklineData,
                    color: avgColorSign >= 0
                        ? context.statusSuccess
                        : context.statusError,
                  ),
          ),
          _KpiCard(
            title: 'Win Rate',
            compact: compactCards,
            value: winRate == null ? '—' : '${winRate.toStringAsFixed(1)}%',
            valueColor: winRate == null
                ? null
                : (winRate >= 50
                    ? context.statusSuccess
                    : context.statusError),
            subtitle: (wins != null && losses != null)
                ? '$wins wins / $losses losses'
                : null,
            sparkline: (wins != null &&
                    losses != null &&
                    (wins + losses) > 0)
                ? AmDonutSparkline(
                    value: wins.toDouble(),
                    total: (wins + losses).toDouble(),
                    color: winRate != null && winRate >= 50
                        ? context.statusSuccess
                        : context.statusError,
                    backgroundColor: (winRate != null && winRate >= 50
                            ? context.statusSuccess
                            : context.statusError)
                        .withValues(alpha: 0.2),
                  )
                : null,
          ),
          _KpiCard(
            title: 'Best Session',
            compact: compactCards,
            value: bestLabel ?? '—',
            subtitle: bestSub,
            valueColor: bestLabel == null ? null : context.statusSuccess,
            subtitleColor: bestLabel == null ? null : context.statusSuccess,
            sparkline: sessionAvgPnlData.isEmpty
                ? null
                : AmBarSparkline(
                    data: sessionAvgPnlData,
                    positiveColor: context.statusSuccess,
                    negativeColor: context.statusError,
                  ),
          ),
          _KpiCard(
            title: 'Avg Hold Time',
            compact: compactCards,
            value: holdMinutes == null ? '—' : formatHoldDuration(holdMinutes),
            subtitle: 'Across all trades',
            sparkline: Icon(
              Icons.schedule,
              size: 40,
              color: context.colors.textSecondary.withValues(alpha: 0.25),
            ),
          ),
        ];

        if (wide && !compact) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                if (i > 0) const SizedBox(width: AppSpacing.sm),
                Expanded(child: cards[i]),
              ],
            ],
          );
        }

        // The embedded pane can be much narrower than the device viewport.
        // Hide sparklines there and retain readable two-column metric cards.
        final columns = twoColumns ? 2 : 1;
        final cardWidth = columns == 2
            ? (constraints.maxWidth - AppSpacing.sm) / 2
            : constraints.maxWidth;
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (var i = 0; i < cards.length; i++)
              SizedBox(
                width: (i == cards.length - 1 || columns == 1)
                    ? constraints.maxWidth
                    : cardWidth,
                height: 112,
                child: cards[i],
              ),
          ],
        );
      },
    );
  }

  static String _signedInr(double value) {
    final formatted = _inr.format(value.abs());
    if (value > 0) return '+$formatted';
    if (value < 0) return '-$formatted';
    return formatted;
  }
}

String formatHoldDuration(double minutes) {
  if (minutes < 60) {
    final m = minutes.round();
    return '${m}m';
  }
  if (minutes < 24 * 60) {
    final h = minutes ~/ 60;
    final m = (minutes % 60).round();
    if (m == 0) return '${h}h';
    return '${h}h ${m}m';
  }
  final days = minutes / (24 * 60);
  return '${days.toStringAsFixed(1)}d';
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.title,
    required this.value,
    this.subtitle,
    this.valueColor,
    this.subtitleColor,
    this.sparkline,
    this.compact = false,
  });

  final String title;
  final String value;
  final String? subtitle;
  final Color? valueColor;
  final Color? subtitleColor;
  final Widget? sparkline;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    // AppCard chrome + sparkline slot (AmStatCard has no trailing chart slot).
    return AppCard(
      elevation: 0,
      backgroundColor: colors.cardSurface,
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Text(
                      title,
                      style: context.text.caption(compact: true).copyWith(
                            color: colors.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                    ),
                    const SizedBox(width: AppSpacing.xxs),
                    Icon(
                      Icons.info_outline,
                      size: 12,
                      color: colors.textSecondary.withValues(alpha: 0.6),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  value,
                  style: context.text.heroTitle(compact: true).copyWith(
                        fontWeight: FontWeight.bold,
                        color: valueColor ?? colors.textPrimary,
                        height: 1.1,
                      ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    subtitle!,
                    style: context.text.caption(compact: true).copyWith(
                          color: subtitleColor ?? colors.textSecondary,
                        ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          if (sparkline != null && !compact) ...[
            const SizedBox(width: AppSpacing.sm),
            SizedBox(
              width: 64,
              height: 56,
              child: Center(child: sparkline!),
            ),
          ],
        ],
      ),
    );
  }
}

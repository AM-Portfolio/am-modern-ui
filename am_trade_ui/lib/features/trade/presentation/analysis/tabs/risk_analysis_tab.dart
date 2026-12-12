import 'package:am_common/am_common.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../internal/domain/entities/metrics/performance_metrics.dart';
import '../../../internal/domain/entities/metrics/risk_metrics.dart';
import '../../../internal/domain/entities/metrics/trade_metrics_response.dart';
import '../widgets/analysis_shared_widgets.dart';

/// Risk-adjusted return, drawdown, capital sizing, and holding-duration attribution tab.
class RiskAnalysisTab extends ConsumerWidget {
  final TradeMetricsResponse response;
  final String? rangeLabel;
  final VoidCallback? onResetFilters;

  const RiskAnalysisTab({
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
    final risk = response.riskMetrics;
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

    return SingleChildScrollView(
      padding: EdgeInsets.only(bottom: compact ? AppSpacing.lg : AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RealizedScopePill(
            closedCount: closedCount,
            excludedOpenCount: excludedOpen,
            compact: compact,
          ),
          const SizedBox(height: AppSpacing.md),
          _buildRiskKpiGrid(
            context: context,
            compact: compact,
            currency: currency,
            perf: perf,
            risk: risk,
          ),
          const SizedBox(height: AppSpacing.md),
          if (compact) ...[
            _CapitalPreservationCard(
              perf: perf,
              risk: risk,
              currency: currency,
              compact: compact,
            ),
            const SizedBox(height: AppSpacing.md),
            AnalysisBreakdownCard(
              title: 'Performance by Holding Duration',
              subtitle: 'Realized P&L & win rate across holding windows',
              rows: _buildBucketRows(
                counts: dist.tradesByDuration,
                profits: dist.profitByDuration,
                winRates: dist.winRateByDuration,
                descriptions: _durationDescriptions,
              ),
              expandableDescriptions: true,
              currency: currency,
              compact: compact,
            ),
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _CapitalPreservationCard(
                    perf: perf,
                    risk: risk,
                    currency: currency,
                    compact: compact,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: AnalysisBreakdownCard(
                    title: 'Performance by Holding Duration',
                    subtitle: 'Realized P&L & win rate across holding windows',
                    rows: _buildBucketRows(
                      counts: dist.tradesByDuration,
                      profits: dist.profitByDuration,
                      winRates: dist.winRateByDuration,
                      descriptions: _durationDescriptions,
                    ),
                    expandableDescriptions: true,
                    currency: currency,
                    compact: compact,
                  ),
                ),
              ],
            ),
          const SizedBox(height: AppSpacing.md),
          AnalysisBreakdownCard(
            title: 'Performance by Position Size',
            subtitle: 'P&L scaling across closed position capital tiers',
            rows: _buildBucketRows(
              counts: dist.tradesByPositionSize,
              profits: dist.profitByPositionSize,
              winRates: dist.winRateByPositionSize,
              descriptions: _positionSizeDescriptions,
            ),
            currency: currency,
            compact: compact,
          ),
        ],
      ),
    );
  }

  Widget _buildRiskKpiGrid({
    required BuildContext context,
    required bool compact,
    required CurrencyConfig currency,
    required PerformanceMetrics perf,
    required RiskMetrics risk,
  }) {
    final ddPctLabel = risk.maxDrawdownPercentage == null
        ? ''
        : '${formatSignedPercent(risk.maxDrawdownPercentage, decimals: 1)} peak · ';
    final varLabel = risk.valueAtRisk == null
        ? 'VaR —'
        : 'VaR ${formatSignedMoney(risk.valueAtRisk, currency: currency, showPositiveSign: false)}';

    final cards = [
      AnalysisKpiCard(
        label: 'Max Drawdown',
        value: risk.maxDrawdown > 0
            ? formatSignedMoney(-risk.maxDrawdown, currency: currency)
            : formatSignedMoney(0.0,
                currency: currency, showPositiveSign: false),
        subtitle:
            '${ddPctLabel}Calmar ${formatRatio(risk.calmarRatio)} · $varLabel',
        icon: Icons.south_east_rounded,
        accentColor: context.statusError,
        valueColor: risk.maxDrawdown > 0 ? context.statusError : null,
        compact: compact,
      ),
      AnalysisKpiCard(
        label: 'Sharpe Ratio',
        value: formatRatio(risk.sharpeRatio),
        subtitle: 'Sortino ${formatRatio(risk.sortinoRatio)}',
        icon: Icons.show_chart_rounded,
        accentColor: risk.sharpeRatio >= 1.0
            ? context.statusSuccess
            : (risk.sharpeRatio >= 0
                ? context.statusWarning
                : context.statusError),
        compact: compact,
      ),
      AnalysisKpiCard(
        label: 'Profit Consistency',
        value: formatSignedPercent(perf.profitConsistency),
        subtitle:
            'Daily StdDev ${formatSignedPercent(perf.returnStandardDeviation, decimals: 2)}',
        icon: Icons.equalizer_rounded,
        accentColor: (perf.profitConsistency ?? 0) >= 60
            ? context.statusSuccess
            : context.statusWarning,
        compact: compact,
      ),
      AnalysisKpiCard(
        label: 'Capital Sizing',
        value: formatSignedMoney(
          risk.averagePositionSize,
          currency: currency,
          showPositiveSign: false,
        ),
        subtitle:
            'Max size ${formatSignedMoney(risk.largestPositionSize, currency: currency, showPositiveSign: false)}',
        icon: Icons.shield_outlined,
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

  List<BreakdownBucketRow> _buildBucketRows({
    required Map<String, int> counts,
    required Map<String, double> profits,
    required Map<String, double> winRates,
    Map<String, String> descriptions = const {},
  }) {
    final keys = <String>{...counts.keys, ...profits.keys};
    final rows = keys.map((k) {
      return BreakdownBucketRow(
        label: k,
        count: counts[k] ?? 0,
        pnl: profits[k] ?? 0.0,
        winRate: winRates[k],
        description: descriptions[k],
      );
    }).toList();
    rows.sort((a, b) => b.pnl.compareTo(a.pnl));
    return rows;
  }

  static const _durationDescriptions = <String, String>{
    'INTRADAY_SHORT': 'Held for less than 1 hour.',
    'INTRADAY_LONG': 'Held from 1 hour up to 8 hours.',
    'SINGLE_DAY': 'Held from 8 hours up to 24 hours.',
    'LESS_THAN_WEEK': 'Held for 1 to 7 days.',
    'LESS_THAN_MONTH': 'Held for 7 to 30 days.',
    'LONG_TERM': 'Held for more than 30 days.',
    'UNKNOWN': 'The entry or exit timestamp was not available.',
  };

  static const _positionSizeDescriptions = <String, String>{
    'MICRO': 'Entry price × quantity below ₹1,000.',
    'SMALL': 'Entry price × quantity from ₹1,000 to ₹4,999.',
    'MEDIUM': 'Entry price × quantity from ₹5,000 to ₹19,999.',
    'LARGE': 'Entry price × quantity from ₹20,000 to ₹49,999.',
    'EXTRA_LARGE': 'Entry price × quantity of ₹50,000 or more.',
    'UNKNOWN': 'Entry price or quantity was not available.',
  };
}

class _CapitalPreservationCard extends StatelessWidget {
  final PerformanceMetrics perf;
  final RiskMetrics risk;
  final CurrencyConfig currency;
  final bool compact;

  const _CapitalPreservationCard({
    required this.perf,
    required this.risk,
    required this.currency,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final ruinColor = risk.probabilityOfRuin <= 5
        ? context.statusSuccess
        : (risk.probabilityOfRuin <= 20
            ? context.statusWarning
            : context.statusError);

    return AppCard(
      padding: EdgeInsets.all(compact ? AppSpacing.md : AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Capital Preservation & Tail Risk',
            style: context.text.sectionTitle(compact: compact),
          ),
          const SizedBox(height: 2),
          Text(
            'Drawdown recovery cushion and downside sensitivity across realized exits',
            style: context.text.caption(compact: compact).copyWith(
                  color: colors.textSecondary,
                ),
          ),
          const SizedBox(height: AppSpacing.md),
          _RiskDetailRow(
            label: 'Value at Risk (95% daily)',
            value: formatSignedMoney(
              risk.valueAtRisk,
              currency: currency,
              showPositiveSign: false,
            ),
            compact: compact,
          ),
          const SizedBox(height: AppSpacing.xs),
          _RiskDetailRow(
            label: 'Probability of Ruin',
            value: formatSignedPercent(risk.probabilityOfRuin, decimals: 2),
            valueColor: ruinColor,
            compact: compact,
          ),
          const SizedBox(height: AppSpacing.xs),
          _RiskDetailRow(
            label: 'Consecutive Losses to 50% Drawdown',
            value: (risk.consecutiveLossesToRuin == null ||
                    risk.consecutiveLossesToRuin! <= 0)
                ? '—'
                : '${risk.consecutiveLossesToRuin}',
            compact: compact,
          ),
          const SizedBox(height: AppSpacing.xs),
          _RiskDetailRow(
            label: 'Calmar Ratio (Return / Max DD)',
            value: formatRatio(risk.calmarRatio),
            compact: compact,
          ),
          const SizedBox(height: AppSpacing.xs),
          _RiskDetailRow(
            label: 'Return on Capital',
            value: formatSignedPercent(perf.returnOnCapital, showSign: true),
            valueColor: perf.returnOnCapital >= 0
                ? context.statusSuccess
                : context.statusError,
            compact: compact,
          ),
        ],
      ),
    );
  }
}

class _RiskDetailRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final bool compact;

  const _RiskDetailRow({
    required this.label,
    required this.value,
    this.valueColor,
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
            color: valueColor ?? context.colors.textPrimary,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

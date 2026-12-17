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
    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < 720;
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

      final capitalCard = _CapitalPreservationCard(
        perf: perf,
        risk: risk,
        currency: currency,
        compact: compact,
      );
      final durationCard = _RiskBreakdownCard(
        title: 'Performance by Holding Duration',
        headerIcon: Icons.schedule_rounded,
        infoTooltip:
            'Compare realized results by how long trades were held. Tap a row for its holding window.',
        subtitle: 'Realized results grouped by how long trades were held.',
        rows: _buildBucketRows(
          counts: dist.tradesByDuration,
          profits: dist.profitByDuration,
          winRates: dist.winRateByDuration,
          descriptions: _durationDescriptions,
        ),
        currency: currency,
        compact: compact,
      );
      final positionSizeCard = _RiskBreakdownCard(
        compactRows: true,
        title: 'Performance by Position Size',
        headerIcon: Icons.stacked_bar_chart_rounded,
        infoTooltip:
            'Compare realized profit, trade count and win rate across entry capital sizes.',
        subtitle: 'How positions of different entry sizes performed.',
        rows: _buildBucketRows(
          counts: dist.tradesByPositionSize,
          profits: dist.profitByPositionSize,
          winRates: dist.winRateByPositionSize,
          descriptions: _positionSizeDescriptions,
        ),
        currency: currency,
        compact: compact,
      );

      return SingleChildScrollView(
        padding:
            EdgeInsets.only(bottom: compact ? AppSpacing.lg : AppSpacing.xl),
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
              capitalCard,
              const SizedBox(height: AppSpacing.md),
              durationCard,
              const SizedBox(height: AppSpacing.md),
              positionSizeCard,
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        capitalCard,
                        const SizedBox(height: AppSpacing.md),
                        positionSizeCard,
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(child: durationCard),
                ],
              ),
          ],
        ),
      );
    });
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
      _RiskSummaryCard(
        label: 'Max Drawdown',
        value: risk.maxDrawdown > 0
            ? formatSignedMoney(-risk.maxDrawdown, currency: currency)
            : formatSignedMoney(0.0,
                currency: currency, showPositiveSign: false),
        subtitle:
            '${ddPctLabel}Calmar ${formatRatio(risk.calmarRatio)} · $varLabel',
        icon: Icons.south_east_rounded,
        compact: compact,
      ),
      _RiskSummaryCard(
        label: 'Sharpe Ratio',
        value: formatRatio(risk.sharpeRatio),
        subtitle: 'Sortino ${formatRatio(risk.sortinoRatio)}',
        icon: Icons.show_chart_rounded,
        compact: compact,
      ),
      _RiskSummaryCard(
        label: 'Profit Consistency',
        value: formatSignedPercent(perf.profitConsistency),
        subtitle:
            'Daily StdDev ${formatSignedPercent(perf.returnStandardDeviation, decimals: 2)}',
        icon: Icons.equalizer_rounded,
        compact: compact,
      ),
      _RiskSummaryCard(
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

    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth >= 1000
          ? 4
          : (constraints.maxWidth >= 360 ? 2 : 1);
      return _equalRiskRows(cards, columns, AppSpacing.md);
    });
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
        label: _bucketLabels[k] ?? k,
        count: counts[k] ?? 0,
        pnl: profits[k] ?? 0.0,
        winRate: winRates[k],
        description: descriptions[k],
      );
    }).toList();
    rows.sort((a, b) => b.pnl.compareTo(a.pnl));
    return rows;
  }

  static const _bucketLabels = <String, String>{
    'INTRADAY_SHORT': 'Under 1 hour',
    'INTRADAY_LONG': '1-8 hours',
    'SINGLE_DAY': '8-24 hours',
    'LESS_THAN_WEEK': '1-7 days',
    'LESS_THAN_MONTH': '7-30 days',
    'LONG_TERM': 'Over 30 days',
    'MICRO': 'Micro positions',
    'SMALL': 'Small positions',
    'MEDIUM': 'Medium positions',
    'LARGE': 'Large positions',
    'EXTRA_LARGE': 'Extra large positions',
    'UNKNOWN': 'Not available',
  };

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
    final accent = ModuleColorProvider.of(context);
    final tiles = [
      _RiskMetricTile(
        label: 'Probability of Ruin',
        value: formatSignedPercent(risk.probabilityOfRuin, decimals: 2),
        explanation: 'Model estimate, not a guarantee',
        tooltip:
            'Estimated risk of ruin based on historical trading results. A low estimate does not mean future losses are impossible.',
        icon: Icons.shield_outlined,
        color: accent,
        compact: compact,
      ),
      _RiskMetricTile(
        label: 'Losses to 50% drawdown',
        value: (risk.consecutiveLossesToRuin == null ||
                risk.consecutiveLossesToRuin! <= 0)
            ? '\u2014'
            : '${risk.consecutiveLossesToRuin}',
        explanation: 'Estimated consecutive losing trades',
        tooltip:
            'Estimated consecutive losses needed to lose half the capital under the model assumptions. This is not a safe loss allowance.',
        icon: Icons.trending_down_rounded,
        color: accent,
        compact: compact,
      ),
      _RiskMetricTile(
        label: 'Calmar Ratio',
        value: formatRatio(risk.calmarRatio),
        explanation: 'Return relative to maximum drawdown',
        tooltip:
            'Return divided by maximum drawdown. Higher values indicate more return for the drawdown experienced.',
        icon: Icons.balance_rounded,
        color: accent,
        compact: compact,
      ),
      _RiskMetricTile(
        label: 'Return on Capital',
        value: formatSignedPercent(perf.returnOnCapital, showSign: true),
        explanation: 'Realized return on trading capital',
        tooltip:
            'Realized return on capital for the selected closed trades and date range.',
        icon: Icons.account_balance_wallet_outlined,
        color: accent,
        compact: compact,
      ),
    ];

    return AnalysisGlassSurface(
      padding: EdgeInsets.all(compact ? AppSpacing.md : AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AnalysisGlassSurface(
                isNested: true,
                accentTint: accent,
                borderRadius: AppRadii.input,
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: Icon(Icons.shield_outlined, color: accent),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Capital Preservation & Tail Risk',
                        style: context.text.sectionTitle(compact: compact)),
                    const SizedBox(height: AppSpacing.xs),
                    Text('Understand potential losses and capital resilience',
                        style: context.text
                            .caption(compact: compact)
                            .copyWith(color: colors.textSecondary)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          AnalysisGlassSurface(
            isNested: true,
            accentTint: accent,
            borderRadius: AppRadii.input,
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(children: [
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(
                        formatSignedMoney(risk.valueAtRisk,
                            currency: currency, showPositiveSign: false),
                        style: context.text
                            .sectionTitle(compact: compact)
                            .copyWith(
                                color: accent, fontWeight: FontWeight.w800)),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                        'Estimated daily loss threshold - losses can exceed this',
                        style: context.text
                            .caption(compact: compact)
                            .copyWith(color: colors.textSecondary)),
                  ])),
              const SizedBox(width: AppSpacing.sm),
              _RiskPill(
                  label: '95% daily VaR', color: accent, compact: compact),
              AnalysisInfoTip(
                  message:
                      'Historical daily Value at Risk at 95% confidence. This is not a maximum loss; larger losses remain possible.'),
            ]),
          ),
          const SizedBox(height: AppSpacing.sm),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 600
                  ? 4
                  : (constraints.maxWidth >= 280 ? 2 : 1);
              return _equalRiskRows(tiles, columns, AppSpacing.sm);
            },
          ),
        ],
      ),
    );
  }
}

class _RiskMetricTile extends StatelessWidget {
  final String label;
  final String value;
  final String explanation;
  final String tooltip;
  final IconData icon;
  final Color color;
  final bool compact;

  const _RiskMetricTile({
    required this.label,
    required this.value,
    required this.explanation,
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    return AnalysisGlassSurface(
      isNested: true,
      accentTint: color,
      borderRadius: AppRadii.input,
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
              child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value,
                      style: context.text
                          .sectionTitle(compact: compact)
                          .copyWith(
                              color: color, fontWeight: FontWeight.w800)))),
          AnalysisInfoTip(message: tooltip),
        ]),
        const SizedBox(height: AppSpacing.sm),
        Text(label, style: context.text.label(compact: compact)),
        const SizedBox(height: AppSpacing.xs),
        Text(explanation,
            style: context.text
                .caption(compact: compact)
                .copyWith(color: context.colors.textSecondary)),
      ]),
    );
  }
}

Widget _equalRiskRows(List<Widget> cards, int columns, double gap) {
  return Column(children: [
    for (var start = 0; start < cards.length; start += columns) ...[
      if (start > 0) SizedBox(height: gap),
      IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var offset = 0; offset < columns; offset++) ...[
          if (offset > 0) SizedBox(width: gap),
          Expanded(
              child: start + offset < cards.length
                  ? cards[start + offset]
                  : const SizedBox.shrink()),
        ],
      ])),
    ],
  ]);
}

class _RiskSummaryCard extends StatelessWidget {
  final String label, value, subtitle;
  final IconData icon;
  final bool compact;
  const _RiskSummaryCard(
      {required this.label,
      required this.value,
      required this.subtitle,
      required this.icon,
      required this.compact});
  @override
  Widget build(BuildContext context) {
    final accent = ModuleColorProvider.of(context);
    return AnalysisGlassSurface(
        accentTint: accent,
        padding: EdgeInsets.all(compact ? AppSpacing.sm : AppSpacing.md),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AnalysisGlassSurface(
              isNested: true,
              accentTint: accent,
              borderRadius: AppRadii.input,
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Icon(icon, color: accent, size: compact ? 18 : 24)),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(label, style: context.text.label(compact: compact)),
                const SizedBox(height: AppSpacing.xs),
                FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(value,
                        style: context.text
                            .sectionTitle(compact: compact)
                            .copyWith(
                                color: accent, fontWeight: FontWeight.w800))),
                const SizedBox(height: AppSpacing.xs),
                Text(subtitle,
                    style: context.text
                        .caption(compact: compact)
                        .copyWith(color: context.colors.textSecondary)),
              ])),
        ]));
  }
}

class _RiskPill extends StatelessWidget {
  final String label;
  final Color color;
  final bool compact;
  const _RiskPill(
      {required this.label, required this.color, required this.compact});
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
      decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12), borderRadius: AppRadii.chip),
      child: Text(label,
          style: context.text
              .label(compact: compact)
              .copyWith(color: color, fontWeight: FontWeight.w700)));
}

class _RiskBreakdownCard extends StatelessWidget {
  final String title, subtitle, infoTooltip;
  final IconData headerIcon;
  final List<BreakdownBucketRow> rows;
  final CurrencyConfig currency;
  final bool compact, compactRows;
  const _RiskBreakdownCard(
      {required this.title,
      required this.subtitle,
      required this.infoTooltip,
      required this.headerIcon,
      required this.rows,
      required this.currency,
      required this.compact,
      this.compactRows = false});
  @override
  Widget build(BuildContext context) {
    final accent = ModuleColorProvider.of(context);
    final maxPnl = rows.fold<double>(
        0, (value, row) => row.pnl.abs() > value ? row.pnl.abs() : value);
    return AnalysisGlassSurface(
        padding: EdgeInsets.all(compact ? AppSpacing.md : AppSpacing.lg),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            AnalysisGlassSurface(
                isNested: true,
                accentTint: accent,
                borderRadius: AppRadii.input,
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: Icon(headerIcon, color: accent)),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(title,
                      style: context.text.sectionTitle(compact: compact)),
                  const SizedBox(height: AppSpacing.xs),
                  Text(subtitle,
                      style: context.text
                          .caption(compact: compact)
                          .copyWith(color: context.colors.textSecondary)),
                ])),
            AnalysisInfoTip(message: infoTooltip),
          ]),
          const SizedBox(height: AppSpacing.md),
          if (rows.isEmpty)
            Text('No breakdown data available for this selection.',
                style: context.text.bodyMuted(compact: compact)),
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              SizedBox(height: compactRows ? AppSpacing.xs : AppSpacing.sm),
            _RiskBucketTile(
                key: ValueKey(rows[i].label),
                row: rows[i],
                maxPnl: maxPnl,
                currency: currency,
                compact: compact,
                compactRow: compactRows),
          ],
        ]));
  }
}

class _RiskBucketTile extends StatefulWidget {
  final BreakdownBucketRow row;
  final double maxPnl;
  final CurrencyConfig currency;
  final bool compact, compactRow;
  const _RiskBucketTile(
      {super.key,
      required this.row,
      required this.maxPnl,
      required this.currency,
      required this.compact,
      required this.compactRow});
  @override
  State<_RiskBucketTile> createState() => _RiskBucketTileState();
}

class _RiskBucketTileState extends State<_RiskBucketTile> {
  bool expanded = false;
  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    final colors = context.colors;
    final accent = ModuleColorProvider.of(context);
    final details = '${row.count} trade${row.count == 1 ? '' : 's'}'
        '${row.winRate == null ? '' : '  /  ${row.winRate!.toStringAsFixed(0)}% win rate'}';
    return Semantics(
        button: true,
        expanded: expanded,
        child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: AppRadii.input,
              onTap: () => setState(() => expanded = !expanded),
              child: AnalysisGlassSurface(
                  isNested: true,
                  borderRadius: AppRadii.input,
                  padding: EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: widget.compactRow
                          ? AppSpacing.sm + 3
                          : AppSpacing.md),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(children: [
                          if (widget.compactRow) ...[
                            Container(
                                padding: const EdgeInsets.all(AppSpacing.xs),
                                decoration: BoxDecoration(
                                    color: accent.withValues(alpha: 0.08),
                                    borderRadius: AppRadii.input),
                                child: Icon(Icons.bar_chart_rounded,
                                    size: 18, color: accent)),
                            const SizedBox(width: AppSpacing.sm),
                          ],
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text(row.label,
                                    style: context.text
                                        .label(compact: widget.compact)
                                        .copyWith(fontWeight: FontWeight.w700)),
                                if (!widget.compactRow) ...[
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(details,
                                      style: context.text
                                          .caption(compact: widget.compact)
                                          .copyWith(
                                              color: colors.textSecondary)),
                                ],
                              ])),
                          const SizedBox(width: AppSpacing.sm),
                          _RiskPill(
                              label: formatSignedMoney(row.pnl,
                                  currency: widget.currency),
                              color: accent,
                              compact: widget.compact),
                          const SizedBox(width: AppSpacing.xs),
                          Icon(
                              expanded
                                  ? Icons.expand_less_rounded
                                  : Icons.chevron_right_rounded,
                              size: 18,
                              color: colors.textSecondary),
                        ]),
                        if (!widget.compactRow) ...[
                          const SizedBox(height: AppSpacing.sm),
                          Semantics(
                              label:
                                  'Absolute realized profit or loss relative to the largest holding bucket',
                              child: ClipRRect(
                                  borderRadius: AppRadii.chip,
                                  child: LinearProgressIndicator(
                                      minHeight: 7,
                                      value: widget.maxPnl == 0
                                          ? 0
                                          : (row.pnl.abs() / widget.maxPnl)
                                              .clamp(0.0, 1.0),
                                      color: accent,
                                      backgroundColor: colors.border
                                          .withValues(alpha: 0.35)))),
                        ],
                        if (expanded) ...[
                          const SizedBox(height: AppSpacing.sm),
                          if (widget.compactRow)
                            Text(details,
                                style: context.text
                                    .caption(compact: widget.compact)
                                    .copyWith(color: colors.textSecondary)),
                          if (row.description != null)
                            Text(row.description!,
                                style: context.text
                                    .caption(compact: widget.compact)
                                    .copyWith(color: colors.textSecondary)),
                        ],
                      ])),
            )));
  }
}

import 'package:am_design_system/am_design_system.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../models/trade_holding_view_model.dart';

/// Chart card for an individual trade holding.
///
/// Renders [LineChart] when real [pricePoints] are provided; otherwise shows a
/// themed summary of recorded entry/exit/current prices without fabricated data.
class TradeDetailChartSection extends StatelessWidget {
  const TradeDetailChartSection({
    required this.trade,
    this.pricePoints,
    super.key,
  });

  final TradeHoldingViewModel trade;
  final List<FlSpot>? pricePoints;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade;
    final chartColor = trade.isProfit
        ? colors.marketPositiveIndicator
        : colors.marketNegativeIndicator;
    final hasSeries = pricePoints != null && pricePoints!.isNotEmpty;

    return Container(
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        0,
      ),
      height: 320,
      decoration: BoxDecoration(
        color: colors.cardSurface.withValues(alpha: 0.72),
        borderRadius: AppRadii.card,
        border: Border.all(color: colors.border.withValues(alpha: 0.45)),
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
              children: [
                Icon(Icons.show_chart_rounded, size: 18, color: accent),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    '${trade.displaySymbol} Price Trajectory',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.sectionTitle(compact: true).copyWith(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: colors.border.withValues(alpha: 0.3)),
          Expanded(
            child: hasSeries
                ? Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.md),
                    child: LineChart(
                      LineChartData(
                        gridData: const FlGridData(show: false),
                        titlesData: const FlTitlesData(show: false),
                        borderData: FlBorderData(show: false),
                        lineBarsData: [
                          LineChartBarData(
                            spots: pricePoints!,
                            isCurved: true,
                            color: chartColor,
                            barWidth: 3,
                            isStrokeCapRound: true,
                            dotData: const FlDotData(show: false),
                            belowBarData: BarAreaData(
                              show: true,
                              gradient: LinearGradient(
                                colors: [
                                  chartColor.withValues(alpha: 0.28),
                                  chartColor.withValues(alpha: 0.0),
                                ],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.candlestick_chart_outlined,
                            size: 36,
                            color: colors.textTertiary,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            'Historical intraday chart not loaded',
                            style: context.text.label().copyWith(
                                  color: colors.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Entry: ${trade.displayEntryPrice}  •  '
                            'Current: ${trade.displayCurrentPrice}  •  '
                            'Exit: ${trade.displayExitPrice}',
                            textAlign: TextAlign.center,
                            style: context.text.caption().copyWith(
                                  color: colors.textSecondary,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

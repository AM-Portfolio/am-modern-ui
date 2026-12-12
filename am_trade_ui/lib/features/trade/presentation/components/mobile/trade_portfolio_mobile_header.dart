import 'package:flutter/material.dart';
import 'package:am_design_system/am_design_system.dart';

/// Compact portfolio discovery summary — full-width equal columns.
/// Layout per metric: icon + label on top, value centered below.
class TradePortfolioMobileHeader extends StatelessWidget {
  const TradePortfolioMobileHeader({
    required this.portfolioCount,
    required this.totalValue,
    required this.profitableCount,
    required this.totalTrades,
    required this.totalNetProfitLoss,
    required this.totalUnrealizedPnL,
    required this.avgWinRate,
    super.key,
    this.onRefresh,
    this.liveSummaryPending = false,
    this.hasRealizedHistory = true,
  });

  final int portfolioCount;
  final double totalValue;
  final int profitableCount;
  final int totalTrades;
  final double totalNetProfitLoss;
  final double totalUnrealizedPnL;
  final double avgWinRate;
  final VoidCallback? onRefresh;
  final bool liveSummaryPending;
  final bool hasRealizedHistory;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? context.textMuted : context.textSecondary;
    final realizedColor = totalNetProfitLoss >= 0
        ? context.marketPositive
        : context.marketNegative;
    final liveColor = totalUnrealizedPnL >= 0
        ? context.marketPositive
        : context.marketNegative;

    // Keep unused discovery stats available for API compatibility.
    assert(profitableCount >= 0 && totalTrades >= 0 && avgWinRate >= 0);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isDark
              ? context.colors.actionPrimaryFg.withValues(alpha: 0.05)
              : context.shadow(0.04),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark
                ? context.colors.actionPrimaryFg.withValues(alpha: 0.08)
                : context.shadow(0.08),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: _buildMetricColumn(
                icon: Icons.account_balance_wallet_rounded,
                label: 'Value',
                value: liveSummaryPending ? '…' : '₹${_formatNum(totalValue)}',
                color: context.statusInfo,
                muted: muted,
              ),
            ),
            Expanded(
              child: _buildMetricColumn(
                icon: totalNetProfitLoss >= 0
                    ? Icons.trending_up_rounded
                    : Icons.trending_down_rounded,
                label: 'Realized',
                value: hasRealizedHistory
                    ? '${totalNetProfitLoss >= 0 ? '+' : ''}₹${_formatNum(totalNetProfitLoss)}'
                    : '—',
                color: hasRealizedHistory ? realizedColor : muted,
                muted: muted,
              ),
            ),
            Expanded(
              child: _buildMetricColumn(
                icon: totalUnrealizedPnL >= 0
                    ? Icons.show_chart_rounded
                    : Icons.trending_down_rounded,
                label: 'Live P&L',
                value: liveSummaryPending
                    ? '…'
                    : '${totalUnrealizedPnL >= 0 ? '+' : ''}₹${_formatNum(totalUnrealizedPnL)}',
                color: liveColor,
                muted: muted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatNum(double v) {
    // Keep mobile summary values consistent with the full-number format used
    // throughout the portfolio UI instead of displaying M/k abbreviations.
    return StringUtils.formatCurrencyExact(v, symbol: '', decimals: 0);
  }

  Widget _buildMetricColumn({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
    required Color muted,
  }) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: muted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: color,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';

import '../../../internal/domain/entities/trade_summary.dart';

class TradeSummaryTemplate extends StatelessWidget {
  const TradeSummaryTemplate({
    required this.summary,
    required this.isLoading,
    super.key,
    this.errorMessage,
    this.onRefresh,
    this.isWebView = true,
  });
  final TradeSummary summary;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback? onRefresh;
  final bool isWebView;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade;

    if (isLoading) {
      return Center(child: CircularProgressIndicator(color: accent));
    }

    if (errorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 48, color: colors.statusError),
            const SizedBox(height: AppSpacing.md),
            Text(errorMessage!, style: TextStyle(color: colors.statusError)),
            if (onRefresh != null) ...[
              const SizedBox(height: AppSpacing.md),
              AppButton(
                text: 'Retry',
                icon: Icons.refresh_rounded,
                type: AppButtonType.primary,
                backgroundColor: accent,
                textColor: colors.actionPrimaryFg,
                height: 40,
                onPressed: onRefresh,
              ),
            ],
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildOverviewCards(context),
          const SizedBox(height: AppSpacing.lg),
          _buildSectorAllocation(context),
          const SizedBox(height: AppSpacing.lg),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _buildTopGainers(context)),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: _buildTopLosers(context)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOverviewCards(BuildContext context) {
    final colors = context.colors;
    final metrics = summary.metrics;
    final isPositive = (metrics.netProfitLoss ?? 0) >= 0;

    return Row(
      children: [
        Expanded(
          child: _buildSummaryCard(
            context,
            title: 'Total Trades',
            value: '${metrics.totalTrades}',
            subtitle: '${metrics.openPositions} open positions',
            color: colors.statusInfo,
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: _buildSummaryCard(
            context,
            title: 'Net P&L',
            value:
                '${isPositive ? '+' : ''}\$${(metrics.netProfitLoss ?? 0).toStringAsFixed(2)}',
            subtitle:
                '${isPositive ? '+' : ''}${(metrics.netProfitLossPercentage ?? 0).toStringAsFixed(2)}%',
            color: isPositive ? colors.statusSuccess : colors.statusError,
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: _buildSummaryCard(
            context,
            title: 'Win Rate',
            value: '${(metrics.winRate ?? 0).toStringAsFixed(1)}%',
            subtitle: '${metrics.winningTrades}W / ${metrics.losingTrades}L',
            color: (metrics.winRate ?? 0) >= 50
                ? colors.statusSuccess
                : colors.statusWarning,
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryCard(
    BuildContext context, {
    required String title,
    required String value,
    required String subtitle,
    required Color color,
  }) {
    final colors = context.colors;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: context.text.label().copyWith(color: colors.textSecondary),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              value,
              style: context.text.heroTitle(compact: true).copyWith(
                    color: color,
                  ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              subtitle,
              style: context.text.caption().copyWith(color: colors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectorAllocation(BuildContext context) {
    final colors = context.colors;
    if (summary.assetAllocations == null || summary.assetAllocations!.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Asset Allocation',
                style: context.text.sectionTitle(compact: true),
              ),
              const SizedBox(height: AppSpacing.md),
              Center(
                child: Text(
                  'Asset allocation data will be available soon',
                  style: context.text.bodyMuted(),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Asset Allocation',
              style: context.text.sectionTitle(compact: true),
            ),
            const SizedBox(height: AppSpacing.md),
            ...summary.assetAllocations!.map(
              (allocation) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          allocation.assetType,
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                        Text(
                          '${allocation.percentage.toStringAsFixed(1)}%',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    LinearProgressIndicator(
                      value: allocation.percentage / 100,
                      backgroundColor: colors.surface,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        _getAssetColor(context, allocation.assetType),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      '\$${allocation.value.toStringAsFixed(2)} • ${allocation.count} assets',
                      style: context.text
                          .caption()
                          .copyWith(color: colors.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopGainers(BuildContext context) {
    final colors = context.colors;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Top Gainers',
              style: context.text.sectionTitle(compact: true),
            ),
            const SizedBox(height: AppSpacing.md),
            if (summary.topGainers.isEmpty)
              Text('No gainers', style: context.text.bodyMuted())
            else
              ...summary.topGainers.map(
                (mover) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(mover.symbol),
                  subtitle: Text(mover.name),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '+\$${mover.change.toStringAsFixed(2)}',
                        style: TextStyle(
                          color: colors.statusSuccess,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '+${mover.changePercentage.toStringAsFixed(2)}%',
                        style: TextStyle(
                          color: colors.statusSuccess,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopLosers(BuildContext context) {
    final colors = context.colors;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Top Losers',
              style: context.text.sectionTitle(compact: true),
            ),
            const SizedBox(height: AppSpacing.md),
            if (summary.topLosers.isEmpty)
              Text('No losers', style: context.text.bodyMuted())
            else
              ...summary.topLosers.map(
                (mover) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(mover.symbol),
                  subtitle: Text(mover.name),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '\$${mover.change.toStringAsFixed(2)}',
                        style: TextStyle(
                          color: colors.statusError,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '${mover.changePercentage.toStringAsFixed(2)}%',
                        style: TextStyle(
                          color: colors.statusError,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Color _getAssetColor(BuildContext context, String assetType) {
    final colors = context.colors;
    final palette = {
      'Stocks': colors.statusInfo,
      'Equity': colors.statusInfo,
      'Bonds': colors.statusSuccess,
      'Fixed Income': colors.statusSuccess,
      'Crypto': colors.statusWarning,
      'Cryptocurrency': colors.statusWarning,
      'Commodities': colors.promotionalHighlight,
      'Real Estate': ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade,
      'Cash': colors.marketPositiveIndicator,
      'Options': colors.statusError,
      'Futures': colors.marketNegativeIndicator,
      'ETFs': colors.aiUsageUsed,
      'Mutual Funds': colors.actionPrimaryBg,
    };
    return palette[assetType] ?? colors.statusNeutral;
  }
}

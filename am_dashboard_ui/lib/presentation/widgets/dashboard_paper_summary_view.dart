import 'package:am_dashboard_ui/presentation/providers/dashboard_paper_wallet_provider.dart';
import 'package:am_dashboard_ui/presentation/shared/widgets/glass_card.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

final NumberFormat _priceFormat = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
);

/// Theme-aware Paper Trading summary rendered on the main dashboard when the
/// user selects **Paper** in `DashboardPortfolioSelector`.
class DashboardPaperSummaryView extends ConsumerWidget {
  const DashboardPaperSummaryView({
    super.key,
    this.onOpenPaper,
    this.compact = false,
  });

  final VoidCallback? onOpenPaper;
  final bool compact;

  void _refresh(WidgetRef ref, DashboardPaperWallet? wallet) {
    ref.invalidate(dashboardPaperWalletProvider);
    if (wallet != null && wallet.walletId.isNotEmpty) {
      ref.invalidate(dashboardPaperPositionsProvider(wallet.walletId));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final walletAsync = ref.watch(dashboardPaperWalletProvider);
    final wallet = walletAsync.asData?.value;
    final positionsAsync = (wallet != null && wallet.walletId.isNotEmpty)
        ? ref.watch(dashboardPaperPositionsProvider(wallet.walletId))
        : const AsyncValue<List<DashboardPaperPosition>>.data([]);
    final positions = positionsAsync.asData?.value ?? const [];
    final totalInvested = positions.fold<double>(
      0,
      (sum, position) => sum + position.investedValue,
    );

    final colors = context.colors;
    final accent = ModuleColors.market;

    return Column(
      key: const Key('dashboard-paper-summary-view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PaperHeaderCard(
          accent: accent,
          compact: compact,
          onOpenPaper: onOpenPaper,
          onRefresh: () => _refresh(ref, wallet),
        ),
        const SizedBox(height: AppSpacing.md),
        if (walletAsync.isLoading && wallet == null)
          AmGlassCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
              child: Center(
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: ModuleColors.dashboard,
                ),
              ),
            ),
          )
        else if (wallet == null)
          _EmptyPaperWalletCard(onOpenPaper: onOpenPaper)
        else ...[
          _PaperKpiGrid(
            compact: compact,
            cash: wallet.availableValue,
            reserved: wallet.reservedValue,
            invested: totalInvested,
            openPositionsCount: positions.length,
          ),
          const SizedBox(height: AppSpacing.md),
          AmGlassCard(
            padding: EdgeInsets.all(compact ? AppSpacing.md : AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.candlestick_chart_rounded,
                      size: 18,
                      color: accent,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        'Open Positions',
                        style: context.text.sectionTitle().copyWith(
                              color: colors.textPrimary,
                              fontWeight: FontWeight.w700,
                              fontSize: AppTypeScale.md,
                            ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs / 2,
                      ),
                      decoration: BoxDecoration(
                        color: ModuleColors.dashboard.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                      ),
                      child: Text(
                        '${positions.length}',
                        style: context.text.label().copyWith(
                              color: ModuleColors.dashboard,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                if (positionsAsync.isLoading && positions.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                    child: Center(
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: ModuleColors.dashboard,
                      ),
                    ),
                  )
                else if (positions.isEmpty)
                  _EmptyPositionsBody(onOpenPaper: onOpenPaper)
                else
                  _PositionsList(
                    positions: positions,
                    compact: compact,
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _PaperHeaderCard extends StatelessWidget {
  const _PaperHeaderCard({
    required this.accent,
    required this.compact,
    this.onOpenPaper,
    required this.onRefresh,
  });

  final Color accent;
  final bool compact;
  final VoidCallback? onOpenPaper;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final badge = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.16),
            borderRadius: AppRadii.card,
          ),
          child: Icon(
            Icons.account_balance_wallet_rounded,
            size: 18,
            color: accent,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Paper Trading Summary',
                style: context.text.sectionTitle().copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: AppTypeScale.md,
                    ),
              ),
              const SizedBox(height: 2),
              Text(
                'Virtual wallet & open positions from OMS',
                style: context.text.bodyMuted().copyWith(
                      color: colors.textSecondary,
                    ),
              ),
            ],
          ),
        ),
      ],
    );

    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Refresh paper wallet',
          onPressed: onRefresh,
          icon: Icon(
            Icons.refresh_rounded,
            size: 20,
            color: colors.textSecondary,
          ),
        ),
        if (onOpenPaper != null) ...[
          const SizedBox(width: AppSpacing.xs),
          FilledButton.icon(
            key: const Key('dashboard-paper-open-desk'),
            onPressed: onOpenPaper,
            style: FilledButton.styleFrom(
              backgroundColor: ModuleColors.dashboard,
              foregroundColor: colors.actionPrimaryFg,
              padding: EdgeInsets.symmetric(
                horizontal: compact ? AppSpacing.md : AppSpacing.lg,
                vertical: AppSpacing.sm,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadii.pill),
              ),
            ),
            icon: const Icon(Icons.open_in_new_rounded, size: 16),
            label: Text(compact ? 'Paper Desk' : 'Open Paper Desk'),
          ),
        ],
      ],
    );

    return AmGlassCard(
      padding: EdgeInsets.all(compact ? AppSpacing.md : AppSpacing.lg),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                badge,
                const SizedBox(height: AppSpacing.sm),
                Align(alignment: Alignment.centerRight, child: actions),
              ],
            )
          : Row(
              children: [
                Expanded(child: badge),
                const SizedBox(width: AppSpacing.md),
                actions,
              ],
            ),
    );
  }
}

class _PaperKpiGrid extends StatelessWidget {
  const _PaperKpiGrid({
    required this.compact,
    required this.cash,
    required this.reserved,
    required this.invested,
    required this.openPositionsCount,
  });

  final bool compact;
  final double cash;
  final double reserved;
  final double invested;
  final int openPositionsCount;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final items = [
      _PaperKpiTile(
        label: 'Paper Cash',
        value: formatPaperWalletCash(cash),
        icon: Icons.savings_rounded,
        accent: colors.statusSuccess,
      ),
      _PaperKpiTile(
        label: 'Reserved',
        value: formatPaperWalletCash(reserved),
        icon: Icons.lock_clock_rounded,
        accent: colors.statusWarning,
      ),
      _PaperKpiTile(
        label: 'Invested',
        value: formatPaperWalletCash(invested),
        icon: Icons.show_chart_rounded,
        accent: ModuleColors.market,
      ),
      _PaperKpiTile(
        label: 'Open Positions',
        value: '$openPositionsCount',
        icon: Icons.layers_rounded,
        accent: ModuleColors.dashboard,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final useFourCols = !compact && constraints.maxWidth >= 760;
        const spacing = AppSpacing.md;
        final colCount = useFourCols ? 4 : 2;
        final tileWidth =
            (constraints.maxWidth - spacing * (colCount - 1)) / colCount;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final item in items) SizedBox(width: tileWidth, child: item),
          ],
        );
      },
    );
  }
}

class _PaperKpiTile extends StatelessWidget {
  const _PaperKpiTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AmGlassCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: AppRadii.card,
                ),
                child: Icon(icon, size: 15, color: accent),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.caption().copyWith(
                        color: colors.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.sectionTitle().copyWith(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }
}

class _EmptyPaperWalletCard extends StatelessWidget {
  const _EmptyPaperWalletCard({this.onOpenPaper});

  final VoidCallback? onOpenPaper;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AmGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            Icons.account_balance_wallet_outlined,
            size: 36,
            color: colors.textSecondary,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Paper wallet unavailable',
            style: context.text.sectionTitle().copyWith(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: AppTypeScale.md,
                ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Open the Paper Desk to initialize or refresh your virtual trading wallet.',
            textAlign: TextAlign.center,
            style: context.text.bodyMuted().copyWith(
                  color: colors.textSecondary,
                ),
          ),
          if (onOpenPaper != null) ...[
            const SizedBox(height: AppSpacing.md),
            FilledButton.icon(
              onPressed: onOpenPaper,
              style: FilledButton.styleFrom(
                backgroundColor: ModuleColors.dashboard,
                foregroundColor: colors.actionPrimaryFg,
              ),
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: const Text('Open Paper Desk'),
            ),
          ],
        ],
      ),
    );
  }
}

class _EmptyPositionsBody extends StatelessWidget {
  const _EmptyPositionsBody({this.onOpenPaper});

  final VoidCallback? onOpenPaper;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
      child: Column(
        children: [
          Icon(
            Icons.inbox_outlined,
            size: 32,
            color: colors.textSecondary,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'No open paper positions yet',
            style: context.text.body().copyWith(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Place your first simulated trade in the Paper Desk.',
            textAlign: TextAlign.center,
            style: context.text.bodyMuted().copyWith(
                  color: colors.textSecondary,
                ),
          ),
          if (onOpenPaper != null) ...[
            const SizedBox(height: AppSpacing.md),
            OutlinedButton.icon(
              onPressed: onOpenPaper,
              style: OutlinedButton.styleFrom(
                foregroundColor: ModuleColors.dashboard,
                side: BorderSide(
                  color: ModuleColors.dashboard.withValues(alpha: 0.45),
                ),
              ),
              icon: const Icon(Icons.arrow_forward_rounded, size: 16),
              label: const Text('Go to Paper Desk'),
            ),
          ],
        ],
      ),
    );
  }
}

class _PositionsList extends StatelessWidget {
  const _PositionsList({
    required this.positions,
    required this.compact,
  });

  final List<DashboardPaperPosition> positions;
  final bool compact;

  String _formatQty(double qty) {
    if (qty == qty.roundToDouble()) return qty.toStringAsFixed(0);
    return qty.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      children: [
        if (!compact) ...[
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs,
              vertical: AppSpacing.xs,
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text(
                    'Symbol',
                    style: context.text.label().copyWith(
                          color: colors.textSecondary,
                        ),
                  ),
                ),
                Expanded(
                  child: Text(
                    'Qty',
                    textAlign: TextAlign.right,
                    style: context.text.label().copyWith(
                          color: colors.textSecondary,
                        ),
                  ),
                ),
                Expanded(
                  child: Text(
                    'Avg Price',
                    textAlign: TextAlign.right,
                    style: context.text.label().copyWith(
                          color: colors.textSecondary,
                        ),
                  ),
                ),
                Expanded(
                  child: Text(
                    'Invested',
                    textAlign: TextAlign.right,
                    style: context.text.label().copyWith(
                          color: colors.textSecondary,
                        ),
                  ),
                ),
              ],
            ),
          ),
          Divider(color: colors.border, height: 1),
        ],
        for (var i = 0; i < positions.length; i++) ...[
          _PositionRow(
            position: positions[i],
            compact: compact,
            qtyText: _formatQty(positions[i].qtyValue),
            avgPriceText: _priceFormat.format(positions[i].avgPriceValue),
            investedText: formatPaperWalletCash(positions[i].investedValue),
          ),
          if (i < positions.length - 1)
            Divider(color: colors.border.withValues(alpha: 0.6), height: 1),
        ],
      ],
    );
  }
}

class _PositionRow extends StatelessWidget {
  const _PositionRow({
    required this.position,
    required this.compact,
    required this.qtyText,
    required this.avgPriceText,
    required this.investedText,
  });

  final DashboardPaperPosition position;
  final bool compact;
  final String qtyText;
  final String avgPriceText;
  final String investedText;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isLong = position.qtyValue >= 0;
    final qtyColor = isLong ? colors.statusSuccess : colors.statusError;
    final instType = position.instrumentType?.trim().toUpperCase();

    final symbolBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          position.symbol,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.body().copyWith(
                color: colors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
        ),
        if (instType != null && instType.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            instType,
            style: context.text.label().copyWith(
                  color: colors.textSecondary,
                ),
          ),
        ],
      ],
    );

    if (compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          children: [
            Expanded(child: symbolBlock),
            const SizedBox(width: AppSpacing.sm),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '$qtyText @ $avgPriceText',
                  style: context.text.caption().copyWith(
                        color: qtyColor,
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  investedText,
                  style: context.text.label().copyWith(
                        color: colors.textSecondary,
                      ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          Expanded(flex: 3, child: symbolBlock),
          Expanded(
            child: Text(
              qtyText,
              textAlign: TextAlign.right,
              style: context.text.body().copyWith(
                    color: qtyColor,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
          Expanded(
            child: Text(
              avgPriceText,
              textAlign: TextAlign.right,
              style: context.text.body().copyWith(
                    color: colors.textPrimary,
                  ),
            ),
          ),
          Expanded(
            child: Text(
              investedText,
              textAlign: TextAlign.right,
              style: context.text.body().copyWith(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

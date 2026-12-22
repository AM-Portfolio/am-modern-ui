import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../../core/theme/app_component_sizes.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_type_scale.dart';
import '../../../../core/theme/color_extensions.dart';
import 'advanced_holding_row.dart';

/// Card grid layout for [AdvancedHoldingsTemplate].
class AdvancedHoldingsCards extends StatelessWidget {
  const AdvancedHoldingsCards({
    required this.holdings,
    required this.isDarkChrome,
    super.key,
    this.onRowTap,
    this.showCostColumns = true,
  });

  final List<AdvancedHoldingRow> holdings;
  final bool isDarkChrome;
  final ValueChanged<AdvancedHoldingRow>? onRowTap;
  final bool showCostColumns;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 10.0;
        const maxCardWidth = 280.0;
        final usable = constraints.maxWidth - 20;
        var crossAxisCount = (usable / (maxCardWidth + spacing)).floor();
        if (crossAxisCount < 1) crossAxisCount = 1;
        final cardWidth =
            (usable - spacing * (crossAxisCount - 1)) / crossAxisCount;

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
          child: SizedBox(
            width: constraints.maxWidth,
            child: Wrap(
              alignment: WrapAlignment.start,
              crossAxisAlignment: WrapCrossAlignment.start,
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (var i = 0; i < holdings.length; i++)
                  SizedBox(
                    width: cardWidth,
                    child: _Card(
                      holding: holdings[i],
                      index: i,
                      isDarkChrome: isDarkChrome,
                      onRowTap: onRowTap,
                      showCostColumns: showCostColumns,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    ).animate().fadeIn(duration: 300.ms);
  }
}

class _Card extends StatefulWidget {
  const _Card({
    required this.holding,
    required this.index,
    required this.isDarkChrome,
    this.onRowTap,
    this.showCostColumns = true,
  });

  final AdvancedHoldingRow holding;
  final int index;
  final bool isDarkChrome;
  final ValueChanged<AdvancedHoldingRow>? onRowTap;
  final bool showCostColumns;

  @override
  State<_Card> createState() => _CardState();
}

class _CardState extends State<_Card> {
  bool _hovered = false;

  IconData _sectorIcon(String sector) {
    final s = sector.toLowerCase();
    if (s.contains('financial') || s.contains('bank')) {
      return Icons.account_balance_outlined;
    }
    if (s.contains('tech') || s.contains('it')) {
      return Icons.code_rounded;
    }
    if (s.contains('industrial') || s.contains('capital')) {
      return Icons.bar_chart_rounded;
    }
    if (s.contains('commodit') || s.contains('metal') || s.contains('energy')) {
      return Icons.layers_outlined;
    }
    if (s.contains('service') || s.contains('infra')) {
      return Icons.settings_outlined;
    }
    if (s.contains('health') || s.contains('pharma')) {
      return Icons.medical_services_outlined;
    }
    if (s.contains('consumer') || s.contains('fmcg') || s.contains('auto')) {
      return Icons.shopping_bag_outlined;
    }
    return Icons.category_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final holding = widget.holding;
    final theme = context.colors;
    final titleColor = context.textPrimary;
    final muted = context.textSecondary;
    final avatarLetter = holding.displaySymbol.isNotEmpty
        ? holding.displaySymbol.substring(0, 1).toUpperCase()
        : '?';

    final hasToday = holding.hasTodayChange;
    final todayPct = holding.todayChangePercentage;
    final isZeroToday = hasToday && todayPct.abs() < 0.005;
    final isUpToday = holding.isTodayUp;
    final todayColor = !hasToday || isZeroToday
        ? muted
        : (isUpToday ? context.marketPositive : context.marketNegative);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onRowTap != null ? () => widget.onRowTap!(holding) : null,
          borderRadius: AppRadii.card,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: theme.cardSurface,
              borderRadius: AppRadii.card,
              border: Border.all(
                color: _hovered
                    ? theme.border.withValues(alpha: 0.9)
                    : theme.border,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.sm,
                    AppSpacing.md,
                    AppSpacing.sm,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: AppComponentSizes.iconButtonSize,
                        height: AppComponentSizes.iconButtonSize,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: (hasToday && !isZeroToday
                                  ? todayColor
                                  : context.marketPositive)
                              .withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(AppRadii.sm),
                        ),
                        child: Text(
                          avatarLetter,
                          style: TextStyle(
                            color: titleColor,
                            fontWeight: FontWeight.bold,
                            fontSize: AppTypeScale.lg,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              holding.displaySymbol,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: AppTypeScale.md,
                                color: titleColor,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (holding.hasDistinctCompanyName) ...[
                              const SizedBox(height: 2),
                              Tooltip(
                                message: holding.displayCompanyName,
                                child: Text(
                                  holding.displayCompanyName,
                                  style: TextStyle(
                                    color: muted,
                                    fontSize: AppTypeScale.xs,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                            if (holding.displaySector.isNotEmpty &&
                                holding.displaySector != '—') ...[
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Icon(
                                    _sectorIcon(holding.displaySector),
                                    size: 12,
                                    color: muted,
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      holding.displaySector,
                                      style: TextStyle(
                                        color: muted,
                                        fontSize: AppTypeScale.xs,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'Total Value',
                            style: TextStyle(
                              color: muted,
                              fontSize: AppTypeScale.xs,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            holding.displayCurrentValue,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: AppTypeScale.lg,
                              color: titleColor,
                            ),
                            textAlign: TextAlign.right,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, thickness: 1, color: theme.divider),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.sm,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _quickMetric(
                          context,
                          'LTP',
                          holding.displayCurrentPrice,
                          context.statusWarning,
                        ),
                      ),
                      _metricDivider(theme.divider),
                      Expanded(
                        child: _quickMetric(
                          context,
                          'Qty',
                          holding.displayQuantity,
                          titleColor,
                        ),
                      ),
                      _metricDivider(theme.divider),
                      Expanded(
                        child: _todayChangeMetric(
                          context,
                          holding,
                          todayColor,
                          isZeroToday,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).animate().fadeIn(delay: (widget.index * 30).ms, duration: 300.ms);
  }

  Widget _todayChangeMetric(
    BuildContext context,
    AdvancedHoldingRow holding,
    Color todayColor,
    bool isZeroToday,
  ) {
    final muted = context.textSecondary;
    final hasToday = holding.hasTodayChange;

    return Column(
      children: [
        Text(
          '1D',
          style: TextStyle(
            color: muted,
            fontSize: AppTypeScale.xs,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: AppSpacing.xxs),
        if (!hasToday)
          Text(
            '—',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: AppTypeScale.sm,
              color: muted,
            ),
          )
        else
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: isZeroToday
                  ? muted.withValues(alpha: 0.14)
                  : todayColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(AppRadii.xs),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (!isZeroToday) ...[
                  Icon(
                    holding.isTodayUp
                        ? Icons.arrow_drop_up_rounded
                        : Icons.arrow_drop_down_rounded,
                    size: 16,
                    color: todayColor,
                  ),
                ],
                Text(
                  holding.displayTodayChangePercentage,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: AppTypeScale.xs,
                    color: todayColor,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _metricDivider(Color color) => Container(
        width: 1,
        height: AppSpacing.xl,
        margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
        color: color,
      );

  Widget _quickMetric(
    BuildContext context,
    String label,
    String value,
    Color color,
  ) {
    final muted = context.textSecondary;
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            color: muted,
            fontSize: AppTypeScale.xs,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: AppTypeScale.sm,
            color: color,
          ),
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

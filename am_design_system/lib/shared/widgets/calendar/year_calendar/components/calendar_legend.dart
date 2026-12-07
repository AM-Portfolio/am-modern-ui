import 'package:flutter/material.dart';

import '../../../../../core/theme/app_radii.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../../../../../core/theme/app_text_styles.dart';
import '../../../../../core/theme/color_extensions.dart';

/// Calendar legend showing win/loss/breakeven indicators
class CalendarLegend extends StatelessWidget {
  const CalendarLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + AppSpacing.xs,
        vertical: AppSpacing.xs + 2,
      ),
      decoration: BoxDecoration(
        borderRadius: AppRadii.button,
        border: Border.all(color: colors.border.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildLegendItem(context, 'Win', colors.marketPositiveIndicator),
          const SizedBox(width: AppSpacing.sm),
          _buildLegendItem(context, 'Loss', colors.marketNegativeIndicator),
          const SizedBox(width: AppSpacing.sm),
          _buildLegendItem(context, 'Breakeven', colors.statusNeutral),
        ],
      ),
    );
  }

  Widget _buildLegendItem(BuildContext context, String label, Color color) =>
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.2),
              border: Border.all(color: color, width: 1.5),
              borderRadius: BorderRadius.circular(AppRadii.xs / 2),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Text(
            label,
            style: context.text.caption(compact: true).copyWith(
                  color: context.colors.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
          ),
        ],
      );
}

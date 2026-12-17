import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';

class PortfolioSelectionPrompt extends StatelessWidget {
  final String title;
  final IconData icon;
  final VoidCallback onViewPortfolioList;

  /// Optional second action (e.g. Journal "All portfolios").
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  const PortfolioSelectionPrompt({
    super.key,
    required this.title,
    required this.icon,
    required this.onViewPortfolioList,
    this.secondaryLabel,
    this.onSecondary,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 64,
              color: accent.withValues(alpha: 0.45),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Select a Portfolio',
              style: context.text.pageTitle().copyWith(
                    color: colors.textPrimary,
                  ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Choose a portfolio to view $title',
              style: context.text.bodyMuted().copyWith(
                    color: colors.textSecondary,
                  ),
              textAlign: TextAlign.center,
              maxLines: 2,
            ),
            const SizedBox(height: AppSpacing.lg),
            AppButton(
              text: 'View Portfolio List',
              icon: Icons.list_rounded,
              type: AppButtonType.primary,
              backgroundColor: accent,
              textColor: colors.actionPrimaryFg,
              height: 40,
              onPressed: onViewPortfolioList,
            ),
            if (secondaryLabel != null && onSecondary != null) ...[
              const SizedBox(height: AppSpacing.sm + 4),
              AppButton(
                text: secondaryLabel!,
                type: AppButtonType.text,
                textColor: accent,
                height: 40,
                onPressed: onSecondary,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../../../../core/theme/app_radii.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../../../../../core/theme/app_text_styles.dart';
import '../../../../../core/theme/color_extensions.dart';
import '../calendar_types.dart';
import '../services/calendar_color_service.dart';

/// Individual calendar day cell component
class CalendarDayCell extends StatelessWidget {
  const CalendarDayCell({
    required this.dayNumber,
    required this.dayData,
    required this.month,
    super.key,
    this.compactMode = false,
    this.onTap,
    this.colorService,
  });

  final int dayNumber;
  final CalendarDayData? dayData;
  final int month;
  final bool compactMode;
  final Function(DateTime date, CalendarDayData dayData)? onTap;
  final CalendarColorService? colorService;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hasData = dayData?.hasTrades ?? false;
    final service = colorService ?? CalendarColorService();

    final isDark = context.isDark;

    // Increase background fill opacity (especially for light mode) so active dates stand out clearly.
    final bgOpacity = isDark ? 0.2 : 0.35;
    final backgroundColor = hasData
        ? service.getDayColor(dayData!, opacity: bgOpacity, isDark: isDark)
        : Colors.transparent;
    final borderColor = hasData
        ? service.getBorderColor(dayData!, isDark: isDark)
        : colors.border.withValues(alpha: isDark ? 0.28 : 0.22);
    final textColor = hasData
        ? service.getTextColor(dayData!, isDark: isDark)
        : colors.textSecondary.withValues(alpha: isDark ? 0.85 : 0.78);

    final dayCell = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: hasData && onTap != null
            ? () => onTap!(dayData!.date, dayData!)
            : null,
        borderRadius: BorderRadius.circular(AppRadii.xs),
        hoverColor: hasData
            ? service.getDayColor(dayData!,
                opacity: bgOpacity + 0.1, isDark: isDark)
            : colors.surface.withValues(alpha: 0.5),
        child: Container(
          height: compactMode ? 24 : 28,
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(AppRadii.xs + 1),
            border: Border.all(color: borderColor, width: hasData ? 1.5 : 0.8),
          ),
          child: Center(
            child: Text(
              dayNumber.toString(),
              style: context.text.caption(compact: compactMode).copyWith(
                    fontWeight: hasData ? FontWeight.w700 : FontWeight.w500,
                    color: textColor,
                  ),
            ),
          ),
        ),
      ),
    );

    // Add tooltip with trade details on hover (web) and long-press (mobile)
    if (hasData && dayData != null) {
      final winRate = dayData!.status == TradeDayStatus.win
          ? 100.0
          : dayData!.status == TradeDayStatus.loss
              ? 0.0
              : 50.0; // breakeven

      return Tooltip(
        richMessage: TextSpan(
          children: [
            TextSpan(
              text: '${dayData!.date.day} ${_getMonthName(month)}\n',
              style: context.text.label().copyWith(
                    fontWeight: FontWeight.bold,
                    color: colors.textPrimary,
                  ),
            ),
            TextSpan(
              text: 'Trades: ',
              style:
                  context.text.caption().copyWith(color: colors.textSecondary),
            ),
            TextSpan(
              text: '${dayData!.tradeCount}\n',
              style: context.text.caption().copyWith(
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
            ),
            TextSpan(
              text: 'Win Rate: ',
              style:
                  context.text.caption().copyWith(color: colors.textSecondary),
            ),
            TextSpan(
              text: '${winRate.toStringAsFixed(0)}%\n',
              style: context.text.caption().copyWith(
                    fontWeight: FontWeight.w600,
                    color: winRate >= 50
                        ? colors.marketPositiveIndicator
                        : colors.statusWarning,
                  ),
            ),
            TextSpan(
              text: 'P&L: ',
              style:
                  context.text.caption().copyWith(color: colors.textSecondary),
            ),
            TextSpan(
              text:
                  '₹${dayData!.pnl >= 0 ? '+' : ''}${dayData!.pnl.toStringAsFixed(2)}',
              style: context.text.caption().copyWith(
                    fontWeight: FontWeight.w600,
                    color: dayData!.pnl >= 0
                        ? colors.marketPositiveIndicator
                        : colors.marketNegativeIndicator,
                  ),
            ),
          ],
        ),
        preferBelow: false,
        verticalOffset: 20,
        waitDuration: const Duration(milliseconds: 300),
        showDuration: const Duration(seconds: 3),
        triggerMode: TooltipTriggerMode.longPress,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md - 2,
          vertical: AppSpacing.sm + 2,
        ),
        decoration: BoxDecoration(
          color: colors.cardSurface,
          borderRadius: AppRadii.input,
          border: Border.all(color: colors.border.withValues(alpha: 0.45)),
          boxShadow: [
            BoxShadow(
              color: context.shadow(isDark ? 0.4 : 0.14),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: dayCell,
      );
    }

    return dayCell;
  }

  String _getMonthName(int month) {
    const monthNames = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return monthNames[month - 1];
  }
}

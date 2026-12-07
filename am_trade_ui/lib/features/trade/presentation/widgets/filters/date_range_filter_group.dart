import 'package:flutter/material.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:intl/intl.dart';

import '../../../../../shared/core/ui/components/trade/compact_date_range_picker.dart';
import '../../../internal/domain/entities/filter_criteria.dart';
import 'filter_group.dart';

/// Date Range Filter Group
class DateRangeFilterGroup extends FilterGroup {
  DateRangeFilterGroup({required this.onChanged, this.startDate, this.endDate});
  DateTime? startDate;
  DateTime? endDate;
  final Function(DateTime?, DateTime?) onChanged;

  @override
  String get title => 'Date Range';

  @override
  IconData get icon => Icons.date_range;

  @override
  bool get hasActiveFilters => startDate != null || endDate != null;

  @override
  void reset() {
    startDate = null;
    endDate = null;
    onChanged(null, null);
  }

  @override
  Widget buildContent(BuildContext context) => Row(
        children: [
          Expanded(
            child: _buildModernDateSelector(
              context,
              label: 'Start Date',
              value: startDate,
              onChanged: (date) {
                startDate = date;
                onChanged(startDate, endDate);
              },
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _buildModernDateSelector(
              context,
              label: 'End Date',
              value: endDate,
              onChanged: (date) {
                endDate = date;
                onChanged(startDate, endDate);
              },
            ),
          ),
        ],
      );

  Widget _buildModernDateSelector(
    BuildContext context, {
    required String label,
    required DateTime? value,
    required Function(DateTime?) onChanged,
  }) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final hasValue = value != null;

    return SizedBox(
      height: 40,
      child: InkWell(
        onTap: () async {
          final picked = await TradeCompactDateRangePickerDialog.showSingleDate(
            context,
            initialDate: value ?? DateTime.now(),
            accentColor: theme.colorScheme.primary,
            firstDate: DateTime(2020),
            lastDate: DateTime.now().add(const Duration(days: 365)),
            title: label,
          );
          if (picked != null) {
            onChanged(picked);
          }
        },
        borderRadius: AppRadii.button,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm + AppSpacing.xxs,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: hasValue
                ? theme.colorScheme.primaryContainer.withValues(alpha: 0.3)
                : colors.surface.withValues(alpha: 0.5),
            borderRadius: AppRadii.button,
            border: Border.all(
              color: hasValue
                  ? theme.colorScheme.primary.withValues(alpha: 0.35)
                  : colors.border.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.calendar_month_rounded,
                size: 14,
                color:
                    hasValue ? theme.colorScheme.primary : colors.textSecondary,
              ),
              const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
              Expanded(
                child: Text(
                  hasValue ? DateFormat('MMM d, yyyy').format(value) : label,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.caption(compact: true).copyWith(
                        color: hasValue
                            ? colors.textPrimary
                            : colors.textSecondary,
                        fontWeight:
                            hasValue ? FontWeight.w500 : FontWeight.normal,
                      ),
                ),
              ),
              if (hasValue)
                GestureDetector(
                  onTap: () => onChanged(null),
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.xxs + 1),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.close_rounded,
                      size: 12,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  DateRangeFilter? toFilterCriteria() {
    if (startDate != null && endDate != null) {
      return DateRangeFilter(startDate: startDate!, endDate: endDate!);
    }
    return null;
  }
}

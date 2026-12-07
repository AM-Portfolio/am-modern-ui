import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'compact_date_range_picker.dart';

/// Theme-aligned date and time selector backed by [TradeCompactDateRangePickerDialog].
class ModernDateTimePicker extends StatefulWidget {
  const ModernDateTimePicker({
    required this.onDateTimeChanged,
    super.key,
    this.initialDateTime,
  });

  final DateTime? initialDateTime;
  final ValueChanged<DateTime> onDateTimeChanged;

  @override
  State<ModernDateTimePicker> createState() => _ModernDateTimePickerState();
}

class _ModernDateTimePickerState extends State<ModernDateTimePicker> {
  late DateTime _currentDateTime;

  @override
  void initState() {
    super.initState();
    _currentDateTime = widget.initialDateTime ?? DateTime.now();
  }

  void _setNow() {
    final now = DateTime.now();
    setState(() => _currentDateTime = now);
    widget.onDateTimeChanged(now);
  }

  Future<void> _showCalendarPicker() async {
    final accent = ModuleColorProvider.maybeOf(context) ??
        Theme.of(context).colorScheme.primary;
    final pickedDate = await TradeCompactDateRangePickerDialog.showSingleDate(
      context,
      initialDate: _currentDateTime,
      accentColor: accent,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );

    if (pickedDate == null || !mounted) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_currentDateTime),
    );

    if (pickedTime != null && mounted) {
      final newDateTime = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );
      setState(() => _currentDateTime = newDateTime);
      widget.onDateTimeChanged(newDateTime);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final accent =
        ModuleColorProvider.maybeOf(context) ?? theme.colorScheme.primary;
    final formattedDate = DateFormat('MMM dd, yyyy').format(_currentDateTime);
    final formattedTime = DateFormat('HH:mm').format(_currentDateTime);

    return Container(
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.45),
        borderRadius: AppRadii.input,
        border: Border.all(color: colors.border.withValues(alpha: 0.35)),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: _showCalendarPicker,
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(AppRadii.md),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: 12,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.calendar_month_outlined,
                      size: 18,
                      color: accent,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      formattedDate,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Icon(
                      Icons.access_time_rounded,
                      size: 18,
                      color: accent,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      formattedTime,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Container(
              width: 1,
              height: 24,
              color: colors.divider,
            ),
            InkWell(
              onTap: _setNow,
              borderRadius: const BorderRadius.horizontal(
                right: Radius.circular(AppRadii.md),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: 12,
                ),
                child: Text(
                  'Now',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

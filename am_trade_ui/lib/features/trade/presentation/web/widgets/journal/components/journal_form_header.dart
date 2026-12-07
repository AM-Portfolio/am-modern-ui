import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../utils/journal_field_decoration.dart';

class JournalFormHeader extends StatelessWidget {
  const JournalFormHeader({
    required this.entryDate,
    required this.isEditMode,
    required this.onDateSelect,
    super.key,
  });

  final DateTime entryDate;
  final bool isEditMode;
  final VoidCallback onDateSelect;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade;

    return InkWell(
      onTap: isEditMode ? onDateSelect : null,
      borderRadius: AppRadii.input,
      child: InputDecorator(
        decoration: JournalFieldDecoration.outlined(
          context,
          labelText: 'Entry Date',
          floatingLabel: true,
          dense: true,
          prefixIcon: Icon(
            Icons.calendar_today_outlined,
            size: AppSpacing.md,
            color: isEditMode ? accent : colors.textSecondary,
          ),
        ),
        child: Text(
          DateFormat('MMM dd, yyyy').format(entryDate),
          style: context.text.body(compact: true).copyWith(
                color: colors.textPrimary,
                fontWeight: FontWeight.w500,
              ),
        ),
      ),
    );
  }
}

import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';

import 'journal/models/journal_mood_options.dart';

class JournalFiltersBar extends StatelessWidget {
  const JournalFiltersBar({
    required this.selectedMoodFilter,
    required this.selectedSentimentFilter,
    required this.selectedTagFilters,
    required this.selectedYear,
    required this.selectedMonth,
    required this.showLast20,
    required this.filterLogic,
    required this.showAdvancedFilters,
    required this.onMoodChanged,
    required this.onSentimentChanged,
    required this.onTagChanged,
    required this.onYearChanged,
    required this.onMonthChanged,
    required this.onShowLast20Changed,
    required this.onFilterLogicChanged,
    required this.onToggleAdvancedFilters,
    required this.onClearFilters,
    super.key,
  });

  final String? selectedMoodFilter;
  final String? selectedSentimentFilter;
  final Set<String> selectedTagFilters;
  final int? selectedYear;
  final int? selectedMonth;
  final bool showLast20;
  final String filterLogic; // 'AND' or 'OR'
  final bool showAdvancedFilters;
  final void Function(String?) onMoodChanged;
  final void Function(String?) onSentimentChanged;
  final void Function(String, bool) onTagChanged;
  final void Function(int?) onYearChanged;
  final void Function(int?) onMonthChanged;
  final void Function(bool) onShowLast20Changed;
  final void Function(String) onFilterLogicChanged;
  final VoidCallback onToggleAdvancedFilters;
  final VoidCallback onClearFilters;

  bool get _hasActiveFilters =>
      selectedMoodFilter != null ||
      selectedSentimentFilter != null ||
      selectedTagFilters.isNotEmpty ||
      selectedYear != null ||
      selectedMonth != null ||
      showLast20;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: colors.border.withValues(alpha: 0.5)),
        borderRadius: AppRadii.input,
        color: colors.cardSurface.withValues(alpha: 0.35),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(theme),
          const SizedBox(height: 10),
          _buildTimePeriodFilters(),
          const SizedBox(height: 10),
          _buildMoodAndSentimentRow(context, theme),
          if (showAdvancedFilters) ...[
            const SizedBox(height: 8),
            _buildFilterCategory(theme, 'Tags', _buildTagChips(context, theme)),
          ],
        ],
      ),
    );
  }

  Widget _buildHeader(ThemeData theme) => SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Filters',
                    style: theme.textTheme.labelLarge
                        ?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(width: AppSpacing.sm),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'AND',
                      label:
                          Text('AND', style: TextStyle(fontSize: AppTypeScale.xs)),
                    ),
                    ButtonSegment(
                      value: 'OR',
                      label:
                          Text('OR', style: TextStyle(fontSize: AppTypeScale.xs)),
                    ),
                  ],
                  selected: {filterLogic},
                  onSelectionChanged: (newSelection) =>
                      onFilterLogicChanged(newSelection.first),
                  style: ButtonStyle(
                    textStyle: WidgetStateProperty.all(
                        const TextStyle(fontSize: AppTypeScale.xs)),
                    padding: WidgetStateProperty.all(const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm, vertical: AppSpacing.xxs)),
                  ),
                ),
              ],
            ),
            Builder(
              builder: (context) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppButton(
                    text: showAdvancedFilters ? 'Less' : 'More',
                    icon: showAdvancedFilters
                        ? Icons.expand_less
                        : Icons.expand_more,
                    type: AppButtonType.text,
                    height: 32,
                    textColor: ModuleColorProvider.maybeOf(context) ??
                        ModuleColors.trade,
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xs, vertical: AppSpacing.xs),
                    onPressed: onToggleAdvancedFilters,
                  ),
                  if (_hasActiveFilters) ...[
                    const SizedBox(width: AppSpacing.xs),
                    AppButton(
                      text: 'Clear',
                      icon: Icons.clear_all,
                      type: AppButtonType.text,
                      height: 32,
                      textColor: context.colors.textSecondary,
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.xs, vertical: AppSpacing.xs),
                      onPressed: onClearFilters,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );

  Widget _buildTimePeriodFilters() {
    final yearDropdown = _buildDropdownFilter(
      label: 'Year',
      value: selectedYear?.toString(),
      items: _getAvailableYears(),
      onChanged: (value) =>
          onYearChanged(value != null ? int.parse(value) : null),
    );
    final monthDropdown = _buildDropdownFilter(
      label: 'Month',
      value: selectedMonth?.toString(),
      items: const {
        '1': 'Jan',
        '2': 'Feb',
        '3': 'Mar',
        '4': 'Apr',
        '5': 'May',
        '6': 'Jun',
        '7': 'Jul',
        '8': 'Aug',
        '9': 'Sep',
        '10': 'Oct',
        '11': 'Nov',
        '12': 'Dec',
      },
      onChanged: (value) =>
          onMonthChanged(value != null ? int.parse(value) : null),
    );
    final last20Chip = FilterChip(
      selected: showLast20,
      label: const Text('Last 20 Entries',
          style: TextStyle(fontSize: AppTypeScale.xs)),
      onSelected: onShowLast20Changed,
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 420) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: yearDropdown),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: monthDropdown),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Align(
                alignment: Alignment.centerLeft,
                child: last20Chip,
              ),
            ],
          );
        }
        return Row(
          children: [
            Expanded(flex: 2, child: yearDropdown),
            const SizedBox(width: AppSpacing.sm),
            Expanded(flex: 2, child: monthDropdown),
            const SizedBox(width: AppSpacing.sm),
            Expanded(flex: 3, child: last20Chip),
          ],
        );
      },
    );
  }

  Widget _buildMoodAndSentimentRow(BuildContext context, ThemeData theme) =>
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
              child: _buildFilterCategory(
                  theme, 'Mood', _buildMoodChips(context, theme))),
          const SizedBox(width: 12),
          Expanded(
              child: _buildFilterCategory(theme, 'Market Sentiment',
                  _buildSentimentChips(context, theme))),
        ],
      );

  Widget _buildFilterCategory(
          ThemeData theme, String title, List<Widget> chips) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(spacing: 4, runSpacing: 4, children: chips),
        ],
      );

  List<Widget> _buildMoodChips(BuildContext context, ThemeData theme) =>
      JournalMoodOptions.getMoods(context).entries.map((entry) {
        final colors = context.colors;
        final isSelected = selectedMoodFilter == entry.key;
        final optionColor = entry.value['color'] as Color;
        return FilterChip(
          selected: isSelected,
          label: Text('${entry.value['emoji']} ${entry.value['label']}',
              style: const TextStyle(fontSize: 11)),
          onSelected: (selected) => onMoodChanged(selected ? entry.key : null),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          backgroundColor:
              isSelected ? optionColor.withValues(alpha: 0.15) : null,
          selectedColor: optionColor.withValues(alpha: 0.2),
          checkmarkColor: optionColor,
          side: BorderSide(
            color: isSelected ? optionColor : colors.border,
            width: isSelected ? 1.5 : 1,
          ),
        );
      }).toList();

  List<Widget> _buildSentimentChips(BuildContext context, ThemeData theme) =>
      JournalMoodOptions.getSentiments(context).entries.map((entry) {
        final colors = context.colors;
        final isSelected = selectedSentimentFilter == entry.key;
        final optionColor = entry.value['color'] as Color;
        return FilterChip(
          selected: isSelected,
          avatar: Icon(
            entry.value['icon'] as IconData,
            size: 12,
            color: isSelected ? optionColor : colors.textSecondary,
          ),
          label: Text(entry.value['label'] as String,
              style: const TextStyle(fontSize: 11)),
          onSelected: (selected) =>
              onSentimentChanged(selected ? entry.key : null),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          backgroundColor:
              isSelected ? optionColor.withValues(alpha: 0.15) : null,
          selectedColor: optionColor.withValues(alpha: 0.2),
          checkmarkColor: optionColor,
          side: BorderSide(
            color: isSelected ? optionColor : colors.border,
            width: isSelected ? 1.5 : 1,
          ),
        );
      }).toList();

  List<Widget> _buildTagChips(BuildContext context, ThemeData theme) =>
      JournalMoodOptions.getTags(context).map((tagData) {
        final colors = context.colors;
        final tag = tagData['label'] as String;
        final isSelected = selectedTagFilters.contains(tag);
        final tagColor = tagData['color'] as Color;
        return FilterChip(
          selected: isSelected,
          label: Text(tag, style: const TextStyle(fontSize: 10)),
          onSelected: (selected) => onTagChanged(tag, selected),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          backgroundColor: isSelected ? tagColor.withValues(alpha: 0.15) : null,
          selectedColor: tagColor.withValues(alpha: 0.2),
          checkmarkColor: tagColor,
          side: BorderSide(
              color: isSelected ? tagColor : colors.border,
              width: isSelected ? 1.5 : 1),
        );
      }).toList();

  Widget _buildDropdownFilter({
    required String label,
    required String? value,
    required Map<String, String> items,
    required void Function(String?) onChanged,
  }) =>
      Builder(
        builder: (context) {
          final theme = Theme.of(context);
          final colors = context.colors;
          final accent =
              ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade;
          return DropdownButtonFormField<String>(
            key: ValueKey('${label}_$value'),
            initialValue: value,
            isExpanded: true,
            dropdownColor: colors.cardSurface,
            borderRadius: AppRadii.button,
            iconEnabledColor: colors.textSecondary,
            style:
                theme.textTheme.bodySmall?.copyWith(color: colors.textPrimary),
            decoration: InputDecoration(
              labelText: label,
              filled: true,
              fillColor: colors.cardSurface.withValues(alpha: 0.5),
              border: OutlineInputBorder(
                borderRadius: AppRadii.button,
                borderSide:
                    BorderSide(color: colors.border.withValues(alpha: 0.5)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: AppRadii.button,
                borderSide:
                    BorderSide(color: colors.border.withValues(alpha: 0.5)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: AppRadii.button,
                borderSide: BorderSide(color: accent, width: 1.5),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              isDense: true,
            ),
            items: [
              DropdownMenuItem<String>(
                child: Text(
                  'All',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.textSecondary),
                ),
              ),
              ...items.entries.map(
                (e) => DropdownMenuItem(
                  value: e.key,
                  child: Text(
                    e.value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
            onChanged: onChanged,
          );
        },
      );

  Map<String, String> _getAvailableYears() {
    final currentYear = DateTime.now().year;
    final years = <String, String>{};
    for (var i = currentYear; i >= currentYear - 10; i--) {
      years[i.toString()] = i.toString();
    }
    return years;
  }
}

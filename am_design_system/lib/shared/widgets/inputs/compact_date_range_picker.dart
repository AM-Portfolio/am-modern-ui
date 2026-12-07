import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/module/module_color_provider.dart';
import '../../../core/theme/app_component_sizes.dart';
import '../../../core/theme/app_radii.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/color_extensions.dart';

/// Shared date-range preset descriptor used by desktop & mobile pickers.
typedef AmDateRangePreset = ({
  String label,
  DateTimeRange Function() buildRange,
});

/// Canonical presets shared between [CompactDateRangePickerDialog] and
/// [AmDateRangeBottomSheet].
List<AmDateRangePreset> amBuildDateRangePresets({DateTimeRange? allTimeRange}) {
  DateTime today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  return [
    (
      label: 'Today',
      buildRange: () {
        final d = today();
        return DateTimeRange(start: d, end: d);
      },
    ),
    (
      label: 'Last 7 days',
      buildRange: () {
        final end = today();
        return DateTimeRange(
          start: end.subtract(const Duration(days: 6)),
          end: end,
        );
      },
    ),
    (
      label: 'Last 30 days',
      buildRange: () {
        final end = today();
        return DateTimeRange(
          start: end.subtract(const Duration(days: 29)),
          end: end,
        );
      },
    ),
    (
      label: 'This month',
      buildRange: () {
        final end = today();
        return DateTimeRange(start: DateTime(end.year, end.month), end: end);
      },
    ),
    (
      label: 'Last month',
      buildRange: () {
        final end = today();
        final firstOfCurrent = DateTime(end.year, end.month);
        final lastOfPrev = firstOfCurrent.subtract(const Duration(days: 1));
        return DateTimeRange(
          start: DateTime(lastOfPrev.year, lastOfPrev.month),
          end: lastOfPrev,
        );
      },
    ),
    (
      label: 'Year to date',
      buildRange: () {
        final end = today();
        return DateTimeRange(start: DateTime(end.year), end: end);
      },
    ),
    (
      label: 'All time',
      buildRange: () {
        final all = allTimeRange;
        if (all != null) {
          return DateTimeRange(
            start: DateTime(all.start.year, all.start.month, all.start.day),
            end: DateTime(all.end.year, all.end.month, all.end.day),
          );
        }
        final end = today();
        return DateTimeRange(
          start: DateTime(end.year - 20, end.month, end.day),
          end: end,
        );
      },
    ),
  ];
}

enum _PickerView { calendar, month, year }

/// Unified design-system date and date-range picker dialog.
///
/// Uses [context.colors], [context.text], [AppSpacing], [AppRadii], and the
/// active page accent ([accentColor] or `Theme.of(context).colorScheme.primary`).
class CompactDateRangePickerDialog extends StatefulWidget {
  const CompactDateRangePickerDialog({
    super.key,
    this.initialDateRange,
    this.accentColor,
    this.firstDate,
    this.lastDate,
    this.allTimeRange,
    this.singleDate = false,
    this.title,
  });

  final DateTimeRange? initialDateRange;
  final Color? accentColor;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final DateTimeRange? allTimeRange;
  final bool singleDate;
  final String? title;

  /// Opens the unified range-picker dialog without nested Dialog wrappers.
  static Future<DateTimeRange?> show(
    BuildContext context, {
    DateTimeRange? initialDateRange,
    Color? accentColor,
    DateTime? firstDate,
    DateTime? lastDate,
    DateTimeRange? allTimeRange,
    bool singleDate = false,
    String? title,
    bool barrierDismissible = true,
  }) {
    final resolvedAccent = accentColor ?? ModuleColorProvider.maybeOf(context);
    return showDialog<DateTimeRange>(
      context: context,
      barrierDismissible: barrierDismissible,
      builder: (_) => CompactDateRangePickerDialog(
        initialDateRange: initialDateRange,
        accentColor: resolvedAccent,
        firstDate: firstDate,
        lastDate: lastDate,
        allTimeRange: allTimeRange,
        singleDate: singleDate,
        title: title,
      ),
    );
  }

  /// Opens the unified picker in single-date selection mode.
  static Future<DateTime?> showSingleDate(
    BuildContext context, {
    DateTime? initialDate,
    Color? accentColor,
    DateTime? firstDate,
    DateTime? lastDate,
    String? title,
    bool barrierDismissible = true,
  }) async {
    final initial = initialDate == null
        ? null
        : DateTimeRange(start: initialDate, end: initialDate);
    final picked = await show(
      context,
      initialDateRange: initial,
      accentColor: accentColor,
      firstDate: firstDate,
      lastDate: lastDate,
      singleDate: true,
      title: title,
      barrierDismissible: barrierDismissible,
    );
    return picked?.start;
  }

  @override
  State<CompactDateRangePickerDialog> createState() =>
      _CompactDateRangePickerDialogState();
}

class _CompactDateRangePickerDialogState
    extends State<CompactDateRangePickerDialog> {
  static const double _sidebarBreakpoint = 500;
  static const double _sidebarWidth = 160;
  static const double _maxRangeDesktopWidth = 600;
  static const double _maxSingleDesktopWidth = 420;
  static const double _maxDialogHeight = 490;
  static const double _stackedHeaderBreakpoint = 320;
  static const int _yearWindowSize = 20;

  _PickerView _viewMode = _PickerView.calendar;
  late DateTime _displayedMonth;
  late int _yearWindowStart;
  DateTime? _startDate;
  DateTime? _endDate;
  bool _selectingStart = true;
  String? _selectedShortcut;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialDateRange;
    if (initial != null) {
      _startDate = _dateOnly(initial.start);
      _endDate = widget.singleDate ? _startDate : _dateOnly(initial.end);
    }
    final anchor = _clampDate(_endDate ?? _startDate ?? _today());
    _displayedMonth = DateTime(anchor.year, anchor.month);
    _yearWindowStart = _initialYearWindowStart(anchor.year);
  }

  static DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  static DateTime _today() => _dateOnly(DateTime.now());

  DateTime get _minDate =>
      _dateOnly(widget.firstDate ?? DateTime(_today().year - 20));

  DateTime get _maxDate => _dateOnly(widget.lastDate ?? _today());

  DateTime _clampDate(DateTime date) {
    final d = _dateOnly(date);
    if (d.isBefore(_minDate)) return _minDate;
    if (d.isAfter(_maxDate)) return _maxDate;
    return d;
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  bool _isDateDisabled(DateTime date) {
    final d = _dateOnly(date);
    return d.isBefore(_minDate) || d.isAfter(_maxDate);
  }

  int _initialYearWindowStart(int anchorYear) {
    final minY = _minDate.year;
    final maxY = math.max(minY, _maxDate.year);
    final latestStart = math.max(minY, maxY - (_yearWindowSize - 1));
    final centered = anchorYear - (_yearWindowSize ~/ 2);
    return centered.clamp(minY, latestStart);
  }

  List<AmDateRangePreset> _availablePresets() {
    return amBuildDateRangePresets(allTimeRange: widget.allTimeRange);
  }

  void _onShortcutSelected(String label, DateTimeRange rawRange) {
    final start = _clampDate(rawRange.start);
    final end = _clampDate(rawRange.end);
    final normalizedEnd = end.isBefore(start) ? start : end;
    setState(() {
      _selectedShortcut = label;
      _startDate = start;
      _endDate = normalizedEnd;
      _displayedMonth = DateTime(normalizedEnd.year, normalizedEnd.month);
      _yearWindowStart = _initialYearWindowStart(normalizedEnd.year);
      _viewMode = _PickerView.calendar;
      _selectingStart = true;
    });
  }

  void _onDateSelected(DateTime date) {
    final picked = _dateOnly(date);
    if (_isDateDisabled(picked)) return;
    setState(() {
      _selectedShortcut = null;
      if (widget.singleDate) {
        _startDate = picked;
        _endDate = picked;
        _selectingStart = true;
        return;
      }
      if (_selectingStart || _startDate == null) {
        _startDate = picked;
        if (_endDate != null && _dateOnly(_endDate!).isBefore(picked)) {
          _endDate = null;
        }
        _selectingStart = false;
      } else if (picked.isBefore(_dateOnly(_startDate!))) {
        _startDate = picked;
        _endDate = null;
        _selectingStart = false;
      } else {
        _endDate = picked;
      }
    });
  }

  void _selectTodaySingle() {
    final today = _today();
    if (_isDateDisabled(today)) return;
    setState(() {
      _startDate = today;
      _endDate = today;
      _displayedMonth = DateTime(today.year, today.month);
      _yearWindowStart = _initialYearWindowStart(today.year);
      _viewMode = _PickerView.calendar;
      _selectedShortcut = null;
    });
  }

  bool _canNavigateHeader(int delta) {
    switch (_viewMode) {
      case _PickerView.calendar:
        if (delta < 0) {
          final prevMonthEnd = DateTime(
            _displayedMonth.year,
            _displayedMonth.month,
            0,
          );
          return !prevMonthEnd.isBefore(_minDate);
        }
        final nextMonthStart = DateTime(
          _displayedMonth.year,
          _displayedMonth.month + 1,
        );
        return !nextMonthStart.isAfter(_maxDate);
      case _PickerView.month:
        return delta < 0
            ? _displayedMonth.year > _minDate.year
            : _displayedMonth.year < _maxDate.year;
      case _PickerView.year:
        return delta < 0
            ? _yearWindowStart > _minDate.year
            : _yearWindowStart + _yearWindowSize <= _maxDate.year;
    }
  }

  void _navigateHeader(int delta) {
    if (!_canNavigateHeader(delta)) return;
    setState(() {
      switch (_viewMode) {
        case _PickerView.calendar:
          _displayedMonth = DateTime(
            _displayedMonth.year,
            _displayedMonth.month + delta,
          );
          break;
        case _PickerView.month:
          final nextYear = (_displayedMonth.year + delta).clamp(
            _minDate.year,
            _maxDate.year,
          );
          _displayedMonth = DateTime(nextYear, _displayedMonth.month);
          break;
        case _PickerView.year:
          final latestStart = math.max(
            _minDate.year,
            _maxDate.year - (_yearWindowSize - 1),
          );
          _yearWindowStart = (_yearWindowStart + delta * _yearWindowSize).clamp(
            _minDate.year,
            latestStart,
          );
          break;
      }
    });
  }

  void _toggleYearMode() {
    setState(() {
      if (_viewMode == _PickerView.calendar) {
        _yearWindowStart = _initialYearWindowStart(_displayedMonth.year);
        _viewMode = _PickerView.year;
      } else {
        _viewMode = _PickerView.calendar;
      }
    });
  }

  void _applySelection() {
    if (_startDate == null) return;
    if (widget.singleDate) {
      Navigator.of(
        context,
      ).pop(DateTimeRange(start: _startDate!, end: _startDate!));
      return;
    }
    final startOnly = _dateOnly(_startDate!);
    final todayClamped = _dateOnly(_clampDate(_today()));
    final fallbackEnd =
        startOnly.isAfter(todayClamped) ? _startDate! : todayClamped;
    final end = _endDate ?? fallbackEnd;
    if (_dateOnly(end).isBefore(startOnly)) {
      Navigator.of(context).pop(DateTimeRange(start: end, end: _startDate!));
    } else {
      Navigator.of(context).pop(DateTimeRange(start: _startDate!, end: end));
    }
  }

  Color _resolveAccent(BuildContext context) =>
      widget.accentColor ??
      ModuleColorProvider.maybeOf(context) ??
      Theme.of(context).colorScheme.primary;

  Color _resolveOnAccent(BuildContext context) {
    final accent = _resolveAccent(context);
    final preferredFg = (widget.accentColor != null ||
            ModuleColorProvider.maybeOf(context) != null)
        ? context.colors.actionPrimaryFg
        : Theme.of(context).colorScheme.onPrimary;
    final accentBrightness = ThemeData.estimateBrightnessForColor(accent);
    if (ThemeData.estimateBrightnessForColor(preferredFg) != accentBrightness) {
      return preferredFg;
    }
    return accentBrightness == Brightness.dark ? Colors.white : Colors.black87;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final viewport = MediaQuery.sizeOf(context);

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.lg,
      ),
      backgroundColor: colors.cardSurface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadii.card,
        side: BorderSide(color: colors.border.withValues(alpha: 0.45)),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, outerConstraints) {
          final maxW = outerConstraints.maxWidth.isFinite
              ? outerConstraints.maxWidth
              : math.max(280.0, viewport.width - AppSpacing.xl);
          final maxH = outerConstraints.maxHeight.isFinite
              ? outerConstraints.maxHeight
              : math.max(320.0, viewport.height - AppSpacing.xxl);

          final useSidebar = !widget.singleDate && maxW >= _sidebarBreakpoint;
          final preferredW = widget.singleDate
              ? _maxSingleDesktopWidth
              : (useSidebar ? _maxRangeDesktopWidth : 440.0);
          final dialogWidth = math.min(preferredW, maxW);
          final dialogHeight = math.min(_maxDialogHeight, maxH);

          return SizedBox(
            width: dialogWidth,
            height: dialogHeight,
            child: widget.singleDate
                ? _buildMainPane(context)
                : (useSidebar
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildSidebar(context),
                          Expanded(child: _buildMainPane(context)),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildCompactPresetBar(context),
                          Divider(height: 1, color: colors.divider),
                          Expanded(child: _buildMainPane(context)),
                        ],
                      )),
          );
        },
      ),
    );
  }

  Widget _buildSidebar(BuildContext context) {
    final colors = context.colors;
    final accent = _resolveAccent(context);
    final presets = _availablePresets();
    return Container(
      width: _sidebarWidth,
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.65),
        border: Border(right: BorderSide(color: colors.divider)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpacing.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Text(
              'Presets',
              style: context.text.caption().copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final preset in presets)
                    _buildShortcutItem(context, preset),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactPresetBar(BuildContext context) {
    final colors = context.colors;
    final accent = _resolveAccent(context);
    final presets = _availablePresets();
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      color: colors.surface.withValues(alpha: 0.65),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final preset in presets) ...[
              _buildCompactPresetChip(context, preset, accent),
              const SizedBox(width: AppSpacing.xs),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCompactPresetChip(
    BuildContext context,
    AmDateRangePreset preset,
    Color accent,
  ) {
    final colors = context.colors;
    final isSelected = _selectedShortcut == preset.label;
    return ChoiceChip(
      label: Text(preset.label),
      selected: isSelected,
      onSelected: (_) => _onShortcutSelected(preset.label, preset.buildRange()),
      visualDensity: VisualDensity.compact,
      selectedColor: accent.withValues(alpha: 0.14),
      backgroundColor: colors.cardSurface,
      side: BorderSide(
        color: isSelected
            ? accent.withValues(alpha: 0.45)
            : colors.border.withValues(alpha: 0.4),
      ),
      labelStyle: context.text.caption().copyWith(
            color: isSelected ? accent : colors.textPrimary,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          ),
    );
  }

  Widget _buildMainPane(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(context),
        Divider(height: 1, color: colors.divider),
        Expanded(child: _buildMainContent(context)),
        Divider(height: 1, color: colors.divider),
        _buildFooter(context),
      ],
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final summary = _buildDateSummary(context);
          final monthNav = _buildMonthNavigator(context);
          if (constraints.maxWidth < _stackedHeaderBreakpoint) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                summary,
                const SizedBox(height: AppSpacing.sm),
                Align(alignment: Alignment.centerRight, child: monthNav),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: summary),
              const SizedBox(width: AppSpacing.sm),
              monthNav,
            ],
          );
        },
      ),
    );
  }

  Widget _buildDateSummary(BuildContext context) {
    final colors = context.colors;
    final accent = _resolveAccent(context);
    final locale = Localizations.localeOf(context).toString();
    final dateFmt = DateFormat('MMM d, yyyy', locale);
    final mutedColor = colors.textSecondary;

    if (widget.singleDate) {
      final canSelectToday = !_isDateDisabled(_today());
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.title != null && widget.title!.isNotEmpty) ...[
            Text(
              widget.title!,
              overflow: TextOverflow.ellipsis,
              style:
                  context.text.caption().copyWith(color: colors.textSecondary),
            ),
            const SizedBox(height: AppSpacing.xxs),
          ],
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                _startDate != null
                    ? dateFmt.format(_startDate!)
                    : 'Select date',
                overflow: TextOverflow.ellipsis,
                style: context.text.sectionTitle(compact: true).copyWith(
                      fontWeight: FontWeight.w700,
                      color: _startDate != null ? accent : mutedColor,
                    ),
              ),
              if (canSelectToday)
                InkWell(
                  onTap: _selectTodaySingle,
                  borderRadius: AppRadii.chip,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xxs + 1,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: AppRadii.chip,
                    ),
                    child: Text(
                      'Today',
                      style: context.text.caption(compact: true).copyWith(
                            color: accent,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.title != null && widget.title!.isNotEmpty) ...[
          Text(
            widget.title!,
            overflow: TextOverflow.ellipsis,
            style: context.text.caption().copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.xxs),
        ],
        InkWell(
          onTap: () => setState(() => _selectingStart = true),
          child: Text(
            _startDate != null ? dateFmt.format(_startDate!) : 'Select start',
            overflow: TextOverflow.ellipsis,
            style: context.text.sectionTitle(compact: true).copyWith(
                  fontWeight: FontWeight.w700,
                  color: _selectingStart ? accent : mutedColor,
                ),
          ),
        ),
        if (_endDate != null || !_selectingStart) ...[
          Text(
            'to',
            style: context.text.caption(compact: true).copyWith(
                  color: colors.textSecondary,
                ),
          ),
          InkWell(
            onTap: () => setState(() => _selectingStart = false),
            child: Text(
              _endDate != null ? dateFmt.format(_endDate!) : 'Select end',
              overflow: TextOverflow.ellipsis,
              style: context.text.sectionTitle(compact: true).copyWith(
                    fontWeight: FontWeight.w700,
                    color: !_selectingStart ? accent : mutedColor,
                  ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMonthNavigator(BuildContext context) {
    final colors = context.colors;
    final locale = Localizations.localeOf(context).toString();
    final title = _viewMode == _PickerView.year
        ? '$_yearWindowStart–${math.min(_maxDate.year, _yearWindowStart + _yearWindowSize - 1)}'
        : _viewMode == _PickerView.month
            ? '${_displayedMonth.year}'
            : DateFormat('MMMM yyyy', locale).format(_displayedMonth);

    final canPrev = _canNavigateHeader(-1);
    final canNext = _canNavigateHeader(1);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: Icon(
            Icons.chevron_left,
            color: canPrev ? colors.textSecondary : colors.textDisabled,
          ),
          onPressed: canPrev ? () => _navigateHeader(-1) : null,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(
            minWidth: AppComponentSizes.iconButtonSizeCompact,
            minHeight: AppComponentSizes.iconButtonSizeCompact,
          ),
          visualDensity: VisualDensity.compact,
        ),
        Flexible(
          child: InkWell(
            onTap: _toggleYearMode,
            borderRadius: AppRadii.button,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.xs,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      title,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.label().copyWith(
                            color: colors.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                  Icon(
                    _viewMode == _PickerView.calendar
                        ? Icons.arrow_drop_down
                        : Icons.arrow_drop_up,
                    color: colors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
        IconButton(
          icon: Icon(
            Icons.chevron_right,
            color: canNext ? colors.textSecondary : colors.textDisabled,
          ),
          onPressed: canNext ? () => _navigateHeader(1) : null,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(
            minWidth: AppComponentSizes.iconButtonSizeCompact,
            minHeight: AppComponentSizes.iconButtonSizeCompact,
          ),
          visualDensity: VisualDensity.compact,
        ),
      ],
    );
  }

  Widget _buildFooter(BuildContext context) {
    final colors = context.colors;
    final accent = _resolveAccent(context);
    final onAccent = _resolveOnAccent(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + AppSpacing.xs,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            style: TextButton.styleFrom(
              foregroundColor: colors.textSecondary,
              shape: RoundedRectangleBorder(borderRadius: AppRadii.button),
            ),
            child: const Text('Cancel'),
          ),
          const SizedBox(width: AppSpacing.sm),
          ElevatedButton(
            onPressed: _startDate != null ? _applySelection : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: onAccent,
              shape: RoundedRectangleBorder(borderRadius: AppRadii.button),
            ),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
  }

  Widget _buildMainContent(BuildContext context) {
    final colors = context.colors;
    switch (_viewMode) {
      case _PickerView.year:
        return _buildYearGrid(context);
      case _PickerView.month:
        return _buildMonthGrid(context);
      case _PickerView.calendar:
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.xs,
              ),
              child: Row(
                children: ['Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa']
                    .map(
                      (d) => Expanded(
                        child: Center(
                          child: Text(
                            d,
                            style: context.text.caption().copyWith(
                                  color: colors.textSecondary,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
            Expanded(child: _buildCalendarGrid(context)),
          ],
        );
    }
  }

  Widget _buildResponsiveGrid({
    required int columns,
    required int rows,
    required int itemCount,
    required double spacing,
    required double minRowHeight,
    required double fallbackAspectRatio,
    required EdgeInsets padding,
    required Widget Function(BuildContext context, int index) itemBuilder,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final innerWidth = math.max(
          1.0,
          constraints.maxWidth - padding.horizontal,
        );
        final innerHeight = math.max(
          1.0,
          constraints.maxHeight - padding.vertical,
        );
        final cellWidth = math.max(
          1.0,
          (innerWidth - spacing * (columns - 1)) / columns,
        );
        final cellHeight = math.max(
          1.0,
          (innerHeight - spacing * (rows - 1)) / rows,
        );
        final fitsWithoutScroll = cellHeight >= minRowHeight;
        final safeHeight = math.max(1.0, cellHeight - 0.5);
        final aspectRatio = fitsWithoutScroll
            ? math.max(0.85, cellWidth / safeHeight)
            : fallbackAspectRatio;

        return GridView.builder(
          physics: fitsWithoutScroll
              ? const NeverScrollableScrollPhysics()
              : const AlwaysScrollableScrollPhysics(),
          padding: padding,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: spacing,
            crossAxisSpacing: spacing,
            childAspectRatio: aspectRatio,
          ),
          itemCount: itemCount,
          itemBuilder: itemBuilder,
        );
      },
    );
  }

  Widget _buildGridTile(
    BuildContext context, {
    required String label,
    required bool isSelected,
    required bool isDisabled,
    required VoidCallback? onTap,
  }) {
    final colors = context.colors;
    final accent = _resolveAccent(context);
    final onAccent = _resolveOnAccent(context);
    return InkWell(
      onTap: isDisabled ? null : onTap,
      borderRadius: AppRadii.button,
      child: Container(
        decoration: BoxDecoration(
          color: isSelected
              ? accent
              : (isDisabled ? null : colors.surface.withValues(alpha: 0.7)),
          borderRadius: AppRadii.button,
          border: isSelected || isDisabled
              ? null
              : Border.all(color: colors.border.withValues(alpha: 0.35)),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: context.text.label().copyWith(
                color: isSelected
                    ? onAccent
                    : isDisabled
                        ? colors.textDisabled
                        : colors.textPrimary,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
        ),
      ),
    );
  }

  Widget _buildYearGrid(BuildContext context) {
    final minY = _minDate.year;
    final maxY = _maxDate.year;
    final years = List.generate(
      _yearWindowSize,
      (index) => _yearWindowStart + index,
    );

    return _buildResponsiveGrid(
      columns: 5,
      rows: 4,
      itemCount: years.length,
      spacing: AppSpacing.sm,
      minRowHeight: 32,
      fallbackAspectRatio: 2.0,
      padding: const EdgeInsets.all(AppSpacing.md),
      itemBuilder: (context, index) {
        final year = years[index];
        final isDisabled = year < minY || year > maxY;
        return _buildGridTile(
          context,
          label: '$year',
          isSelected: year == _displayedMonth.year,
          isDisabled: isDisabled,
          onTap: () {
            final target = _clampDate(DateTime(year, _displayedMonth.month));
            setState(() {
              _displayedMonth = DateTime(target.year, target.month);
              _viewMode = _PickerView.month;
            });
          },
        );
      },
    );
  }

  Widget _buildMonthGrid(BuildContext context) {
    final locale = Localizations.localeOf(context).toString();
    final months = DateFormat(null, locale).dateSymbols.SHORTMONTHS;

    return _buildResponsiveGrid(
      columns: 4,
      rows: 3,
      itemCount: 12,
      spacing: AppSpacing.sm,
      minRowHeight: 36,
      fallbackAspectRatio: 2.0,
      padding: const EdgeInsets.all(AppSpacing.md),
      itemBuilder: (context, index) {
        final monthIndex = index + 1;
        final monthStart = DateTime(_displayedMonth.year, monthIndex);
        final monthEnd = DateTime(
          _displayedMonth.year,
          monthIndex,
          DateUtils.getDaysInMonth(_displayedMonth.year, monthIndex),
        );
        final isDisabled =
            monthEnd.isBefore(_minDate) || monthStart.isAfter(_maxDate);

        return _buildGridTile(
          context,
          label: months[index],
          isSelected: monthIndex == _displayedMonth.month,
          isDisabled: isDisabled,
          onTap: () {
            setState(() {
              _displayedMonth = DateTime(_displayedMonth.year, monthIndex);
              _viewMode = _PickerView.calendar;
            });
          },
        );
      },
    );
  }

  Widget _buildShortcutItem(BuildContext context, AmDateRangePreset preset) {
    final colors = context.colors;
    final accent = _resolveAccent(context);
    final isSelected = _selectedShortcut == preset.label;
    return InkWell(
      onTap: () => _onShortcutSelected(preset.label, preset.buildRange()),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 12,
        ),
        color: isSelected ? accent.withValues(alpha: 0.12) : null,
        child: Text(
          preset.label,
          style: context.text.label().copyWith(
                color: isSelected ? accent : colors.textPrimary,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
        ),
      ),
    );
  }

  Widget _buildCalendarGrid(BuildContext context) {
    final colors = context.colors;
    final accent = _resolveAccent(context);
    final onAccent = _resolveOnAccent(context);
    final year = _displayedMonth.year;
    final month = _displayedMonth.month;
    final daysInMonth = DateUtils.getDaysInMonth(year, month);
    final firstDayWeekday = DateTime(year, month, 1).weekday % 7;
    const totalSlots = 42;
    final today = _today();
    final startDay = _startDate != null ? _dateOnly(_startDate!) : null;
    final endDay = _endDate != null ? _dateOnly(_endDate!) : null;

    return _buildResponsiveGrid(
      columns: 7,
      rows: 6,
      itemCount: totalSlots,
      spacing: AppSpacing.xxs,
      minRowHeight: 26,
      fallbackAspectRatio: 1.35,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      itemBuilder: (context, index) {
        final dayOffset = index - firstDayWeekday + 1;
        if (dayOffset < 1 || dayOffset > daysInMonth) {
          return const SizedBox.shrink();
        }

        final date = DateTime(year, month, dayOffset);
        final isDisabled = _isDateDisabled(date);
        final isStart = startDay != null && _isSameDay(date, startDay);
        final isEnd = endDay != null && _isSameDay(date, endDay);
        final inBetween = !widget.singleDate &&
            startDay != null &&
            endDay != null &&
            date.isAfter(startDay) &&
            date.isBefore(endDay);
        final isToday = _isSameDay(date, today);

        BoxDecoration? decoration;
        Color textColor = colors.textPrimary;

        if (isDisabled) {
          textColor = colors.textDisabled;
        } else if (isStart || isEnd) {
          decoration = BoxDecoration(color: accent, shape: BoxShape.circle);
          textColor = onAccent;
        } else if (inBetween) {
          decoration = BoxDecoration(color: accent.withValues(alpha: 0.14));
        } else if (isToday) {
          decoration = BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: accent.withValues(alpha: 0.55)),
          );
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: isDisabled ? null : () => _onDateSelected(date),
          child: Container(
            decoration: decoration,
            alignment: Alignment.center,
            child: Text(
              '$dayOffset',
              style: context.text.label().copyWith(
                    color: textColor,
                    fontWeight:
                        (isStart || isEnd) ? FontWeight.w700 : FontWeight.w500,
                  ),
            ),
          ),
        );
      },
    );
  }
}

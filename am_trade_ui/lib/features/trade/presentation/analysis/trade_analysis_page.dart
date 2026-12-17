import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../shared/core/ui/components/trade/compact_date_range_picker.dart';
import '../../internal/domain/entities/metrics/metrics_filter_request.dart';
import '../../internal/domain/enums/metric_types.dart';
import '../../providers/trade_metrics_providers.dart';
import '../metrics/cubit/trade_metrics_cubit.dart';
import '../metrics/cubit/trade_metrics_state.dart';
import 'models/analysis_csv_exporter.dart';
import 'tabs/overview_analysis_tab.dart';
import 'tabs/risk_analysis_tab.dart';
import 'tabs/timing_analysis_tab.dart';
import 'widgets/analysis_shared_widgets.dart';

enum _AnalysisTab { overview, timing, risk }

const double _kControlHeight = 40.0;

double _controlRadius(BuildContext context) {
  final config = DesignSystemProvider.of(context);
  final isIosNative =
      !kIsWeb && Theme.of(context).platform == TargetPlatform.iOS;
  return isIosNative ? config.defaultRadius / 2 : config.defaultRadius;
}

const _datePresetOptions = <({String key, String label})>[
  (key: 'all', label: 'All time'),
  (key: '7d', label: 'Last 7 days'),
  (key: '30d', label: 'Last 30 days'),
  (key: '90d', label: 'Last 90 days'),
  (key: 'ytd', label: 'Year to date'),
  (key: 'custom', label: 'Custom range…'),
];

/// Trade module accent — prefers [ModuleColorProvider], falls back to
/// [ModuleColors.trade] (brand-synced).
Color _analysisAccent(BuildContext context) =>
    ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade;

/// Analysis hub — Timing-first edge analytics.
///
/// Surfaces/text/status from [context.colors]; accents via [_analysisAccent].
/// Mobile: Style + date chip + Apply. Desktop: wrap header + compact dialog.
class TradeAnalysisPage extends ConsumerStatefulWidget {
  const TradeAnalysisPage({
    super.key,
    required this.portfolioId,
    this.portfolioName,
    this.onOpenCalendar,
    this.onOpenJournalInsights,
    this.embedded = false,
    this.mobilePortfolioPicker,
  });

  final String portfolioId;
  final String? portfolioName;
  final VoidCallback? onOpenCalendar;
  final VoidCallback? onOpenJournalInsights;

  /// When true (mobile tab body), skip outer [Scaffold] to avoid nesting.
  final bool embedded;
  final Widget? mobilePortfolioPicker;

  @override
  ConsumerState<TradeAnalysisPage> createState() => _TradeAnalysisPageState();
}

class _TradeAnalysisPageState extends ConsumerState<TradeAnalysisPage> {
  _AnalysisTab _tab = _AnalysisTab.overview;
  late DateTime _startDate;
  late DateTime _endDate;
  bool _usingAllTime = true;
  String _datePresetKey = 'all';
  String? _holdingStyle;

  /// Backend holding-style keys only — never forward arbitrary UI strings.
  static const _allowedHoldingStyles = {'SCALPER', 'INTRADAY', 'SWING'};

  static DateTimeRange get _allTimeRange {
    final range = TimeFrame.all.dateRange;
    return DateTimeRange(start: range.start, end: range.end);
  }

  String? _sanitizeHoldingStyle(String? style) {
    if (style == null || style.isEmpty) return null;
    final key = style.trim().toUpperCase();
    return _allowedHoldingStyles.contains(key) ? key : null;
  }

  @override
  void initState() {
    super.initState();
    final all = _allTimeRange;
    _startDate = all.start;
    _endDate = all.end;
    _usingAllTime = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadMetrics();
    });
  }

  @override
  void didUpdateWidget(covariant TradeAnalysisPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.portfolioId != widget.portfolioId) {
      _loadMetrics();
    }
  }

  Future<void> _loadMetrics() async {
    try {
      final resolved = await ref.read(tradeMetricsCubitProvider.future);
      if (!mounted) return;
      if (widget.portfolioId.trim().isEmpty) return;
      resolved.loadMetrics(
        MetricsFilterRequest(
          portfolioIds: [widget.portfolioId],
          startDate: _startDate,
          endDate: _endDate,
          metricTypes: const [
            MetricTypes.performance,
            MetricTypes.risk,
            MetricTypes.distribution,
            MetricTypes.strategy,
            MetricTypes.timing,
          ],
          holdingStyle: _sanitizeHoldingStyle(_holdingStyle),
        ),
      );
    } catch (_) {
      // Cubit/error UI owns failure presentation — never surface internals here.
      if (!mounted) return;
    }
  }

  void _onHoldingStyleChanged(String? style, {bool autoLoad = true}) {
    setState(() => _holdingStyle = _sanitizeHoldingStyle(style));
    if (autoLoad) _loadMetrics();
  }

  void _resetToAllTime() {
    final all = _allTimeRange;
    setState(() {
      _startDate = all.start;
      _endDate = all.end;
      _usingAllTime = true;
      _datePresetKey = 'all';
    });
    _loadMetrics();
  }

  Future<void> _onDatePresetSelected(
    String presetKey, {
    required bool mobile,
  }) async {
    if (presetKey == 'custom') {
      await _pickDateRange(mobile: mobile);
      return;
    }

    final now = DateTime.now();
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);
    late final DateTime nextStart;
    late final DateTime nextEnd;
    bool allTime = false;

    switch (presetKey) {
      case '7d':
        nextStart = DateTime(now.year, now.month, now.day)
            .subtract(const Duration(days: 6));
        nextEnd = todayEnd;
      case '30d':
        nextStart = DateTime(now.year, now.month, now.day)
            .subtract(const Duration(days: 29));
        nextEnd = todayEnd;
      case '90d':
        nextStart = DateTime(now.year, now.month, now.day)
            .subtract(const Duration(days: 89));
        nextEnd = todayEnd;
      case 'ytd':
        nextStart = DateTime(now.year, 1, 1);
        nextEnd = todayEnd;
      case 'all':
      default:
        final all = _allTimeRange;
        nextStart = all.start;
        nextEnd = all.end;
        allTime = true;
    }

    setState(() {
      _startDate = nextStart;
      _endDate = nextEnd;
      _usingAllTime = allTime;
      _datePresetKey = presetKey;
    });
    if (!mobile) await _loadMetrics();
  }

  Future<void> _pickDateRange({required bool mobile}) async {
    final accent = _analysisAccent(context);
    final initial = DateTimeRange(start: _startDate, end: _endDate);
    final all = _allTimeRange;

    DateTimeRange? picked;
    if (mobile) {
      final result = await AmDateRangeBottomSheet.show(
        context,
        initialRange: initial,
        accentColor: accent,
        allTimeRange: all,
      );
      picked = result?.range;
    } else {
      picked = await TradeCompactDateRangePickerDialog.show(
        context,
        initialDateRange: initial,
        accentColor: accent,
        allTimeRange: all,
      );
    }
    if (picked == null || !mounted) return;

    final choseAllTime = _isSameCalendarDay(picked.start, all.start) &&
        _isSameCalendarDay(picked.end, all.end);

    setState(() {
      _startDate = picked!.start;
      _endDate = picked.end;
      _usingAllTime = choseAllTime;
      _datePresetKey = choseAllTime ? 'all' : 'custom';
    });
    // Mobile: Apply loads. Desktop: apply immediately after pick.
    if (!mobile) await _loadMetrics();
  }

  static bool _isSameCalendarDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _dateLabel(BuildContext context) {
    if (_usingAllTime) return 'All time';
    final locale = Localizations.localeOf(context).toString();
    final sameYear = _startDate.year == _endDate.year;
    final short = sameYear ? 'MMM d' : 'MMM d, yyyy';
    final fmt = DateFormat(short, locale);
    return '${fmt.format(_startDate)} – ${fmt.format(_endDate)}';
  }

  Future<void> _openExportDialog() async {
    final cubitAsync = ref.read(tradeMetricsCubitProvider);
    final cubit = cubitAsync.value;
    final state = cubit?.state;
    if (state is! TradeMetricsLoaded) {
      final colors = context.colors;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Load closed trade metrics first before exporting CSV.',
            style: context.text.body(compact: true).copyWith(
                  color: colors.actionPrimaryFg,
                ),
          ),
          backgroundColor: colors.textPrimary,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final csv = AnalysisCsvExporter.buildSummaryCsv(
      response: state.metrics,
      portfolioId: widget.portfolioId,
      rangeLabel: _dateLabel(context),
    );
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        final colors = dialogCtx.colors;
        final accent =
            ModuleColorProvider.maybeOf(dialogCtx) ?? ModuleColors.trade;
        return AlertDialog(
          title: const Text('Export Analysis Summary (CSV)'),
          content: SizedBox(
            width: 560,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Realized closed-trade metrics for ${widget.portfolioName ?? widget.portfolioId}',
                  style: dialogCtx.text.caption().copyWith(
                        color: colors.textSecondary,
                      ),
                ),
                const SizedBox(height: AppSpacing.sm),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(AppRadii.sm),
                      border: Border.all(color: colors.border),
                    ),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        csv,
                        style: dialogCtx.text.caption().copyWith(
                              fontFamily: 'monospace',
                              color: colors.textPrimary,
                            ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            AppButton(
              text: 'Close',
              type: AppButtonType.text,
              textColor: colors.textSecondary,
              onPressed: () => Navigator.of(dialogCtx).pop(),
            ),
            AppButton(
              text: 'Copy CSV',
              icon: Icons.copy_rounded,
              backgroundColor: accent,
              textColor: colors.actionPrimaryFg,
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: csv));
                if (!dialogCtx.mounted) return;
                Navigator.of(dialogCtx).pop();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Analysis CSV copied to clipboard.',
                      style: context.text.body(compact: true).copyWith(
                            color: context.colors.actionPrimaryFg,
                          ),
                    ),
                    backgroundColor: context.colors.textPrimary,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }

  bool _useMobileChrome(BoxConstraints constraints) =>
      widget.embedded ||
      DeviceUtils.isMobile(context) ||
      constraints.maxWidth < 720;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = _analysisAccent(context);
    final cubitAsync = ref.watch(tradeMetricsCubitProvider);

    final body = LayoutBuilder(
      builder: (context, constraints) {
        final mobile = _useMobileChrome(constraints);
        // Inherit parent scaffold when embedded (Trade mobile/web shell).
        final content = Padding(
          padding: EdgeInsets.fromLTRB(
            mobile ? AppSpacing.md : AppSpacing.lg,
            AppSpacing.md,
            mobile ? AppSpacing.md : AppSpacing.lg,
            AppSpacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PortfolioContextLabel(
                name: widget.portfolioName,
                id: widget.portfolioId,
              ),
              if (mobile)
                _MobileAnalysisChrome(
                  tab: _tab,
                  onTabSelected: (tab) => setState(() => _tab = tab),
                  holdingStyle: _holdingStyle,
                  onHoldingStyleChanged: (style) =>
                      _onHoldingStyleChanged(style, autoLoad: false),
                  dateLabel: _dateLabel(context),
                  datePresetKey: _datePresetKey,
                  onDatePresetSelected: (key) =>
                      _onDatePresetSelected(key, mobile: true),
                  onApply: _loadMetrics,
                  accent: accent,
                  portfolioPicker: widget.mobilePortfolioPicker,
                )
              else ...[
                AnalysisGlassSurface(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  borderRadius: AppRadii.card,
                  accentTint: accent,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    runSpacing: AppSpacing.sm,
                    children: [
                      _AnalysisTabBar(
                        selected: _tab,
                        onSelected: (tab) => setState(() => _tab = tab),
                        filled: true,
                        accent: accent,
                      ),
                      Wrap(
                        spacing: AppSpacing.sm,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _HoldingStyleFilter(
                            selected: _holdingStyle,
                            onChanged: _onHoldingStyleChanged,
                            filled: false,
                            stacked: false,
                            accent: accent,
                          ),
                          _DateApplyBar(
                            dateLabel: _dateLabel(context),
                            datePresetKey: _datePresetKey,
                            usingAllTime: _usingAllTime,
                            onDatePresetSelected: (key) =>
                                _onDatePresetSelected(key, mobile: false),
                            onResetAllTime: _resetToAllTime,
                            onApply: _loadMetrics,
                            onRefresh: _loadMetrics,
                            onDownload: _openExportDialog,
                            accent: accent,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Expanded(
                child: cubitAsync.when(
                  loading: () => Center(
                    child: CircularProgressIndicator(color: accent),
                  ),
                  error: (_, __) => AmErrorWidget(
                    message: 'Could not load metrics. Please try again.',
                    onRetry: _loadMetrics,
                  ),
                  data: (cubit) {
                    if (_tab == _AnalysisTab.timing) {
                      return TimingAnalysisTab(
                        cubit: cubit,
                        onApply: _loadMetrics,
                        compact: mobile,
                        accent: accent,
                      );
                    }
                    return BlocBuilder<TradeMetricsCubit, TradeMetricsState>(
                      bloc: cubit,
                      builder: (context, state) {
                        if (state is TradeMetricsLoading ||
                            state is TradeMetricsInitial) {
                          return Center(
                            child: CircularProgressIndicator(color: accent),
                          );
                        }
                        if (state is TradeMetricsError) {
                          return AmErrorWidget(
                            message: state.message,
                            onRetry: _loadMetrics,
                          );
                        }
                        if (state is! TradeMetricsLoaded) {
                          return const SizedBox.shrink();
                        }
                        if (_tab == _AnalysisTab.overview) {
                          return OverviewAnalysisTab(
                            response: state.metrics,
                            rangeLabel: _dateLabel(context),
                            onResetFilters: _resetToAllTime,
                          );
                        }
                        return RiskAnalysisTab(
                          response: state.metrics,
                          rangeLabel: _dateLabel(context),
                          onResetFilters: _resetToAllTime,
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );

        final ambient = AnalysisAmbientBackdrop(
          accent: accent,
          child: content,
        );

        if (widget.embedded) return ambient;

        return ColoredBox(
          color: colors.scaffoldBackground,
          child: ambient,
        );
      },
    );

    if (widget.embedded) return body;

    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: body,
    );
  }
}

/// Mobile Metrics chrome: glass header with portfolio picker + tabs + unified
/// design-system filter dropdowns & Apply button.
class _MobileAnalysisChrome extends StatelessWidget {
  const _MobileAnalysisChrome({
    required this.tab,
    required this.onTabSelected,
    required this.holdingStyle,
    required this.onHoldingStyleChanged,
    required this.dateLabel,
    required this.datePresetKey,
    required this.onDatePresetSelected,
    required this.onApply,
    required this.accent,
    this.portfolioPicker,
  });

  final _AnalysisTab tab;
  final ValueChanged<_AnalysisTab> onTabSelected;
  final String? holdingStyle;
  final ValueChanged<String?> onHoldingStyleChanged;
  final String dateLabel;
  final String datePresetKey;
  final ValueChanged<String> onDatePresetSelected;
  final VoidCallback onApply;
  final Color accent;
  final Widget? portfolioPicker;

  /// Dropdown uses '' for All so [CustomDropdown] always has a non-null value.
  static const _styleOptions = <({String label, String key})>[
    (label: 'All', key: ''),
    (label: 'Scalper', key: 'SCALPER'),
    (label: 'Intraday', key: 'INTRADAY'),
    (label: 'Swing', key: 'SWING'),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    final styleKey = holdingStyle ?? '';
    final radius = _controlRadius(context);
    final controlBg =
        colors.surface.withValues(alpha: isDark ? 0.58 : 0.88);
    final controlBorder = accent.withValues(alpha: isDark ? 0.34 : 0.28);

    return AnalysisGlassSurface(
      padding: const EdgeInsets.all(AppSpacing.sm),
      borderRadius: AppRadii.card,
      accentTint: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final pickerWidth =
                  (constraints.maxWidth * 0.32).clamp(94.0, 114.0);
              return Row(
                children: [
                  if (portfolioPicker != null) ...[
                    SizedBox(width: pickerWidth, child: portfolioPicker),
                    const SizedBox(width: AppSpacing.sm),
                  ],
                  Expanded(
                    child: _AnalysisTabBar(
                      selected: tab,
                      onSelected: onTabSelected,
                      filled: true,
                      accent: accent,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.sm + 2),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: CustomDropdown<String>(
                  value: styleKey,
                  hint: 'Style',
                  height: _kControlHeight,
                  fontSize: AppTypeScale.md,
                  iconSize: 18,
                  borderRadius: radius,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm + 2,
                  ),
                  primaryColor: accent,
                  backgroundColor: controlBg,
                  menuBackgroundColor: colors.cardSurface,
                  borderColor: controlBorder,
                  textColor: colors.textPrimary,
                  leading: Icon(
                    Icons.tune_rounded,
                    size: 15,
                    color: accent,
                  ),
                  items: [
                    for (final o in _styleOptions)
                      DropdownMenuItem<String>(
                        value: o.key,
                        child: Text(o.label),
                      ),
                  ],
                  onChanged: (key) {
                    if (key == null) return;
                    onHoldingStyleChanged(key.isEmpty ? null : key);
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                flex: 4,
                child: _DatePresetDropdown(
                  dateLabel: dateLabel,
                  presetKey: datePresetKey,
                  accent: accent,
                  borderRadius: radius,
                  backgroundColor: controlBg,
                  borderColor: controlBorder,
                  isExpanded: true,
                  onSelected: onDatePresetSelected,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              AppButton(
                text: 'Apply',
                type: AppButtonType.primary,
                onPressed: onApply,
                height: _kControlHeight,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                backgroundColor: accent,
                textColor: colors.actionPrimaryFg,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Design-system [CustomDropdown] for selecting quick date presets or opening
/// the full custom date range picker.
class _DatePresetDropdown extends StatelessWidget {
  const _DatePresetDropdown({
    required this.dateLabel,
    required this.presetKey,
    required this.accent,
    required this.borderRadius,
    required this.backgroundColor,
    required this.borderColor,
    required this.onSelected,
    this.isExpanded = true,
  });

  final String dateLabel;
  final String presetKey;
  final Color accent;
  final double borderRadius;
  final Color backgroundColor;
  final Color borderColor;
  final ValueChanged<String> onSelected;
  final bool isExpanded;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return CustomDropdown<String>(
      value: presetKey,
      hint: 'All time',
      height: _kControlHeight,
      isExpanded: isExpanded,
      fontSize: AppTypeScale.md,
      iconSize: 18,
      borderRadius: borderRadius,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
      ),
      primaryColor: accent,
      backgroundColor: backgroundColor,
      menuBackgroundColor: colors.cardSurface,
      borderColor: borderColor,
      textColor: colors.textPrimary,
      menuMaxWidth: 200,
      leading: Icon(
        Icons.calendar_today_outlined,
        size: 15,
        color: accent,
      ),
      selectedItemBuilder: (ctx, _) => Text(
        dateLabel,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: colors.textPrimary,
          fontSize: AppTypeScale.md,
          fontWeight: FontWeight.w500,
        ),
      ),
      items: [
        for (final preset in _datePresetOptions)
          DropdownMenuItem<String>(
            value: preset.key,
            child: Text(preset.label),
          ),
      ],
      onChanged: (key) {
        if (key == null) return;
        onSelected(key);
      },
    );
  }
}

class _DateApplyBar extends StatelessWidget {
  const _DateApplyBar({
    required this.dateLabel,
    required this.datePresetKey,
    required this.usingAllTime,
    required this.onDatePresetSelected,
    required this.onResetAllTime,
    required this.onApply,
    required this.onRefresh,
    required this.onDownload,
    required this.accent,
  });

  final String dateLabel;
  final String datePresetKey;
  final bool usingAllTime;
  final ValueChanged<String> onDatePresetSelected;
  final VoidCallback onResetAllTime;
  final VoidCallback onApply;
  final VoidCallback onRefresh;
  final VoidCallback onDownload;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    final radius = _controlRadius(context);
    final controlBg =
        colors.surface.withValues(alpha: isDark ? 0.58 : 0.88);
    final controlBorder = accent.withValues(alpha: isDark ? 0.34 : 0.28);

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _DatePresetDropdown(
          dateLabel: dateLabel,
          presetKey: datePresetKey,
          accent: accent,
          borderRadius: radius,
          backgroundColor: controlBg,
          borderColor: controlBorder,
          isExpanded: false,
          onSelected: onDatePresetSelected,
        ),
        if (!usingAllTime)
          AppButton(
            text: 'All time',
            type: AppButtonType.text,
            onPressed: onResetAllTime,
            height: _kControlHeight,
            textColor: accent,
          ),
        AppButton(
          text: 'Apply',
          type: AppButtonType.primary,
          onPressed: onApply,
          height: _kControlHeight,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          backgroundColor: accent,
          textColor: colors.actionPrimaryFg,
        ),
        _DesktopHeaderIconButton(
          tooltip: 'Refresh metrics',
          icon: Icons.refresh_rounded,
          accent: accent,
          onPressed: onRefresh,
        ),
        _DesktopHeaderIconButton(
          tooltip: 'Export summary CSV',
          icon: Icons.download_outlined,
          accent: accent,
          onPressed: onDownload,
        ),
      ],
    );
  }
}

class _DesktopHeaderIconButton extends StatelessWidget {
  const _DesktopHeaderIconButton({
    required this.tooltip,
    required this.icon,
    required this.accent,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final Color accent;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final radius = _controlRadius(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: onPressed,
          child: Container(
            width: _kControlHeight,
            height: _kControlHeight,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: accent),
            ),
            child: Icon(icon, size: 18, color: accent),
          ),
        ),
      ),
    );
  }
}

class _HoldingStyleFilter extends StatelessWidget {
  const _HoldingStyleFilter({
    required this.selected,
    required this.onChanged,
    required this.accent,
    this.filled = false,
    this.stacked = false,
  });

  final String? selected;
  final ValueChanged<String?> onChanged;
  final Color accent;
  final bool filled;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    Widget pill(String label, String? value) {
      return AmToggleChip(
        label: label,
        selected: selected == value,
        compact: true,
        filled: filled,
        accentColor: accent,
        onTap: () => onChanged(value),
      );
    }

    final pills = Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        pill('All', null),
        pill('Scalper <15m', 'SCALPER'),
        pill('Intraday 15m–24h', 'INTRADAY'),
        pill('Swing ≥24h', 'SWING'),
      ],
    );

    final label = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          stacked ? 'Holding style' : 'Holding style:',
          style: context.text.label(compact: true).copyWith(
                color: colors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
        ),
        if (stacked) ...[
          const SizedBox(width: AppSpacing.xs),
          Tooltip(
            message:
                'Inferred from hold time: Scalper <15m, Intraday 15m–24h, Swing ≥24h',
            child: Icon(
              Icons.info_outline,
              size: 14,
              color: colors.textSecondary.withValues(alpha: 0.7),
            ),
          ),
        ],
      ],
    );

    if (!stacked) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          label,
          const SizedBox(width: AppSpacing.sm),
          pills,
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        label,
        const SizedBox(height: AppSpacing.sm),
        pills,
      ],
    );
  }
}

class _AnalysisTabBar extends StatelessWidget {
  const _AnalysisTabBar({
    required this.selected,
    required this.onSelected,
    required this.accent,
    this.filled = false,
  });

  final _AnalysisTab selected;
  final ValueChanged<_AnalysisTab> onSelected;
  final Color accent;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final chips = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final tab in _AnalysisTab.values) ...[
            if (tab.index > 0) const SizedBox(width: AppSpacing.xs),
            AmToggleChip(
              label: _label(tab),
              selected: selected == tab,
              compact: true,
              filled: filled,
              accentColor: accent,
              borderRadius: AppRadii.chip,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm + 3,
                vertical: 5,
              ),
              onTap: () => onSelected(tab),
            ),
          ],
        ],
      ),
    );

    return SizedBox(
      height: 36,
      child: AnalysisGlassSurface(
        isNested: true,
        borderRadius: AppRadii.chip,
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
        child: Center(widthFactor: 1, child: chips),
      ),
    );
  }

  String _label(_AnalysisTab tab) => switch (tab) {
        _AnalysisTab.overview => 'Overview',
        _AnalysisTab.timing => 'Timing',
        _AnalysisTab.risk => 'Risk & Size',
      };
}

class _PortfolioContextLabel extends StatelessWidget {
  const _PortfolioContextLabel({required this.name, required this.id});

  final String? name;
  final String id;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final label = (name == null || name!.trim().isEmpty) ? id : name!.trim();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        children: [
          Icon(Icons.account_balance_wallet_outlined,
              size: 16, color: colors.textSecondary),
          const SizedBox(width: AppSpacing.xs),
          Text('Analysis for',
              style: context.text
                  .label(compact: true)
                  .copyWith(color: colors.textSecondary)),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.label(compact: true).copyWith(
                    color: colors.textPrimary, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

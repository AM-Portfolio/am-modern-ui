import 'package:am_common/am_common.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Reads integer metadata defensively whether backend emitted int, double, or String.
int readIntMetadata(Map<String, dynamic> metadata, String key,
    {int fallback = 0}) {
  final raw = metadata[key];
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw) ?? fallback;
  return fallback;
}

/// Formats signed currency values using the user's configured currency symbol.
String formatSignedMoney(
  double? value, {
  CurrencyConfig currency = CurrencyConfig.inr,
  int decimals = 2,
  bool showPositiveSign = true,
}) {
  if (value == null || !value.isFinite) return '—';
  final locale = currency.code == 'INR' ? 'en_IN' : 'en_US';
  final fmt = NumberFormat.currency(
    locale: locale,
    symbol: currency.symbol,
    decimalDigits: decimals,
  );
  final absFormatted = fmt.format(value.abs());
  if (value > 0 && showPositiveSign) return '+$absFormatted';
  if (value < 0) return '-$absFormatted';
  return absFormatted;
}

String formatSignedPercent(double? value,
    {int decimals = 1, bool showSign = false}) {
  if (value == null || !value.isFinite) return '—';
  final prefix = (value > 0 && showSign) ? '+' : '';
  return '$prefix${value.toStringAsFixed(decimals)}%';
}

String formatRatio(double? value, {int decimals = 2}) {
  if (value == null || !value.isFinite) return '—';
  return value.toStringAsFixed(decimals);
}

String formatDurationFromMinutes(double? minutes) {
  if (minutes == null || !minutes.isFinite || minutes < 0) return '—';
  if (minutes < 1) return '<1m';
  if (minutes < 60) return '${minutes.round()}m';
  final hours = minutes / 60;
  if (hours < 24) {
    final wholeH = hours.floor();
    final remM = (minutes - wholeH * 60).round();
    return remM == 0 ? '${wholeH}h' : '${wholeH}h ${remM}m';
  }
  final days = (hours / 24).toStringAsFixed(1);
  return '${days}d';
}

/// Soft theme-aware ambient canvas behind analysis & journal pages so frosted
/// glassmorphic cards have subtle depth without diverging from [context.colors].
class AnalysisAmbientBackdrop extends StatelessWidget {
  const AnalysisAmbientBackdrop({
    super.key,
    required this.accent,
    required this.child,
  });

  final Color accent;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(
              colors.scaffoldBackground,
              accent,
              isDark ? 0.08 : 0.05,
            )!,
            colors.scaffoldBackground,
            Color.lerp(
              colors.scaffoldBackground,
              colors.statusInfo,
              isDark ? 0.06 : 0.04,
            )!,
          ],
          stops: const [0.0, 0.52, 1.0],
        ),
      ),
      child: child,
    );
  }
}

/// Glassmorphic surface primitive tailored to [AppColorsTheme] and safe on Web
/// via [webGlass].
///
/// Adapts translucency, specular border sheen, and ambient shadow automatically
/// across Light, Sky Blue, Dark/Midnight OLED, Imperial Gold, and Cyber Neon.
class AnalysisGlassSurface extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final BorderRadius? borderRadius;
  final Color? accentTint;
  final double sigma;
  final bool isNested;
  final bool glow;

  const AnalysisGlassSurface({
    super.key,
    required this.child,
    this.padding,
    this.borderRadius,
    this.accentTint,
    this.sigma = 14,
    this.isNested = false,
    this.glow = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    final radius = borderRadius ?? AppRadii.card;
    final tint = accentTint;

    final double startAlpha;
    final double endAlpha;
    if (isNested) {
      startAlpha = isDark ? 0.56 : 0.72;
      endAlpha = isDark ? 0.38 : 0.54;
    } else {
      startAlpha = isDark ? 0.78 : 0.88;
      endAlpha = isDark ? 0.62 : 0.74;
    }

    final baseStart = tint != null
        ? Color.lerp(colors.cardSurface, tint, isDark ? 0.14 : 0.08)!
        : colors.cardSurface;
    final baseEnd = tint != null
        ? Color.lerp(colors.surface, tint, isDark ? 0.08 : 0.04)!
        : colors.surface;

    final borderColor = tint != null
        ? tint.withValues(alpha: isDark ? 0.34 : 0.26)
        : (isDark
            ? colors.textPrimary.withValues(alpha: 0.12)
            : colors.border.withValues(alpha: 0.65));

    final shadows = <BoxShadow>[
      if (!isNested)
        BoxShadow(
          color: context.shadow(isDark ? 0.28 : 0.06),
          blurRadius: 18,
          spreadRadius: -4,
          offset: const Offset(0, 8),
        ),
      if (glow && tint != null)
        BoxShadow(
          color: tint.withValues(alpha: isDark ? 0.16 : 0.10),
          blurRadius: 20,
          spreadRadius: -2,
          offset: const Offset(0, 6),
        ),
    ];

    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: shadows,
      ),
      child: webGlass(
        sigma: isNested ? 0 : sigma,
        clip: radius,
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                baseStart.withValues(alpha: startAlpha),
                baseEnd.withValues(alpha: endAlpha),
              ],
            ),
            border: Border.all(
              color: borderColor,
              width: 1,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Tap- and hover-friendly explanation tooltip icon for non-obvious trading
/// metrics (Profit Factor, Expectancy, Payoff Ratio, Streaks).
class AnalysisInfoTip extends StatelessWidget {
  final String message;
  final Color? color;
  final double size;

  const AnalysisInfoTip({
    super.key,
    required this.message,
    this.color,
    this.size = 15,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Tooltip(
      message: message,
      triggerMode: TooltipTriggerMode.tap,
      preferBelow: true,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: colors.cardSurface,
        borderRadius: AppRadii.input,
        border: Border.all(color: colors.border),
        boxShadow: [
          BoxShadow(
            color: context.shadow(0.18),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      textStyle: context.text.caption(compact: false).copyWith(
            color: colors.textPrimary,
            height: 1.35,
          ),
      child: Semantics(
        button: true,
        label: message,
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Icon(
            Icons.info_outline_rounded,
            size: size,
            color: color ?? colors.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// Pill banner showing the active realized-only scope and how many open/unsold
/// positions were excluded from analytics.
class RealizedScopePill extends StatelessWidget {
  final int closedCount;
  final int excludedOpenCount;
  final String? styleLabel;
  final bool compact;

  const RealizedScopePill({
    super.key,
    required this.closedCount,
    required this.excludedOpenCount,
    this.styleLabel,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade;
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        AnalysisGlassSurface(
          borderRadius: AppRadii.chip,
          isNested: true,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm + 2,
            vertical: 6,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.verified_outlined,
                size: 15,
                color: accent,
              ),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Text(
                  '$closedCount closed trade${closedCount == 1 ? '' : 's'} analyzed (realized only)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.caption(compact: compact).copyWith(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              AnalysisInfoTip(
                message:
                    'Only exited trades with realized P&L are included so open positions never skew your win rate or edge.',
                size: 13,
                color: colors.textSecondary,
              ),
            ],
          ),
        ),
        if (excludedOpenCount > 0)
          AnalysisGlassSurface(
            borderRadius: AppRadii.chip,
            isNested: true,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm + 2,
              vertical: 6,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.filter_alt_outlined,
                  size: 15,
                  color: colors.textSecondary,
                ),
                const SizedBox(width: AppSpacing.xs),
                Flexible(
                  child: Text(
                    '$excludedOpenCount open / unsold excluded',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.caption(compact: compact).copyWith(
                          color: colors.textSecondary,
                        ),
                  ),
                ),
              ],
            ),
          ),
        if (styleLabel != null && styleLabel!.isNotEmpty)
          AnalysisGlassSurface(
            borderRadius: AppRadii.chip,
            accentTint: accent,
            isNested: true,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm + 2,
              vertical: 6,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 13,
                  color: accent,
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  styleLabel!,
                  style: context.text.caption(compact: compact).copyWith(
                        color: accent,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Token-driven glassmorphic KPI card used across Overview & Risk analysis tabs.
class AnalysisKpiCard extends StatelessWidget {
  final String label;
  final String value;
  final String? subtitle;
  final String? infoTooltip;
  final IconData icon;
  final Color? accentColor;
  final Color? valueColor;
  final bool compact;

  const AnalysisKpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.subtitle,
    this.infoTooltip,
    this.accentColor,
    this.valueColor,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tint = accentColor ??
        ModuleColorProvider.maybeOf(context) ??
        ModuleColors.trade;
    return AnalysisGlassSurface(
      accentTint: tint,
      padding: EdgeInsets.all(compact ? AppSpacing.md - 2 : AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.caption(compact: compact).copyWith(
                              color: colors.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    if (infoTooltip != null) ...[
                      const SizedBox(width: AppSpacing.xxs),
                      AnalysisInfoTip(
                        message: infoTooltip!,
                        size: 13,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Container(
                width: compact ? 28 : 32,
                height: compact ? 28 : 32,
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: 0.14),
                  borderRadius: AppRadii.button,
                  border: Border.all(color: tint.withValues(alpha: 0.25)),
                ),
                child: Icon(icon, size: compact ? 15 : 17, color: tint),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs + 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: (compact
                    ? Theme.of(context).textTheme.titleMedium
                    : Theme.of(context).textTheme.titleLarge)
                ?.copyWith(
              fontWeight: FontWeight.w800,
              color: valueColor ?? colors.textPrimary,
              letterSpacing: -0.3,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xxs + 1),
            Text(
              subtitle!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.text.caption(compact: compact).copyWith(
                    color: colors.textSecondary,
                    height: 1.3,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Empty state explaining that Trade Analysis strictly requires closed/sold
/// trades and never mixes unrealized open holdings into realized metrics.
class RealizedEmptyAnalysisState extends StatelessWidget {
  final int excludedOpenCount;
  final String? rangeLabel;
  final VoidCallback? onResetFilters;

  const RealizedEmptyAnalysisState({
    super.key,
    required this.excludedOpenCount,
    this.rangeLabel,
    this.onResetFilters,
  });

  @override
  Widget build(BuildContext context) {
    final accent = ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: AnalysisGlassSurface(
            accentTint: accent,
            glow: true,
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                    border: Border.all(color: accent.withValues(alpha: 0.28)),
                  ),
                  child: Icon(
                    Icons.analytics_outlined,
                    size: 28,
                    color: accent,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'No closed trades to analyze yet',
                  style: context.text.sectionTitle(compact: false),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  excludedOpenCount > 0
                      ? '$excludedOpenCount open / unsold position${excludedOpenCount == 1 ? ' was' : 's were'} excluded. Realized win rate, P&L, drawdown, and timing metrics unlock once trades are exited and closed${rangeLabel != null ? ' in $rangeLabel' : ''}.'
                      : 'Realized performance, risk, and timing analytics appear once you close trades with exit timestamps${rangeLabel != null ? ' in $rangeLabel' : ''}.',
                  style: context.text.bodyMuted(compact: false),
                  textAlign: TextAlign.center,
                ),
                if (onResetFilters != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  AppButton(
                    text: 'Reset date & style filters',
                    icon: Icons.refresh_rounded,
                    type: AppButtonType.secondary,
                    isOutlined: true,
                    height: 40,
                    textColor: ModuleColorProvider.maybeOf(context) ??
                        ModuleColors.trade,
                    onPressed: onResetFilters,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Data row model for horizontal breakdown bar tables (Asset Class, Strategy,
/// Duration, Position Size).
class BreakdownBucketRow {
  final String label;
  final int count;
  final double pnl;
  final double? winRate;
  final double? secondaryMetric;
  final String? secondaryLabel;
  final String? description;

  const BreakdownBucketRow({
    required this.label,
    required this.count,
    required this.pnl,
    this.winRate,
    this.secondaryMetric,
    this.secondaryLabel,
    this.description,
  });
}

/// Tokenized glassmorphic card displaying sorted performance breakdown bars.
class AnalysisBreakdownCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<BreakdownBucketRow> rows;
  final CurrencyConfig currency;
  final bool compact;
  final bool expandableDescriptions;
  final IconData? headerIcon;
  final String? infoTooltip;

  const AnalysisBreakdownCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.rows,
    required this.currency,
    this.compact = false,
    this.expandableDescriptions = false,
    this.headerIcon,
    this.infoTooltip,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade;
    final maxAbsPnl = rows.fold<double>(
      0.0,
      (prev, row) => row.pnl.abs() > prev ? row.pnl.abs() : prev,
    );

    return AnalysisGlassSurface(
      padding: EdgeInsets.all(compact ? AppSpacing.md : AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (headerIcon != null) ...[
                Container(
                  width: compact ? 34 : 38,
                  height: compact ? 34 : 38,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: AppRadii.input,
                    border: Border.all(color: accent.withValues(alpha: 0.24)),
                  ),
                  child: Icon(
                    headerIcon,
                    size: compact ? 18 : 20,
                    color: accent,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            style: context.text
                                .sectionTitle(compact: compact)
                                .copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (infoTooltip != null) ...[
                          const SizedBox(width: AppSpacing.xs),
                          AnalysisInfoTip(message: infoTooltip!),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: context.text.caption(compact: compact).copyWith(
                            color: colors.textSecondary,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (rows.isEmpty)
            AnalysisGlassSurface(
              isNested: true,
              borderRadius: AppRadii.input,
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  Icon(
                    Icons.inbox_outlined,
                    size: 18,
                    color: colors.textSecondary,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'No breakdown data available for this selection.',
                      style: context.text.bodyMuted(compact: compact),
                    ),
                  ),
                ],
              ),
            )
          else
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) const SizedBox(height: AppSpacing.sm),
              _BreakdownRowTile(
                row: rows[i],
                maxAbsPnl: maxAbsPnl,
                currency: currency,
                compact: compact,
                expandable: expandableDescriptions,
              ),
            ],
        ],
      ),
    );
  }
}

class _BreakdownRowTile extends StatefulWidget {
  final BreakdownBucketRow row;
  final double maxAbsPnl;
  final CurrencyConfig currency;
  final bool compact;
  final bool expandable;

  const _BreakdownRowTile({
    required this.row,
    required this.maxAbsPnl,
    required this.currency,
    required this.compact,
    this.expandable = false,
  });

  @override
  State<_BreakdownRowTile> createState() => _BreakdownRowTileState();
}

class _BreakdownRowTileState extends State<_BreakdownRowTile> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final row = widget.row;
    final positive = row.pnl >= 0;
    final pnlColor = positive ? context.statusSuccess : context.statusError;
    final fraction = widget.maxAbsPnl <= 0
        ? 0.0
        : (row.pnl.abs() / widget.maxAbsPnl).clamp(0.04, 1.0);

    final wrColor = row.winRate == null
        ? colors.textSecondary
        : (row.winRate! >= 50 ? context.statusSuccess : context.statusWarning);

    final tile = AnalysisGlassSurface(
      isNested: true,
      borderRadius: AppRadii.input,
      padding: EdgeInsets.symmetric(
        horizontal: widget.compact ? AppSpacing.sm + 2 : AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      row.label,
                      maxLines: widget.expandable ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          context.text.label(compact: widget.compact).copyWith(
                                color: colors.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xxs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _MiniMetaPill(
                          label: '${row.count} trade${row.count == 1 ? '' : 's'}',
                          color: colors.textSecondary,
                          compact: widget.compact,
                        ),
                        if (row.winRate != null)
                          _MiniMetaPill(
                            label: '${row.winRate!.toStringAsFixed(0)}% WR',
                            color: wrColor,
                            tinted: true,
                            compact: widget.compact,
                          ),
                        if (row.secondaryLabel != null)
                          _MiniMetaPill(
                            label: row.secondaryLabel!,
                            color: colors.statusInfo,
                            tinted: true,
                            compact: widget.compact,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                formatSignedMoney(row.pnl, currency: widget.currency),
                style: context.text.label(compact: widget.compact).copyWith(
                  color: pnlColor,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ClipRRect(
            borderRadius: AppRadii.chip,
            child: Container(
              height: 7,
              width: double.infinity,
              color: colors.surface.withValues(alpha: 0.7),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: fraction,
                alignment: Alignment.centerLeft,
                child: Container(
                  height: 7,
                  decoration: BoxDecoration(
                    borderRadius: AppRadii.chip,
                    gradient: LinearGradient(
                      colors: [
                        pnlColor.withValues(alpha: 0.78),
                        pnlColor,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    if (row.description == null) return tile;
    if (!widget.expandable) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          tile,
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Text(
              row.description!,
              style: context.text.caption(compact: widget.compact).copyWith(
                    color: colors.textSecondary,
                  ),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          button: true,
          expanded: _expanded,
          label: '${row.label}: ${row.description}',
          child: InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: AppRadii.input,
            child: Row(
              children: [
                Expanded(child: tile),
                const SizedBox(width: AppSpacing.xxs),
                Icon(
                  _expanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: colors.textSecondary,
                ),
              ],
            ),
          ),
        ),
        if (_expanded)
          Padding(
            padding: const EdgeInsets.only(left: AppSpacing.sm, top: 4),
            child: Text(
              row.description!,
              style: context.text.caption(compact: widget.compact).copyWith(
                    color: colors.textSecondary,
                  ),
            ),
          ),
      ],
    );
  }
}

class _MiniMetaPill extends StatelessWidget {
  final String label;
  final Color color;
  final bool tinted;
  final bool compact;

  const _MiniMetaPill({
    required this.label,
    required this.color,
    this.tinted = false,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: tinted
            ? color.withValues(alpha: 0.12)
            : colors.surface.withValues(alpha: 0.75),
        borderRadius: AppRadii.chip,
        border: Border.all(
          color: tinted
              ? color.withValues(alpha: 0.25)
              : colors.border.withValues(alpha: 0.45),
        ),
      ),
      child: Text(
        label,
        style: context.text.caption(compact: compact).copyWith(
              color: tinted ? color : colors.textSecondary,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
      ),
    );
  }
}

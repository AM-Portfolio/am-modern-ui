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
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: 6,
          ),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: AppRadii.chip,
            border: Border.all(color: colors.border),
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
            ],
          ),
        ),
        if (excludedOpenCount > 0)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: AppRadii.chip,
              border: Border.all(color: colors.border),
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
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.1),
              borderRadius: AppRadii.chip,
              border: Border.all(
                color: accent.withValues(alpha: 0.3),
              ),
            ),
            child: Text(
              styleLabel!,
              style: context.text.caption(compact: compact).copyWith(
                    color: accent,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
      ],
    );
  }
}

/// Token-driven KPI card used across Overview & Risk analysis tabs.
class AnalysisKpiCard extends StatelessWidget {
  final String label;
  final String value;
  final String? subtitle;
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
    return AppCard(
      padding: EdgeInsets.all(compact ? AppSpacing.sm : AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.caption(compact: compact).copyWith(
                        color: colors.textSecondary,
                      ),
                ),
              ),
              Icon(icon, size: 16, color: tint),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: (compact
                    ? Theme.of(context).textTheme.titleMedium
                    : Theme.of(context).textTheme.titleLarge)
                ?.copyWith(
              fontWeight: FontWeight.w700,
              color: valueColor ?? colors.textPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.caption(compact: compact).copyWith(
                    color: colors.textSecondary,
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
          child: AppCard(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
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
                  OutlinedButton.icon(
                    onPressed: onResetFilters,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Reset date & style filters'),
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

/// Tokenized card displaying sorted performance breakdown bars across categories.
class AnalysisBreakdownCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<BreakdownBucketRow> rows;
  final CurrencyConfig currency;
  final bool compact;
  final bool expandableDescriptions;

  const AnalysisBreakdownCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.rows,
    required this.currency,
    this.compact = false,
    this.expandableDescriptions = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final maxAbsPnl = rows.fold<double>(
      0.0,
      (prev, row) => row.pnl.abs() > prev ? row.pnl.abs() : prev,
    );

    return AppCard(
      padding: EdgeInsets.all(compact ? AppSpacing.md : AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: context.text.sectionTitle(compact: compact),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: context.text.caption(compact: compact).copyWith(
                  color: colors.textSecondary,
                ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Text(
                'No breakdown data available for this selection.',
                style: context.text.bodyMuted(compact: compact),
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

    final tile = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                row.label,
                maxLines: widget.expandable ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.label(compact: widget.compact).copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              '${row.count} trade${row.count == 1 ? '' : 's'}',
              style: context.text.caption(compact: widget.compact).copyWith(
                    color: colors.textSecondary,
                  ),
            ),
            if (row.winRate != null) ...[
              const SizedBox(width: AppSpacing.sm),
              Text(
                '${row.winRate!.toStringAsFixed(0)}% WR',
                style: context.text.caption(compact: widget.compact).copyWith(
                  color: colors.textSecondary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
            if (row.secondaryLabel != null) ...[
              const SizedBox(width: AppSpacing.sm),
              Text(
                row.secondaryLabel!,
                style: context.text.caption(compact: widget.compact).copyWith(
                      color: colors.textSecondary,
                    ),
              ),
            ],
            const SizedBox(width: AppSpacing.sm),
            Text(
              formatSignedMoney(row.pnl, currency: widget.currency),
              style: context.text.label(compact: widget.compact).copyWith(
                color: pnlColor,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: AppRadii.chip,
          child: LinearProgressIndicator(
            value: fraction,
            minHeight: 6,
            backgroundColor: colors.surface,
            valueColor: AlwaysStoppedAnimation<Color>(pnlColor),
          ),
        ),
      ],
    );
    if (row.description == null) return tile;
    if (!widget.expandable) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          tile,
          const SizedBox(height: 2),
          Text(
            row.description!,
            style: context.text.caption(compact: widget.compact).copyWith(
                  color: colors.textSecondary,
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
            borderRadius: BorderRadius.circular(AppRadii.sm),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Expanded(child: tile),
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
        ),
        if (_expanded)
          Padding(
            padding: const EdgeInsets.only(left: AppSpacing.md, top: 2),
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

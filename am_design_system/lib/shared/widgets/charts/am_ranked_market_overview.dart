import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// A compact, reusable divergent-bar ranking for live market movements.
class AmRankedMarketOverview extends StatelessWidget {
  const AmRankedMarketOverview({
    required this.items,
    required this.onItemSelected,
    this.selectedId,
    this.revealGeneration = 0,
    this.scrollController,
    this.listPadding = EdgeInsets.zero,
    super.key,
  });

  final List<AmRankedMarketItem> items;
  final ValueChanged<AmRankedMarketItem> onItemSelected;
  final String? selectedId;
  final int revealGeneration;
  final ScrollController? scrollController;
  final EdgeInsetsGeometry listPadding;

  @override
  Widget build(BuildContext context) {
    final ranked = List<AmRankedMarketItem>.from(items)
      ..sort((a, b) {
        if (a.hasMovement != b.hasMovement) return a.hasMovement ? -1 : 1;
        return b.percentageChange.compareTo(a.percentageChange);
      });
    final maxMagnitude = ranked.fold<double>(
      0,
      (current, item) => item.hasMovement
          ? math.max(current, item.percentageChange.abs())
          : current,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (ranked.isEmpty) return const SizedBox.shrink();
        final resolvedPadding =
            listPadding.resolve(Directionality.of(context));
        final textScale = MediaQuery.textScalerOf(context).scale(1);
        final isCompact = constraints.maxWidth < 480;
        final minimumRowHeight = textScale > 1.25
            ? 50.0
            : isCompact
                ? 48.0
                : constraints.maxWidth >= 500
                    ? 22.0
                    : 44.0;
        final availableHeight = math.max(
          0.0,
          constraints.maxHeight - resolvedPadding.vertical,
        );
        final fittedHeight = availableHeight / ranked.length;
        final needsScroll = fittedHeight < minimumRowHeight;
        final rowHeight = needsScroll ? minimumRowHeight : fittedHeight;

        Widget rowAt(int index) {
          final item = ranked[index];
          final rawMagnitude = !item.hasMovement || maxMagnitude == 0
              ? 0.0
              : (item.percentageChange.abs() / maxMagnitude).clamp(0.0, 1.0);
          final normalized = rawMagnitude == 0
              ? 0.0
              : (rawMagnitude * 0.86).clamp(0.04, 0.86);
          // Identity lives on the outer row so a reorder moves each row's State
          // (and its tween) instead of recreating it. A new revealGeneration
          // changes the key and replays the reveal on purpose.
          return SizedBox(
            key: ValueKey('${item.id}:$revealGeneration'),
            height: rowHeight,
            child: _RankedMarketRow(
              item: item,
              normalizedMagnitude: normalized,
              selected: item.id == selectedId,
              isCompact: isCompact,
              onTap: () => onItemSelected(item),
            ),
          );
        }

        if (needsScroll) {
          final indexById = <Key, int>{
            for (var i = 0; i < ranked.length; i++)
              ValueKey('${ranked[i].id}:$revealGeneration'): i,
          };
          return ListView.builder(
            controller: scrollController,
            padding: resolvedPadding,
            itemExtent: rowHeight,
            itemCount: ranked.length,
            findChildIndexCallback: (key) => indexById[key],
            itemBuilder: (context, index) => rowAt(index),
          );
        }
        // A DraggableScrollableSheet resizes only through a scrollable that
        // owns its controller, so keep one attached even when every row fits.
        if (scrollController != null) {
          return ListView(
            controller: scrollController,
            padding: resolvedPadding,
            physics: const AlwaysScrollableScrollPhysics(),
            itemExtent: rowHeight,
            children: [for (var i = 0; i < ranked.length; i++) rowAt(i)],
          );
        }
        return Padding(
          padding: resolvedPadding,
          child: Column(
            children: [for (var i = 0; i < ranked.length; i++) rowAt(i)],
          ),
        );
      },
    );
  }
}

class _RankedMarketRow extends StatelessWidget {
  const _RankedMarketRow({
    required this.item,
    required this.normalizedMagnitude,
    required this.selected,
    required this.isCompact,
    required this.onTap,
  });

  final AmRankedMarketItem item;
  final double normalizedMagnitude;
  final bool selected;
  final bool isCompact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final positive = item.percentageChange >= 0;
    final movementColor = positive
        ? context.colors.marketPositiveIndicator
        : context.colors.marketNegativeIndicator;
    final percentageLabel = item.hasMovement
        ? '${positive ? '+' : ''}${item.percentageChange.toStringAsFixed(2)}%'
        : '—';
    final hasPrice = item.lastPrice.isFinite && item.lastPrice > 0;
    final numberFormat = NumberFormat('#,##,##0.00', 'en_IN');
    final priceLabel = hasPrice ? numberFormat.format(item.lastPrice) : '—';
    final changeLabel = item.hasMovement
        ? '${item.valueChange >= 0 ? '+' : ''}${numberFormat.format(item.valueChange)}'
        : '—';
    final valueWidth = isCompact
        ? 82.0
        : (MediaQuery.sizeOf(context).width >= 768 ? 148.0 : 126.0);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final priceStyle = TextStyle(
      color: context.colors.textPrimary,
      fontSize: 11,
      fontWeight: FontWeight.w700,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final changeStyle = TextStyle(
      color: item.hasMovement ? movementColor : context.colors.textTertiary,
      fontSize: 10,
      fontWeight: FontWeight.w700,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return Semantics(
      button: true,
      selected: selected,
      label: item.hasMovement
          ? '${item.label}, current value $priceLabel, $percentageLabel, value change $changeLabel'
          : '${item.label}, current value $priceLabel, movement unavailable',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          hoverColor: context.colors.marketBorderMuted.withValues(alpha: 0.35),
          focusColor: context.colors.marketBorderMuted.withValues(alpha: 0.45),
          splashColor: movementColor.withValues(alpha: 0.12),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            color: selected
                ? movementColor.withValues(alpha: 0.08)
                : context.colors.surface.withValues(alpha: 0),
            padding: EdgeInsets.symmetric(
              horizontal: isCompact ? AppSpacing.xs : AppSpacing.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  flex: isCompact ? 38 : 42,
                  child: Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.xs),
                    child: Text(
                      item.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: context.colors.textPrimary,
                        fontSize: isCompact ? 11.5 : 12,
                        height: isCompact ? 1.15 : null,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                Container(
                  width: 1,
                  height: double.infinity,
                  margin: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  color: context.colors.marketBorderMuted,
                ),
                SizedBox(width: isCompact ? AppSpacing.xs : AppSpacing.sm),
                Expanded(
                  flex: isCompact ? 62 : 58,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0, end: normalizedMagnitude),
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 320),
                    curve: Curves.easeOutCubic,
                    builder: (context, magnitude, _) => _DivergingBar(
                      positive: positive,
                      magnitude: magnitude,
                      color: movementColor,
                      label: percentageLabel,
                      compact: isCompact,
                    ),
                  ),
                ),
                SizedBox(
                  width: valueWidth,
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: isCompact ? AppSpacing.xs : AppSpacing.sm,
                    ),
                    child: isCompact
                        ? Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                priceLabel,
                                maxLines: 1,
                                overflow: TextOverflow.clip,
                                textAlign: TextAlign.right,
                                style: priceStyle,
                              ),
                              Text(
                                '($changeLabel)',
                                maxLines: 1,
                                overflow: TextOverflow.clip,
                                textAlign: TextAlign.right,
                                style: changeStyle,
                              ),
                            ],
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Flexible(
                                child: Text(
                                  priceLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.clip,
                                  textAlign: TextAlign.right,
                                  style: priceStyle,
                                ),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                '($changeLabel)',
                                maxLines: 1,
                                style: changeStyle,
                              ),
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DivergingBar extends StatelessWidget {
  const _DivergingBar({
    required this.positive,
    required this.magnitude,
    required this.color,
    required this.label,
    required this.compact,
  });

  final bool positive;
  final double magnitude;
  final Color color;
  final String label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final labelWidth = compact ? 46.0 : 58.0;
    final gap = compact ? 3.0 : 4.0;
    final labelWidget = SizedBox(
      width: labelWidth,
      child: Text(
        label,
        maxLines: 1,
        textAlign: positive ? TextAlign.left : TextAlign.right,
        style: TextStyle(
          color: color,
          fontSize: compact ? 10.5 : 12,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
    final bar = Expanded(
      child: Align(
        alignment: positive ? Alignment.centerLeft : Alignment.centerRight,
        child: FractionallySizedBox(
          widthFactor: magnitude,
          child: Container(
            height: 14,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(AppSpacing.xs),
            ),
          ),
        ),
      ),
    );

    return Row(
      children: [
        Expanded(
          child: positive
              ? const SizedBox.shrink()
              : Row(children: [labelWidget, SizedBox(width: gap), bar]),
        ),
        Container(
          width: 1,
          height: 20,
          color: context.colors.marketBorderDefault,
        ),
        Expanded(
          child: positive
              ? Row(children: [bar, SizedBox(width: gap), labelWidget])
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

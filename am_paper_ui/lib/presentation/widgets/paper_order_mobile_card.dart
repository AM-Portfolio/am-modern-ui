import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Compact mobile card for a today's paper order (glyph + status badge + chevron).
class PaperOrderMobileCard extends StatelessWidget {
  const PaperOrderMobileCard({
    super.key,
    required this.side,
    required this.symbol,
    required this.orderType,
    required this.qtyLabel,
    required this.price,
    required this.statusBadge,
    required this.statusColor,
    required this.metaStatus,
    required this.timeLabel,
    required this.orderId,
    this.onTap,
    this.enableSwipe = false,
    this.onCancel,
    this.onEdit,
    this.actionsExpanded = false,
    this.onToggleActions,
    this.failureReason,
    this.failureExpanded = false,
  });

  final String side;
  final String symbol;
  final String orderType;
  final String qtyLabel;
  final double price;

  /// Human label: Pending / Executed / Failed.
  final String statusBadge;
  final Color statusColor;

  /// Raw display status for the meta line (OPEN / FILLED / …).
  final String metaStatus;
  final String timeLabel;
  final String orderId;
  final VoidCallback? onTap;
  final bool enableSwipe;
  final VoidCallback? onCancel;
  final VoidCallback? onEdit;
  final bool actionsExpanded;
  final VoidCallback? onToggleActions;
  final String? failureReason;
  final bool failureExpanded;

  Color _sideColor(BuildContext context) {
    final colors = context.colors;
    return side == 'SELL'
        ? colors.marketNegativeIndicator
        : ModuleColors.market;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fmt = NumberFormat('#,##0.00');
    final priceLabel = price > 0 ? '₹${fmt.format(price)}' : '—';
    final textTheme = Theme.of(context).textTheme;
    final sideColor = _sideColor(context);
    final accent = ModuleColors.market;

    final card = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onToggleActions ?? onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
          decoration: BoxDecoration(
            color: colors.cardSurface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: accent.withValues(alpha: 0.28),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Glyph(side: side, color: sideColor),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      symbol,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  _SidePill(side: side, color: sideColor),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '$orderType • Qty $qtyLabel • $metaStatus',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.bodySmall?.copyWith(
                                  color: colors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              priceLabel,
                              style: textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              timeLabel,
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _StatusBadge(
                          label: statusBadge,
                          color: statusColor,
                        ),
                        const Spacer(),
                        Icon(
                          failureReason != null
                              ? (failureExpanded
                                  ? Icons.keyboard_arrow_up
                                  : Icons.keyboard_arrow_down)
                              : Icons.chevron_right,
                          size: 20,
                          color: colors.textSecondary,
                        ),
                      ],
                    ),
                    if (failureExpanded &&
                        failureReason != null &&
                        failureReason!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Divider(height: 1, color: colors.divider),
                      const SizedBox(height: 8),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.info_outline,
                            size: 14,
                            color: colors.statusError,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              failureReason!,
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    // Tap expansion and swipe now share the same two-sided action surface.
    // This keeps the web and mobile order actions visually consistent.
    Widget content = card;
    if (actionsExpanded && (onCancel != null || onEdit != null)) {
      content = LayoutBuilder(
        builder: (context, constraints) {
          final hasBoth = onCancel != null && onEdit != null;
          final actionWidth = (constraints.maxWidth * 0.19).clamp(60.0, 80.0);
          return IntrinsicHeight(
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (onCancel != null)
                      SizedBox(
                        width: actionWidth,
                        child: _ActionSurface(
                          color: colors.statusError,
                          icon: Icons.close,
                          label: 'Cancel',
                          onTap: () => _confirmCancel(context),
                        ),
                      )
                    else
                      const SizedBox.shrink(),
                    if (onEdit != null)
                      SizedBox(
                        width: actionWidth,
                        child: _ActionSurface(
                          color: colors.marketPositiveIndicator,
                          icon: Icons.edit,
                          label: 'Edit',
                          onTap: onEdit!,
                        ),
                      )
                    else
                      const SizedBox.shrink(),
                  ],
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  margin: EdgeInsets.only(
                    left: onCancel != null ? actionWidth : 0,
                    right: onEdit != null ? actionWidth : (hasBoth ? 0 : 0),
                  ),
                  child: card,
                ),
              ],
            ),
          );
        },
      );
    }
    if (!enableSwipe) return content;
    return Dismissible(
      key: ValueKey(orderId),
      direction: DismissDirection.horizontal,
      background: _SwipeAction(
          color: colors.statusError,
          icon: Icons.close,
          label: 'Cancel',
          alignLeft: true),
      secondaryBackground: _SwipeAction(
          color: colors.marketPositiveIndicator,
          icon: Icons.edit,
          label: 'Edit',
          alignLeft: false),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                    title: const Text('Cancel order?'),
                    content: Text('$symbol · $orderType'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Keep')),
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Cancel order'))
                    ],
                  ));
          if (ok == true) onCancel?.call();
          return false;
        }
        onEdit?.call();
        return false;
      },
      child: content,
    );
  }

  Future<void> _confirmCancel(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel order?'),
        content: Text('$symbol · $orderType'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancel order'),
          ),
        ],
      ),
    );
    if (ok == true) onCancel?.call();
  }
}

class _ActionSurface extends StatelessWidget {
  const _ActionSurface({
    required this.color,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final Color color;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      child: InkWell(
        onTap: onTap,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: context.colors.actionPrimaryFg),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: context.colors.actionPrimaryFg,
                    fontWeight: FontWeight.w700,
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

class _SwipeAction extends StatelessWidget {
  const _SwipeAction(
      {required this.color,
      required this.icon,
      required this.label,
      required this.alignLeft});
  final Color color;
  final IconData icon;
  final String label;
  final bool alignLeft;
  @override
  Widget build(BuildContext context) => Container(
        color: color,
        alignment: alignLeft ? Alignment.centerLeft : Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: context.colors.actionPrimaryFg),
          const SizedBox(width: 8),
          Text(label,
              style: TextStyle(
                  color: context.colors.actionPrimaryFg,
                  fontWeight: FontWeight.w700))
        ]),
      );
}

class _Glyph extends StatelessWidget {
  const _Glyph({required this.side, required this.color});

  final String side;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: colors.cardSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.divider),
      ),
      child: Icon(
        side == 'SELL' ? Icons.trending_down : Icons.trending_up,
        size: 22,
        color: color,
      ),
    );
  }
}

class _SidePill extends StatelessWidget {
  const _SidePill({required this.side, required this.color});

  final String side;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Text(
        side,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 10,
            ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}

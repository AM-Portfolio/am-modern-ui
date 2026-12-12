import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';

/// Base template widget for filter panels
/// This serves as a base class for both regular filters and favorite filters
class TradeFilterTemplate extends StatelessWidget {
  const TradeFilterTemplate({
    required this.child,
    super.key,
    this.title = 'Filters',
    this.icon = Icons.tune_rounded,
    this.onExpanded,
  });

  final Widget child;
  final String title;
  final IconData icon;
  final VoidCallback? onExpanded;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      decoration: BoxDecoration(
        color: colors.cardSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border.withValues(alpha: 0.6)),
        boxShadow: [
          BoxShadow(
            color: context.shadow(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }
}

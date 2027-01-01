import 'package:flutter/material.dart';

import '../../../core/theme/color_extensions.dart';

/// Compact square trade action button (e.g. `B` / `S`) used across watchlists,
/// positions, and F&O tables.
///
/// Uses theme tokens only (no raw colors).
class AmTradeActionButton extends StatelessWidget {
  const AmTradeActionButton({
    super.key,
    required this.label,
    required this.color,
    required this.onTap,
    this.foregroundColor,
    this.size = 28,
    this.borderRadius = 4,
    this.tooltip,
  });

  final String label;
  final Color color;
  final Color? foregroundColor;
  final double size;
  final double borderRadius;
  final String? tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = foregroundColor ?? context.colors.actionPrimaryFg;
    final radius = BorderRadius.circular(borderRadius);

    final button = Material(
      color: color,
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: SizedBox(
          width: size,
          height: size,
          child: Center(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
        ),
      ),
    );

    if (tooltip != null && tooltip!.isNotEmpty) {
      return Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}

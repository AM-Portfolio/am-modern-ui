import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';

class GlossyCard extends StatelessWidget {
  final Widget child;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color? color;
  final BorderRadius? borderRadius;
  final Border? border;
  final VoidCallback? onTap;

  const GlossyCard({
    super.key,
    required this.child,
    this.width,
    this.height,
    this.padding,
    this.margin,
    this.color,
    this.borderRadius,
    this.border,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cardColor = color ?? theme.cardColor;
    final isDark = theme.brightness == Brightness.dark;

    return Container(
        width: width,
        height: height,
        margin: margin,
        child: InkWell(
          onTap: onTap,
          borderRadius: borderRadius ?? BorderRadius.circular(20),
          child: webGlass(
            sigma: 10,
            clip: borderRadius ?? BorderRadius.circular(20),
            child: Container(
                padding: padding ?? const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  borderRadius: borderRadius ?? BorderRadius.circular(20),
                  border: border ?? Border.all(
                    color: context.colors.border.withValues(alpha: context.isDark ? 0.4 : 0.7),
                    width: 1,
                  ),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      cardColor.withOpacity(isDark ? 0.7 : 0.9),
                      cardColor.withOpacity(isDark ? 0.4 : 0.7),
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: context.shadow(0.1),
                      blurRadius: 20,
                      spreadRadius: -5,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: child,
              ),
            ),
          ),
    );
  }
}

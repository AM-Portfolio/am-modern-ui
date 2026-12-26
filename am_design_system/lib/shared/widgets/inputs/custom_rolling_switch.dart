import 'package:flutter/material.dart';

import 'package:am_design_system/core/theme/app_colors_theme.dart';

/// A smooth-animated, theme-aware rolling toggle switch inspired by
/// `LiteRollingSwitch`, built with pure Flutter implicit animations.
///
/// Zero raw colors: defaults automatically listen to the global theme
/// (`AppColorsTheme` / `Theme.of(context).colorScheme`). Modules may override
/// [colorOn], [colorOff], [textOnColor], or [textOffColor] (for example,
/// passing `ModuleColors.market` as [colorOn]).
class CustomRollingSwitch extends StatelessWidget {
  const CustomRollingSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.textOn = 'On',
    this.textOff = 'Off',
    this.iconOn = Icons.done,
    this.iconOff = Icons.remove_circle_outline,
    this.width = 130.0,
    this.height = 50.0,
    this.textSize = 14.0,
    this.colorOn,
    this.colorOff,
    this.textOnColor,
    this.textOffColor,
    this.animationDuration = const Duration(milliseconds: 300),
    this.curve = Curves.easeInOut,
  });

  final bool value;
  final String textOn;
  final String textOff;
  final IconData iconOn;
  final IconData iconOff;
  final double width;
  final double height;
  final double textSize;
  final Color? colorOn;
  final Color? colorOff;
  final Color? textOnColor;
  final Color? textOffColor;
  final Duration animationDuration;
  final Curve curve;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppColorsTheme>() ?? AppColorsTheme.dark;
    final colorScheme = theme.colorScheme;

    final resolvedColorOn = colorOn ?? colors.actionPrimaryBg;
    final resolvedColorOff = colorOff ?? colorScheme.surfaceContainerHighest;
    final resolvedTrackColor = value ? resolvedColorOn : resolvedColorOff;

    final resolvedTextOnColor = textOnColor ?? colors.actionPrimaryFg;
    final resolvedTextOffColor = textOffColor ?? colors.textSecondary;
    final resolvedThumbColor = colors.surface;
    final resolvedThumbIconColor = value ? resolvedColorOn : resolvedTextOffColor;

    final padding = (height * 0.1).clamp(2.0, 5.0);
    final thumbSize = height - (padding * 2);
    final labelHorizontalInset = padding + thumbSize + (padding * 1.2);
    final borderRadius = BorderRadius.circular(height / 2);

    return Semantics(
      button: true,
      toggled: value,
      label: value ? textOn : textOff,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onChanged(!value),
          child: AnimatedContainer(
            duration: animationDuration,
            curve: curve,
            width: width,
            height: height,
            padding: EdgeInsets.all(padding),
            decoration: BoxDecoration(
              color: resolvedTrackColor,
              borderRadius: borderRadius,
              border: Border.all(
                color: value
                    ? resolvedColorOn.withValues(alpha: 0.6)
                    : colors.border,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Off label (shown on the right when value == false)
                Positioned(
                  right: padding,
                  left: labelHorizontalInset - padding,
                  child: AnimatedOpacity(
                    duration: animationDuration,
                    curve: curve,
                    opacity: value ? 0.0 : 1.0,
                    child: Text(
                      textOff,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontSize: textSize,
                        fontWeight: FontWeight.w700,
                        color: resolvedTextOffColor,
                      ),
                    ),
                  ),
                ),
                // On label (shown on the left when value == true)
                Positioned(
                  left: padding,
                  right: labelHorizontalInset - padding,
                  child: AnimatedOpacity(
                    duration: animationDuration,
                    curve: curve,
                    opacity: value ? 1.0 : 0.0,
                    child: Text(
                      textOn,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontSize: textSize,
                        fontWeight: FontWeight.w700,
                        color: resolvedTextOnColor,
                      ),
                    ),
                  ),
                ),
                // Rolling thumb with icon rotation
                AnimatedAlign(
                  duration: animationDuration,
                  curve: curve,
                  alignment:
                      value ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    width: thumbSize,
                    height: thumbSize,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: resolvedThumbColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: colors.textPrimary.withValues(alpha: 0.14),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: AnimatedRotation(
                      duration: animationDuration,
                      curve: curve,
                      turns: value ? 1.0 : 0.0,
                      child: Icon(
                        value ? iconOn : iconOff,
                        size: thumbSize * 0.58,
                        color: resolvedThumbIconColor,
                      ),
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

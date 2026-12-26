import 'dart:async';

import 'package:flutter/material.dart';
import 'package:slide_to_act/slide_to_act.dart';

import 'package:am_design_system/core/module/module_color_provider.dart';
import 'package:am_design_system/core/theme/app_colors_theme.dart';

/// A smooth-animated, theme-aware slide-to-confirm action button powered by
/// `slide_to_act`.
///
/// Zero raw colors: defaults automatically listen to [ModuleColorProvider]
/// (if present) and the global theme (`AppColorsTheme` / `Theme.of(context)`).
/// Modules may override [outerColor], [innerColor], [textColor], [iconColor],
/// [sliderButtonIcon], or [submittedIcon] for side-specific styling (e.g.
/// Buy vs Sell).
class CustomSlideToAct extends StatefulWidget {
  const CustomSlideToAct({
    super.key,
    required this.text,
    this.onSubmit,
    this.height = 52.0,
    this.borderRadius = 12.0,
    this.elevation = 0.0,
    this.outerColor,
    this.innerColor,
    this.textColor,
    this.iconColor,
    this.textStyle,
    this.sliderButtonIcon,
    this.sliderButtonIconSize = 22.0,
    this.sliderButtonIconPadding = 12.0,
    this.submittedIcon,
    this.enabled = true,
    this.resetAfterSubmit = false,
    this.reversed = false,
    this.sliderRotate = true,
    this.animationDuration = const Duration(milliseconds: 300),
  });

  final String text;
  final FutureOr<void> Function()? onSubmit;
  final double height;
  final double borderRadius;
  final double elevation;
  final Color? outerColor;
  final Color? innerColor;
  final Color? textColor;
  final Color? iconColor;
  final TextStyle? textStyle;
  final Widget? sliderButtonIcon;
  final double sliderButtonIconSize;
  final double sliderButtonIconPadding;
  final Widget? submittedIcon;
  final bool enabled;
  final bool resetAfterSubmit;
  final bool reversed;
  final bool sliderRotate;
  final Duration animationDuration;

  @override
  State<CustomSlideToAct> createState() => _CustomSlideToActState();
}

class _CustomSlideToActState extends State<CustomSlideToAct> {
  final GlobalKey<SlideActionState> _slideKey = GlobalKey();

  Future<void> _handleSubmit() async {
    final callback = widget.onSubmit;
    if (callback != null) {
      await callback();
    }
    if (widget.resetAfterSubmit && mounted) {
      await _slideKey.currentState?.reset();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColorsTheme>() ?? AppColorsTheme.dark;
    final moduleAccent =
        ModuleColorProvider.maybeOf(context) ?? colors.actionPrimaryBg;

    final baseOuterColor = widget.outerColor ?? moduleAccent;
    final baseInnerColor = widget.innerColor ?? colors.actionPrimaryFg;
    final baseTextColor = widget.textColor ?? colors.actionPrimaryFg;
    final baseIconColor = widget.iconColor ?? baseOuterColor;

    final resolvedOuterColor =
        widget.enabled ? baseOuterColor : baseOuterColor.withValues(alpha: 0.45);
    final resolvedInnerColor =
        widget.enabled ? baseInnerColor : baseInnerColor.withValues(alpha: 0.75);
    final resolvedTextColor =
        widget.enabled ? baseTextColor : baseTextColor.withValues(alpha: 0.75);
    final resolvedIconColor =
        widget.enabled ? baseIconColor : baseIconColor.withValues(alpha: 0.65);

    final resolvedTextStyle = widget.textStyle ??
        theme.textTheme.titleSmall?.copyWith(
          color: resolvedTextColor,
          fontWeight: FontWeight.w700,
          fontSize: 15,
        );

    final isInteractive = widget.enabled && widget.onSubmit != null;

    return Semantics(
      button: true,
      enabled: isInteractive,
      label: widget.text,
      child: IgnorePointer(
        ignoring: !isInteractive,
        child: SlideAction(
          key: _slideKey,
          text: widget.text,
          textStyle: resolvedTextStyle,
          height: widget.height,
          borderRadius: widget.borderRadius,
          elevation: widget.elevation,
          outerColor: resolvedOuterColor,
          innerColor: resolvedInnerColor,
          sliderButtonIconSize: widget.sliderButtonIconSize,
          sliderButtonIconPadding: widget.sliderButtonIconPadding,
          sliderButtonIcon: widget.sliderButtonIcon ??
              Icon(
                Icons.arrow_forward_rounded,
                color: resolvedIconColor,
                size: widget.sliderButtonIconSize,
              ),
          submittedIcon: widget.submittedIcon ??
              Icon(
                Icons.check_rounded,
                color: resolvedTextColor,
                size: widget.sliderButtonIconSize,
              ),
          reversed: widget.reversed,
          sliderRotate: widget.sliderRotate,
          animationDuration: widget.animationDuration,
          onSubmit: isInteractive ? _handleSubmit : null,
        ),
      ),
    );
  }
}

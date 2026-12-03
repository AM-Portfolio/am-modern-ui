import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:am_design_system/am_design_system.dart';

/// Accent for the support screens. Follows the active module color set by the
/// app shell ([ModuleColorProvider]) and falls back to the theme action color.
Color supportAccent(BuildContext context) =>
    ModuleColorProvider.maybeOf(context) ?? context.colors.actionPrimaryBg;

/// [AppButton] that follows the module accent. [AppButton] itself reads the
/// design-system primary, so the accent is passed in per type: filled for
/// primary, outline and label for secondary, label for text.
class SupportButton extends StatelessWidget {
  const SupportButton({
    required this.text,
    super.key,
    this.onPressed,
    this.type = AppButtonType.primary,
    this.icon,
    this.isLoading = false,
    this.width,
    this.height,
    this.backgroundColor,
  });

  final String text;
  final VoidCallback? onPressed;
  final AppButtonType type;
  final IconData? icon;
  final bool isLoading;
  final double? width;
  final double? height;

  /// Overrides the accent fill (e.g. a destructive action).
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final fill = backgroundColor ?? supportAccent(context);
    final onFill = ThemeData.estimateBrightnessForColor(fill) == Brightness.dark
        ? Colors.white
        : Colors.black87;
    final isPrimary = type == AppButtonType.primary;
    return AppButton(
      text: text,
      onPressed: onPressed,
      type: type,
      icon: icon,
      isLoading: isLoading,
      width: width,
      height: height,
      backgroundColor: isPrimary ? fill : null,
      textColor: isPrimary ? onFill : fill,
    );
  }
}

bool _isDark(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

/// Frosted-glass surface: backdrop blur, translucent gradient fill and a
/// light edge. Pass [accent] to tint the fill and edge (selected / status).
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    required this.child,
    super.key,
    this.radius = 16,
    this.padding = EdgeInsets.zero,
    this.accent,
    this.accentStrength = 0.14,
    this.borderWidth = 1,
    this.onTap,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;

  /// Optional tint for fill and border.
  final Color? accent;

  /// Alpha of the accent tint on the fill (0..1).
  final double accentStrength;
  final double borderWidth;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = _isDark(context);
    final shape = BorderRadius.circular(radius);
    final tint = accent;
    final fillTop = tint == null
        ? Colors.white.withValues(alpha: dark ? 0.12 : 0.62)
        : Color.alphaBlend(
            tint.withValues(alpha: accentStrength),
            Colors.white.withValues(alpha: dark ? 0.08 : 0.55),
          );
    final fillBottom = tint == null
        ? Colors.white.withValues(alpha: dark ? 0.04 : 0.28)
        : Color.alphaBlend(
            tint.withValues(alpha: accentStrength * 0.5),
            Colors.white.withValues(alpha: dark ? 0.03 : 0.25),
          );
    final edge = tint == null
        ? Colors.white.withValues(alpha: dark ? 0.18 : 0.70)
        : tint.withValues(alpha: dark ? 0.55 : 0.60);

    final surface = Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: shape,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [fillTop, fillBottom],
        ),
        border: Border.all(color: edge, width: borderWidth),
      ),
      child: child,
    );

    return ClipRRect(
      borderRadius: shape,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: onTap == null
            ? surface
            : Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: shape,
                  onTap: onTap,
                  child: surface,
                ),
              ),
      ),
    );
  }
}

/// Soft module-colored glows behind the glass so the blur has something to
/// show. Place at the back of a [Stack].
class SupportAurora extends StatelessWidget {
  const SupportAurora({super.key});

  @override
  Widget build(BuildContext context) {
    final accent = supportAccent(context);
    final success = context.colors.statusSuccess;
    Widget glow(Color color, double size) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color.withValues(alpha: 0.42), color.withValues(alpha: 0)],
        ),
      ),
    );
    return IgnorePointer(
      child: Stack(
        children: [
          Positioned(top: -120, left: -100, child: glow(accent, 380)),
          Positioned(top: 240, right: -140, child: glow(success, 330)),
          Positioned(bottom: -140, left: 40, child: glow(accent, 360)),
        ],
      ),
    );
  }
}

/// Borderless text field that sits inside a glass surface.
class GlassField extends StatelessWidget {
  const GlassField({
    required this.controller,
    required this.hint,
    super.key,
    this.enabled = true,
    this.maxLines = 1,
    this.maxLength,
    this.bold = false,
    this.onChanged,
    this.prefix,
    this.suffix,
  });

  final TextEditingController controller;
  final String hint;
  final bool enabled;
  final int maxLines;
  final int? maxLength;
  final bool bold;
  final ValueChanged<String>? onChanged;
  final Widget? prefix;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GlassSurface(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: TextField(
        controller: controller,
        enabled: enabled,
        minLines: maxLines,
        maxLines: maxLines,
        maxLength: maxLength,
        onChanged: onChanged,
        cursorColor: supportAccent(context),
        style: TextStyle(
          color: enabled ? c.textPrimary : c.textSecondary,
          fontSize: bold ? 16 : 14,
          fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
        ),
        decoration: InputDecoration(
          hintText: hint,
          counterText: '',
          hintStyle: TextStyle(color: c.textTertiary),
          prefixIcon: prefix,
          suffixIcon: suffix,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          disabledBorder: InputBorder.none,
          filled: false,
          contentPadding: EdgeInsets.symmetric(
            vertical: maxLines > 1 ? 14 : 15,
          ),
        ),
      ),
    );
  }
}

/// Dropdown on glass: the dropdown draws no fill or border of its own.
class GlassDropdown<T> extends StatelessWidget {
  const GlassDropdown({
    required this.value,
    required this.items,
    required this.onChanged,
    super.key,
    this.enabled = true,
  });

  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GlassSurface(
      child: CustomDropdown<T>(
        value: value,
        enabled: enabled,
        height: 52,
        borderRadius: 16,
        backgroundColor: Colors.transparent,
        menuBackgroundColor: c.cardSurface,
        borderColor: Colors.transparent,
        textColor: c.textPrimary,
        primaryColor: supportAccent(context),
        items: items,
        onChanged: onChanged,
      ),
    );
  }
}

/// Display-only value on glass, sized to match [GlassDropdown].
class GlassValue extends StatelessWidget {
  const GlassValue({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      child: Container(
        height: 52,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: child,
      ),
    );
  }
}

/// Status filter pills on glass. The selected pill takes the module accent.
class GlassPills<T> extends StatelessWidget {
  const GlassPills({
    required this.options,
    required this.selected,
    required this.labelBuilder,
    required this.onSelected,
    super.key,
  });

  final List<T> options;
  final T selected;
  final String Function(T) labelBuilder;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final accent = supportAccent(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final option in options)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GlassSurface(
                radius: 20,
                accent: option == selected ? accent : null,
                accentStrength: 0.30,
                onTap: () => onSelected(option),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                child: Text(
                  labelBuilder(option),
                  style: TextStyle(
                    color: option == selected ? c.textPrimary : c.textSecondary,
                    fontWeight: option == selected
                        ? FontWeight.w700
                        : FontWeight.w500,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

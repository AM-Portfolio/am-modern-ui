import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'dropdown_styles.dart';
import '../../../core/module/module_color_provider.dart';
import '../../../core/theme/app_colors_theme.dart';
import '../../../core/theme/app_glassmorphism.dart';
import '../../../core/theme/color_extensions.dart';

/// A customizable dropdown widget that provides consistent styling and behavior
/// across the application. Supports icons, hints, and custom styling.
class CustomDropdown<T> extends StatefulWidget {
  const CustomDropdown({
    required this.items,
    required this.onChanged,
    this.value,
    super.key,
    this.hint,
    this.label,
    this.icon,
    this.primaryColor,
    this.height = 40,
    this.isExpanded = true,
    this.fontSize = 14,
    this.iconSize = 18,
    this.borderRadius = 12,
    this.menuBorderRadius,
    this.contentPadding = const EdgeInsets.symmetric(horizontal: 12),
    this.backgroundColor,
    this.menuBackgroundColor,
    this.borderColor,
    this.menuBorderColor,
    this.textColor,
    this.enabled = true,
    this.enableGlass = false,
    this.menuMaxHeight = 300,
    this.menuMaxWidth,
    this.leading,
    this.trailingDivider = false,
    this.showTrailingIcon = true,
    this.selectedItemBuilder,
  });

  /// Current selected value
  final T? value;

  /// List of dropdown items
  final List<DropdownMenuItem<T>> items;

  /// Callback when value changes
  final ValueChanged<T?>? onChanged;

  /// Hint text when no value is selected
  final String? hint;

  /// Label for the dropdown
  final String? label;

  /// Icon to show at the end of dropdown
  final IconData? icon;

  /// Primary color for styling
  final Color? primaryColor;

  /// Height of the dropdown container
  final double height;

  /// Whether dropdown should expand to fill available width
  final bool isExpanded;

  /// Font size for text
  final double fontSize;

  /// Size of the dropdown icon
  final double iconSize;

  /// Border radius for the closed trigger
  final double borderRadius;

  /// Open-menu corner radius. Defaults to [borderRadius], capped at 12 when
  /// the trigger is a pill so the panel stays a normal rounded rect.
  final double? menuBorderRadius;

  /// Padding inside the container
  final EdgeInsets contentPadding;

  /// Background color override (closed trigger)
  final Color? backgroundColor;

  /// Open menu panel color. Defaults to [backgroundColor] or theme surface.
  final Color? menuBackgroundColor;

  /// Border color override
  final Color? borderColor;

  /// Open-menu border color override. Defaults to theme border.
  final Color? menuBorderColor;

  /// Text color override
  final Color? textColor;

  /// Whether the dropdown is enabled
  final bool enabled;

  /// Whether to use glassmorphic styling
  final bool enableGlass;

  /// Max height of the open menu; remaining options scroll.
  final double menuMaxHeight;

  /// Max width of the open menu. When null, compact expanded triggers cap near
  /// the button width (not a full 280px panel).
  final double? menuMaxWidth;

  /// Optional leading widget on the closed trigger (not copied into menu rows).
  final Widget? leading;

  /// Hairline before the chevron on the closed trigger.
  final bool trailingDivider;

  /// When false, hides the trailing expand / custom [icon] on the closed trigger
  /// (e.g. icon-only "+" action menus that use [selectedItemBuilder]).
  final bool showTrailingIcon;

  /// Optional closed-trigger content. When set, replaces the selected item’s
  /// [DropdownMenuItem.child] on the trigger only (menu rows unchanged).
  final Widget Function(BuildContext context, T? value)? selectedItemBuilder;

  @override
  State<CustomDropdown<T>> createState() => _CustomDropdownState<T>();
}

class _CustomDropdownState<T> extends State<CustomDropdown<T>> {
  final LayerLink _layerLink = LayerLink();
  OverlayEntry? _overlayEntry;
  bool _isOpen = false;

  double get _menuRadius {
    final override = widget.menuBorderRadius;
    if (override != null) return override;
    // Pill triggers (radius >= height) keep a normal rounded menu panel.
    return widget.borderRadius > 24 ? 12.0 : widget.borderRadius;
  }

  void _toggleDropdown() {
    if (!widget.enabled) return;
    if (_isOpen) {
      _closeDropdown();
    } else {
      _openDropdown();
    }
  }

  void _openDropdown() {
    _overlayEntry = _createOverlayEntry();
    Overlay.of(context).insert(_overlayEntry!);
    setState(() => _isOpen = true);
  }

  void _closeDropdown() {
    final entry = _overlayEntry;
    _overlayEntry = null;
    _isOpen = false;
    entry?.remove();
    if (mounted) setState(() {});
  }

  OverlayEntry _createOverlayEntry() {
    final renderBox = context.findRenderObject()! as RenderBox;
    final size = renderBox.size;
    final theme = Theme.of(context);
    final dsColors = theme.extension<AppColorsTheme>();
    final isDark = theme.brightness == Brightness.dark;
    final effectiveAccent = widget.primaryColor ??
        ModuleColorProvider.maybeOf(context) ??
        dsColors?.actionPrimaryBg ??
        theme.primaryColor;
    final shadowColor = dsColors != null
        ? context.shadow(isDark ? 0.35 : 0.12)
        : Colors.black.withValues(alpha: isDark ? 0.35 : 0.14);
    final origin = renderBox.localToGlobal(Offset.zero);
    final screenWidth = MediaQuery.sizeOf(context).width;
    // Wide expanded form fields: open under the left edge (right-pin looks
    // detached on journal / full-width triggers). Compact chips still pin end
    // when near the screen edge so labels are not clipped.
    final alignEnd =
        size.width < 200 && origin.dx + size.width > screenWidth * 0.62;
    // Prefer caller cap; else match wide expanded triggers; compact → 280.
    final defaultCap = widget.menuMaxWidth ??
        (widget.isExpanded && size.width >= 160
            ? size.width
            : (widget.isExpanded && size.width < 160
                ? math.max(size.width, 120.0)
                : 280.0));
    final maxMenuWidth = math.min(screenWidth - 24, defaultCap);
    // Never allow minWidth > maxWidth (wide expanded fields used to crash).
    final preferredMin =
        widget.isExpanded ? size.width : math.max(size.width, 160.0);
    final menuMaxWidth =
        math.min(maxMenuWidth, math.max(preferredMin, maxMenuWidth));
    final menuMinWidth = math.min(preferredMin, menuMaxWidth);

    return OverlayEntry(
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) => _closeDropdown(),
              onPointerSignal: (event) {
                if (event is PointerScrollEvent) {
                  _closeDropdown();
                }
              },
            ),
          ),
          CompositedTransformFollower(
            link: _layerLink,
            showWhenUnlinked: false,
            targetAnchor:
                alignEnd ? Alignment.bottomRight : Alignment.bottomLeft,
            followerAnchor: alignEnd ? Alignment.topRight : Alignment.topLeft,
            offset: Offset(0, 4),
            child: Material(
              elevation: widget.enableGlass ? 0 : 8,
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(_menuRadius),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: widget.menuMaxHeight,
                  minWidth: menuMinWidth,
                  maxWidth: menuMaxWidth,
                ),
                child: Container(
                  decoration: widget.enableGlass
                      ? AppGlassmorphism.dropdownDecoration(context).copyWith(
                          borderRadius: BorderRadius.circular(_menuRadius),
                        )
                      : BoxDecoration(
                          color: widget.menuBackgroundColor ??
                              dsColors?.cardSurface ??
                              theme.colorScheme.surface,
                          borderRadius: BorderRadius.circular(_menuRadius),
                          border: Border.all(
                            color: widget.menuBorderColor ??
                                dsColors?.border.withValues(alpha: 0.6) ??
                                theme.colorScheme.outlineVariant
                                    .withValues(alpha: 0.3),
                            width: 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: shadowColor,
                              blurRadius: 16,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(_menuRadius),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: widget.items.map((item) {
                          if (!item.enabled) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: item.child,
                            );
                          }
                          final isSelected = item.value == widget.value;
                          return InkWell(
                            onTap: () {
                              widget.onChanged?.call(item.value);
                              _closeDropdown();
                            },
                            hoverColor: Colors.transparent,
                            splashColor: Colors.transparent,
                            highlightColor: Colors.transparent,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: _HoverableDropdownItemChild(
                                isSelected: isSelected,
                                accentColor: effectiveAccent,
                                child: DefaultTextStyle(
                                  style: DropdownStyles.createTextStyle(
                                    context,
                                    primaryColor: effectiveAccent,
                                    textColor: widget.textColor,
                                    fontSize: widget.fontSize,
                                    enabled: true,
                                  ).copyWith(
                                    fontWeight: isSelected
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                  ),
                                  // Row keeps check mark from covering labels.
                                  child: Row(
                                    children: [
                                      Expanded(child: item.child),
                                      if (isSelected) ...[
                                        const SizedBox(width: 8),
                                        Icon(
                                          Icons.check_circle_rounded,
                                          size: 16,
                                          color: effectiveAccent,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    final entry = _overlayEntry;
    _overlayEntry = null;
    _isOpen = false;
    entry?.remove();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dsColors = theme.extension<AppColorsTheme>();
    final effectivePrimaryColor = widget.primaryColor ??
        ModuleColorProvider.maybeOf(context) ??
        dsColors?.actionPrimaryBg ??
        theme.primaryColor;

    Widget? displayWidget;
    if (widget.selectedItemBuilder != null) {
      displayWidget = widget.selectedItemBuilder!(context, widget.value);
    } else if (widget.value != null) {
      final selectedItem = widget.items.cast<DropdownMenuItem<T>?>().firstWhere(
            (item) => item?.value == widget.value,
            orElse: () => null,
          );
      if (selectedItem != null) {
        displayWidget = selectedItem.child;
      }
    }

    if (displayWidget == null && widget.hint != null) {
      displayWidget = Text(
        widget.hint!,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: DropdownStyles.createTextStyle(
          context,
          primaryColor: effectivePrimaryColor,
          fontSize: widget.fontSize,
          isPlaceholder: true,
          enabled: widget.enabled,
        ),
      );
    } else if (displayWidget != null) {
      // Keep selected value on one line in narrow columns.
      displayWidget = DefaultTextStyle.merge(
        style: const TextStyle(overflow: TextOverflow.ellipsis),
        maxLines: 1,
        softWrap: false,
        child: displayWidget,
      );
    }

    final chevronColor = DropdownStyles.getIconColor(
      context,
      primaryColor: effectivePrimaryColor,
      enabled: widget.enabled,
    );

    Widget dropdownBody = Row(
      mainAxisSize: widget.isExpanded ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: widget.isExpanded
          ? MainAxisAlignment.spaceBetween
          : MainAxisAlignment.start,
      children: [
        if (widget.leading != null) ...[
          widget.leading!,
          const SizedBox(width: 4),
        ],
        if (displayWidget != null)
          widget.isExpanded
              ? Expanded(
                  child: widget.showTrailingIcon
                      ? displayWidget
                      : Center(child: displayWidget),
                )
              : displayWidget,
        if (!widget.isExpanded && widget.showTrailingIcon)
          const SizedBox(width: 4),
        if (widget.showTrailingIcon && widget.trailingDivider) ...[
          Container(
            width: 1,
            height: widget.iconSize,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            color: (widget.borderColor ?? chevronColor).withValues(alpha: 0.45),
          ),
        ],
        if (widget.showTrailingIcon)
          Icon(
            widget.icon ?? (_isOpen ? Icons.expand_less : Icons.expand_more),
            color: chevronColor,
            size: widget.iconSize,
          ),
      ],
    );

    Widget container;
    if (widget.enableGlass) {
      container = Container(
        height: widget.height,
        decoration: AppGlassmorphism.dropdownDecoration(context),
        padding: widget.contentPadding,
        child: dropdownBody,
      );
    } else {
      container = Container(
        height: widget.height,
        padding: widget.contentPadding,
        decoration: DropdownStyles.createDecoration(
          context,
          primaryColor: effectivePrimaryColor,
          backgroundColor: widget.backgroundColor,
          borderColor: widget.borderColor,
          borderRadius: widget.borderRadius,
          enabled: widget.enabled,
        ),
        child: dropdownBody,
      );
    }

    return CompositedTransformTarget(
      link: _layerLink,
      child: MouseRegion(
        cursor: widget.enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        child: GestureDetector(
          onTap: _toggleDropdown,
          behavior: HitTestBehavior.opaque,
          child: container,
        ),
      ),
    );
  }
}

/// Extension to help create dropdown items with consistent styling
extension DropdownItemHelper<T> on T {
  /// Creates a dropdown item with icon and text
  DropdownMenuItem<T> toDropdownItem({
    required String text,
    IconData? icon,
    Color? iconColor,
    double iconSize = 16,
    double fontSize = 14,
    bool expandText = true,
  }) =>
      DropdownMenuItem<T>(
        value: this,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: iconSize, color: iconColor),
              const SizedBox(width: 8),
            ],
            if (expandText)
              Flexible(
                child: Text(
                  text,
                  style: TextStyle(fontSize: fontSize),
                  overflow: TextOverflow.ellipsis,
                ),
              )
            else
              Text(text, style: TextStyle(fontSize: fontSize)),
          ],
        ),
      );

  /// Creates a simple dropdown item with just text
  DropdownMenuItem<T> toSimpleDropdownItem({
    required String text,
    double fontSize = 14,
  }) =>
      DropdownMenuItem<T>(
        value: this,
        child: Text(
          text,
          style: TextStyle(fontSize: fontSize),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
}

class _HoverableDropdownItemChild extends StatefulWidget {
  final Widget child;
  final bool isSelected;
  final Color? accentColor;

  const _HoverableDropdownItemChild({
    required this.child,
    this.isSelected = false,
    this.accentColor,
  });

  @override
  State<_HoverableDropdownItemChild> createState() =>
      _HoverableDropdownItemChildState();
}

class _HoverableDropdownItemChildState
    extends State<_HoverableDropdownItemChild> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dsColors = theme.extension<AppColorsTheme>();
    final accent =
        widget.accentColor ?? dsColors?.actionPrimaryBg ?? theme.primaryColor;
    final defaultText = dsColors?.textPrimary ?? theme.colorScheme.onSurface;
    final defaultIcon = dsColors?.textSecondary ?? theme.iconTheme.color;
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        // Use padding to shift content instead of transform to avoid overflow clipping
        padding: EdgeInsets.only(
          left: _isHovered ? 12.0 : 8.0,
          right: _isHovered ? 4.0 : 8.0,
          top: 10.0,
          bottom: 10.0,
        ),
        decoration: BoxDecoration(
          color: _isHovered
              ? accent.withValues(alpha: 0.15)
              : (widget.isSelected
                  ? accent.withValues(alpha: 0.05)
                  : Colors.transparent),
          borderRadius: BorderRadius.circular(8),
          boxShadow: _isHovered
              ? [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.2),
                    blurRadius: 10,
                    spreadRadius: -2,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          style: TextStyle(
            color: _isHovered ? accent : defaultText,
            fontWeight: _isHovered ? FontWeight.w600 : FontWeight.w500,
          ),
          child: IconTheme(
            data: IconThemeData(
              color: _isHovered ? accent : defaultIcon,
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../web/widgets/journal/utils/journal_field_decoration.dart';

/// Journal-hub [CustomDropdown] styled from [AppColorsTheme] (card / border / text)
/// with module accent for chevron and selection.
class JournalThemedDropdown<T> extends StatelessWidget {
  const JournalThemedDropdown({
    super.key,
    required this.items,
    required this.onChanged,
    this.value,
    this.hint,
    this.label,
    this.height = 42,
    this.fontSize = 14,
    this.width,
    this.menuMaxWidth,
    this.menuMaxHeight = 280,
    this.enabled = true,
    this.compact = false,

    /// Put [label] on the outline border (mobile). Default stacks label above.
    this.floatingLabel = false,
  });

  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final String? hint;
  final String? label;
  final double height;
  final double fontSize;
  final double? width;
  final double? menuMaxWidth;
  final double menuMaxHeight;
  final bool enabled;
  final bool compact;
  final bool floatingLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDark;
    final accent = ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade;
    final config = DesignSystemProvider.of(context);
    final isIosNative =
        !kIsWeb && Theme.of(context).platform == TargetPlatform.iOS;
    final radius =
        isIosNative ? config.defaultRadius / 2 : config.defaultRadius;
    final hPad = AppSpacing.sm + AppSpacing.xs;
    final useFloating =
        floatingLabel && label != null && label!.trim().isNotEmpty;
    final fieldFill = colors.surface.withValues(alpha: isDark ? 0.58 : 0.88);
    final fieldBorder = accent.withValues(alpha: isDark ? 0.34 : 0.28);
    final clear = colors.cardSurface.withValues(alpha: 0);

    Widget buildDropdown({double? resolvedMenuWidth}) {
      return CustomDropdown<T>(
        value: value,
        // Keep a one-line inner hint even with border labels (narrow columns).
        hint: hint,
        items: items,
        onChanged: enabled ? onChanged : null,
        enabled: enabled,
        height: useFloating ? (height - AppSpacing.xs) : height,
        isExpanded: true,
        fontSize: fontSize,
        iconSize: AppSpacing.md,
        borderRadius: useFloating ? AppRadii.md : radius,
        menuBorderRadius: AppRadii.md,
        primaryColor: accent,
        // Trigger clear inside floating outline; menu stays on cardSurface.
        backgroundColor: useFloating ? clear : fieldFill,
        menuBackgroundColor: colors.cardSurface,
        borderColor: useFloating ? clear : fieldBorder,
        textColor: colors.textPrimary,
        menuMaxHeight: menuMaxHeight,
        menuMaxWidth: menuMaxWidth ?? resolvedMenuWidth,
        contentPadding: EdgeInsets.symmetric(horizontal: hPad),
      );
    }

    Widget labeled(Widget dropdown) {
      if (label == null || label!.trim().isEmpty) return dropdown;
      if (useFloating) {
        return InputDecorator(
          isEmpty: value == null,
          decoration: JournalFieldDecoration.borderLabel(
            context,
            label: label!,
            // Room for floating label without crushing the value row.
            contentPadding: const EdgeInsets.fromLTRB(
              AppSpacing.sm,
              AppSpacing.sm,
              AppSpacing.sm,
              AppSpacing.sm,
            ),
          ),
          child: dropdown,
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label!,
            style: context.text.body(compact: true).copyWith(
                  color: colors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: AppSpacing.sm - AppSpacing.xxs),
          dropdown,
        ],
      );
    }

    final child = width != null
        ? labeled(
            SizedBox(
              width: width,
              child: buildDropdown(resolvedMenuWidth: width),
            ),
          )
        : LayoutBuilder(
            builder: (context, constraints) {
              final w =
                  constraints.maxWidth.isFinite && constraints.maxWidth > 0
                      ? constraints.maxWidth
                      : null;
              return labeled(buildDropdown(resolvedMenuWidth: w));
            },
          );

    return child;
  }
}

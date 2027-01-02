import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/color_extensions.dart';

/// Theme-aware numeric input with optional increment/decrement actions.
/// The parent controls width; the text area flexes so long values remain usable.
class AmNumericStepper extends StatelessWidget {
  const AmNumericStepper({
    super.key,
    required this.controller,
    required this.onMinus,
    required this.onPlus,
    this.keyboardType = const TextInputType.numberWithOptions(decimal: true),
    this.inputFormatters,
    this.compact = false,
    this.buttonWidth = 36,
    this.showButtons = true,
  });

  final TextEditingController controller;
  final VoidCallback onMinus;
  final VoidCallback onPlus;
  final TextInputType keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final bool compact;
  final double buttonWidth;
  final bool showButtons;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final h = compact ? 36.0 : 42.0;
    return Container(
      height: h,
      decoration: BoxDecoration(
        color: colors.scaffoldBackground,
        borderRadius: BorderRadius.circular(compact ? 8 : 10),
        border: Border.all(color: colors.marketBorderDefault),
      ),
      child: Row(
        children: [
          if (showButtons)
            _StepButton(
                icon: Icons.remove,
                onTap: onMinus,
                height: h,
                width: buttonWidth),
          Expanded(
            child: TextField(
              controller: controller,
              textAlign: TextAlign.center,
              keyboardType: keyboardType,
              inputFormatters: inputFormatters,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: compact ? 13 : null,
                  ),
              decoration: InputDecoration(
                border: InputBorder.none,
                isDense: true,
                contentPadding: showButtons
                    ? EdgeInsets.zero
                    : EdgeInsets.symmetric(horizontal: compact ? 10 : 12),
              ),
            ),
          ),
          if (showButtons)
            _StepButton(
                icon: Icons.add, onTap: onPlus, height: h, width: buttonWidth),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton(
      {required this.icon,
      required this.onTap,
      required this.height,
      required this.width});
  final IconData icon;
  final VoidCallback onTap;
  final double height;
  final double width;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
            width: width,
            height: height,
            child: Icon(icon, size: 18, color: context.colors.textSecondary)),
      );
}

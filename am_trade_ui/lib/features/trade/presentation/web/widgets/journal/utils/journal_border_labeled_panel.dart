import 'dart:math' as math;

import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';

/// Floating border label around interactive children that must not live inside
/// [InputDecorator] (Quill, file pickers — web focus / pointer issues).
///
/// Visual contract matches [JournalFieldDecoration.borderLabel] using a true
/// notched outline path so translucent fills never let the top stroke bleed
/// behind the label.
class JournalBorderLabeledPanel extends StatelessWidget {
  const JournalBorderLabeledPanel({
    required this.label,
    required this.child,
    this.padding,
    this.readOnly = false,
    this.required = false,
    this.clipContent = false,
    super.key,
  });

  final String label;
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final bool readOnly;
  final bool required;
  final bool clipContent;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fill = readOnly
        ? colors.cardSurface.withValues(alpha: 0.55)
        : colors.surface.withValues(alpha: 0.45);
    final borderColor = colors.border.withValues(alpha: readOnly ? 0.25 : 0.4);
    final labelStyle = context.text.label(compact: true).copyWith(
          fontSize: AppTypeScale.sm,
          height: 1.2,
          color: colors.textSecondary,
          fontWeight: FontWeight.w600,
        );
    final labelSpan = required
        ? TextSpan(
            style: labelStyle,
            children: [
              TextSpan(text: label),
              TextSpan(
                text: ' *',
                style: labelStyle.copyWith(
                  color: colors.statusError,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          )
        : TextSpan(text: label, style: labelStyle);

    final painter = TextPainter(
      text: labelSpan,
      maxLines: 1,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final gapLeft = AppSpacing.md - AppSpacing.xs;
    final gapWidth = painter.width + AppSpacing.xs * 2;
    painter.dispose();

    final content = Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: AppRadii.input,
      ),
      padding: padding ??
          const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md + AppSpacing.xs,
            AppSpacing.md,
            AppSpacing.md,
          ),
      child: child,
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        CustomPaint(
          foregroundPainter: _NotchedRoundedBorderPainter(
            borderColor: borderColor,
            radius: AppRadii.md,
            gapStart: gapLeft,
            gapWidth: gapWidth,
          ),
          child: clipContent
              ? ClipRRect(
                  borderRadius: AppRadii.input,
                  child: content,
                )
              : content,
        ),
        Positioned(
          left: gapLeft,
          right: AppSpacing.md,
          top: -AppSpacing.sm,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
              child: Text.rich(
                labelSpan,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _NotchedRoundedBorderPainter extends CustomPainter {
  const _NotchedRoundedBorderPainter({
    required this.borderColor,
    required this.radius,
    required this.gapStart,
    required this.gapWidth,
  });

  final Color borderColor;
  final double radius;
  final double gapStart;
  final double gapWidth;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    const strokeWidth = 1.0;
    final paint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    final r = radius.clamp(0.0, math.min(size.width, size.height) / 2);
    final rect = (Offset.zero & size).deflate(strokeWidth / 2);
    final left = rect.left;
    final top = rect.top;
    final right = rect.right;
    final bottom = rect.bottom;
    final corner =
        (r - strokeWidth / 2).clamp(0.0, math.min(rect.width, rect.height) / 2);

    final minX = left + corner;
    final maxX = math.max(minX, right - corner);
    final start = gapStart.clamp(minX, maxX);
    final end = (gapStart + gapWidth).clamp(start, maxX);

    final cornerRadius = Radius.circular(corner);
    final path = Path()..moveTo(end, top);
    path.lineTo(right - corner, top);
    if (corner > 0) {
      path.arcToPoint(Offset(right, top + corner), radius: cornerRadius);
    }
    path.lineTo(right, bottom - corner);
    if (corner > 0) {
      path.arcToPoint(Offset(right - corner, bottom), radius: cornerRadius);
    }
    path.lineTo(left + corner, bottom);
    if (corner > 0) {
      path.arcToPoint(Offset(left, bottom - corner), radius: cornerRadius);
    }
    path.lineTo(left, top + corner);
    if (corner > 0) {
      path.arcToPoint(Offset(left + corner, top), radius: cornerRadius);
    }
    path.lineTo(start, top);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _NotchedRoundedBorderPainter oldDelegate) {
    return oldDelegate.borderColor != borderColor ||
        oldDelegate.radius != radius ||
        oldDelegate.gapStart != gapStart ||
        oldDelegate.gapWidth != gapWidth;
  }
}

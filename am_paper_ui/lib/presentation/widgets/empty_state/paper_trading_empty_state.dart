import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';

import 'bull_bear_chess_painter.dart';

/// Empty state displayed on the Paper Trading Overview tab when no stock
/// symbol is selected from the watchlist.
class PaperTradingEmptyState extends StatefulWidget {
  const PaperTradingEmptyState({super.key});

  @override
  State<PaperTradingEmptyState> createState() => _PaperTradingEmptyStateState();
}

class _PaperTradingEmptyStateState extends State<PaperTradingEmptyState>
    with SingleTickerProviderStateMixin {
  static const Duration _cycleDuration = Duration(seconds: 8);
  static const double _desktopBreakpoint = 600.0;
  static const double _aspectRatio = 300.0 / 200.0;

  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _cycleDuration,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimationState();
  }

  void _syncAnimationState() {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final tickerEnabled = TickerMode.valuesOf(context).enabled;
    if (disableAnimations || !tickerEnabled) {
      if (_controller.isAnimating) {
        _controller.stop();
      }
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  BullBearChessPalette _buildPalette(BuildContext context) {
    final colors = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final positive = colors.marketPositiveIndicator;
    final negative = colors.marketNegativeIndicator;

    return BullBearChessPalette(
      bullPrimary: positive,
      bullDark: Color.lerp(
            positive,
            colors.scaffoldBackground,
            isDark ? 0.35 : 0.25,
          ) ??
          positive,
      bullAccent:
          Color.lerp(positive, colors.textPrimary, isDark ? 0.35 : 0.15) ??
              positive,
      bearPrimary: negative,
      bearDark: Color.lerp(
            negative,
            colors.scaffoldBackground,
            isDark ? 0.35 : 0.25,
          ) ??
          negative,
      bearAccent:
          Color.lerp(negative, colors.textPrimary, isDark ? 0.40 : 0.15) ??
              negative,
      boardLight: colors.cardSurface,
      boardDark: colors.border,
      boardBorder: colors.textMuted.withValues(alpha: isDark ? 0.55 : 0.45),
      tableColor: colors.textMuted.withValues(alpha: isDark ? 0.38 : 0.30),
      pieceWhite: isDark ? colors.textPrimary : colors.surface,
      pieceWhiteStroke: colors.textMuted.withValues(alpha: 0.70),
      pieceBlack: isDark ? colors.scaffoldBackground : colors.textPrimary,
      pieceBlackStroke: colors.textMuted.withValues(alpha: 0.80),
      eyeColor: isDark ? colors.scaffoldBackground : colors.textPrimary,
      shadowColor: colors.textPrimary.withValues(alpha: isDark ? 0.16 : 0.08),
      dotColor: colors.textSecondary,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;
    final palette = _buildPalette(context);

    return Center(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isDesktop = constraints.maxWidth >= _desktopBreakpoint;
          final targetWidth = isDesktop
              ? constraints.maxWidth.clamp(280.0, 320.0)
              : constraints.maxWidth.clamp(200.0, 240.0);
          final targetHeight = (targetWidth / _aspectRatio)
              .clamp(isDesktop ? 180.0 : 133.0, isDesktop ? 220.0 : 165.0);

          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                RepaintBoundary(
                  child: SizedBox(
                    width: targetWidth,
                    height: targetHeight,
                    child: CustomPaint(
                      painter: BullBearChessPainter(
                        animation: _controller,
                        palette: palette,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  "It's quiet here...",
                  textAlign: TextAlign.center,
                  style: textTheme.titleMedium?.copyWith(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: Text.rich(
                    TextSpan(
                      text: 'Bull and Bear are playing chess until you ',
                      style: textTheme.bodyMedium?.copyWith(
                        color: colors.textSecondary,
                      ),
                      children: [
                        TextSpan(
                          text: 'pick a stock',
                          style: textTheme.bodyMedium?.copyWith(
                            color: ModuleColors.market,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const TextSpan(text: '.'),
                      ],
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

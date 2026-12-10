import 'dart:async';
import 'dart:math' as math;

import 'package:am_common/am_common.dart' as common;
import 'package:flutter/material.dart';

/// Global non-blocking import banner rendered inside [AppShell] across all routes.
/// Displays a continuous courier-bird animation carrying the user's document
/// from "User Doc" to "Asrax DB" until portfolios finish syncing.
class GlobalPortfolioImportBar extends StatefulWidget {
  const GlobalPortfolioImportBar({super.key});

  @override
  State<GlobalPortfolioImportBar> createState() =>
      _GlobalPortfolioImportBarState();
}

class _GlobalPortfolioImportBarState extends State<GlobalPortfolioImportBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flight;
  Timer? _hideReadyTimer;

  @override
  void initState() {
    super.initState();
    _flight = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();
  }

  @override
  void dispose() {
    _hideReadyTimer?.cancel();
    _flight.dispose();
    super.dispose();
  }

  bool _isRecentReady(common.PortfolioDataRefresh refresh) {
    final finished = refresh.importFinishedAt;
    if (finished == null || refresh.importStage != 'HOLDINGS_READY') {
      return false;
    }
    final remaining =
        const Duration(seconds: 3) - DateTime.now().difference(finished);
    if (remaining <= Duration.zero) return false;
    _hideReadyTimer?.cancel();
    _hideReadyTimer = Timer(remaining, () {
      if (mounted) setState(() {});
    });
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final refresh = common.PortfolioDataRefresh.instance;
    return ListenableBuilder(
      listenable: refresh,
      builder: (context, _) {
        final active = refresh.importActive;
        final ready = !active && _isRecentReady(refresh);
        final visible = active || ready;
        final theme = Theme.of(context);
        final cs = theme.colorScheme;
        final reduceMotion = MediaQuery.disableAnimationsOf(context);
        final accent = ready ? const Color(0xFF22C55E) : cs.primary;
        final secondary = ready ? const Color(0xFF10B981) : cs.tertiary;
        final expected = refresh.expectedPortfolios;
        final completed = refresh.completedPortfolios;
        final double? fraction = ready
            ? 1.0
            : (expected > 0 ? (completed / expected).clamp(0.0, 1.0) : null);
        final title = ready
            ? 'Your portfolios are ready'
            : (refresh.importMessage.isNotEmpty
                ? refresh.importMessage
                : 'Your portfolio is loading…');
        final stageLabel = ready
            ? 'Synced to Asrax Database · Dashboard, Portfolio & Users updated'
            : (refresh.importStage == 'PARSING'
                ? 'Reading statement & preparing accounts'
                : 'Delivering holdings to Asrax Database');
        final countLabel = ready
            ? 'Synced ✓'
            : (expected > 0 ? '$completed / $expected' : 'Syncing');

        return AnimatedSize(
          duration:
              reduceMotion ? Duration.zero : const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: visible
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                  child: AnimatedContainer(
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 260),
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color.alphaBlend(
                            accent.withValues(alpha: 0.14),
                            cs.surfaceContainerHigh,
                          ),
                          Color.alphaBlend(
                            secondary.withValues(alpha: 0.08),
                            cs.surfaceContainer,
                          ),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: accent.withValues(alpha: 0.34)),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: 0.12),
                          blurRadius: 18,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style:
                                            theme.textTheme.bodyMedium?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.1,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        stageLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style:
                                            theme.textTheme.bodySmall?.copyWith(
                                          color: cs.onSurfaceVariant,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        accent.withValues(alpha: 0.22),
                                        secondary.withValues(alpha: 0.16),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: accent.withValues(alpha: 0.35),
                                    ),
                                  ),
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 220),
                                    child: Text(
                                      countLabel,
                                      key: ValueKey(countLabel),
                                      style:
                                          theme.textTheme.labelSmall?.copyWith(
                                        color: accent,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.3,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                            child: _BirdTransferTrack(
                              animation: _flight,
                              primary: accent,
                              accent: secondary,
                              ready: ready,
                              reduceMotion: reduceMotion,
                            ),
                          ),
                          _AnimatedShimmerBar(
                            animation: _flight,
                            fraction: fraction,
                            primary: accent,
                            accent: secondary,
                            reduceMotion: reduceMotion,
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        );
      },
    );
  }
}

class _BirdTransferTrack extends StatelessWidget {
  const _BirdTransferTrack({
    required this.animation,
    required this.primary,
    required this.accent,
    required this.ready,
    required this.reduceMotion,
  });

  final Animation<double> animation;
  final Color primary;
  final Color accent;
  final bool ready;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        _EndpointNode(
          icon: Icons.description_rounded,
          label: 'User Doc',
          color: primary,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SizedBox(
            height: 30,
            child: AnimatedBuilder(
              animation: animation,
              builder: (context, _) {
                final t = reduceMotion ? 0.5 : animation.value;
                return CustomPaint(
                  painter: _BirdFlightPainter(
                    progress: t,
                    primary: primary,
                    accent: accent,
                    trackColor: cs.outlineVariant.withValues(alpha: 0.45),
                    ready: ready,
                    reduceMotion: reduceMotion,
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(width: 8),
        AnimatedBuilder(
          animation: animation,
          builder: (context, child) {
            final pulse = !ready && !reduceMotion && animation.value > 0.82
                ? 1.0 + math.sin((animation.value - 0.82) / 0.18 * math.pi) * 0.08
                : 1.0;
            return Transform.scale(scale: pulse, child: child);
          },
          child: _EndpointNode(
            icon: ready ? Icons.check_circle_rounded : Icons.storage_rounded,
            label: 'Asrax DB',
            color: ready ? primary : accent,
          ),
        ),
      ],
    );
  }
}

class _EndpointNode extends StatelessWidget {
  const _EndpointNode({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.34)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: cs.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _BirdFlightPainter extends CustomPainter {
  _BirdFlightPainter({
    required this.progress,
    required this.primary,
    required this.accent,
    required this.trackColor,
    required this.ready,
    required this.reduceMotion,
  });

  final double progress;
  final Color primary;
  final Color accent;
  final Color trackColor;
  final bool ready;
  final bool reduceMotion;

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height * 0.54;
    const pad = 16.0;
    final usableW = (size.width - pad * 2).clamp(20.0, size.width);

    // Dashed transfer track
    final dashPaint = Paint()
      ..color = ready ? primary.withValues(alpha: 0.6) : trackColor
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    const dashW = 5.0;
    const gapW = 5.0;
    for (double x = 4; x < size.width - 4; x += dashW + gapW) {
      canvas.drawLine(
        Offset(x, midY),
        Offset(math.min(x + dashW, size.width - 4), midY),
        dashPaint,
      );
    }

    if (ready) return;

    final easeT = Curves.easeInOutCubic.transform(progress);
    final birdX = pad + usableW * easeT;
    final arcY = reduceMotion ? 0.0 : -math.sin(easeT * math.pi) * 5.0;
    final bobY = reduceMotion ? 0.0 : math.sin(progress * math.pi * 6) * 1.4;
    final birdY = midY + arcY + bobY - 2;

    // 3-dot fading contrail behind the bird
    if (!reduceMotion) {
      for (var i = 1; i <= 3; i++) {
        final trailX = birdX - (i * 9.0);
        if (trailX < 4) continue;
        final trailPaint = Paint()
          ..color = accent.withValues(alpha: 0.55 - (i * 0.15));
        canvas.drawCircle(Offset(trailX, birdY + 1), 2.2 - (i * 0.35), trailPaint);
      }
    }

    canvas.save();
    canvas.translate(birdX, birdY);
    if (!reduceMotion) {
      canvas.rotate(math.cos(easeT * math.pi) * -0.08);
    }

    // Bird body (sleek geometric swift facing right)
    final bodyPaint = Paint()
      ..shader = LinearGradient(colors: [primary, accent])
          .createShader(const Rect.fromLTWH(-12, -8, 24, 16));
    final body = Path()
      ..moveTo(-10, 1)
      ..quadraticBezierTo(-3, -5, 6, -3)
      ..quadraticBezierTo(10, -2, 11, 0)
      ..quadraticBezierTo(8, 5, -2, 4)
      ..lineTo(-12, 6)
      ..lineTo(-8, 2)
      ..close();
    canvas.drawPath(body, bodyPaint);

    // Flapping wing
    final flap = reduceMotion ? 0.4 : math.sin(progress * math.pi * 10);
    final wingTipY = -9.5 * flap.abs() - 2.0;
    final wingPaint = Paint()
      ..color = Color.lerp(primary, Colors.white, 0.25)!
      ..style = PaintingStyle.fill;
    final wing = Path()
      ..moveTo(-2, -1)
      ..quadraticBezierTo(-5, wingTipY, -9, wingTipY + 1.5)
      ..quadraticBezierTo(-2, wingTipY + 4.5, 3, -1.5)
      ..close();
    canvas.drawPath(wing, wingPaint);

    // Beak
    final beakPaint = Paint()..color = const Color(0xFFFBBF24);
    final beak = Path()
      ..moveTo(10.5, -1.5)
      ..lineTo(14.5, 0)
      ..lineTo(10.5, 1.5)
      ..close();
    canvas.drawPath(beak, beakPaint);

    // Mini glowing user doc held in beak
    final docRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(12.5, -1.5, 7.5, 9.0),
      const Radius.circular(1.5),
    );
    canvas.drawRRect(docRect, Paint()..color = Colors.white);
    canvas.drawRRect(
      docRect,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9,
    );
    // Tiny text lines on the doc
    final linePaint = Paint()
      ..color = primary.withValues(alpha: 0.75)
      ..strokeWidth = 0.8;
    canvas.drawLine(const Offset(14.2, 1.5), const Offset(18.2, 1.5), linePaint);
    canvas.drawLine(const Offset(14.2, 3.8), const Offset(17.5, 3.8), linePaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BirdFlightPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.ready != ready ||
      oldDelegate.primary != primary;
}

class _AnimatedShimmerBar extends StatelessWidget {
  const _AnimatedShimmerBar({
    required this.animation,
    required this.fraction,
    required this.primary,
    required this.accent,
    required this.reduceMotion,
  });

  final Animation<double> animation;
  final double? fraction;
  final Color primary;
  final Color accent;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: fraction ?? 0.35),
      duration:
          reduceMotion ? Duration.zero : const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
      builder: (context, smoothFraction, _) {
        return SizedBox(
          height: 3.5,
          width: double.infinity,
          child: ColoredBox(
            color: primary.withValues(alpha: 0.12),
            child: AnimatedBuilder(
              animation: animation,
              builder: (context, _) {
                final t = reduceMotion ? 0.5 : animation.value;
                return LayoutBuilder(
                  builder: (context, constraints) {
                    final w = constraints.maxWidth;
                    final fillW = (w * smoothFraction).clamp(0.0, w);
                    final left =
                        fraction != null ? 0.0 : (w + fillW) * t - fillW;
                    final sheenW = (fillW * 0.35).clamp(24.0, 96.0);
                    final sheenLeft = left + (fillW + sheenW) * t - sheenW;
                    return Stack(
                      children: [
                        Positioned(
                          left: left,
                          top: 0,
                          bottom: 0,
                          width: fillW,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  primary.withValues(alpha: 0.85),
                                  accent,
                                  primary,
                                ],
                              ),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                        if (!reduceMotion && fillW > 0)
                          Positioned(
                            left: sheenLeft.clamp(left, left + fillW),
                            top: 0,
                            bottom: 0,
                            width: sheenW.clamp(
                                0.0,
                                (left + fillW - sheenLeft)
                                    .clamp(0.0, sheenW)),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Colors.white.withValues(alpha: 0.0),
                                    Colors.white.withValues(alpha: 0.45),
                                    Colors.white.withValues(alpha: 0.0),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        );
      },
    );
  }
}

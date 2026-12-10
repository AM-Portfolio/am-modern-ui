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
            height: 48,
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
    if (ready) return;

    final midY = size.height * 0.52;
    const pad = 26.0;
    final usableW = (size.width - pad * 2).clamp(24.0, size.width);

    final easeT = Curves.easeInOutCubic.transform(progress);
    final birdX = pad + usableW * easeT;
    final arcY = reduceMotion ? 0.0 : -math.sin(easeT * math.pi) * 7.0;
    final bobY = reduceMotion ? 0.0 : math.sin(progress * math.pi * 6) * 1.8;
    final birdY = midY + arcY + bobY;

    // Soft glowing stardust trail behind the bird (no dashed line)
    if (!reduceMotion) {
      for (var i = 1; i <= 4; i++) {
        final trailX = birdX - (14.0 + i * 11.0);
        if (trailX < 6) continue;
        final trailY = birdY + (i * 0.9);
        final trailPaint = Paint()
          ..color = accent.withValues(alpha: (0.55 - i * 0.11).clamp(0.0, 1.0));
        canvas.drawCircle(
          Offset(trailX, trailY),
          (2.6 - i * 0.42).clamp(0.8, 3.0),
          trailPaint,
        );
      }
    }

    canvas.save();
    canvas.translate(birdX, birdY);
    if (!reduceMotion) {
      canvas.rotate(math.cos(easeT * math.pi) * -0.10);
    }

    // Soft ambient glow behind the bird
    canvas.drawCircle(
      Offset.zero,
      18,
      Paint()
        ..color = primary.withValues(alpha: 0.16)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    final flap = reduceMotion ? 0.55 : math.sin(progress * math.pi * 10);
    final backFlap =
        reduceMotion ? 0.45 : math.sin(progress * math.pi * 10 - 0.55);
    final wingTipY = -3.0 - flap * 14.5; // +11.5 downstroke to -17.5 upstroke
    final backTipY = -3.0 - backFlap * 12.0;

    // Back wing (staggered phase for clear 3D flapping depth)
    final backWing = Path()
      ..moveTo(-1, -1.5)
      ..cubicTo(
        -5,
        backTipY * 0.65,
        -11,
        backTipY,
        -16.5,
        backTipY * 0.85,
      )
      ..cubicTo(-10.5, backTipY * 0.42, -5.5, 0.5, 3, -1.5)
      ..close();
    canvas.drawPath(
      backWing,
      Paint()
        ..color = Color.lerp(primary, Colors.black, 0.22)!.withValues(alpha: 0.88),
    );

    // Tail feathers (forked bird tail)
    final tailPaint = Paint()
      ..color = Color.lerp(primary, accent, 0.35)!;
    final tail = Path()
      ..moveTo(-9, 1)
      ..lineTo(-19, -3.5)
      ..lineTo(-15.5, 1.5)
      ..lineTo(-19.5, 5.5)
      ..lineTo(-8.5, 4.0)
      ..close();
    canvas.drawPath(tail, tailPaint);

    // Sculpted bird body + rounded head
    final bodyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.lerp(primary, Colors.white, 0.18)!,
          primary,
          accent,
        ],
      ).createShader(const Rect.fromLTWH(-14, -10, 28, 20));
    final body = Path()
      ..moveTo(-10, 2)
      ..cubicTo(-6, -5, 1, -6, 6, -4.5) // back
      ..cubicTo(8.5, -8.5, 13.5, -8.0, 14.5, -3.5) // rounded head
      ..cubicTo(14.5, 1.5, 10.5, 5.5, 2.0, 6.2) // chest & belly
      ..cubicTo(-4.0, 6.5, -8.5, 4.8, -10, 2)
      ..close();
    canvas.drawPath(body, bodyPaint);

    // Bright eye
    canvas.drawCircle(const Offset(11.6, -4.8), 1.25, Paint()..color = Colors.white);
    canvas.drawCircle(const Offset(11.9, -4.8), 0.65, Paint()..color = const Color(0xFF0F172A));

    // Foreground sweeping wing with full upstroke & downstroke flap
    final wingTop = math.min(-3.0, wingTipY);
    final wingBottom = math.max(3.0, wingTipY);
    final wingPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: 0.96),
          Color.lerp(primary, Colors.white, 0.35)!,
        ],
      ).createShader(
        Rect.fromLTRB(-18, wingTop, 4, wingBottom),
      );
    final wing = Path()
      ..moveTo(2.5, -1.0)
      ..cubicTo(
        -1.5,
        wingTipY * 0.55,
        -8.5,
        wingTipY,
        -16.0,
        wingTipY * 0.92,
      )
      ..cubicTo(-12.5, wingTipY * 0.45, -7.0, 2.0, -2.5, 2.2)
      ..close();
    canvas.drawPath(wing, wingPaint);

    // Golden beak
    final beak = Path()
      ..moveTo(14.2, -4.8)
      ..lineTo(19.2, -3.2)
      ..lineTo(14.2, -1.8)
      ..close();
    canvas.drawPath(beak, Paint()..color = const Color(0xFFFBBF24));

    // Mini glowing user doc held cleanly in the beak
    final docRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(17.5, -3.5, 9.0, 11.0),
      const Radius.circular(2.0),
    );
    canvas.drawRRect(docRect, Paint()..color = Colors.white);
    canvas.drawRRect(
      docRect,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    final linePaint = Paint()
      ..color = primary.withValues(alpha: 0.8)
      ..strokeWidth = 0.9;
    canvas.drawLine(const Offset(19.4, -0.5), const Offset(24.5, -0.5), linePaint);
    canvas.drawLine(const Offset(19.4, 2.0), const Offset(24.5, 2.0), linePaint);
    canvas.drawLine(const Offset(19.4, 4.5), const Offset(22.8, 4.5), linePaint);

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

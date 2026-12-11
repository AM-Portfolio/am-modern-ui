import 'dart:async';
import 'dart:math' as math;

import 'package:am_common/am_common.dart' as common;
import 'package:flutter/material.dart';

/// Global non-blocking import banner rendered inside [AppShell] across all routes.
/// Displays a compact aurora-glass strip: glowing Doc icon -> flying courier
/// bird + neon progress bar -> glowing Asrax DB icon -> live backend ticker.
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
  Timer? _elapsedTimer;
  DateTime? _trackedStart;
  int _lastDurationSec = 10;
  int _lastDisplayedRem = 10;

  @override
  void initState() {
    super.initState();
    _flight = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (common.PortfolioDataRefresh.instance.importActive) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _hideReadyTimer?.cancel();
    _elapsedTimer?.cancel();
    _flight.dispose();
    super.dispose();
  }

  String _remainingLabel(common.PortfolioDataRefresh refresh, bool ready) {
    final start = refresh.importStartedAt;
    if (start == null) return '';
    if (ready) {
      final finished = refresh.importFinishedAt;
      if (finished != null && _trackedStart == start) {
        _lastDurationSec =
            finished.difference(start).inSeconds.clamp(4, 90);
        _trackedStart = null;
      }
      _lastDisplayedRem = 0;
      return '0s';
    }
    if (_trackedStart != start) {
      _trackedStart = start;
      final expected = refresh.expectedPortfolios;
      _lastDisplayedRem =
          expected > 0 ? math.max(_lastDurationSec, expected * 2) : _lastDurationSec;
    }
    final elapsed = DateTime.now().difference(start).inSeconds.clamp(0, 35999);
    final completed = refresh.completedPortfolios;
    final expected = refresh.expectedPortfolios;
    final int estimatedTotal;
    if (completed > 0 && expected > 0) {
      final paceTotal = (elapsed * expected / completed).ceil();
      estimatedTotal = math.max(elapsed + 1, math.min(paceTotal, elapsed + 120));
    } else if (expected > 0) {
      estimatedTotal = math.max(_lastDurationSec, expected * 2);
    } else {
      estimatedTotal = _lastDurationSec;
    }
    final rawRem = (estimatedTotal - elapsed).clamp(1, 120);
    // Keep countdown strictly non-increasing (..., 3, 2, 1) until READY -> 0s.
    final rem = math.min(_lastDisplayedRem, rawRem).clamp(1, 120);
    _lastDisplayedRem = rem;
    if (rem < 60) return '${rem}s';
    final mins = rem ~/ 60;
    final secs = rem % 60;
    return '${mins}m ${secs.toString().padLeft(2, '0')}s';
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

  String _currentStageText({
    required bool ready,
    required String stage,
    required int completed,
    required int expected,
  }) {
    if (ready) {
      return expected > 0
          ? 'Synced $expected portfolios'
          : 'Synced to Asrax DB';
    }
    if (stage == 'PARSING' || expected <= 0) {
      return 'Reading statement…';
    }
    final current = (completed + 1).clamp(1, expected);
    return 'Syncing $current of $expected…';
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
        final isDark = theme.brightness == Brightness.dark;
        final reduceMotion = MediaQuery.disableAnimationsOf(context);
        final accent =
            ready ? const Color(0xFF22C55E) : const Color(0xFF8B5CF6);
        final secondary =
            ready ? const Color(0xFF10B981) : const Color(0xFFD946EF);
        final expected = refresh.expectedPortfolios;
        final completed = refresh.completedPortfolios;
        final double? fraction = ready
            ? 1.0
            : (expected > 0 ? (completed / expected).clamp(0.0, 1.0) : null);
        final tickerText = _currentStageText(
          ready: ready,
          stage: refresh.importStage,
          completed: completed,
          expected: expected,
        );
        final remaining = _remainingLabel(refresh, ready);
        final countLabel = ready
            ? (remaining.isNotEmpty ? 'Done · $remaining' : 'Done')
            : (expected > 0
                ? (remaining.isNotEmpty
                    ? '$completed/$expected · $remaining'
                    : '$completed/$expected')
                : (remaining.isNotEmpty ? remaining : 'Live'));

        return AnimatedSize(
          duration:
              reduceMotion ? Duration.zero : const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: visible
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: AnimatedContainer(
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 240),
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: isDark
                            ? [
                                const Color(0xFF0A0614),
                                Color.alphaBlend(
                                  accent.withValues(alpha: 0.14),
                                  const Color(0xFF120B24),
                                ),
                                const Color(0xFF0D0819),
                              ]
                            : [
                                Color.alphaBlend(
                                  accent.withValues(alpha: 0.08),
                                  cs.surfaceContainerHigh,
                                ),
                                Color.alphaBlend(
                                  secondary.withValues(alpha: 0.06),
                                  cs.surfaceContainer,
                                ),
                              ],
                      ),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: accent.withValues(alpha: isDark ? 0.36 : 0.28),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: isDark ? 0.18 : 0.10),
                          blurRadius: 16,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final showFullTicker = constraints.maxWidth >= 560;
                        return Row(
                          children: [
                            Tooltip(
                              message: 'Your Statement',
                              child: _GlowingDocIcon(
                                primary: accent,
                                secondary: secondary,
                                active: active && !ready,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox(
                                    height: 33,
                                    width: double.infinity,
                                    child: AnimatedBuilder(
                                      animation: _flight,
                                      builder: (context, _) {
                                        final t =
                                            reduceMotion ? 0.5 : _flight.value;
                                        return CustomPaint(
                                          painter: _BirdFlightPainter(
                                            progress: t,
                                            primary: accent,
                                            accent: secondary,
                                            ready: ready,
                                            reduceMotion: reduceMotion,
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  _NeonProgressBar(
                                    animation: _flight,
                                    fraction: fraction,
                                    primary: accent,
                                    accent: secondary,
                                    isDark: isDark,
                                    reduceMotion: reduceMotion,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            AnimatedBuilder(
                              animation: _flight,
                              builder: (context, child) {
                                final pulse = !ready &&
                                        !reduceMotion &&
                                        _flight.value > 0.82
                                    ? 1.0 +
                                        math.sin((_flight.value - 0.82) /
                                                0.18 *
                                                math.pi) *
                                            0.09
                                    : 1.0;
                                return Transform.scale(
                                  scale: pulse,
                                  child: child,
                                );
                              },
                              child: Tooltip(
                                message: 'Asrax Database',
                                child: _GlowingDbIcon(
                                  primary: accent,
                                  secondary: secondary,
                                  ready: ready,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            _LiveStageTicker(
                              text: tickerText,
                              countLabel: countLabel,
                              accent: accent,
                              secondary: secondary,
                              ready: ready,
                              isDark: isDark,
                              showFullTicker: showFullTicker,
                              reduceMotion: reduceMotion,
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        );
      },
    );
  }
}

class _GlowingDocIcon extends StatelessWidget {
  const _GlowingDocIcon({
    required this.primary,
    required this.secondary,
    required this.active,
  });

  final Color primary;
  final Color secondary;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 34,
      height: 34,
      child: CustomPaint(
        painter: _DocIconPainter(
          primary: primary,
          secondary: secondary,
          active: active,
        ),
      ),
    );
  }
}

class _DocIconPainter extends CustomPainter {
  _DocIconPainter({
    required this.primary,
    required this.secondary,
    required this.active,
  });

  final Color primary;
  final Color secondary;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    // Soft violet ambient glow
    canvas.drawCircle(
      Offset(cx, cy),
      15,
      Paint()
        ..color = primary.withValues(alpha: 0.28)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    // Angled neon orbital ring around document (Image 2 style)
    canvas.save();
    canvas.translate(cx, cy + 2);
    canvas.rotate(-0.24);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 32, height: 11),
      Paint()
        ..shader = LinearGradient(
          colors: [
            secondary.withValues(alpha: 0.9),
            primary.withValues(alpha: 0.25),
            Colors.white.withValues(alpha: 0.85),
          ],
        ).createShader(const Rect.fromLTWH(-16, -6, 32, 12))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    canvas.restore();

    // Glowing document sheet with folded corner
    final docRect = Rect.fromCenter(
      center: Offset(cx, cy),
      width: 17,
      height: 22,
    );
    final docPath = Path()
      ..moveTo(docRect.left, docRect.top + 3)
      ..quadraticBezierTo(docRect.left, docRect.top, docRect.left + 3, docRect.top)
      ..lineTo(docRect.right - 5, docRect.top)
      ..lineTo(docRect.right, docRect.top + 5)
      ..lineTo(docRect.right, docRect.bottom - 3)
      ..quadraticBezierTo(
          docRect.right, docRect.bottom, docRect.right - 3, docRect.bottom)
      ..lineTo(docRect.left + 3, docRect.bottom)
      ..quadraticBezierTo(
          docRect.left, docRect.bottom, docRect.left, docRect.bottom - 3)
      ..close();

    canvas.drawPath(
      docPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(primary, Colors.white, 0.35)!.withValues(alpha: 0.92),
            primary.withValues(alpha: 0.78),
          ],
        ).createShader(docRect),
    );
    canvas.drawPath(
      docPath,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9,
    );

    // Folded corner triangle
    final fold = Path()
      ..moveTo(docRect.right - 5, docRect.top)
      ..lineTo(docRect.right - 5, docRect.top + 5)
      ..lineTo(docRect.right, docRect.top + 5)
      ..close();
    canvas.drawPath(fold, Paint()..color = Colors.white.withValues(alpha: 0.55));

    // Crisp white text lines inside document
    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.92)
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(docRect.left + 3.5, docRect.top + 8.5),
      Offset(docRect.right - 4.0, docRect.top + 8.5),
      linePaint,
    );
    canvas.drawLine(
      Offset(docRect.left + 3.5, docRect.top + 12.5),
      Offset(docRect.right - 3.5, docRect.top + 12.5),
      linePaint,
    );
    canvas.drawLine(
      Offset(docRect.left + 3.5, docRect.top + 16.5),
      Offset(docRect.right - 6.0, docRect.top + 16.5),
      linePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _DocIconPainter oldDelegate) =>
      oldDelegate.primary != primary ||
      oldDelegate.secondary != secondary ||
      oldDelegate.active != active;
}

class _GlowingDbIcon extends StatelessWidget {
  const _GlowingDbIcon({
    required this.primary,
    required this.secondary,
    required this.ready,
  });

  final Color primary;
  final Color secondary;
  final bool ready;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 34,
      height: 34,
      child: CustomPaint(
        painter: _DbIconPainter(
          primary: primary,
          secondary: secondary,
          ready: ready,
        ),
      ),
    );
  }
}

class _DbIconPainter extends CustomPainter {
  _DbIconPainter({
    required this.primary,
    required this.secondary,
    required this.ready,
  });

  final Color primary;
  final Color secondary;
  final bool ready;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    // Glowing radial floor pad under the DB stack (Image 2 style)
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy + 10), width: 32, height: 10),
      Paint()
        ..color = primary.withValues(alpha: 0.42)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy + 10), width: 26, height: 7),
      Paint()
        ..color = secondary.withValues(alpha: 0.48)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // 3-tier glowing cylinder database stack
    const w = 18.0;
    const h = 19.0;
    final left = cx - w / 2;
    final top = cy - h / 2 - 1;
    final bodyRect = Rect.fromLTWH(left, top + 3, w, h - 3);

    canvas.drawRRect(
      RRect.fromRectAndRadius(bodyRect, const Radius.circular(3.5)),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            primary.withValues(alpha: 0.30),
            secondary.withValues(alpha: 0.16),
          ],
        ).createShader(bodyRect),
    );

    final stroke = Paint()
      ..color = Colors.white.withValues(alpha: 0.90)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25;

    // Top cap ellipse
    canvas.drawOval(Rect.fromLTWH(left, top, w, 6), stroke);
    // Side walls
    canvas.drawLine(
        Offset(left, top + 3), Offset(left, top + h - 3), stroke);
    canvas.drawLine(
        Offset(left + w, top + 3), Offset(left + w, top + h - 3), stroke);
    // Middle & bottom curved rings
    for (final dy in [8.5, 13.5, h - 3.0]) {
      final arcRect = Rect.fromLTWH(left, top + dy - 3, w, 6);
      canvas.drawArc(arcRect, 0, math.pi, false, stroke);
    }

    if (ready) {
      canvas.drawCircle(
        Offset(cx + 9, cy - 9),
        5,
        Paint()..color = const Color(0xFF22C55E),
      );
      final check = Path()
        ..moveTo(cx + 6.8, cy - 9)
        ..lineTo(cx + 8.4, cy - 7.3)
        ..lineTo(cx + 11.4, cy - 10.7);
      canvas.drawPath(
        check,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DbIconPainter oldDelegate) =>
      oldDelegate.primary != primary ||
      oldDelegate.secondary != secondary ||
      oldDelegate.ready != ready;
}

class _LiveStageTicker extends StatelessWidget {
  const _LiveStageTicker({
    required this.text,
    required this.countLabel,
    required this.accent,
    required this.secondary,
    required this.ready,
    required this.isDark,
    required this.showFullTicker,
    required this.reduceMotion,
  });

  final String text;
  final String countLabel;
  final Color accent;
  final Color secondary;
  final bool ready;
  final bool isDark;
  final bool showFullTicker;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            accent.withValues(alpha: 0.24),
            secondary.withValues(alpha: 0.16),
          ],
        ),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: accent.withValues(alpha: 0.38)),
      ),
      child: Text(
        countLabel,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: isDark ? Colors.white : cs.onSurface,
          letterSpacing: 0.2,
        ),
      ),
    );

    if (!showFullTicker) {
      return Tooltip(message: text, child: badge);
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 162, minWidth: 120),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: ready ? const Color(0xFF22C55E) : secondary,
                  boxShadow: [
                    BoxShadow(
                      color: (ready ? const Color(0xFF22C55E) : secondary)
                          .withValues(alpha: 0.7),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 7),
              Flexible(
                child: AnimatedSwitcher(
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 280),
                  transitionBuilder: (child, anim) {
                    return FadeTransition(
                      opacity: anim,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 0.35),
                          end: Offset.zero,
                        ).animate(anim),
                        child: child,
                      ),
                    );
                  },
                  child: Align(
                    key: ValueKey(text),
                    alignment: Alignment.centerLeft,
                    child: Text(
                      text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.90)
                            : cs.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        badge,
      ],
    );
  }
}

class _BirdFlightPainter extends CustomPainter {
  _BirdFlightPainter({
    required this.progress,
    required this.primary,
    required this.accent,
    required this.ready,
    required this.reduceMotion,
  });

  final double progress;
  final Color primary;
  final Color accent;
  final bool ready;
  final bool reduceMotion;

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height * 0.56;
    const pad = 20.0;
    final usableW = (size.width - pad * 2).clamp(24.0, size.width);

    // Subtle curved aurora arc + twinkling stardust dots (Image 2 style)
    final arcPath = Path()
      ..moveTo(8, midY + 4)
      ..quadraticBezierTo(size.width * 0.5, midY - 12, size.width - 8, midY + 4);
    canvas.drawPath(
      arcPath,
      Paint()
        ..shader = LinearGradient(
          colors: [
            primary.withValues(alpha: 0.04),
            accent.withValues(alpha: 0.24),
            primary.withValues(alpha: 0.04),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    if (!ready) {
      for (var i = 1; i <= 7; i++) {
        final st = i / 8.0;
        final sx = 8 + (size.width - 16) * st;
        final sy = midY + 4 - math.sin(st * math.pi) * 10.0;
        final twinkle =
            0.25 + 0.55 * (0.5 + 0.5 * math.sin((progress * 2 * math.pi) + i));
        canvas.drawCircle(
          Offset(sx, sy),
          i.isEven ? 1.15 : 0.85,
          Paint()..color = Colors.white.withValues(alpha: twinkle * 0.65),
        );
      }
    }

    if (ready) return;

    final easeT = Curves.easeInOutCubic.transform(progress);
    final birdX = pad + usableW * easeT;
    final arcY = reduceMotion ? 0.0 : -math.sin(easeT * math.pi) * 8.0;
    final bobY = reduceMotion ? 0.0 : math.sin(progress * math.pi * 6) * 1.4;
    final birdY = midY + arcY + bobY;

    // Soft stardust trail behind the flying bird
    if (!reduceMotion) {
      for (var i = 1; i <= 4; i++) {
        final trailX = birdX - (12.0 + i * 9.5);
        if (trailX < 4) continue;
        final trailY = birdY + (i * 0.7);
        canvas.drawCircle(
          Offset(trailX, trailY),
          (2.2 - i * 0.36).clamp(0.7, 2.5),
          Paint()
            ..color = accent.withValues(alpha: (0.55 - i * 0.11).clamp(0.0, 1.0)),
        );
      }
    }

    canvas.save();
    canvas.translate(birdX, birdY);
    canvas.scale(0.84);
    if (!reduceMotion) {
      canvas.rotate(math.cos(easeT * math.pi) * -0.10);
    }

    // Radiant aura behind the bird
    canvas.drawCircle(
      Offset.zero,
      17,
      Paint()
        ..color = accent.withValues(alpha: 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    final flap = reduceMotion ? 0.55 : math.sin(progress * math.pi * 10);
    final backFlap =
        reduceMotion ? 0.45 : math.sin(progress * math.pi * 10 - 0.55);
    final wingTipY = -3.0 - flap * 14.5;
    final backTipY = -3.0 - backFlap * 12.0;

    // Back wing (staggered phase for 3D flapping depth)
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
        ..color = Color.lerp(primary, Colors.white, 0.22)!.withValues(alpha: 0.82),
    );

    // Forked swallow/dove tail
    final tail = Path()
      ..moveTo(-9, 1)
      ..lineTo(-19, -3.5)
      ..lineTo(-15.5, 1.5)
      ..lineTo(-19.5, 5.5)
      ..lineTo(-8.5, 4.0)
      ..close();
    canvas.drawPath(
      tail,
      Paint()..color = Color.lerp(primary, accent, 0.45)!,
    );

    // Luminous white-to-violet bird body & rounded head
    final bodyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white,
          Color.lerp(primary, Colors.white, 0.42)!,
          accent,
        ],
      ).createShader(const Rect.fromLTWH(-14, -10, 28, 20));
    final body = Path()
      ..moveTo(-10, 2)
      ..cubicTo(-6, -5, 1, -6, 6, -4.5)
      ..cubicTo(8.5, -8.5, 13.5, -8.0, 14.5, -3.5)
      ..cubicTo(14.5, 1.5, 10.5, 5.5, 2.0, 6.2)
      ..cubicTo(-4.0, 6.5, -8.5, 4.8, -10, 2)
      ..close();
    canvas.drawPath(body, bodyPaint);

    // Bright eye
    canvas.drawCircle(
        const Offset(11.6, -4.8), 1.25, Paint()..color = Colors.white);
    canvas.drawCircle(const Offset(11.9, -4.8), 0.65,
        Paint()..color = const Color(0xFF0F172A));

    // Foreground sweeping wing with full upstroke & downstroke flap
    final wingTop = math.min(-3.0, wingTipY);
    final wingBottom = math.max(3.0, wingTipY);
    final wingPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white,
          Color.lerp(primary, Colors.white, 0.48)!,
        ],
      ).createShader(Rect.fromLTRB(-18, wingTop, 4, wingBottom));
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

    // Golden beak + compact glowing mini-doc
    final beak = Path()
      ..moveTo(14.2, -4.8)
      ..lineTo(19.0, -3.2)
      ..lineTo(14.2, -1.8)
      ..close();
    canvas.drawPath(beak, Paint()..color = const Color(0xFFFBBF24));

    final docRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(17.2, -3.2, 7.8, 9.6),
      const Radius.circular(1.8),
    );
    canvas.drawRRect(
      docRect,
      Paint()..color = Colors.white.withValues(alpha: 0.96),
    );
    canvas.drawRRect(
      docRect,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9,
    );
    final linePaint = Paint()
      ..color = primary.withValues(alpha: 0.85)
      ..strokeWidth = 0.85;
    canvas.drawLine(
        const Offset(18.8, -0.6), const Offset(23.2, -0.6), linePaint);
    canvas.drawLine(
        const Offset(18.8, 1.6), const Offset(23.2, 1.6), linePaint);
    canvas.drawLine(
        const Offset(18.8, 3.8), const Offset(21.8, 3.8), linePaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BirdFlightPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.ready != ready ||
      oldDelegate.primary != primary;
}

class _NeonProgressBar extends StatelessWidget {
  const _NeonProgressBar({
    required this.animation,
    required this.fraction,
    required this.primary,
    required this.accent,
    required this.isDark,
    required this.reduceMotion,
  });

  final Animation<double> animation;
  final double? fraction;
  final Color primary;
  final Color accent;
  final bool isDark;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 4.5,
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.12)
            : primary.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(999),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxW = constraints.maxWidth;
          if (fraction != null) {
            final targetW = (maxW * fraction!).clamp(8.0, maxW);
            return Align(
              alignment: Alignment.centerLeft,
              child: AnimatedContainer(
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 350),
                curve: Curves.easeOutCubic,
                width: targetW,
                height: 4.5,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  gradient: LinearGradient(
                    colors: [
                      primary,
                      accent,
                      Colors.white.withValues(alpha: 0.95),
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.72),
                      blurRadius: 10,
                    ),
                  ],
                ),
              ),
            );
          }

          if (reduceMotion) {
            return Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: maxW * 0.45,
                height: 4.5,
                decoration: BoxDecoration(
                  color: primary,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            );
          }

          return AnimatedBuilder(
            animation: animation,
            builder: (context, _) {
              final barW = (maxW * 0.36).clamp(36.0, maxW);
              final travel = maxW - barW;
              final left = travel * Curves.easeInOut.transform(animation.value);
              return Stack(
                children: [
                  Positioned(
                    left: left,
                    top: 0,
                    bottom: 0,
                    width: barW,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        gradient: LinearGradient(
                          colors: [
                            primary.withValues(alpha: 0.55),
                            accent,
                            Colors.white.withValues(alpha: 0.95),
                            accent,
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: accent.withValues(alpha: 0.75),
                            blurRadius: 10,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

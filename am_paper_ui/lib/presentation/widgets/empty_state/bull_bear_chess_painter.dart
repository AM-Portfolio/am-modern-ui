import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Color palette injected from theme tokens so the painter uses zero raw colors.
class BullBearChessPalette {
  const BullBearChessPalette({
    required this.bullPrimary,
    required this.bullDark,
    required this.bullAccent,
    required this.bearPrimary,
    required this.bearDark,
    required this.bearAccent,
    required this.boardLight,
    required this.boardDark,
    required this.boardBorder,
    required this.tableColor,
    required this.pieceWhite,
    required this.pieceWhiteStroke,
    required this.pieceBlack,
    required this.pieceBlackStroke,
    required this.eyeColor,
    required this.shadowColor,
    required this.dotColor,
  });

  final Color bullPrimary;
  final Color bullDark;
  final Color bullAccent;
  final Color bearPrimary;
  final Color bearDark;
  final Color bearAccent;
  final Color boardLight;
  final Color boardDark;
  final Color boardBorder;
  final Color tableColor;
  final Color pieceWhite;
  final Color pieceWhiteStroke;
  final Color pieceBlack;
  final Color pieceBlackStroke;
  final Color eyeColor;
  final Color shadowColor;
  final Color dotColor;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BullBearChessPalette &&
        other.bullPrimary == bullPrimary &&
        other.bullDark == bullDark &&
        other.bullAccent == bullAccent &&
        other.bearPrimary == bearPrimary &&
        other.bearDark == bearDark &&
        other.bearAccent == bearAccent &&
        other.boardLight == boardLight &&
        other.boardDark == boardDark &&
        other.boardBorder == boardBorder &&
        other.tableColor == tableColor &&
        other.pieceWhite == pieceWhite &&
        other.pieceWhiteStroke == pieceWhiteStroke &&
        other.pieceBlack == pieceBlack &&
        other.pieceBlackStroke == pieceBlackStroke &&
        other.eyeColor == eyeColor &&
        other.shadowColor == shadowColor &&
        other.dotColor == dotColor;
  }

  @override
  int get hashCode => Object.hashAll([
        bullPrimary,
        bullDark,
        bullAccent,
        bearPrimary,
        bearDark,
        bearAccent,
        boardLight,
        boardDark,
        boardBorder,
        tableColor,
        pieceWhite,
        pieceWhiteStroke,
        pieceBlack,
        pieceBlackStroke,
        eyeColor,
        shadowColor,
        dotColor,
      ]);
}

/// Minimal flat 2D vector-style cartoon illustration of a green Bull and a
/// reddish Bear playing chess on an 8-second continuous animation loop:
///
/// - 0.0–1.5s: thinking / idle breathing + blinking
/// - 1.5–3.0s: bull extends arm & moves a white chess piece
/// - 3.0–4.0s: bull returns to rest; bear reacts
/// - 4.0–5.5s: bear thinks (thinking dots above bear)
/// - 5.5–7.0s: bear extends arm & moves a black chess piece
/// - 7.0–8.0s: both return to rest, smooth unobtrusive loop reset
class BullBearChessPainter extends CustomPainter {
  BullBearChessPainter({
    required this.animation,
    required this.palette,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final BullBearChessPalette palette;

  static const double _cycleSeconds = 8.0;

  @override
  void paint(Canvas canvas, Size size) {
    final tSec = (animation.value % 1.0) * _cycleSeconds;

    // Gentle continuous breathing
    final bullBreath = math.sin(tSec * (2 * math.pi / 4.0)) * 0.012;
    final bearBreath =
        math.sin((tSec + 1.2) * (2 * math.pi / 4.0)) * 0.012;

    // Blinking windows
    final bullBlink = _isBlink(tSec, 0.7, 0.16) || _isBlink(tSec, 6.2, 0.15);
    final bearBlink = _isBlink(tSec, 1.1, 0.16) || _isBlink(tSec, 4.7, 0.16);

    // Phase timeline (0..1 eased values)
    final bullArmExtend = _phasePulse(tSec, 1.5, 2.2, 2.7, 3.6);
    final bullPieceProgress = _smoothRange(tSec, 1.9, 2.8);
    final bearReact = _phasePulse(tSec, 3.0, 3.35, 3.65, 4.0);
    final bearThinkProgress = _phasePulse(tSec, 4.0, 4.3, 5.2, 5.5);
    final bearArmExtend = _phasePulse(tSec, 5.5, 6.2, 6.7, 7.6);
    final bearPieceProgress = _smoothRange(tSec, 5.9, 6.8);

    // Smooth reset of moved pieces during 7.4–8.0s so the loop resets gently
    final resetFade = _smoothRange(tSec, 7.4, 8.0);
    final effectiveWhiteMove = bullPieceProgress * (1.0 - resetFade);
    final effectiveBlackMove = bearPieceProgress * (1.0 - resetFade);

    drawGroundShadow(canvas, size);
    drawBull(
      canvas,
      size,
      breathOffset: bullBreath,
      blink: bullBlink,
      armExtend: bullArmExtend,
    );
    drawBear(
      canvas,
      size,
      breathOffset: bearBreath,
      reactTilt: bearReact,
      blink: bearBlink,
      armExtend: bearArmExtend,
    );
    drawChessBoard(canvas, size);
    drawChessPieces(
      canvas,
      size,
      whiteMoveProgress: effectiveWhiteMove,
      blackMoveProgress: effectiveBlackMove,
    );
    drawBullArm(canvas, size, breathOffset: bullBreath, extend: bullArmExtend);
    drawBearArm(
      canvas,
      size,
      breathOffset: bearBreath,
      reactTilt: bearReact,
      extend: bearArmExtend,
    );
    if (bearThinkProgress > 0.01) {
      drawThinkingDots(canvas, size, tSec: tSec, opacity: bearThinkProgress);
    }
  }

  /// Soft elliptical ground shadow beneath characters and table.
  void drawGroundShadow(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = palette.shadowColor
      ..style = PaintingStyle.fill;

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.50, h * 0.87),
        width: w * 0.80,
        height: h * 0.09,
      ),
      paint,
    );
  }

  /// Draws the green Bull body and delegates head to [drawBullHead].
  void drawBull(
    Canvas canvas,
    Size size, {
    required double breathOffset,
    required bool blink,
    required double armExtend,
  }) {
    final w = size.width;
    final h = size.height;
    final dy = breathOffset * h;

    // Seat / stool
    final stoolPaint = Paint()..color = palette.boardDark;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.08, h * 0.72, w * 0.19, h * 0.13),
        Radius.circular(w * 0.025),
      ),
      stoolPaint,
    );

    // Torso
    final bodyPaint = Paint()..color = palette.bullPrimary;
    final bodyPath = Path()
      ..moveTo(w * 0.10, h * 0.73)
      ..quadraticBezierTo(w * 0.07, h * 0.52 + dy, w * 0.16, h * 0.45 + dy)
      ..quadraticBezierTo(w * 0.25, h * 0.44 + dy, w * 0.28, h * 0.55 + dy)
      ..lineTo(w * 0.27, h * 0.73)
      ..close();
    canvas.drawPath(bodyPath, bodyPaint);

    // Subtle chest highlight
    final chestPaint = Paint()..color = palette.bullAccent.withValues(alpha: 0.28);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.22, h * 0.59 + dy),
        width: w * 0.09,
        height: h * 0.14,
      ),
      chestPaint,
    );

    // Slight forward lean when extending arm
    canvas.save();
    final pivot = Offset(w * 0.20, h * 0.45 + dy);
    canvas.translate(pivot.dx, pivot.dy);
    canvas.rotate(armExtend * 0.08);
    canvas.translate(-pivot.dx, -pivot.dy);
    drawBullHead(canvas, size, breathOffset: breathOffset, blink: blink);
    canvas.restore();
  }

  /// Draws the Bull's head, horns, snout, nose ring, and eye.
  void drawBullHead(
    Canvas canvas,
    Size size, {
    required double breathOffset,
    required bool blink,
  }) {
    final w = size.width;
    final h = size.height;
    final dy = breathOffset * h;

    // Horn (curved upward)
    final hornPaint = Paint()
      ..color = palette.bullAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.022
      ..strokeCap = StrokeCap.round;
    final hornPath = Path()
      ..moveTo(w * 0.16, h * 0.30 + dy)
      ..quadraticBezierTo(w * 0.12, h * 0.20 + dy, w * 0.20, h * 0.17 + dy);
    canvas.drawPath(hornPath, hornPaint);

    // Ear
    final earPaint = Paint()..color = palette.bullDark;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.14, h * 0.34 + dy),
        width: w * 0.055,
        height: h * 0.05,
      ),
      earPaint,
    );

    // Head base
    final headPaint = Paint()..color = palette.bullPrimary;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.13, h * 0.27 + dy, w * 0.145, h * 0.20),
        Radius.circular(w * 0.045),
      ),
      headPaint,
    );

    // Snout
    final snoutPaint = Paint()..color = palette.bullDark;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.21, h * 0.36 + dy, w * 0.09, h * 0.10),
        Radius.circular(w * 0.03),
      ),
      snoutPaint,
    );

    // Nose ring
    final ringPaint = Paint()
      ..color = palette.bullAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.009;
    canvas.drawCircle(Offset(w * 0.285, h * 0.445 + dy), w * 0.016, ringPaint);

    // Eye
    _drawEye(
      canvas,
      center: Offset(w * 0.225, h * 0.34 + dy),
      radius: w * 0.012,
      blink: blink,
    );
  }

  /// Draws the Bull's animated arm reaching toward the chessboard.
  void drawBullArm(
    Canvas canvas,
    Size size, {
    required double breathOffset,
    required double extend,
  }) {
    final w = size.width;
    final h = size.height;
    final dy = breathOffset * h;

    final shoulder = Offset(w * 0.23, h * 0.54 + dy);
    final restHand = Offset(w * 0.31, h * 0.65 + dy * 0.4);
    final reachHand = Offset(w * 0.44, h * 0.57);
    final hand = Offset.lerp(restHand, reachHand, extend)!;
    final elbow = Offset(
      (shoulder.dx + hand.dx) * 0.5 - w * 0.02,
      math.max(shoulder.dy, hand.dy) + h * 0.06 * (1.0 - extend * 0.6),
    );

    final armPaint = Paint()
      ..color = palette.bullDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.036
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final armPath = Path()
      ..moveTo(shoulder.dx, shoulder.dy)
      ..quadraticBezierTo(elbow.dx, elbow.dy, hand.dx, hand.dy);
    canvas.drawPath(armPath, armPaint);

    // Hoof
    canvas.drawCircle(hand, w * 0.020, Paint()..color = palette.bullAccent);
  }

  /// Draws the reddish Bear body and delegates head to [drawBearHead].
  void drawBear(
    Canvas canvas,
    Size size, {
    required double breathOffset,
    required double reactTilt,
    required bool blink,
    required double armExtend,
  }) {
    final w = size.width;
    final h = size.height;
    final dy = breathOffset * h;

    // Seat / stool
    final stoolPaint = Paint()..color = palette.boardDark;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.73, h * 0.72, w * 0.19, h * 0.13),
        Radius.circular(w * 0.025),
      ),
      stoolPaint,
    );

    // Torso
    final bodyPaint = Paint()..color = palette.bearPrimary;
    final bodyPath = Path()
      ..moveTo(w * 0.90, h * 0.73)
      ..quadraticBezierTo(w * 0.93, h * 0.52 + dy, w * 0.84, h * 0.45 + dy)
      ..quadraticBezierTo(w * 0.75, h * 0.44 + dy, w * 0.72, h * 0.55 + dy)
      ..lineTo(w * 0.73, h * 0.73)
      ..close();
    canvas.drawPath(bodyPath, bodyPaint);

    // Subtle chest highlight
    final chestPaint = Paint()..color = palette.bearAccent.withValues(alpha: 0.25);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.78, h * 0.59 + dy),
        width: w * 0.09,
        height: h * 0.14,
      ),
      chestPaint,
    );

    // Slight tilt when reacting or extending arm
    canvas.save();
    final pivot = Offset(w * 0.80, h * 0.45 + dy);
    canvas.translate(pivot.dx, pivot.dy);
    canvas.rotate(reactTilt * 0.07 - armExtend * 0.08);
    canvas.translate(-pivot.dx, -pivot.dy);
    drawBearHead(canvas, size, breathOffset: breathOffset, blink: blink);
    canvas.restore();
  }

  /// Draws the Bear's head, round ears, muzzle, nose, and eye.
  void drawBearHead(
    Canvas canvas,
    Size size, {
    required double breathOffset,
    required bool blink,
  }) {
    final w = size.width;
    final h = size.height;
    final dy = breathOffset * h;

    // Round ear
    final earPaint = Paint()..color = palette.bearDark;
    canvas.drawCircle(Offset(w * 0.84, h * 0.25 + dy), w * 0.032, earPaint);
    canvas.drawCircle(
      Offset(w * 0.84, h * 0.25 + dy),
      w * 0.017,
      Paint()..color = palette.bearAccent.withValues(alpha: 0.5),
    );

    // Head base
    final headPaint = Paint()..color = palette.bearPrimary;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.725, h * 0.26 + dy, w * 0.145, h * 0.21),
        Radius.circular(w * 0.05),
      ),
      headPaint,
    );

    // Muzzle
    final muzzlePaint = Paint()..color = palette.bearAccent.withValues(alpha: 0.85);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.735, h * 0.40 + dy),
        width: w * 0.085,
        height: h * 0.085,
      ),
      muzzlePaint,
    );

    // Nose
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.708, h * 0.382 + dy),
        width: w * 0.025,
        height: h * 0.022,
      ),
      Paint()..color = palette.eyeColor,
    );

    // Eye
    _drawEye(
      canvas,
      center: Offset(w * 0.775, h * 0.34 + dy),
      radius: w * 0.012,
      blink: blink,
    );
  }

  /// Draws the Bear's animated arm reaching toward the chessboard.
  void drawBearArm(
    Canvas canvas,
    Size size, {
    required double breathOffset,
    required double reactTilt,
    required double extend,
  }) {
    final w = size.width;
    final h = size.height;
    final dy = breathOffset * h;

    final shoulder = Offset(w * 0.77, h * 0.54 + dy);
    final restHand = Offset(w * 0.69, h * 0.65 + dy * 0.4 - reactTilt * h * 0.02);
    final reachHand = Offset(w * 0.56, h * 0.57);
    final hand = Offset.lerp(restHand, reachHand, extend)!;
    final elbow = Offset(
      (shoulder.dx + hand.dx) * 0.5 + w * 0.02,
      math.max(shoulder.dy, hand.dy) + h * 0.06 * (1.0 - extend * 0.6),
    );

    final armPaint = Paint()
      ..color = palette.bearDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.036
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final armPath = Path()
      ..moveTo(shoulder.dx, shoulder.dy)
      ..quadraticBezierTo(elbow.dx, elbow.dy, hand.dx, hand.dy);
    canvas.drawPath(armPath, armPaint);

    // Paw
    canvas.drawCircle(hand, w * 0.021, Paint()..color = palette.bearAccent);
  }

  /// Draws the small table and checkered chessboard between Bull and Bear.
  void drawChessBoard(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Table legs
    final legPaint = Paint()..color = palette.tableColor;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.34, h * 0.68, w * 0.03, h * 0.17),
        Radius.circular(w * 0.01),
      ),
      legPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.63, h * 0.68, w * 0.03, h * 0.17),
        Radius.circular(w * 0.01),
      ),
      legPaint,
    );

    // Board base / thickness
    final boardRect = Rect.fromLTWH(w * 0.30, h * 0.64, w * 0.40, h * 0.055);
    canvas.drawRRect(
      RRect.fromRectAndRadius(boardRect, Radius.circular(w * 0.012)),
      Paint()..color = palette.boardBorder,
    );

    // 6-column flat top checkered strip representing the board
    const cols = 6;
    final cellW = (boardRect.width - w * 0.02) / cols;
    final startX = boardRect.left + w * 0.01;
    final topY = boardRect.top + h * 0.008;
    final cellH = h * 0.032;

    for (var i = 0; i < cols; i++) {
      final isLight = i.isEven;
      canvas.drawRect(
        Rect.fromLTWH(startX + i * cellW, topY, cellW, cellH),
        Paint()..color = isLight ? palette.boardLight : palette.boardDark,
      );
    }
  }

  /// Draws recognizable white (Bull) and black (Bear) chess pieces on the board.
  void drawChessPieces(
    Canvas canvas,
    Size size, {
    required double whiteMoveProgress,
    required double blackMoveProgress,
  }) {
    final w = size.width;
    final h = size.height;
    final baseY = h * 0.648;

    // White King (left)
    _drawChessPiece(
      canvas,
      base: Offset(w * 0.34, baseY),
      scale: w * 0.010,
      heightFactor: 6.2,
      fill: palette.pieceWhite,
      stroke: palette.pieceWhiteStroke,
      isKing: true,
    );

    // White Pawn (moves forward during bull turn)
    final whiteArc = math.sin(whiteMoveProgress * math.pi) * h * 0.055;
    final whiteX = w * (0.41 + whiteMoveProgress * 0.07);
    _drawChessPiece(
      canvas,
      base: Offset(whiteX, baseY - whiteArc),
      scale: w * 0.009,
      heightFactor: 4.0,
      fill: palette.pieceWhite,
      stroke: palette.pieceWhiteStroke,
      isKing: false,
    );

    // Black Pawn (moves forward during bear turn)
    final blackArc = math.sin(blackMoveProgress * math.pi) * h * 0.055;
    final blackX = w * (0.59 - blackMoveProgress * 0.07);
    _drawChessPiece(
      canvas,
      base: Offset(blackX, baseY - blackArc),
      scale: w * 0.009,
      heightFactor: 4.0,
      fill: palette.pieceBlack,
      stroke: palette.pieceBlackStroke,
      isKing: false,
    );

    // Black King (right)
    _drawChessPiece(
      canvas,
      base: Offset(w * 0.66, baseY),
      scale: w * 0.010,
      heightFactor: 6.2,
      fill: palette.pieceBlack,
      stroke: palette.pieceBlackStroke,
      isKing: true,
    );
  }

  /// Draws animated thinking dots floating above the Bear during 4–5.5s.
  void drawThinkingDots(
    Canvas canvas,
    Size size, {
    required double tSec,
    required double opacity,
  }) {
    final w = size.width;
    final h = size.height;
    final dotColor = palette.dotColor;

    for (var i = 0; i < 3; i++) {
      final wave = math.sin((tSec * 5.0) - i * 0.85);
      final lift = (wave * 0.5 + 0.5) * h * 0.025;
      final alpha = (0.35 + (wave * 0.5 + 0.5) * 0.65) * opacity;
      final radius = w * (0.010 + i * 0.003);
      final center = Offset(w * (0.71 + i * 0.042), h * 0.16 - lift - i * h * 0.015);
      canvas.drawCircle(
        center,
        radius,
        Paint()..color = dotColor.withValues(alpha: alpha),
      );
    }
  }

  void _drawEye(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required bool blink,
  }) {
    final paint = Paint()..color = palette.eyeColor;
    if (blink) {
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * 0.65
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(center.dx - radius, center.dy),
        Offset(center.dx + radius, center.dy),
        paint,
      );
    } else {
      canvas.drawCircle(center, radius, paint);
    }
  }

  void _drawChessPiece(
    Canvas canvas, {
    required Offset base,
    required double scale,
    required double heightFactor,
    required Color fill,
    required Color stroke,
    required bool isKing,
  }) {
    final topY = base.dy - scale * heightFactor;
    final fillPaint = Paint()..color = fill;
    final strokePaint = Paint()
      ..color = stroke
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, scale * 0.35)
      ..strokeJoin = StrokeJoin.round;

    // Pedestal base + body trapezoid
    final body = Path()
      ..moveTo(base.dx - scale * 1.9, base.dy)
      ..lineTo(base.dx + scale * 1.9, base.dy)
      ..lineTo(base.dx + scale * 1.1, topY + scale * 1.5)
      ..lineTo(base.dx - scale * 1.1, topY + scale * 1.5)
      ..close();
    canvas.drawPath(body, fillPaint);
    canvas.drawPath(body, strokePaint);

    // Head knob
    canvas.drawCircle(
      Offset(base.dx, topY + scale * 0.9),
      scale * (isKing ? 1.15 : 1.05),
      fillPaint,
    );
    canvas.drawCircle(
      Offset(base.dx, topY + scale * 0.9),
      scale * (isKing ? 1.15 : 1.05),
      strokePaint,
    );

    // Small cross crown for King
    if (isKing) {
      final crossPaint = Paint()
        ..color = stroke
        ..strokeWidth = math.max(1.0, scale * 0.45)
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(base.dx, topY - scale * 1.4),
        Offset(base.dx, topY - scale * 0.1),
        crossPaint,
      );
      canvas.drawLine(
        Offset(base.dx - scale * 0.65, topY - scale * 0.8),
        Offset(base.dx + scale * 0.65, topY - scale * 0.8),
        crossPaint,
      );
    }
  }

  static bool _isBlink(double t, double start, double duration) {
    return t >= start && t <= start + duration;
  }

  static double _smoothRange(double t, double start, double end) {
    if (t <= start) return 0.0;
    if (t >= end) return 1.0;
    final u = (t - start) / (end - start);
    return Curves.easeInOut.transform(u);
  }

  static double _phasePulse(
    double t,
    double riseStart,
    double riseEnd,
    double fallStart,
    double fallEnd,
  ) {
    if (t <= riseStart || t >= fallEnd) return 0.0;
    if (t < riseEnd) return _smoothRange(t, riseStart, riseEnd);
    if (t <= fallStart) return 1.0;
    return 1.0 - _smoothRange(t, fallStart, fallEnd);
  }

  @override
  bool shouldRepaint(covariant BullBearChessPainter oldDelegate) {
    return oldDelegate.palette != palette || oldDelegate.animation != animation;
  }
}

import 'dart:math' as math;

import 'package:flutter/material.dart';

class ProfileEffectOverlay extends StatefulWidget {
  const ProfileEffectOverlay({super.key, required this.effectId});

  final String effectId;

  @override
  State<ProfileEffectOverlay> createState() => _ProfileEffectOverlayState();
}

class _ProfileEffectOverlayState extends State<ProfileEffectOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    );
    if (widget.effectId != 'none') _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant ProfileEffectOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.effectId == widget.effectId) return;
    if (widget.effectId == 'none') {
      _controller.stop();
    } else {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => CustomPaint(
          size: Size.infinite,
          painter: _ProfileEffectPainter(widget.effectId, _controller.value),
        ),
      ),
    );
  }
}

class _ProfileEffectPainter extends CustomPainter {
  const _ProfileEffectPainter(this.effectId, this.progress);

  final String effectId;
  final double progress;

  static const _goldenRatio = 0.618033988749895;
  static const _confettiColors = [
    Color(0xFFFFF176),
    Color(0xFFFF8A80),
    Color(0xFF80DEEA),
    Color(0xFFA5D6A7),
    Color(0xFFE1BEE7),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (effectId == 'none' || size.isEmpty) return;

    final paint = Paint()..style = PaintingStyle.fill;
    final count = effectId == 'snowfall' ? 34 : 24;
    for (var index = 0; index < count; index++) {
      final xFraction = (index * _goldenRatio + progress * 0.025) % 1;
      final speed = effectId == 'snowfall' ? 0.65 : 0.22;
      final yFraction = (index * 0.371 + progress * speed) % 1;
      final x = xFraction * size.width;
      final y = yFraction * size.height;
      final radius = 1.5 + (index % 4) * 0.65;

      switch (effectId) {
        case 'snowfall':
          paint.color = Colors.white.withValues(
            alpha: 0.4 + (index % 4) * 0.12,
          );
          canvas.drawCircle(Offset(x, y), radius, paint);
          break;
        case 'sparkles':
          final twinkle =
              (math.sin((progress * math.pi * 2) + index) + 1) / 2;
          paint.color = Colors.white.withValues(alpha: 0.35 + twinkle * 0.6);
          _drawSparkle(canvas, paint, Offset(x, y), radius + twinkle * 2);
          break;
        case 'hearts':
          paint.color = const Color(0xFFFFC1D2).withValues(
            alpha: 0.55 + (index % 3) * 0.12,
          );
          _drawHeart(canvas, paint, Offset(x, y), radius + 1);
          break;
        case 'falling_leaves':
          paint.color = _confettiColors[index % _confettiColors.length]
              .withValues(alpha: 0.85);
          canvas.save();
          canvas.translate(x, y);
          canvas.rotate((index * 0.7 + progress * math.pi * 2) % math.pi);
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset.zero,
              width: radius * 2,
              height: radius * 3.2,
            ),
            paint,
          );
          canvas.restore();
          break;
        case 'confetti':
          paint.color = _confettiColors[index % _confettiColors.length];
          canvas.save();
          canvas.translate(x, y);
          canvas.rotate((index * 0.4 + progress * math.pi * 2) % math.pi);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: Offset.zero,
                width: radius * 1.4,
                height: radius * 3,
              ),
              const Radius.circular(1),
            ),
            paint,
          );
          canvas.restore();
          break;
      }
    }
  }

  void _drawSparkle(Canvas canvas, Paint paint, Offset center, double radius) {
    final path = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..lineTo(center.dx + radius * 0.22, center.dy - radius * 0.22)
      ..lineTo(center.dx + radius, center.dy)
      ..lineTo(center.dx + radius * 0.22, center.dy + radius * 0.22)
      ..lineTo(center.dx, center.dy + radius)
      ..lineTo(center.dx - radius * 0.22, center.dy + radius * 0.22)
      ..lineTo(center.dx - radius, center.dy)
      ..lineTo(center.dx - radius * 0.22, center.dy - radius * 0.22)
      ..close();
    canvas.drawPath(path, paint);
  }

  void _drawHeart(Canvas canvas, Paint paint, Offset center, double radius) {
    final path = Path()
      ..moveTo(center.dx, center.dy + radius)
      ..cubicTo(
        center.dx - radius * 1.7,
        center.dy - radius * 0.1,
        center.dx - radius,
        center.dy - radius * 1.3,
        center.dx,
        center.dy - radius * 0.55,
      )
      ..cubicTo(
        center.dx + radius,
        center.dy - radius * 1.3,
        center.dx + radius * 1.7,
        center.dy - radius * 0.1,
        center.dx,
        center.dy + radius,
      )
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _ProfileEffectPainter oldDelegate) =>
      effectId != oldDelegate.effectId || progress != oldDelegate.progress;
}

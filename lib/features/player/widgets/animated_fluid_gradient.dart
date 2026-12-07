import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../providers/artwork_palette_provider.dart';

class MovingGradientBackground extends StatelessWidget {
  const MovingGradientBackground({
    super.key,
    required this.palette,
    required this.animation,
  });

  final ArtworkPalette palette;
  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final progress = animation.value;
        final t = progress * 2 * math.pi;

        // Dynamic fluid orbital trajectories covering the entire screen
        final p1 = Offset(
          0.28 + math.sin(t) * 0.25,
          0.20 + math.cos(t) * 0.18,
        );
        final p2 = Offset(
          0.72 + math.cos(t * 0.9) * 0.22,
          0.38 + math.sin(t * 0.8) * 0.22,
        );
        final p3 = Offset(
          0.45 + math.cos(t * 1.2) * 0.28,
          0.72 + math.sin(t * 1.1) * 0.18,
        );
        final p4 = Offset(
          0.75 + math.sin(t * 0.85) * 0.20,
          0.86 + math.cos(t * 0.95) * 0.12,
        );

        final p1Color = palette.primary.withAlpha(125);
        final p2Color = palette.secondary.withAlpha(135);
        final p3Color = palette.primary.withAlpha(120);
        final p4Color = palette.secondary.withAlpha(110);

        return Stack(
          fit: StackFit.expand,
          children: [
            // Deep base dark background
            Container(
              color: const Color(0xFF07070E),
            ),
            // Orb 1: Upper-left orbital
            CustomPaint(
              painter: _RadialOrbPainter(
                centerFraction: p1,
                radiusFraction: 0.95,
                color: p1Color,
              ),
            ),
            // Orb 2: Upper-right / mid orbital
            CustomPaint(
              painter: _RadialOrbPainter(
                centerFraction: p2,
                radiusFraction: 1.05,
                color: p2Color,
              ),
            ),
            // Orb 3: Lower-center / controls & progress bar orbital
            CustomPaint(
              painter: _RadialOrbPainter(
                centerFraction: p3,
                radiusFraction: 1.10,
                color: p3Color,
              ),
            ),
            // Orb 4: Bottom / actions orbital
            CustomPaint(
              painter: _RadialOrbPainter(
                centerFraction: p4,
                radiusFraction: 0.90,
                color: p4Color,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RadialOrbPainter extends CustomPainter {
  _RadialOrbPainter({
    required this.centerFraction,
    required this.radiusFraction,
    required this.color,
  });

  final Offset centerFraction;
  final double radiusFraction;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(
      size.width * centerFraction.dx,
      size.height * centerFraction.dy,
    );
    final radius = size.width * radiusFraction;
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          color,
          color.withValues(alpha: color.a * 0.4),
          Colors.transparent,
        ],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: radius));

    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(_RadialOrbPainter oldDelegate) =>
      oldDelegate.centerFraction != centerFraction ||
      oldDelegate.color != color;
}


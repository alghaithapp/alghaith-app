import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

class TaxiSearchRadar extends StatefulWidget {
  const TaxiSearchRadar({super.key, this.size = 200});

  final double size;

  @override
  State<TaxiSearchRadar> createState() => _TaxiSearchRadarState();
}

class _TaxiSearchRadarState extends State<TaxiSearchRadar>
    with TickerProviderStateMixin {
  late final AnimationController _pulse;
  late final AnimationController _orbit;
  late final AnimationController _dots;
  late final Animation<double> _pulseAnim;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _pulse, curve: Curves.easeInOut),
    );
    _orbit = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
    _dots = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _pulse.dispose();
    _orbit.dispose();
    _dots.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = Size(widget.size, widget.size);
    return IgnorePointer(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: AnimatedBuilder(
          animation: Listenable.merge([_orbit, _dots, _pulse]),
          builder: (context, _) {
            return CustomPaint(
              size: size,
              painter: _OrbitPainter(
                progress: _orbit.value,
                dotProgress: _dots.value,
              ),
              child: Center(
                child: Transform.scale(
                  scale: _pulseAnim.value,
                  child: Container(
                    width: widget.size * 0.42,
                    height: widget.size * 0.42,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.28),
                          blurRadius: 20,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    child: Icon(
                      Icons.local_taxi_rounded,
                      size: widget.size * 0.2,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _OrbitPainter extends CustomPainter {
  final double progress;
  final double dotProgress;

  _OrbitPainter({required this.progress, required this.dotProgress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const gold = Color(0xFFF01008);

    for (var r = 0; r < 3; r++) {
      final t = (progress + r * 0.28) % 1.0;
      final radius = (size.width * 0.22) + (t * size.width * 0.28);
      final ring = Paint()
        ..color = gold.withValues(alpha: (1 - t) * 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      canvas.drawCircle(center, radius, ring);
    }

    final orbitR = size.width / 2 - 18;
    for (var i = 0; i < 3; i++) {
      final angle = (progress * math.pi * 2) + (i * math.pi * 2 / 3);
      final dotX = center.dx + orbitR * math.cos(angle);
      final dotY = center.dy + orbitR * math.sin(angle);
      final alpha = (dotProgress + i * 0.3) % 1.0;
      final dotPaint = Paint()
        ..color = gold.withValues(alpha: 0.25 + alpha * 0.65)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(dotX, dotY), 4, dotPaint);
    }
  }

  @override
  bool shouldRepaint(_OrbitPainter old) =>
      old.progress != progress || old.dotProgress != dotProgress;
}

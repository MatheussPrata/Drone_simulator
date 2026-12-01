import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Camada visual não-interativa de lente FPV: vinheta radial sutil,
/// scanlines/interferência analógica proporcional a [interference] e badge
/// discreto `SINAL FRACO` quando [interference] >= 0.55.
class FpvLensOverlay extends StatelessWidget {
  final bool enabled;
  final double interference;
  final double phase;

  const FpvLensOverlay({
    super.key,
    required this.enabled,
    this.interference = 0.0,
    this.phase = 0.0,
  });

  @override
  Widget build(BuildContext context) {
    if (!enabled) {
      return const SizedBox.shrink();
    }

    final clampedInterference = interference.clamp(0.0, 1.0).toDouble();

    return IgnorePointer(
      ignoring: true,
      child: SizedBox.expand(
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: CustomPaint(
                painter: _FpvLensPainter(
                  interference: clampedInterference,
                  phase: phase,
                ),
              ),
            ),
            if (clampedInterference >= 0.55)
              RepaintBoundary(
                child: Align(
                  alignment: const Alignment(0.0, -0.74),
                  child: Container(
                    key: const Key('fpv_weak_signal_badge'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.62),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: const Color(0xFFFF5252).withOpacity(0.8),
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.signal_wifi_bad_rounded,
                          size: 12,
                          color: Color(0xFFFF5252),
                        ),
                        SizedBox(width: 5),
                        Text(
                          'SINAL FRACO',
                          style: TextStyle(
                            color: Color(0xFFFF8A80),
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.1,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FpvLensPainter extends CustomPainter {
  final double interference;
  final double phase;

  const _FpvLensPainter({
    required this.interference,
    required this.phase,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final rect = Offset.zero & size;
    final edgeAlpha = (0.34 + interference * 0.24).clamp(0.0, 0.72);
    final vignettePaint = Paint()
      ..shader = RadialGradient(
        center: Alignment.center,
        radius: 0.92,
        colors: [
          Colors.transparent,
          Colors.transparent,
          Colors.black.withOpacity(edgeAlpha * 0.45),
          Colors.black.withOpacity(edgeAlpha),
        ],
        stops: const [0.0, 0.58, 0.84, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, vignettePaint);

    if (interference <= 0.05) return;

    // Scanlines horizontais sutis de transmissão FPV analógica.
    final scanAlpha = (interference * 0.14).clamp(0.02, 0.18);
    final scanPaint = Paint()
      ..color = Colors.white.withOpacity(scanAlpha)
      ..strokeWidth = 1.0;

    const lineSpacing = 6.0;
    final offsetY = (phase * 14.0) % lineSpacing;
    for (var y = offsetY; y < size.height; y += lineSpacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), scanPaint);
    }

    // Faixas determinísticas de micro-interferência / ruído de vídeo.
    final bandCount = (2 + (interference * 6).round()).clamp(2, 8);
    final noisePaint = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < bandCount; i++) {
      final seed = phase * 3.1 + i * 1.73;
      final normY = (math.sin(seed) * 0.5 + 0.5);
      final bandY = normY * size.height;
      final bandH = 1.5 + (i % 3) * 1.2 * interference;
      final bandAlpha =
          (0.08 + 0.18 * interference) * (0.5 + 0.5 * math.cos(seed * 2.1));
      noisePaint.color = (i.isEven ? Colors.white : const Color(0xFF80DEEA))
          .withOpacity(bandAlpha.clamp(0.02, 0.35));
      canvas.drawRect(
        Rect.fromLTWH(0, bandY, size.width, bandH),
        noisePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FpvLensPainter oldDelegate) {
    return oldDelegate.interference != interference ||
        oldDelegate.phase != phase;
  }
}

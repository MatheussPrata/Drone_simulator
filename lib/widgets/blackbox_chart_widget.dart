import 'dart:math' as math;

import 'package:drone_simulator/models/blackbox_sample.dart';
import 'package:flutter/material.dart';

/// Gráfico compacto de telemetria Blackbox (Velocidade, Altitude, Throttle e Bateria)
/// desenhado com [CustomPainter] e layout adaptativo sem overflow em `640x360`.
class BlackboxChartWidget extends StatelessWidget {
  static const Color _speedColor = Color(0xFF00D4FF);
  static const Color _altitudeColor = Color(0xFF00E676);
  static const Color _throttleColor = Color(0xFFFFB300);
  static const Color _batteryColor = Color(0xFFFF3D71);

  final List<BlackboxSample> samples;
  final double? maxSpeedMs;
  final double? maxAltitudeM;
  final double? avgThrottle;
  final double? batteryUsedPercent;
  final double height;

  const BlackboxChartWidget({
    super.key,
    required this.samples,
    this.maxSpeedMs,
    this.maxAltitudeM,
    this.avgThrottle,
    this.batteryUsedPercent,
    this.height = 120.0,
  });

  double get _computedMaxSpeedMs {
    if (maxSpeedMs != null) return maxSpeedMs!;
    if (samples.isEmpty) return 0.0;
    return samples.map((s) => s.speedMs).reduce(math.max);
  }

  double get _computedMaxAltitudeM {
    if (maxAltitudeM != null) return maxAltitudeM!;
    if (samples.isEmpty) return 0.0;
    return samples.map((s) => s.altitudeM).reduce(math.max);
  }

  double get _computedAvgThrottle {
    if (avgThrottle != null) return avgThrottle!;
    if (samples.isEmpty) return 0.0;
    final sum = samples.fold<double>(0.0, (acc, s) => acc + s.throttle);
    return sum / samples.length;
  }

  double get _computedBatteryUsedPercent {
    if (batteryUsedPercent != null) return batteryUsedPercent!;
    if (samples.length < 2) return 0.0;
    return (samples.first.batteryPercent - samples.last.batteryPercent)
        .clamp(0.0, 100.0)
        .toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final peakSpeedKmh = _computedMaxSpeedMs * 3.6;
    final peakAltM = _computedMaxAltitudeM;
    final throttlePct = (_computedAvgThrottle * 100.0).clamp(0.0, 100.0);
    final battUsed = _computedBatteryUsedPercent;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF0D141F),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: const [
               Text(
                 'CAIXA PRETA',
                 style: TextStyle(
                   color: Colors.white70,
                   fontSize: 10,
                   fontWeight: FontWeight.w700,
                   letterSpacing: 1.0,
                 ),
               ),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  _LegendDot(label: 'Vel', color: _speedColor),
                  _LegendDot(label: 'Alt', color: _altitudeColor),
                  _LegendDot(label: 'Acel', color: _throttleColor),
                  _LegendDot(label: 'Bat', color: _batteryColor),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: height,
            width: double.infinity,
            child: samples.length < 2
                ? const Center(
                    child: Text(
                      'Sem dados suficientes de telemetria',
                      style: TextStyle(color: Colors.white54, fontSize: 11),
                      textAlign: TextAlign.center,
                    ),
                  )
                : CustomPaint(
                    painter: _BlackboxChartPainter(samples: samples),
                  ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            children: [
              _StatChip(
                label: 'Vel máx',
                value: '${peakSpeedKmh.toStringAsFixed(0)} km/h',
                color: _speedColor,
              ),
              _StatChip(
                label: 'Alt máx',
                value: '${peakAltM.toStringAsFixed(1)} m',
                color: _altitudeColor,
              ),
              _StatChip(
                label: 'Acel méd',
                value: '${throttlePct.toStringAsFixed(0)}%',
                color: _throttleColor,
              ),
              _StatChip(
                label: 'Bat usada',
                value: '${battUsed.toStringAsFixed(1)}%',
                color: _batteryColor,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final String label;
  final Color color;

  const _LegendDot({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 10),
        ),
      ],
    );
  }
}

class _StatChip extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatChip({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label: ',
          style: const TextStyle(color: Colors.white54, fontSize: 10),
        ),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _BlackboxChartPainter extends CustomPainter {
  final List<BlackboxSample> samples;

  const _BlackboxChartPainter({required this.samples});

  @override
  void paint(Canvas canvas, Size size) {
    if (samples.length < 2 || size.width <= 0 || size.height <= 0) return;

    final gridPaint = Paint()
      ..color = Colors.white10
      ..strokeWidth = 1.0;

    for (var i = 0; i <= 4; i++) {
      final y = size.height * (i / 4.0);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final maxSpeed = math.max(
      1.0,
      samples.map((s) => s.speedMs).reduce(math.max),
    );
    final maxAlt = math.max(
      1.0,
      samples.map((s) => s.altitudeM).reduce(math.max),
    );

    _drawSeries(
      canvas,
      size,
      BlackboxChartWidget._speedColor,
      (s) => (s.speedMs / maxSpeed).clamp(0.0, 1.0),
    );
    _drawSeries(
      canvas,
      size,
      BlackboxChartWidget._altitudeColor,
      (s) => (s.altitudeM / maxAlt).clamp(0.0, 1.0),
    );
    _drawSeries(
      canvas,
      size,
      BlackboxChartWidget._throttleColor,
      (s) => s.throttle.clamp(0.0, 1.0),
    );
    _drawSeries(
      canvas,
      size,
      BlackboxChartWidget._batteryColor,
      (s) => (s.batteryPercent / 100.0).clamp(0.0, 1.0),
    );
  }

  void _drawSeries(
    Canvas canvas,
    Size size,
    Color color,
    double Function(BlackboxSample) normalize,
  ) {
    final path = Path();
    final count = samples.length;
    const padY = 4.0;
    final usableHeight = math.max(1.0, size.height - padY * 2);

    for (var i = 0; i < count; i++) {
      final x = (i / (count - 1)) * size.width;
      final norm = normalize(samples[i]);
      final y = size.height - padY - norm * usableHeight;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _BlackboxChartPainter oldDelegate) {
    return oldDelegate.samples != samples;
  }
}

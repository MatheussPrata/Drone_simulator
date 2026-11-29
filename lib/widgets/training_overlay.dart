import 'package:drone_simulator/simulation/training_manager.dart';
import 'package:flutter/material.dart';

/// Overlay compacto do Modo Escola de Voo com progresso do exercício atual,
/// botões de navegação e mini-indicador visual dos sticks recomendados.
class TrainingOverlay extends StatelessWidget {
  final TrainingManager manager;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onReset;

  const TrainingOverlay({
    super.key,
    required this.manager,
    required this.onPrevious,
    required this.onNext,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    final exercise = manager.currentExercise;
    final total = manager.exercises.length;
    final indexLabel = '${manager.currentIndex + 1}/$total';
    final isDone = manager.isAllCompleted ||
        manager.completedIds.contains(exercise.id);
    final progress = manager.progress.clamp(0.0, 1.0);
    final hint = exercise.stickHint;

    return Align(
      alignment: Alignment.topLeft,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(left: 10, top: 8, right: 10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Container(
              key: const Key('training_overlay_card'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xD90E1622),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDone
                      ? const Color(0xFF00E676).withOpacity(0.6)
                      : const Color(0xFF00D4FF).withOpacity(0.45),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF00D4FF).withOpacity(0.18),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          indexLabel,
                          style: const TextStyle(
                            color: Color(0xFF00D4FF),
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          exercise.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isDone)
                        Container(
                          key: const Key('training_completed_badge'),
                          margin: const EdgeInsets.only(left: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF00E676).withOpacity(0.2),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: const Color(0xFF00E676).withOpacity(0.6),
                            ),
                          ),
                          child: const Text(
                            'CONCLUÍDO',
                            style: TextStyle(
                              color: Color(0xFF00E676),
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    manager.statusMessage.isNotEmpty
                        ? manager.statusMessage
                        : exercise.instruction,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 10.5,
                      height: 1.25,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 5,
                            backgroundColor: Colors.white12,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              isDone
                                  ? const Color(0xFF00E676)
                                  : const Color(0xFF00D4FF),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${(progress * 100).round()}%',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      IgnorePointer(
                        key: const Key('training_stick_hint_indicator'),
                        ignoring: true,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _MiniStickDial(
                              dx: hint.leftX,
                              dy: -hint.leftY,
                              label: 'E',
                            ),
                            const SizedBox(width: 6),
                            _MiniStickDial(
                              dx: hint.rightX,
                              dy: -hint.rightY,
                              label: 'D',
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          hint.caption,
                          style: const TextStyle(
                            color: Colors.white60,
                            fontSize: 9.5,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 4),
                      _CompactIconButton(
                        key: const Key('btn_training_prev'),
                        icon: Icons.chevron_left_rounded,
                        tooltip: 'Anterior',
                        onPressed: onPrevious,
                      ),
                      _CompactIconButton(
                        key: const Key('btn_training_reset'),
                        icon: Icons.refresh_rounded,
                        tooltip: 'Reiniciar treino',
                        onPressed: onReset,
                      ),
                      _CompactIconButton(
                        key: const Key('btn_training_next'),
                        icon: Icons.chevron_right_rounded,
                        tooltip: 'Próximo',
                        onPressed: onNext,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  const _CompactIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 26,
      height: 26,
      child: IconButton(
        tooltip: tooltip,
        padding: EdgeInsets.zero,
        iconSize: 16,
        color: Colors.white70,
        onPressed: onPressed,
        icon: Icon(icon),
      ),
    );
  }
}

class _MiniStickDial extends StatelessWidget {
  final double dx;
  final double dy;
  final String label;

  const _MiniStickDial({
    required this.dx,
    required this.dy,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 28,
      height: 28,
      child: CustomPaint(
        painter: _MiniStickDialPainter(dx: dx, dy: dy),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white38,
              fontSize: 7,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniStickDialPainter extends CustomPainter {
  final double dx;
  final double dy;

  const _MiniStickDialPainter({required this.dx, required this.dy});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide / 2 - 1.5;

    final basePaint = Paint()
      ..color = Colors.white10
      ..style = PaintingStyle.fill;
    final ringPaint = Paint()
      ..color = const Color(0xFF00D4FF).withOpacity(0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    canvas.drawCircle(center, radius, basePaint);
    canvas.drawCircle(center, radius, ringPaint);

    final knobOffset = Offset(
      dx.clamp(-1.0, 1.0) * (radius - 4.0),
      dy.clamp(-1.0, 1.0) * (radius - 4.0),
    );
    final dotCenter = center + knobOffset;

    if (knobOffset.distance > 1.5) {
      final linePaint = Paint()
        ..color = const Color(0xFF00D4FF).withOpacity(0.6)
        ..strokeWidth = 1.2;
      canvas.drawLine(center, dotCenter, linePaint);
    }

    final dotPaint = Paint()
      ..color = const Color(0xFF00E5FF)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(dotCenter, 3.2, dotPaint);
  }

  @override
  bool shouldRepaint(covariant _MiniStickDialPainter oldDelegate) {
    return oldDelegate.dx != dx || oldDelegate.dy != dy;
  }
}

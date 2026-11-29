import 'package:flutter/services.dart';

/// Tipos de eventos sonoros despachados ao sintetizador Web Audio da cena 3D.
enum SimSoundKind {
  gate,
  trick,
  warning,
  crash,
  finish,
  escArm,
  lowBattery,
  countdownTick,
  countdownGo,
  gateClean,
  gateGraze,
  waterSplash,
}

/// Evento sonoro com identificador único para evitar disparo duplicado.
class SimSoundEvent {
  final int id;
  final SimSoundKind kind;
  final double value;

  const SimSoundEvent({
    required this.id,
    required this.kind,
    this.value = 1.0,
  });
}

/// Serviço central de feedback tátil (vibração) e fila de áudio de jogo.
class FeedbackService {
  static const int lowBatteryCooldownMs = 4000;

  final DateTime Function() _clock;

  bool hapticsEnabled = true;
  bool audioEnabled = true;

  /// Quando pausado, a fila de áudio fica congelada (não descarrega nem cresce).
  bool paused = false;

  int _nextId = 1;
  final List<SimSoundEvent> _queue = [];
  DateTime? _lastWarningTime;
  DateTime? _lastLowBatteryTime;

  FeedbackService({DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  void triggerGatePassed(int combo) {
    _safeHaptic(() => HapticFeedback.lightImpact());
    _enqueue(SimSoundKind.gate, combo.toDouble());
  }

  void triggerTrick(double points) {
    _safeHaptic(() => HapticFeedback.mediumImpact());
    _enqueue(SimSoundKind.trick, points);
  }

  void triggerWarning() {
    final now = _clock();
    if (_lastWarningTime != null &&
        now.difference(_lastWarningTime!).inMilliseconds < 2400) {
      return;
    }
    _lastWarningTime = now;
    _safeHaptic(() => HapticFeedback.selectionClick());
    _enqueue(SimSoundKind.warning, 1.0);
  }

  void triggerCrash(double impactSpeedKmh) {
    _safeHaptic(() => HapticFeedback.heavyImpact());
    _enqueue(SimSoundKind.crash, impactSpeedKmh);
  }

  void triggerFinish() {
    _safeHaptic(() => HapticFeedback.mediumImpact());
    _enqueue(SimSoundKind.finish, 1.0);
  }

  void triggerEscArm() {
    _safeHaptic(() => HapticFeedback.selectionClick());
    _enqueue(SimSoundKind.escArm, 1.0);
  }

  void triggerLowBattery({double batteryPercent = 15.0}) {
    final now = _clock();
    if (_lastLowBatteryTime != null &&
        now.difference(_lastLowBatteryTime!).inMilliseconds <
            lowBatteryCooldownMs) {
      return;
    }
    _lastLowBatteryTime = now;
    _safeHaptic(() => HapticFeedback.vibrate());
    _enqueue(SimSoundKind.lowBattery, batteryPercent);
  }

  void triggerCountdownTick({int step = 1}) {
    _safeHaptic(() => HapticFeedback.selectionClick());
    _enqueue(SimSoundKind.countdownTick, step.toDouble());
  }

  void triggerCountdownGo() {
    _safeHaptic(() => HapticFeedback.mediumImpact());
    _enqueue(SimSoundKind.countdownGo, 1.0);
  }

  void triggerGateClean([int combo = 1]) {
    _safeHaptic(() => HapticFeedback.lightImpact());
    _enqueue(SimSoundKind.gateClean, combo.toDouble());
  }

  void triggerGateGraze([int combo = 1]) {
    _safeHaptic(() => HapticFeedback.mediumImpact());
    _enqueue(SimSoundKind.gateGraze, combo.toDouble());
  }

  void triggerWaterSplash([double impactSpeedKmh = 10.0]) {
    _safeHaptic(() => HapticFeedback.heavyImpact());
    _enqueue(SimSoundKind.waterSplash, impactSpeedKmh);
  }

  void _enqueue(SimSoundKind kind, double value) {
    if (paused || !audioEnabled) return;
    _queue.add(SimSoundEvent(id: _nextId++, kind: kind, value: value));
    if (_queue.length > 16) {
      _queue.removeAt(0);
    }
  }

  List<SimSoundEvent> drainPendingSounds() {
    if (paused) return const [];
    if (_queue.isEmpty) return const [];
    if (!audioEnabled) {
      _queue.clear();
      return const [];
    }
    final items = List<SimSoundEvent>.from(_queue);
    _queue.clear();
    return items;
  }

  void _safeHaptic(Future<void> Function() action) {
    if (!hapticsEnabled) return;
    try {
      action().catchError((_) {});
    } catch (_) {
      // Sem ServicesBinding inicializado (testes unitários puros).
    }
  }
}

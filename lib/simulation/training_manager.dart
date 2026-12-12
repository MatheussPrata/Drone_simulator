import 'dart:math' as math;

import 'package:drone_simulator/models/training_exercise.dart';

/// Gerenciador determinístico do modo Treino Guiado.
class TrainingManager {
  static const double _hoverRequiredSec = 3.0;
  static const double _turnRequiredDeg = 180.0;
  static const double _gateCaptureRadiusM = 4.0;
  static const double _flipFullRad = 2.0 * math.pi;

  final List<TrainingExercise> _exercises;
  final Set<TrainingExerciseId> _completedIds = <TrainingExerciseId>{};

  int _currentIndex = 0;
  double _progress = 0.0;
  String _statusMessage = '';

  // Estado interno por exercício.
  double _hoverAccumSec = 0.0;
  double _turnAccumDeg = 0.0;
  double? _lastHeadingDeg;
  double _acroRotationAccumRad = 0.0;
  double? _lastRollRad;
  double? _lastPitchRad;
  bool _acroReachedInverted = false;

  TrainingManager({List<TrainingExercise>? exercises})
      : _exercises = List<TrainingExercise>.unmodifiable(
          exercises ?? TrainingExercise.curriculum,
        ) {
    assert(_exercises.isNotEmpty, 'Lista de exercícios não pode ser vazia');
    _statusMessage = currentExercise.instruction;
  }

  List<TrainingExercise> get exercises => _exercises;
  int get currentIndex => _currentIndex;
  TrainingExercise get currentExercise => _exercises[_currentIndex];
  double get progress => _progress;
  Set<TrainingExerciseId> get completedIds =>
      Set<TrainingExerciseId>.unmodifiable(_completedIds);
  bool get isAllCompleted => _completedIds.length == _exercises.length;
  String get statusMessage => _statusMessage;

  /// Atualiza o exercício atual com base na telemetria do frame.
  /// Retorna `true` no frame em que o exercício atual for concluído.
  bool update({
    required double dt,
    required double x,
    required double y,
    required double z,
    required double speedMs,
    required double horizontalSpeedMs,
    required double headingDeg,
    required double rollRad,
    required double pitchRad,
    required bool isAirborne,
    required bool isOnWalkableRoof,
    required bool isAcroMode,
    bool passedTrainingGate = false,
  }) {
    if (dt < 0.0 || isAllCompleted) {
      return false;
    }

    final exercise = currentExercise;
    if (_completedIds.contains(exercise.id)) {
      _progress = 1.0;
      return false;
    }

    var completedNow = false;

    switch (exercise.id) {
      case TrainingExerciseId.stableHover:
        completedNow = _updateStableHover(
          dt: dt,
          z: z,
          targetZ: exercise.targetZ,
          speedMs: speedMs,
          isAirborne: isAirborne,
        );
      case TrainingExerciseId.coordinatedTurn:
        completedNow = _updateCoordinatedTurn(
          horizontalSpeedMs: horizontalSpeedMs,
          headingDeg: headingDeg,
          isAirborne: isAirborne,
        );
      case TrainingExerciseId.gatePass:
        completedNow = _updateGatePass(
          x: x,
          y: y,
          z: z,
          targetX: exercise.targetX,
          targetY: exercise.targetY,
          targetZ: exercise.targetZ,
          isAirborne: isAirborne,
          passedTrainingGate: passedTrainingGate,
        );
      case TrainingExerciseId.acroFlip:
        completedNow = _updateAcroFlip(
          rollRad: rollRad,
          pitchRad: pitchRad,
          isAirborne: isAirborne,
          isAcroMode: isAcroMode,
        );
      case TrainingExerciseId.roofLanding:
        completedNow = _updateRoofLanding(
          x: x,
          y: y,
          z: z,
          targetX: exercise.targetX,
          targetY: exercise.targetY,
          targetZ: exercise.targetZ,
          speedMs: speedMs,
          isAirborne: isAirborne,
          isOnWalkableRoof: isOnWalkableRoof,
        );
    }

    if (completedNow) {
      _completeCurrentExercise();
      return true;
    }

    return false;
  }

  bool _updateStableHover({
    required double dt,
    required double z,
    required double targetZ,
    required double speedMs,
    required bool isAirborne,
  }) {
    if (!isAirborne) {
      _hoverAccumSec = math.max(0.0, _hoverAccumSec - dt * 0.5);
      _progress = (_hoverAccumSec / _hoverRequiredSec).clamp(0.0, 1.0);
      _statusMessage = 'Decole até ~${targetZ.toStringAsFixed(0)} m para começar a pairar.';
      return false;
    }

    final altError = (z - targetZ).abs();
    if (altError <= 2.5 && speedMs <= 1.2) {
      _hoverAccumSec += dt;
      _progress = (_hoverAccumSec / _hoverRequiredSec).clamp(0.0, 1.0);
      final remaining = math.max(0.0, _hoverRequiredSec - _hoverAccumSec);
      _statusMessage =
          'Excelente! Mantenha estável por mais ${remaining.toStringAsFixed(1)} s.';
      return _hoverAccumSec >= _hoverRequiredSec;
    }

    _hoverAccumSec = math.max(0.0, _hoverAccumSec - dt * 0.4);
    _progress = (_hoverAccumSec / _hoverRequiredSec).clamp(0.0, 1.0);
    if (altError > 2.5) {
      _statusMessage =
          'Ajuste a altitude para perto de ${targetZ.toStringAsFixed(0)} m.';
    } else {
      _statusMessage = 'Reduza a velocidade abaixo de 1.2 m/s para estabilizar.';
    }
    return false;
  }

  bool _updateCoordinatedTurn({
    required double horizontalSpeedMs,
    required double headingDeg,
    required bool isAirborne,
  }) {
    if (!isAirborne) {
      _lastHeadingDeg = null;
      _statusMessage = 'Decole e avance para iniciar a curva coordenada.';
      return false;
    }

    if (_lastHeadingDeg != null && horizontalSpeedMs >= 2.0) {
      final delta = _shortestAngleDeltaDeg(_lastHeadingDeg!, headingDeg).abs();
      // Ignora saltos irreais de teleporte no mesmo frame.
      if (delta <= 90.0) {
        _turnAccumDeg += delta;
      }
      _progress = (_turnAccumDeg / _turnRequiredDeg).clamp(0.0, 1.0);
      _statusMessage =
          'Curva em progresso: ${_turnAccumDeg.clamp(0.0, _turnRequiredDeg).toStringAsFixed(0)}° / 180°.';
    } else if (horizontalSpeedMs < 2.0) {
      _statusMessage = 'Mantenha velocidade horizontal acima de 2.0 m/s enquanto gira.';
    }

    _lastHeadingDeg = headingDeg;
    return _turnAccumDeg >= _turnRequiredDeg;
  }

  bool _updateGatePass({
    required double x,
    required double y,
    required double z,
    required double targetX,
    required double targetY,
    required double targetZ,
    required bool isAirborne,
    required bool passedTrainingGate,
  }) {
    if (passedTrainingGate) {
      _progress = 1.0;
      return true;
    }

    final dx = x - targetX;
    final dy = y - targetY;
    final dz = z - targetZ;
    final dist = math.sqrt(dx * dx + dy * dy + dz * dz);

    if (isAirborne && dist <= _gateCaptureRadiusM) {
      _progress = 1.0;
      return true;
    }

    _progress = (1.0 - dist / 45.0).clamp(0.0, 0.9);
    _statusMessage =
        'Aproxime-se do portal de treino (${dist.toStringAsFixed(1)} m).';
    return false;
  }

  bool _updateAcroFlip({
    required double rollRad,
    required double pitchRad,
    required bool isAirborne,
    required bool isAcroMode,
  }) {
    if (!isAcroMode) {
      _lastRollRad = null;
      _lastPitchRad = null;
      _statusMessage = 'Ative o modo Acro para realizar o giro 360°.';
      return false;
    }

    if (!isAirborne) {
      _lastRollRad = null;
      _lastPitchRad = null;
      _statusMessage = 'Decole no modo Acro e ganhe altitude segura para o giro 360°.';
      return false;
    }

    if (_lastRollRad != null && _lastPitchRad != null) {
      final dRoll = _shortestAngleDeltaRad(_lastRollRad!, rollRad).abs();
      final dPitch = _shortestAngleDeltaRad(_lastPitchRad!, pitchRad).abs();
      final stepRot = math.max(dRoll, dPitch);
      if (stepRot <= math.pi * 0.75) {
        _acroRotationAccumRad += stepRot;
      }
    }
    _lastRollRad = rollRad;
    _lastPitchRad = pitchRad;

    final isInverted = rollRad.abs() >= 2.2 || pitchRad.abs() >= 2.2;
    if (isInverted) {
      _acroReachedInverted = true;
    }

    final isRecovered = rollRad.abs() <= 0.7 && pitchRad.abs() <= 0.7;
    if ((_acroReachedInverted && isRecovered) ||
        _acroRotationAccumRad >= _flipFullRad * 0.95) {
      _progress = 1.0;
      return true;
    }

    final rotProgress = (_acroRotationAccumRad / _flipFullRad).clamp(0.0, 0.95);
    _progress = _acroReachedInverted ? math.max(0.55, rotProgress) : rotProgress;
    _statusMessage = _acroReachedInverted
        ? 'Invertido! Complete a rotação e nivele o drone.'
        : 'Comande Rolagem ou Arfagem forte para girar 360°.';
    return false;
  }

  bool _updateRoofLanding({
    required double x,
    required double y,
    required double z,
    required double targetX,
    required double targetY,
    required double targetZ,
    required double speedMs,
    required bool isAirborne,
    required bool isOnWalkableRoof,
  }) {
    if (!isAirborne && isOnWalkableRoof && speedMs <= 0.6) {
      _progress = 1.0;
      return true;
    }

    final dx = x - targetX;
    final dy = y - targetY;
    final dz = z - targetZ;
    final dist = math.sqrt(dx * dx + dy * dy + dz * dz);

    if (isOnWalkableRoof && isAirborne) {
      _progress = 0.85;
      _statusMessage = 'Sobre o telhado! Desça suavemente para pousar.';
    } else {
      _progress = (1.0 - dist / 45.0).clamp(0.0, 0.8);
      _statusMessage =
          'Aproxime-se do telhado caminhável (${dist.toStringAsFixed(1)} m) e pouse suavemente.';
    }
    return false;
  }

  void _completeCurrentExercise() {
    final finished = currentExercise;
    _completedIds.add(finished.id);
    _progress = 1.0;

    if (isAllCompleted) {
      _statusMessage = 'Treino concluído! Todos os 5 exercícios foram completados.';
      return;
    }

    final nextIdx = _findNextIncompleteIndex(_currentIndex);
    if (nextIdx != null) {
      _currentIndex = nextIdx;
      _resetExerciseTracking();
      _statusMessage =
          '${finished.title} concluído! Próximo: ${currentExercise.title}.';
    } else {
      _statusMessage = '${finished.title} concluído!';
    }
  }

  int? _findNextIncompleteIndex(int fromIndex) {
    for (var i = fromIndex + 1; i < _exercises.length; i++) {
      if (!_completedIds.contains(_exercises[i].id)) return i;
    }
    for (var i = 0; i < fromIndex; i++) {
      if (!_completedIds.contains(_exercises[i].id)) return i;
    }
    return null;
  }

  /// Restaura o progresso persistido (ids concluídos e último índice).
  void restoreProgress({
    required Iterable<String> completedIds,
    required int currentIndex,
  }) {
    _completedIds.clear();
    for (final raw in completedIds) {
      for (final id in TrainingExerciseId.values) {
        if (id.name == raw) {
          _completedIds.add(id);
          break;
        }
      }
    }
    _currentIndex = currentIndex.clamp(0, _exercises.length - 1).toInt();
    _resetExerciseTracking();
    if (_completedIds.contains(currentExercise.id)) {
      _progress = 1.0;
      _statusMessage = '${currentExercise.title} já concluído.';
    } else {
      _statusMessage = currentExercise.instruction;
    }
  }

  /// Seleciona manualmente um exercício pelo índice (`0..exercises.length - 1`).
  void selectExercise(int index) {
    if (index < 0 || index >= _exercises.length) {
      throw RangeError.index(index, _exercises, 'index');
    }
    _currentIndex = index;
    _resetExerciseTracking();
    if (_completedIds.contains(currentExercise.id)) {
      _progress = 1.0;
      _statusMessage = '${currentExercise.title} já concluído.';
    } else {
      _statusMessage = currentExercise.instruction;
    }
  }

  /// Avança para o próximo exercício da lista (circular no final).
  void nextExercise() {
    final next = (_currentIndex + 1) % _exercises.length;
    selectExercise(next);
  }

  /// Reinicia todo o progresso do treino guiado.
  void reset() {
    _completedIds.clear();
    _currentIndex = 0;
    _resetExerciseTracking();
    _statusMessage = currentExercise.instruction;
  }

  void _resetExerciseTracking() {
    _progress = 0.0;
    _hoverAccumSec = 0.0;
    _turnAccumDeg = 0.0;
    _lastHeadingDeg = null;
    _acroRotationAccumRad = 0.0;
    _lastRollRad = null;
    _lastPitchRad = null;
    _acroReachedInverted = false;
  }

  static double _shortestAngleDeltaDeg(double fromDeg, double toDeg) {
    var diff = (toDeg - fromDeg) % 360.0;
    if (diff > 180.0) diff -= 360.0;
    if (diff < -180.0) diff += 360.0;
    return diff;
  }

  static double _shortestAngleDeltaRad(double fromRad, double toRad) {
    var diff = (toRad - fromRad) % (2.0 * math.pi);
    if (diff > math.pi) diff -= 2.0 * math.pi;
    if (diff < -math.pi) diff += 2.0 * math.pi;
    return diff;
  }
}

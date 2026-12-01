import 'dart:math' as math;

import 'package:drone_simulator/models/race_course.dart';

/// Estado da corrida de portais.
enum RaceStatus { ready, countdown, racing, finished, failed }

/// Controla progresso, pontuação, combo, Time Attack e recordes de um circuito.
class RaceManager {
  final RaceCourse course;
  final bool timeAttackMode;
  final void Function(int combo, int gatesCleared)? onGatePassed;
  final void Function(RaceManager manager)? onFinished;

  /// Disparado durante o semáforo de largada: `3`, `2`, `1` e `0` (`GO!`).
  final void Function(int secondsRemaining)? onCountdownTick;

  /// Disparado quando um portal é perdido/pulado (+3.0s de penalidade).
  final void Function(int missedGateIndex, double penaltySeconds)? onGateMissed;

  RaceStatus status = RaceStatus.ready;
  int currentGateIndex = 0;
  int gatesCleared = 0;
  double elapsedSeconds = 0.0;
  double remainingSeconds = 0.0;
  double countdownRemaining = 0.0;
  double score = 0.0;
  int combo = 1;
  int bestCombo = 1;
  double timeSinceLastGate = 0.0;
  int missedGatesCount = 0;
  double penaltySeconds = 0.0;
  int lastPassedGateIndex = -1;

  /// Melhor tempo por mapa (mapId → segundos).
  final Map<String, double> bestTimes = {};

  /// Precisão radial no último portal cruzado (0.0 na borda .. 1.0 no centro).
  double lastGateAccuracy = 0.0;

  bool _hasPrevPos = false;
  double _prevX = 0.0;
  double _prevY = 0.0;
  double _prevZ = 0.0;
  int _lastCountdownAnnounced = 0;
  bool _lastWithCountdown = false;

  static const double comboWindowSeconds = 6.0;
  static const int maxCombo = 5;
  static const double initialTimeAttackSeconds = 25.0;
  static const double maxTimeAttackSeconds = 35.0;
  static const double planeSlabTolerance = 0.65;
  static const double teleportThresholdMeters = 15.0;
  static const double countdownDurationSeconds = 3.0;
  static const double missedGatePenaltySeconds = 3.0;

  RaceManager({
    required this.course,
    this.timeAttackMode = false,
    this.onGatePassed,
    this.onFinished,
    this.onCountdownTick,
    this.onGateMissed,
  });

  int get totalGates => course.gates.length;

  /// Quantidade de portais efetivamente cruzados na sessão.
  int get crossedCount => gatesCleared;

  /// Em Time Attack, recorde/recompensa só valem se ao menos um portal foi
  /// cruzado.
  bool get canSaveTimeAttackRecord => !timeAttackMode || gatesCleared > 0;

  bool get isCountdown => status == RaceStatus.countdown;
  bool get isRacing => status == RaceStatus.racing;
  bool get isFinished => status == RaceStatus.finished;
  bool get isFailed => status == RaceStatus.failed;
  bool get lastGateWasClean => lastGateAccuracy >= 0.65;

  RaceGate? get activeGate =>
      currentGateIndex < course.gates.length
          ? course.gates[currentGateIndex]
          : null;

  /// Portal de referência para respawn após crash (último passado ou largada).
  RaceGate? get respawnGate {
    if (course.gates.isEmpty) return null;
    if (lastPassedGateIndex >= 0 && lastPassedGateIndex < course.gates.length) {
      return course.gates[lastPassedGateIndex];
    }
    return course.gates.first;
  }

  /// Recorde atual do circuito (segundos) ou null.
  double? get bestTime => bestTimes[course.mapId];

  /// Distância 3D até o centro do próximo portal.
  double distanceToNextGate(double x, double y, double z) {
    final gate = activeGate;
    if (gate == null) return 0.0;
    final dx = gate.x - x;
    final dy = gate.y - y;
    final dz = gate.z - z;
    return math.sqrt(dx * dx + dy * dy + dz * dz);
  }

  void start({bool withCountdown = false}) {
    _lastWithCountdown = withCountdown;
    status = withCountdown ? RaceStatus.countdown : RaceStatus.racing;
    countdownRemaining = withCountdown ? countdownDurationSeconds : 0.0;
    _lastCountdownAnnounced = withCountdown ? countdownDurationSeconds.ceil() : 0;
    currentGateIndex = 0;
    gatesCleared = 0;
    elapsedSeconds = 0.0;
    remainingSeconds = timeAttackMode ? initialTimeAttackSeconds : 0.0;
    score = 0.0;
    combo = 1;
    bestCombo = 1;
    timeSinceLastGate = 0.0;
    lastGateAccuracy = 0.0;
    missedGatesCount = 0;
    penaltySeconds = 0.0;
    lastPassedGateIndex = -1;
    _hasPrevPos = false;
    _prevX = 0.0;
    _prevY = 0.0;
    _prevZ = 0.0;
    if (withCountdown) {
      onCountdownTick?.call(_lastCountdownAnnounced);
    }
  }

  /// Reinicia no mesmo circuito (usado após crash ou vitória).
  void restart({bool? withCountdown}) =>
      start(withCountdown: withCountdown ?? _lastWithCountdown);

  ({bool passed, double accuracy, bool crossedPlaneOutside}) _didCrossGate(
    RaceGate gate,
    double x,
    double y,
    double z,
  ) {
    final dCurr = gate.signedPlaneDistance(x, y);

    final dx = x - _prevX;
    final dy = y - _prevY;
    final dz = z - _prevZ;
    final segSq = dx * dx + dy * dy + dz * dz;
    final isTeleport =
        !_hasPrevPos || segSq > teleportThresholdMeters * teleportThresholdMeters;

    if (_hasPrevPos) {
      final dPrev = gate.signedPlaneDistance(_prevX, _prevY);
      final crossedPlane =
          (dPrev < 0.0 && dCurr >= 0.0) || (dPrev > 0.0 && dCurr <= 0.0);
      if (crossedPlane) {
        final denom = dPrev - dCurr;
        final t = denom.abs() > 1e-9 ? (dPrev / denom).clamp(0.0, 1.0) : 0.0;
        final hitX = _prevX + (x - _prevX) * t;
        final hitY = _prevY + (y - _prevY) * t;
        final hitZ = _prevZ + (z - _prevZ) * t;
        final radial = gate.inPlaneRadius(hitX, hitY, hitZ);
        if (radial <= gate.radius) {
          return (
            passed: true,
            accuracy: (1.0 - radial / gate.radius).clamp(0.0, 1.0),
            crossedPlaneOutside: false,
          );
        }
        if (!isTeleport &&
            radial > gate.radius * 2.0 &&
            radial <= gate.radius * 6.0) {
          return (
            passed: false,
            accuracy: 0.0,
            crossedPlaneOutside: true,
          );
        }
      }
    }

    // Fallback para primeiro frame ou teleporte direto sobre o portal.
    if (isTeleport) {
      if (dCurr.abs() <= planeSlabTolerance) {
        final radial = gate.inPlaneRadius(x, y, z);
        if (radial <= gate.radius) {
          return (
            passed: true,
            accuracy: (1.0 - radial / gate.radius).clamp(0.0, 1.0),
            crossedPlaneOutside: false,
          );
        }
      }
    }

    return (passed: false, accuracy: 0.0, crossedPlaneOutside: false);
  }

  void _recordMissedGate(int gateIdx) {
    missedGatesCount++;
    penaltySeconds += missedGatePenaltySeconds;
    elapsedSeconds += missedGatePenaltySeconds;
    combo = 1;
    onGateMissed?.call(gateIdx, missedGatePenaltySeconds);
  }

  void _completeGatePass(double accuracy, double speedKmh) {
    lastGateAccuracy = accuracy;
    lastPassedGateIndex = currentGateIndex;

    final speedBonus = (speedKmh * 2.0).roundToDouble().clamp(0.0, 400.0);
    final diffMult = switch (course.difficulty) {
      CourseDifficulty.easy => 0.9,
      CourseDifficulty.medium => 1.0,
      CourseDifficulty.pro => 1.25,
    };
    score += (100.0 * combo + speedBonus) * diffMult;

    combo = timeSinceLastGate <= comboWindowSeconds
        ? math.min(combo + 1, maxCombo)
        : 1;
    bestCombo = math.max(bestCombo, combo);
    timeSinceLastGate = 0.0;
    gatesCleared++;

    onGatePassed?.call(combo, gatesCleared);

    if (timeAttackMode) {
      final delta = switch (course.difficulty) {
        CourseDifficulty.easy => 0.5,
        CourseDifficulty.medium => 0.0,
        CourseDifficulty.pro => -0.5,
      };
      final minBonus = course.difficulty == CourseDifficulty.medium ? 2.6 : 2.0;
      final maxBonus = course.difficulty == CourseDifficulty.medium ? 4.5 : 5.5;
      final bonusSeconds =
          (4.5 - gatesCleared * 0.05 + delta).clamp(minBonus, maxBonus);
      remainingSeconds =
          math.min(maxTimeAttackSeconds, remainingSeconds + bonusSeconds);
      currentGateIndex = (currentGateIndex + 1) % course.gates.length;
      return;
    }

    currentGateIndex++;
    _checkFinished();
  }

  void _checkFinished() {
    if (!timeAttackMode && currentGateIndex >= course.gates.length) {
      status = RaceStatus.finished;
      final previousBest = bestTimes[course.mapId];
      if (previousBest == null || elapsedSeconds < previousBest) {
        bestTimes[course.mapId] = elapsedSeconds;
      }
      onFinished?.call(this);
    }
  }

  /// Avança a corrida. Deve ser chamado a cada frame.
  void update({
    required double dt,
    required double x,
    required double y,
    required double z,
    required double speedKmh,
    required bool crashed,
  }) {
    if (status == RaceStatus.countdown) {
      _prevX = x;
      _prevY = y;
      _prevZ = z;
      _hasPrevPos = true;
      countdownRemaining = math.max(0.0, countdownRemaining - dt);
      if (countdownRemaining <= 0.0) {
        status = RaceStatus.racing;
        _lastCountdownAnnounced = 0;
        onCountdownTick?.call(0);
      } else {
        final ceilSec = countdownRemaining.ceil();
        if (ceilSec < _lastCountdownAnnounced && ceilSec > 0) {
          _lastCountdownAnnounced = ceilSec;
          onCountdownTick?.call(ceilSec);
        }
      }
      return;
    }

    if (status != RaceStatus.racing) return;

    elapsedSeconds += dt;
    timeSinceLastGate += dt;
    if (timeAttackMode) {
      remainingSeconds = math.max(0.0, remainingSeconds - dt);
    }

    if (crashed) {
      status = RaceStatus.failed;
      _prevX = x;
      _prevY = y;
      _prevZ = z;
      _hasPrevPos = true;
      return;
    }

    if (timeAttackMode && remainingSeconds <= 0.0) {
      status = RaceStatus.finished;
      onFinished?.call(this);
      _prevX = x;
      _prevY = y;
      _prevZ = z;
      _hasPrevPos = true;
      return;
    }

    final gate = activeGate;
    if (gate == null) {
      _prevX = x;
      _prevY = y;
      _prevZ = z;
      _hasPrevPos = true;
      return;
    }

    final check = _didCrossGate(gate, x, y, z);

    if (check.passed) {
      _prevX = x;
      _prevY = y;
      _prevZ = z;
      _hasPrevPos = true;
      _completeGatePass(check.accuracy, speedKmh);
      return;
    }

    // Verifica se o piloto pulou o portal atual e cruzou um portal futuro (lookahead 1..2).
    final maxLookahead = math.min(2, course.gates.length - 1);
    for (var offset = 1; offset <= maxLookahead; offset++) {
      final futureIdx = timeAttackMode
          ? (currentGateIndex + offset) % course.gates.length
          : currentGateIndex + offset;
      if (!timeAttackMode && futureIdx >= course.gates.length) break;
      final futureCheck = _didCrossGate(course.gates[futureIdx], x, y, z);
      if (futureCheck.passed) {
        for (var skip = 0; skip < offset; skip++) {
          final skippedIdx = timeAttackMode
              ? (currentGateIndex + skip) % course.gates.length
              : currentGateIndex + skip;
          _recordMissedGate(skippedIdx);
        }
        currentGateIndex = futureIdx;
        _prevX = x;
        _prevY = y;
        _prevZ = z;
        _hasPrevPos = true;
        _completeGatePass(futureCheck.accuracy, speedKmh);
        return;
      }
    }

    _prevX = x;
    _prevY = y;
    _prevZ = z;
    _hasPrevPos = true;

    // Passou pelo plano do portal atual muito longe do centro (portal perdido).
    if (check.crossedPlaneOutside) {
      _recordMissedGate(currentGateIndex);
      if (timeAttackMode) {
        currentGateIndex = (currentGateIndex + 1) % course.gates.length;
      } else {
        currentGateIndex++;
        _checkFinished();
      }
    }
  }
}

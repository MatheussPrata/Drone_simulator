import 'dart:math' as math;

import 'package:drone_simulator/models/radio.dart';
import 'package:drone_simulator/models/world_obstacle.dart';
import 'package:drone_simulator/simulation/mission_manager.dart';

/// Resultado da avaliação de cobertura de rádio de uma missão aérea.
class MissionRadioAssessment {
  final AerialMission mission;
  final bool isEligible;
  final double maxCheckpointDistanceM;
  final double requiredRadioRangeM;
  final double currentRadioRangeM;
  final double worstPointSignalPercent;
  final List<int> outOfRangeCheckpointIndices;
  final String? recommendedRadioId;
  final String statusReason;

  const MissionRadioAssessment({
    required this.mission,
    required this.isEligible,
    required this.maxCheckpointDistanceM,
    required this.requiredRadioRangeM,
    required this.currentRadioRangeM,
    required this.worstPointSignalPercent,
    required this.outOfRangeCheckpointIndices,
    required this.recommendedRadioId,
    required this.statusReason,
  });

  @override
  String toString() =>
      'MissionRadioAssessment(${mission.id}, eligible=$isEligible, '
      'required=${requiredRadioRangeM.toStringAsFixed(1)}m, '
      'current=${currentRadioRangeM.toStringAsFixed(1)}m)';
}

/// Avalia se o rádio equipado cobre todos os pontos de uma missão aérea,
/// considerando distância 3D ao Home, obstáculos no caminho e penetração.
class MissionRadioEvaluator {
  const MissionRadioEvaluator._();

  static const double _homeX = 0.0;
  static const double _homeY = 0.0;
  static const double _homeZ = 1.5;

  static const int _losSamples = 40;

  static MissionRadioAssessment evaluate({
    required AerialMission mission,
    required RadioModel radio,
    required int radioLevel,
    required List<WorldObstacle> obstacles,
    double safetyMarginFactor = 1.10,
  }) {
    final points = _collectPoints(mission, obstacles);
    final currentRange = radio.rangeForLevel(radioLevel);
    final current = _evaluateForRadio(
      points: points,
      radio: radio,
      radioLevel: radioLevel,
      safetyMarginFactor: safetyMarginFactor,
    );

    final outOfRangeIndices = <int>[...current.outOfRangeCheckpointIndices]
      ..sort();

    String? recommendedId;
    String statusReason;

    if (current.isEligible) {
      statusReason = 'Missão dentro do alcance do rádio (sinal mínimo estimado '
          '${current.worstSignalPercent.toStringAsFixed(0)}%).';
    } else {
      final recommendation = _recommendRadio(
        points: points,
        currentRadio: radio,
        currentLevel: radioLevel,
        safetyMarginFactor: safetyMarginFactor,
      );
      recommendedId = recommendation?.radio.id;
      statusReason = _buildBlockedReason(
        requiredRangeM: current.requiredRangeM,
        currentRangeM: currentRange,
        recommended: recommendation,
        currentRadio: radio,
      );
    }

    return MissionRadioAssessment(
      mission: mission,
      isEligible: current.isEligible,
      maxCheckpointDistanceM: current.maxDistanceM,
      requiredRadioRangeM: current.requiredRangeM,
      currentRadioRangeM: currentRange,
      worstPointSignalPercent: current.worstSignalPercent,
      outOfRangeCheckpointIndices: List<int>.unmodifiable(outOfRangeIndices),
      recommendedRadioId: recommendedId,
      statusReason: statusReason,
    );
  }

  // ─────────────────────────────────────────────────────────────
  // Geometria dos pontos e bloqueio de linha de visada
  // ─────────────────────────────────────────────────────────────

  static List<_MissionPoint> _collectPoints(
    AerialMission mission,
    List<WorldObstacle> obstacles,
  ) {
    final result = <_MissionPoint>[];
    for (final cp in mission.checkpoints) {
      result.add(_buildPoint(cp.index, cp.x, cp.y, cp.z, obstacles));
      final sx = cp.subjectX;
      final sy = cp.subjectY;
      final sz = cp.subjectZ;
      if (sx != null && sy != null && sz != null) {
        result.add(_buildPoint(cp.index, sx, sy, sz, obstacles));
      }
    }
    return result;
  }

  static _MissionPoint _buildPoint(
    int index,
    double x,
    double y,
    double z,
    List<WorldObstacle> obstacles,
  ) {
    final dx = x - _homeX;
    final dy = y - _homeY;
    final dz = z - _homeZ;
    final dist = math.sqrt(dx * dx + dy * dy + dz * dz);
    final blocked = _countBlockingObstacles(x, y, z, obstacles);
    return _MissionPoint(
      index: index,
      x: x,
      y: y,
      z: z,
      distanceM: dist,
      blockedCount: blocked,
    );
  }

  /// Conta quantos obstáculos interceptam a linha de visada entre o Home e o
  /// ponto informado. A amostragem é feita em 3D e respeita [baseHeight] e
  /// [height] (pontes/pórticos deixam a LOS passar por baixo ou por cima).
  static int _countBlockingObstacles(
    double targetX,
    double targetY,
    double targetZ,
    List<WorldObstacle> obstacles,
  ) {
    var blocked = 0;
    for (final raw in obstacles) {
      final obstacle = raw.atTime(0.0);
      // Um alvo sobre o próprio obstáculo (ex.: filmar o topo de uma torre)
      // não deve contar como bloqueio do próprio marco.
      if (obstacle.coversPoint(targetX, targetY) &&
          targetZ <= obstacle.height + 1.0 &&
          targetZ >= obstacle.baseHeight - 1.0) {
        continue;
      }
      if (_obstacleBlocksSegment(obstacle, targetX, targetY, targetZ)) {
        blocked++;
      }
    }
    return blocked;
  }

  static bool _obstacleBlocksSegment(
    WorldObstacle obstacle,
    double targetX,
    double targetY,
    double targetZ,
  ) {
    for (var i = 1; i < _losSamples; i++) {
      final t = i / _losSamples;
      if (t < 0.04 || t > 0.96) continue;
      final px = _homeX + (targetX - _homeX) * t;
      final py = _homeY + (targetY - _homeY) * t;
      final pz = _homeZ + (targetZ - _homeZ) * t;
      if (_pointInsideObstacle(obstacle, px, py, pz)) {
        return true;
      }
    }
    return false;
  }

  static bool _pointInsideObstacle(
    WorldObstacle obstacle,
    double px,
    double py,
    double pz,
  ) {
    if (pz < obstacle.baseHeight || pz > obstacle.height) return false;
    if (obstacle.isCylindrical) {
      final dx = px - obstacle.x;
      final dy = py - obstacle.y;
      return (dx * dx + dy * dy) <= obstacle.radius * obstacle.radius;
    }
    return (px - obstacle.x).abs() <= obstacle.width / 2.0 &&
        (py - obstacle.y).abs() <= obstacle.depth / 2.0;
  }

  static double _penaltyFor(int blockedCount) =>
      (blockedCount * 0.14).clamp(0.0, 0.55);

  static _RadioEvaluation _evaluateForRadio({
    required List<_MissionPoint> points,
    required RadioModel radio,
    required int radioLevel,
    required double safetyMarginFactor,
  }) {
    final range = radio.rangeForLevel(radioLevel);
    final penetration = radio.obstaclePenetration.clamp(0.0, 1.0);

    var maxDistance = 0.0;
    var requiredRange = 0.0;
    var worstSignal = 100.0;
    var eligible = true;
    final outOfRange = <int>{};

    for (final point in points) {
      if (point.distanceM > maxDistance) maxDistance = point.distanceM;

      final penalty = _penaltyFor(point.blockedCount);
      final attenuation = 1.0 - penalty * (1.0 - penetration);
      final denom = attenuation.clamp(0.05, 1.0);
      final effectiveRange = range * denom;
      final required = point.distanceM * safetyMarginFactor / denom;
      if (required > requiredRange) requiredRange = required;

      final needed = point.distanceM * safetyMarginFactor;
      if (effectiveRange <= 0.0001 || needed > effectiveRange + 1e-9) {
        eligible = false;
        outOfRange.add(point.index);
      }

      final signal = effectiveRange <= 0.0001
          ? 0.0
          : ((1.0 - needed / effectiveRange).clamp(0.0, 1.0) * 100.0);
      if (signal < worstSignal) worstSignal = signal;
    }

    if (points.isEmpty) {
      worstSignal = 100.0;
    }

    return _RadioEvaluation(
      isEligible: eligible,
      maxDistanceM: maxDistance,
      requiredRangeM: requiredRange,
      worstSignalPercent: worstSignal.clamp(0.0, 100.0),
      outOfRangeCheckpointIndices: outOfRange,
    );
  }

  static _Recommendation? _recommendRadio({
    required List<_MissionPoint> points,
    required RadioModel currentRadio,
    required int currentLevel,
    required double safetyMarginFactor,
  }) {
    _Recommendation? best;
    for (final candidate in RadioCatalog.radios) {
      final maxLevel =
          candidate.maxUpgradeLevel < 1 ? 1 : candidate.maxUpgradeLevel;
      for (var level = 1; level <= maxLevel; level++) {
        final evaluation = _evaluateForRadio(
          points: points,
          radio: candidate,
          radioLevel: level,
          safetyMarginFactor: safetyMarginFactor,
        );
        if (!evaluation.isEligible) continue;

        final isUpgradeOfCurrent = candidate.id == currentRadio.id;
        final levelPenalty =
            isUpgradeOfCurrent && level <= currentLevel ? 1 : 0;
        final candidateRec = _Recommendation(
          radio: candidate,
          level: level,
          price: candidate.priceCoins,
          levelPenalty: levelPenalty,
        );

        if (best == null || candidateRec.isBetterThan(best)) {
          best = candidateRec;
        }
      }
    }
    return best;
  }

  static String _buildBlockedReason({
    required double requiredRangeM,
    required double currentRangeM,
    required _Recommendation? recommended,
    required RadioModel currentRadio,
  }) {
    final required = requiredRangeM.round();
    final current = currentRangeM.round();
    if (recommended == null) {
      return 'Requer alcance ≥ ${required}m (atual: ${current}m — '
          'nenhum rádio do catálogo cobre esta missão).';
    }
    if (recommended.radio.id == currentRadio.id) {
      return 'Requer alcance ≥ ${required}m (atual: ${current}m — '
          'melhore o rádio na Oficina: faça upgrade do '
          '${recommended.radio.name} para o nível ${recommended.level}).';
    }
    return 'Requer alcance ≥ ${required}m (atual: ${current}m — '
        'equipe ${recommended.radio.name} na Oficina).';
  }
}

/// Fonte única de verdade para a elegibilidade de missões aéreas.
///
/// Missões legadas mantêm o acesso histórico sem o gate de rádio. Todo o
/// restante precisa caber no alcance do rádio equipado (considerando obstáculos
/// e penetração). As telas e o controlador devem consultar esta classe em vez
/// de duplicar listas de IDs.
class MissionEligibilityService {
  const MissionEligibilityService._();

  /// IDs de missões legadas isentas do gate de rádio.
  static const Set<String> legacyMissionIds = {
    'circuit_4gates',
    'perimeter_scan',
    'runway_run',
    'fpv_slalom',
    'industrial_slalom',
    'porto_long_range',
    'alpine_panorama',
    'tower_inspection',
    'roof_precision_landing',
    'nfz_safe_patrol',
  };

  static bool isLegacyMissionId(String missionId) =>
      legacyMissionIds.contains(missionId);

  static bool isLegacyMission(AerialMission mission) =>
      isLegacyMissionId(mission.id);

  /// Missões legadas não exigem cobertura de rádio; as demais exigem.
  static bool requiresRadioGate(AerialMission mission) =>
      !isLegacyMission(mission);

  /// Avalia o gate de rádio respeitando a isenção das missões legadas.
  static bool isEligible({
    required AerialMission mission,
    required RadioModel radio,
    required int radioLevel,
    required List<WorldObstacle> obstacles,
    double safetyMarginFactor = 1.10,
  }) {
    if (!requiresRadioGate(mission)) return true;
    return MissionRadioEvaluator.evaluate(
      mission: mission,
      radio: radio,
      radioLevel: radioLevel,
      obstacles: obstacles,
      safetyMarginFactor: safetyMarginFactor,
    ).isEligible;
  }
}

class _MissionPoint {
  final int index;
  final double x;
  final double y;
  final double z;
  final double distanceM;
  final int blockedCount;

  const _MissionPoint({
    required this.index,
    required this.x,
    required this.y,
    required this.z,
    required this.distanceM,
    required this.blockedCount,
  });
}

class _RadioEvaluation {
  final bool isEligible;
  final double maxDistanceM;
  final double requiredRangeM;
  final double worstSignalPercent;
  final Set<int> outOfRangeCheckpointIndices;

  const _RadioEvaluation({
    required this.isEligible,
    required this.maxDistanceM,
    required this.requiredRangeM,
    required this.worstSignalPercent,
    required this.outOfRangeCheckpointIndices,
  });
}

class _Recommendation {
  final RadioModel radio;
  final int level;
  final int price;
  final int levelPenalty;

  const _Recommendation({
    required this.radio,
    required this.level,
    required this.price,
    required this.levelPenalty,
  });

  bool isBetterThan(_Recommendation other) {
    if (price != other.price) return price < other.price;
    if (levelPenalty != other.levelPenalty) {
      return levelPenalty < other.levelPenalty;
    }
    if (radio.tier != other.radio.tier) return radio.tier < other.radio.tier;
    return level < other.level;
  }
}

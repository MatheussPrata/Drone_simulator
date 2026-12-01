import 'dart:math' as math;

import 'package:drone_simulator/models/flight_map.dart';
import 'package:drone_simulator/models/mission_objective.dart';
import 'package:drone_simulator/models/time_of_day_preset.dart';
import 'package:drone_simulator/models/weather_profile.dart';
import 'package:drone_simulator/simulation/mission_manager.dart';

/// Contrato diário gerado deterministicamente pela data e mapas liberados.
class DailyContract {
  final String id;
  final String dateKey;
  final CampaignMissionDef mission;
  final int bonusCoins;
  final int bonusXp;

  const DailyContract({
    required this.id,
    required this.dateKey,
    required this.mission,
    required this.bonusCoins,
    required this.bonusXp,
  });
}

/// Gerador determinístico de Contratos Diários para rejogabilidade pós-campanha.
class DailyContractGenerator {
  DailyContractGenerator._();

  static String dateKeyFor(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y$m$d';
  }

  static DailyContract generateForDate(
    DateTime date, {
    List<String> unlockedMapIds = const <String>['distrito_urbano'],
  }) {
    final dateKey = dateKeyFor(date);
    final seed = date.year * 10000 + date.month * 100 + date.day;
    final rng = math.Random(seed);

    final candidates = unlockedMapIds.isNotEmpty
        ? unlockedMapIds
        : const <String>['distrito_urbano'];
    final mapId = candidates[rng.nextInt(candidates.length)];
    final map = FlightMap.availableMaps.firstWhere(
      (m) => m.id == mapId,
      orElse: () => FlightMap.dronePark,
    );

    final usePatrol = rng.nextBool();
    final angle1 = rng.nextDouble() * math.pi * 2.0;
    final angle2 = angle1 + math.pi * (0.65 + rng.nextDouble() * 0.5);
    final r1 = 45.0 + rng.nextDouble() * 35.0;
    final r2 = 50.0 + rng.nextDouble() * 40.0;

    final objectives = <MissionObjective>[
      MissionObjective(
        id: 'daily_${dateKey}_1',
        type: usePatrol
            ? MissionObjectiveType.stealthNfz
            : MissionObjectiveType.reachWaypoint,
        label: 'Setor Alfa',
        x: (math.cos(angle1) * r1).roundToDouble(),
        y: (math.sin(angle1) * r1).roundToDouble(),
        z: 14.0 + rng.nextInt(10),
        radiusM: 7.5,
      ),
      MissionObjective(
        id: 'daily_${dateKey}_2',
        type: MissionObjectiveType.hoverInspect,
        label: 'Inspeção Tática',
        x: (math.cos(angle2) * r2).roundToDouble(),
        y: (math.sin(angle2) * r2).roundToDouble(),
        z: 18.0 + rng.nextInt(12),
        radiusM: 7.0,
        holdSeconds: 2.5,
      ),
      MissionObjective(
        id: 'daily_${dateKey}_3',
        type: MissionObjectiveType.returnHome,
        label: 'Pouso na Base',
        x: 0.0,
        y: 0.0,
        z: 0.5,
        radiusM: 6.5,
        requireLanding: true,
      ),
    ];

    final weather =
        rng.nextInt(3) == 0 ? WeatherPreset.windy : WeatherPreset.clear;
    final timeOfDay =
        rng.nextInt(4) == 0 ? TimeOfDayPreset.sunset : TimeOfDayPreset.day;
    final bonusCoins = 160 + rng.nextInt(4) * 20;
    final bonusXp = 65 + rng.nextInt(3) * 15;

    final mission = CampaignMissionDef(
      id: 'daily_$dateKey',
      chapterId: 'daily_contracts',
      order: 0,
      mapId: map.id,
      name: 'Contrato Diário · ${map.name}',
      description: usePatrol
          ? 'Patrulha tática diária sem invadir NFZ, com inspeção e retorno à base.'
          : 'Reconhecimento diário em ${map.name} com inspeção aérea e pouso.',
      kind: usePatrol ? MissionKind.noFlyPatrol : MissionKind.towerInspection,
      timeLimitSeconds: 165.0,
      targetTimeSeconds: 80.0,
      twoStarMaxSeconds: 105.0,
      threeStarMaxSeconds: 70.0,
      weatherPreset: weather,
      timeOfDayPreset: timeOfDay,
      forbidNoFlyZone: usePatrol,
      tier: 1,
      minRadioRangeM: 90.0,
      objectives: objectives,
      rewardCoins: bonusCoins,
      rewardXp: bonusXp,
    );

    return DailyContract(
      id: mission.id,
      dateKey: dateKey,
      mission: mission,
      bonusCoins: bonusCoins,
      bonusXp: bonusXp,
    );
  }
}

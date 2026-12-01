import 'dart:convert';

import 'package:drone_simulator/models/time_of_day_preset.dart';
import 'package:drone_simulator/models/weather_profile.dart';
import 'package:drone_simulator/simulation/mission_manager.dart';

/// Blocos componíveis de objetivo para missões data-driven.
enum MissionObjectiveType {
  reachWaypoint,
  hoverInspect,
  precisionLand,
  pickupCargo,
  deliverCargo,
  filmSubject,
  stealthNfz,
  returnHome,
}

/// Objetivo atômico reutilizável dentro de uma missão da campanha.
class MissionObjective {
  final String id;
  final MissionObjectiveType type;
  final String label;
  final double x;
  final double y;
  final double z;
  final double radiusM;
  final double holdSeconds;
  final double maxSpeedMs;
  final double maxTiltDeg;
  final bool requireLanding;
  final double? subjectX;
  final double? subjectY;
  final double? subjectZ;
  final double filmingYawToleranceDeg;

  const MissionObjective({
    required this.id,
    required this.type,
    required this.label,
    required this.x,
    required this.y,
    required this.z,
    this.radiusM = 6.5,
    this.holdSeconds = 0.0,
    this.maxSpeedMs = 6.0,
    this.maxTiltDeg = 35.0,
    this.requireLanding = false,
    this.subjectX,
    this.subjectY,
    this.subjectZ,
    this.filmingYawToleranceDeg = 35.0,
  });

  CheckpointAction get _checkpointAction => switch (type) {
        MissionObjectiveType.reachWaypoint => CheckpointAction.flyThrough,
        MissionObjectiveType.stealthNfz => CheckpointAction.flyThrough,
        MissionObjectiveType.hoverInspect => CheckpointAction.hover,
        MissionObjectiveType.precisionLand => CheckpointAction.land,
        MissionObjectiveType.returnHome => CheckpointAction.land,
        MissionObjectiveType.pickupCargo => CheckpointAction.pickupCargo,
        MissionObjectiveType.deliverCargo => CheckpointAction.dropoffCargo,
        MissionObjectiveType.filmSubject => CheckpointAction.filmSubject,
      };

  bool get _effectiveRequireLanding =>
      requireLanding ||
      type == MissionObjectiveType.precisionLand ||
      type == MissionObjectiveType.returnHome;

  double get _effectiveHoverSec {
    if (holdSeconds > 0.0) return holdSeconds;
    return switch (type) {
      MissionObjectiveType.hoverInspect => 2.5,
      MissionObjectiveType.pickupCargo => 1.5,
      MissionObjectiveType.deliverCargo => 1.5,
      MissionObjectiveType.filmSubject => 4.0,
      _ => 0.0,
    };
  }

  /// Converte este objetivo para um [MissionCheckpoint] executável pelo [MissionManager].
  MissionCheckpoint toCheckpoint(int index) {
    return MissionCheckpoint(
      index: index,
      label: label,
      x: x,
      y: y,
      z: z,
      captureRadius: radiusM,
      requiredHoverSec: _effectiveHoverSec,
      requireLanding: _effectiveRequireLanding,
      action: _checkpointAction,
      subjectX: subjectX,
      subjectY: subjectY,
      subjectZ: subjectZ,
      filmingYawToleranceDeg: filmingYawToleranceDeg,
      filmingDurationSec:
          type == MissionObjectiveType.filmSubject ? _effectiveHoverSec : 5.0,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'type': type.name,
        'label': label,
        'x': x,
        'y': y,
        'z': z,
        'radiusM': radiusM,
        'holdSeconds': holdSeconds,
        'maxSpeedMs': maxSpeedMs,
        'maxTiltDeg': maxTiltDeg,
        'requireLanding': requireLanding,
        if (subjectX != null) 'subjectX': subjectX,
        if (subjectY != null) 'subjectY': subjectY,
        if (subjectZ != null) 'subjectZ': subjectZ,
        'filmingYawToleranceDeg': filmingYawToleranceDeg,
      };

  factory MissionObjective.fromJson(Map<String, dynamic> json) {
    final typeName = json['type']?.toString() ?? '';
    final parsedType = MissionObjectiveType.values.firstWhere(
      (e) => e.name == typeName,
      orElse: () => MissionObjectiveType.reachWaypoint,
    );
    return MissionObjective(
      id: json['id']?.toString() ?? 'obj',
      type: parsedType,
      label: json['label']?.toString() ?? 'Objetivo',
      x: (json['x'] as num?)?.toDouble() ?? 0.0,
      y: (json['y'] as num?)?.toDouble() ?? 0.0,
      z: (json['z'] as num?)?.toDouble() ?? 10.0,
      radiusM: (json['radiusM'] as num?)?.toDouble() ?? 6.5,
      holdSeconds: (json['holdSeconds'] as num?)?.toDouble() ?? 0.0,
      maxSpeedMs: (json['maxSpeedMs'] as num?)?.toDouble() ?? 6.0,
      maxTiltDeg: (json['maxTiltDeg'] as num?)?.toDouble() ?? 35.0,
      requireLanding: json['requireLanding'] == true,
      subjectX: (json['subjectX'] as num?)?.toDouble(),
      subjectY: (json['subjectY'] as num?)?.toDouble(),
      subjectZ: (json['subjectZ'] as num?)?.toDouble(),
      filmingYawToleranceDeg:
          (json['filmingYawToleranceDeg'] as num?)?.toDouble() ?? 35.0,
    );
  }
}

/// Definição serializável de missão de campanha (local JSON ou OTA).
class CampaignMissionDef {
  final String id;
  final String chapterId;
  final int order;
  final String mapId;
  final String name;
  final String description;
  final MissionKind kind;
  final double timeLimitSeconds;
  final double targetTimeSeconds;
  final double twoStarMaxSeconds;
  final double threeStarMaxSeconds;
  final WeatherPreset? weatherPreset;
  final TimeOfDayPreset? timeOfDayPreset;
  final bool forbidNoFlyZone;
  final double cargoMassKg;
  final String cargoLabel;
  final double maxDropoffSpeedMs;
  final int tier;
  final double minRadioRangeM;
  final List<MissionObjective> objectives;
  final int rewardCoins;
  final int rewardXp;
  final List<String> unlockedIds;
  final List<String> grantedItemIds;

  const CampaignMissionDef({
    required this.id,
    required this.chapterId,
    required this.order,
    required this.mapId,
    required this.name,
    required this.description,
    required this.kind,
    this.timeLimitSeconds = 180.0,
    this.targetTimeSeconds = 85.0,
    this.twoStarMaxSeconds = 110.0,
    this.threeStarMaxSeconds = 75.0,
    this.weatherPreset,
    this.timeOfDayPreset,
    this.forbidNoFlyZone = false,
    this.cargoMassKg = 0.0,
    this.cargoLabel = '',
    this.maxDropoffSpeedMs = 3.2,
    this.tier = 1,
    required this.objectives,
    this.rewardCoins = 120,
    this.rewardXp = 40,
    this.unlockedIds = const <String>[],
    this.grantedItemIds = const <String>[],
    this.minRadioRangeM = 150.0,
  });

  /// Calcula estrelas (1 a 3) com base no tempo concluído.
  int starsForTime(double elapsedSeconds) {
    if (elapsedSeconds <= threeStarMaxSeconds) return 3;
    if (elapsedSeconds <= twoStarMaxSeconds) return 2;
    return 1;
  }

  /// Converte para [AerialMission] compatível com o [MissionManager].
  AerialMission toAerialMission() {
    final checkpoints = <MissionCheckpoint>[
      for (int i = 0; i < objectives.length; i++) objectives[i].toCheckpoint(i),
    ];
    return AerialMission(
      id: id,
      mapId: mapId,
      name: name,
      description: description,
      kind: kind,
      checkpoints: checkpoints,
      forbidNoFlyZone: forbidNoFlyZone ||
          objectives.any((o) => o.type == MissionObjectiveType.stealthNfz),
      supportsAutopilot: true,
      targetTimeSec: targetTimeSeconds,
      cargoMassKg: cargoMassKg,
      cargoLabel: cargoLabel,
      maxDropoffSpeedMs: maxDropoffSpeedMs,
      tier: tier,
      timeLimitSec: timeLimitSeconds,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'chapterId': chapterId,
        'order': order,
        'mapId': mapId,
        'name': name,
        'description': description,
        'kind': kind.name,
        'timeLimitSeconds': timeLimitSeconds,
        'targetTimeSeconds': targetTimeSeconds,
        'twoStarMaxSeconds': twoStarMaxSeconds,
        'threeStarMaxSeconds': threeStarMaxSeconds,
        if (weatherPreset != null) 'weatherPreset': weatherPreset!.name,
        if (timeOfDayPreset != null) 'timeOfDayPreset': timeOfDayPreset!.name,
        'forbidNoFlyZone': forbidNoFlyZone,
        'cargoMassKg': cargoMassKg,
        'cargoLabel': cargoLabel,
        'maxDropoffSpeedMs': maxDropoffSpeedMs,
        'tier': tier,
        'minRadioRangeM': minRadioRangeM,
        'objectives': objectives.map((o) => o.toJson()).toList(),
        'rewardCoins': rewardCoins,
        'rewardXp': rewardXp,
        'unlockedIds': unlockedIds,
        'grantedItemIds': grantedItemIds,
      };

  factory CampaignMissionDef.fromJson(Map<String, dynamic> json) {
    final kindName = json['kind']?.toString() ?? '';
    final parsedKind = MissionKind.values.firstWhere(
      (e) => e.name == kindName,
      orElse: () => MissionKind.waypointRoute,
    );
    final weatherName = json['weatherPreset']?.toString();
    final parsedWeather = weatherName == null
        ? null
        : WeatherPreset.values.cast<WeatherPreset?>().firstWhere(
              (e) => e?.name == weatherName,
              orElse: () => null,
            );
    final timeName = json['timeOfDayPreset']?.toString();
    final parsedTime = timeName == null
        ? null
        : TimeOfDayPreset.values.cast<TimeOfDayPreset?>().firstWhere(
              (e) => e?.name == timeName,
              orElse: () => null,
            );
    final rawObjectives = (json['objectives'] as List<dynamic>?) ?? const [];
    return CampaignMissionDef(
      id: json['id']?.toString() ?? 'mission_unknown',
      chapterId: json['chapterId']?.toString() ?? 'cap1_distrito_urbano',
      order: (json['order'] as num?)?.toInt() ?? 1,
      mapId: json['mapId']?.toString() ?? 'distrito_urbano',
      name: json['name']?.toString() ?? 'Missão',
      description: json['description']?.toString() ?? '',
      kind: parsedKind,
      timeLimitSeconds: (json['timeLimitSeconds'] as num?)?.toDouble() ?? 180.0,
      targetTimeSeconds: (json['targetTimeSeconds'] as num?)?.toDouble() ?? 85.0,
      twoStarMaxSeconds:
          (json['twoStarMaxSeconds'] as num?)?.toDouble() ?? 110.0,
      threeStarMaxSeconds:
          (json['threeStarMaxSeconds'] as num?)?.toDouble() ?? 75.0,
      weatherPreset: parsedWeather,
      timeOfDayPreset: parsedTime,
      forbidNoFlyZone: json['forbidNoFlyZone'] == true,
      cargoMassKg: (json['cargoMassKg'] as num?)?.toDouble() ?? 0.0,
      cargoLabel: json['cargoLabel']?.toString() ?? '',
      maxDropoffSpeedMs:
          (json['maxDropoffSpeedMs'] as num?)?.toDouble() ?? 3.2,
      tier: (json['tier'] as num?)?.toInt() ?? 1,
      minRadioRangeM: (json['minRadioRangeM'] as num?)?.toDouble() ?? 150.0,
      objectives: rawObjectives
          .whereType<Map>()
          .map((e) => MissionObjective.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      rewardCoins: (json['rewardCoins'] as num?)?.toInt() ?? 120,
      rewardXp: (json['rewardXp'] as num?)?.toInt() ?? 40,
      unlockedIds: ((json['unlockedIds'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      grantedItemIds: ((json['grantedItemIds'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }

  static List<CampaignMissionDef> listFromJsonString(String rawJson) {
    final decoded = jsonDecode(rawJson);
    final List<dynamic> items;
    if (decoded is List) {
      items = decoded;
    } else if (decoded is Map && decoded['missions'] is List) {
      items = decoded['missions'] as List<dynamic>;
    } else {
      return const <CampaignMissionDef>[];
    }
    return items
        .whereType<Map>()
        .map((e) => CampaignMissionDef.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }
}

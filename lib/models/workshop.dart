import 'dart:math' as math;

import 'package:drone_simulator/models/drone_profile.dart';
import 'package:drone_simulator/models/race_course.dart';
import 'package:drone_simulator/models/radio.dart';
import 'package:drone_simulator/models/workshop_parts.dart';
import 'package:drone_simulator/simulation/mission_manager.dart';
import 'package:drone_simulator/simulation/quadrotor_physics_6dof.dart';

/// Tipo de chassi/estrutura do drone disponível na Oficina.
enum DroneFrameType {
  mini,
  cinewhoop,
  cinema,
  racer,
  freestyle,
  longrange,
  hexacopter,
  xclass,
}

/// Medalha conquistada em corridas e desafios cronometrados.
enum RaceMedal { none, bronze, silver, gold }

/// Modelo de drone vendido/liberado na Oficina.
class DroneModel {
  final String id;
  final String name;
  final String category;
  final String description;
  final DroneProfile profile;
  final DroneFrameType frameType;
  final int priceCoins;
  final bool unlockedByDefault;
  final String defaultLedHex;
  final String defaultArmHex;
  final double massMultiplier;
  final double thrustMultiplier;
  final double batteryMultiplier;
  final double speedRating;
  final double agilityRating;
  final double batteryRating;
  final double stabilityRating;

  const DroneModel({
    required this.id,
    required this.name,
    required this.category,
    required this.description,
    required this.profile,
    required this.frameType,
    required this.priceCoins,
    this.unlockedByDefault = false,
    required this.defaultLedHex,
    required this.defaultArmHex,
    this.massMultiplier = 1.0,
    this.thrustMultiplier = 1.0,
    this.batteryMultiplier = 1.0,
    required this.speedRating,
    required this.agilityRating,
    required this.batteryRating,
    required this.stabilityRating,
  });
}

/// Ratings normalizados [0..1] derivados diretamente dos parâmetros físicos.
class DroneStats {
  final double speed;
  final double agility;
  final double endurance;
  final double stability;

  const DroneStats({
    required this.speed,
    required this.agility,
    required this.endurance,
    required this.stability,
  });

  /// Compatibilidade com o antigo rótulo "Bateria" da Oficina.
  double get battery => endurance;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DroneStats &&
          speed == other.speed &&
          agility == other.agility &&
          endurance == other.endurance &&
          stability == other.stability;

  @override
  int get hashCode => Object.hash(speed, agility, endurance, stability);
}

/// Calcula os ratings da Garagem a partir da MESMA fonte usada pela física
/// 6-DoF ([QuadrotorPhysicsEngine.paramsForProfile]), garantindo que a ficha
/// técnica reflita de fato motor, hélice, câmera, bateria, GPS e modelo.
class DroneStatsCalculator {
  const DroneStatsCalculator._();

  static const double referenceSpeedMps = 46.0;
  static const double referenceAgility = 26.0;
  static const double referenceEnduranceWhPerKg = 62.0;
  static const double referenceDamping = 22.0;

  static double _normalize(double value, double reference) {
    if (reference <= 0.0) return 0.0;
    return (value / reference).clamp(0.0, 1.0).toDouble();
  }

  static DroneStats forModel(
    DroneModel model, {
    DroneTuning? tuning,
  }) {
    final params = QuadrotorPhysicsEngine.paramsForProfile(
      model.profile,
      tuning: tuning ?? const DroneTuning(),
      model: model,
    );

    final weightN = math.max(params.massKg * params.gravity, 1e-6);
    final thrustToWeight = params.maxTotalThrustN / weightN;
    final avgInertia = (params.inertia.x + params.inertia.y + params.inertia.z) /
        3.0;
    final horizontalDrag = math.max(
      (params.dragAreaCdA.x + params.dragAreaCdA.y) * 0.5,
      1e-6,
    );

    final terminalSpeedMps = math.sqrt(
      (2.0 * params.maxTotalThrustN) /
          (params.airDensitySeaLevel * horizontalDrag),
    );
    final speedFactor = thrustToWeight / (thrustToWeight + 1.0);
    final speedMps = terminalSpeedMps * speedFactor;

    final angularAccel = (params.maxTotalThrustN * params.armLengthM) /
        math.max(avgInertia, 1e-6);
    final agilityRaw = math.sqrt(math.max(angularAccel, 0.0)) /
        (1.0 + params.motorTimeConstantSec * 20.0);

    final enduranceRaw = params.batteryCapacityWh / math.max(params.massKg, 1e-6);

    final stabilityRaw =
        (params.angularDamping * 1000.0) / (1.0 + avgInertia * 10.0);

    return DroneStats(
      speed: _normalize(speedMps, referenceSpeedMps),
      agility: _normalize(agilityRaw, referenceAgility),
      endurance: _normalize(enduranceRaw, referenceEnduranceWhPerKg),
      stability: _normalize(stabilityRaw, referenceDamping),
    );
  }
}

/// Catálogo determinístico de drones da Oficina.
class WorkshopCatalog {
  static const bool kDefaultAllUnlocked = false;

  static bool defaultAllUnlocked = kDefaultAllUnlocked;

  static const List<DroneModel> defaultAll = [
    DroneModel(
      id: 'mini_scout',
      name: 'Mini Scout 249g',
      category: 'Compacto',
      description:
          'Drone leve e ágil, ideal para voos próximos e ambientes fechados.',
      profile: DroneProfile.mini249g,
      frameType: DroneFrameType.mini,
      priceCoins: 0,
      unlockedByDefault: true,
      defaultLedHex: '#00d4ff',
      defaultArmHex: '#181a1c',
      speedRating: 0.35,
      agilityRating: 0.45,
      batteryRating: 0.55,
      stabilityRating: 0.75,
    ),
    DroneModel(
      id: 'cine_whoop',
      name: 'CineWhoop 3.5"',
      category: 'Cine Indoor',
      description:
          'Hélices protegidas e voo suave para gravações internas com segurança.',
      profile: DroneProfile.mini249g,
      frameType: DroneFrameType.cinewhoop,
      priceCoins: 250,
      defaultLedHex: '#ff7a00',
      defaultArmHex: '#5c6773',
      massMultiplier: 1.15,
      batteryMultiplier: 0.92,
      speedRating: 0.28,
      agilityRating: 0.40,
      batteryRating: 0.45,
      stabilityRating: 0.85,
    ),
    DroneModel(
      id: 'pro_cine',
      name: 'Pro Cine 900g',
      category: 'Cinematográfico',
      description:
          'Plataforma estável para câmera profissional e tomadas cinematográficas.',
      profile: DroneProfile.proCine900g,
      frameType: DroneFrameType.cinema,
      priceCoins: 450,
      defaultLedHex: '#c04dff',
      defaultArmHex: '#d8e2ec',
      speedRating: 0.55,
      agilityRating: 0.55,
      batteryRating: 0.65,
      stabilityRating: 0.90,
    ),
    DroneModel(
      id: 'fpv_racer',
      name: 'Vortex 5" Racer',
      category: 'Corrida FPV',
      description:
          'Chassi de corrida responsivo, feito para circuitos e tempos baixos.',
      profile: DroneProfile.fpvRacer,
      frameType: DroneFrameType.racer,
      priceCoins: 600,
      defaultLedHex: '#ff2e4c',
      defaultArmHex: '#8b1e24',
      speedRating: 0.92,
      agilityRating: 0.90,
      batteryRating: 0.35,
      stabilityRating: 0.55,
    ),
    DroneModel(
      id: 'freestyle_apex',
      name: 'Apex 5" Freestyle',
      category: 'Estilo Livre',
      description:
          'Acrobacias e manobras com empuxo extra e resposta rápida nos comandos.',
      profile: DroneProfile.fpvRacer,
      frameType: DroneFrameType.freestyle,
      priceCoins: 850,
      defaultLedHex: '#00ff66',
      defaultArmHex: '#3b5239',
      massMultiplier: 1.08,
      thrustMultiplier: 1.06,
      speedRating: 0.88,
      agilityRating: 0.95,
      batteryRating: 0.45,
      stabilityRating: 0.65,
    ),
    DroneModel(
      id: 'long_range_7',
      name: 'Nomad 7" LR',
      category: 'Longo Alcance',
      description:
          'Autonomia estendida para travessias longas e missões de exploração.',
      profile: DroneProfile.proCine900g,
      frameType: DroneFrameType.longrange,
      priceCoins: 1100,
      defaultLedHex: '#ffd166',
      defaultArmHex: '#5c6773',
      thrustMultiplier: 1.18,
      batteryMultiplier: 1.35,
      speedRating: 0.72,
      agilityRating: 0.62,
      batteryRating: 0.92,
      stabilityRating: 0.80,
    ),
    DroneModel(
      id: 'heavy_hex',
      name: 'Titan Hexa-6',
      category: 'Carga Pesada',
      description:
          'Hexacóptero robusto com grande capacidade de carga e estabilidade.',
      profile: DroneProfile.proCine900g,
      frameType: DroneFrameType.hexacopter,
      priceCoins: 1500,
      defaultLedHex: '#ff7a00',
      defaultArmHex: '#181a1c',
      massMultiplier: 1.35,
      thrustMultiplier: 1.28,
      batteryMultiplier: 1.2,
      speedRating: 0.60,
      agilityRating: 0.45,
      batteryRating: 0.80,
      stabilityRating: 0.95,
    ),
    DroneModel(
      id: 'xclass_hyper',
      name: 'Hyperion X-Class',
      category: 'Protótipo Extremo',
      description:
          'Protótipo de alto desempenho com velocidade e potência extremas.',
      profile: DroneProfile.fpvRacer,
      frameType: DroneFrameType.xclass,
      priceCoins: 2200,
      defaultLedHex: '#ff2e4c',
      defaultArmHex: '#d8e2ec',
      massMultiplier: 1.25,
      thrustMultiplier: 1.22,
      batteryMultiplier: 1.1,
      speedRating: 0.98,
      agilityRating: 0.78,
      batteryRating: 0.55,
      stabilityRating: 0.60,
    ),
  ];

  static List<DroneModel> _all = defaultAll;

  static List<DroneModel> get all => _all;

  static Set<String> get defaultOwnedIds => Set<String>.unmodifiable({
        for (final model in _all)
          if (model.unlockedByDefault) model.id,
      });

  static void applyOverrides(List<DroneModel> drones) {
    if (drones.isNotEmpty) {
      _all = List<DroneModel>.unmodifiable(drones);
    }
  }

  static void resetToDefaults() {
    _all = defaultAll;
    defaultAllUnlocked = kDefaultAllUnlocked;
  }

  static DroneModel? byId(String id) {
    for (final model in _all) {
      if (model.id == id) return model;
    }
    return null;
  }

  static DroneModel defaultForProfile(DroneProfileType type) {
    for (final model in _all) {
      if (model.profile.type == type) return model;
    }
    return _all.first;
  }
}

/// Configuração econômica da Oficina.
class WorkshopEconomy {
  static const bool kDefaultInfiniteCoins = bool.fromEnvironment(
    'INFINITE_COINS',
    defaultValue: false,
  );

  static bool defaultInfiniteCoins = kDefaultInfiniteCoins;

  static void resetToDefaults() {
    defaultInfiniteCoins = kDefaultInfiniteCoins;
  }
}

/// Estado imutável da Oficina: moedas, drones possuídos, peças, tuning e rádio.
class WorkshopState {
  final int coins;
  final bool infiniteCoins;
  final Set<String> ownedDroneIds;
  final String selectedDroneModelId;
  final bool allDronesUnlocked;
  final Set<String> rewardedTrainingIds;
  final Set<String> ownedPartIds;
  final Map<String, DroneTuning> tuningByModelId;
  final RadioState radioState;
  final double? globalCameraFovDeg;

  WorkshopState({
    int coins = 0,
    bool? infiniteCoins,
    Set<String> ownedDroneIds = const {},
    String selectedDroneModelId = 'fpv_racer',
    bool? allDronesUnlocked,
    Set<String> rewardedTrainingIds = const {},
    Set<String> ownedPartIds = const {},
    Map<String, DroneTuning> tuningByModelId = const {},
    RadioState? radioState,
    double? globalCameraFovDeg,
  })  : coins = coins < 0 ? 0 : coins,
        infiniteCoins = infiniteCoins ?? WorkshopEconomy.defaultInfiniteCoins,
        allDronesUnlocked =
            allDronesUnlocked ?? WorkshopCatalog.defaultAllUnlocked,
        ownedDroneIds = _normalizeOwned(ownedDroneIds),
        selectedDroneModelId = _normalizeSelection(
          selectedDroneModelId,
          allDronesUnlocked ?? WorkshopCatalog.defaultAllUnlocked,
          _normalizeOwned(ownedDroneIds),
        ),
        rewardedTrainingIds = Set<String>.unmodifiable({
          for (final id in rewardedTrainingIds)
            if (id.isNotEmpty) id,
        }),
        ownedPartIds = Set<String>.unmodifiable({
          ...WorkshopPartsCatalog.freePartIds,
          for (final id in ownedPartIds)
            if (id.isNotEmpty) id,
        }),
        tuningByModelId = Map<String, DroneTuning>.unmodifiable({
          for (final entry in tuningByModelId.entries)
            if (entry.key.isNotEmpty) entry.key: entry.value,
        }),
        radioState = radioState ?? RadioState.initial(),
        globalCameraFovDeg = globalCameraFovDeg?.clamp(55.0, 105.0).toDouble();

  factory WorkshopState.initial() => WorkshopState(
        selectedDroneModelId: 'fpv_racer',
      );

  static Set<String> _normalizeOwned(Set<String> ids) {
    return Set<String>.unmodifiable({
      ...WorkshopCatalog.defaultOwnedIds,
      for (final id in ids)
        if (id.isNotEmpty) id,
    });
  }

  static String _firstOwnedId(Set<String> owned) {
    for (final model in WorkshopCatalog.all) {
      if (owned.contains(model.id)) return model.id;
    }
    return WorkshopCatalog.all.first.id;
  }

  static String _normalizeSelection(
    String selectedId,
    bool allUnlocked,
    Set<String> owned,
  ) {
    final selected = WorkshopCatalog.byId(selectedId);
    if (selected == null) {
      return allUnlocked
          ? WorkshopCatalog.defaultForProfile(DroneProfileType.fpvRacer).id
          : _firstOwnedId(owned);
    }
    if (!allUnlocked &&
        !selected.unlockedByDefault &&
        !owned.contains(selected.id)) {
      return _firstOwnedId(owned);
    }
    return selected.id;
  }

  bool isUnlocked(DroneModel model) =>
      allDronesUnlocked || model.unlockedByDefault || isOwned(model.id);

  bool isOwned(String modelId) =>
      ownedDroneIds.contains(modelId) ||
      (WorkshopCatalog.byId(modelId)?.unlockedByDefault ?? false);

  bool canAfford(int price) => price >= 0 && (infiniteCoins || coins >= price);

  String get coinsLabel => infiniteCoins ? '∞' : '$coins';

  bool canPurchase(DroneModel model) =>
      !isOwned(model.id) && canAfford(model.priceCoins);

  bool isPartOwned(String partId) =>
      ownedPartIds.contains(partId) ||
      WorkshopPartsCatalog.freePartIds.contains(partId);

  bool canUsePart(String partId) => isPartOwned(partId);

  DroneTuning tuningForModel(String modelId, {DroneTuning? fallback}) =>
      tuningByModelId[modelId] ?? fallback ?? const DroneTuning();

  DroneModel get selectedModel =>
      WorkshopCatalog.byId(selectedDroneModelId) ??
      WorkshopCatalog.defaultForProfile(DroneProfileType.fpvRacer);

  WorkshopState copyWith({
    int? coins,
    bool? infiniteCoins,
    Set<String>? ownedDroneIds,
    String? selectedDroneModelId,
    bool? allDronesUnlocked,
    Set<String>? rewardedTrainingIds,
    Set<String>? ownedPartIds,
    Map<String, DroneTuning>? tuningByModelId,
    RadioState? radioState,
    double? globalCameraFovDeg,
    bool clearGlobalCameraFovDeg = false,
  }) {
    return WorkshopState(
      coins: coins ?? this.coins,
      infiniteCoins: infiniteCoins ?? this.infiniteCoins,
      ownedDroneIds: ownedDroneIds ?? this.ownedDroneIds,
      selectedDroneModelId: selectedDroneModelId ?? this.selectedDroneModelId,
      allDronesUnlocked: allDronesUnlocked ?? this.allDronesUnlocked,
      rewardedTrainingIds: rewardedTrainingIds ?? this.rewardedTrainingIds,
      ownedPartIds: ownedPartIds ?? this.ownedPartIds,
      tuningByModelId: tuningByModelId ?? this.tuningByModelId,
      radioState: radioState ?? this.radioState,
      globalCameraFovDeg: clearGlobalCameraFovDeg
          ? null
          : (globalCameraFovDeg ?? this.globalCameraFovDeg),
    );
  }

  Map<String, dynamic> toJson() {
    final tuningKeys = tuningByModelId.keys.toList()..sort();
    return {
      'coins': coins,
      'infiniteCoins': infiniteCoins,
      'ownedDroneIds': ownedDroneIds.toList()..sort(),
      'selectedDroneModelId': selectedDroneModelId,
      'allDronesUnlocked': allDronesUnlocked,
      'rewardedTrainingIds': rewardedTrainingIds.toList()..sort(),
      'ownedPartIds': ownedPartIds.toList()..sort(),
      'tuningByModelId': {
        for (final id in tuningKeys) id: tuningByModelId[id]!.toJson(),
      },
      'radioState': radioState.toJson(),
      'globalCameraFovDeg': globalCameraFovDeg,
    };
  }

  factory WorkshopState.fromJson(Map<String, dynamic> json) {
    final rawCoins = json['coins'];
    final rawInfiniteCoins = json['infiniteCoins'];
    final rawOwned = json['ownedDroneIds'];
    final rawSelected = json['selectedDroneModelId'];
    final rawUnlocked = json['allDronesUnlocked'];
    final rawTraining = json['rewardedTrainingIds'];
    final rawParts = json['ownedPartIds'];
    final rawTuning = json['tuningByModelId'];
    final rawRadio = json['radioState'];
    final rawGlobalFov = json['globalCameraFovDeg'];

    final tuning = <String, DroneTuning>{};
    if (rawTuning is Map) {
      for (final entry in rawTuning.entries) {
        if (entry.key is String && entry.value is Map) {
          tuning[entry.key as String] = DroneTuning.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          );
        }
      }
    }

    return WorkshopState(
      coins: rawCoins is num ? rawCoins.toInt() : 0,
      infiniteCoins: rawInfiniteCoins is bool
          ? rawInfiniteCoins
          : WorkshopEconomy.defaultInfiniteCoins,
      ownedDroneIds: <String>{
        if (rawOwned is List)
          for (final id in rawOwned)
            if (id is String && id.isNotEmpty) id,
      },
      selectedDroneModelId: rawSelected is String && rawSelected.isNotEmpty
          ? rawSelected
          : 'fpv_racer',
      allDronesUnlocked: rawUnlocked is bool
          ? rawUnlocked
          : WorkshopCatalog.defaultAllUnlocked,
      rewardedTrainingIds: <String>{
        if (rawTraining is List)
          for (final id in rawTraining)
            if (id is String && id.isNotEmpty) id,
      },
      ownedPartIds: <String>{
        if (rawParts is List)
          for (final id in rawParts)
            if (id is String && id.isNotEmpty) id,
      },
      tuningByModelId: tuning,
      radioState: rawRadio is Map
          ? RadioState.fromJson(Map<String, dynamic>.from(rawRadio))
          : RadioState.initial(),
      globalCameraFovDeg: rawGlobalFov is num ? rawGlobalFov.toDouble() : null,
    );
  }

  static bool _setEquals(Set<String> a, Set<String> b) {
    if (a.length != b.length) return false;
    for (final value in a) {
      if (!b.contains(value)) return false;
    }
    return true;
  }

  static bool _tuningMapEquals(
    Map<String, DroneTuning> a,
    Map<String, DroneTuning> b,
  ) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      final otherValue = b[entry.key];
      if (otherValue == null || otherValue != entry.value) return false;
    }
    return true;
  }

  int _setHash(Set<String> values) {
    final sorted = values.toList()..sort();
    return Object.hashAll(sorted);
  }

  int _tuningMapHash(Map<String, DroneTuning> values) {
    final keys = values.keys.toList()..sort();
    return Object.hashAll([
      for (final key in keys) key,
      for (final key in keys) values[key],
    ]);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WorkshopState &&
          runtimeType == other.runtimeType &&
          coins == other.coins &&
          infiniteCoins == other.infiniteCoins &&
          selectedDroneModelId == other.selectedDroneModelId &&
          allDronesUnlocked == other.allDronesUnlocked &&
          globalCameraFovDeg == other.globalCameraFovDeg &&
          radioState == other.radioState &&
          _setEquals(ownedDroneIds, other.ownedDroneIds) &&
          _setEquals(rewardedTrainingIds, other.rewardedTrainingIds) &&
          _setEquals(ownedPartIds, other.ownedPartIds) &&
          _tuningMapEquals(tuningByModelId, other.tuningByModelId);

  @override
  int get hashCode => Object.hash(
        coins,
        infiniteCoins,
        selectedDroneModelId,
        allDronesUnlocked,
        globalCameraFovDeg,
        radioState,
        _setHash(ownedDroneIds),
        _setHash(rewardedTrainingIds),
        _setHash(ownedPartIds),
        _tuningMapHash(tuningByModelId),
      );
}

/// Calculadora pura de moedas concedidas por cada tipo de atividade.
class CoinRewardCalculator {
  const CoinRewardCalculator._();

  static int _difficultyBase(CourseDifficulty difficulty) {
    return switch (difficulty) {
      CourseDifficulty.easy => 40,
      CourseDifficulty.medium => 70,
      CourseDifficulty.pro => 110,
    };
  }

  static int _medalBonus(RaceMedal medal) {
    return switch (medal) {
      RaceMedal.none => 0,
      RaceMedal.bronze => 15,
      RaceMedal.silver => 30,
      RaceMedal.gold => 50,
    };
  }

  static int forRace({
    required CourseDifficulty difficulty,
    required RaceMedal medal,
    required bool isNewRecord,
  }) {
    return _difficultyBase(difficulty) +
        _medalBonus(medal) +
        (isNewRecord ? 25 : 0);
  }

  static int forTimeAttack({
    required CourseDifficulty difficulty,
    required RaceMedal medal,
    required bool isNewRecord,
  }) {
    return _difficultyBase(difficulty) +
        _medalBonus(medal) +
        (isNewRecord ? 20 : 0);
  }

  static int forFreestyle({
    required int score,
    required bool challengeNewlyCompleted,
  }) {
    final safeScore = score < 0 ? 0 : score;
    return (safeScore ~/ 100) + (challengeNewlyCompleted ? 80 : 0);
  }

  static int forMission({
    required bool isFirstCompletion,
    MissionKind? kind,
    int tier = 1,
    double cargoMassKg = 0.0,
  }) {
    // Mantém exatamente os valores históricos quando nenhum dado novo é
    // informado (compatibilidade com testes e chamadas antigas).
    if (kind == null && tier == 1 && cargoMassKg <= 0.0) {
      return isFirstCompletion ? 120 : 20;
    }

    final safeTier = tier.clamp(1, 4);
    final base = isFirstCompletion ? 120 : 20;
    final kindMultiplier = switch (kind) {
      MissionKind.cargoDelivery => 1.30,
      MissionKind.aerialFilming => 1.18,
      _ => 1.0,
    };
    final tierBonus = (safeTier - 1) * (isFirstCompletion ? 65 : 15);
    final safeCargo = cargoMassKg <= 0.0 ? 0.0 : cargoMassKg;
    final cargoBonus = safeCargo <= 0.0
        ? 0
        : (safeCargo * (isFirstCompletion ? 160.0 : 45.0)).round();

    final reward = (base * kindMultiplier).round() + tierBonus + cargoBonus;
    return reward < base ? base : reward;
  }

  static int forTraining({required bool isFirstCompletion}) =>
      isFirstCompletion ? 30 : 0;
}

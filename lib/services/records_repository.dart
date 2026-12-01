import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:drone_simulator/models/campaign_progression.dart';
import 'package:drone_simulator/models/control_settings.dart';
import 'package:drone_simulator/models/drone_profile.dart';
import 'package:drone_simulator/models/race_course.dart';
import 'package:drone_simulator/models/radio.dart';
import 'package:drone_simulator/models/time_of_day_preset.dart';
import 'package:drone_simulator/models/weather_profile.dart';
import 'package:drone_simulator/models/workshop.dart';
import 'package:drone_simulator/models/workshop_parts.dart';
import 'package:drone_simulator/services/backup_service.dart';
import 'package:drone_simulator/simulation/game_mode_session.dart';
import 'package:drone_simulator/simulation/quadrotor_physics_6dof.dart';

/// Medalhas de desempenho para corridas cronometradas.
enum MedalTier { none, bronze, silver, gold }

MedalTier medalForRaceTime(double? seconds) {
  if (seconds == null) return MedalTier.none;
  if (seconds <= 42.0) return MedalTier.gold;
  if (seconds <= 58.0) return MedalTier.silver;
  if (seconds <= 80.0) return MedalTier.bronze;
  return MedalTier.none;
}

/// Preferências da sessão escolhidas na Home (modo, mapa, variante de corrida,
/// iluminação, clima, áudio e hápticos).
///
/// A classe é imutável e serializável para permitir restauração entre aberturas
/// do app sem acoplar a Home ao armazenamento nativo.
class SessionPreferences {
  /// Mapa padrão (`FlightMap.dronePark.id`) usado por compatibilidade.
  static const String defaultMapId = 'distrito_urbano';

  final SimulatorMode mode;
  final String mapId;
  final CourseDifficulty difficulty;
  final CourseDirection direction;
  final TimeOfDayPreset timeOfDay;
  final WeatherPreset weather;
  final bool audioEnabled;
  final bool hapticsEnabled;
  final bool hasCompletedOnboarding;

  const SessionPreferences({
    this.mode = SimulatorMode.gateRace,
    this.mapId = defaultMapId,
    this.difficulty = CourseDifficulty.medium,
    this.direction = CourseDirection.standard,
    this.timeOfDay = TimeOfDayPreset.day,
    this.weather = WeatherPreset.clear,
    this.audioEnabled = true,
    this.hapticsEnabled = true,
    this.hasCompletedOnboarding = false,
  });

  SessionPreferences copyWith({
    SimulatorMode? mode,
    String? mapId,
    CourseDifficulty? difficulty,
    CourseDirection? direction,
    TimeOfDayPreset? timeOfDay,
    WeatherPreset? weather,
    bool? audioEnabled,
    bool? hapticsEnabled,
    bool? hasCompletedOnboarding,
  }) {
    return SessionPreferences(
      mode: mode ?? this.mode,
      mapId: mapId ?? this.mapId,
      difficulty: difficulty ?? this.difficulty,
      direction: direction ?? this.direction,
      timeOfDay: timeOfDay ?? this.timeOfDay,
      weather: weather ?? this.weather,
      audioEnabled: audioEnabled ?? this.audioEnabled,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      hasCompletedOnboarding:
          hasCompletedOnboarding ?? this.hasCompletedOnboarding,
    );
  }

  Map<String, dynamic> toJson() => {
        'mode': mode.name,
        'mapId': mapId,
        'difficulty': difficulty.name,
        'direction': direction.name,
        'timeOfDay': timeOfDay.name,
        'weather': weather.name,
        'audioEnabled': audioEnabled,
        'hapticsEnabled': hapticsEnabled,
        'hasCompletedOnboarding': hasCompletedOnboarding,
      };

  factory SessionPreferences.fromJson(Map<String, dynamic> json) {
    final rawMapId = json['mapId'];
    final rawAudio = json['audioEnabled'];
    final rawHaptics = json['hapticsEnabled'];
    final rawOnboarding = json['hasCompletedOnboarding'];
    return SessionPreferences(
      mode: _enumByName(
        SimulatorMode.values,
        json['mode'],
        SimulatorMode.gateRace,
      ),
      mapId:
          rawMapId is String && rawMapId.isNotEmpty ? rawMapId : defaultMapId,
      difficulty: _enumByName(
        CourseDifficulty.values,
        json['difficulty'],
        CourseDifficulty.medium,
      ),
      direction: _enumByName(
        CourseDirection.values,
        json['direction'],
        CourseDirection.standard,
      ),
      timeOfDay: _enumByName(
        TimeOfDayPreset.values,
        json['timeOfDay'],
        TimeOfDayPreset.day,
      ),
      weather: _enumByName(
        WeatherPreset.values,
        json['weather'],
        WeatherPreset.clear,
      ),
      audioEnabled: rawAudio is bool ? rawAudio : true,
      hapticsEnabled: rawHaptics is bool ? rawHaptics : true,
      hasCompletedOnboarding:
          rawOnboarding is bool ? rawOnboarding : false,
    );
  }

  static T _enumByName<T extends Enum>(
    List<T> values,
    Object? raw,
    T fallback,
  ) {
    if (raw is String) {
      for (final value in values) {
        if (value.name == raw) return value;
      }
    }
    return fallback;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SessionPreferences &&
          runtimeType == other.runtimeType &&
          mode == other.mode &&
          mapId == other.mapId &&
          difficulty == other.difficulty &&
          direction == other.direction &&
          timeOfDay == other.timeOfDay &&
          weather == other.weather &&
          audioEnabled == other.audioEnabled &&
          hapticsEnabled == other.hapticsEnabled &&
          hasCompletedOnboarding == other.hasCompletedOnboarding;

  @override
  int get hashCode => Object.hash(
        mode,
        mapId,
        difficulty,
        direction,
        timeOfDay,
        weather,
        audioEnabled,
        hapticsEnabled,
        hasCompletedOnboarding,
      );
}

/// Quadro amostrado de trajetória para reprodução do drone fantasma (Ghost).
class GhostFrame {
  final double t;
  final double x;
  final double y;
  final double z;
  final double pitchRad;
  final double rollRad;
  final double yawRad;

  const GhostFrame({
    required this.t,
    required this.x,
    required this.y,
    required this.z,
    required this.pitchRad,
    required this.rollRad,
    required this.yawRad,
  });

  List<double> toCompactList() => [
        _round(t, 2),
        _round(x, 2),
        _round(y, 2),
        _round(z, 2),
        _round(pitchRad, 3),
        _round(rollRad, 3),
        _round(yawRad, 3),
      ];

  factory GhostFrame.fromCompactList(List<dynamic> raw) {
    double at(int i) => i < raw.length ? (raw[i] as num).toDouble() : 0.0;
    return GhostFrame(
      t: at(0),
      x: at(1),
      y: at(2),
      z: at(3),
      pitchRad: at(4),
      rollRad: at(5),
      yawRad: at(6),
    );
  }

  Map<String, dynamic> toJson() => {
        't': _round(t, 2),
        'x': _round(x, 2),
        'y': _round(y, 2),
        'z': _round(z, 2),
        'pitchRad': _round(pitchRad, 3),
        'rollRad': _round(rollRad, 3),
        'yawRad': _round(yawRad, 3),
      };

  static double _round(double v, int decimals) {
    final factor = math.pow(10, decimals);
    return (v * factor).roundToDouble() / factor;
  }
}

/// Trajetória gravada com interpolação linear no tempo.
class GhostTrajectory {
  final List<GhostFrame> frames;

  const GhostTrajectory(this.frames);

  bool get isEmpty => frames.isEmpty;
  double get duration => frames.isEmpty ? 0.0 : frames.last.t;

  /// Amostra o estado interpolado para [elapsedSec].
  GhostFrame? sampleAt(double elapsedSec) {
    if (frames.isEmpty) return null;
    if (elapsedSec <= frames.first.t) return frames.first;
    if (elapsedSec >= frames.last.t) return frames.last;

    // Busca binária do intervalo que contém elapsedSec.
    var low = 0;
    var high = frames.length - 1;
    while (low + 1 < high) {
      final mid = (low + high) >> 1;
      if (frames[mid].t <= elapsedSec) {
        low = mid;
      } else {
        high = mid;
      }
    }

    final a = frames[low];
    final b = frames[high];
    final span = b.t - a.t;
    if (span <= 1e-6) return a;
    final alpha = ((elapsedSec - a.t) / span).clamp(0.0, 1.0);

    return GhostFrame(
      t: elapsedSec,
      x: a.x + (b.x - a.x) * alpha,
      y: a.y + (b.y - a.y) * alpha,
      z: a.z + (b.z - a.z) * alpha,
      pitchRad: _lerpAngle(a.pitchRad, b.pitchRad, alpha),
      rollRad: _lerpAngle(a.rollRad, b.rollRad, alpha),
      yawRad: _lerpAngle(a.yawRad, b.yawRad, alpha),
    );
  }

  static double _lerpAngle(double a, double b, double t) {
    var diff = (b - a) % (math.pi * 2.0);
    if (diff > math.pi) diff -= math.pi * 2.0;
    if (diff < -math.pi) diff += math.pi * 2.0;
    return a + diff * t;
  }
}

/// Recordes persistidos de um mapa específico.
class MapRecord {
  final String mapId;
  final double? bestRaceTimeSec;
  final double bestRaceScore;
  final int bestCombo;
  final int bestTimeAttackGates;
  final double bestTimeAttackScore;
  final double bestFreestyleScore;
  final Map<String, double> bestTimesByProfile;
  final List<GhostFrame> ghostFrames;
  final Map<String, List<GhostFrame>> ghostFramesByProfile;
  final Set<String> completedMissions;
  final Map<String, int> missionStars;
  final Map<String, double> missionBestScores;
  final bool freestyleChallengeCompleted;

  const MapRecord({
    required this.mapId,
    this.bestRaceTimeSec,
    this.bestRaceScore = 0.0,
    this.bestCombo = 1,
    this.bestTimeAttackGates = 0,
    this.bestTimeAttackScore = 0.0,
    this.bestFreestyleScore = 0.0,
    this.bestTimesByProfile = const {},
    this.ghostFrames = const [],
    this.ghostFramesByProfile = const {},
    this.completedMissions = const {},
    this.missionStars = const {},
    this.missionBestScores = const {},
    this.freestyleChallengeCompleted = false,
  });

  MedalTier get medal => medalForRaceTime(bestRaceTimeSec);

  int starsForMission(String missionId) => missionStars[missionId] ?? 0;

  double bestScoreForMission(String missionId) =>
      missionBestScores[missionId] ?? 0.0;
  GhostTrajectory get ghostTrajectory => GhostTrajectory(ghostFrames);

  /// Chave composta que isola recordes/ghosts por perfil, dificuldade e sentido.
  static String variantKeyFor(
    String profileId, {
    CourseDifficulty difficulty = CourseDifficulty.medium,
    CourseDirection direction = CourseDirection.standard,
  }) =>
      '$profileId|${difficulty.name}|${direction.name}';

  static bool _isDefaultVariant(
    CourseDifficulty difficulty,
    CourseDirection direction,
  ) =>
      difficulty == CourseDifficulty.medium &&
      direction == CourseDirection.standard;

  double? bestTimeForProfile(
    String profileId, {
    CourseDifficulty difficulty = CourseDifficulty.medium,
    CourseDirection direction = CourseDirection.standard,
  }) {
    final compositeKey = variantKeyFor(
      profileId,
      difficulty: difficulty,
      direction: direction,
    );
    final byVariant = bestTimesByProfile[compositeKey];
    if (byVariant != null) return byVariant;
    if (_isDefaultVariant(difficulty, direction)) {
      return bestTimesByProfile[profileId];
    }
    return null;
  }

  MedalTier medalForProfile(
    String profileId, {
    CourseDifficulty difficulty = CourseDifficulty.medium,
    CourseDirection direction = CourseDirection.standard,
  }) =>
      medalForRaceTime(
        bestTimeForProfile(
          profileId,
          difficulty: difficulty,
          direction: direction,
        ),
      );

  GhostTrajectory ghostTrajectoryForProfile(
    String profileId, {
    CourseDifficulty difficulty = CourseDifficulty.medium,
    CourseDirection direction = CourseDirection.standard,
  }) {
    final compositeKey = variantKeyFor(
      profileId,
      difficulty: difficulty,
      direction: direction,
    );
    final variantFrames = ghostFramesByProfile[compositeKey];
    if (variantFrames != null && variantFrames.isNotEmpty) {
      return GhostTrajectory(variantFrames);
    }
    if (_isDefaultVariant(difficulty, direction)) {
      final profileFrames = ghostFramesByProfile[profileId];
      if (profileFrames != null && profileFrames.isNotEmpty) {
        return GhostTrajectory(profileFrames);
      }
      if (ghostFramesByProfile.isEmpty &&
          ghostFrames.isNotEmpty &&
          (bestTimesByProfile.isEmpty ||
              bestTimesByProfile.containsKey(profileId))) {
        return GhostTrajectory(ghostFrames);
      }
    }
    return const GhostTrajectory([]);
  }

  MapRecord copyWith({
    double? bestRaceTimeSec,
    double? bestRaceScore,
    int? bestCombo,
    int? bestTimeAttackGates,
    double? bestTimeAttackScore,
    double? bestFreestyleScore,
    Map<String, double>? bestTimesByProfile,
    List<GhostFrame>? ghostFrames,
    Map<String, List<GhostFrame>>? ghostFramesByProfile,
    Set<String>? completedMissions,
    Map<String, int>? missionStars,
    Map<String, double>? missionBestScores,
    bool? freestyleChallengeCompleted,
  }) {
    return MapRecord(
      mapId: mapId,
      bestRaceTimeSec: bestRaceTimeSec ?? this.bestRaceTimeSec,
      bestRaceScore: bestRaceScore ?? this.bestRaceScore,
      bestCombo: bestCombo ?? this.bestCombo,
      bestTimeAttackGates: bestTimeAttackGates ?? this.bestTimeAttackGates,
      bestTimeAttackScore: bestTimeAttackScore ?? this.bestTimeAttackScore,
      bestFreestyleScore: bestFreestyleScore ?? this.bestFreestyleScore,
      bestTimesByProfile: bestTimesByProfile ?? this.bestTimesByProfile,
      ghostFrames: ghostFrames ?? this.ghostFrames,
      ghostFramesByProfile: ghostFramesByProfile ?? this.ghostFramesByProfile,
      completedMissions: completedMissions ?? this.completedMissions,
      missionStars: missionStars ?? this.missionStars,
      missionBestScores: missionBestScores ?? this.missionBestScores,
      freestyleChallengeCompleted:
          freestyleChallengeCompleted ?? this.freestyleChallengeCompleted,
    );
  }

  Map<String, dynamic> toJson() => {
        'mapId': mapId,
        'bestRaceTimeSec': bestRaceTimeSec,
        'bestRaceScore': bestRaceScore,
        'bestCombo': bestCombo,
        'bestTimeAttackGates': bestTimeAttackGates,
        'bestTimeAttackScore': bestTimeAttackScore,
        'bestFreestyleScore': bestFreestyleScore,
        'bestTimesByProfile': bestTimesByProfile,
        'ghostFrames': ghostFrames.map((f) => f.toCompactList()).toList(),
        'ghostFramesByProfile': {
          for (final entry in ghostFramesByProfile.entries)
            entry.key: entry.value.map((f) => f.toCompactList()).toList(),
        },
        'completedMissions': completedMissions.toList(),
        'missionStars': missionStars,
        'missionBestScores': missionBestScores,
        'freestyleChallengeCompleted': freestyleChallengeCompleted,
      };

  factory MapRecord.fromJson(Map<String, dynamic> json) {
    final mapId = (json['mapId'] as String?) ?? '';
    final rawByProfile =
        (json['bestTimesByProfile'] as Map<String, dynamic>?) ?? const {};
    final byProfile = <String, double>{};
    for (final entry in rawByProfile.entries) {
      final val = entry.value;
      if (val is num) byProfile[entry.key] = val.toDouble();
    }

    final rawGhost = (json['ghostFrames'] as List<dynamic>?) ?? const [];
    final frames = <GhostFrame>[];
    for (final item in rawGhost) {
      if (item is List<dynamic>) {
        frames.add(GhostFrame.fromCompactList(item));
      }
    }

    final rawGhostByProfile =
        (json['ghostFramesByProfile'] as Map<String, dynamic>?) ?? const {};
    final ghostByProfile = <String, List<GhostFrame>>{};
    for (final entry in rawGhostByProfile.entries) {
      final rawList = entry.value;
      if (rawList is List<dynamic>) {
        final parsed = <GhostFrame>[];
        for (final item in rawList) {
          if (item is List<dynamic>) {
            parsed.add(GhostFrame.fromCompactList(item));
          }
        }
        if (parsed.isNotEmpty) {
          ghostByProfile[entry.key] = List<GhostFrame>.unmodifiable(parsed);
        }
      }
    }

    final rawMissions =
        (json['completedMissions'] as List<dynamic>?) ?? const [];
    final completedMissions = <String>{
      for (final m in rawMissions)
        if (m is String && m.isNotEmpty) m,
    };

    final rawStars =
        (json['missionStars'] as Map<String, dynamic>?) ?? const {};
    final missionStars = <String, int>{};
    for (final entry in rawStars.entries) {
      final value = entry.value;
      if (value is num) missionStars[entry.key] = value.toInt();
    }

    final rawMissionScores =
        (json['missionBestScores'] as Map<String, dynamic>?) ?? const {};
    final missionBestScores = <String, double>{};
    for (final entry in rawMissionScores.entries) {
      final value = entry.value;
      if (value is num) missionBestScores[entry.key] = value.toDouble();
    }

    return MapRecord(
      mapId: mapId,
      bestRaceTimeSec: (json['bestRaceTimeSec'] as num?)?.toDouble(),
      bestRaceScore: (json['bestRaceScore'] as num?)?.toDouble() ?? 0.0,
      bestCombo: (json['bestCombo'] as num?)?.toInt() ?? 1,
      bestTimeAttackGates: (json['bestTimeAttackGates'] as num?)?.toInt() ?? 0,
      bestTimeAttackScore:
          (json['bestTimeAttackScore'] as num?)?.toDouble() ?? 0.0,
      bestFreestyleScore:
          (json['bestFreestyleScore'] as num?)?.toDouble() ?? 0.0,
      bestTimesByProfile: byProfile,
      ghostFrames: frames,
      ghostFramesByProfile: ghostByProfile,
      completedMissions: Set<String>.unmodifiable(completedMissions),
      missionStars: Map<String, int>.unmodifiable(missionStars),
      missionBestScores: Map<String, double>.unmodifiable(missionBestScores),
      freestyleChallengeCompleted:
          (json['freestyleChallengeCompleted'] as bool?) ?? false,
    );
  }
}

/// Abstração simples de armazenamento chave-valor para persistência local.
abstract class KeyValueStore {
  Future<String?> getString(String key);
  Future<void> setString(String key, String value);
}

/// Armazenamento em memória (usado em testes e fallback quando canal nativo indisponível).
class InMemoryKeyValueStore implements KeyValueStore {
  final Map<String, String> _data = {};

  @override
  Future<String?> getString(String key) async => _data[key];

  @override
  Future<void> setString(String key, String value) async {
    _data[key] = value;
  }
}

/// Implementação nativa Android via MethodChannel (SharedPreferences) com fallback seguro.
class MethodChannelKeyValueStore implements KeyValueStore {
  static const MethodChannel _channel =
      MethodChannel('com.dronesim.drone_simulator/storage');
  static final InMemoryKeyValueStore _fallback = InMemoryKeyValueStore();

  @override
  Future<String?> getString(String key) async {
    try {
      final val = await _channel.invokeMethod<String>('load', {'key': key});
      return val ?? await _fallback.getString(key);
    } catch (_) {
      return _fallback.getString(key);
    }
  }

  @override
  Future<void> setString(String key, String value) async {
    await _fallback.setString(key, value);
    try {
      await _channel.invokeMethod<bool>('save', {'key': key, 'value': value});
    } catch (_) {
      // Em testes unitários / headless sem Android host, mantém fallback em memória.
    }
  }
}

/// Repositório singleton/injetável de recordes, medalhas e trajetórias Ghost.
class RecordsRepository {
  static const String storageKey = 'drone_simulator_records_v1';
  static const String acroSettingsStorageKey =
      'drone_simulator_acro_settings_v1';
  static const String droneTuningStorageKey = 'drone_simulator_tuning_v1';
  static const String controlSettingsStorageKey =
      'drone_simulator_control_settings_v1';
  static const String workshopStorageKey = 'drone_simulator_workshop_v1';
  static const String remoteCatalogStorageKey =
      'drone_simulator_remote_catalog_v1';
  static const String trainingProgressStorageKey =
      'drone_simulator_training_progress_v1';
  static const String sessionPreferencesStorageKey =
      'drone_simulator_session_preferences_v1';

  /// Chave de persistência do progresso do piloto na campanha.
  static const String _pilotProgressKey = 'drone_simulator_pilot_progress_v1';

  final KeyValueStore _store;
  final bool? _infiniteCoinsOverride;
  final Map<String, MapRecord> _records = {};
  final Set<String> _completedTrainingIds = <String>{};
  int _lastTrainingIndex = 0;
  AcroSettings _acroSettings = const AcroSettings();
  bool _hasSavedAcroSettings = false;
  DroneTuning _droneTuning = const DroneTuning();
  bool _hasSavedDroneTuning = false;
  ControlSettings _controlSettings = const ControlSettings();
  bool _hasSavedControlSettings = false;
  SessionPreferences _sessionPreferences = const SessionPreferences();
  bool _hasSavedSessionPreferences = false;
  PilotProgress _pilotProgress = PilotProgress.empty();
  WorkshopState _workshopState;
  bool _loaded = false;

  RecordsRepository({KeyValueStore? store, bool? infiniteCoins})
      : _store = store ?? MethodChannelKeyValueStore(),
        _infiniteCoinsOverride = infiniteCoins,
        _workshopState = WorkshopState(infiniteCoins: infiniteCoins);

  bool get isLoaded => _loaded;
  Map<String, MapRecord> get allRecords => Map.unmodifiable(_records);
  Set<String> get completedTrainingIds =>
      Set<String>.unmodifiable(_completedTrainingIds);
  int get lastTrainingIndex => _lastTrainingIndex;
  AcroSettings get acroSettings => _acroSettings;
  bool get hasSavedAcroSettings => _hasSavedAcroSettings;
  DroneTuning get droneTuning => _workshopState.tuningForModel(
        _workshopState.selectedDroneModelId,
        fallback: _droneTuning,
      );
  bool get hasSavedDroneTuning => _hasSavedDroneTuning;
  ControlSettings get controlSettings => _controlSettings;
  bool get hasSavedControlSettings => _hasSavedControlSettings;
  SessionPreferences get sessionPreferences => _sessionPreferences;
  bool get hasSavedSessionPreferences => _hasSavedSessionPreferences;

  /// Progresso atual do piloto na campanha (XP, estrelas e desbloqueios).
  PilotProgress get pilotProgress => _pilotProgress;

  WorkshopState get workshopState => _workshopState;
  int get coins => _workshopState.coins;
  bool get infiniteCoins => _workshopState.infiniteCoins;
  String get coinsLabel => _workshopState.coinsLabel;
  bool get allDronesUnlocked => _workshopState.allDronesUnlocked;
  DroneModel get selectedDroneModel => _workshopState.selectedModel;

  MapRecord recordFor(String mapId) =>
      _records[mapId] ?? MapRecord(mapId: mapId);

  Future<void> loadAll() async {
    final raw = await _store.getString(storageKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        _records.clear();
        for (final entry in decoded.entries) {
          final val = entry.value;
          if (val is Map<String, dynamic>) {
            _records[entry.key] = MapRecord.fromJson(val);
          }
        }
      } catch (_) {
        // JSON corrompido não impede o app de iniciar.
      }
    }
    final rawAcro = await _store.getString(acroSettingsStorageKey);
    if (rawAcro != null && rawAcro.isNotEmpty) {
      try {
        final decodedAcro = jsonDecode(rawAcro);
        if (decodedAcro is Map<String, dynamic>) {
          _acroSettings = AcroSettings.fromJson(decodedAcro);
          _hasSavedAcroSettings = true;
        }
      } catch (_) {
        // JSON corrompido não impede o app de iniciar.
      }
    }
    final rawTuning = await _store.getString(droneTuningStorageKey);
    if (rawTuning != null && rawTuning.isNotEmpty) {
      try {
        final decodedTuning = jsonDecode(rawTuning);
        if (decodedTuning is Map<String, dynamic>) {
          _droneTuning = DroneTuning.fromJson(decodedTuning);
          _hasSavedDroneTuning = true;
        }
      } catch (_) {
        // JSON corrompido não impede o app de iniciar.
      }
    }
    final rawControl = await _store.getString(controlSettingsStorageKey);
    if (rawControl != null && rawControl.isNotEmpty) {
      try {
        final decodedControl = jsonDecode(rawControl);
        if (decodedControl is Map<String, dynamic>) {
          _controlSettings = ControlSettings.fromJson(decodedControl);
          _hasSavedControlSettings = true;
        }
      } catch (_) {
        // JSON corrompido não impede o app de iniciar.
      }
    }
    _workshopState = _applyInfiniteCoinsOverride(WorkshopState.initial());
    final rawWorkshop = await _store.getString(workshopStorageKey);
    if (rawWorkshop != null && rawWorkshop.isNotEmpty) {
      try {
        final decodedWorkshop = jsonDecode(rawWorkshop);
        if (decodedWorkshop is Map<String, dynamic>) {
          _workshopState = _applyInfiniteCoinsOverride(
            WorkshopState.fromJson(decodedWorkshop),
          );
        }
      } catch (_) {
        // JSON corrompido não impede o app de iniciar.
      }
    }
    if (!_hasSavedDroneTuning) {
      final selectedTuning =
          _workshopState.tuningByModelId[_workshopState.selectedDroneModelId];
      if (selectedTuning != null) {
        _droneTuning = selectedTuning;
        _hasSavedDroneTuning = true;
      }
    }
    final rawTraining = await _store.getString(trainingProgressStorageKey);
    if (rawTraining != null && rawTraining.isNotEmpty) {
      try {
        final decodedTraining = jsonDecode(rawTraining);
        if (decodedTraining is Map<String, dynamic>) {
          _completedTrainingIds
            ..clear()
            ..addAll([
              for (final id in (decodedTraining['completedTrainingIds']
                      as List<dynamic>?) ??
                  const [])
                if (id is String && id.isNotEmpty) id,
            ]);
          final idx = decodedTraining['lastTrainingIndex'];
          if (idx is num) {
            _lastTrainingIndex = idx.toInt().clamp(0, 9999).toInt();
          }
        }
      } catch (_) {
        // JSON corrompido não impede o app de iniciar.
      }
    }
    final rawSession = await _store.getString(sessionPreferencesStorageKey);
    if (rawSession != null && rawSession.isNotEmpty) {
      try {
        final decodedSession = jsonDecode(rawSession);
        if (decodedSession is Map<String, dynamic>) {
          _sessionPreferences = SessionPreferences.fromJson(decodedSession);
          _hasSavedSessionPreferences = true;
        }
      } catch (_) {
        // JSON corrompido não impede o app de iniciar.
      }
    }
    final rawPilotProgress = await _store.getString(_pilotProgressKey);
    if (rawPilotProgress != null && rawPilotProgress.isNotEmpty) {
      try {
        final decodedProgress = jsonDecode(rawPilotProgress);
        if (decodedProgress is Map<String, dynamic>) {
          _pilotProgress = PilotProgress.fromJson(decodedProgress);
        }
      } catch (_) {
        // JSON corrompido não impede o app de iniciar.
      }
    }
    await _migratePilotProgressFromExistingSave();
    _loaded = true;
  }

  Future<void> saveSessionPreferences(SessionPreferences preferences) async {
    _sessionPreferences = preferences;
    _hasSavedSessionPreferences = true;
    await _store.setString(
      sessionPreferencesStorageKey,
      jsonEncode(preferences.toJson()),
    );
  }

  Future<void> saveAcroSettings(AcroSettings settings) async {
    _acroSettings = settings;
    _hasSavedAcroSettings = true;
    await _store.setString(
      acroSettingsStorageKey,
      jsonEncode(settings.toJson()),
    );
  }

  Future<void> saveDroneTuning(DroneTuning tuning) async {
    _droneTuning = tuning;
    _hasSavedDroneTuning = true;
    final modelId = _workshopState.selectedDroneModelId;
    _workshopState = _workshopState.copyWith(
      tuningByModelId: {
        ..._workshopState.tuningByModelId,
        modelId: tuning,
      },
    );
    await _store.setString(
      droneTuningStorageKey,
      jsonEncode(tuning.toJson()),
    );
    await _persistWorkshop();
  }

  Future<void> saveTuningForModel(String modelId, DroneTuning tuning) async {
    if (modelId.isEmpty) return;
    _workshopState = _workshopState.copyWith(
      tuningByModelId: {
        ..._workshopState.tuningByModelId,
        modelId: tuning,
      },
    );
    if (modelId == _workshopState.selectedDroneModelId) {
      _droneTuning = tuning;
      _hasSavedDroneTuning = true;
      await _store.setString(
        droneTuningStorageKey,
        jsonEncode(tuning.toJson()),
      );
    }
    await _persistWorkshop();
  }

  DroneTuning tuningForModel(String modelId, {DroneTuning? fallback}) {
    final effectiveFallback = fallback ??
        (modelId == _workshopState.selectedDroneModelId ? _droneTuning : null);
    return _workshopState.tuningForModel(
      modelId,
      fallback: effectiveFallback,
    );
  }

  Future<void> saveControlSettings(ControlSettings settings) async {
    _controlSettings = settings;
    _hasSavedControlSettings = true;
    await _store.setString(
      controlSettingsStorageKey,
      jsonEncode(settings.toJson()),
    );
  }

  Future<void> _persistWorkshop() async {
    await _store.setString(
      workshopStorageKey,
      jsonEncode(_workshopState.toJson()),
    );
  }

  WorkshopState _applyInfiniteCoinsOverride(WorkshopState state) {
    final override = _infiniteCoinsOverride;
    if (override == null || state.infiniteCoins == override) return state;
    return state.copyWith(infiniteCoins: override);
  }

  /// Liga/desliga o modo de moedas infinitas, persistindo a escolha.
  Future<void> setInfiniteCoins(bool enabled) async {
    _workshopState = _workshopState.copyWith(infiniteCoins: enabled);
    await _persistWorkshop();
  }

  int _coinsAfterCharge(int price) {
    if (price <= 0) return _workshopState.coins;
    if (_workshopState.infiniteCoins) return _workshopState.coins;
    return math.max(0, _workshopState.coins - price);
  }

  /// Adiciona [amount] moedas (nunca deixando o saldo negativo).
  Future<int> addCoins(int amount) async {
    final next = math.max(0, _workshopState.coins + amount);
    _workshopState = _workshopState.copyWith(coins: next);
    await _persistWorkshop();
    return _workshopState.coins;
  }

  /// Seleciona um drone somente se ele estiver liberado.
  Future<bool> selectDroneModel(String modelId) async {
    final model = WorkshopCatalog.byId(modelId);
    if (model == null || !_workshopState.isUnlocked(model)) return false;
    _workshopState = _workshopState.copyWith(selectedDroneModelId: model.id);
    await _persistWorkshop();
    return true;
  }

  /// Compra um drone, desconta moedas e o seleciona imediatamente.
  Future<bool> purchaseDroneModel(String modelId) async {
    final model = WorkshopCatalog.byId(modelId);
    if (model == null) return false;
    if (model.priceCoins < 0) return false;
    if (_workshopState.isOwned(model.id)) return false;
    if (!_workshopState.canAfford(model.priceCoins)) return false;

    final owned = Set<String>.from(_workshopState.ownedDroneIds)..add(model.id);
    _workshopState = _workshopState.copyWith(
      coins: _coinsAfterCharge(model.priceCoins),
      ownedDroneIds: owned,
      selectedDroneModelId: model.id,
    );
    await _persistWorkshop();
    return true;
  }

  /// Compra uma peça da oficina, desconta moedas e a registra como possuída.
  Future<bool> purchasePart(String partId) async {
    final price = WorkshopPartsCatalog.priceOf(partId);
    if (price == null) return false;
    if (price < 0) return false;
    if (_workshopState.isPartOwned(partId)) return false;
    if (!_workshopState.canAfford(price)) return false;

    final owned = Set<String>.from(_workshopState.ownedPartIds)..add(partId);
    _workshopState = _workshopState.copyWith(
      coins: _coinsAfterCharge(price),
      ownedPartIds: owned,
    );
    await _persistWorkshop();
    return true;
  }

  /// Compra um rádio, desconta moedas e o seleciona imediatamente.
  Future<bool> purchaseRadio(String radioId) async {
    final radio = RadioCatalog.byId(radioId);
    if (radio == null) return false;
    if (radio.priceCoins < 0) return false;
    if (_workshopState.radioState.isOwned(radioId)) return false;
    if (!_workshopState.canAfford(radio.priceCoins)) return false;

    final owned = Set<String>.from(_workshopState.radioState.ownedRadioIds)
      ..add(radioId);
    _workshopState = _workshopState.copyWith(
      coins: _coinsAfterCharge(radio.priceCoins),
      radioState: _workshopState.radioState.copyWith(
        ownedRadioIds: owned,
        selectedRadioId: radioId,
      ),
    );
    await _persistWorkshop();
    return true;
  }

  /// Seleciona um rádio somente se ele estiver disponível.
  Future<bool> selectRadio(String radioId) async {
    final radio = RadioCatalog.byId(radioId);
    if (radio == null) return false;
    if (!_workshopState.radioState.isOwned(radioId)) return false;

    _workshopState = _workshopState.copyWith(
      radioState: _workshopState.radioState.copyWith(
        selectedRadioId: radioId,
      ),
    );
    await _persistWorkshop();
    return true;
  }

  /// Aprimora o alcance de um rádio possuído, respeitando o saldo de moedas.
  Future<bool> upgradeRadio(String radioId) async {
    final radioState = _workshopState.radioState;
    if (!radioState.canUpgrade(radioId)) return false;
    final cost = radioState.nextUpgradeCostFor(radioId);
    if (cost == null || cost < 0 || !_workshopState.canAfford(cost)) {
      return false;
    }

    final levels = Map<String, int>.from(radioState.upgradeLevelByRadioId)
      ..[radioId] = radioState.upgradeLevelFor(radioId) + 1;
    _workshopState = _workshopState.copyWith(
      coins: _coinsAfterCharge(cost),
      radioState: radioState.copyWith(upgradeLevelByRadioId: levels),
    );
    await _persistWorkshop();
    return true;
  }

  /// Guarda o último JSON de catálogo remoto recebido com sucesso.
  Future<void> cacheRemoteCatalogJson(String rawJson) async {
    await _store.setString(remoteCatalogStorageKey, rawJson);
  }

  /// Recupera o último catálogo remoto em cache, se existir.
  Future<String?> loadCachedRemoteCatalogJson() async {
    final raw = await _store.getString(remoteCatalogStorageKey);
    if (raw == null || raw.isEmpty) return null;
    return raw;
  }

  /// Alterna entre o modo preview (tudo liberado) e o modo loja.
  Future<void> setAllDronesUnlocked(bool enabled) async {
    _workshopState = _workshopState.copyWith(allDronesUnlocked: enabled);
    await _persistWorkshop();
  }

  /// Persiste o progresso da Escola de Voo (exercícios concluídos e índice).
  Future<void> saveTrainingProgress({
    required Set<String> completedTrainingIds,
    required int currentIndex,
  }) async {
    _completedTrainingIds
      ..clear()
      ..addAll(
        completedTrainingIds.where((id) => id.isNotEmpty),
      );
    _lastTrainingIndex = currentIndex < 0 ? 0 : currentIndex;
    await _store.setString(
      trainingProgressStorageKey,
      jsonEncode({
        'completedTrainingIds': _completedTrainingIds.toList()..sort(),
        'lastTrainingIndex': _lastTrainingIndex,
      }),
    );
  }

  /// Limpa o progresso persistido da Escola de Voo.
  Future<void> resetTrainingProgress() async {
    _completedTrainingIds.clear();
    _lastTrainingIndex = 0;
    await _store.setString(
      trainingProgressStorageKey,
      jsonEncode({
        'completedTrainingIds': const <String>[],
        'lastTrainingIndex': 0,
      }),
    );
  }

  /// Registra a recompensa de treino; retorna true apenas na primeira vez.
  Future<bool> markTrainingRewarded(String exerciseId) async {
    if (exerciseId.isEmpty) return false;
    if (_workshopState.rewardedTrainingIds.contains(exerciseId)) return false;
    final rewarded = Set<String>.from(_workshopState.rewardedTrainingIds)
      ..add(exerciseId);
    _workshopState = _workshopState.copyWith(rewardedTrainingIds: rewarded);
    await _persistWorkshop();
    return true;
  }

  /// Persiste o progresso do piloto na campanha.
  Future<void> savePilotProgress(PilotProgress progress) async {
    _pilotProgress = progress;
    await _store.setString(
      _pilotProgressKey,
      jsonEncode(progress.toJson()),
    );
  }

  /// Registra o resultado de uma missão da campanha.
  ///
  /// Atualiza o [PilotProgress] (estrelas, XP e conteúdos liberados) e
  /// concede gratuitamente na Oficina os itens liberados pela campanha
  /// (drones, peças e rádios). Retorna o progresso atualizado.
  Future<PilotProgress> recordCampaignMissionResult({
    required String missionId,
    required int stars,
    int xpEarned = 0,
    List<String> newlyUnlockedIds = const <String>[],
    List<String> grantedItemIds = const <String>[],
  }) async {
    if (missionId.isEmpty) return _pilotProgress;
    final granted = <String>{
      for (final id in newlyUnlockedIds)
        if (id.isNotEmpty) id,
      for (final id in grantedItemIds)
        if (id.isNotEmpty) id,
    };
    final next = _pilotProgress.recordMissionCompletion(
      missionId: missionId,
      stars: stars,
      xp: xpEarned,
      unlockedContentIds: granted.toList(),
    );
    await savePilotProgress(next);
    await _grantOwnedContent(granted);
    return next;
  }

  /// Indica se o mapa está liberado pela campanha.
  ///
  /// Mapas já visitados (com recordes salvos) nunca são bloqueados.
  bool isMapUnlockedInCampaign(String mapId) {
    if (mapId.isEmpty) return false;
    return _pilotProgress.isContentUnlocked(
      mapId,
      CampaignCatalog.requirementFor(mapId),
      alreadyOwned: _records.containsKey(mapId),
    );
  }

  /// Indica se o drone está liberado pela campanha.
  ///
  /// Drones já comprados (ou o modo preview da Oficina) nunca são bloqueados.
  bool isDroneUnlockedInCampaign(String droneId) {
    if (droneId.isEmpty) return false;
    return _pilotProgress.isContentUnlocked(
      droneId,
      CampaignCatalog.requirementFor(droneId),
      alreadyOwned:
          _workshopState.allDronesUnlocked || _workshopState.isOwned(droneId),
    );
  }

  /// Indica se a peça está liberada pela campanha.
  ///
  /// Peças já compradas (ou já existentes de fábrica) nunca são bloqueadas.
  bool isPartUnlockedInCampaign(String partId) {
    if (partId.isEmpty) return false;
    return _pilotProgress.isContentUnlocked(
      partId,
      CampaignCatalog.requirementFor(partId),
      alreadyOwned: _workshopState.isPartOwned(partId),
    );
  }

  /// Indica se o rádio está liberado pela campanha.
  ///
  /// Rádios já comprados (ou de fábrica) nunca são bloqueados.
  bool isRadioUnlockedInCampaign(String radioId) {
    if (radioId.isEmpty) return false;
    return _pilotProgress.isContentUnlocked(
      radioId,
      CampaignCatalog.requirementFor(radioId),
      alreadyOwned: _workshopState.radioState.isOwned(radioId),
    );
  }

  /// Concede a posse do conteúdo liberado pela campanha, sem custo em moedas.
  Future<void> _grantOwnedContent(Set<String> contentIds) async {
    if (contentIds.isEmpty) return;
    final ownedDrones = Set<String>.from(_workshopState.ownedDroneIds);
    final ownedParts = Set<String>.from(_workshopState.ownedPartIds);
    final ownedRadios = Set<String>.from(_workshopState.radioState.ownedRadioIds);
    var changed = false;

    for (final id in contentIds) {
      if (WorkshopCatalog.byId(id) != null) {
        if (ownedDrones.add(id)) changed = true;
        continue;
      }
      if (WorkshopPartsCatalog.priceOf(id) != null) {
        if (ownedParts.add(id)) changed = true;
        continue;
      }
      if (RadioCatalog.byId(id) != null) {
        if (ownedRadios.add(id)) changed = true;
      }
    }

    if (!changed) return;
    _workshopState = _workshopState.copyWith(
      ownedDroneIds: ownedDrones,
      ownedPartIds: ownedParts,
      radioState: _workshopState.radioState.copyWith(
        ownedRadioIds: ownedRadios,
      ),
    );
    await _persistWorkshop();
  }

  /// Migra o progresso de saves antigos (v1) para o modelo de campanha.
  ///
  /// Converte as estrelas e missões concluídas dos recordes por mapa e
  /// registra como liberados todos os drones, peças e rádios que o jogador já
  /// possuía, evitando que a campanha bloqueie conteúdo já comprado.
  Future<void> _migratePilotProgressFromExistingSave() async {
    final stars = <String, int>{..._pilotProgress.missionStars};
    final completed = <String>{..._pilotProgress.completedMissionIds};
    final unlocked = <String>{..._pilotProgress.unlockedContentIds};
    var changed = false;

    for (final record in _records.values) {
      for (final entry in record.missionStars.entries) {
        if (entry.value <= 0) continue;
        final current = stars[entry.key] ?? 0;
        if (entry.value > current) {
          stars[entry.key] = entry.value;
          changed = true;
        }
      }
      for (final missionId in record.completedMissions) {
        if (completed.add(missionId)) changed = true;
        // Missão concluída sempre vale ao menos uma estrela na campanha.
        if ((stars[missionId] ?? 0) < 1) {
          stars[missionId] = 1;
          changed = true;
        }
      }
    }

    for (final id in _workshopState.ownedDroneIds) {
      if (unlocked.add(id)) changed = true;
    }
    for (final id in _workshopState.ownedPartIds) {
      if (unlocked.add(id)) changed = true;
    }
    for (final id in _workshopState.radioState.ownedRadioIds) {
      if (unlocked.add(id)) changed = true;
    }

    if (!changed) return;
    _pilotProgress = _pilotProgress.copyWith(
      missionStars: stars,
      completedMissionIds: completed,
      unlockedContentIds: unlocked,
    );
    await savePilotProgress(_pilotProgress);
  }

  /// Exporta recordes, ghosts e configurações atuais em JSON validado.
  String exportBackupJson() {
    final payload = BackupPayload(
      schemaVersion: BackupPayload.currentSchemaVersion,
      exportedAt: DateTime.now().toUtc().toIso8601String(),
      records: <String, dynamic>{
        for (final entry in _records.entries) entry.key: entry.value.toJson(),
      },
      acroSettings: _acroSettings.toJson(),
      droneTuning: _droneTuning.toJson(),
      controlSettings: _controlSettings.toJson(),
      workshop: _workshopState.toJson(),
      pilotProgress: _pilotProgress.toJson(),
    );
    return BackupService.encode(payload);
  }

  /// Valida, restaura e persiste um backup JSON exportado por [exportBackupJson].
  Future<void> importBackupJson(String rawJson) async {
    final payload = BackupService.decode(rawJson);

    final parsedRecords = <String, MapRecord>{};
    for (final entry in payload.records.entries) {
      final rawRecord = entry.value;
      if (rawRecord is! Map) {
        throw FormatException(
          'Registro inválido para mapa "${entry.key}": esperado objeto JSON.',
        );
      }
      final recordMap = Map<String, dynamic>.from(rawRecord);
      recordMap.putIfAbsent('mapId', () => entry.key);
      parsedRecords[entry.key] = MapRecord.fromJson(recordMap);
    }

    _records
      ..clear()
      ..addAll(parsedRecords);
    await _persist();

    if (payload.acroSettings != null) {
      await saveAcroSettings(AcroSettings.fromJson(payload.acroSettings!));
    }
    if (payload.droneTuning != null) {
      await saveDroneTuning(DroneTuning.fromJson(payload.droneTuning!));
    }
    if (payload.controlSettings != null) {
      await saveControlSettings(
        ControlSettings.fromJson(payload.controlSettings!),
      );
    }
    if (payload.workshop != null) {
      _workshopState = WorkshopState.fromJson(payload.workshop!);
      await _persistWorkshop();
    }
    if (payload.pilotProgress != null) {
      await savePilotProgress(PilotProgress.fromJson(payload.pilotProgress!));
    }
    // Saves v1 não possuem `pilotProgress`: o progresso é reconstruído a
    // partir dos recordes e do conteúdo já comprado na Oficina.
    await _migratePilotProgressFromExistingSave();
  }

  Future<void> _persist() async {
    final payload = <String, dynamic>{
      for (final entry in _records.entries) entry.key: entry.value.toJson(),
    };
    await _store.setString(storageKey, jsonEncode(payload));
  }

  /// Salva resultado da corrida de 10 portais e atualiza o Ghost da variação ao bater o recorde.
  Future<({bool isNewRecord, MapRecord record})> saveRaceResult({
    required String mapId,
    required String profileId,
    required double elapsedSeconds,
    required double score,
    required int bestCombo,
    List<GhostFrame>? ghostFrames,
    CourseDifficulty difficulty = CourseDifficulty.medium,
    CourseDirection direction = CourseDirection.standard,
  }) async {
    final current = recordFor(mapId);
    final isNewGlobalTime = current.bestRaceTimeSec == null ||
        elapsedSeconds < current.bestRaceTimeSec!;

    final compositeKey = MapRecord.variantKeyFor(
      profileId,
      difficulty: difficulty,
      direction: direction,
    );
    final isDefaultVariant = difficulty == CourseDifficulty.medium &&
        direction == CourseDirection.standard;

    final updatedByProfile =
        Map<String, double>.from(current.bestTimesByProfile);
    final prevVariantBest = current.bestTimeForProfile(
      profileId,
      difficulty: difficulty,
      direction: direction,
    );
    final isNewVariantTime =
        prevVariantBest == null || elapsedSeconds < prevVariantBest;
    if (isNewVariantTime) {
      updatedByProfile[compositeKey] = elapsedSeconds;
      if (isDefaultVariant) {
        updatedByProfile[profileId] = elapsedSeconds;
      }
    }

    final updatedGhostByProfile = <String, List<GhostFrame>>{
      for (final entry in current.ghostFramesByProfile.entries)
        entry.key: List<GhostFrame>.unmodifiable(entry.value),
    };
    if (isNewVariantTime && ghostFrames != null && ghostFrames.isNotEmpty) {
      final immutableFrames = List<GhostFrame>.unmodifiable(ghostFrames);
      updatedGhostByProfile[compositeKey] = immutableFrames;
      if (isDefaultVariant) {
        updatedGhostByProfile[profileId] = immutableFrames;
      }
    }

    final updated = current.copyWith(
      bestRaceTimeSec:
          isNewGlobalTime ? elapsedSeconds : current.bestRaceTimeSec,
      bestRaceScore: math.max(current.bestRaceScore, score),
      bestCombo: math.max(current.bestCombo, bestCombo),
      bestTimesByProfile: updatedByProfile,
      ghostFrames:
          (isNewGlobalTime && ghostFrames != null && ghostFrames.isNotEmpty)
              ? List<GhostFrame>.unmodifiable(ghostFrames)
              : current.ghostFrames,
      ghostFramesByProfile: updatedGhostByProfile,
    );

    _records[mapId] = updated;
    await _persist();
    return (isNewRecord: isNewVariantTime, record: updated);
  }

  Future<({bool isNewRecord, MapRecord record})> saveTimeAttackResult({
    required String mapId,
    required int gatesCleared,
    required double score,
    required int bestCombo,
  }) async {
    final current = recordFor(mapId);
    // Sem portais cruzados não há resultado válido a persistir.
    if (gatesCleared <= 0) {
      return (isNewRecord: false, record: current);
    }
    final isNewBest = gatesCleared > current.bestTimeAttackGates ||
        (gatesCleared == current.bestTimeAttackGates &&
            score > current.bestTimeAttackScore);

    final updated = current.copyWith(
      bestTimeAttackGates: math.max(current.bestTimeAttackGates, gatesCleared),
      bestTimeAttackScore: math.max(current.bestTimeAttackScore, score),
      bestCombo: math.max(current.bestCombo, bestCombo),
    );
    _records[mapId] = updated;
    await _persist();
    return (isNewRecord: isNewBest, record: updated);
  }

  Future<({bool isNewRecord, MapRecord record})> saveFreestyleResult({
    required String mapId,
    required double score,
    required int bestCombo,
    bool challengeCompleted = false,
  }) async {
    final current = recordFor(mapId);
    final isNewBest = score > current.bestFreestyleScore;

    final updated = current.copyWith(
      bestFreestyleScore: math.max(current.bestFreestyleScore, score),
      bestCombo: math.max(current.bestCombo, bestCombo),
      freestyleChallengeCompleted:
          current.freestyleChallengeCompleted || challengeCompleted,
    );
    _records[mapId] = updated;
    await _persist();
    return (isNewRecord: isNewBest, record: updated);
  }

  bool hasCompletedMission(String mapId, String missionId) =>
      recordFor(mapId).completedMissions.contains(missionId);

  Future<MapRecord> saveMissionCompleted({
    required String mapId,
    required String missionId,
    int stars = 0,
    double score = 0.0,
  }) async {
    final current = recordFor(mapId);
    final updatedMissions = Set<String>.from(current.completedMissions)
      ..add(missionId);
    final updatedStars = Map<String, int>.from(current.missionStars);
    final previousStars = updatedStars[missionId] ?? 0;
    if (stars > previousStars) {
      updatedStars[missionId] = stars.clamp(0, 3).toInt();
    }
    final updatedScores = Map<String, double>.from(current.missionBestScores);
    final previousScore = updatedScores[missionId] ?? 0.0;
    if (score > previousScore) {
      updatedScores[missionId] = score;
    }
    final updated = current.copyWith(
      completedMissions: Set<String>.unmodifiable(updatedMissions),
      missionStars: Map<String, int>.unmodifiable(updatedStars),
      missionBestScores: Map<String, double>.unmodifiable(updatedScores),
    );
    _records[mapId] = updated;
    await _persist();
    return updated;
  }
}

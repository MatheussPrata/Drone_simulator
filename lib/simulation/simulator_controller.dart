import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:drone_simulator/models/campaign_progression.dart';
import 'package:drone_simulator/models/drone_profile.dart';
import 'package:drone_simulator/models/race_course.dart';
import 'package:drone_simulator/models/radio.dart';
import '../models/workshop.dart';
import 'package:drone_simulator/models/workshop_parts.dart';
import 'package:drone_simulator/services/feedback_service.dart';
import 'package:drone_simulator/services/mission_catalog_service.dart';
import 'package:drone_simulator/services/records_repository.dart';
import 'package:drone_simulator/simulation/flight_physics.dart';
import 'package:drone_simulator/simulation/freestyle_manager.dart';
import 'package:drone_simulator/simulation/quadrotor_physics_6dof.dart';
import 'package:drone_simulator/simulation/race_manager.dart';

export 'package:drone_simulator/models/blackbox_sample.dart'
    show BlackboxRecorder, BlackboxSample;
export 'package:drone_simulator/models/control_settings.dart'
    show AudioMixerSettings, ControlSettings, StickMode, VisualEffectsSettings;
export 'package:drone_simulator/models/drone_profile.dart' show DroneTuning;
export 'package:drone_simulator/models/drone_state.dart' show CameraViewMode;
export 'package:drone_simulator/models/race_course.dart'
    show CourseDifficulty, CourseDirection;
export 'package:drone_simulator/models/time_of_day_preset.dart'
    show TimeOfDayPreset;
export 'package:drone_simulator/models/training_exercise.dart'
    show TrainingExercise, TrainingExerciseId;
export 'package:drone_simulator/models/weather_profile.dart'
    show WeatherPreset, WeatherProfile;
export 'package:drone_simulator/models/world_obstacle.dart' show WaterZone;
export 'package:drone_simulator/simulation/freestyle_manager.dart'
    show FreestyleChallenge;
export 'package:drone_simulator/simulation/game_mode_session.dart'
    show
        FreeFlightSession,
        FreestyleSession,
        GameModeSession,
        GameModeSessionAdapter,
        GameModeSessionFactory,
        GateRaceSession,
        MissionSession,
        SimulatorMode,
        TimeAttackSession,
        TrainingSession;
export 'package:drone_simulator/simulation/mission_manager.dart'
    show
        AerialMission,
        CheckpointAction,
        MissionCheckpoint,
        MissionKind,
        MissionManager,
        MissionStatus;
export 'package:drone_simulator/simulation/mission_radio_evaluator.dart'
    show
        MissionEligibilityService,
        MissionRadioAssessment,
        MissionRadioEvaluator;
export 'package:drone_simulator/simulation/quadrotor_physics_6dof.dart'
    show
        AcroRatePreset,
        AcroSettings,
        FlightControlMode,
        Quat,
        Vec3,
        PhysicsSnapshot,
        PilotStickInput;
export 'package:drone_simulator/simulation/training_manager.dart'
    show TrainingManager;

/// Manobras automáticas disparadas pelo rádio equipado.
enum AutoManeuverType { flipForward, barrelRollRight, powerFlip }

/// Marcador de evento na linha do tempo do replay (manobra, portal ou checkpoint).
class ReplayMarker {
  final double timeSec;
  final String label;
  final String kind;

  const ReplayMarker({
    required this.timeSec,
    required this.label,
    required this.kind,
  });
}

/// Status operacional do simulador de voo.
enum SimulatorStatus {
  disarmed,
  takingOff,
  hovering,
  flying,
  rth,
  landing,
  landed,
  crashed,
}

/// Controlador central de simulação desacoplado da interface gráfica.
///
/// A cinemática vem do [QuadrotorPhysicsEngine] 6-DOF (240 Hz de sub-stepping),
/// inclusive nos modos automáticos, que geram entradas de stick sintéticas via
/// controlador de posição. O [FlightPhysics] legado permanece como fonte de
/// mapa/perfil e validação de geofence.
class SimulatorController extends ChangeNotifier {
  static const double fixedDt = 0.016; // 60 FPS (~16.6ms)

  /// Passo fixo interno usado pelo relógio com acumulador.
  static const double simulationStepSeconds = 1.0 / 60.0;

  /// Maior delta de tempo real aceito por tick (evita saltos após travadas).
  static const double maxFrameDeltaSeconds = 0.1;

  /// Limite de subpassos por tick para evitar espiral da morte.
  static const int maxSubStepsPerTick = 8;

  static const double targetTakeoffAltitude = 10.0;
  static const double climbSpeed = 2.5;
  static const double descentSpeed = 2.0;
  static const double rthSpeed = 8.0;
  static const double rthAltitude = 15.0;

  /// Raio de colisão do corpo do drone (m).
  static const double droneRadiusMeters = 0.6;

  /// Impacto a partir daqui (m/s ≈ 12,6 km/h) derruba o drone.
  static const double crashImpactSpeedMs = 3.5;

  /// Impacto vertical no solo que caracteriza queda violenta (m/s).
  static const double hardGroundImpactMs = 5.5;

  /// Coeficiente de restituição do ricochete em obstáculos.
  static const double collisionRestitution = 0.35;

  /// Tolerância vertical para capturar o topo de um telhado caminhável (m).
  static const double roofSnapMargin = 0.45;

  final FlightPhysics physics;
  final QuadrotorPhysicsEngine sixDof;
  final RecordsRepository records;
  final FeedbackService feedback;

  Timer? _timer;
  final Stopwatch _clock = Stopwatch();
  int _lastClockMicros = 0;
  double _accumulatedSeconds = 0.0;
  bool _isPaused = false;

  SimulatorStatus _status = SimulatorStatus.landed;
  double _x = 0.0;
  double _y = 0.0;
  double _z = 0.0;
  double _yaw = 0.0;
  double _battery = 100.0;
  double _speedKmh = 0.0;
  bool _isArmed = false;
  CameraViewMode _cameraMode = CameraViewMode.fpv;
  bool _isMapPrimaryView = false;
  bool _isSatellite = true;
  FlightControlMode _flightMode = FlightControlMode.stabilized;
  SimulatorMode _simulatorMode = SimulatorMode.freeFlight;
  TimeOfDayPreset _timeOfDay = TimeOfDayPreset.day;
  double _windMultiplier = 1.0;
  bool _ghostEnabled = true;
  bool _lastRunWasNewRecord = false;
  bool _hasExplicitAcroOverride = false;
  double _currentGroundHeightM = 0.0;
  double _takeoffTargetAltitude = targetTakeoffAltitude;
  double _landingTargetX = 0.0;
  double _landingTargetY = 0.0;

  RaceManager? _raceManager;
  FreestyleManager? _freestyleManager;
  MissionManager? _missionManager;
  GameModeSession? _modeSession;
  final TrainingManager trainingManager = TrainingManager();
  final BlackboxRecorder blackboxRecorder = BlackboxRecorder();
  String? _selectedMissionId;
  String? _lastMissionBlockReason;
  double _appliedPayloadMassKg = 0.0;
  CourseDifficulty _courseDifficulty = CourseDifficulty.medium;
  CourseDirection _courseDirection = CourseDirection.standard;
  DroneTuning _droneTuning = const DroneTuning();
  bool _hasExplicitTuningOverride = false;
  late DroneModel _selectedDroneModel;
  bool _hasExplicitDroneModelOverride = false;
  int _lastEarnedCoins = 0;
  String? _lastCoinRewardReason;
  ControlSettings _controlSettings = const ControlSettings();
  bool _hasExplicitControlOverride = false;
  WeatherProfile _weatherProfile = const WeatherProfile();
  List<WaterZone> _waterZones = const [];
  bool _isInWater = false;
  double _simulationTimeSec = 0.0;
  double _sessionRecordingTimeSec = 0.0;
  double _motorHeat = 0.0;
  double _batteryVoltageV = 4.2;
  double _effectivePowerScale = 1.0;
  bool _isGpsLost = false;
  bool _isCriticalBatteryFailsafe = false;

  double _radioSignalStrength = 1.0;
  double _radioFailsafeTimerS = 0.0;
  bool _isRadioFailsafeActive = false;
  bool _radioFailsafeEngagedRth = false;
  SimulatorStatus? _statusBeforeRadioFailsafe;

  AutoManeuverType? _activeAutoManeuver;
  double _autoManeuverElapsedS = 0.0;
  double _autoManeuverCooldownS = 0.0;
  AcroSettings? _acroSettingsBeforeManeuver;

  bool _dualRatesActive = false;
  bool _autoHoverActive = false;

  static const double _radioFailsafeDelayS = 1.2;
  static const double _radioFailsafeRecoverySignal = 0.15;
  static const double _autoManeuverDurationS = 0.75;
  static const double _autoManeuverCooldownDurationS = 1.5;
  static const double _autoManeuverMinAltitudeAgl = 4.0;
  static const double _dualRatesMultiplier = 1.35;

  final List<GhostFrame> _recordedGhostFrames = [];
  final List<ReplayMarker> _replayMarkers = [];
  double _ghostSampleAccum = 0.0;
  List<GhostFrame> _lastReplayFrames = const [];
  List<ReplayMarker> _lastReplayMarkers = const [];
  GhostTrajectory? _replayTrajectory;
  bool _isReplaying = false;
  bool _isReplayPaused = false;
  double _replayTimeSeconds = 0.0;
  double _replaySpeed = 1.0;
  CameraViewMode _preReplayCameraMode = CameraViewMode.fpv;
  double _replayPitchRad = 0.0;
  double _replayRollRad = 0.0;
  double _replayYawRad = 0.0;
  Quat _replayQuat = Quat.identity;

  double _manualThrottle = 0.0;
  double _manualYaw = 0.0;
  double _manualPitch = 0.0;
  double _manualRoll = 0.0;
  double _smoothedThrottle = 0.0;
  double _smoothedYaw = 0.0;
  double _smoothedPitch = 0.0;
  double _smoothedRoll = 0.0;

  double _impactShake = 0.0;
  double _windSpeedMps = 0.0;
  double _windDirectionDeg = 116.5;
  double _stableHeadingDeg = 0.0;
  final List<(double, double)> _trailPoints = [];
  double _crashImpactSpeedKmh = 0.0;
  double _crashTimer = 0.0;
  DateTime? _lastCrashTimestamp;
  double _benchPitchDeg = 0.0;
  double _benchRollDeg = 0.0;
  PhysicsSnapshot? _lastSnapshot;
  PhysicsSnapshot? _previousSnapshot;
  bool _inNoFlyZone = false;
  String? _currentNfzName;
  bool _isGeofenceWarning = false;
  bool _isGeofenceBreach = false;
  bool _disposed = false;

  /// Quando verdadeiro, [notifyListeners] apenas marca uma notificação pendente,
  /// permitindo coalescer vários subpassos de física em um único rebuild.
  bool _coalescingNotifications = false;
  bool _pendingCoalescedNotify = false;

  /// Revisão incremental para widgets de telemetria que queiram rebuild
  /// granular (ex.: apenas o painel de números) sem depender do ChangeNotifier
  /// completo do controlador.
  final ValueNotifier<int> telemetryRevision = ValueNotifier<int>(0);

  /// Pulso leve para o HUD (bússola/OSD), publicado junto de cada notificação
  /// efetivamente despachada.
  final ValueNotifier<int> hudTick = ValueNotifier<int>(0);

  int _granularTickCounter = 0;

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void notifyListeners() {
    if (_disposed) return;
    if (_coalescingNotifications) {
      _pendingCoalescedNotify = true;
      return;
    }
    super.notifyListeners();
    _publishGranularTick();
  }

  void _publishGranularTick() {
    if (_disposed) return;
    _granularTickCounter++;
    telemetryRevision.value = _granularTickCounter;
    hudTick.value = _granularTickCounter;
  }

  SimulatorController({
    FlightPhysics? physics,
    QuadrotorPhysicsEngine? sixDof,
    RecordsRepository? records,
    FeedbackService? feedback,
  })  : physics = physics ?? FlightPhysics(),
        sixDof = sixDof ?? QuadrotorPhysicsEngine(),
        records = records ??
            RecordsRepository(
              infiniteCoins: WorkshopEconomy.kDefaultInfiniteCoins,
            ),
        feedback = feedback ?? FeedbackService() {
    _waterZones = WorldGenerator.waterZonesFor(this.physics.activeMap);
    _applyMapWind(this.physics.activeMap);
    if (this.records.hasSavedAcroSettings) {
      this.sixDof.acroSettings = this.records.acroSettings;
    }
    if (this.records.hasSavedDroneTuning) {
      _droneTuning = this.records.droneTuning;
    }
    if (this.records.hasSavedControlSettings) {
      _controlSettings = this.records.controlSettings;
    }
    _selectedDroneModel = this.records.isLoaded
        ? this.records.selectedDroneModel
        : WorkshopCatalog.defaultForProfile(activeProfile.type);
    _applyPhysicsParams();
    _modeSession = _buildGameModeSession(_simulatorMode);
    _modeSession?.start();
    _restoreTrainingProgressFromRecords();
    this.records.loadAll().then((_) {
      if (_disposed) return;
      if (!_hasExplicitAcroOverride && this.records.hasSavedAcroSettings) {
        this.sixDof.acroSettings = this.records.acroSettings;
      }
      var shouldReapplyPhysics = false;
      if (!_hasExplicitTuningOverride && this.records.hasSavedDroneTuning) {
        _droneTuning = this.records.droneTuning;
        shouldReapplyPhysics = true;
      }
      if (!_hasExplicitDroneModelOverride) {
        _selectedDroneModel = this.records.selectedDroneModel;
        shouldReapplyPhysics = true;
      }
      if (shouldReapplyPhysics) {
        _applyPhysicsParams();
      }
      if (!_hasExplicitControlOverride &&
          this.records.hasSavedControlSettings) {
        _controlSettings = this.records.controlSettings;
      }
      _syncSavedBestTimeToRaceManager();
      _restoreTrainingProgressFromRecords();
      _safeNotify();
    });
  }

  void _restoreTrainingProgressFromRecords() {
    final ids = records.completedTrainingIds;
    final index = records.lastTrainingIndex;
    if (ids.isEmpty && index == 0) return;
    trainingManager.restoreProgress(
      completedIds: ids,
      currentIndex: index,
    );
  }

  void _persistTrainingProgress() {
    records.saveTrainingProgress(
      completedTrainingIds:
          trainingManager.completedIds.map((id) => id.name).toSet(),
      currentIndex: trainingManager.currentIndex,
    );
  }

  void _applyPhysicsParams() {
    sixDof.updateParams(
      QuadrotorPhysicsEngine.paramsForProfile(
        activeProfile,
        tuning: _droneTuning,
        model: _selectedDroneModel,
      ),
    );
    _appliedPayloadMassKg = _missionManager?.activeCargoMassKg ?? 0.0;
    sixDof.updatePayloadMassKg(_appliedPayloadMassKg);
    // Mantém a rejeição de vento do GPS equipado coerente após trocar peças.
    _applyMapWind(activeMap);
  }

  // ── Getters de estado ──
  SimulatorStatus get status => _status;
  double get x => _x;
  double get y => _y;
  double get z => _z;
  double get currentGroundHeightM => _currentGroundHeightM;
  double get altitudeAgl => max(0.0, _z - _currentGroundHeightM);
  double get yaw => _yaw;
  double get radarHeadingDeg => _stableHeadingDeg;
  List<(double, double)> get flightTrail => List.unmodifiable(_trailPoints);
  double get battery => _battery;
  double get speedKmh => _speedKmh;
  double get gimbalPitch => physics.gimbalPitch;
  double get visualPitch => _isReplaying
      ? _replayPitchRad * 180.0 / pi
      : (!_isArmed
          ? _benchPitchDeg
          : (_lastSnapshot != null
              ? _lastSnapshot!.pitchRad * 180.0 / pi
              : physics.visualPitch));
  double get visualRoll => _isReplaying
      ? _replayRollRad * 180.0 / pi
      : (!_isArmed
          ? _benchRollDeg
          : (_lastSnapshot != null
              ? _lastSnapshot!.rollRad * 180.0 / pi
              : physics.visualRoll));
  CameraViewMode get cameraMode => _cameraMode;
  bool get isMapPrimaryView => _isMapPrimaryView;

  /// FOV efetivo da câmera: FOV base do tuning + bônus da peça equipada.
  double get effectiveCameraFovDeg =>
      (_droneTuning.cameraFovDeg + activeCameraPart.fovBonusDeg)
          .clamp(55.0, 115.0)
          .toDouble();

  /// Ângulo orbital (graus) usado pela [CameraViewMode.orbit].
  /// Avança lentamente com o tempo de simulação para um movimento contínuo.
  double get orbitAngleDeg => (_simulationTimeSec * 24.0) % 360.0;

  /// Distância (metros) da câmera orbital em relação ao drone.
  double get orbitDistanceM => 18.0;

  /// Verdadeiro quando o controlador está no modo de voo Acro.
  bool get isAcroFlightMode => _flightMode == FlightControlMode.acro;
  bool get isSatellite => _isSatellite;
  FlightMap get activeMap => physics.activeMap;
  DroneProfile get activeProfile => physics.state.activeProfile;
  bool get isArmed => _isArmed;
  bool get isLanded => _status == SimulatorStatus.landed;
  bool get isHovering => _status == SimulatorStatus.hovering;
  bool get isTakingOff => _status == SimulatorStatus.takingOff;
  bool get isRTH => _status == SimulatorStatus.rth;
  bool get isLanding => _status == SimulatorStatus.landing;
  bool get isCrashed => _status == SimulatorStatus.crashed;
  bool get isRunning => _timer != null;
  bool get isPaused => _isPaused;
  double get impactShake => _impactShake;

  /// Tempo real ainda não consumido em subpassos (exposto para testes).
  @visibleForTesting
  double get accumulatedSimulationSeconds => _accumulatedSeconds;

  /// Velocidade do último impacto que causou crash (km/h).
  double get crashImpactSpeedKmh => _crashImpactSpeedKmh;

  /// Instante do último crash.
  DateTime? get lastCrashTimestamp => _lastCrashTimestamp;

  SimulatorMode get simulatorMode => _simulatorMode;
  GameModeSession? get modeSession => _modeSession;
  bool get isRaceMode =>
      _simulatorMode == SimulatorMode.gateRace ||
      _simulatorMode == SimulatorMode.timeAttack;
  bool get isGateRace => _simulatorMode == SimulatorMode.gateRace;
  bool get isTimeAttack => _simulatorMode == SimulatorMode.timeAttack;
  bool get isFreestyle => _simulatorMode == SimulatorMode.freestyle;
  bool get isTrainingMode => _simulatorMode == SimulatorMode.training;

  RaceManager? get raceManager => _raceManager;
  RaceCourse? get raceCourse => _raceManager?.course;
  FreestyleManager? get freestyleManager => _freestyleManager;
  MissionManager? get missionManager => _missionManager;
  AerialMission? get activeMission => _missionManager?.mission;
  List<AerialMission> get availableMissionsForActiveMap =>
      AerialMission.forMap(activeMap);
  MissionStatus? get missionStatus => _missionManager?.status;
  bool get isMissionMode => _simulatorMode == SimulatorMode.missions;
  bool get isMissionAutopilotActive =>
      isMissionMode && (_missionManager?.autopilotEnabled ?? false);
  String? get lastMissionBlockReason => _lastMissionBlockReason;

  double? get missionTimeLimitSec => _missionManager?.timeLimitSec;
  double? get missionRemainingTimeSec => _missionManager?.remainingTimeSec;
  bool get canRetryMissionFromLastCheckpoint =>
      isMissionMode && (_missionManager?.isFailed ?? false);

  /// Em Time Attack, indica se o resultado atual pode ser salvo/recompensado.
  bool get canSaveTimeAttackResult =>
      _raceManager?.canSaveTimeAttackRecord ?? false;

  /// Avalia a cobertura de rádio de uma missão no mapa ativo.
  MissionRadioAssessment evaluateMissionRadio(AerialMission mission) {
    return MissionRadioEvaluator.evaluate(
      mission: mission,
      radio: activeRadioModel,
      radioLevel: activeRadioUpgradeLevel,
      obstacles: WorldGenerator.generateFor(activeMap),
    );
  }

  /// Avaliações de todas as missões disponíveis no mapa ativo.
  List<MissionRadioAssessment> get missionAssessmentsForActiveMap =>
      availableMissionsForActiveMap.map(evaluateMissionRadio).toList();

  /// Avaliação da missão atualmente carregada (se houver).
  MissionRadioAssessment? get activeMissionAssessment {
    final mission = activeMission;
    if (mission == null) return null;
    return evaluateMissionRadio(mission);
  }

  CourseDifficulty get courseDifficulty => _courseDifficulty;
  CourseDirection get courseDirection => _courseDirection;
  DroneTuning get droneTuning => _droneTuning;
  DroneModel get selectedDroneModel => _selectedDroneModel;
  WorkshopState get workshopState => records.workshopState;
  int get coins => records.coins;
  bool get infiniteCoins => records.infiniteCoins;
  String get coinsLabel => records.coinsLabel;

  MotorPart get activeMotorPart =>
      WorkshopPartsCatalog.motorById(_droneTuning.motorPartId) ??
      WorkshopPartsCatalog.defaultMotors.first;
  PropellerPart get activePropellerPart =>
      WorkshopPartsCatalog.propellerById(_droneTuning.propellerPartId) ??
      WorkshopPartsCatalog.defaultPropellers.first;
  CameraPart get activeCameraPart =>
      WorkshopPartsCatalog.cameraById(_droneTuning.cameraPartId) ??
      WorkshopPartsCatalog.defaultCameras.first;
  BatteryPart get activeBatteryPart =>
      WorkshopPartsCatalog.batteryById(_droneTuning.batteryPartId) ??
      WorkshopPartsCatalog.defaultBatteries.first;
  GpsPart get activeGpsPart =>
      WorkshopPartsCatalog.gpsModuleById(_droneTuning.gpsPartId) ??
      WorkshopPartsCatalog.defaultGpsModules.first;
  DecalStyle get activeDecalStyle =>
      WorkshopPartsCatalog.decalById(_droneTuning.decalId) ??
      WorkshopPartsCatalog.defaultDecals.first;

  RadioModel get activeRadioModel {
    final state = workshopState.radioState;
    return RadioCatalog.byId(state.selectedRadioId) ??
        RadioCatalog.defaultRadios.first;
  }

  int get activeRadioUpgradeLevel =>
      workshopState.radioState.upgradeLevelFor(activeRadioModel.id);

  double get radioMaxRangeM =>
      activeRadioModel.rangeForLevel(activeRadioUpgradeLevel);

  /// Distância 3D entre o drone e o ponto Home (origem local ENU).
  double get radioDistanceM => sqrt(_x * _x + _y * _y + _z * _z);

  bool get isRadioSignalWeak => radioSignalStrength < 0.35;
  bool get isRadioFailsafeActive => _isRadioFailsafeActive;
  AutoManeuverType? get activeAutoManeuver => _activeAutoManeuver;
  double get autoManeuverCooldownS => _autoManeuverCooldownS;
  bool get dualRatesActive => _dualRatesActive;
  bool get autoHoverActive => _autoHoverActive;

  bool hasRadioCapability(RadioCapability cap) =>
      activeRadioModel.capabilities.contains(cap);

  /// Sinal de rádio 0.0..1.0 considerando distância, obstáculos e penetração.
  double get radioSignalStrength => _computeRadioSignalStrength();
  int get lastEarnedCoins => _lastEarnedCoins;
  String? get lastCoinRewardReason => _lastCoinRewardReason;
  ControlSettings get controlSettings => _controlSettings;
  WeatherProfile get weatherProfile => _weatherProfile;
  List<WaterZone> get waterZones => List.unmodifiable(_waterZones);
  bool get isInWater => _isInWater;
  double get simulationTimeSec => _simulationTimeSec;
  double get motorHeat => _motorHeat;
  double get batteryVoltageV => _batteryVoltageV;
  double get effectivePowerScale => _effectivePowerScale;
  bool get isGpsLost => _isGpsLost;
  bool get isCriticalBatteryFailsafe => _isCriticalBatteryFailsafe;

  bool get isTrailActive =>
      (_simulatorMode == SimulatorMode.freestyle &&
          (_freestyleManager?.combo ?? 0) > 0) ||
      _speedKmh >= 42.0;

  /// Interferência de sinal FPV (0.0 limpo .. 1.0 forte) baseada na distância
  /// ao Home e na presença de obstáculos altos bloqueando a linha de visada.
  double get fpvInterference {
    final dist = sqrt(_x * _x + _y * _y);
    final maxR = max(50.0, activeMap.radiusMeters);
    var interference = ((dist / maxR) - 0.35).clamp(0.0, 0.75);
    if (dist > 15.0) {
      final obstacles = WorldGenerator.generateFor(activeMap);
      final segLenSq = _x * _x + _y * _y;
      var blockedCount = 0;
      for (final o in obstacles) {
        if (o.height < 14.0 || _z > o.height + 3.0) continue;
        final t = ((o.x * _x + o.y * _y) / segLenSq).clamp(0.05, 0.95);
        final cx = _x * t;
        final cy = _y * t;
        if (o.collidesAt(cx, cy, 1.5)) {
          blockedCount++;
          if (blockedCount >= 2) break;
        }
      }
      interference += blockedCount * 0.22;
    }

    // Queda de sinal do rádio equipado degrada a imagem analógica.
    interference += (1.0 - radioSignalStrength) * 0.55;

    final camera = activeCameraPart;
    interference *= 1.0 - camera.noiseReduction.clamp(0.0, 1.0) * 0.60;
    if (_timeOfDay == TimeOfDayPreset.night) {
      interference *= 1.0 - camera.nightVisionBoost.clamp(0.0, 1.0) * 0.50;
    }
    return interference.clamp(0.0, 1.0);
  }

  double _computeRadioSignalStrength() {
    if (!_isArmed ||
        _status == SimulatorStatus.landed ||
        _status == SimulatorStatus.disarmed ||
        _status == SimulatorStatus.crashed) {
      return 1.0;
    }

    final maxRange = max(1.0, radioMaxRangeM);
    final distance = radioDistanceM;
    var signal = (1.0 - distance / maxRange).clamp(0.0, 1.0);

    if (distance > 15.0) {
      final obstacles = WorldGenerator.generateFor(activeMap);
      final segLenSq = _x * _x + _y * _y;
      if (segLenSq > 1e-4) {
        var blockedCount = 0;
        for (final o in obstacles) {
          if (o.height < 14.0 || _z > o.height + 3.0) continue;
          final t = ((o.x * _x + o.y * _y) / segLenSq).clamp(0.05, 0.95);
          final cx = _x * t;
          final cy = _y * t;
          if (o.collidesAt(cx, cy, 1.5)) {
            blockedCount++;
            if (blockedCount >= 2) break;
          }
        }
        final penetration =
            activeRadioModel.obstaclePenetration.clamp(0.0, 1.0);
        signal -= blockedCount * 0.06 * (1.0 - penetration);
      }
    }

    return signal.clamp(0.0, 1.0);
  }

  /// Snapshot serializável dos obstáculos móveis no instante atual.
  List<Map<String, dynamic>> get movingObstaclesSnapshot {
    final result = <Map<String, dynamic>>[];
    for (final o in WorldGenerator.generateFor(activeMap)) {
      if (!o.isMoving) continue;
      final moved = o.atTime(_simulationTimeSec);
      result.add({
        'id': moved.id,
        'x': double.parse(moved.x.toStringAsFixed(2)),
        'y': double.parse(moved.y.toStringAsFixed(2)),
        'z': double.parse((moved.height * 0.5).toStringAsFixed(2)),
      });
    }
    return result;
  }

  RaceStatus? get raceStatus => _raceManager?.status;
  double get raceElapsedSeconds => _raceManager?.elapsedSeconds ?? 0.0;
  double get raceRemainingSeconds => _raceManager?.remainingSeconds ?? 0.0;
  int get raceGatesCleared => _raceManager?.gatesCleared ?? 0;
  double get raceScore => isFreestyle
      ? (_freestyleManager?.score ?? 0.0)
      : (isMissionMode
          ? (_missionManager?.score ?? 0.0)
          : (_raceManager?.score ?? 0.0));
  int get raceGateIndex => _raceManager?.currentGateIndex ?? 0;
  int get raceTotalGates => _raceManager?.totalGates ?? 0;
  int get raceCombo => isFreestyle
      ? (_freestyleManager?.combo ?? 1)
      : (_raceManager?.combo ?? 1);
  double? get raceBestTime =>
      _raceManager?.bestTime ??
      records.recordFor(activeMap.id).bestTimeForProfile(
            activeProfile.type.name,
            difficulty: _courseDifficulty,
            direction: _courseDirection,
          );
  double get raceDistanceToGate =>
      _raceManager?.distanceToNextGate(_x, _y, _z) ?? 0.0;

  bool get hasReplayAvailable =>
      _lastReplayFrames.length >= 2 || _recordedGhostFrames.length >= 2;
  bool get isReplaying => _isReplaying;
  bool get isReplayPaused => _isReplayPaused;
  double get replayTimeSeconds => _replayTimeSeconds;
  double get replayDurationSeconds =>
      _replayTrajectory?.duration ??
      (_lastReplayFrames.length >= 2
          ? _lastReplayFrames.last.t
          : (_recordedGhostFrames.length >= 2
              ? _recordedGhostFrames.last.t
              : 0.0));
  double get replayProgress => replayDurationSeconds > 0.0
      ? (_replayTimeSeconds / replayDurationSeconds).clamp(0.0, 1.0)
      : 0.0;
  double get replaySpeed => _replaySpeed;
  List<ReplayMarker> get replayMarkers => _isReplaying
      ? List<ReplayMarker>.unmodifiable(_lastReplayMarkers)
      : List<ReplayMarker>.unmodifiable(_replayMarkers);

  TimeOfDayPreset get timeOfDay => _timeOfDay;
  double get windMultiplier => _windMultiplier;
  double get windDirectionDeg => _windDirectionDeg;
  bool get ghostEnabled => _ghostEnabled;
  bool get lastRunWasNewRecord => _lastRunWasNewRecord;
  bool get audioEnabled => feedback.audioEnabled;
  bool get hapticsEnabled => feedback.hapticsEnabled;
  MapRecord get currentMapRecord => records.recordFor(activeMap.id);

  AcroSettings get acroSettings => sixDof.acroSettings;
  double get fpvUptiltDeg => sixDof.acroSettings.fpvUptiltDeg;

  bool get inNoFlyZone => _inNoFlyZone;
  String? get currentNfzName => _currentNfzName;
  bool get isGeofenceWarning => _isGeofenceWarning;
  bool get isGeofenceBreach => _isGeofenceBreach;

  /// Posição do Ghost no instante atual da corrida (quando disponível para o perfil/variação ativos).
  GhostFrame? get currentGhostFrame {
    if (_isReplaying ||
        !_ghostEnabled ||
        _simulatorMode != SimulatorMode.gateRace) {
      return null;
    }
    final race = _raceManager;
    if (race == null || race.status != RaceStatus.racing) return null;
    final trajectory =
        records.recordFor(activeMap.id).ghostTrajectoryForProfile(
              activeProfile.type.name,
              difficulty: _courseDifficulty,
              direction: _courseDirection,
            );
    if (trajectory.isEmpty) return null;
    return trajectory.sampleAt(race.elapsedSeconds);
  }

  /// Diferença (segundos) em relação ao recorde ao concluir a corrida.
  double? get ghostDeltaSeconds {
    if (_simulatorMode != SimulatorMode.gateRace || _raceManager == null) {
      return null;
    }
    final best = raceBestTime;
    if (best == null || _raceManager!.status != RaceStatus.finished) {
      return null;
    }
    return _raceManager!.elapsedSeconds - best;
  }

  FlightControlMode get flightMode => _flightMode;
  String get flightModeLabel {
    switch (_flightMode) {
      case FlightControlMode.stabilized:
        return 'NORMAL';
      case FlightControlMode.sport:
        return 'ESPORTE';
      case FlightControlMode.acro:
        return 'ACRO';
    }
  }

  /// Fração do acumulador usada para interpolar a renderização entre o
  /// snapshot anterior e o atual. Suaviza a diferença entre o tick de 16 ms
  /// do timer e o passo fixo de 1/60 s (16,666 ms).
  double get visualInterpolationAlpha =>
      (_accumulatedSeconds / simulationStepSeconds).clamp(0.0, 1.0);

  /// Posição visual interpolada entre o snapshot anterior e o atual.
  Vec3 get visualPosition {
    if (_isReplaying) {
      return Vec3(_x, _y, _z);
    }
    final current = _lastSnapshot;
    final previous = _previousSnapshot;
    if (!_isArmed || current == null || previous == null) {
      return Vec3(_x, _y, _z);
    }
    final t = visualInterpolationAlpha;
    return Vec3(
      _lerpDouble(previous.position.x, current.position.x, t),
      _lerpDouble(previous.position.y, current.position.y, t),
      _lerpDouble(previous.position.z, current.position.z, t),
    );
  }

  double get visualX => visualPosition.x;
  double get visualY => visualPosition.y;
  double get visualZ => visualPosition.z;

  /// Orientação visual interpolada por SLERP (postura sem micro-stutter).
  Quat get visualOrientation {
    if (_isReplaying) {
      return _replayQuat;
    }
    final current = _lastSnapshot;
    final previous = _previousSnapshot;
    if (!_isArmed || current == null || previous == null) {
      return current?.orientation ?? Quat.identity;
    }
    return Quat.slerp(
      previous.orientation,
      current.orientation,
      visualInterpolationAlpha,
    );
  }

  /// Inclinação real (radianos) e quatérnio vindos do motor 6-DOF (ou do replay).
  Quat get orientationQuat => visualOrientation;
  double get pitchRad =>
      _isReplaying ? _replayPitchRad : (_lastSnapshot?.pitchRad ?? 0.0);
  double get rollRad =>
      _isReplaying ? _replayRollRad : (_lastSnapshot?.rollRad ?? 0.0);
  double get yawRad =>
      _isReplaying ? _replayYawRad : (_lastSnapshot?.yawRad ?? 0.0);

  static double _lerpDouble(double a, double b, double t) => a + (b - a) * t;

  /// Rotação normalizada dos 4 motores [FR, RL, FL, RR].
  List<double> get motorNormalizedRpm => _isReplaying
      ? (_isReplayPaused
          ? const [0.0, 0.0, 0.0, 0.0]
          : const [0.68, 0.68, 0.68, 0.68])
      : (_lastSnapshot?.motorNormalizedRpm ?? const [0.0, 0.0, 0.0, 0.0]);

  double get windSpeedMps => _windSpeedMps;
  bool get inVortexRingState => _lastSnapshot?.inVortexRingState ?? false;
  double get groundEffectFactor => _lastSnapshot?.groundEffectFactor ?? 1.0;

  DroneState get state {
    final snapshot = _lastSnapshot;
    return physics.state.copyWith(
      position: physics.state.position,
      altitude: _z,
      speedKmh: _speedKmh,
      verticalSpeedMs: snapshot?.verticalSpeedMps ?? 0.0,
      velocityEastMs: snapshot?.velocity.x ?? 0.0,
      velocityNorthMs: snapshot?.velocity.y ?? 0.0,
      pitch: _lastSnapshot?.pitchRad ?? physics.state.pitch,
      roll: _lastSnapshot?.rollRad ?? physics.state.roll,
      batteryPercent: _battery,
      isCrashed: _status == SimulatorStatus.crashed,
      impactShake: _impactShake,
      motorNormalizedRpm: motorNormalizedRpm,
      rollRad: rollRad,
      pitchRad: pitchRad,
      yawRad: yawRad,
      windSpeedMps: _windSpeedMps,
      windSpeedKmh: _windSpeedMps * 3.6,
      windDirectionDeg: _windDirectionDeg,
      inVortexRingState: inVortexRingState,
      crashImpactSpeedKmh: _crashImpactSpeedKmh,
      lastCrashTimestamp: _lastCrashTimestamp,
      inNoFlyZone: _inNoFlyZone,
      isNoFlyWarning: _inNoFlyZone,
      currentNfzName: _currentNfzName,
      isGeofenceWarning: _isGeofenceWarning,
      isGeofenceBreach: _isGeofenceBreach,
    );
  }

  /// Configura todos os parâmetros de partida a partir da Página Inicial.
  void configureSession({
    required SimulatorMode mode,
    required FlightMap map,
    required DroneProfile profile,
    required FlightControlMode flightMode,
    required TimeOfDayPreset timeOfDay,
    CourseDifficulty courseDifficulty = CourseDifficulty.medium,
    CourseDirection courseDirection = CourseDirection.standard,
    String? missionId,
    bool startMissionAutopilot = false,
    DroneTuning? droneTuning,
    DroneModel? droneModel,
  }) {
    _hasExplicitDroneModelOverride = true;
    _lastEarnedCoins = 0;
    _lastCoinRewardReason = null;
    physics.selectMap(map);
    _waterZones = WorldGenerator.waterZonesFor(map);
    if (droneModel != null) {
      _selectedDroneModel = droneModel;
      physics.selectProfile(droneModel.profile);
    } else {
      physics.selectProfile(profile);
      if (_selectedDroneModel.profile.type != profile.type) {
        _selectedDroneModel = WorkshopCatalog.defaultForProfile(profile.type);
      }
    }
    if (droneTuning != null) {
      _droneTuning = droneTuning;
      _hasExplicitTuningOverride = true;
    }
    _applyPhysicsParams();
    _timeOfDay = timeOfDay;
    _flightMode = flightMode;
    _courseDifficulty = courseDifficulty;
    _courseDirection = courseDirection;
    if (missionId != null && missionId.isNotEmpty) {
      _selectedMissionId = missionId;
    }
    if (flightMode == FlightControlMode.acro &&
        mode == SimulatorMode.freestyle &&
        !_hasExplicitAcroOverride &&
        !records.hasSavedAcroSettings) {
      sixDof.acroSettings = AcroSettings.forPreset(AcroRatePreset.freestyle);
    }
    _applyMapWind(map);
    setSimulatorMode(mode);
    if (mode == SimulatorMode.missions && startMissionAutopilot) {
      setMissionAutopilot(true);
    }
  }

  /// Alterna entre Voo Livre e Modo Jogo (corrida de portais).
  void toggleSimulatorMode() {
    if (_simulatorMode == SimulatorMode.freeFlight) {
      setSimulatorMode(SimulatorMode.gateRace);
    } else {
      setSimulatorMode(SimulatorMode.freeFlight);
    }
  }

  /// Define explicitamente qualquer um dos modos de jogo.
  void setSimulatorMode(SimulatorMode mode) {
    _simulatorMode = mode;
    _lastRunWasNewRecord = false;
    _lastEarnedCoins = 0;
    _lastCoinRewardReason = null;
    _recordedGhostFrames.clear();
    _replayMarkers.clear();
    _sessionRecordingTimeSec = 0.0;
    _ghostSampleAccum = 0.0;

    _modeSession?.dispose();
    _modeSession = _buildGameModeSession(mode);
    _modeSession!.start();

    reset(preserveFlightMode: true);
    if (mode == SimulatorMode.missions && _missionManager != null) {
      _applyMissionRecommendedWind(_missionManager!.mission);
    }
  }

  /// Cria a sessão de modo com os hooks de ciclo de vida do controlador.
  GameModeSession _buildGameModeSession(SimulatorMode mode) {
    return GameModeSessionFactory.create(
      mode,
      onStart: () => _startModeRuntime(mode),
      onRestart: () => _restartModeRuntime(mode),
      onAbort: _clearModeRuntimes,
    );
  }

  void _clearModeRuntimes() {
    _raceManager = null;
    _freestyleManager = null;
    _missionManager = null;
  }

  /// Inicializa os managers do modo (equivalente ao antigo switch de entrada).
  void _startModeRuntime(SimulatorMode mode) {
    switch (mode) {
      case SimulatorMode.freeFlight:
        _clearModeRuntimes();
        break;
      case SimulatorMode.gateRace:
        _freestyleManager = null;
        _missionManager = null;
        _raceManager = _createRaceManager(activeMap, timeAttack: false)
          ..start();
        _syncSavedBestTimeToRaceManager();
        break;
      case SimulatorMode.timeAttack:
        _freestyleManager = null;
        _missionManager = null;
        _raceManager = _createRaceManager(activeMap, timeAttack: true)..start();
        break;
      case SimulatorMode.freestyle:
        _raceManager = null;
        _missionManager = null;
        _freestyleManager = _createFreestyleManager()..start();
        break;
      case SimulatorMode.missions:
        _raceManager = null;
        _freestyleManager = null;
        final mission = _resolveSelectedMissionFor(activeMap);
        _missionManager = _createMissionManager(mission)..start();
        break;
      case SimulatorMode.training:
        _clearModeRuntimes();
        break;
    }
  }

  /// Reinicia o manager do modo atual sem recriar o cenário.
  void _restartModeRuntime(SimulatorMode mode) {
    switch (mode) {
      case SimulatorMode.freestyle:
        _freestyleManager ??= _createFreestyleManager();
        _freestyleManager!.start();
        break;
      case SimulatorMode.missions:
        _missionManager ??=
            _createMissionManager(_resolveSelectedMissionFor(activeMap));
        _missionManager!.restart(autopilot: false);
        break;
      case SimulatorMode.gateRace:
      case SimulatorMode.timeAttack:
      case SimulatorMode.freeFlight:
      case SimulatorMode.training:
        _raceManager ??= _createRaceManager(
          activeMap,
          timeAttack: mode == SimulatorMode.timeAttack,
        );
        _raceManager!.restart();
        break;
    }
  }

  /// Seleciona um exercício da Escola de Voo pelo índice.
  void selectTrainingExercise(int index) {
    trainingManager.selectExercise(index);
    _persistTrainingProgress();
    notifyListeners();
  }

  /// Avança para o próximo exercício da Escola de Voo.
  void nextTrainingExercise() {
    trainingManager.nextExercise();
    _persistTrainingProgress();
    notifyListeners();
  }

  /// Reinicia o progresso da Escola de Voo.
  void resetTraining() {
    trainingManager.reset();
    records.resetTrainingProgress();
    notifyListeners();
  }

  /// Inicia ou reinicia a corrida atual com opção de semáforo 3-2-1-GO!.
  void startRace({bool withCountdown = true}) {
    if (!isRaceMode) return;
    _lastRunWasNewRecord = false;
    _lastEarnedCoins = 0;
    _lastCoinRewardReason = null;
    _recordedGhostFrames.clear();
    _replayMarkers.clear();
    _sessionRecordingTimeSec = 0.0;
    _ghostSampleAccum = 0.0;
    _raceManager ??= _createRaceManager(
      activeMap,
      timeAttack: _simulatorMode == SimulatorMode.timeAttack,
    );
    _raceManager!.start(withCountdown: withCountdown);
    _syncSavedBestTimeToRaceManager();
    reset(preserveFlightMode: true);
  }

  /// Reposiciona o drone no último portal passado após um crash em corrida,
  /// permitindo continuar sem reiniciar o circuito inteiro.
  bool respawnAtLastGate() {
    if (!isRaceMode || _raceManager == null) return false;
    final gate = _raceManager!.respawnGate;
    if (gate == null) return false;

    final safeGround = _computeGroundHeightAt(gate.x, gate.y, gate.z);
    _x = gate.x;
    _y = gate.y;
    _z = max(gate.z, safeGround + 2.0);
    _currentGroundHeightM = safeGround;
    _yaw = (gate.yawDeg % 360.0 + 360.0) % 360.0;
    _stableHeadingDeg = _yaw;
    _isInWater = false;
    _impactShake = 0.0;
    _crashTimer = 0.0;
    _motorHeat = 0.0;
    _status = SimulatorStatus.hovering;
    _isArmed = true;

    sixDof.reset(
      position: Vec3(_x, _y, _z),
      yawRad: -_yaw * pi / 180.0,
      batteryPercent: _battery,
    );
    sixDof.setArmed(true);
    _previousSnapshot = _lastSnapshot = sixDof.snapshot;

    if (_raceManager!.status == RaceStatus.failed) {
      _raceManager!.status = RaceStatus.racing;
    }
    notifyListeners();
    return true;
  }

  /// Abandona a missão atual, marcando-a como falha.
  void abandonMission({String reason = 'Missão abandonada.'}) {
    if (!isMissionMode) return;
    _missionManager?.abandon(reason: reason);
    _safeNotify();
  }

  /// Retoma a missão do último checkpoint concluído após falha/crash.
  bool retryMissionFromLastCheckpoint() {
    if (!isMissionMode) return false;
    final manager = _missionManager;
    if (manager == null || !manager.isFailed) return false;
    final checkpoint = manager.lastCompletedCheckpoint;
    if (checkpoint == null) return false;
    if (!manager.retryFromLastCheckpoint()) return false;

    final safeGround = _computeGroundHeightAt(
      checkpoint.x,
      checkpoint.y,
      checkpoint.z,
    );
    _x = checkpoint.x;
    _y = checkpoint.y;
    _z = max(checkpoint.z, safeGround + 2.0);
    _currentGroundHeightM = safeGround;
    _yaw = 0.0;
    _stableHeadingDeg = 0.0;
    _isInWater = false;
    _impactShake = 0.0;
    _crashTimer = 0.0;
    _motorHeat = 0.0;
    _status = SimulatorStatus.hovering;
    _isArmed = true;

    sixDof.reset(
      position: Vec3(_x, _y, _z),
      yawRad: -_yaw * pi / 180.0,
      batteryPercent: _battery,
    );
    sixDof.setArmed(true);
    _previousSnapshot = _lastSnapshot = sixDof.snapshot;
    _safeNotify();
    return true;
  }

  /// Atualiza o preset climático (Céu Limpo, Ventoso, Chuva, Neblina, Tempestade).
  void setWeatherPreset(WeatherPreset preset) {
    _weatherProfile = WeatherProfile.forPreset(
      preset,
      realisticFailuresEnabled: _weatherProfile.realisticFailuresEnabled,
      gpsLossEnabled: _weatherProfile.gpsLossEnabled,
      criticalBatteryRthEnabled: _weatherProfile.criticalBatteryRthEnabled,
    );
    _applyMapWind(activeMap);
    notifyListeners();
  }

  /// Define um perfil climático customizado (incluindo opções de falhas realistas).
  void setWeatherProfile(WeatherProfile profile) {
    _weatherProfile = profile;
    _applyMapWind(activeMap);
    notifyListeners();
  }

  /// Atualiza e opcionalmente persiste as configurações de controle, áudio e visual.
  void updateControlSettings(ControlSettings settings, {bool persist = true}) {
    _hasExplicitControlOverride = true;
    _controlSettings = settings;
    if (persist) {
      records.saveControlSettings(settings);
    }
    notifyListeners();
  }

  bool _shouldEnforceRadioGate(AerialMission mission) =>
      MissionEligibilityService.requiresRadioGate(mission);

  MissionRadioAssessment _evaluateMissionForMap(
    AerialMission mission,
    FlightMap map,
  ) {
    return MissionRadioEvaluator.evaluate(
      mission: mission,
      radio: activeRadioModel,
      radioLevel: activeRadioUpgradeLevel,
      obstacles: WorldGenerator.generateFor(map),
    );
  }

  AerialMission? _firstEligibleMissionFor(FlightMap map) {
    AerialMission? firstLegacy;
    for (final mission in AerialMission.forMap(map)) {
      if (_evaluateMissionForMap(mission, map).isEligible) return mission;
      if (!_shouldEnforceRadioGate(mission)) {
        firstLegacy ??= mission;
      }
    }
    return firstLegacy;
  }

  AerialMission _resolveSelectedMissionFor(FlightMap map) {
    final missions = AerialMission.forMap(map);
    AerialMission? selected;
    if (_selectedMissionId != null) {
      for (final m in missions) {
        if (m.id == _selectedMissionId) {
          selected = m;
          break;
        }
      }
    }
    if (selected != null) {
      final eligible = !_shouldEnforceRadioGate(selected) ||
          _evaluateMissionForMap(selected, map).isEligible;
      if (eligible) return selected;
      final replacement = _firstEligibleMissionFor(map);
      if (replacement != null) {
        _selectedMissionId = replacement.id;
        return replacement;
      }
      return selected;
    }
    _selectedMissionId = missions.first.id;
    return missions.first;
  }

  /// Reavalia a missão carregada quando o rádio muda ou recebe upgrade.
  void _reassessSelectedMissionRadio() {
    final mission = _missionManager?.mission;
    if (mission == null) {
      _lastMissionBlockReason = null;
      return;
    }
    if (!_shouldEnforceRadioGate(mission)) {
      _lastMissionBlockReason = null;
      return;
    }
    final assessment = _evaluateMissionForMap(mission, activeMap);
    if (assessment.isEligible) {
      _lastMissionBlockReason = null;
      return;
    }
    _lastMissionBlockReason = assessment.statusReason;
    final replacement = _firstEligibleMissionFor(activeMap);
    if (replacement == null || replacement.id == mission.id) return;
    final wasAutopilot = _missionManager?.autopilotEnabled ?? false;
    _selectedMissionId = replacement.id;
    _missionManager = _createMissionManager(replacement);
    if (_simulatorMode == SimulatorMode.missions) {
      _missionManager!.start(autopilot: wasAutopilot);
    }
  }

  void _applyMissionRecommendedWind(AerialMission mission) {
    if (mission.recommendedWindMultiplier > 1.0 &&
        (_windMultiplier - 1.0).abs() < 0.05) {
      _windMultiplier = mission.recommendedWindMultiplier;
      _applyMapWind(activeMap);
    }
  }

  RaceManager _createRaceManager(FlightMap map, {required bool timeAttack}) {
    return RaceManager(
      course: RaceCourse.forMap(
        map,
        difficulty: _courseDifficulty,
        direction: _courseDirection,
      ),
      timeAttackMode: timeAttack,
      onGatePassed: (combo, gatesCleared) {
        final race = _raceManager;
        _replayMarkers.add(ReplayMarker(
          timeSec: race?.elapsedSeconds ?? _sessionRecordingTimeSec,
          label: 'Portal $gatesCleared',
          kind: 'gate',
        ));
        if (race != null && !race.lastGateWasClean) {
          feedback.triggerGateGraze(combo);
        } else {
          feedback.triggerGateClean(combo);
        }
      },
      onCountdownTick: (sec) {
        if (sec > 0) {
          feedback.triggerCountdownTick(step: sec);
        } else {
          feedback.triggerCountdownGo();
        }
      },
      onGateMissed: (_, __) => feedback.triggerWarning(),
      onFinished: _handleRaceFinished,
    );
  }

  FreestyleManager _createFreestyleManager() {
    return FreestyleManager(
      challenge: FreestyleChallenge.forMapId(activeMap.id),
      onTrick: (name, points, _) {
        _replayMarkers.add(ReplayMarker(
          timeSec: _sessionRecordingTimeSec,
          label: name,
          kind: 'trick',
        ));
        feedback.triggerTrick(points);
      },
      onFinished: _handleFreestyleFinished,
      onChallengeCompleted: (_) => feedback.triggerFinish(),
    );
  }

  MissionManager _createMissionManager(AerialMission mission) {
    return MissionManager(
      mission: mission,
      onCheckpointReached: (idx, _) {
        _replayMarkers.add(ReplayMarker(
          timeSec: _sessionRecordingTimeSec,
          label: 'CP ${idx + 1}',
          kind: 'checkpoint',
        ));
        feedback.triggerGatePassed(idx + 1);
      },
      onFinished: _handleMissionFinished,
      onFailed: (_, __) => feedback.triggerWarning(),
    );
  }

  List<GhostFrame> _finalizeReplayFrames(double endTimeSec) {
    final framesCopy = List<GhostFrame>.from(_recordedGhostFrames);
    if (framesCopy.isEmpty || (endTimeSec - framesCopy.last.t) > 1e-4) {
      framesCopy.add(GhostFrame(
        t: endTimeSec,
        x: _x,
        y: _y,
        z: _z,
        pitchRad: pitchRad,
        rollRad: rollRad,
        yawRad: yawRad,
      ));
    }
    if (framesCopy.length == 1) {
      if (framesCopy.first.t > 0.0) {
        framesCopy.insert(
          0,
          GhostFrame(
            t: 0.0,
            x: framesCopy.first.x,
            y: framesCopy.first.y,
            z: framesCopy.first.z,
            pitchRad: framesCopy.first.pitchRad,
            rollRad: framesCopy.first.rollRad,
            yawRad: framesCopy.first.yawRad,
          ),
        );
      } else {
        framesCopy.add(
          GhostFrame(
            t: max(0.1, endTimeSec),
            x: _x,
            y: _y,
            z: _z,
            pitchRad: pitchRad,
            rollRad: rollRad,
            yawRad: yawRad,
          ),
        );
      }
    }
    _lastReplayFrames = List<GhostFrame>.unmodifiable(framesCopy);
    _lastReplayMarkers = List<ReplayMarker>.unmodifiable(_replayMarkers);
    return framesCopy;
  }

  RaceMedal _toRaceMedal(MedalTier tier) {
    return switch (tier) {
      MedalTier.none => RaceMedal.none,
      MedalTier.bronze => RaceMedal.bronze,
      MedalTier.silver => RaceMedal.silver,
      MedalTier.gold => RaceMedal.gold,
    };
  }

  RaceMedal _timeAttackMedal(int gatesCleared) {
    if (gatesCleared >= 15) return RaceMedal.gold;
    if (gatesCleared >= 10) return RaceMedal.silver;
    if (gatesCleared >= 5) return RaceMedal.bronze;
    return RaceMedal.none;
  }

  int _missionStars(MissionManager manager) {
    final target = manager.mission.targetTimeSec;
    if (target <= 0.0) return 1;
    if (manager.elapsedSeconds <= target) return 3;
    if (manager.elapsedSeconds <= target * 1.3) return 2;
    return 1;
  }

  void _handleMissionFinished(MissionManager manager) {
    feedback.triggerFinish();
    _finalizeReplayFrames(_sessionRecordingTimeSec);
    final isFirstCompletion = !records.hasCompletedMission(
      manager.mission.mapId,
      manager.mission.id,
    );
    final campaignDef =
        MissionCatalogService.instance.missionById(manager.mission.id);
    final stars = campaignDef != null
        ? campaignDef.starsForTime(manager.elapsedSeconds)
        : _missionStars(manager);
    records
        .saveMissionCompleted(
      mapId: manager.mission.mapId,
      missionId: manager.mission.id,
      stars: stars,
      score: manager.score,
    )
        .then((_) async {
      if (_disposed) return;
      await records.recordCampaignMissionResult(
        missionId: manager.mission.id,
        stars: stars,
        xpEarned: isFirstCompletion
            ? (campaignDef?.rewardXp ?? CampaignCatalog.missionXp)
            : 15,
        newlyUnlockedIds:
            campaignDef?.unlockedIds ?? const <String>[],
        grantedItemIds: isFirstCompletion
            ? (campaignDef?.grantedItemIds ?? const <String>[])
            : const <String>[],
      );
      if (_disposed) return;
      final reward = isFirstCompletion && campaignDef != null
          ? campaignDef.rewardCoins
          : CoinRewardCalculator.forMission(
              isFirstCompletion: isFirstCompletion,
              kind: manager.mission.kind,
              tier: manager.mission.tier,
              cargoMassKg: manager.mission.cargoMassKg,
            );
      if (reward > 0) {
        await records.addCoins(reward);
        if (_disposed) return;
        _lastEarnedCoins = reward;
        _lastCoinRewardReason = isFirstCompletion
            ? 'Missão concluída (1ª vez!)'
            : 'Missão concluída';
      }
      _safeNotify();
    });
  }

  void _syncSavedBestTimeToRaceManager() {
    final race = _raceManager;
    if (race == null || race.timeAttackMode) return;
    final saved = records.recordFor(activeMap.id).bestTimeForProfile(
          activeProfile.type.name,
          difficulty: _courseDifficulty,
          direction: _courseDirection,
        );
    if (saved != null) {
      race.bestTimes[activeMap.id] = saved;
    } else {
      race.bestTimes.remove(activeMap.id);
    }
  }

  void _clearReplayState({bool clearFrames = false}) {
    _isReplaying = false;
    _isReplayPaused = false;
    _replayTimeSeconds = 0.0;
    _replaySpeed = 1.0;
    _replayTrajectory = null;
    _replayPitchRad = 0.0;
    _replayRollRad = 0.0;
    _replayYawRad = 0.0;
    _replayQuat = Quat.identity;
    if (clearFrames) {
      _lastReplayFrames = const [];
      _lastReplayMarkers = const [];
    }
  }

  /// Inicia a reprodução em replay da última sessão gravada (Corrida, Freestyle ou Missão).
  bool startReplay({CameraViewMode cameraMode = CameraViewMode.thirdPerson}) {
    if (_lastReplayFrames.length < 2 && _recordedGhostFrames.length >= 2) {
      _lastReplayFrames = List<GhostFrame>.unmodifiable(_recordedGhostFrames);
      _lastReplayMarkers = List<ReplayMarker>.unmodifiable(_replayMarkers);
    }
    if (_lastReplayFrames.length < 2) return false;
    _preReplayCameraMode = _cameraMode;
    _cameraMode = cameraMode;
    _replayTrajectory = GhostTrajectory(_lastReplayFrames);
    _isReplaying = true;
    _isReplayPaused = false;
    _replayTimeSeconds = 0.0;
    _replaySpeed = 1.0;
    _applyReplaySample(0.0);
    notifyListeners();
    return true;
  }

  /// Alterna entre pausar e retomar o replay (reinicia se estiver no fim).
  void toggleReplayPause() {
    if (!_isReplaying) return;
    final dur = replayDurationSeconds;
    if (_isReplayPaused && dur > 0.0 && _replayTimeSeconds >= dur - 1e-4) {
      _replayTimeSeconds = 0.0;
      _isReplayPaused = false;
      _applyReplaySample(0.0);
    } else {
      _isReplayPaused = !_isReplayPaused;
    }
    notifyListeners();
  }

  /// Salta para o instante [seconds] na linha do tempo do replay.
  void seekReplay(double seconds) {
    if (!_isReplaying) return;
    _replayTimeSeconds = seconds.clamp(0.0, replayDurationSeconds);
    _applyReplaySample(_replayTimeSeconds);
    notifyListeners();
  }

  /// Cicla a velocidade de reprodução do replay: 1.0x → 2.0x → 0.5x → 1.0x.
  void cycleReplaySpeed() {
    if (!_isReplaying) return;
    if (_replaySpeed == 1.0) {
      _replaySpeed = 2.0;
    } else if (_replaySpeed == 2.0) {
      _replaySpeed = 0.5;
    } else {
      _replaySpeed = 1.0;
    }
    notifyListeners();
  }

  /// Reinicia o replay a partir de t = 0.0 s.
  void restartReplay() {
    if (!_isReplaying) return;
    _replayTimeSeconds = 0.0;
    _isReplayPaused = false;
    _applyReplaySample(0.0);
    notifyListeners();
  }

  /// Encerra o replay e retorna ao estado pós-corrida anterior.
  void stopReplay() {
    if (!_isReplaying) return;
    _isReplaying = false;
    _isReplayPaused = false;
    _cameraMode = _preReplayCameraMode;
    notifyListeners();
  }

  void _applyReplaySample(double t) {
    final trajectory = _replayTrajectory;
    if (trajectory == null || trajectory.isEmpty) return;
    final frame = trajectory.sampleAt(t);
    if (frame == null) return;

    _x = frame.x;
    _y = frame.y;
    _z = frame.z;
    _replayPitchRad = frame.pitchRad;
    _replayRollRad = frame.rollRad;
    _replayYawRad = frame.yawRad;
    _replayQuat = Quat.fromEuler(
      pitch: frame.pitchRad,
      roll: frame.rollRad,
      yaw: frame.yawRad,
    );
    _yaw = ((-frame.yawRad * 180.0 / pi) % 360.0 + 360.0) % 360.0;
    _stableHeadingDeg = _yaw;
    _currentGroundHeightM = _computeGroundHeightAt(_x, _y, _z);

    final dur = trajectory.duration;
    final tPrev = max(0.0, t - 0.05);
    final tNext = min(dur, t + 0.05);
    final span = tNext - tPrev;
    if (span > 1e-4) {
      final a = trajectory.sampleAt(tPrev)!;
      final b = trajectory.sampleAt(tNext)!;
      final dx = b.x - a.x;
      final dy = b.y - a.y;
      final dz = b.z - a.z;
      _speedKmh = (sqrt(dx * dx + dy * dy + dz * dz) / span) * 3.6;
    } else {
      _speedKmh = 0.0;
    }
  }

  void _handleRaceFinished(RaceManager manager) {
    feedback.triggerFinish();
    final framesCopy = _finalizeReplayFrames(manager.elapsedSeconds);

    if (manager.timeAttackMode) {
      if (!manager.canSaveTimeAttackRecord) {
        _lastRunWasNewRecord = false;
        _lastEarnedCoins = 0;
        _lastCoinRewardReason =
            'Contra o Tempo sem portais cruzados — recorde e recompensa bloqueados';
        _safeNotify();
        return;
      }
      records
          .saveTimeAttackResult(
        mapId: manager.course.mapId,
        gatesCleared: manager.gatesCleared,
        score: manager.score,
        bestCombo: manager.bestCombo,
      )
          .then((res) async {
        if (_disposed) return;
        _lastRunWasNewRecord = res.isNewRecord;
        final reward = CoinRewardCalculator.forTimeAttack(
          difficulty: _courseDifficulty,
          medal: _timeAttackMedal(manager.gatesCleared),
          isNewRecord: res.isNewRecord,
        );
        if (reward > 0) {
          await records.addCoins(reward);
          if (_disposed) return;
          _lastEarnedCoins = reward;
          _lastCoinRewardReason = res.isNewRecord
              ? 'Contra o Tempo concluído (Novo recorde!)'
              : 'Contra o Tempo concluído';
        }
        _safeNotify();
      });
    } else {
      records
          .saveRaceResult(
        mapId: manager.course.mapId,
        profileId: activeProfile.type.name,
        elapsedSeconds: manager.elapsedSeconds,
        score: manager.score,
        bestCombo: manager.bestCombo,
        ghostFrames: framesCopy,
        difficulty: _courseDifficulty,
        direction: _courseDirection,
      )
          .then((res) async {
        if (_disposed) return;
        _lastRunWasNewRecord = res.isNewRecord;
        final profileBest = res.record.bestTimeForProfile(
          activeProfile.type.name,
          difficulty: _courseDifficulty,
          direction: _courseDirection,
        );
        if (profileBest != null) {
          manager.bestTimes[manager.course.mapId] = profileBest;
        }
        final reward = CoinRewardCalculator.forRace(
          difficulty: _courseDifficulty,
          medal: _toRaceMedal(medalForRaceTime(manager.elapsedSeconds)),
          isNewRecord: res.isNewRecord,
        );
        if (reward > 0) {
          await records.addCoins(reward);
          if (_disposed) return;
          _lastEarnedCoins = reward;
          _lastCoinRewardReason = res.isNewRecord
              ? 'Corrida concluída (Novo recorde!)'
              : 'Corrida concluída';
        }
        _safeNotify();
      });
    }
  }

  void _handleFreestyleFinished(FreestyleManager manager) {
    feedback.triggerFinish();
    _finalizeReplayFrames(_sessionRecordingTimeSec);
    final prevCompleted =
        records.recordFor(activeMap.id).freestyleChallengeCompleted;
    final challengeNewlyCompleted =
        !prevCompleted && manager.challengeCompleted;
    records
        .saveFreestyleResult(
      mapId: activeMap.id,
      score: manager.score,
      bestCombo: manager.bestCombo,
      challengeCompleted: manager.challengeCompleted,
    )
        .then((res) async {
      if (_disposed) return;
      _lastRunWasNewRecord = res.isNewRecord;
      final reward = CoinRewardCalculator.forFreestyle(
        score: manager.score.round(),
        challengeNewlyCompleted: challengeNewlyCompleted,
      );
      if (reward > 0) {
        await records.addCoins(reward);
        if (_disposed) return;
        _lastEarnedCoins = reward;
        _lastCoinRewardReason = challengeNewlyCompleted
            ? 'Estilo Livre + Desafio concluído!'
            : 'Sessão Estilo Livre concluída';
      }
      _safeNotify();
    });
  }

  /// Respawn imediato após queda.
  void respawn() {
    if (_simulatorMode == SimulatorMode.freestyle) {
      final freestyle = _freestyleManager;
      if (freestyle != null && freestyle.isCrashed) {
        // Recupera o crash fatal sem invalidar o desafio em andamento.
        freestyle.recoverFromCrash();
      } else {
        freestyle?.start();
      }
    } else if (_simulatorMode == SimulatorMode.missions) {
      _missionManager?.restart(autopilot: false);
    }
    reset(preserveFlightMode: true);
    armAndTakeoff();
    notifyListeners();
  }

  /// Reinicia a corrida ou sessão atual no mesmo circuito.
  void restartRace() {
    _lastRunWasNewRecord = false;
    _lastEarnedCoins = 0;
    _lastCoinRewardReason = null;
    _recordedGhostFrames.clear();
    _ghostSampleAccum = 0.0;
    _modeSession?.restart();
    reset(preserveFlightMode: true);
  }

  /// Reseta o voo mantendo o circuito atual.
  void resetRace() {
    reset(preserveFlightMode: true);
  }

  /// Alterna entre NORMAL → SPORT → ACRO.
  void cycleFlightMode() {
    switch (_flightMode) {
      case FlightControlMode.stabilized:
        _flightMode = FlightControlMode.sport;
        break;
      case FlightControlMode.sport:
        _flightMode = FlightControlMode.acro;
        break;
      case FlightControlMode.acro:
        _flightMode = FlightControlMode.stabilized;
        break;
    }
    notifyListeners();
  }

  void setFlightMode(FlightControlMode mode) {
    if (_flightMode != mode) {
      _flightMode = mode;
      notifyListeners();
    }
  }

  /// Alterna o modo de câmera no ciclo FPV → 3ª Pessoa → Órbita → FPV.
  void toggleCameraMode() {
    _cameraMode = switch (_cameraMode) {
      CameraViewMode.fpv => CameraViewMode.thirdPerson,
      CameraViewMode.thirdPerson => CameraViewMode.orbit,
      CameraViewMode.orbit => CameraViewMode.fpv,
    };
    notifyListeners();
  }

  void setCameraMode(CameraViewMode mode) {
    if (_cameraMode != mode) {
      _cameraMode = mode;
      notifyListeners();
    }
  }

  void togglePrimaryView() {
    _isMapPrimaryView = !_isMapPrimaryView;
    notifyListeners();
  }

  void setMapPrimaryView(bool isPrimary) {
    if (_isMapPrimaryView != isPrimary) {
      _isMapPrimaryView = isPrimary;
      notifyListeners();
    }
  }

  void toggleTileLayer() {
    _isSatellite = !_isSatellite;
    notifyListeners();
  }

  void setSatellite(bool value) {
    if (_isSatellite != value) {
      _isSatellite = value;
      notifyListeners();
    }
  }

  /// Seleciona o perfil físico do drone (Mini 249g, Pro Cine 900g, FPV Racer).
  void selectDroneProfile(DroneProfile profile) {
    physics.selectProfile(profile);
    if (_selectedDroneModel.profile.type != profile.type) {
      final candidate = WorkshopCatalog.defaultForProfile(profile.type);
      if (records.workshopState.isUnlocked(candidate)) {
        _selectedDroneModel = candidate;
        _hasExplicitDroneModelOverride = true;
      }
    }
    _applyPhysicsParams();
    _syncSavedBestTimeToRaceManager();
    notifyListeners();
  }

  /// Seleciona um modelo da Oficina se estiver liberado.
  Future<bool> selectDroneModel(String modelId) async {
    final ok = await records.selectDroneModel(modelId);
    if (!ok) return false;
    _hasExplicitDroneModelOverride = true;
    _selectedDroneModel = records.selectedDroneModel;
    physics.selectProfile(_selectedDroneModel.profile);
    _applyPhysicsParams();
    _syncSavedBestTimeToRaceManager();
    _safeNotify();
    return true;
  }

  /// Compra um modelo da Oficina, atualiza saldo e aplica física/perfil.
  Future<bool> purchaseDroneModel(String modelId) async {
    final ok = await records.purchaseDroneModel(modelId);
    if (!ok) return false;
    _hasExplicitDroneModelOverride = true;
    _selectedDroneModel = records.selectedDroneModel;
    physics.selectProfile(_selectedDroneModel.profile);
    _applyPhysicsParams();
    _syncSavedBestTimeToRaceManager();
    _safeNotify();
    return true;
  }

  /// Alterna entre o modo preview (todos liberados) e o modo loja na Oficina.
  Future<void> setAllDronesUnlocked(bool enabled) async {
    await records.setAllDronesUnlocked(enabled);
    _hasExplicitDroneModelOverride = true;
    _selectedDroneModel = records.selectedDroneModel;
    physics.selectProfile(_selectedDroneModel.profile);
    _applyPhysicsParams();
    _syncSavedBestTimeToRaceManager();
    _safeNotify();
  }

  /// Configura dificuldade e direção (padrão ou reversa) do circuito.
  void setCourseVariant({
    CourseDifficulty? difficulty,
    CourseDirection? direction,
  }) {
    final nextDiff = difficulty ?? _courseDifficulty;
    final nextDir = direction ?? _courseDirection;
    if (nextDiff == _courseDifficulty && nextDir == _courseDirection) return;
    _courseDifficulty = nextDiff;
    _courseDirection = nextDir;
    if (isRaceMode) {
      _raceManager = _createRaceManager(
        activeMap,
        timeAttack: _simulatorMode == SimulatorMode.timeAttack,
      )..start();
      _syncSavedBestTimeToRaceManager();
      reset(preserveFlightMode: true);
      return;
    }
    notifyListeners();
  }

  /// Atualiza ajustes de aparência 3D, FOV FPV, peso e bateria da Garagem.
  void setDroneTuning(DroneTuning tuning, {bool persist = true}) {
    _hasExplicitTuningOverride = true;
    _droneTuning = tuning;
    _applyPhysicsParams();
    if (persist) {
      records.saveTuningForModel(_selectedDroneModel.id, tuning);
    }
    notifyListeners();
  }

  /// Seleciona e (se em modo Missões) inicia uma missão aérea no mapa ativo.
  ///
  /// Aceita tanto um [AerialMission] quanto o id de uma missão do mapa ativo.
  /// Retorna `false` quando a missão está fora do alcance do rádio equipado.
  bool selectMission(Object missionOrId, {bool autopilot = false}) {
    AerialMission? mission;
    if (missionOrId is AerialMission) {
      mission = missionOrId;
    } else if (missionOrId is String) {
      for (final candidate in AerialMission.forMap(activeMap)) {
        if (candidate.id == missionOrId) {
          mission = candidate;
          break;
        }
      }
    }
    if (mission == null) return false;

    if (_shouldEnforceRadioGate(mission)) {
      final assessment = _evaluateMissionForMap(mission, activeMap);
      if (!assessment.isEligible) {
        _lastMissionBlockReason = assessment.statusReason;
        notifyListeners();
        return false;
      }
    }

    _lastMissionBlockReason = null;
    _selectedMissionId = mission.id;
    _missionManager = _createMissionManager(mission);
    if (_simulatorMode == SimulatorMode.missions) {
      _missionManager!.start(autopilot: autopilot);
      _applyMissionRecommendedWind(mission);
      reset(preserveFlightMode: true);
      if (autopilot) {
        armAndTakeoff();
      }
      return true;
    }
    notifyListeners();
    return true;
  }

  /// Ativa ou desativa o piloto automático da missão atual.
  void setMissionAutopilot(bool enabled) {
    if (_simulatorMode != SimulatorMode.missions) return;
    final mm = _missionManager;
    if (mm == null) return;
    if (enabled && (mm.isCompleted || mm.isFailed)) {
      mm.restart(autopilot: true);
      reset(preserveFlightMode: true);
    } else {
      mm.setAutopilot(enabled);
    }
    if (mm.autopilotEnabled && _status == SimulatorStatus.landed) {
      armAndTakeoff();
      return;
    }
    notifyListeners();
  }

  void toggleMissionAutopilot() {
    setMissionAutopilot(!isMissionAutopilotActive);
  }

  /// Seleciona o horário do dia / iluminação da cena 3D.
  void setTimeOfDay(TimeOfDayPreset preset) {
    if (_timeOfDay != preset) {
      _timeOfDay = preset;
      notifyListeners();
    }
  }

  /// Configura intensidade do vento (0.0 = Calmo, 1.0 = Padrão, 1.8 = Rajadas Fortes).
  void setWindMultiplier(double multiplier) {
    _windMultiplier = multiplier.clamp(0.0, 2.5);
    _applyMapWind(activeMap);
    notifyListeners();
  }

  /// Ajusta parâmetros avançados do modo Acro.
  void setAcroSettings(AcroSettings settings, {bool persist = true}) {
    _hasExplicitAcroOverride = true;
    sixDof.acroSettings = settings;
    if (persist) {
      records.saveAcroSettings(settings);
    }
    notifyListeners();
  }

  /// Aplica um preset rápido de agilidade Acro (Suave, Padrão, Freestyle
  /// ou Acro Puro). No Acro Puro os padrões do preset vencem as preferências
  /// atuais (sem assistência, sem curva coordenada, throttle manual); nos
  /// demais, as preferências do piloto são preservadas.
  void setAcroPreset(AcroRatePreset preset, {bool persist = true}) {
    final isPure = preset == AcroRatePreset.pureAcro;
    final updated = AcroSettings.forPreset(
      preset,
      fpvUptiltDeg: isPure ? null : sixDof.acroSettings.fpvUptiltDeg,
      coordinatedTurn: isPure ? null : sixDof.acroSettings.coordinatedTurn,
      floatingJoysticks: sixDof.acroSettings.floatingJoysticks,
      manualAcroThrottle:
          isPure ? null : sixDof.acroSettings.manualAcroThrottle,
    );
    setAcroSettings(updated, persist: persist);
  }

  void setGhostEnabled(bool enabled) {
    if (_ghostEnabled != enabled) {
      _ghostEnabled = enabled;
      notifyListeners();
    }
  }

  void setAudioEnabled(bool enabled) {
    if (feedback.audioEnabled != enabled) {
      feedback.audioEnabled = enabled;
      notifyListeners();
    }
  }

  void setHapticsEnabled(bool enabled) {
    if (feedback.hapticsEnabled != enabled) {
      feedback.hapticsEnabled = enabled;
      notifyListeners();
    }
  }

  /// Seleciona um cenário de decolagem, redefine o Home e reseta o voo.
  void selectTakeoffLocation(FlightMap map) {
    physics.selectMap(map);
    _waterZones = WorldGenerator.waterZonesFor(map);
    _applyMapWind(map);
    reset();
    if (_simulatorMode == SimulatorMode.missions) {
      _selectedMissionId = null;
    }
    _modeSession ??= _buildGameModeSession(_simulatorMode);
    _modeSession!.start();
    if (_simulatorMode == SimulatorMode.missions && _missionManager != null) {
      _applyMissionRecommendedWind(_missionManager!.mission);
    }
  }

  /// Configura vento e turbulência específicos de cada cenário e perfil climático.
  void _applyMapWind(FlightMap map) {
    late Vec3 base;
    late double turb;
    if (_weatherProfile.preset != WeatherPreset.clear) {
      final dirRad = _weatherProfile.windDirectionDeg * pi / 180.0;
      final spd = _weatherProfile.baseWindMs;
      base = Vec3(sin(dirRad) * spd, cos(dirRad) * spd, 0.0);
      turb = 0.5 + _weatherProfile.gustIntensity * 1.6;
    } else {
      // Sem vento no modo Céu Limpo: o drone não deriva nem joga de lado.
      base = Vec3.zero;
      turb = 0.0;
    }
    final gpsWindRejection = activeGpsPart.windRejection.clamp(0.0, 0.6);
    sixDof.baseWindWorld =
        _windMultiplier == 1.0 ? base : base * _windMultiplier;
    sixDof.turbulenceIntensity =
        (_windMultiplier == 1.0 ? turb : turb * _windMultiplier) *
            (1.0 - gpsWindRejection);
    _windSpeedMps = sixDof.baseWindWorld.length;
    if (_windSpeedMps > 0.01) {
      _windDirectionDeg =
          (atan2(sixDof.baseWindWorld.x, sixDof.baseWindWorld.y) * 180.0 / pi +
                  360.0) %
              360.0;
    }
  }

  /// Severidade determinística (0.0..1.0) de degradação do GPS, considerando
  /// vento, rajadas, chuva e o preset climático atual. Não usa aleatoriedade.
  double _computeGpsFailureSeverity() {
    final weather = _weatherProfile;
    final windSeverity = (weather.baseWindMs / 12.0).clamp(0.0, 1.0);
    final gustSeverity = weather.gustIntensity.clamp(0.0, 1.0);
    final rainSeverity = weather.rainIntensity.clamp(0.0, 1.0);
    final presetSeverity = switch (weather.preset) {
      WeatherPreset.clear => 0.05,
      WeatherPreset.windy => 0.45,
      WeatherPreset.rainy => 0.55,
      WeatherPreset.foggy => 0.25,
      WeatherPreset.storm => 0.95,
    };
    final severity = 0.35 * windSeverity +
        0.30 * gustSeverity +
        0.20 * rainSeverity +
        0.15 * presetSeverity;
    return severity.clamp(0.0, 1.0);
  }

  void start() {
    _timer?.cancel();
    _resetClock();
    _timer = Timer.periodic(const Duration(milliseconds: 16), (_) {
      _advanceFromClock();
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _clock.stop();
    _lastClockMicros = 0;
    _accumulatedSeconds = 0.0;
  }

  /// Congela física, cronômetros, bateria, replay/ghost e áudio.
  void pause() {
    if (_isPaused) return;
    _isPaused = true;
    _accumulatedSeconds = 0.0;
    _lastClockMicros = _clock.elapsedMicroseconds;
    feedback.paused = true;
    notifyListeners();
  }

  /// Retoma o loop e reinicia o relógio para não gerar salto de dt.
  void resume() {
    if (!_isPaused) return;
    _isPaused = false;
    feedback.paused = false;
    _resetClock();
    notifyListeners();
  }

  void togglePause() {
    if (_isPaused) {
      resume();
    } else {
      pause();
    }
  }

  void _resetClock() {
    _clock
      ..reset()
      ..start();
    _lastClockMicros = 0;
    _accumulatedSeconds = 0.0;
  }

  void _advanceFromClock() {
    if (_isPaused) return;
    final nowMicros = _clock.elapsedMicroseconds;
    final deltaMicros = nowMicros - _lastClockMicros;
    _lastClockMicros = nowMicros;
    if (deltaMicros <= 0) return;
    _advanceSimulation(deltaMicros / Duration.microsecondsPerSecond);
  }

  void _advanceSimulation(double realDeltaSeconds) {
    if (_isPaused || realDeltaSeconds <= 0.0) return;
    final clamped = realDeltaSeconds > maxFrameDeltaSeconds
        ? maxFrameDeltaSeconds
        : realDeltaSeconds;
    _accumulatedSeconds += clamped;

    // Executa todos os subpassos do tick sem disparar rebuild a cada passo e
    // publica no máximo uma única notificação ao final.
    _coalescingNotifications = true;
    try {
      var steps = 0;
      while (_accumulatedSeconds >= simulationStepSeconds &&
          steps < maxSubStepsPerTick) {
        _accumulatedSeconds -= simulationStepSeconds;
        update(simulationStepSeconds);
        steps++;
        if (_isPaused) break;
      }

      // Descarta o excedente quando o limite de subpassos é atingido.
      if (steps >= maxSubStepsPerTick &&
          _accumulatedSeconds >= simulationStepSeconds) {
        _accumulatedSeconds = 0.0;
      }
    } finally {
      _coalescingNotifications = false;
    }

    if (_pendingCoalescedNotify) {
      _pendingCoalescedNotify = false;
      _safeNotify();
    }
  }

  /// Alimenta o relógio com um delta real e executa os subpassos fixos.
  ///
  /// Mantém os testes existentes que chamam [update] diretamente intactos e
  /// permite testar clamp, acumulação e subpassos sem timers reais.
  @visibleForTesting
  void stepSimulationForTest(double realDeltaSeconds) {
    _advanceSimulation(realDeltaSeconds);
  }

  @override
  void dispose() {
    _disposed = true;
    stop();
    _modeSession?.dispose();
    _modeSession = null;
    physics.dispose();
    telemetryRevision.dispose();
    hudTick.dispose();
    super.dispose();
  }

  /// Arma os motores e sobe automaticamente até 10 m acima da superfície atual.
  void armAndTakeoff() {
    if (_status == SimulatorStatus.crashed) {
      reset();
    }
    _currentGroundHeightM = _computeGroundHeightAt(_x, _y, _z);
    _takeoffTargetAltitude = _currentGroundHeightM + targetTakeoffAltitude;
    _isArmed = true;
    _isInWater = false;
    _status = SimulatorStatus.takingOff;
    sixDof.reset(
      position: Vec3(_x, _y, max(_z, _currentGroundHeightM + 0.03)),
      yawRad: -_yaw * pi / 180.0,
      batteryPercent: _battery,
    );
    sixDof.setArmed(true);
    feedback.triggerEscArm();
    _previousSnapshot = _lastSnapshot = sixDof.snapshot;
    notifyListeners();
  }

  /// Inicia a descida até a superfície abaixo do drone (solo ou telhado).
  void land() {
    if (_status == SimulatorStatus.landed ||
        _status == SimulatorStatus.disarmed ||
        _status == SimulatorStatus.crashed) {
      return;
    }
    _landingTargetX = _x;
    _landingTargetY = _y;
    _status = SimulatorStatus.landing;
    notifyListeners();
  }

  /// Retorna ao Home com piloto automático e pousa.
  void triggerRTH() {
    if (_status == SimulatorStatus.landed ||
        _status == SimulatorStatus.landing ||
        _status == SimulatorStatus.crashed) {
      return;
    }
    _status = SimulatorStatus.rth;
    notifyListeners();
  }

  /// Reseta o simulador, a física 6-DOF e a bateria.
  void reset({bool preserveFlightMode = false}) {
    _clearReplayState(clearFrames: true);
    _lastEarnedCoins = 0;
    _lastCoinRewardReason = null;
    _status = SimulatorStatus.landed;
    _x = 0.0;
    _y = 0.0;
    _z = 0.0;
    _currentGroundHeightM = 0.0;
    _takeoffTargetAltitude = targetTakeoffAltitude;
    _landingTargetX = 0.0;
    _landingTargetY = 0.0;
    _yaw = 0.0;
    _stableHeadingDeg = 0.0;
    _trailPoints.clear();
    _speedKmh = 0.0;
    _manualThrottle = 0.0;
    _manualYaw = 0.0;
    _manualPitch = 0.0;
    _manualRoll = 0.0;
    _smoothedThrottle = 0.0;
    _smoothedYaw = 0.0;
    _smoothedPitch = 0.0;
    _smoothedRoll = 0.0;
    _battery = 100.0;
    _batteryVoltageV = 4.2;
    _motorHeat = 0.0;
    _effectivePowerScale = 1.0;
    _isInWater = false;
    _isGpsLost = false;
    _isCriticalBatteryFailsafe = false;
    _radioSignalStrength = 1.0;
    _radioFailsafeTimerS = 0.0;
    _isRadioFailsafeActive = false;
    _radioFailsafeEngagedRth = false;
    _statusBeforeRadioFailsafe = null;
    _finishAutoManeuver();
    _autoManeuverCooldownS = 0.0;
    _autoHoverActive = false;
    _simulationTimeSec = 0.0;
    _sessionRecordingTimeSec = 0.0;
    _isArmed = false;
    _cameraMode = CameraViewMode.fpv;
    _isMapPrimaryView = false;
    _impactShake = 0.0;
    _inNoFlyZone = false;
    _currentNfzName = null;
    _isGeofenceWarning = false;
    _isGeofenceBreach = false;
    _recordedGhostFrames.clear();
    _replayMarkers.clear();
    _ghostSampleAccum = 0.0;
    blackboxRecorder.clear();
    if (!preserveFlightMode) {
      _flightMode = FlightControlMode.stabilized;
    }
    physics.resetBattery();
    physics.selectMap(physics.activeMap);
    sixDof.reset(
      position: Vec3.zero,
      yawRad: 0.0,
      batteryPercent: 100.0,
    );
    sixDof.setArmed(false);
    _previousSnapshot = _lastSnapshot = sixDof.snapshot;
    _applyMapWind(physics.activeMap);
    notifyListeners();
  }

  /// Define entradas manuais analógicas (Modo 2).
  void setManualInput({
    double throttle = 0.0,
    double yaw = 0.0,
    double pitch = 0.0,
    double roll = 0.0,
  }) {
    if (_isPaused) return;
    _manualThrottle = throttle.clamp(-1.0, 1.0);
    _manualYaw = yaw.clamp(-1.0, 1.0);
    _manualPitch = pitch.clamp(-1.0, 1.0);
    _manualRoll = roll.clamp(-1.0, 1.0);
    physics.setManualInput(
        _manualThrottle, _manualYaw, _manualPitch, _manualRoll);

    if (isMissionAutopilotActive &&
        (_manualThrottle.abs() > 0.15 ||
            _manualYaw.abs() > 0.15 ||
            _manualPitch.abs() > 0.15 ||
            _manualRoll.abs() > 0.15)) {
      _missionManager?.setAutopilot(false);
    }

    if ((_status == SimulatorStatus.hovering ||
            _status == SimulatorStatus.takingOff) &&
        (_manualThrottle.abs() > 0.05 ||
            _manualYaw.abs() > 0.05 ||
            _manualPitch.abs() > 0.05 ||
            _manualRoll.abs() > 0.05)) {
      _status = SimulatorStatus.flying;
    }
  }

  /// Ganho do filtro exponencial dos sticks para um dado [latencyFactor].
  ///
  /// Quanto menor o fator de latência do rádio (modelos melhores), maior o
  /// ganho e mais rápida a resposta. Rádios lentos suavizam o comando.
  static double manualInputSmoothingAlpha(
    double latencyFactor,
    double dt,
  ) {
    if (dt <= 0.0) return 0.0;
    final safeLatency = latencyFactor.clamp(0.30, 3.0);
    return ((dt * 12.0) / safeLatency).clamp(0.0, 1.0).toDouble();
  }

  /// Fator de latência do rádio atualmente equipado.
  double get radioInputLatencyFactor =>
      activeRadioModel.latencyFactor.clamp(0.30, 3.0).toDouble();

  /// Alpha aplicado neste frame aos comandos manuais.
  double get currentInputSmoothingAlpha =>
      manualInputSmoothingAlpha(radioInputLatencyFactor, fixedDt);

  @visibleForTesting
  double get smoothedManualThrottle => _smoothedThrottle;
  @visibleForTesting
  double get smoothedManualYaw => _smoothedYaw;
  @visibleForTesting
  double get smoothedManualPitch => _smoothedPitch;
  @visibleForTesting
  double get smoothedManualRoll => _smoothedRoll;

  /// Aproxima os comandos efetivos dos sticks conforme a latência do rádio.
  void _smoothManualInputs(double dt) {
    final alpha = manualInputSmoothingAlpha(radioInputLatencyFactor, dt);
    if (alpha <= 0.0) return;
    _smoothedThrottle += (_manualThrottle - _smoothedThrottle) * alpha;
    _smoothedYaw += (_manualYaw - _smoothedYaw) * alpha;
    _smoothedPitch += (_manualPitch - _smoothedPitch) * alpha;
    _smoothedRoll += (_manualRoll - _smoothedRoll) * alpha;
  }

  bool get _manualSticksReleased =>
      _manualThrottle.abs() < 0.08 &&
      _manualYaw.abs() < 0.08 &&
      _manualPitch.abs() < 0.08 &&
      _manualRoll.abs() < 0.08;

  RadioCapability? _requiredCapabilityFor(AutoManeuverType type) {
    return switch (type) {
      AutoManeuverType.flipForward => RadioCapability.flip360,
      AutoManeuverType.barrelRollRight => RadioCapability.barrelRoll,
      AutoManeuverType.powerFlip => RadioCapability.powerFlip,
    };
  }

  /// Dispara uma manobra acrobática automática do rádio (flip/roll/power flip).
  bool triggerAutoManeuver(AutoManeuverType type) {
    if (_status != SimulatorStatus.flying) return false;
    if (altitudeAgl < _autoManeuverMinAltitudeAgl) return false;
    if (_autoManeuverCooldownS > 0.0) return false;
    if (_activeAutoManeuver != null) return false;
    if (_isRadioFailsafeActive) return false;

    final required = _requiredCapabilityFor(type);
    if (required != null && !hasRadioCapability(required)) return false;

    _activeAutoManeuver = type;
    _autoManeuverElapsedS = 0.0;
    _acroSettingsBeforeManeuver = sixDof.acroSettings;
    // Garante autoridade de taxa suficiente para completar 360° mesmo no NORMAL.
    sixDof.acroSettings = sixDof.acroSettings.copyWith(
      maxRateDegPerSec: max(sixDof.acroSettings.maxRateDegPerSec, 900.0),
    );
    notifyListeners();
    return true;
  }

  void _finishAutoManeuver() {
    final previous = _acroSettingsBeforeManeuver;
    if (previous != null) {
      sixDof.acroSettings = previous;
      _acroSettingsBeforeManeuver = null;
    }
    if (_activeAutoManeuver != null) {
      _activeAutoManeuver = null;
      _autoManeuverCooldownS = _autoManeuverCooldownDurationS;
    }
    _autoManeuverElapsedS = 0.0;
  }

  /// Liga/desliga o modo Dual Rates (maior taxa de resposta dos sticks).
  bool toggleDualRates() {
    if (!hasRadioCapability(RadioCapability.dualRates)) return false;
    _dualRatesActive = !_dualRatesActive;
    notifyListeners();
    return true;
  }

  /// Liga/desliga o Auto Hover (trava altitude e zera velocidade horizontal).
  bool toggleAutoHover() {
    if (!hasRadioCapability(RadioCapability.autoHover)) return false;
    _autoHoverActive = !_autoHoverActive;
    notifyListeners();
    return true;
  }

  /// Compra uma peça da Oficina (motor, hélice, câmera ou adesivo).
  Future<bool> purchasePart(String partId) async {
    final ok = await records.purchasePart(partId);
    if (ok) _safeNotify();
    return ok;
  }

  /// Compra e seleciona um rádio da Oficina.
  Future<bool> purchaseRadio(String radioId) async {
    final ok = await records.purchaseRadio(radioId);
    if (ok) {
      _resetRadioFailsafeState();
      _reassessSelectedMissionRadio();
      _safeNotify();
    }
    return ok;
  }

  /// Seleciona um rádio já possuído.
  Future<bool> selectRadio(String radioId) async {
    final ok = await records.selectRadio(radioId);
    if (ok) {
      _resetRadioFailsafeState();
      _reassessSelectedMissionRadio();
      _safeNotify();
    }
    return ok;
  }

  /// Aprimora o alcance do rádio informado.
  Future<bool> upgradeRadio(String radioId) async {
    final ok = await records.upgradeRadio(radioId);
    if (ok) {
      _resetRadioFailsafeState();
      _reassessSelectedMissionRadio();
      _safeNotify();
    }
    return ok;
  }

  void _resetRadioFailsafeState() {
    _radioFailsafeTimerS = 0.0;
    if (_isRadioFailsafeActive) {
      _isRadioFailsafeActive = false;
      _radioFailsafeEngagedRth = false;
      final previous = _statusBeforeRadioFailsafe;
      if (previous != null &&
          (_status == SimulatorStatus.rth ||
              _status == SimulatorStatus.landing)) {
        _status = previous;
      }
      _statusBeforeRadioFailsafe = null;
    }
  }

  /// Posiciona o drone (usado por testes e teleporte).
  void setPosition(double newX, double newY, [double? newZ]) {
    _x = newX;
    _y = newY;
    if (newZ != null) _z = newZ;
    _currentGroundHeightM = _computeGroundHeightAt(_x, _y, _z);
    _syncSixDofPosition();
    notifyListeners();
  }

  void setYaw(double newYaw) {
    _yaw = (newYaw % 360.0 + 360.0) % 360.0;
    _syncSixDofPosition();
    notifyListeners();
  }

  void _syncSixDofPosition() {
    sixDof.applyExternalCollisionCorrection(
      correctedPosition: Vec3(_x, _y, _z),
      correctedVelocity: const Vec3(0, 0, 0),
    );
    _previousSnapshot = _lastSnapshot = sixDof.snapshot;
  }

  void setBattery(double percent) {
    _battery = percent.clamp(0.0, 100.0);
    _batteryVoltageV = _computeBatteryVoltage(_battery);
    _updateThermalAndPower(0.0, motorNormalizedRpm);
    _checkBatteryFailSafe();
    notifyListeners();
  }

  /// Curva não linear de tensão por célula LiPo (4.2V cheia -> 3.65V a 20% -> 3.0V a 0%).
  static double _computeBatteryVoltage(double percent) {
    final p = percent.clamp(0.0, 100.0);
    if (p >= 20.0) {
      return 3.65 + ((p - 20.0) / 80.0) * 0.55;
    }
    final lowRatio = p / 20.0;
    return 3.0 + (lowRatio * lowRatio) * 0.65;
  }

  void _updateThermalAndPower(double dt, List<double> motors) {
    if (dt > 0.0) {
      final avgMotor = motors.isEmpty
          ? 0.0
          : (motors[0] + motors[1] + motors[2] + motors[3]) * 0.25;
      if (_isArmed && avgMotor > 0.85) {
        final load = (avgMotor - 0.85) / 0.15;
        _motorHeat = (_motorHeat + dt * 0.18 * load).clamp(0.0, 1.0);
      } else {
        _motorHeat = (_motorHeat - dt * 0.10).clamp(0.0, 1.0);
      }
    }
    _batteryVoltageV = _computeBatteryVoltage(_battery);

    var scale = 1.0;
    if (_battery < 20.0) {
      final deficit = (20.0 - _battery) / 20.0;
      scale -= deficit * 0.30;
    }
    if (_motorHeat > 0.75) {
      final heatExcess = (_motorHeat - 0.75) / 0.25;
      scale -= heatExcess * 0.18;
    }
    _effectivePowerScale = scale.clamp(0.55, 1.0);
  }

  double _computeCorridorFactor() {
    var factor = 0.0;
    final obstacles = WorldGenerator.generateFor(activeMap);
    for (final o in obstacles) {
      if (o.height < 18.0) continue;
      if (o.type != ObstacleType.building && o.type != ObstacleType.dam) {
        continue;
      }
      if (_z > o.height + 6.0) continue;
      final dx = _x - o.x;
      final dy = _y - o.y;
      final approxR = o.isCylindrical ? o.radius : max(o.width, o.depth) * 0.5;
      final dist = sqrt(dx * dx + dy * dy) - approxR;
      if (dist < 25.0) {
        final local = ((25.0 - max(0.0, dist)) / 25.0).clamp(0.0, 1.0);
        factor = max(factor, local);
      }
    }
    return factor;
  }

  void _checkWaterContact(PhysicsSnapshot snapshot) {
    if (_waterZones.isEmpty ||
        _status == SimulatorStatus.crashed ||
        _status == SimulatorStatus.landed ||
        _status == SimulatorStatus.disarmed) {
      return;
    }
    for (final zone in _waterZones) {
      if (zone.containsPoint(_x, _y) && _z <= zone.surfaceZ + 0.15) {
        _isInWater = true;
        feedback.triggerWaterSplash(_speedKmh);
        _triggerCrash(
          max(_speedKmh / 3.6, crashImpactSpeedMs),
          const Vec3(0, 0, 1),
          snapshot,
          playCrashSound: false,
        );
        return;
      }
    }
  }

  void setGimbalPitch(double degrees) {
    physics.setGimbalPitch(degrees);
    notifyListeners();
  }

  void adjustGimbalPitch(double deltaDegrees) {
    physics.adjustGimbalPitch(deltaDegrees);
    notifyListeners();
  }

  void _checkBatteryFailSafe() {
    if (_battery < 15.0 &&
        _status != SimulatorStatus.rth &&
        _status != SimulatorStatus.landing &&
        _status != SimulatorStatus.landed &&
        _isArmed) {
      triggerRTH();
    }
  }

  double _computeGroundHeightAt(
    double east,
    double north,
    double currentAltitude,
  ) {
    final scenario = WorldGenerator.scenarioFor(activeMap);
    double surface =
        TerrainElevation.solidGroundHeightAt(scenario, east, north);
    final obstacles = WorldGenerator.generateFor(activeMap);
    for (final obstacle in obstacles) {
      if (!obstacle.isWalkableRoof) continue;
      if (!obstacle.coversPoint(east, north)) continue;
      // Obstáculos suspensos (pontes/pórticos) só servem de teto quando o
      // drone já está acima da base e próximo do topo. Nunca puxam para cima
      // um drone que esteja voando abaixo do vão.
      if (obstacle.baseHeight > 0.0) {
        if (currentAltitude < obstacle.baseHeight) continue;
        if (currentAltitude < obstacle.height - 1.5) continue;
      } else if (currentAltitude < obstacle.height - roofSnapMargin) {
        continue;
      }
      if (obstacle.height > surface) {
        surface = obstacle.height;
      }
    }
    return surface;
  }

  // ────────────────────────────────────────────────────────────
  // Loop principal
  // ────────────────────────────────────────────────────────────

  void _recordReplaySample(double dt, double timeSec) {
    if (_recordedGhostFrames.isEmpty) {
      _recordedGhostFrames.add(GhostFrame(
        t: timeSec,
        x: _x,
        y: _y,
        z: _z,
        pitchRad: pitchRad,
        rollRad: rollRad,
        yawRad: yawRad,
      ));
    }
    _ghostSampleAccum += dt;
    if (_ghostSampleAccum >= 0.10) {
      _ghostSampleAccum -= 0.10;
      _recordedGhostFrames.add(GhostFrame(
        t: timeSec,
        x: _x,
        y: _y,
        z: _z,
        pitchRad: pitchRad,
        rollRad: rollRad,
        yawRad: yawRad,
      ));
    }
  }

  /// Avança a simulação 6-DOF com delta time fixo (0.016s).
  void update([double dt = fixedDt]) {
    if (_isPaused) return;

    if (_isReplaying) {
      if (!_isReplayPaused) {
        final dur = replayDurationSeconds;
        _replayTimeSeconds += dt * _replaySpeed;
        if (_replayTimeSeconds >= dur) {
          _replayTimeSeconds = dur;
          _isReplayPaused = true;
        }
      }
      _applyReplaySample(_replayTimeSeconds);
      notifyListeners();
      return;
    }

    _simulationTimeSec += dt;
    _modeSession?.update(dt);

    // Fonte única de verdade: o motor 6-DOF já integra vento, arrasto e
    // descarga de bateria. O FlightPhysics legado NÃO é atualizado neste loop
    // (evita simulação paralela redundante); ele segue apenas como fonte de
    // mapa/perfil/gimbal para compatibilidade dos testes legados.

    _radioSignalStrength = _computeRadioSignalStrength();
    _updateRadioFailsafe(dt);
    _updateAutoManeuver(dt);

    // Falhas realistas opcionais ("Modo Realista"). A severidade é determinística
    // e o módulo de GPS equipado resiste enquanto ela não superar sua tolerância.
    // gps_basic tem failureResistance == 0.0, mantendo o comportamento anterior.
    final gpsFailureSeverity = _computeGpsFailureSeverity();
    _isGpsLost = _weatherProfile.realisticFailuresEnabled &&
        _weatherProfile.gpsLossEnabled &&
        (activeGpsPart.failureResistance <= 0.0 ||
            gpsFailureSeverity > activeGpsPart.failureResistance);
    if (_weatherProfile.realisticFailuresEnabled &&
        _weatherProfile.criticalBatteryRthEnabled &&
        _battery <= 15.0 &&
        _isArmed &&
        _status != SimulatorStatus.landed &&
        _status != SimulatorStatus.crashed) {
      _isCriticalBatteryFailsafe = true;
      if (_flightMode != FlightControlMode.acro) {
        _checkBatteryFailSafe();
      }
    } else {
      _isCriticalBatteryFailsafe = false;
      if (_isArmed && _status != SimulatorStatus.landed) {
        _checkBatteryFailSafe();
      }
    }

    if (_isArmed &&
        _status != SimulatorStatus.landed &&
        _status != SimulatorStatus.crashed &&
        _battery <= 20.0) {
      feedback.triggerLowBattery(batteryPercent: _battery);
    }

    // Em solo/desarmado a atitude é apenas visual (bancada), como antes.
    if (!_isArmed) {
      final lerpFactor = (dt * 10.0).clamp(0.0, 1.0);
      _benchPitchDeg += ((_manualPitch * -25.0) - _benchPitchDeg) * lerpFactor;
      _benchRollDeg += ((_manualRoll * 25.0) - _benchRollDeg) * lerpFactor;
      if (_manualPitch == 0.0 && _benchPitchDeg.abs() < 0.05) {
        _benchPitchDeg = 0.0;
      }
      if (_manualRoll == 0.0 && _benchRollDeg.abs() < 0.05) {
        _benchRollDeg = 0.0;
      }
    } else {
      _benchPitchDeg = 0.0;
      _benchRollDeg = 0.0;
    }

    final prevX = _x;
    final prevY = _y;
    final prevZ = _z;

    // Comandos manuais passam pela latência do rádio equipado (stick lag).
    _smoothManualInputs(dt);
    final input = _buildStickInput();
    final previousVz = _lastSnapshot?.velocity.z ?? 0.0;
    final groundHeightM = _computeGroundHeightAt(_x, _y, _z);
    _currentGroundHeightM = groundHeightM;

    // Clima dinâmico + turbulência de esteira perto de prédios/represa (somente com vento ativo).
    final corridorFactor = _computeCorridorFactor();
    Vec3? externalTurbulenceForce;
    if (_isArmed &&
        _windMultiplier > 0.001 &&
        _weatherProfile.preset != WeatherPreset.clear) {
      final weatherWind = _weatherProfile.computeWindVector(
        x: _x,
        y: _y,
        z: _z,
        timeSec: _simulationTimeSec,
        corridorFactor: corridorFactor,
      );
      final gpsWindRejection = activeGpsPart.windRejection.clamp(0.0, 0.6);
      final turbScale =
          (0.08 * _weatherProfile.gustIntensity + 0.18 * corridorFactor) *
              _windMultiplier *
              (1.0 - gpsWindRejection);
      if (turbScale > 0.001) {
        externalTurbulenceForce = Vec3(
          (weatherWind.wx - sixDof.baseWindWorld.x) * turbScale,
          (weatherWind.wy - sixDof.baseWindWorld.y) * turbScale,
          weatherWind.wz * (0.25 + 0.35 * corridorFactor),
        );
      }
    }

    _updateThermalAndPower(dt, motorNormalizedRpm);
    final effectivePower =
        _isCriticalBatteryFailsafe && _flightMode == FlightControlMode.acro
            ? min(_effectivePowerScale, 0.72)
            : _effectivePowerScale;

    var effectiveMode =
        isMissionAutopilotActive ? FlightControlMode.stabilized : _flightMode;
    if (_isGpsLost &&
        !isMissionAutopilotActive &&
        effectiveMode == FlightControlMode.stabilized) {
      effectiveMode = FlightControlMode.sport;
    }
    if (_isRadioFailsafeActive) {
      effectiveMode = FlightControlMode.stabilized;
    } else if (_activeAutoManeuver != null) {
      effectiveMode = FlightControlMode.acro;
    } else if (_autoHoverActive &&
        _manualSticksReleased &&
        !isMissionAutopilotActive) {
      effectiveMode = FlightControlMode.stabilized;
    }

    var snapshot = sixDof.step(
      input: input,
      dt: dt,
      mode: effectiveMode,
      groundHeightM: groundHeightM,
      externalTurbulenceForce: externalTurbulenceForce,
      powerScale: effectivePower,
    );

    _applySnapshot(snapshot);
    final collision = _resolveWorldCollisions(
      snapshot,
      prevX: prevX,
      prevY: prevY,
      prevZ: prevZ,
    );
    final minClearance = collision.minClearance;
    snapshot = _lastSnapshot ?? snapshot;
    _checkWaterContact(snapshot);
    snapshot = _lastSnapshot ?? snapshot;
    _enforceGeofenceAndNfz(snapshot);
    _currentGroundHeightM = _computeGroundHeightAt(_x, _y, _z);

    // Impacto violento no solo ou telhado durante voo armado.
    if (_status != SimulatorStatus.crashed &&
        snapshot.isGrounded &&
        previousVz < -hardGroundImpactMs) {
      _triggerCrash(previousVz.abs(), const Vec3(0, 0, 1), snapshot);
    }
    _advanceStatusMachine();

    if (_status == SimulatorStatus.crashed) {
      _crashTimer += dt;
    }

    // Gravação da caixa-preta (Blackbox) durante voo ativo.
    if (_isArmed &&
        _status != SimulatorStatus.landed &&
        _status != SimulatorStatus.crashed) {
      blackboxRecorder.record(BlackboxSample(
        timeSec: _simulationTimeSec,
        speedMs: snapshot.speedMps,
        altitudeM: _z,
        throttle: ((input.throttle + 1.0) * 0.5).clamp(0.0, 1.0),
        batteryPercent: _battery,
        voltageV: _batteryVoltageV,
      ));
    }

    final race = _raceManager;
    if (race != null && isRaceMode) {
      if (race.status == RaceStatus.racing &&
          _status != SimulatorStatus.crashed) {
        _recordReplaySample(dt, race.elapsedSeconds);
      }
      race.update(
        dt: dt,
        x: _x,
        y: _y,
        z: _z,
        speedKmh: _speedKmh,
        crashed: _status == SimulatorStatus.crashed,
      );
    }

    final freestyle = _freestyleManager;
    if (freestyle != null && _simulatorMode == SimulatorMode.freestyle) {
      if (_isArmed && _status != SimulatorStatus.crashed) {
        _sessionRecordingTimeSec += dt;
        _recordReplaySample(dt, _sessionRecordingTimeSec);
      }
      freestyle.update(
        dt: dt,
        altitude: _z,
        speedKmh: _speedKmh,
        verticalSpeedMs: snapshot.verticalSpeedMps,
        omegaPitchRadS: snapshot.angularVelocityBody.x,
        omegaRollRadS: snapshot.angularVelocityBody.y,
        omegaYawRadS: snapshot.angularVelocityBody.z,
        minObstacleClearance: minClearance,
        crashed: _status == SimulatorStatus.crashed,
        upWorldZ:
            snapshot.orientation.rotateBodyToWorld(const Vec3(0.0, 0.0, 1.0)).z,
        horizontalSpeedMs: sqrt(snapshot.velocity.x * snapshot.velocity.x +
            snapshot.velocity.y * snapshot.velocity.y),
        inTightGap: collision.inTightGap,
        underBridge: collision.underBridge,
      );
    }

    final mission = _missionManager;
    if (mission != null && _simulatorMode == SimulatorMode.missions) {
      if (_isArmed && _status != SimulatorStatus.crashed) {
        _sessionRecordingTimeSec += dt;
        _recordReplaySample(dt, _sessionRecordingTimeSec);
      }
      mission.update(
        dt: dt,
        x: _x,
        y: _y,
        z: _z,
        isLanded: _status == SimulatorStatus.landed,
        isGrounded: snapshot.isGrounded,
        groundHeightM: _currentGroundHeightM,
        crashed: _status == SimulatorStatus.crashed,
        inNoFlyZone: _inNoFlyZone,
        geofenceBreach: _isGeofenceBreach,
        headingRad: _yaw * pi / 180.0,
        verticalSpeedMs: snapshot.verticalSpeedMps,
        isOnGround: snapshot.isGrounded,
      );
      final desiredPayload = mission.activeCargoMassKg;
      if ((desiredPayload - _appliedPayloadMassKg).abs() > 1e-6) {
        _appliedPayloadMassKg = desiredPayload;
        sixDof.updatePayloadMassKg(desiredPayload);
      }
    }

    if (_simulatorMode == SimulatorMode.training) {
      final ex = trainingManager.currentExercise;
      var passedGate = false;
      if (ex.id == TrainingExerciseId.gatePass && _isArmed) {
        for (var s = 1; s <= 4; s++) {
          final frac = s / 4.0;
          final sx = prevX + (_x - prevX) * frac;
          final sy = prevY + (_y - prevY) * frac;
          final sz = prevZ + (_z - prevZ) * frac;
          final d = sqrt(pow(sx - ex.targetX, 2) +
              pow(sy - ex.targetY, 2) +
              pow(sz - ex.targetZ, 2));
          if (d <= 4.0) {
            passedGate = true;
            break;
          }
        }
      }
      final horizSpeed = sqrt(snapshot.velocity.x * snapshot.velocity.x +
          snapshot.velocity.y * snapshot.velocity.y);
      final completedNow = trainingManager.update(
        dt: dt,
        x: _x,
        y: _y,
        z: _z,
        speedMs: snapshot.speedMps,
        horizontalSpeedMs: horizSpeed,
        headingDeg: _yaw,
        rollRad: rollRad,
        pitchRad: pitchRad,
        isAirborne: _isArmed && _z > _currentGroundHeightM + 0.25,
        isOnWalkableRoof: _currentGroundHeightM > 0.5,
        isAcroMode: _flightMode == FlightControlMode.acro,
        passedTrainingGate: passedGate,
      );
      if (completedNow) {
        feedback.triggerFinish();
        _persistTrainingProgress();
        final exerciseId = ex.id.name;
        records.markTrainingRewarded(exerciseId).then((isFirst) async {
          if (_disposed || !isFirst) return;
          final reward = CoinRewardCalculator.forTraining(
            isFirstCompletion: true,
          );
          if (reward > 0) {
            await records.addCoins(reward);
            if (_disposed) return;
            _lastEarnedCoins = reward;
            _lastCoinRewardReason = 'Treino concluído: ${ex.title}';
            _safeNotify();
          }
        });
      }
    }

    _impactShake = max(0.0, _impactShake - dt * 1.5);
    notifyListeners();
  }

  void _enforceGeofenceAndNfz(PhysicsSnapshot snapshot) {
    final validation = GeofenceValidator.validateCartesian(
      x: _x,
      y: _y,
      velocityX: snapshot.velocity.x,
      velocityY: snapshot.velocity.y,
      maxRadiusMeters: activeMap.radiusMeters,
      warningRadiusMeters: activeMap.warningRadiusMeters,
      noFlyZones: activeMap.noFlyZones,
      origin: activeMap.center,
    );

    _inNoFlyZone = validation.inNoFlyZone;
    _currentNfzName = validation.currentNfzName;
    _isGeofenceWarning = validation.isGeofenceWarning;
    _isGeofenceBreach = validation.isGeofenceBreach;

    if (validation.isGeofenceBreach &&
        _isArmed &&
        _status != SimulatorStatus.crashed &&
        _status != SimulatorStatus.landed) {
      sixDof.applyExternalCollisionCorrection(
        correctedPosition: Vec3(validation.x, validation.y, _z),
        correctedVelocity: Vec3(
          validation.velocityX,
          validation.velocityY,
          snapshot.velocity.z,
        ),
      );
      _x = validation.x;
      _y = validation.y;
      _lastSnapshot = sixDof.snapshot;
    }

    if ((_inNoFlyZone || _isGeofenceWarning) &&
        _isArmed &&
        _status != SimulatorStatus.crashed &&
        _status != SimulatorStatus.landed) {
      feedback.triggerWarning();
    }
  }

  void _applySnapshot(PhysicsSnapshot snapshot) {
    _previousSnapshot = _lastSnapshot;
    _lastSnapshot = snapshot;
    _x = snapshot.position.x;
    _y = snapshot.position.y;
    _z = snapshot.position.z;
    _yaw = ((-snapshot.yawRad * 180.0 / pi) % 360.0 + 360.0) % 360.0;
    if (snapshot.orientation.rotateBodyToWorld(const Vec3(0.0, 0.0, 1.0)).z >
        0.35) {
      _stableHeadingDeg = _yaw;
    }
    if (_isArmed && _z > 0.25) {
      if (_trailPoints.isEmpty) {
        _trailPoints.add((_x, _y));
      } else {
        final (lx, ly) = _trailPoints.last;
        final dx = _x - lx;
        final dy = _y - ly;
        if (dx * dx + dy * dy >= 6.25) {
          _trailPoints.add((_x, _y));
          if (_trailPoints.length > 45) {
            _trailPoints.removeAt(0);
          }
        }
      }
    }
    _speedKmh = snapshot.speedKmh;
    _battery = snapshot.batteryPercent;
    _windSpeedMps = snapshot.windVelocityWorld.length;
  }

  double _safeCruiseAltitudeTo(double tx, double ty, double targetZ) {
    var safeZ = targetZ;
    final sx = tx - _x;
    final sy = ty - _y;
    final segLenSq = sx * sx + sy * sy;
    final obstacles = WorldGenerator.generateFor(activeMap);
    for (final o in obstacles) {
      final clearanceR =
          o.isCylindrical ? o.radius + 3.5 : max(o.width, o.depth) * 0.72 + 3.5;
      var t = 0.0;
      if (segLenSq > 1e-4) {
        t = (((o.x - _x) * sx + (o.y - _y) * sy) / segLenSq).clamp(0.0, 1.0);
      }
      final closestX = _x + sx * t;
      final closestY = _y + sy * t;
      final dx = o.x - closestX;
      final dy = o.y - closestY;
      if (dx * dx + dy * dy <= clearanceR * clearanceR) {
        final distToTarget = sqrt(pow(o.x - tx, 2) + pow(o.y - ty, 2));
        if (t > 0.92 && distToTarget < clearanceR && targetZ >= o.height) {
          continue;
        }
        safeZ = max(safeZ, o.height + 5.5);
      }
    }
    return safeZ.clamp(targetZ, activeMap.maxAltitudeMeters - 2.0);
  }

  /// Gera sticks sintéticos para modos automáticos (decolagem, RTH, pouso, missão autônoma).
  PilotStickInput _buildAutoManeuverInput() {
    final type = _activeAutoManeuver;
    if (type == null) return PilotStickInput.neutral;
    final elapsed = _autoManeuverElapsedS;

    // Fase 1 (~0.15s): pulso de throttle para ganhar margem vertical.
    if (elapsed < 0.15) {
      return const PilotStickInput(throttle: 0.85);
    }

    // Fase 2 (~0.45s): rotação completa de 360° em acro.
    if (elapsed < 0.60) {
      return switch (type) {
        AutoManeuverType.flipForward =>
          const PilotStickInput(throttle: 0.55, pitch: 1.0),
        AutoManeuverType.barrelRollRight =>
          const PilotStickInput(throttle: 0.55, roll: 1.0),
        AutoManeuverType.powerFlip =>
          const PilotStickInput(throttle: 0.90, pitch: 1.0),
      };
    }

    // Fase 3 (~0.15s): nivelamento de saída.
    return const PilotStickInput(throttle: 0.0);
  }

  PilotStickInput _buildAutoHoverInput() {
    final yawRadNow = _lastSnapshot?.yawRad ?? 0.0;
    final forwardX = -sin(yawRadNow);
    final forwardY = cos(yawRadNow);
    final rightX = cos(yawRadNow);
    final rightY = sin(yawRadNow);
    final vx = _lastSnapshot?.velocity.x ?? 0.0;
    final vy = _lastSnapshot?.velocity.y ?? 0.0;

    final errVx = -vx;
    final errVy = -vy;
    final pitch =
        ((errVx * forwardX + errVy * forwardY) * 0.12).clamp(-0.35, 0.35);
    final roll = ((errVx * rightX + errVy * rightY) * 0.12).clamp(-0.35, 0.35);
    return PilotStickInput(pitch: pitch, roll: roll);
  }

  bool get _isInActiveFlight =>
      _isArmed &&
      _status != SimulatorStatus.landed &&
      _status != SimulatorStatus.disarmed &&
      _status != SimulatorStatus.crashed;

  void _updateRadioFailsafe(double dt) {
    if (!_isInActiveFlight) {
      _radioFailsafeTimerS = 0.0;
      if (_isRadioFailsafeActive) {
        _isRadioFailsafeActive = false;
        _radioFailsafeEngagedRth = false;
        _statusBeforeRadioFailsafe = null;
      }
      return;
    }

    final signal = _radioSignalStrength;
    if (!_isRadioFailsafeActive) {
      final eligible = (_status == SimulatorStatus.flying ||
              _status == SimulatorStatus.hovering) &&
          !isMissionAutopilotActive &&
          _manualSticksReleased;
      if (signal <= 0.0 && eligible) {
        _radioFailsafeTimerS += dt;
        if (_radioFailsafeTimerS > _radioFailsafeDelayS) {
          _activateRadioFailsafe();
        }
      } else {
        _radioFailsafeTimerS = 0.0;
      }
    } else {
      _radioFailsafeTimerS += dt;
      if (signal > _radioFailsafeRecoverySignal) {
        _deactivateRadioFailsafe();
      }
    }
  }

  void _activateRadioFailsafe() {
    _isRadioFailsafeActive = true;
    _statusBeforeRadioFailsafe = _status;
    _radioFailsafeEngagedRth = false;

    if (_status == SimulatorStatus.flying ||
        _status == SimulatorStatus.hovering ||
        _status == SimulatorStatus.takingOff) {
      // GPS de alta confiabilidade de RTH mantém o retorno automático mesmo
      // com perda de GPS, em vez de executar apenas um pouso no local.
      final gpsRthCapable = !_isGpsLost || activeGpsPart.rthReliability >= 0.85;
      final canRth =
          hasRadioCapability(RadioCapability.returnToHome) && gpsRthCapable;
      if (canRth) {
        _status = SimulatorStatus.rth;
      } else {
        _landingTargetX = _x;
        _landingTargetY = _y;
        _status = SimulatorStatus.landing;
      }
      _radioFailsafeEngagedRth = true;
    }
  }

  void _deactivateRadioFailsafe() {
    _isRadioFailsafeActive = false;
    _radioFailsafeTimerS = 0.0;

    final previous = _statusBeforeRadioFailsafe;
    final canReturnControl = _radioFailsafeEngagedRth &&
        previous != null &&
        (_status == SimulatorStatus.rth ||
            _status == SimulatorStatus.landing) &&
        _z > _currentGroundHeightM + 0.5;
    if (canReturnControl) {
      _status = previous == SimulatorStatus.takingOff
          ? SimulatorStatus.hovering
          : previous;
    }
    _radioFailsafeEngagedRth = false;
    _statusBeforeRadioFailsafe = null;
  }

  void _updateAutoManeuver(double dt) {
    if (_autoManeuverCooldownS > 0.0) {
      _autoManeuverCooldownS = max(0.0, _autoManeuverCooldownS - dt);
    }

    if (_activeAutoManeuver == null) return;
    if (!_isArmed ||
        _status != SimulatorStatus.flying ||
        _isRadioFailsafeActive) {
      _finishAutoManeuver();
      return;
    }

    _autoManeuverElapsedS += dt;
    if (_autoManeuverElapsedS >= _autoManeuverDurationS) {
      _finishAutoManeuver();
    }
  }

  PilotStickInput _buildStickInput() {
    if (_activeAutoManeuver != null) {
      return _buildAutoManeuverInput();
    }

    if (_autoHoverActive &&
        _manualSticksReleased &&
        !isMissionAutopilotActive &&
        (_status == SimulatorStatus.hovering ||
            _status == SimulatorStatus.flying)) {
      return _buildAutoHoverInput();
    }

    switch (_status) {
      case SimulatorStatus.takingOff:
        final throttle = ((_takeoffTargetAltitude - _z) * 0.6).clamp(-0.3, 1.0);
        return PilotStickInput(throttle: throttle);

      case SimulatorStatus.rth:
        // Navega para o Home com controlador de velocidade em malha fechada.
        final dx = -_x;
        final dy = -_y;
        final yawRadNow = _lastSnapshot?.yawRad ?? 0.0;
        final forwardX = -sin(yawRadNow);
        final forwardY = cos(yawRadNow);
        final rightX = cos(yawRadNow);
        final rightY = sin(yawRadNow);

        final vx = _lastSnapshot?.velocity.x ?? 0.0;
        final vy = _lastSnapshot?.velocity.y ?? 0.0;

        // Com GPS degradado, reduz a velocidade de cruzeiro conforme a precisão
        // do módulo equipado para manter um retorno seguro e preciso.
        final gpsRthDegraded =
            _isGpsLost && activeGpsPart.rthReliability >= 0.85;
        final rthMaxSpeed = gpsRthDegraded
            ? (8.0 - activeGpsPart.positionAccuracyM).clamp(4.0, 8.0)
            : 8.0;

        // Velocidade desejada proporcional à distância restante (com teto).
        final desiredVx = (dx * 1.2).clamp(-rthMaxSpeed, rthMaxSpeed);
        final desiredVy = (dy * 1.2).clamp(-rthMaxSpeed, rthMaxSpeed);
        final errVx = desiredVx - vx;
        final errVy = desiredVy - vy;

        final forwardError = errVx * forwardX + errVy * forwardY;
        final rightError = errVx * rightX + errVy * rightY;

        return PilotStickInput(
          throttle: ((rthAltitude - _z) * 0.4).clamp(-0.5, 1.0),
          pitch: (forwardError * 0.16).clamp(-0.6, 0.6),
          roll: (rightError * 0.16).clamp(-0.6, 0.6),
        );

      case SimulatorStatus.landing:
        // Desce mantendo correção horizontal suave sobre o ponto alvo de pouso.
        final yawRadNow = _lastSnapshot?.yawRad ?? 0.0;
        final forwardX = -sin(yawRadNow);
        final forwardY = cos(yawRadNow);
        final rightX = cos(yawRadNow);
        final rightY = sin(yawRadNow);
        final vx = _lastSnapshot?.velocity.x ?? 0.0;
        final vy = _lastSnapshot?.velocity.y ?? 0.0;

        final errVx = ((_landingTargetX - _x) * 0.9).clamp(-3.0, 3.0) - vx;
        final errVy = ((_landingTargetY - _y) * 0.9).clamp(-3.0, 3.0) - vy;

        return PilotStickInput(
          throttle: -1.0,
          pitch:
              ((errVx * forwardX + errVy * forwardY) * 0.12).clamp(-0.4, 0.4),
          roll: ((errVx * rightX + errVy * rightY) * 0.12).clamp(-0.4, 0.4),
        );

      case SimulatorStatus.hovering:
      case SimulatorStatus.flying:
        final cp = _missionManager?.activeCheckpoint;
        if (isMissionAutopilotActive && cp != null) {
          final action = cp.effectiveAction;
          final isFilming = action == CheckpointAction.filmSubject &&
              cp.subjectX != null &&
              cp.subjectY != null;
          final dx = cp.x - _x;
          final dy = cp.y - _y;
          final horizDist = sqrt(dx * dx + dy * dy);
          if (cp.requireLanding && horizDist < 2.2 && _z <= cp.z + 14.0) {
            _landingTargetX = cp.x;
            _landingTargetY = cp.y;
            _status = SimulatorStatus.landing;
            return const PilotStickInput(throttle: -1.0);
          }

          final yawRadNow = _lastSnapshot?.yawRad ?? 0.0;
          final forwardX = -sin(yawRadNow);
          final forwardY = cos(yawRadNow);
          final rightX = cos(yawRadNow);
          final rightY = sin(yawRadNow);

          final vx = _lastSnapshot?.velocity.x ?? 0.0;
          final vy = _lastSnapshot?.velocity.y ?? 0.0;

          final baseTargetAlt = cp.requireLanding ? (cp.z + 5.0) : cp.z;
          final cruiseAlt = _safeCruiseAltitudeTo(cp.x, cp.y, baseTargetAlt);
          final needClimbFirst = _z < cruiseAlt - 2.5 && horizDist > 10.0;
          final maxHorizSpeed = needClimbFirst ? 1.5 : 9.0;
          final holdForFilming =
              isFilming && horizDist <= cp.captureRadius * 0.55;

          final desiredVx = holdForFilming
              ? 0.0
              : (dx * 1.1).clamp(-maxHorizSpeed, maxHorizSpeed);
          final desiredVy = holdForFilming
              ? 0.0
              : (dy * 1.1).clamp(-maxHorizSpeed, maxHorizSpeed);
          final errVx = desiredVx - vx;
          final errVy = desiredVy - vy;

          final forwardError = errVx * forwardX + errVy * forwardY;
          final rightError = errVx * rightX + errVy * rightY;

          var yawCmd = 0.0;
          if (isFilming) {
            final sx = cp.subjectX! - _x;
            final sy = cp.subjectY! - _y;
            if (sx * sx + sy * sy > 1e-6) {
              final targetYawDeg = (atan2(sx, sy) * 180.0 / pi + 360.0) % 360.0;
              var yawErr = targetYawDeg - _yaw;
              if (yawErr > 180.0) yawErr -= 360.0;
              if (yawErr < -180.0) yawErr += 360.0;
              yawCmd = (yawErr * pi / 180.0 * 0.85).clamp(-0.6, 0.6);
            }
          } else if (horizDist > 4.0) {
            final targetYawDeg = (atan2(dx, dy) * 180.0 / pi + 360.0) % 360.0;
            var yawErr = targetYawDeg - _yaw;
            if (yawErr > 180.0) yawErr -= 360.0;
            if (yawErr < -180.0) yawErr += 360.0;
            yawCmd = (yawErr * pi / 180.0 * 0.85).clamp(-0.6, 0.6);
          }

          return PilotStickInput(
            throttle: ((cruiseAlt - _z) * 0.55).clamp(-0.65, 1.0),
            yaw: yawCmd,
            pitch: (forwardError * 0.16).clamp(-0.6, 0.6),
            roll: (rightError * 0.16).clamp(-0.6, 0.6),
          );
        }

        final rateScale = _dualRatesActive ? _dualRatesMultiplier : 1.0;
        return PilotStickInput(
          throttle: _smoothedThrottle,
          pitch: (_smoothedPitch * rateScale).clamp(-1.0, 1.0),
          roll: (_smoothedRoll * rateScale).clamp(-1.0, 1.0),
          yaw: (_smoothedYaw * rateScale).clamp(-1.0, 1.0),
        );

      case SimulatorStatus.disarmed:
      case SimulatorStatus.landed:
      case SimulatorStatus.crashed:
        return PilotStickInput.neutral;
    }
  }

  void _advanceStatusMachine() {
    switch (_status) {
      case SimulatorStatus.takingOff:
        if (_z >= _takeoffTargetAltitude - 0.15) {
          _status = SimulatorStatus.hovering;
        }
        break;

      case SimulatorStatus.rth:
        if (sqrt(_x * _x + _y * _y) < 1.5) {
          // Alinhado ao Home: encaixa o ponto de pouso e inicia a descida.
          _x = 0.0;
          _y = 0.0;
          _landingTargetX = 0.0;
          _landingTargetY = 0.0;
          _status = SimulatorStatus.landing;
        }
        break;

      case SimulatorStatus.landing:
        if (_z <= _currentGroundHeightM + 0.08) {
          _z = _currentGroundHeightM;
          // Pouso automático no solo: encaixa no Home se já estiver próximo.
          if (_currentGroundHeightM <= 0.01 && sqrt(_x * _x + _y * _y) <= 2.5) {
            _x = 0.0;
            _y = 0.0;
          }
          _status = SimulatorStatus.landed;
          _isArmed = false;
          sixDof.setArmed(false);
        }
        break;

      case SimulatorStatus.crashed:
        // Mantém o card de queda visível por um instante antes de encerrar.
        if (_z <= _currentGroundHeightM + 0.02 && _crashTimer >= 0.5) {
          _z = _currentGroundHeightM;
          _status = SimulatorStatus.landed;
          _isArmed = false;
        }
        break;

      case SimulatorStatus.hovering:
      case SimulatorStatus.flying:
      case SimulatorStatus.disarmed:
      case SimulatorStatus.landed:
        break;
    }
  }

  // ────────────────────────────────────────────────────────────
  // Colisão com obstáculos 3D
  // ────────────────────────────────────────────────────────────

  ({double minClearance, bool inTightGap, bool underBridge})
      _resolveWorldCollisions(
    PhysicsSnapshot snapshot, {
    double? prevX,
    double? prevY,
    double? prevZ,
  }) {
    if (_status == SimulatorStatus.crashed ||
        _status == SimulatorStatus.landed ||
        _status == SimulatorStatus.disarmed) {
      return (minClearance: 999.0, inTightGap: false, underBridge: false);
    }

    final obstacles = WorldGenerator.generateFor(activeMap);
    if (obstacles.isEmpty) {
      return (minClearance: 999.0, inTightGap: false, underBridge: false);
    }

    var east = snapshot.position.x;
    var north = snapshot.position.y;
    var altitude = snapshot.position.z;
    final startX = prevX ?? east;
    final startY = prevY ?? north;
    final startZ = prevZ ?? altitude;
    final velocity = snapshot.velocity;
    var correctedVelocityZ = velocity.z;

    double velocityEast = velocity.x;
    double velocityNorth = velocity.y;

    bool collided = false;
    bool topImpact = false;
    double impactSpeed = 0.0;
    double normalX = 0.0;
    double normalY = 0.0;
    double normalZ = 0.0;
    double minClearance = 999.0;
    final scenario = WorldGenerator.scenarioFor(activeMap);
    final trackClearance = _simulatorMode == SimulatorMode.freestyle;
    final nearObstacleDirs = <(double, double)>[];

    for (final WorldObstacle rawObstacle in obstacles) {
      var obstacle = rawObstacle.atTime(_simulationTimeSec);
      if (!rawObstacle.collisionOnly &&
          !rawObstacle.isMoving &&
          rawObstacle.baseHeight == 0.0 &&
          (rawObstacle.type == ObstacleType.tree ||
              rawObstacle.type == ObstacleType.rock)) {
        final terrainOffset = TerrainElevation.solidGroundHeightAt(
          scenario,
          obstacle.x,
          obstacle.y,
        );
        if (terrainOffset > 0.05) {
          obstacle = WorldObstacle(
            id: obstacle.id,
            type: obstacle.type,
            x: obstacle.x,
            y: obstacle.y,
            width: obstacle.width,
            depth: obstacle.depth,
            height: obstacle.height + terrainOffset,
            baseHeight: terrainOffset,
            radius: obstacle.radius,
          );
        }
      }
      if (trackClearance && altitude < obstacle.height + 3.0) {
        final dxObs = obstacle.x - east;
        final dyObs = obstacle.y - north;
        final distCenter = sqrt(dxObs * dxObs + dyObs * dyObs);
        final approxRadius = obstacle.isCylindrical
            ? obstacle.radius
            : max(obstacle.width, obstacle.depth) * 0.5;
        final clearance = distCenter - approxRadius;
        if (clearance < minClearance) {
          minClearance = clearance;
        }
        if (clearance < 12.0 &&
            altitude < obstacle.height + 1.5 &&
            distCenter > 1e-3) {
          nearObstacleDirs.add((dxObs / distCenter, dyObs / distCenter));
        }
      }

      double? hitX;
      double? hitY;
      double? hitZ;
      var hitTop = false;
      var prevSx = startX;
      var prevSy = startY;
      var prevSz = startZ;

      // CCD 3D (swept-sphere): amostra o segmento completo de cada obstáculo,
      // incluindo mergulhos verticais, para impedir tunneling contra telhados,
      // pontes e topos sólidos.
      final segDx = east - startX;
      final segDy = north - startY;
      final segDz = altitude - startZ;
      final segLength3d = sqrt(segDx * segDx + segDy * segDy + segDz * segDz);
      final ccdSamples = segLength3d > droneRadiusMeters * 0.5
          ? (segLength3d / (droneRadiusMeters * 0.5)).ceil().clamp(4, 32)
          : 1;

      for (var s = 1; s <= ccdSamples; s++) {
        final frac = s / ccdSamples;
        final sx = startX + segDx * frac;
        final sy = startY + segDy * frac;
        final sz = startZ + segDz * frac;

        // Varredura do topo (telhado, convés de ponte, silo, torre...):
        // detecta a travessia do plano superior mesmo em mergulhos rápidos.
        if (sz < obstacle.height && prevSz >= obstacle.height) {
          final deltaZ = prevSz - sz;
          final crossT =
              deltaZ > 1e-6 ? (prevSz - obstacle.height) / deltaZ : 0.0;
          final topX = prevSx + (sx - prevSx) * crossT;
          final topY = prevSy + (sy - prevSy) * crossT;
          if (obstacle.collidesAt(
            topX,
            topY,
            droneRadiusMeters,
            obstacle.height - 0.001,
          )) {
            hitX = topX;
            hitY = topY;
            hitZ = obstacle.height;
            hitTop = true;
            break;
          }
        }

        if (sz >= obstacle.height - 0.05) {
          prevSx = sx;
          prevSy = sy;
          prevSz = sz;
          continue;
        }
        if (obstacle.isWalkableRoof &&
            obstacle.coversPoint(sx, sy) &&
            sz >= obstacle.height - roofSnapMargin) {
          prevSx = sx;
          prevSy = sy;
          prevSz = sz;
          continue;
        }
        if (obstacle.collidesAt(sx, sy, droneRadiusMeters, sz)) {
          hitX = sx;
          hitY = sy;
          hitZ = sz;
          break;
        }
        prevSx = sx;
        prevSy = sy;
        prevSz = sz;
      }
      if (hitX == null || hitY == null) continue;

      if (hitTop) {
        // Impacto/pouso no topo: mantém o drone acima da superfície sólida.
        east = hitX;
        north = hitY;
        altitude = hitZ ?? obstacle.height;
        if (obstacle.isWalkableRoof) {
          velocityEast *= 0.55;
          velocityNorth *= 0.55;
        }
        if (correctedVelocityZ < 0.0) correctedVelocityZ = 0.0;
        final verticalImpact = max(0.0, -velocity.z);
        if (verticalImpact >= impactSpeed) {
          impactSpeed = verticalImpact;
          normalX = 0.0;
          normalY = 0.0;
          normalZ = 1.0;
          topImpact = true;
        }
        collided = true;
        continue;
      }

      final resolved = obstacle.resolve(
        hitX,
        hitY,
        droneRadiusMeters,
        hitZ ?? altitude,
      );
      east = resolved.x;
      north = resolved.y;
      if (resolved.pushedDown) {
        altitude = resolved.z;
        if (correctedVelocityZ > 0.0) correctedVelocityZ = 0.0;
      }

      final approaching =
          -(velocityEast * resolved.normalX + velocityNorth * resolved.normalY);
      final effectiveImpact = approaching > 0.0
          ? approaching
          : sqrt(velocityEast * velocityEast + velocityNorth * velocityNorth);
      if (effectiveImpact > impactSpeed) {
        impactSpeed = effectiveImpact;
        normalX = resolved.normalX;
        normalY = resolved.normalY;
        normalZ = 0.0;
        topImpact = false;
      }
      collided = true;
    }

    var inTightGap = false;
    if (nearObstacleDirs.length >= 2) {
      for (var i = 0; i < nearObstacleDirs.length && !inTightGap; i++) {
        for (var j = i + 1; j < nearObstacleDirs.length; j++) {
          final dot = nearObstacleDirs[i].$1 * nearObstacleDirs[j].$1 +
              nearObstacleDirs[i].$2 * nearObstacleDirs[j].$2;
          if (dot < -0.25) {
            inTightGap = true;
            break;
          }
        }
      }
    }
    final underBridge = trackClearance &&
        WorldGenerator.scenarioFor(activeMap) == WorldScenario.canyon &&
        (north + 60.0).abs() <= 6.5 &&
        east >= -215.0 &&
        east <= 205.0 &&
        altitude >= 1.5 &&
        altitude <= 25.0;

    if (!collided) {
      return (
        minClearance: minClearance,
        inTightGap: inTightGap,
        underBridge: underBridge,
      );
    }

    // Ricochete afastando da normal (restituição 0.35).
    final correctedVelocity = Vec3(
      velocityEast - (1.0 + collisionRestitution) * impactSpeed * normalX,
      velocityNorth - (1.0 + collisionRestitution) * impactSpeed * normalY,
      correctedVelocityZ,
    );

    final angularMagnitude =
        (4.0 + 6.0 * (impactSpeed / 12.0)).clamp(4.0, 10.0);
    final angularImpulse = Vec3(
      (normalY * angularMagnitude).clamp(-10.0, 10.0),
      (-normalX * angularMagnitude).clamp(-10.0, 10.0),
      ((normalX - normalY) * angularMagnitude * 0.35).clamp(-10.0, 10.0),
    );

    sixDof.applyExternalCollisionCorrection(
      correctedPosition: Vec3(east, north, altitude),
      correctedVelocity: correctedVelocity,
      angularImpulseBody: angularImpulse,
    );

    _impactShake = max(_impactShake, (impactSpeed / 10.0).clamp(0.2, 1.0));
    _x = east;
    _y = north;
    _z = altitude;
    _lastSnapshot = sixDof.snapshot;

    // Dutos protegem as hélices: raspões leves custam menos e o limiar de
    // crash efetivo sobe, simulando a estrutura protetora.
    final ductedProtection = activePropellerPart.ducted ? 0.72 : 1.0;
    final effectiveImpactSpeed = impactSpeed * ductedProtection;

    final crashThreshold = topImpact ? hardGroundImpactMs : crashImpactSpeedMs;
    if (effectiveImpactSpeed >= crashThreshold) {
      _triggerCrash(
        effectiveImpactSpeed,
        Vec3(normalX, normalY, normalZ),
        _lastSnapshot!,
      );
    } else if (_simulatorMode == SimulatorMode.freestyle) {
      // Toque leve/raspão: penaliza combo sem encerrar a sessão.
      _freestyleManager?.registerLightContact(
        impactSpeedMs: effectiveImpactSpeed,
      );
    }
    return (
      minClearance: minClearance,
      inTightGap: inTightGap,
      underBridge: underBridge,
    );
  }

  /// Dispara o estado de crash: corta os motores e registra o impacto.
  void _triggerCrash(
    double impactSpeedMs,
    Vec3 normal,
    PhysicsSnapshot snapshot, {
    bool playCrashSound = true,
  }) {
    _status = SimulatorStatus.crashed;
    _isArmed = false;
    sixDof.setArmed(false);
    if (_simulatorMode == SimulatorMode.freestyle) {
      _freestyleManager?.onFatalCrash();
    }

    _crashImpactSpeedKmh = impactSpeedMs * 3.6;
    _lastCrashTimestamp = DateTime.now();
    _crashTimer = 0.0;
    _impactShake = 1.0;
    if (playCrashSound) {
      feedback.triggerCrash(_crashImpactSpeedKmh);
    }

    // Ricochete + giro violento proporcional à batida.
    final magnitude = (4.0 + 6.0 * (impactSpeedMs / 12.0)).clamp(4.0, 10.0);
    sixDof.applyExternalCollisionCorrection(
      correctedPosition: snapshot.position,
      correctedVelocity: Vec3(
        snapshot.velocity.x * 0.65 + normal.x * magnitude * 0.4,
        snapshot.velocity.y * 0.65 + normal.y * magnitude * 0.4,
        max(0.0, snapshot.velocity.z * 0.3),
      ),
      angularImpulseBody: Vec3(
        normal.y * magnitude,
        -normal.x * magnitude,
        magnitude * 0.6,
      ),
    );

    _lastSnapshot = sixDof.snapshot;
  }
}

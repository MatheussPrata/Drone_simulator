import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:drone_simulator/models/workshop_parts.dart';
import 'package:drone_simulator/services/feedback_service.dart';
import 'package:drone_simulator/simulation/race_manager.dart';
import 'package:drone_simulator/simulation/simulator_controller.dart';
import 'package:drone_simulator/simulation/world_generator.dart';
import 'package:drone_simulator/widgets/scene3d_web_bridge.dart';

/// Widget de renderização do cenário 3D em Three.js local via WebView.
///
/// Substitui o fundo 2D antigo, executando a simulação 3D em WebGL offline.
/// É estritamente envolvido em [IgnorePointer] para garantir que toques e gestos
/// não sejam interceptados pela página web, fluindo diretamente para os joysticks
/// e controles virtuais do Flutter.
class World3dView extends StatefulWidget {
  final SimulatorController controller;
  final WebViewController? customWebViewController;
  final bool audioSuspended;

  /// Pausa o loop de renderização Three.js sem desmontar a WebView.
  ///
  /// Usado quando o widget está oculto (ex.: mini-mapa em primeiro plano),
  /// economizando GPU/CPU. O ciclo de vida do app também pausa a renderização
  /// automaticamente via [WidgetsBindingObserver].
  final bool renderingPaused;

  @visibleForTesting
  final bool initialLoadingOverride;

  @visibleForTesting
  final String? initialErrorMessageOverride;

  const World3dView({
    super.key,
    required this.controller,
    this.customWebViewController,
    this.audioSuspended = false,
    this.renderingPaused = false,
    this.initialLoadingOverride = false,
    this.initialErrorMessageOverride,
  });

  @override
  State<World3dView> createState() => _World3dViewState();
}

class _World3dViewState extends State<World3dView> with WidgetsBindingObserver {
  WebViewController? _webViewController;
  Scene3dWebController? _webBridgeController;
  bool _isPageLoaded = false;
  bool _hasLoadError = false;
  String? _loadErrorMessage;
  bool _isSending = false;
  bool _lifecyclePaused = false;
  bool _audioUnlockedOnWeb = false;

  bool get _hasBridge =>
      _webViewController != null || _webBridgeController != null;
  String? _loadedScenarioId;
  String? _lastRaceMapId;
  String? _lastRaceVariantKey;
  int _lastRaceGateIndex = -1;
  String? _lastRaceMode;
  String? _lastRaceStatus;
  int _lastRaceCountdownCeil = -1;
  bool _racePushed = false;
  String? _lastMissionSignature;
  bool _missionPushed = false;
  String? _lastDroneAppearanceKey;
  TimeOfDayPreset? _lastLightingPreset;
  WeatherProfile? _lastWeatherProfile;
  AudioMixerSettings? _lastAudioMixer;
  VisualEffectsSettings? _lastVisualEffects;
  bool? _lastAudioSuspended;
  bool? _lastRenderingPaused;
  int _movingObstaclesTickCounter = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.initialErrorMessageOverride != null) {
      _hasLoadError = true;
      _loadErrorMessage = widget.initialErrorMessageOverride;
    }
    _initWebViewController();
    widget.controller.addListener(_onControllerTick);
  }

  void _resetSyncGuards() {
    _loadedScenarioId = null;
    _lastRaceMapId = null;
    _lastRaceVariantKey = null;
    _lastRaceGateIndex = -1;
    _lastRaceMode = null;
    _lastRaceStatus = null;
    _lastRaceCountdownCeil = -1;
    _racePushed = false;
    _lastMissionSignature = null;
    _missionPushed = false;
    _lastDroneAppearanceKey = null;
    _lastLightingPreset = null;
    _lastWeatherProfile = null;
    _lastAudioMixer = null;
    _lastVisualEffects = null;
    _lastAudioSuspended = null;
    _lastRenderingPaused = null;
    _movingObstaclesTickCounter = 0;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final paused = state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden;
    if (_lifecyclePaused == paused) return;
    _lifecyclePaused = paused;
    _pushRenderingPaused();
  }

  void _initWebViewController() {
    if (widget.customWebViewController != null) {
      _webViewController = widget.customWebViewController;
      _isPageLoaded = !widget.initialLoadingOverride && !_hasLoadError;
      _loadedScenarioId = widget.controller.activeMap.id;
      return;
    }

    if (isScene3dWebSupported) {
      _webBridgeController = Scene3dWebController(
        onReady: () {
          if (!mounted) return;
          setState(() {
            _isPageLoaded = true;
            _hasLoadError = false;
            _loadErrorMessage = null;
          });
          _resetSyncGuards();
          _syncStateTo3d();
        },
        onError: (String message) {
          if (!mounted) return;
          setState(() {
            _isPageLoaded = false;
            _hasLoadError = true;
            _loadErrorMessage = message;
          });
        },
      );
      return;
    }

    // Em ambiente de testes sem plataforma nativa de WebView registrada,
    // não tenta instanciar para evitar asserções do Flutter Test.
    if (WebViewPlatform.instance == null) {
      return;
    }

    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0B1118))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (String url) {
            if (mounted) {
              setState(() {
                _isPageLoaded = true;
                _hasLoadError = false;
                _loadErrorMessage = null;
              });
              _resetSyncGuards();
              _syncStateTo3d();
            }
          },
          onWebResourceError: (WebResourceError error) {
            debugPrint('Erro no World3dView: ${error.description}');
            if (mounted) {
              setState(() {
                _isPageLoaded = false;
                _hasLoadError = true;
                _loadErrorMessage = error.description;
              });
            }
          },
        ),
      )
      ..loadFlutterAsset('assets/scene3d/index.html');

    _webViewController = controller;
  }

  void _reloadWorld3d() {
    setState(() {
      _hasLoadError = false;
      _loadErrorMessage = null;
      _isPageLoaded = false;
    });
    _resetSyncGuards();
    if (_webBridgeController != null) {
      _webBridgeController!.reload();
    } else if (_webViewController != null) {
      _webViewController!
          .loadFlutterAsset('assets/scene3d/index.html')
          .catchError((Object error) {
        debugPrint('Erro ao recarregar World3dView: $error');
        if (mounted) {
          setState(() {
            _hasLoadError = true;
            _loadErrorMessage = error.toString();
          });
        }
      });
    } else if (WebViewPlatform.instance != null) {
      _initWebViewController();
    }
  }

  @override
  void didUpdateWidget(covariant World3dView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerTick);
      widget.controller.addListener(_onControllerTick);
      _resetSyncGuards();
    }
    if (oldWidget.audioSuspended != widget.audioSuspended) {
      _pushAudioSuspended();
    }
    if (oldWidget.renderingPaused != widget.renderingPaused) {
      _pushRenderingPaused();
    }
  }

  void _onControllerTick() {
    _syncStateTo3d();
  }

  void _invokeBridge(String fnName, dynamic arg, {String? errorLabel}) {
    if (_webBridgeController != null) {
      _webBridgeController!.callFunction(fnName, arg);
      return;
    }
    if (_webViewController == null) return;
    final jsArg =
        arg is bool ? '$arg' : "'${arg.toString().replaceAll("'", "\\'")}'";
    _webViewController!
        .runJavaScript('window.$fnName($jsArg);')
        .catchError((Object error) {
      debugPrint('Erro ao enviar ${errorLabel ?? fnName} ao WebView: $error');
    });
  }

  /// Envia o preset de iluminação (day, sunset, night) quando mudar.
  void _pushLightingPreset() {
    if (!_hasBridge) return;
    final preset = widget.controller.timeOfDay;
    if (_lastLightingPreset == preset) return;
    _lastLightingPreset = preset;

    _invokeBridge('setLightingPreset', preset.name, errorLabel: 'iluminação');
  }

  /// Envia clima dinâmico (chuva, neblina, vento) quando o perfil mudar.
  void _pushWeatherState() {
    if (!_hasBridge) return;
    final weather = widget.controller.weatherProfile;
    if (_lastWeatherProfile == weather) return;
    _lastWeatherProfile = weather;

    final payload =
        '{"rainIntensity":${weather.rainIntensity.toStringAsFixed(2)},'
        '"fogDensity":${weather.fogDensity.toStringAsFixed(2)},'
        '"windSpeedMs":${weather.baseWindMs.toStringAsFixed(2)}}';
    _invokeBridge('setWeatherState', payload, errorLabel: 'clima');
  }

  /// Envia o mixer de 3 canais de áudio quando mudar.
  void _pushAudioMixer() {
    if (!_hasBridge) return;
    final mixer = widget.controller.controlSettings.audioMixer;
    if (_lastAudioMixer == mixer) return;
    _lastAudioMixer = mixer;

    final payload = '{"motors":${mixer.motorsVolume.toStringAsFixed(2)},'
        '"effects":${mixer.effectsVolume.toStringAsFixed(2)},'
        '"ambient":${mixer.ambientVolume.toStringAsFixed(2)}}';
    _invokeBridge('setAudioMixer', payload, errorLabel: 'mixer de áudio');
  }

  /// Envia opções de efeitos visuais (rastros e partículas de vento).
  void _pushVisualEffects() {
    if (!_hasBridge) return;
    final fx = widget.controller.controlSettings.visualEffects;
    if (_lastVisualEffects == fx) return;
    _lastVisualEffects = fx;

    final payload = '{"trailsEnabled":${fx.trailsEnabled},'
        '"windParticlesEnabled":${fx.windParticlesEnabled}}';
    _invokeBridge('setVisualEffects', payload, errorLabel: 'efeitos visuais');
  }

  /// Suspende/retoma o AudioContext quando o app vai a segundo plano ou pausa.
  void _pushAudioSuspended() {
    if (!_isPageLoaded || !_hasBridge) return;
    final suspended = widget.audioSuspended || widget.controller.isPaused;
    if (_lastAudioSuspended == suspended) return;
    _lastAudioSuspended = suspended;

    _invokeBridge('setAudioSuspended', suspended, errorLabel: 'áudio');
  }

  /// Suspende/retoma o loop requestAnimationFrame da cena Three.js.
  void _pushRenderingPaused() {
    if (!_isPageLoaded || !_hasBridge) return;
    final paused = widget.renderingPaused || _lifecyclePaused;
    if (_lastRenderingPaused == paused) return;
    _lastRenderingPaused = paused;

    _invokeBridge('setRenderingPaused', paused, errorLabel: 'renderização');
  }

  /// Reconstrói a lista de obstáculos móveis (~20 Hz). Retorna null se não for
  /// hora de atualizar ou se a lista estiver vazia.
  String? _takeMovingObstaclesJson() {
    if (!_hasBridge) return null;
    _movingObstaclesTickCounter++;
    if (_movingObstaclesTickCounter < 3) return null;
    _movingObstaclesTickCounter = 0;

    final snapshot = widget.controller.movingObstaclesSnapshot;
    if (snapshot.isEmpty) return null;
    return jsonEncode(snapshot);
  }

  static String _soundKindToJs(SimSoundKind kind) {
    switch (kind) {
      case SimSoundKind.gate:
        return 'gate';
      case SimSoundKind.trick:
        return 'trick';
      case SimSoundKind.warning:
        return 'warning';
      case SimSoundKind.crash:
        return 'crash';
      case SimSoundKind.finish:
        return 'finish';
      case SimSoundKind.escArm:
        return 'escArm';
      case SimSoundKind.lowBattery:
        return 'lowBattery';
      case SimSoundKind.countdownTick:
        return 'countdownTick';
      case SimSoundKind.countdownGo:
        return 'countdownGo';
      case SimSoundKind.gateClean:
        return 'gateClean';
      case SimSoundKind.gateGraze:
        return 'gateGraze';
      case SimSoundKind.waterSplash:
        return 'waterSplash';
    }
  }

  /// Drena os eventos sonoros pendentes em um único lote JSON (ou null).
  String? _takeSoundEventsJson() {
    if (!_hasBridge) return null;
    final events = widget.controller.feedback.drainPendingSounds();
    if (events.isEmpty) return null;
    final list = events
        .map((ev) => {
              'kind': _soundKindToJs(ev.kind),
              'value': double.parse(ev.value.toStringAsFixed(2)),
            })
        .toList();
    return jsonEncode(list);
  }

  /// Envia a aparência completa da garagem (chassi, cores, peças e adesivos).
  void _pushDroneAppearance() {
    if (!_hasBridge) return;
    final tuning = widget.controller.droneTuning;
    final model = widget.controller.selectedDroneModel;
    final frameType = model.frameType.name;
    final decal = WorkshopPartsCatalog.decalById(tuning.decalId) ??
        WorkshopPartsCatalog.defaultDecals.first;
    final motor = WorkshopPartsCatalog.motorById(tuning.motorPartId) ??
        WorkshopPartsCatalog.defaultMotors.first;
    final propeller =
        WorkshopPartsCatalog.propellerById(tuning.propellerPartId) ??
            WorkshopPartsCatalog.defaultPropellers.first;
    final camera = WorkshopPartsCatalog.cameraById(tuning.cameraPartId) ??
        WorkshopPartsCatalog.defaultCameras.first;
    final batteryPart =
        WorkshopPartsCatalog.batteryById(tuning.batteryPartId) ??
            WorkshopPartsCatalog.defaultBatteries.first;
    final gpsPart = WorkshopPartsCatalog.gpsModuleById(tuning.gpsPartId) ??
        WorkshopPartsCatalog.defaultGpsModules.first;

    final appearanceKey = [
      tuning.ledColorHex,
      tuning.armColorHex,
      tuning.cameraFovDeg.toStringAsFixed(2),
      frameType,
      tuning.decalId,
      decal.pattern.name,
      tuning.decalAccentHex,
      tuning.motorPartId,
      tuning.motorColorHex,
      motor.bellScale,
      tuning.propellerPartId,
      tuning.propellerColorHex,
      propeller.bladeCount,
      propeller.ducted,
      tuning.cameraPartId,
      camera.lensType.name,
      tuning.batteryPartId,
      batteryPart.visualStyle,
      batteryPart.defaultColorHex,
      batteryPart.packScale,
      tuning.gpsPartId,
      gpsPart.visualStyle,
      gpsPart.defaultColorHex,
      gpsPart.antennaScale,
    ].join('|');
    if (_lastDroneAppearanceKey == appearanceKey) return;
    _lastDroneAppearanceKey = appearanceKey;

    final payload = jsonEncode({
      'ledColor': tuning.ledColorHex,
      'armColor': tuning.armColorHex,
      'baseFov': tuning.cameraFovDeg,
      'frameType': frameType,
      'decalId': tuning.decalId,
      'decalPattern': decal.pattern.name,
      'decalAccentHex': tuning.decalAccentHex,
      'motorPartId': tuning.motorPartId,
      'motorColorHex': tuning.motorColorHex,
      'bellScale': motor.bellScale,
      'propellerPartId': tuning.propellerPartId,
      'propellerColorHex': tuning.propellerColorHex,
      'bladeCount': propeller.bladeCount,
      'ducted': propeller.ducted,
      'cameraPartId': tuning.cameraPartId,
      'cameraLensType': camera.lensType.name,
      'batteryPartId': tuning.batteryPartId,
      'batteryVisualStyle': batteryPart.visualStyle,
      'batteryColorHex': batteryPart.defaultColorHex,
      'batteryPackScale': batteryPart.packScale,
      'gpsPartId': tuning.gpsPartId,
      'gpsVisualStyle': gpsPart.visualStyle,
      'gpsColorHex': gpsPart.defaultColorHex,
      'gpsAntennaScale': gpsPart.antennaScale,
    });
    _invokeBridge(
      'setDroneAppearance',
      payload,
      errorLabel: 'aparência do drone',
    );
  }

  /// Monta o JSON do circuito quando o estado mudou (ou null se nada mudou).
  String? _takeRaceStateJson() {
    if (!_hasBridge) return null;
    final controller = widget.controller;
    final course = controller.raceCourse;
    final manager = controller.raceManager;
    final modeName = controller.simulatorMode.name;

    if (!controller.isRaceMode || course == null) {
      if (_racePushed) {
        _racePushed = false;
        _lastRaceMapId = null;
        _lastRaceVariantKey = null;
        _lastRaceGateIndex = -1;
        _lastRaceMode = null;
        _lastRaceStatus = null;
        _lastRaceCountdownCeil = -1;
        return '{"mode":"freeFlight"}';
      }
      return null;
    }

    final index = controller.raceGateIndex;
    final variantKey = course.variantKey;
    final raceStatusStr = manager?.status == RaceStatus.countdown
        ? 'countdown'
        : (manager?.status.name ?? 'racing');
    final countdownRem = manager?.countdownRemaining ?? 0.0;
    final countdownCeil = countdownRem > 0.0 ? countdownRem.ceil() : 0;

    if (_racePushed &&
        _lastRaceMapId == course.mapId &&
        _lastRaceVariantKey == variantKey &&
        _lastRaceGateIndex == index &&
        _lastRaceMode == modeName &&
        _lastRaceStatus == raceStatusStr &&
        _lastRaceCountdownCeil == countdownCeil) {
      return null;
    }

    _racePushed = true;
    _lastRaceMapId = course.mapId;
    _lastRaceVariantKey = variantKey;
    _lastRaceGateIndex = index;
    _lastRaceMode = modeName;
    _lastRaceStatus = raceStatusStr;
    _lastRaceCountdownCeil = countdownCeil;

    final courseJson = course.toJsonString();
    return '${courseJson.substring(0, courseJson.length - 1)},'
        '"mode":"$modeName","activeIndex":$index,'
        '"status":"$raceStatusStr",'
        '"countdownRemaining":${countdownRem.toStringAsFixed(2)}}';
  }

  /// Monta o JSON da missão ativa quando o estado mudou (ou null).
  String? _takeMissionStateJson() {
    if (!_hasBridge) return null;
    final controller = widget.controller;
    final mission = controller.activeMission;
    final manager = controller.missionManager;

    if (!controller.isMissionMode || mission == null || manager == null) {
      if (_missionPushed) {
        _missionPushed = false;
        _lastMissionSignature = null;
        return '{"active":false}';
      }
      return null;
    }

    final activeIndex = manager.currentCheckpointIndex;
    final activeCheckpoint = manager.activeCheckpoint;
    final cargoLabel = mission.cargoLabel;
    final signature = '${mission.id}|$activeIndex|${mission.kind.name}|'
        '${manager.isCarryingCargo}|$cargoLabel|${manager.isRecording}|'
        '${manager.isSubjectFramed}|'
        '${manager.filmingProgress.toStringAsFixed(3)}|'
        '${activeCheckpoint?.effectiveAction.name ?? ''}|'
        '${activeCheckpoint?.subjectX}|${activeCheckpoint?.subjectY}|'
        '${activeCheckpoint?.subjectZ}';
    if (_missionPushed && _lastMissionSignature == signature) {
      return null;
    }

    _missionPushed = true;
    _lastMissionSignature = signature;
    final missionJson = mission.toJsonString(
      activeIndex: activeIndex,
      active: true,
    );
    final subjectX = activeCheckpoint?.subjectX;
    final subjectY = activeCheckpoint?.subjectY;
    final subjectZ = activeCheckpoint?.subjectZ;
    return '${missionJson.substring(0, missionJson.length - 1)},'
        '"kind":"${mission.kind.name}",'
        '"isCarryingCargo":${manager.isCarryingCargo},'
        '"cargoLabel":${jsonEncode(cargoLabel)},'
        '"isRecording":${manager.isRecording},'
        '"isSubjectFramed":${manager.isSubjectFramed},'
        '"filmingProgress":${manager.filmingProgress.toStringAsFixed(3)},'
        '"activeAction":"${activeCheckpoint?.effectiveAction.name ?? ''}",'
        '"subjectX":${subjectX?.toStringAsFixed(2) ?? 'null'},'
        '"subjectY":${subjectY?.toStringAsFixed(2) ?? 'null'},'
        '"subjectZ":${subjectZ?.toStringAsFixed(2) ?? 'null'}}';
  }

  /// Envia o cenário (tema do terreno + planta de obstáculos + zonas de água)
  /// sempre que o mapa ativo muda, mantendo 3D e colisão perfeitamente alinhados.
  void _pushObstacleLayout() {
    if (!_hasBridge) return;
    final map = widget.controller.activeMap;
    if (_loadedScenarioId == map.id) return;
    _loadedScenarioId = map.id;

    final json = WorldGenerator.obstaclesJson(map);
    _invokeBridge('loadMapScenario', json, errorLabel: 'obstáculos');

    final waterJson = jsonEncode(
      widget.controller.waterZones.map((z) => z.toJson()).toList(),
    );
    _invokeBridge('setWaterZones', waterJson, errorLabel: 'zonas de água');
  }

  String _buildStatePayload() {
    final s = widget.controller;
    final cameraModeStr = switch (s.cameraMode) {
      CameraViewMode.thirdPerson => 'thirdPerson',
      CameraViewMode.orbit => 'orbit',
      CameraViewMode.fpv => 'fpv',
    };
    final isFlying = s.status == SimulatorStatus.flying ||
        s.status == SimulatorStatus.takingOff ||
        s.status == SimulatorStatus.rth ||
        s.status == SimulatorStatus.hovering ||
        (s.isReplaying && !s.isReplayPaused);

    final motors = s.motorNormalizedRpm
        .map((m) => m.clamp(0.0, 1.0).toStringAsFixed(3))
        .join(',');

    final q = s.orientationQuat;
    final ghost = s.currentGhostFrame;
    final ghostJson = ghost == null
        ? '{"active":false}'
        : '{"active":true,"x":${ghost.x.toStringAsFixed(2)},'
            '"y":${ghost.y.toStringAsFixed(2)},'
            '"z":${ghost.z.toStringAsFixed(2)},'
            '"pitchRad":${ghost.pitchRad.toStringAsFixed(4)},'
            '"rollRad":${ghost.rollRad.toStringAsFixed(4)},'
            '"yawRad":${ghost.yawRad.toStringAsFixed(4)}}';

    final audioOn = s.audioEnabled &&
        !widget.audioSuspended &&
        !s.isPaused &&
        (!s.isReplaying || !s.isReplayPaused);
    final armedForRender = s.isArmed || s.isReplaying;

    return '{"x":${s.visualX.toStringAsFixed(2)},"y":${s.visualY.toStringAsFixed(2)},"z":${s.visualZ.toStringAsFixed(2)},'
        '"groundHeightM":${s.currentGroundHeightM.toStringAsFixed(2)},'
        '"yaw":${s.yaw.toStringAsFixed(2)},"pitch":${s.visualPitch.toStringAsFixed(2)},"roll":${s.visualRoll.toStringAsFixed(2)},'
        '"visualPitch":${s.visualPitch.toStringAsFixed(2)},"visualRoll":${s.visualRoll.toStringAsFixed(2)},'
        '"pitchRad":${s.pitchRad.toStringAsFixed(4)},"rollRad":${s.rollRad.toStringAsFixed(4)},'
        '"yawRad":${s.yawRad.toStringAsFixed(4)},'
        '"qx":${q.x.toStringAsFixed(5)},"qy":${q.y.toStringAsFixed(5)},'
        '"qz":${q.z.toStringAsFixed(5)},"qw":${q.w.toStringAsFixed(5)},'
        '"motors":[$motors],'
        '"gimbalPitch":${s.gimbalPitch.toStringAsFixed(2)},"cameraMode":"$cameraModeStr",'
        '"flightMode":"${s.flightMode.name}",'
        '"fpvUptiltDeg":${s.fpvUptiltDeg.toStringAsFixed(1)},'
        '"baseFovDeg":${s.effectiveCameraFovDeg.toStringAsFixed(1)},'
        '"orbitAngleDeg":${s.orbitAngleDeg.toStringAsFixed(1)},'
        '"orbitDistanceM":${s.orbitDistanceM.toStringAsFixed(1)},'
        '"audioEnabled":$audioOn,'
        '"speedKmh":${s.speedKmh.toStringAsFixed(1)},'
        '"ghost":$ghostJson,'
        '"flying":$isFlying,"battery":${s.battery.toStringAsFixed(1)},"isArmed":$armedForRender,'
        '"impactShake":${s.impactShake.toStringAsFixed(3)},'
        '"isCrashed":${s.isCrashed},'
        '"inWater":${s.isInWater},'
        '"trailActive":${s.isTrailActive},'
        '"crashImpactSpeedKmh":${s.crashImpactSpeedKmh.toStringAsFixed(1)},'
        '"status":"${s.status.name}"}';
  }

  void _syncStateTo3d() {
    if (!_isPageLoaded || !_hasBridge) return;

    _pushObstacleLayout();
    _pushLightingPreset();
    _pushWeatherState();
    _pushAudioMixer();
    _pushVisualEffects();
    _pushAudioSuspended();
    _pushRenderingPaused();
    _pushDroneAppearance();

    if (_webBridgeController != null &&
        !_audioUnlockedOnWeb &&
        (widget.controller.isArmed || widget.controller.isReplaying)) {
      _audioUnlockedOnWeb = true;
      _webBridgeController!.unlockAudio();
    }

    if (_isSending) return;
    _isSending = true;

    final raceJson = _takeRaceStateJson();
    final missionJson = _takeMissionStateJson();
    final obstaclesJson = _takeMovingObstaclesJson();
    final soundsJson = _takeSoundEventsJson();

    final frame = StringBuffer('{"drone":');
    frame.write(_buildStatePayload());
    if (raceJson != null) frame.write(',"raceState":$raceJson');
    if (missionJson != null) frame.write(',"missionState":$missionJson');
    if (obstaclesJson != null) {
      frame.write(',"movingObstacles":$obstaclesJson');
    }
    if (soundsJson != null) frame.write(',"soundEvents":$soundsJson');
    frame.write('}');

    final rawFrame = frame.toString();
    if (_webBridgeController != null) {
      _webBridgeController!.callFunction('applyFrameState', rawFrame);
      _isSending = false;
      return;
    }

    final payload = rawFrame.replaceAll("'", "\\'");
    _webViewController!
        .runJavaScript("window.applyFrameState('$payload');")
        .catchError((Object error) {
      debugPrint('Erro ao enviar frame ao WebView: $error');
    }).whenComplete(() {
      _isSending = false;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_onControllerTick);
    _webBridgeController?.dispose();
    _webBridgeController = null;
    _webViewController = null;
    _isPageLoaded = false;
    _isSending = false;
    _lastRenderingPaused = null;
    _lastAudioSuspended = null;
    super.dispose();
  }

  Widget _buildLoadingOverlay() {
    return Container(
      key: const Key('world3d_loading_overlay'),
      color: const Color(0xCC0B1118),
      alignment: Alignment.center,
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 30,
            height: 30,
            child: CircularProgressIndicator(
              strokeWidth: 2.6,
              color: Colors.cyanAccent,
            ),
          ),
          SizedBox(height: 10),
          Text(
            'CARREGANDO CENÁRIO 3D...',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorFallback() {
    return Container(
      key: const Key('world3d_error_fallback'),
      color: const Color(0xFF0B1118),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              color: Colors.orangeAccent,
              size: 36,
            ),
            const SizedBox(height: 8),
            const Text(
              'FALHA AO CARREGAR CENÁRIO 3D',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.9,
              ),
            ),
            if (_loadErrorMessage != null && _loadErrorMessage!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                _loadErrorMessage!,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white60, fontSize: 11),
              ),
            ],
            const SizedBox(height: 12),
            ElevatedButton.icon(
              key: const Key('btn_reload_world3d'),
              onPressed: _reloadWorld3d,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text(
                'RECARREGAR 3D',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.cyanAccent,
                foregroundColor: Colors.black,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_hasLoadError) {
      return _buildErrorFallback();
    }

    if (!_hasBridge) {
      if (widget.initialLoadingOverride) {
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(
              key: const Key('world_3d_placeholder'),
              color: const Color(0xFF0B1118),
            ),
            IgnorePointer(
              ignoring: true,
              child: _buildLoadingOverlay(),
            ),
          ],
        );
      }
      return Container(
        key: const Key('world_3d_placeholder'),
        color: const Color(0xFF0B1118),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          ignoring: true,
          child: _webBridgeController != null
              ? Scene3dWebView(
                  key: const Key('world_3d_webview'),
                  controller: _webBridgeController!,
                )
              : WebViewWidget(
                  key: const Key('world_3d_webview'),
                  controller: _webViewController!,
                ),
        ),
        if (!_isPageLoaded)
          IgnorePointer(
            ignoring: true,
            child: _buildLoadingOverlay(),
          ),
      ],
    );
  }
}

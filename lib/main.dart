import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:drone_simulator/models/control_settings.dart';
import 'package:drone_simulator/models/drone_profile.dart';
import 'package:drone_simulator/models/flight_map.dart';
import 'package:drone_simulator/models/workshop.dart';
import 'package:drone_simulator/services/gamepad_service.dart';
import 'package:drone_simulator/services/records_repository.dart';
import 'package:drone_simulator/simulation/simulator_controller.dart';
import 'package:drone_simulator/ui/screens/home_menu_screen.dart';
import 'package:drone_simulator/ui/theme/app_theme.dart';
import 'package:drone_simulator/widgets/fpv_lens_overlay.dart';
import 'package:drone_simulator/widgets/fpv_osd_overlay.dart';
import 'package:drone_simulator/widgets/game_hud_overlay.dart';
import 'package:drone_simulator/widgets/gimbal_slider.dart';
import 'package:drone_simulator/widgets/map_settings_modal.dart';
import 'package:drone_simulator/widgets/mini_map_widget.dart';
import 'package:drone_simulator/widgets/minimap_pip.dart';
import 'package:drone_simulator/widgets/pause_menu_overlay.dart';
import 'package:drone_simulator/widgets/telemetry_hud.dart';
import 'package:drone_simulator/widgets/training_overlay.dart';
import 'package:drone_simulator/widgets/unified_settings_sheet.dart';
import 'package:drone_simulator/widgets/virtual_joystick.dart';
import 'package:drone_simulator/widgets/world_3d_view.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb) {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }
  runApp(const DroneSimulatorApp(showHomeOnStart: true));
}

class DroneSimulatorApp extends StatelessWidget {
  final bool showHomeOnStart;
  final RecordsRepository? recordsRepository;

  const DroneSimulatorApp({
    super.key,
    this.showHomeOnStart = false,
    this.recordsRepository,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Drone Simulator',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: showHomeOnStart
          ? HomeMenuScreen(recordsRepository: recordsRepository)
          : const FlightSimulatorScreen(),
    );
  }
}

class FlightSimulatorScreen extends StatefulWidget {
  final SimulatorMode initialMode;
  final FlightMap? initialMap;
  final DroneProfile? initialProfile;
  final DroneModel? initialDroneModel;
  final FlightControlMode initialFlightMode;
  final TimeOfDayPreset initialTimeOfDay;
  final AcroSettings? initialAcroSettings;
  final CourseDifficulty initialCourseDifficulty;
  final CourseDirection initialCourseDirection;
  final String? initialMissionId;
  final bool initialMissionAutopilot;
  final DroneTuning? initialDroneTuning;
  final WeatherProfile? initialWeatherProfile;
  final bool initialAudioEnabled;
  final bool initialHapticsEnabled;
  final bool initialGhostEnabled;
  final RecordsRepository? recordsRepository;

  const FlightSimulatorScreen({
    super.key,
    this.initialMode = SimulatorMode.freeFlight,
    this.initialMap,
    this.initialProfile,
    this.initialDroneModel,
    this.initialFlightMode = FlightControlMode.stabilized,
    this.initialTimeOfDay = TimeOfDayPreset.day,
    this.initialAcroSettings,
    this.initialCourseDifficulty = CourseDifficulty.medium,
    this.initialCourseDirection = CourseDirection.standard,
    this.initialMissionId,
    this.initialMissionAutopilot = false,
    this.initialDroneTuning,
    this.initialWeatherProfile,
    this.initialAudioEnabled = true,
    this.initialHapticsEnabled = true,
    this.initialGhostEnabled = true,
    this.recordsRepository,
  });

  @override
  State<FlightSimulatorScreen> createState() => _FlightSimulatorScreenState();
}

class _FlightSimulatorScreenState extends State<FlightSimulatorScreen>
    with WidgetsBindingObserver {
  late final SimulatorController _controller;
  late final GamepadInputBridge _gamepad;
  final GlobalKey _world3dKey = GlobalKey();
  bool _lastIsMapPrimaryView = false;
  bool _lastFloatingJoysticks = false;
  bool _lastFreeThrottleActive = false;
  bool _lastIsPaused = false;
  bool _lastIsTrainingMode = false;
  ControlSettings _lastControlSettings = const ControlSettings();
  bool _isAppBackgrounded = false;
  bool _showWebShortcutsHint = kIsWeb;
  Offset _leftStickOffset = Offset.zero;
  Offset _rightStickOffset = Offset.zero;

  bool get _isFpvMain => !_controller.isMapPrimaryView;

  bool get _computeFreeThrottleActive =>
      _controller.flightMode == FlightControlMode.acro &&
      _controller.acroSettings.manualAcroThrottle;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = SimulatorController(records: widget.recordsRepository);
    _gamepad = GamepadInputBridge(
      controller: _controller,
      controlSettings: _controller.controlSettings,
    )..attach();
    if (widget.initialAcroSettings != null) {
      _controller.setAcroSettings(widget.initialAcroSettings!, persist: false);
    }
    if (widget.initialDroneTuning != null) {
      _controller.setDroneTuning(widget.initialDroneTuning!, persist: false);
    }
    if (widget.initialWeatherProfile != null) {
      _controller.setWeatherProfile(widget.initialWeatherProfile!);
    }
    _controller.setAudioEnabled(widget.initialAudioEnabled);
    _controller.setHapticsEnabled(widget.initialHapticsEnabled);
    _controller.setGhostEnabled(widget.initialGhostEnabled);

    if (widget.initialMap != null ||
        widget.initialProfile != null ||
        widget.initialDroneModel != null ||
        widget.initialMode != SimulatorMode.freeFlight ||
        widget.initialFlightMode != FlightControlMode.stabilized ||
        widget.initialTimeOfDay != TimeOfDayPreset.day ||
        widget.initialCourseDifficulty != CourseDifficulty.medium ||
        widget.initialCourseDirection != CourseDirection.standard ||
        widget.initialMissionId != null) {
      _controller.configureSession(
        mode: widget.initialMode,
        map: widget.initialMap ?? FlightMap.dronePark,
        profile: widget.initialDroneModel?.profile ??
            widget.initialProfile ??
            DroneProfile.mini249g,
        flightMode: widget.initialFlightMode,
        timeOfDay: widget.initialTimeOfDay,
        courseDifficulty: widget.initialCourseDifficulty,
        courseDirection: widget.initialCourseDirection,
        missionId: widget.initialMissionId,
        startMissionAutopilot: widget.initialMissionAutopilot,
        droneTuning: widget.initialDroneTuning,
        droneModel: widget.initialDroneModel,
      );
    }
    if (widget.initialDroneTuning == null &&
        (widget.recordsRepository?.isLoaded ?? false)) {
      _controller.setDroneTuning(
        widget.recordsRepository!.tuningForModel(
          _controller.selectedDroneModel.id,
        ),
        persist: false,
      );
    }
    _lastIsMapPrimaryView = _controller.isMapPrimaryView;
    _lastFloatingJoysticks = _controller.acroSettings.floatingJoysticks;
    _lastFreeThrottleActive = _computeFreeThrottleActive;
    _lastIsPaused = _controller.isPaused;
    _lastIsTrainingMode = _controller.isTrainingMode;
    _lastControlSettings = _controller.controlSettings;
    _controller.start();
    _controller.addListener(_onControllerTick);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      if (!_isAppBackgrounded) {
        setState(() {
          _isAppBackgrounded = true;
        });
      }
      if (_controller.isArmed && !_controller.isPaused) {
        _controller.pause();
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_isAppBackgrounded) {
        setState(() {
          _isAppBackgrounded = false;
        });
      }
    }
  }

  void _openHomeMenu() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) =>
              HomeMenuScreen(recordsRepository: _controller.records),
        ),
      );
    }
  }

  /// Abre o painel unificado de ajustes durante o voo.
  void _openUnifiedSettingsSheet() {
    UnifiedSettingsSheet.show(
      context,
      keyPrefix: 'pause',
      title: 'Ajustes Unificados',
      controlSettings: _controller.controlSettings,
      onControlSettingsChanged: _controller.updateControlSettings,
      weatherProfile: _controller.weatherProfile,
      onWeatherProfileChanged: _controller.setWeatherProfile,
      timeOfDay: _controller.timeOfDay,
      onTimeOfDayChanged: _controller.setTimeOfDay,
      acroSettings: _controller.acroSettings,
      onAcroSettingsChanged: _controller.setAcroSettings,
      records: _controller.records,
    );
  }

  /// Confirma a saída do voo ao pressionar Voltar no Android.
  Future<void> _handleBackNavigation(bool didPop, Object? result) async {
    if (didPop) return;
    final wasPaused = _controller.isPaused;
    if (!wasPaused) {
      _controller.pause();
    }
    final shouldExit = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        key: const Key('popscope_exit_dialog'),
        backgroundColor: const Color(0xFF141B24),
        title: const Text(
          'Sair do voo?',
          style: TextStyle(color: Colors.cyanAccent, fontSize: 16),
        ),
        content: const Text(
          'Deseja encerrar a sessão atual e voltar ao menu inicial?',
          style: TextStyle(color: Colors.white70, fontSize: 12),
        ),
        actions: [
          TextButton(
            key: const Key('btn_popscope_cancel_exit'),
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Continuar voando'),
          ),
          ElevatedButton(
            key: const Key('btn_popscope_confirm_exit'),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Sair'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (shouldExit == true) {
      _controller.resume();
      _openHomeMenu();
    } else if (!wasPaused) {
      _controller.resume();
    }
  }

  void _applyVirtualStickInputs() {
    final cs = _controller.controlSettings;
    final mapped = mapStickAxes(
      mode: cs.stickMode,
      leftX: _leftStickOffset.dx,
      leftY: -_leftStickOffset.dy,
      rightX: _rightStickOffset.dx,
      rightY: -_rightStickOffset.dy,
      invertThrottle: cs.invertThrottle,
      invertYaw: cs.invertYaw,
      invertPitch: cs.invertPitch,
      invertRoll: cs.invertRoll,
    );
    _controller.setManualInput(
      throttle: mapped.throttle,
      yaw: mapped.yaw,
      pitch: mapped.pitch,
      roll: mapped.roll,
    );
  }

  KeyEventResult _handleKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent &&
        (event.logicalKey == LogicalKeyboardKey.escape ||
            event.logicalKey == LogicalKeyboardKey.keyP)) {
      _controller.togglePause();
      return KeyEventResult.handled;
    }
    return _gamepad.handleKeyEvent(event);
  }

  void _onControllerTick() {
    if (!mounted) return;
    final currentMapPrimary = _controller.isMapPrimaryView;
    final currentFloating = _controller.acroSettings.floatingJoysticks;
    final currentFreeThrottle = _computeFreeThrottleActive;
    final currentPaused = _controller.isPaused;
    final currentTraining = _controller.isTrainingMode;
    final currentControlSettings = _controller.controlSettings;

    if (currentControlSettings != _lastControlSettings) {
      _gamepad.updateControlSettings(currentControlSettings);
    }

    if (currentMapPrimary != _lastIsMapPrimaryView ||
        currentFloating != _lastFloatingJoysticks ||
        currentFreeThrottle != _lastFreeThrottleActive ||
        currentPaused != _lastIsPaused ||
        currentTraining != _lastIsTrainingMode ||
        currentControlSettings != _lastControlSettings) {
      _lastIsMapPrimaryView = currentMapPrimary;
      _lastFloatingJoysticks = currentFloating;
      _lastFreeThrottleActive = currentFreeThrottle;
      _lastIsPaused = currentPaused;
      _lastIsTrainingMode = currentTraining;
      _lastControlSettings = currentControlSettings;
      setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _gamepad.detach();
    _controller.removeListener(_onControllerTick);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = _lastControlSettings;
    final (leftLabel, rightLabel, throttleOnLeft) = switch (cs.stickMode) {
      StickMode.mode2 => ('ACELERADOR / GUINADA', 'ARFAGEM / ROLAGEM', true),
      StickMode.mode1 => ('ARFAGEM / GUINADA', 'ACELERADOR / ROLAGEM', false),
      StickMode.mode3 => ('ARFAGEM / ROLAGEM', 'ACELERADOR / GUINADA', false),
    };

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _handleBackNavigation,
      child: Scaffold(
      backgroundColor: const Color(0xFF101418),
      body: Focus(
        autofocus: true,
        onKeyEvent: (_, event) => _handleKeyEvent(event),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // ── Camada 1: Visão Principal (World3dView mantido montado para preservar Web Audio) ──
            Positioned.fill(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Offstage(
                    offstage: !_isFpvMain,
                    child: World3dView(
                      key: _world3dKey,
                      controller: _controller,
                      audioSuspended: _isAppBackgrounded || _lastIsPaused,
                      renderingPaused: _controller.isMapPrimaryView,
                    ),
                  ),
                  if (_isFpvMain && cs.visualEffects.fpvLensEffect)
                    AnimatedBuilder(
                      animation: _controller,
                      builder: (_, __) => FpvLensOverlay(
                        enabled: true,
                        interference: _controller.fpvInterference,
                        phase: _controller.simulationTimeSec,
                      ),
                    ),
                  if (_isFpvMain)
                    FpvOsdOverlay(
                      controller: _controller,
                    ),
                  if (!_isFpvMain)
                    MiniMapWidget(
                      controller: _controller,
                      followDrone: true,
                    ),
                ],
              ),
            ),

            // ── Camada 2: Card PiP Arredondado no Canto Inferior Esquerdo (Alternável entre Mini-Mapa e FPV) ──
            Positioned(
              left: 20,
              bottom:
                  155, // Posicionada de forma limpa acima do joystick esquerdo
              child: MiniMapPip(
                controller: _controller,
                onToggle: () => _controller.togglePrimaryView(),
              ),
            ),

            // ── Camada 3: Slider Vertical de Inclinação do Gimbal da Câmera (0° a -90°) ──
            Positioned(
              right: 20,
              bottom: 155, // Posicionado acima do joystick direito
              child: GimbalSlider(
                controller: _controller,
              ),
            ),

            // ── Camada 4: Barra Superior de Telemetria e Alertas (Topo) ──
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: ValueListenableBuilder<bool>(
                valueListenable: _gamepad.connectedListenable,
                builder: (_, connected, __) => TelemetryHud(
                  controller: _controller,
                  actionsPlacement: HudActionsPlacement.top,
                  onOpenHomeMenu: _openHomeMenu,
                  isGamepadConnected: connected,
                ),
              ),
            ),

            // ── Camada 4.5: HUD do Modo Jogo + Cards de Queda/Vitória ──
            Positioned.fill(
              child: GameHudOverlay(
                controller: _controller,
                onOpenHomeMenu: _openHomeMenu,
              ),
            ),

            // ── Camada 4.7: Overlay da Escola de Voo (Modo Treino) ──
            if (_lastIsTrainingMode)
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (_, __) => TrainingOverlay(
                    manager: _controller.trainingManager,
                    onPrevious: () {
                      final total =
                          _controller.trainingManager.exercises.length;
                      final prev = (_controller.trainingManager.currentIndex -
                              1 +
                              total) %
                          total;
                      _controller.selectTrainingExercise(prev);
                    },
                    onNext: _controller.nextTrainingExercise,
                    onReset: _controller.resetTraining,
                  ),
                ),
              ),

            // ── Camada 5: Joystick Esquerdo (dinâmico por StickMode + ControlSettings) ──
            Positioned(
              left: _lastFloatingJoysticks ? 12 : 28,
              bottom: _lastFloatingJoysticks ? 8 : 24,
              child: SafeArea(
                top: false,
                right: false,
                child: VirtualJoystick(
                  label: leftLabel,
                  radius: 56,
                  stickRadius: 20,
                  sizeScale: cs.joystickSizeScale,
                  opacity: cs.joystickOpacity,
                  deadzone: cs.deadzone,
                  floating: _lastFloatingJoysticks,
                  autoCenterY: !(throttleOnLeft && _lastFreeThrottleActive),
                  onPositionChanged: (offset) {
                    _leftStickOffset = offset;
                    _applyVirtualStickInputs();
                  },
                ),
              ),
            ),

            // ── Camada 6: Joystick Direito (dinâmico por StickMode + ControlSettings) ──
            Positioned(
              right: _lastFloatingJoysticks ? 12 : 28,
              bottom: _lastFloatingJoysticks ? 8 : 24,
              child: SafeArea(
                top: false,
                left: false,
                child: VirtualJoystick(
                  label: rightLabel,
                  radius: 56,
                  stickRadius: 20,
                  sizeScale: cs.joystickSizeScale,
                  opacity: cs.joystickOpacity,
                  deadzone: cs.deadzone,
                  floating: _lastFloatingJoysticks,
                  autoCenterY: !(!throttleOnLeft && _lastFreeThrottleActive),
                  onPositionChanged: (offset) {
                    _rightStickOffset = offset;
                    _applyVirtualStickInputs();
                  },
                ),
              ),
            ),

            // ── Camada 6.5: Dica discreta de atalhos de teclado no Web Desktop ──
            if (_showWebShortcutsHint &&
                !_lastIsPaused &&
                MediaQuery.sizeOf(context).width >= 820)
              Positioned(
                bottom: 14,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    key: const Key('web_shortcuts_hint_pill'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xCC0D1622),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Colors.cyanAccent.withOpacity(0.35),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.keyboard_alt_outlined,
                          size: 14,
                          color: Colors.cyanAccent,
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'WASD + Setas: Voar · Espaço: Decolar · L: Pousar · C: Câmera · M: Modo · H: RTH · P: Pausa',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          key: const Key('btn_dismiss_web_shortcuts_hint'),
                          onTap: () => setState(() {
                            _showWebShortcutsHint = false;
                          }),
                          child: const Padding(
                            padding: EdgeInsets.all(2),
                            child: Icon(
                              Icons.close,
                              size: 14,
                              color: Colors.white54,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // ── Camada 7: Menu de Pausa Modal ──
            if (_lastIsPaused)
              PauseMenuOverlay(
                onResume: _controller.resume,
                onOpenSettings: () =>
                    MapSettingsModal.show(context, _controller),
                onOpenUnifiedSettings: _openUnifiedSettingsSheet,
                onRestart: () {
                  _controller.resume();
                  if (_controller.isRaceMode ||
                      _controller.isFreestyle ||
                      _controller.isMissionMode) {
                    _controller.restartRace();
                  } else {
                    _controller.reset(preserveFlightMode: true);
                  }
                },
                onExitToHome: () {
                  _controller.resume();
                  _openHomeMenu();
                },
                audioMixer: cs.audioMixer,
                onAudioMixerChanged: (mixer) {
                  _controller.updateControlSettings(
                    _controller.controlSettings.copyWith(audioMixer: mixer),
                  );
                },
                fpvLensEffect: cs.visualEffects.fpvLensEffect,
                onFpvLensChanged: (enabled) {
                  _controller.updateControlSettings(
                    _controller.controlSettings.copyWith(
                      visualEffects: _controller.controlSettings.visualEffects
                          .copyWith(fpvLensEffect: enabled),
                    ),
                  );
                },
                weatherPreset: _controller.weatherProfile.preset,
                onWeatherPresetChanged: _controller.setWeatherPreset,
              ),
          ],
        ),
      ),
      ),
    );
  }
}

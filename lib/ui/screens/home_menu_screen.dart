import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:drone_simulator/main.dart';
import 'package:drone_simulator/models/drone_profile.dart';
import 'package:drone_simulator/models/flight_map.dart';
import 'package:drone_simulator/models/mission_objective.dart';
import 'package:drone_simulator/models/radio.dart';
import 'package:drone_simulator/models/workshop.dart';
import 'package:drone_simulator/services/mission_catalog_service.dart';
import 'package:drone_simulator/services/records_repository.dart';
import 'package:drone_simulator/services/remote_catalog_service.dart';
import 'package:drone_simulator/simulation/simulator_controller.dart';
import 'package:drone_simulator/simulation/world_generator.dart';
import 'package:drone_simulator/ui/screens/workshop_screen.dart';
import 'package:drone_simulator/ui/widgets/campaign_missions_tab.dart';
import 'package:drone_simulator/widgets/game_hud_overlay.dart';
import 'package:drone_simulator/widgets/unified_settings_sheet.dart';

typedef _ModeOption = ({
  SimulatorMode mode,
  String title,
  String subtitle,
  IconData icon,
  Color color,
});

/// Página inicial em paisagem para selecionar Modo de Jogo, Mapa, Drone e Iluminação.
class HomeMenuScreen extends StatefulWidget {
  final RecordsRepository? recordsRepository;

  const HomeMenuScreen({super.key, this.recordsRepository});

  @override
  State<HomeMenuScreen> createState() => _HomeMenuScreenState();
}

enum HomeSectionTab { freeFlight, campaign }

class _HomeMenuScreenState extends State<HomeMenuScreen> {
  late final RecordsRepository _records;

  HomeSectionTab _activeHomeTab = HomeSectionTab.freeFlight;
  SimulatorMode _selectedMode = SimulatorMode.gateRace;
  FlightMap _selectedMap = FlightMap.dronePark;
  DroneModel _selectedModel = WorkshopCatalog.byId('fpv_racer') ??
      WorkshopCatalog.defaultForProfile(DroneProfileType.fpvRacer);
  DroneProfile _selectedProfile = DroneProfile.fpvRacer;
  FlightControlMode _selectedFlightMode = FlightControlMode.stabilized;
  TimeOfDayPreset _selectedTimeOfDay = TimeOfDayPreset.day;
  CourseDifficulty _selectedDifficulty = CourseDifficulty.medium;
  CourseDirection _selectedDirection = CourseDirection.standard;
  String? _selectedMissionId;
  AcroSettings _acroSettings = const AcroSettings();
  DroneTuning _droneTuning = const DroneTuning();
  ControlSettings _controlSettings = const ControlSettings();
  WeatherProfile _weatherProfile = const WeatherProfile();
  bool _audioEnabled = true;
  bool _hapticsEnabled = true;
  bool _ghostEnabled = true;
  bool _hasCompletedOnboarding = false;
  bool _isLoading = true;
  bool _isStartingFlight = false;
  String? _loadError;
  MapCategory? _mapFilter;

  @override
  void initState() {
    super.initState();
    _records = widget.recordsRepository ??
        RecordsRepository(
          infiniteCoins: WorkshopEconomy.kDefaultInfiniteCoins,
        );
    _selectedModel = _records.selectedDroneModel;
    _selectedProfile = _selectedModel.profile;
    if (_records.hasSavedAcroSettings) {
      _acroSettings = _records.acroSettings;
    }
    if (_records.hasSavedDroneTuning) {
      _droneTuning = _records.droneTuning;
    }
    if (_records.hasSavedControlSettings) {
      _controlSettings = _records.controlSettings;
    }
    _selectedMissionId = AerialMission.forMap(_selectedMap).first.id;
    _loadRecords();
  }

  Future<void> _loadRecords() async {
    _isLoading = true;
    _loadError = null;
    try {
      await Future.wait([
        _records.loadAll(),
        MissionCatalogService.instance.ensureLoaded(),
      ]);
      if (!mounted) return;
      setState(() {
        _selectedModel = _records.selectedDroneModel;
        _selectedProfile = _selectedModel.profile;
        _droneTuning = _records.tuningForModel(
          _selectedModel.id,
          fallback: _droneTuning,
        );
        if (_records.hasSavedAcroSettings) {
          _acroSettings = _records.acroSettings;
        }
        if (_records.hasSavedControlSettings) {
          _controlSettings = _records.controlSettings;
        }
        if (_records.hasSavedSessionPreferences) {
          _applySessionPreferences(_records.sessionPreferences);
        }
        _refreshMissionSelection(preferEligible: true);
        _isLoading = false;
      });
      unawaited(_applyCachedRemoteCatalog());
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = error.toString();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Falha ao carregar recordes: $_loadError'),
            backgroundColor: Colors.redAccent.shade700,
            duration: const Duration(seconds: 3),
          ),
        );
      });
    }
  }

  /// Restaura na Home as escolhas persistidas da última sessão.
  void _applySessionPreferences(SessionPreferences preferences) {
    _selectedMode = preferences.mode;
    _selectedMap = _mapById(preferences.mapId);
    _selectedDifficulty = preferences.difficulty;
    _selectedDirection = preferences.direction;
    _selectedTimeOfDay = preferences.timeOfDay;
    _weatherProfile = WeatherProfile.forPreset(preferences.weather);
    _audioEnabled = preferences.audioEnabled;
    _hapticsEnabled = preferences.hapticsEnabled;
    _hasCompletedOnboarding = preferences.hasCompletedOnboarding;
    if (_selectedMode == SimulatorMode.freestyle) {
      _selectedFlightMode = FlightControlMode.acro;
      if (!_records.hasSavedAcroSettings) {
        _acroSettings = AcroSettings.forPreset(
          AcroRatePreset.freestyle,
          fpvUptiltDeg: _acroSettings.fpvUptiltDeg,
          coordinatedTurn: _acroSettings.coordinatedTurn,
          floatingJoysticks: _acroSettings.floatingJoysticks,
          manualAcroThrottle: _acroSettings.manualAcroThrottle,
        );
      }
    }
  }

  FlightMap _mapById(String mapId) {
    for (final map in FlightMap.availableMaps) {
      if (map.id == mapId) return map;
    }
    return FlightMap.dronePark;
  }

  SessionPreferences _currentSessionPreferences() => SessionPreferences(
        mode: _selectedMode,
        mapId: _selectedMap.id,
        difficulty: _selectedDifficulty,
        direction: _selectedDirection,
        timeOfDay: _selectedTimeOfDay,
        weather: _weatherProfile.preset,
        audioEnabled: _audioEnabled,
        hapticsEnabled: _hapticsEnabled,
        hasCompletedOnboarding: _hasCompletedOnboarding,
      );

  /// Persiste as escolhas atuais sem bloquear a interação da Home.
  void _persistSessionPreferences() {
    unawaited(_records.saveSessionPreferences(_currentSessionPreferences()));
  }

  /// Fecha o banner de boas-vindas da primeira execução.
  void _completeOnboarding() {
    if (_hasCompletedOnboarding) return;
    setState(() => _hasCompletedOnboarding = true);
    _persistSessionPreferences();
  }

  /// Abre o painel unificado de ajustes a partir da Home.
  void _openUnifiedSettingsSheet() {
    UnifiedSettingsSheet.show(
      context,
      keyPrefix: 'home',
      title: 'Ajustes Unificados',
      controlSettings: _controlSettings,
      onControlSettingsChanged: (updated) {
        setState(() => _controlSettings = updated);
        _records.saveControlSettings(updated);
      },
      weatherProfile: _weatherProfile,
      onWeatherProfileChanged: (updated) {
        setState(() => _weatherProfile = updated);
        _persistSessionPreferences();
      },
      timeOfDay: _selectedTimeOfDay,
      onTimeOfDayChanged: (preset) {
        setState(() => _selectedTimeOfDay = preset);
        _persistSessionPreferences();
      },
      acroSettings: _acroSettings,
      onAcroSettingsChanged: (updated) {
        setState(() => _acroSettings = updated);
        _records.saveAcroSettings(updated);
      },
      records: _records,
    );
  }

  /// Aplica silenciosamente o último catálogo remoto em cache local, se houver.
  Future<void> _applyCachedRemoteCatalog() async {
    try {
      final raw = await _records.loadCachedRemoteCatalogJson();
      if (raw == null || raw.isEmpty) return;
      final payload = RemoteCatalogService.decodePayload(raw);
      RemoteCatalogService().applyPayloadToCatalogs(payload);
      if (!mounted) return;
      setState(() {
        _selectedModel = WorkshopCatalog.byId(_selectedModel.id) ??
            _records.selectedDroneModel;
        _selectedProfile = _selectedModel.profile;
        _droneTuning = _records.tuningForModel(
          _selectedModel.id,
          fallback: _droneTuning,
        );
      });
    } catch (_) {
      // Cache ausente ou inválido não deve impedir a home de abrir.
    }
  }

  RadioModel get _activeRadio {
    final state = _records.workshopState.radioState;
    return RadioCatalog.byId(state.selectedRadioId) ??
        RadioCatalog.defaultRadios.first;
  }

  int get _activeRadioLevel =>
      _records.workshopState.radioState.upgradeLevelFor(_activeRadio.id);

  double get _activeRadioRange => _activeRadio.rangeForLevel(_activeRadioLevel);

  MissionRadioAssessment _assessMission(AerialMission mission) {
    return MissionRadioEvaluator.evaluate(
      mission: mission,
      radio: _activeRadio,
      radioLevel: _activeRadioLevel,
      obstacles: WorldGenerator.generateFor(_selectedMap),
    );
  }

  bool _requiresRadioGate(AerialMission mission) =>
      MissionEligibilityService.requiresRadioGate(mission);

  AerialMission? get _selectedMission {
    final missions = AerialMission.forMap(_selectedMap);
    for (final mission in missions) {
      if (mission.id == _selectedMissionId) return mission;
    }
    return missions.isEmpty ? null : missions.first;
  }

  /// Mantém a seleção de missão coerente com o alcance atual do rádio.
  void _refreshMissionSelection({bool preferEligible = false}) {
    final missions = AerialMission.forMap(_selectedMap);
    if (missions.isEmpty) {
      _selectedMissionId = null;
      return;
    }
    if (_selectedMissionId == null ||
        !missions.any((m) => m.id == _selectedMissionId)) {
      _selectedMissionId = missions.first.id;
    }
    if (!preferEligible) return;
    final selected = _selectedMission;
    if (selected == null ||
        !_requiresRadioGate(selected) ||
        _assessMission(selected).isEligible) {
      return;
    }
    for (final mission in missions) {
      if (!_requiresRadioGate(mission) || _assessMission(mission).isEligible) {
        _selectedMissionId = mission.id;
        return;
      }
    }
  }

  String _mapCategoryLabel(MapCategory category) {
    switch (category) {
      case MapCategory.freeFlight:
        return 'Voo Livre';
      case MapCategory.fpv:
        return 'FPV';
      case MapCategory.missions:
        return 'Missões';
      case MapCategory.mixed:
        return 'Misto';
    }
  }

  String _missionKindLabel(MissionKind kind) {
    switch (kind) {
      case MissionKind.cargoDelivery:
        return '📦 Entrega';
      case MissionKind.aerialFilming:
        return '🎬 Filmagem';
      case MissionKind.towerInspection:
        return '📡 Inspeção';
      case MissionKind.noFlyPatrol:
        return '🛡️ Patrulha';
      case MissionKind.roofPrecisionLanding:
        return '🏠 Pouso';
      case MissionKind.waypointRoute:
        return '🧭 Rota';
    }
  }

  Future<void> _openWorkshop() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WorkshopScreen(
          records: _records,
          initialTuning: _records.tuningForModel(
            _selectedModel.id,
            fallback: _droneTuning,
          ),
          onModelSelected: (model) {
            if (!mounted) return;
            setState(() {
              _selectedModel = model;
              _selectedProfile = model.profile;
            });
          },
          onTuningChanged: (tuning) {
            if (!mounted) return;
            setState(() => _droneTuning = tuning);
          },
        ),
      ),
    );
    if (!mounted) return;
    setState(() {
      _selectedModel = _records.selectedDroneModel;
      _selectedProfile = _selectedModel.profile;
      _droneTuning = _records.tuningForModel(
        _selectedModel.id,
        fallback: _droneTuning,
      );
      _refreshMissionSelection(preferEligible: true);
    });
  }

  void _selectMode(SimulatorMode mode) {
    setState(() {
      _selectedMode = mode;
      if (mode == SimulatorMode.freestyle) {
        _selectedFlightMode = FlightControlMode.acro;
        if (!_records.hasSavedAcroSettings) {
          _acroSettings = AcroSettings.forPreset(
            AcroRatePreset.freestyle,
            fpvUptiltDeg: _acroSettings.fpvUptiltDeg,
            coordinatedTurn: _acroSettings.coordinatedTurn,
            floatingJoysticks: _acroSettings.floatingJoysticks,
            manualAcroThrottle: _acroSettings.manualAcroThrottle,
          );
        }
      } else if (mode == SimulatorMode.missions) {
        _refreshMissionSelection(preferEligible: true);
      }
    });
    _persistSessionPreferences();
  }

  void _selectMap(FlightMap map) {
    setState(() {
      _selectedMap = map;
      _refreshMissionSelection(preferEligible: true);
    });
    _persistSessionPreferences();
  }

  void _selectDirection(CourseDirection direction) {
    setState(() => _selectedDirection = direction);
    _persistSessionPreferences();
  }

  void _selectDifficulty(CourseDifficulty difficulty) {
    setState(() => _selectedDifficulty = difficulty);
    _persistSessionPreferences();
  }

  void _toggleAudio() {
    setState(() => _audioEnabled = !_audioEnabled);
    _persistSessionPreferences();
  }

  void _toggleHaptics() {
    setState(() => _hapticsEnabled = !_hapticsEnabled);
    _persistSessionPreferences();
  }

  Future<void> _startCampaignMission(CampaignMissionDef mission) async {
    final map = FlightMap.availableMaps.firstWhere(
      (m) => m.id == mission.mapId,
      orElse: () => _selectedMap,
    );
    setState(() {
      _selectedMap = map;
      _selectedMode = SimulatorMode.missions;
      _selectedMissionId = mission.id;
      if (mission.weatherPreset != null) {
        _weatherProfile = WeatherProfile.forPreset(mission.weatherPreset!);
      }
      if (mission.timeOfDayPreset != null) {
        _selectedTimeOfDay = mission.timeOfDayPreset!;
      }
    });
    await _startFlight();
  }

  Future<void> _startFlight() async {
    if (_isStartingFlight) return;
    setState(() => _isStartingFlight = true);
    try {
      _persistSessionPreferences();
      if (_selectedMode == SimulatorMode.missions) {
        final mission = _selectedMission;
        if (mission != null) {
          final assessment = _assessMission(mission);
          if (_requiresRadioGate(mission) && !assessment.isEligible) {
            ScaffoldMessenger.of(context).hideCurrentSnackBar();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Missão bloqueada: ${assessment.statusReason}',
                ),
                backgroundColor: Colors.orangeAccent.shade700,
                duration: const Duration(seconds: 3),
              ),
            );
            return;
          }
          _selectedMissionId = mission.id;
        }
      }
      if (!_records.workshopState.isUnlocked(_selectedModel)) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${_selectedModel.name} precisa ser comprado na Oficina antes de voar.',
            ),
            backgroundColor: Colors.amber.shade800,
            duration: const Duration(seconds: 2),
          ),
        );
        await _openWorkshop();
        return;
      }

      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => FlightSimulatorScreen(
            initialMode: _selectedMode,
            initialMap: _selectedMap,
            initialProfile: _selectedModel.profile,
            initialDroneModel: _selectedModel,
            initialFlightMode: _selectedFlightMode,
            initialTimeOfDay: _selectedTimeOfDay,
            initialAcroSettings: _acroSettings,
            initialCourseDifficulty: _selectedDifficulty,
            initialCourseDirection: _selectedDirection,
            initialMissionId: _selectedMissionId,
            initialDroneTuning: _records.tuningForModel(
              _selectedModel.id,
              fallback: _droneTuning,
            ),
            initialWeatherProfile: _weatherProfile,
            initialAudioEnabled: _audioEnabled,
            initialHapticsEnabled: _hapticsEnabled,
            initialGhostEnabled: _ghostEnabled,
            recordsRepository: _records,
          ),
        ),
      );
      await _loadRecords();
    } finally {
      if (mounted) {
        setState(() => _isStartingFlight = false);
      }
    }
  }

  void _openControlsAndBackupSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          void applyControls(ControlSettings updated) {
            setState(() => _controlSettings = updated);
            setSheetState(() {});
            _records.saveControlSettings(updated);
          }

          void applyWeather(WeatherProfile updated) {
            setState(() => _weatherProfile = updated);
            setSheetState(() {});
            _persistSessionPreferences();
          }

          Future<void> exportBackup() async {
            final json = _records.exportBackupJson();
            await Clipboard.setData(ClipboardData(text: json));
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Backup JSON copiado para a área de transferência.',
                ),
                duration: Duration(seconds: 2),
              ),
            );
          }

          Future<void> openImportDialog() async {
            final textController = TextEditingController();
            final rawJson = await showDialog<String>(
              context: ctx,
              builder: (dialogCtx) => AlertDialog(
                backgroundColor: const Color(0xFF141B24),
                title: const Text(
                  'Importar Backup JSON',
                  style: TextStyle(color: Colors.cyanAccent, fontSize: 15),
                ),
                content: SizedBox(
                  width: 380,
                  child: TextField(
                    key: const Key('import_backup_textfield'),
                    controller: textController,
                    maxLines: 5,
                    style: const TextStyle(color: Colors.white, fontSize: 11),
                    decoration: const InputDecoration(
                      hintText: 'Cole aqui o JSON exportado...',
                      hintStyle: TextStyle(color: Colors.white38),
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogCtx).pop(),
                    child: const Text('Cancelar'),
                  ),
                  ElevatedButton(
                    key: const Key('btn_confirm_import_backup'),
                    onPressed: () =>
                        Navigator.of(dialogCtx).pop(textController.text),
                    child: const Text('Importar'),
                  ),
                ],
              ),
            );
            textController.dispose();
            if (rawJson == null || rawJson.trim().isEmpty) return;
            try {
              await _records.importBackupJson(rawJson);
              if (mounted) {
                setState(() {
                  _selectedModel = _records.selectedDroneModel;
                  _selectedProfile = _selectedModel.profile;
                  if (_records.hasSavedAcroSettings) {
                    _acroSettings = _records.acroSettings;
                  }
                  if (_records.hasSavedDroneTuning) {
                    _droneTuning = _records.droneTuning;
                  }
                  if (_records.hasSavedControlSettings) {
                    _controlSettings = _records.controlSettings;
                  }
                });
                setSheetState(() {});
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Backup restaurado com sucesso!'),
                    duration: Duration(seconds: 2),
                  ),
                );
              }
            } catch (e) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Falha ao importar backup: $e'),
                    backgroundColor: Colors.redAccent,
                  ),
                );
              }
            }
          }

          return SafeArea(
            child: Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height - 28,
              ),
              margin: const EdgeInsets.all(14),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF141B24).withOpacity(0.97),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.lightBlueAccent.withOpacity(0.6),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final actions = Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton.icon(
                            key: const Key('btn_home_unified_settings'),
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted) _openUnifiedSettingsSheet();
                              });
                            },
                            icon: const Icon(Icons.tune_rounded, size: 14),
                            label: const Text(
                              'Ajustes Unificados',
                              style: TextStyle(fontSize: 10.5),
                            ),
                          ),
                          IconButton(
                            key: const Key('controls_sheet_close_button'),
                            onPressed: () => Navigator.of(ctx).pop(),
                            icon:
                                const Icon(Icons.close, color: Colors.white70),
                          ),
                        ],
                      );
                      const title = Text(
                        'Controles, Clima, Áudio & Backup',
                        style: TextStyle(
                          color: Colors.lightBlueAccent,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      );
                      if (constraints.maxWidth < 440) {
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            title,
                            Align(
                              alignment: Alignment.centerRight,
                              child: actions,
                            ),
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: title),
                          const SizedBox(width: 6),
                          actions,
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'CLIMA & MODO REALISTA',
                            style: TextStyle(
                              color: Colors.lightBlueAccent,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.9,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final preset in WeatherPreset.values)
                                _presetChip(
                                  key: Key('home_weather_${preset.name}'),
                                  label: preset.labelPt,
                                  selected: _weatherProfile.preset == preset,
                                  onTap: () => applyWeather(
                                    WeatherProfile.forPreset(
                                      preset,
                                      realisticFailuresEnabled: _weatherProfile
                                          .realisticFailuresEnabled,
                                      gpsLossEnabled:
                                          _weatherProfile.gpsLossEnabled,
                                      criticalBatteryRthEnabled: _weatherProfile
                                          .criticalBatteryRthEnabled,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          SwitchListTile(
                            key: const Key('home_realistic_failures_switch'),
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'Modo Realista (Falhas Ativas)',
                              style:
                                  TextStyle(color: Colors.white, fontSize: 12),
                            ),
                            value: _weatherProfile.realisticFailuresEnabled,
                            activeColor: Colors.orangeAccent,
                            onChanged: (v) => applyWeather(
                              _weatherProfile.copyWith(
                                  realisticFailuresEnabled: v),
                            ),
                          ),
                          if (_weatherProfile.realisticFailuresEnabled) ...[
                            SwitchListTile(
                              key: const Key('home_gps_loss_switch'),
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                'Perda de GPS (Voo Manual)',
                                style: TextStyle(
                                    color: Colors.white70, fontSize: 11.5),
                              ),
                              value: _weatherProfile.gpsLossEnabled,
                              activeColor: Colors.amberAccent,
                              onChanged: (v) => applyWeather(
                                _weatherProfile.copyWith(gpsLossEnabled: v),
                              ),
                            ),
                            SwitchListTile(
                              key:
                                  const Key('home_critical_battery_rth_switch'),
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                'Bateria Crítica → RTH Automático',
                                style: TextStyle(
                                    color: Colors.white70, fontSize: 11.5),
                              ),
                              value: _weatherProfile.criticalBatteryRthEnabled,
                              activeColor: Colors.redAccent,
                              onChanged: (v) => applyWeather(
                                _weatherProfile.copyWith(
                                    criticalBatteryRthEnabled: v),
                              ),
                            ),
                          ],
                          const Divider(color: Colors.white12, height: 18),
                          const Text(
                            'CONTROLES AVANÇADOS',
                            style: TextStyle(
                              color: Colors.cyanAccent,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.9,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final mode in StickMode.values)
                                _presetChip(
                                  key: Key('home_stick_${mode.name}'),
                                  label: mode.labelPt,
                                  selected: _controlSettings.stickMode == mode,
                                  onTap: () => applyControls(
                                    _controlSettings.copyWith(stickMode: mode),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _controlSettings.stickMode.descriptionPt,
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 10.5,
                            ),
                          ),
                          _sliderRow(
                            sliderKey: const Key('home_stick_size_slider'),
                            label: 'Tamanho Stick',
                            valueText:
                                '${(_controlSettings.joystickSizeScale * 100).round()}%',
                            value: _controlSettings.joystickSizeScale,
                            min: ControlSettings.minJoystickSizeScale,
                            max: ControlSettings.maxJoystickSizeScale,
                            onChanged: (v) => applyControls(
                              _controlSettings.copyWith(joystickSizeScale: v),
                            ),
                          ),
                          _sliderRow(
                            sliderKey: const Key('home_stick_opacity_slider'),
                            label: 'Opacidade Stick',
                            valueText:
                                '${(_controlSettings.joystickOpacity * 100).round()}%',
                            value: _controlSettings.joystickOpacity,
                            min: ControlSettings.minJoystickOpacity,
                            max: ControlSettings.maxJoystickOpacity,
                            onChanged: (v) => applyControls(
                              _controlSettings.copyWith(joystickOpacity: v),
                            ),
                          ),
                          _sliderRow(
                            sliderKey: const Key('home_stick_deadzone_slider'),
                            label: 'Deadzone',
                            valueText:
                                '${(_controlSettings.deadzone * 100).round()}%',
                            value: _controlSettings.deadzone,
                            min: ControlSettings.minDeadzone,
                            max: ControlSettings.maxDeadzone,
                            onChanged: (v) => applyControls(
                              _controlSettings.copyWith(deadzone: v),
                            ),
                          ),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              FilterChip(
                                label: const Text('Inv. Throttle',
                                    style: TextStyle(fontSize: 10.5)),
                                selected: _controlSettings.invertThrottle,
                                onSelected: (v) => applyControls(
                                  _controlSettings.copyWith(invertThrottle: v),
                                ),
                              ),
                              FilterChip(
                                label: const Text('Inv. Yaw',
                                    style: TextStyle(fontSize: 10.5)),
                                selected: _controlSettings.invertYaw,
                                onSelected: (v) => applyControls(
                                  _controlSettings.copyWith(invertYaw: v),
                                ),
                              ),
                              FilterChip(
                                label: const Text('Inv. Pitch',
                                    style: TextStyle(fontSize: 10.5)),
                                selected: _controlSettings.invertPitch,
                                onSelected: (v) => applyControls(
                                  _controlSettings.copyWith(invertPitch: v),
                                ),
                              ),
                              FilterChip(
                                label: const Text('Inv. Roll',
                                    style: TextStyle(fontSize: 10.5)),
                                selected: _controlSettings.invertRoll,
                                onSelected: (v) => applyControls(
                                  _controlSettings.copyWith(invertRoll: v),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              OutlinedButton.icon(
                                key: const Key('btn_reset_gamepad_calibration'),
                                onPressed: () => applyControls(
                                  _controlSettings.copyWith(
                                    gamepadCalibrationOffsets: const {},
                                  ),
                                ),
                                icon: const Icon(Icons.center_focus_strong,
                                    size: 14),
                                label: const Text(
                                  'Zerar Calibração Gamepad',
                                  style: TextStyle(fontSize: 11),
                                ),
                              ),
                              OutlinedButton.icon(
                                key: const Key('btn_reset_gamepad_overrides'),
                                onPressed: () => applyControls(
                                  _controlSettings.copyWith(
                                    gamepadButtonOverrides: const {},
                                  ),
                                ),
                                icon:
                                    const Icon(Icons.sports_esports, size: 14),
                                label: const Text(
                                  'Restaurar Botões Gamepad',
                                  style: TextStyle(fontSize: 11),
                                ),
                              ),
                            ],
                          ),
                          const Divider(color: Colors.white12, height: 18),
                          const Text(
                            'MIXER DE ÁUDIO & VISUAL FPV',
                            style: TextStyle(
                              color: Colors.amberAccent,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.9,
                            ),
                          ),
                          _sliderRow(
                            sliderKey: const Key('home_audio_motors_slider'),
                            label: 'Motores',
                            valueText:
                                '${(_controlSettings.audioMixer.motorsVolume * 100).round()}%',
                            value: _controlSettings.audioMixer.motorsVolume,
                            min: 0.0,
                            max: 1.0,
                            onChanged: (v) => applyControls(
                              _controlSettings.copyWith(
                                audioMixer: _controlSettings.audioMixer
                                    .copyWith(motorsVolume: v),
                              ),
                            ),
                          ),
                          _sliderRow(
                            sliderKey: const Key('home_audio_effects_slider'),
                            label: 'Efeitos/HUD',
                            valueText:
                                '${(_controlSettings.audioMixer.effectsVolume * 100).round()}%',
                            value: _controlSettings.audioMixer.effectsVolume,
                            min: 0.0,
                            max: 1.0,
                            onChanged: (v) => applyControls(
                              _controlSettings.copyWith(
                                audioMixer: _controlSettings.audioMixer
                                    .copyWith(effectsVolume: v),
                              ),
                            ),
                          ),
                          _sliderRow(
                            sliderKey: const Key('home_audio_ambient_slider'),
                            label: 'Ambiente',
                            valueText:
                                '${(_controlSettings.audioMixer.ambientVolume * 100).round()}%',
                            value: _controlSettings.audioMixer.ambientVolume,
                            min: 0.0,
                            max: 1.0,
                            onChanged: (v) => applyControls(
                              _controlSettings.copyWith(
                                audioMixer: _controlSettings.audioMixer
                                    .copyWith(ambientVolume: v),
                              ),
                            ),
                          ),
                          SwitchListTile(
                            key: const Key('home_fpv_lens_switch'),
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'Lente FPV (Vinheta & Interferência)',
                              style:
                                  TextStyle(color: Colors.white, fontSize: 12),
                            ),
                            value: _controlSettings.visualEffects.fpvLensEffect,
                            activeColor: Colors.cyanAccent,
                            onChanged: (v) => applyControls(
                              _controlSettings.copyWith(
                                visualEffects: _controlSettings.visualEffects
                                    .copyWith(fpvLensEffect: v),
                              ),
                            ),
                          ),
                          SwitchListTile(
                            key: const Key('home_trails_switch'),
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'Rastro de Hélices / Voo',
                              style:
                                  TextStyle(color: Colors.white, fontSize: 12),
                            ),
                            value: _controlSettings.visualEffects.trailsEnabled,
                            activeColor: Colors.cyanAccent,
                            onChanged: (v) => applyControls(
                              _controlSettings.copyWith(
                                visualEffects: _controlSettings.visualEffects
                                    .copyWith(trailsEnabled: v),
                              ),
                            ),
                          ),
                          const Divider(color: Colors.white12, height: 18),
                          const Text(
                            'BACKUP (EXPORTAR / IMPORTAR JSON)',
                            style: TextStyle(
                              color: Colors.greenAccent,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.9,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              ElevatedButton.icon(
                                key: const Key('btn_export_backup'),
                                onPressed: exportBackup,
                                icon: const Icon(Icons.copy_all_rounded,
                                    size: 15),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor:
                                      Colors.greenAccent.withOpacity(0.2),
                                  foregroundColor: Colors.greenAccent,
                                ),
                                label: const Text(
                                  'Exportar JSON',
                                  style: TextStyle(fontSize: 11.5),
                                ),
                              ),
                              OutlinedButton.icon(
                                key: const Key('btn_import_backup'),
                                onPressed: openImportDialog,
                                icon: const Icon(Icons.file_upload_outlined,
                                    size: 15),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.cyanAccent,
                                  side: const BorderSide(
                                    color: Colors.cyanAccent,
                                  ),
                                ),
                                label: const Text(
                                  'Importar JSON',
                                  style: TextStyle(fontSize: 11.5),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _openAcroSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          void applyAcro(AcroSettings updated) {
            setState(() => _acroSettings = updated);
            setSheetState(() {});
            _records.saveAcroSettings(updated);
          }

          return SafeArea(
            child: Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height - 28,
              ),
              margin: const EdgeInsets.all(14),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF141B24).withOpacity(0.97),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.amberAccent.withOpacity(0.6)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Calibração do Modo ACRO / FPV',
                        style: TextStyle(
                          color: Colors.amberAccent,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      IconButton(
                        key: const Key('acro_sheet_close_button'),
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close, color: Colors.white70),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            children: [
                              _presetChip(
                                key: const Key('acro_preset_smooth'),
                                label: 'Suave (135°/s)',
                                selected: _acroSettings.preset ==
                                    AcroRatePreset.smooth,
                                onTap: () => applyAcro(
                                  AcroSettings.forPreset(
                                    AcroRatePreset.smooth,
                                    fpvUptiltDeg: _acroSettings.fpvUptiltDeg,
                                    coordinatedTurn:
                                        _acroSettings.coordinatedTurn,
                                    floatingJoysticks:
                                        _acroSettings.floatingJoysticks,
                                    manualAcroThrottle:
                                        _acroSettings.manualAcroThrottle,
                                  ),
                                ),
                              ),
                              _presetChip(
                                key: const Key('acro_preset_standard'),
                                label: 'Padrão (175°/s)',
                                selected: _acroSettings.preset ==
                                    AcroRatePreset.standard,
                                onTap: () => applyAcro(
                                  AcroSettings.forPreset(
                                    AcroRatePreset.standard,
                                    fpvUptiltDeg: _acroSettings.fpvUptiltDeg,
                                    coordinatedTurn:
                                        _acroSettings.coordinatedTurn,
                                    floatingJoysticks:
                                        _acroSettings.floatingJoysticks,
                                    manualAcroThrottle:
                                        _acroSettings.manualAcroThrottle,
                                  ),
                                ),
                              ),
                              _presetChip(
                                key: const Key('acro_preset_freestyle'),
                                label: 'Freestyle (310°/s)',
                                selected: _acroSettings.preset ==
                                    AcroRatePreset.freestyle,
                                onTap: () => applyAcro(
                                  AcroSettings.forPreset(
                                    AcroRatePreset.freestyle,
                                    fpvUptiltDeg: _acroSettings.fpvUptiltDeg,
                                    coordinatedTurn:
                                        _acroSettings.coordinatedTurn,
                                    floatingJoysticks:
                                        _acroSettings.floatingJoysticks,
                                    manualAcroThrottle:
                                        _acroSettings.manualAcroThrottle,
                                  ),
                                ),
                              ),
                              _presetChip(
                                key: const Key('acro_preset_pureAcro'),
                                label: 'Acro Puro (750°/s)',
                                selected: _acroSettings.preset ==
                                    AcroRatePreset.pureAcro,
                                // Sem assistência: padrões do preset vencem
                                // as preferências atuais de voo assistido.
                                onTap: () => applyAcro(
                                  AcroSettings.forPreset(
                                    AcroRatePreset.pureAcro,
                                    floatingJoysticks:
                                        _acroSettings.floatingJoysticks,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          _sliderRow(
                            sliderKey: const Key('acro_expo_slider'),
                            label: 'Expo do Stick',
                            valueText: '${(_acroSettings.expo * 100).round()}%',
                            value: _acroSettings.expo,
                            min: 0.0,
                            max: 0.85,
                            onChanged: (v) =>
                                applyAcro(_acroSettings.copyWith(expo: v)),
                          ),
                          _sliderRow(
                            sliderKey: const Key('acro_uptilt_slider'),
                            label: 'Uptilt Câmera FPV',
                            valueText: '${_acroSettings.fpvUptiltDeg.round()}°',
                            value: _acroSettings.fpvUptiltDeg,
                            min: 0.0,
                            max: 30.0,
                            onChanged: (v) => applyAcro(
                                _acroSettings.copyWith(fpvUptiltDeg: v)),
                          ),
                          SwitchListTile(
                            key: const Key('acro_horizon_switch'),
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'Assistência de Horizonte (estabiliza ao soltar o stick)',
                              style:
                                  TextStyle(color: Colors.white, fontSize: 12),
                            ),
                            value: _acroSettings.horizonAssist > 0.05,
                            activeColor: Colors.amberAccent,
                            onChanged: (enabled) => applyAcro(
                              _acroSettings.copyWith(
                                horizonAssist: enabled ? 0.48 : 0.0,
                              ),
                            ),
                          ),
                          SwitchListTile(
                            key: const Key('acro_coordinated_switch'),
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'Curva Coordenada (Auto-Yaw em curvas)',
                              style:
                                  TextStyle(color: Colors.white, fontSize: 12),
                            ),
                            value: _acroSettings.coordinatedTurn,
                            activeColor: Colors.amberAccent,
                            onChanged: (enabled) => applyAcro(
                              _acroSettings.copyWith(coordinatedTurn: enabled),
                            ),
                          ),
                          SwitchListTile(
                            key: const Key('acro_floating_sticks_switch'),
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'Joystick Flutuante (toque livre nas laterais)',
                              style:
                                  TextStyle(color: Colors.white, fontSize: 12),
                            ),
                            value: _acroSettings.floatingJoysticks,
                            activeColor: Colors.amberAccent,
                            onChanged: (enabled) => applyAcro(
                              _acroSettings.copyWith(
                                floatingJoysticks: enabled,
                              ),
                            ),
                          ),
                          SwitchListTile(
                            key: const Key('acro_manual_throttle_switch'),
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'Throttle Livre no Acro (sem auto-centro)',
                              style:
                                  TextStyle(color: Colors.white, fontSize: 12),
                            ),
                            value: _acroSettings.manualAcroThrottle,
                            activeColor: Colors.amberAccent,
                            onChanged: (enabled) => applyAcro(
                              _acroSettings.copyWith(
                                manualAcroThrottle: enabled,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _presetChip({
    Key? key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return ChoiceChip(
      key: key,
      label: Text(label, style: const TextStyle(fontSize: 11)),
      selected: selected,
      selectedColor: Colors.amberAccent.withOpacity(0.28),
      onSelected: (_) => onTap(),
    );
  }

  Widget _sliderRow({
    Key? sliderKey,
    required String label,
    required String valueText,
    required double value,
    required double min,
    required double max,
    required ValueChanged<double> onChanged,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 140,
          child: Text(
            '$label: $valueText',
            style: const TextStyle(color: Colors.white70, fontSize: 11.5),
          ),
        ),
        Expanded(
          child: Slider(
            key: sliderKey,
            value: value.clamp(min, max),
            min: min,
            max: max,
            activeColor: Colors.amberAccent,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0C1219),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF0C1219),
              Color(0xFF132234),
              Color(0xFF0A1017),
            ],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Column(
              children: [
                _buildHeader(),
                if (_isLoading) ...[
                  const SizedBox(height: 4),
                  const LinearProgressIndicator(
                    minHeight: 2,
                    color: Colors.cyanAccent,
                    backgroundColor: Colors.white12,
                  ),
                ],
                const SizedBox(height: 10),
                Expanded(
                  child: _activeHomeTab == HomeSectionTab.campaign
                      ? CampaignMissionsTab(
                          records: _records,
                          onStartMission: _startCampaignMission,
                          onOpenWorkshopRadio: _openWorkshop,
                        )
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(flex: 42, child: _buildModesColumn()),
                            const SizedBox(width: 12),
                            Expanded(flex: 58, child: _buildSetupColumn()),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHomeSectionTabs() {
    final progress = _records.pilotProgress;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _homeTabButton(
          key: const Key('home_tab_campaign'),
          icon: Icons.military_tech_rounded,
          label: 'CAMPANHA ★${progress.totalStars}',
          selected: _activeHomeTab == HomeSectionTab.campaign,
          accent: Colors.tealAccent,
          onTap: () => setState(() => _activeHomeTab = HomeSectionTab.campaign),
        ),
        const SizedBox(width: 6),
        _homeTabButton(
          key: const Key('home_tab_free_flight'),
          icon: Icons.flight_rounded,
          label: 'VOO LIVRE',
          selected: _activeHomeTab == HomeSectionTab.freeFlight,
          accent: Colors.cyanAccent,
          onTap: () =>
              setState(() => _activeHomeTab = HomeSectionTab.freeFlight),
        ),
      ],
    );
  }

  Widget _homeTabButton({
    required Key key,
    required IconData icon,
    required String label,
    required bool selected,
    required Color accent,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? accent.withOpacity(0.18) : Colors.white.withOpacity(0.04),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: selected ? accent : Colors.white12,
            width: selected ? 1.4 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: selected ? accent : Colors.white60),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: selected ? accent : Colors.white70,
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final brand = _buildBrand();
    final actions = _buildHeaderActions();
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 760;
        if (narrow) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              brand,
              const SizedBox(height: 6),
              actions,
            ],
          );
        }
        return Row(
          children: [
            Flexible(flex: 4, child: brand),
            const SizedBox(width: 12),
            Expanded(
              flex: 6,
              child: Align(
                alignment: Alignment.centerRight,
                child: actions,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildBrand() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.cyanAccent.withOpacity(0.6)),
            boxShadow: [
              BoxShadow(
                color: Colors.cyanAccent.withOpacity(0.18),
                blurRadius: 8,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: Image.asset(
              'assets/images/app_logo.png',
              fit: BoxFit.cover,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: const [
              Text(
                'DRONE SIMULATOR 3D',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                ),
              ),
              Text(
                'Escolha o modo de jogo, cenário e setup de voo',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Colors.white60, fontSize: 11),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        _buildHomeSectionTabs(),
      ],
    );
  }

  Widget _buildHeaderActions() {
    return Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 6,
      children: [
        _buildCoinsBadge(),
        OutlinedButton.icon(
          key: const Key('btn_workshop'),
          onPressed: _openWorkshop,
          icon: const Icon(
            Icons.build_rounded,
            size: 15,
            color: Colors.amberAccent,
          ),
          style: OutlinedButton.styleFrom(
            side: BorderSide(color: Colors.amberAccent.withOpacity(0.65)),
            backgroundColor: Colors.amberAccent.withOpacity(0.10),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          ),
          label: const Text(
            'OFICINA & GARAGEM',
            style: TextStyle(
              color: Colors.amberAccent,
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        _buildTimeOfDayChips(),
        _headerToggleButton(
          key: const Key('btn_home_audio'),
          tooltip: _audioEnabled ? 'Áudio ligado' : 'Áudio desligado',
          enabled: _audioEnabled,
          enabledIcon: Icons.volume_up,
          disabledIcon: Icons.volume_off,
          enabledColor: Colors.cyanAccent,
          onPressed: _toggleAudio,
        ),
        _headerToggleButton(
          key: const Key('btn_home_haptics'),
          tooltip: _hapticsEnabled ? 'Hápticos ligados' : 'Hápticos desligados',
          enabled: _hapticsEnabled,
          enabledIcon: Icons.vibration,
          disabledIcon: Icons.smartphone,
          enabledColor: Colors.lightGreenAccent,
          onPressed: _toggleHaptics,
        ),
        OutlinedButton.icon(
          key: const Key('btn_home_controls_sheet'),
          onPressed: _openControlsAndBackupSheet,
          icon: const Icon(Icons.sports_esports_outlined,
              size: 15, color: Colors.lightBlueAccent),
          style: OutlinedButton.styleFrom(
            side: BorderSide(color: Colors.lightBlueAccent.withOpacity(0.55)),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          ),
          label: const Text(
            'Controles',
            style: TextStyle(
              color: Colors.lightBlueAccent,
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        OutlinedButton.icon(
          key: const Key('btn_home_acro_config'),
          onPressed: _openAcroSheet,
          icon: const Icon(Icons.tune, size: 15, color: Colors.amberAccent),
          style: OutlinedButton.styleFrom(
            side: BorderSide(color: Colors.amberAccent.withOpacity(0.55)),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          ),
          label: const Text(
            'Acro',
            style: TextStyle(
              color: Colors.amberAccent,
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCoinsBadge() {
    return InkWell(
      onTap: _openWorkshop,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        key: const Key('home_coins_badge'),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.amberAccent.withOpacity(0.14),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.amberAccent.withOpacity(0.55)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.monetization_on_rounded,
              color: Colors.amberAccent,
              size: 14,
            ),
            const SizedBox(width: 4),
            Text(
              '🪙 ${_records.coinsLabel}',
              style: const TextStyle(
                color: Colors.amberAccent,
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _headerToggleButton({
    required Key key,
    required String tooltip,
    required bool enabled,
    required IconData enabledIcon,
    required IconData disabledIcon,
    required Color enabledColor,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      key: key,
      tooltip: tooltip,
      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
      padding: const EdgeInsets.all(8),
      onPressed: onPressed,
      icon: Icon(
        enabled ? enabledIcon : disabledIcon,
        color: enabled ? enabledColor : Colors.white38,
        size: 19,
      ),
    );
  }

  Widget _buildTimeOfDayChips() {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.black38,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _lightPill(
            TimeOfDayPreset.day,
            Icons.wb_sunny,
            TimeOfDayPreset.day.labelPt,
          ),
          _lightPill(
            TimeOfDayPreset.sunset,
            Icons.wb_twilight,
            TimeOfDayPreset.sunset.labelPt,
          ),
          _lightPill(
            TimeOfDayPreset.night,
            Icons.nights_stay,
            TimeOfDayPreset.night.labelPt,
          ),
        ],
      ),
    );
  }

  Widget _lightPill(TimeOfDayPreset preset, IconData icon, String label) {
    final selected = _selectedTimeOfDay == preset;
    return GestureDetector(
      key: Key('home_light_${preset.name}'),
      onTap: () {
        setState(() => _selectedTimeOfDay = preset);
        _persistSessionPreferences();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: selected
              ? Colors.cyanAccent.withOpacity(0.22)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: 13, color: selected ? Colors.cyanAccent : Colors.white54),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.cyanAccent : Colors.white60,
                fontSize: 10.5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOnboardingBanner() {
    return Container(
      key: const Key('home_onboarding_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.cyanAccent.withOpacity(0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.cyanAccent.withOpacity(0.45)),
      ),
      child: Row(
        children: [
          const Icon(Icons.waving_hand_rounded,
              color: Colors.amberAccent, size: 16),
          const SizedBox(width: 6),
          const Expanded(
            child: Text(
              'Bem-vindo! Escolha modo, cenário e toque em INICIAR VOO. '
              'Os ajustes ficam em Controles.',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Colors.white70, fontSize: 9.5),
            ),
          ),
          const SizedBox(width: 4),
          Semantics(
            label: 'Concluir boas-vindas',
            button: true,
            child: TextButton(
              key: const Key('btn_onboarding_start'),
              onPressed: _completeOnboarding,
              style: TextButton.styleFrom(
                foregroundColor: Colors.cyanAccent,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                minimumSize: const Size(40, 32),
              ),
              child: const Text(
                'Entendi / Começar',
                style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModesColumn() {
    final modes = <_ModeOption>[
      (
        mode: SimulatorMode.freeFlight,
        title: 'Voo Livre',
        subtitle:
            'Exploração livre, pouso em prédios, RTH e treino sem relógio.',
        icon: Icons.flight,
        color: Colors.cyanAccent,
      ),
      (
        mode: SimulatorMode.gateRace,
        title: 'Corrida de Portais',
        subtitle: '10 portais cronometrados, Ghost do recorde e medalhas.',
        icon: Icons.flag,
        color: Colors.lightGreenAccent,
      ),
      (
        mode: SimulatorMode.timeAttack,
        title: 'Time Attack',
        subtitle:
            'Contra o relógio infinito: cada portal adiciona segundos extras.',
        icon: Icons.timer,
        color: Colors.orangeAccent,
      ),
      (
        mode: SimulatorMode.freestyle,
        title: 'Freestyle Acro',
        subtitle: '90s para Power Loops, Split-S, Gaps, Under Bridge e Flips.',
        icon: Icons.cyclone,
        color: Colors.purpleAccent,
      ),
      (
        mode: SimulatorMode.missions,
        title: 'Missões & Trabalho',
        subtitle: 'Rotas autônomas, inspeção, pouso em telhado e patrulha NFZ.',
        icon: Icons.assignment_turned_in,
        color: Colors.tealAccent,
      ),
      (
        mode: SimulatorMode.training,
        title: 'Escola de Voo',
        subtitle:
            '5 exercícios guiados: Hover, Curva, Portal, Flip Acro e Telhado.',
        icon: Icons.school_rounded,
        color: Colors.lightBlueAccent,
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'MODO DE JOGO',
            style: TextStyle(
              color: Colors.cyanAccent,
              fontSize: 10.5,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!_hasCompletedOnboarding) ...[
                    _buildOnboardingBanner(),
                    const SizedBox(height: 5),
                  ],
                  for (var i = 0; i < modes.length; i++) ...[
                    if (i > 0) const SizedBox(height: 5),
                    _buildModeTile(modes[i]),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModeTile(_ModeOption item) {
    final selected = _selectedMode == item.mode;
    return InkWell(
      key: Key('mode_${item.mode.name}'),
      onTap: () => _selectMode(item.mode),
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? item.color.withOpacity(0.16)
              : Colors.black.withOpacity(0.28),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? item.color : Colors.white12,
            width: selected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Icon(
              item.icon,
              color: selected ? item.color : Colors.white54,
              size: 18,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    item.title,
                    style: TextStyle(
                      color: selected ? item.color : Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    item.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 9.5,
                    ),
                  ),
                ],
              ),
            ),
            if (selected) Icon(Icons.check_circle, color: item.color, size: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildSetupColumn() {
    final radioState = _records.workshopState.radioState;
    final radio = RadioCatalog.byId(radioState.selectedRadioId) ??
        RadioCatalog.defaultRadios.first;
    final radioRange = radioState.effectiveRangeFor(radio.id);
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text(
                        'CENÁRIO',
                        style: TextStyle(
                          color: Colors.cyanAccent,
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.0,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(child: _buildMapFilterChips()),
                    ],
                  ),
                  const SizedBox(height: 5),
                  _buildMapSelector(),
                  const SizedBox(height: 7),
                  const Text(
                    'DRONE & MODO DE CONTROLE',
                    style: TextStyle(
                      color: Colors.cyanAccent,
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 4),
                  InkWell(
                    key: const Key('btn_setup_workshop_shortcut'),
                    onTap: _openWorkshop,
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.amberAccent.withOpacity(0.10),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: Colors.amberAccent.withOpacity(0.45),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.build_rounded,
                            size: 14,
                            color: Colors.amberAccent,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _selectedModel.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.settings_input_antenna_rounded,
                                      size: 10,
                                      color: Colors.cyanAccent,
                                    ),
                                    const SizedBox(width: 3),
                                    Expanded(
                                      child: Text(
                                        '${radio.name} · ${radioRange.round()}m',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.cyanAccent,
                                          fontSize: 9,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'OFICINA &',
                                style: TextStyle(
                                  color: Colors.amberAccent,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                'GARAGEM 3D',
                                style: TextStyle(
                                  color: Colors.amberAccent,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: DroneProfile.all.map((p) {
                      final selected = _selectedProfile.type == p.type;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: _buildProfileChip(p, selected),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      _buildControlModeChip(
                          FlightControlMode.stabilized, 'NORMAL', 'Auto-nível'),
                      const SizedBox(width: 6),
                      _buildControlModeChip(
                          FlightControlMode.sport, 'SPORT', 'Rápido 45°'),
                      const SizedBox(width: 6),
                      _buildControlModeChip(
                          FlightControlMode.acro, 'ACRO', 'FPV Livre'),
                      const SizedBox(width: 8),
                      if (_selectedMode == SimulatorMode.gateRace)
                        FilterChip(
                          label: const Text('Ghost',
                              style: TextStyle(fontSize: 10.5)),
                          selected: _ghostEnabled,
                          selectedColor: Colors.cyanAccent.withOpacity(0.22),
                          onSelected: (v) => setState(() => _ghostEnabled = v),
                        ),
                    ],
                  ),
                  if (_selectedMode == SimulatorMode.gateRace ||
                      _selectedMode == SimulatorMode.timeAttack) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _variantChip(
                          key: const Key('course_dir_standard'),
                          label: 'Padrão',
                          selected:
                              _selectedDirection == CourseDirection.standard,
                          color: Colors.cyanAccent,
                          onTap: () =>
                              _selectDirection(CourseDirection.standard),
                        ),
                        _variantChip(
                          key: const Key('course_dir_reverse'),
                          label: 'Reversa',
                          selected:
                              _selectedDirection == CourseDirection.reverse,
                          color: Colors.cyanAccent,
                          onTap: () =>
                              _selectDirection(CourseDirection.reverse),
                        ),
                        _variantChip(
                          key: const Key('course_diff_easy'),
                          label: 'Fácil',
                          selected:
                              _selectedDifficulty == CourseDifficulty.easy,
                          color: Colors.greenAccent,
                          onTap: () => _selectDifficulty(CourseDifficulty.easy),
                        ),
                        _variantChip(
                          key: const Key('course_diff_medium'),
                          label: 'Médio',
                          selected:
                              _selectedDifficulty == CourseDifficulty.medium,
                          color: Colors.amberAccent,
                          onTap: () =>
                              _selectDifficulty(CourseDifficulty.medium),
                        ),
                        _variantChip(
                          key: const Key('course_diff_pro'),
                          label: 'Pro',
                          selected: _selectedDifficulty == CourseDifficulty.pro,
                          color: Colors.redAccent,
                          onTap: () => _selectDifficulty(CourseDifficulty.pro),
                        ),
                      ],
                    ),
                  ],
                  if (_selectedMode == SimulatorMode.missions) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'MISSÕES DISPONÍVEIS',
                            style: TextStyle(
                              color: Colors.tealAccent,
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                        Text(
                          '📡 ${_activeRadio.name} · '
                          '${_activeRadioRange.round()}m',
                          style: const TextStyle(
                            color: Colors.cyanAccent,
                            fontSize: 8.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    for (final mission in AerialMission.forMap(_selectedMap))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: _buildHomeMissionCard(mission),
                      ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Semantics(
            label: 'Iniciar voo no cenário selecionado',
            button: true,
            enabled: !_isStartingFlight,
            child: SizedBox(
              height: 44,
              child: ElevatedButton.icon(
                key: const Key('btn_start_simulator'),
                onPressed: _isStartingFlight ? null : _startFlight,
                icon: _isStartingFlight
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            Color(0xFF081018),
                          ),
                        ),
                      )
                    : const Icon(Icons.play_arrow_rounded, size: 22),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.cyanAccent,
                  foregroundColor: const Color(0xFF081018),
                  disabledBackgroundColor: Colors.cyanAccent.withOpacity(0.55),
                  disabledForegroundColor: const Color(0xFF081018),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                label: Text(
                  _isStartingFlight
                      ? 'ABRINDO VOO...'
                      : 'INICIAR VOO · ${_selectedMap.name.toUpperCase()}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHomeMissionCard(AerialMission mission) {
    final assessment = _assessMission(mission);
    final selected = _selectedMissionId == mission.id;
    final done = _records
        .recordFor(_selectedMap.id)
        .completedMissions
        .contains(mission.id);
    final eligible = !_requiresRadioGate(mission) || assessment.isEligible;
    final reward = CoinRewardCalculator.forMission(
      isFirstCompletion: !done,
      kind: mission.kind,
      tier: mission.tier,
      cargoMassKg: mission.cargoMassKg,
    );
    final borderColor = eligible
        ? (selected ? Colors.tealAccent : Colors.white12)
        : Colors.redAccent.withOpacity(0.75);

    void selectMission() {
      if (!eligible) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(assessment.statusReason),
            backgroundColor: Colors.redAccent.shade700,
            duration: const Duration(seconds: 3),
          ),
        );
        return;
      }
      setState(() => _selectedMissionId = mission.id);
    }

    return Opacity(
      opacity: eligible ? 1.0 : 0.66,
      child: InkWell(
        key: Key('home_mission_${mission.id}'),
        onTap: selectMission,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? Colors.tealAccent.withOpacity(0.13)
                : Colors.black.withOpacity(0.24),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: borderColor,
              width: selected || !eligible ? 1.3 : 0.9,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_missionKindLabel(mission.kind)} · ${mission.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: selected ? Colors.tealAccent : Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (done)
                    const Icon(Icons.check_circle,
                        size: 13, color: Colors.greenAccent),
                  if (!eligible) ...[
                    const SizedBox(width: 3),
                    const Icon(Icons.lock, size: 13, color: Colors.redAccent),
                  ],
                ],
              ),
              const SizedBox(height: 3),
              Wrap(
                spacing: 7,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${assessment.maxCheckpointDistanceM.round()}m',
                    style: const TextStyle(
                      color: Colors.greenAccent,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '🪙 ~$reward',
                    style: const TextStyle(
                      color: Colors.amberAccent,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    eligible
                        ? '📶 ${assessment.currentRadioRangeM.round()}m'
                        : '🔒 Requer rádio ≥ '
                            '${assessment.requiredRadioRangeM.round()}m · '
                            'Atual: ${assessment.currentRadioRangeM.round()}m',
                    style: TextStyle(
                      color: eligible ? Colors.cyanAccent : Colors.redAccent,
                      fontSize: 8.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              if (!eligible) ...[
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        assessment.statusReason,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 8.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    SizedBox(
                      height: 24,
                      child: OutlinedButton(
                        key: Key('home_mission_improve_${mission.id}'),
                        onPressed: _openWorkshop,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.amberAccent,
                          side: BorderSide(
                            color: Colors.amberAccent.withOpacity(0.75),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          minimumSize: const Size(0, 24),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(
                          'MELHORAR RÁDIO',
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _variantChip({
    required Key key,
    required String label,
    required bool selected,
    required Color color,
    required VoidCallback onTap,
  }) {
    return ChoiceChip(
      key: key,
      label: Text(label, style: const TextStyle(fontSize: 10)),
      selected: selected,
      selectedColor: color.withOpacity(0.24),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      onSelected: (_) => onTap(),
    );
  }

  Widget _buildMapFilterChips() {
    final filters = <(String, MapCategory?)>[
      ('Todos', null),
      ('Voo Livre', MapCategory.freeFlight),
      ('FPV', MapCategory.fpv),
      ('Missões', MapCategory.missions),
    ];
    return Wrap(
      spacing: 5,
      runSpacing: 4,
      children: filters.map((entry) {
        final selected = _mapFilter == entry.$2;
        final label = entry.$1;
        final category = entry.$2;
        return ChoiceChip(
          key: Key('home_map_filter_${category?.name ?? 'all'}'),
          label: Text(label, style: const TextStyle(fontSize: 9.5)),
          selected: selected,
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          selectedColor: Colors.cyanAccent.withOpacity(0.24),
          onSelected: (_) => setState(() => _mapFilter = category),
        );
      }).toList(),
    );
  }

  Widget _buildMapSelector() {
    final maps = FlightMap.availableMaps.where((map) {
      final category = _mapFilter;
      if (category == null) return true;
      return map.recommendedModes.contains(category);
    }).toList();
    if (maps.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Text(
          'Nenhum mapa para este foco.',
          style: TextStyle(color: Colors.white54, fontSize: 10.5),
        ),
      );
    }
    return SizedBox(
      height: 112,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < maps.length; i++)
              Padding(
                padding: EdgeInsets.only(right: i == maps.length - 1 ? 0 : 6),
                child: _buildMapCard(
                  maps[i],
                  _records.recordFor(maps[i].id),
                  _selectedMap.id == maps[i].id,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _mapFocusTag(MapCategory category) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: Colors.cyanAccent.withOpacity(0.10),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.cyanAccent.withOpacity(0.28)),
      ),
      child: Text(
        _mapCategoryLabel(category),
        style: const TextStyle(
          color: Colors.cyanAccent,
          fontSize: 8,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildMapCard(FlightMap map, MapRecord rec, bool selected) {
    String recordText;
    MedalTier medal = MedalTier.none;
    switch (_selectedMode) {
      case SimulatorMode.gateRace:
        final profileBest = rec.bestTimeForProfile(_selectedProfile.type.name);
        medal = rec.medalForProfile(_selectedProfile.type.name);
        recordText = profileBest != null
            ? 'Melhor: ${GameHudOverlay.formatTime(profileBest)}'
            : 'Sem recorde';
        break;
      case SimulatorMode.timeAttack:
        recordText = rec.bestTimeAttackGates > 0
            ? 'Portais: ${rec.bestTimeAttackGates}'
            : 'Sem recorde';
        break;
      case SimulatorMode.freestyle:
        if (rec.freestyleChallengeCompleted) {
          medal = MedalTier.gold;
        }
        recordText = rec.bestFreestyleScore > 0
            ? '${rec.bestFreestyleScore.round()} pts'
            : 'Sem recorde';
        break;
      case SimulatorMode.missions:
        final totalMissions = AerialMission.forMap(map).length;
        recordText = '${rec.completedMissions.length}/$totalMissions missões';
        break;
      case SimulatorMode.training:
        recordText = 'Escola de voo';
        break;
      case SimulatorMode.freeFlight:
        recordText = 'Raio ${map.radiusMeters.round()}m';
        break;
    }

    return SizedBox(
      width: 122,
      child: InkWell(
        key: Key('home_map_${map.id}'),
        onTap: () => _selectMap(map),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: selected
                ? Colors.cyanAccent.withOpacity(0.16)
                : Colors.black.withOpacity(0.30),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? Colors.cyanAccent : Colors.white12,
              width: selected ? 1.5 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      map.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: selected ? Colors.cyanAccent : Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (!_records.isMapUnlockedInCampaign(map.id))
                    const Padding(
                      padding: EdgeInsets.only(right: 3),
                      child: Icon(
                        Icons.lock_outline_rounded,
                        size: 11,
                        color: Colors.amberAccent,
                      ),
                    ),
                  _medalBadge(medal),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                map.badgeText.isEmpty ? map.name : map.badgeText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.amberAccent,
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Wrap(
                spacing: 3,
                runSpacing: 2,
                children: map.recommendedModes.map(_mapFocusTag).toList(),
              ),
              const SizedBox(height: 3),
              Text(
                recordText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white54, fontSize: 8.5),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _medalBadge(MedalTier medal) {
    switch (medal) {
      case MedalTier.gold:
        return const Icon(Icons.emoji_events,
            color: Colors.amberAccent, size: 15);
      case MedalTier.silver:
        return const Icon(Icons.emoji_events,
            color: Color(0xFFD0D8E0), size: 15);
      case MedalTier.bronze:
        return const Icon(Icons.emoji_events,
            color: Color(0xFFCD7F32), size: 15);
      case MedalTier.none:
        return const SizedBox.shrink();
    }
  }

  Widget _buildProfileChip(DroneProfile profile, bool selected) {
    return InkWell(
      key: Key('profile_${profile.type.name}'),
      onTap: () {
        final candidate = WorkshopCatalog.defaultForProfile(profile.type);
        if (!_records.workshopState.isUnlocked(candidate)) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Perfil ${profile.name} bloqueado. Desbloqueie '
                '"${candidate.name}" na Oficina & Garagem para voar.',
              ),
              backgroundColor: Colors.amber.shade800,
              duration: const Duration(seconds: 3),
              action: SnackBarAction(
                label: 'OFICINA',
                textColor: Colors.amberAccent,
                onPressed: _openWorkshop,
              ),
            ),
          );
          return;
        }
        setState(() {
          _selectedProfile = profile;
          _selectedModel = candidate;
        });
        _records.selectDroneModel(candidate.id);
      },
      borderRadius: BorderRadius.circular(9),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? Colors.orangeAccent.withOpacity(0.16)
              : Colors.black.withOpacity(0.28),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: selected ? Colors.orangeAccent : Colors.white12,
            width: selected ? 1.4 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              profile.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? Colors.orangeAccent : Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              '${profile.maxSpeedKmh.round()} km/h · ${profile.batteryMinutes}m',
              style: const TextStyle(color: Colors.white54, fontSize: 9.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildControlModeChip(
      FlightControlMode mode, String title, String sub) {
    final selected = _selectedFlightMode == mode;
    return Expanded(
      child: InkWell(
        key: Key('ctrl_${mode.name}'),
        onTap: () => setState(() => _selectedFlightMode = mode),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          decoration: BoxDecoration(
            color: selected
                ? Colors.amberAccent.withOpacity(0.18)
                : Colors.black.withOpacity(0.26),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? Colors.amberAccent : Colors.white12,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: selected ? Colors.amberAccent : Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                sub,
                style: const TextStyle(color: Colors.white54, fontSize: 8.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'dart:convert';

import 'package:drone_simulator/services/backup_service.dart';
import 'package:drone_simulator/services/feedback_service.dart';
import 'package:drone_simulator/services/gamepad_service.dart';
import 'package:drone_simulator/services/records_repository.dart';
import 'package:drone_simulator/simulation/simulator_controller.dart';
import 'package:drone_simulator/widgets/blackbox_chart_widget.dart';
import 'package:drone_simulator/widgets/pause_menu_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _RecordingSimulatorController extends SimulatorController {
  double lastThrottle = 0.0;
  double lastYaw = 0.0;
  double lastPitch = 0.0;
  double lastRoll = 0.0;

  _RecordingSimulatorController()
      : super(records: RecordsRepository(store: InMemoryKeyValueStore()));

  @override
  void setManualInput({
    double throttle = 0.0,
    double yaw = 0.0,
    double pitch = 0.0,
    double roll = 0.0,
  }) {
    lastThrottle = throttle;
    lastYaw = yaw;
    lastPitch = pitch;
    lastRoll = roll;
    super.setManualInput(
      throttle: throttle,
      yaw: yaw,
      pitch: pitch,
      roll: roll,
    );
  }
}

void main() {
  group('1. RecordsRepository (ControlSettings, variantes e backup)', () {
    test('persiste e restaura ControlSettings via loadAll', () async {
      final store = InMemoryKeyValueStore();
      final repo1 = RecordsRepository(store: store);
      expect(repo1.hasSavedControlSettings, isFalse);

      const custom = ControlSettings(
        stickMode: StickMode.mode1,
        joystickSizeScale: 1.25,
        joystickOpacity: 0.65,
        deadzone: 0.14,
        invertPitch: true,
        audioMixer: AudioMixerSettings(
          motorsVolume: 0.7,
          effectsVolume: 0.8,
          ambientVolume: 0.3,
        ),
        visualEffects: VisualEffectsSettings(
          fpvLensEffect: false,
          trailsEnabled: true,
          windParticlesEnabled: false,
        ),
        gamepadCalibrationOffsets: {'lx': 0.04, 'ry': -0.02},
        gamepadButtonOverrides: {'rth': 'BTN_Y'},
      );

      await repo1.saveControlSettings(custom);
      expect(repo1.hasSavedControlSettings, isTrue);

      final repo2 = RecordsRepository(store: store);
      await repo2.loadAll();
      expect(repo2.hasSavedControlSettings, isTrue);
      expect(repo2.controlSettings, custom);
    });

    test('isola recordes, medalhas e ghosts por dificuldade+sentido com retrocompatibilidade', () async {
      final store = InMemoryKeyValueStore();

      // Simula JSON legado salvo antes do Bloco 6 (apenas chave simples profileId).
      final legacyRecord = {
        'city': {
          'mapId': 'city',
          'bestRaceTimeSec': 40.0,
          'bestTimesByProfile': {'fpvRacer': 40.0},
          'ghostFramesByProfile': {
            'fpvRacer': [
              [0.0, 0.0, 0.0, 5.0, 0.0, 0.0, 0.0],
              [1.0, 10.0, 20.0, 8.0, 0.0, 0.0, 0.5],
            ],
          },
        },
      };
      await store.setString(
        RecordsRepository.storageKey,
        jsonEncode(legacyRecord),
      );

      final repo = RecordsRepository(store: store);
      await repo.loadAll();

      final loaded = repo.recordFor('city');
      // Retrocompatibilidade: default (medium + standard) faz fallback para 'fpvRacer'.
      expect(loaded.bestTimeForProfile('fpvRacer'), 40.0);
      expect(loaded.medalForProfile('fpvRacer'), MedalTier.gold);
      expect(loaded.ghostTrajectoryForProfile('fpvRacer').frames.length, 2);

      // Outra variação (pro + reverse) começa vazia.
      expect(
        loaded.bestTimeForProfile(
          'fpvRacer',
          difficulty: CourseDifficulty.pro,
          direction: CourseDirection.reverse,
        ),
        isNull,
      );
      expect(
        loaded
            .ghostTrajectoryForProfile(
              'fpvRacer',
              difficulty: CourseDifficulty.pro,
              direction: CourseDirection.reverse,
            )
            .isEmpty,
        isTrue,
      );

      // Salva recorde em pro + reverse sem sobrescrever medium + standard.
      const proFrames = [
        GhostFrame(t: 0, x: 1, y: 2, z: 3, pitchRad: 0, rollRad: 0, yawRad: 0),
        GhostFrame(t: 2, x: 5, y: 6, z: 7, pitchRad: 0, rollRad: 0, yawRad: 1),
      ];
      final res = await repo.saveRaceResult(
        mapId: 'city',
        profileId: 'fpvRacer',
        elapsedSeconds: 52.0,
        score: 2500,
        bestCombo: 4,
        ghostFrames: proFrames,
        difficulty: CourseDifficulty.pro,
        direction: CourseDirection.reverse,
      );
      expect(res.isNewRecord, isTrue);

      final updated = repo.recordFor('city');
      expect(updated.bestTimeForProfile('fpvRacer'), 40.0);
      expect(
        updated.bestTimeForProfile(
          'fpvRacer',
          difficulty: CourseDifficulty.pro,
          direction: CourseDirection.reverse,
        ),
        52.0,
      );
      expect(
        updated.medalForProfile(
          'fpvRacer',
          difficulty: CourseDifficulty.pro,
          direction: CourseDirection.reverse,
        ),
        MedalTier.silver,
      );
      expect(
        updated
            .ghostTrajectoryForProfile(
              'fpvRacer',
              difficulty: CourseDifficulty.pro,
              direction: CourseDirection.reverse,
            )
            .frames
            .length,
        2,
      );
    });

    test('exportBackupJson e importBackupJson restauram todo o estado e rejeitam inválido', () async {
      final sourceStore = InMemoryKeyValueStore();
      final sourceRepo = RecordsRepository(store: sourceStore);

      await sourceRepo.saveRaceResult(
        mapId: 'canyon',
        profileId: 'mini249g',
        elapsedSeconds: 39.5,
        score: 3100,
        bestCombo: 5,
        difficulty: CourseDifficulty.easy,
        direction: CourseDirection.reverse,
        ghostFrames: const [
          GhostFrame(t: 0, x: 0, y: 0, z: 5, pitchRad: 0, rollRad: 0, yawRad: 0),
        ],
      );
      await sourceRepo.saveAcroSettings(
        const AcroSettings(expo: 0.62, fpvUptiltDeg: 18.0),
      );
      await sourceRepo.saveDroneTuning(
        const DroneTuning(ledColorHex: '#ff7a00', cameraFovDeg: 82.0),
      );
      await sourceRepo.saveControlSettings(
        const ControlSettings(stickMode: StickMode.mode3, deadzone: 0.11),
      );

      final exported = sourceRepo.exportBackupJson();

      final targetStore = InMemoryKeyValueStore();
      final targetRepo = RecordsRepository(store: targetStore);
      await targetRepo.importBackupJson(exported);

      expect(
        targetRepo.recordFor('canyon').bestTimeForProfile(
              'mini249g',
              difficulty: CourseDifficulty.easy,
              direction: CourseDirection.reverse,
            ),
        39.5,
      );
      expect(targetRepo.acroSettings.expo, 0.62);
      expect(targetRepo.droneTuning.ledColorHex, '#ff7a00');
      expect(targetRepo.controlSettings.stickMode, StickMode.mode3);

      // Reinstanciando no mesmo store confirma que foi persistido.
      final reloaded = RecordsRepository(store: targetStore);
      await reloaded.loadAll();
      expect(reloaded.controlSettings.deadzone, 0.11);
      expect(reloaded.droneTuning.cameraFovDeg, 82.0);

      // Backup inválido lança FormatException sem apagar dados existentes.
      await expectLater(
        () => targetRepo.importBackupJson('{"schemaVersion": 999}'),
        throwsFormatException,
      );
      expect(targetRepo.controlSettings.stickMode, StickMode.mode3);
    });

    test('persiste o PilotProgress da campanha e o inclui no backup', () async {
      final store = InMemoryKeyValueStore();
      final repo = RecordsRepository(store: store);
      await repo.loadAll();

      await repo.recordCampaignMissionResult(
        missionId: 'circuit_4gates',
        stars: 3,
        xpEarned: 40,
        newlyUnlockedIds: const ['cine_whoop'],
        grantedItemIds: const ['prop_2blade_eco'],
      );

      expect(repo.pilotProgress.starsForMission('circuit_4gates'), 3);
      expect(repo.pilotProgress.isMissionCompleted('circuit_4gates'), isTrue);
      expect(repo.pilotProgress.xp, 40);
      expect(repo.pilotProgress.unlockedContentIds, contains('cine_whoop'));
      // Itens liberados pela campanha passam a pertencer ao piloto.
      expect(repo.workshopState.isOwned('cine_whoop'), isTrue);
      expect(repo.workshopState.isPartOwned('prop_2blade_eco'), isTrue);

      final reloaded = RecordsRepository(store: store);
      await reloaded.loadAll();
      expect(reloaded.pilotProgress.starsForMission('circuit_4gates'), 3);
      expect(reloaded.pilotProgress.xp, 40);

      final decoded = BackupService.decode(repo.exportBackupJson());
      expect(decoded.pilotProgress, isNotNull);
      expect(decoded.pilotProgress!['xp'], 40);
    });

    test('migra saves antigos (v1) com missões e conteúdo já comprado', () async {
      final store = InMemoryKeyValueStore();
      // Save legado: recordes com missão concluída e Oficina com compras.
      await store.setString(
        'drone_simulator_records_v1',
        jsonEncode({
          'distrito_urbano': {
            'mapId': 'distrito_urbano',
            'completedMissions': ['circuit_4gates'],
            'missionStars': {'circuit_4gates': 2},
          },
        }),
      );
      await store.setString(
        'drone_simulator_workshop_v1',
        jsonEncode({
          'coins': 500,
          'ownedDroneIds': ['cine_whoop'],
          'ownedPartIds': ['motor_eco_2004'],
          'radioState': {
            'ownedRadioIds': ['radio_sport_6ch'],
            'selectedRadioId': 'radio_sport_6ch',
            'upgradeLevelByRadioId': <String, int>{},
          },
        }),
      );

      final repo = RecordsRepository(store: store);
      await repo.loadAll();

      expect(repo.pilotProgress.starsForMission('circuit_4gates'), 2);
      expect(repo.pilotProgress.isMissionCompleted('circuit_4gates'), isTrue);
      expect(
        repo.pilotProgress.unlockedContentIds,
        containsAll(<String>[
          'cine_whoop',
          'motor_eco_2004',
          'radio_sport_6ch',
        ]),
      );

      // Conteúdo já comprado nunca fica bloqueado pela campanha.
      expect(repo.isDroneUnlockedInCampaign('cine_whoop'), isTrue);
      expect(repo.isPartUnlockedInCampaign('motor_eco_2004'), isTrue);
      expect(repo.isRadioUnlockedInCampaign('radio_sport_6ch'), isTrue);
      expect(repo.isMapUnlockedInCampaign('distrito_urbano'), isTrue);

      // A migração é persistida.
      final reloaded = RecordsRepository(store: store);
      await reloaded.loadAll();
      expect(reloaded.pilotProgress.starsForMission('circuit_4gates'), 2);
    });

    test('importa backup v1 legado reconstruindo o progresso da campanha',
        () async {
      final store = InMemoryKeyValueStore();
      final repo = RecordsRepository(store: store);
      await repo.loadAll();

      final legacyBackup = jsonEncode({
        'schemaVersion': 1,
        'exportedAt': '2026-11-29T21:00:00Z',
        'records': {
          'distrito_urbano': {
            'mapId': 'distrito_urbano',
            'completedMissions': ['perimeter_scan'],
            'missionStars': {'perimeter_scan': 1},
          },
        },
        'workshop': {
          'coins': 900,
          'ownedDroneIds': ['pro_cine'],
          'ownedPartIds': <String>[],
          'radioState': {
            'ownedRadioIds': ['radio_crossfire_900'],
            'selectedRadioId': 'radio_crossfire_900',
            'upgradeLevelByRadioId': <String, int>{},
          },
        },
      });

      await repo.importBackupJson(legacyBackup);

      expect(repo.pilotProgress.starsForMission('perimeter_scan'), 1);
      expect(repo.pilotProgress.isMissionCompleted('perimeter_scan'), isTrue);
      expect(repo.pilotProgress.unlockedContentIds, contains('pro_cine'));
      expect(repo.pilotProgress.unlockedContentIds,
          contains('radio_crossfire_900'));
      expect(repo.isDroneUnlockedInCampaign('pro_cine'), isTrue);
    });
  });

  group('2. FeedbackService (novos SimSoundKind e cooldown de lowBattery)', () {
    test('enfileira todos os novos SimSoundKind e aplica cooldown de 4s em lowBattery', () {
      var now = DateTime(2026, 11, 29, 12, 0, 0);
      final service = FeedbackService(clock: () => now);

      service.triggerEscArm();
      service.triggerCountdownTick(step: 3);
      service.triggerCountdownGo();
      service.triggerGateClean(2);
      service.triggerGateGraze(1);
      service.triggerWaterSplash(32.0);
      service.triggerLowBattery(batteryPercent: 14.0);
      // Chamada imediata dentro de 4s deve ser ignorada.
      now = now.add(const Duration(seconds: 2));
      service.triggerLowBattery(batteryPercent: 13.0);
      // Após 4s deve disparar novamente.
      now = now.add(const Duration(seconds: 3));
      service.triggerLowBattery(batteryPercent: 12.0);

      final drained = service.drainPendingSounds();
      expect(
        drained.map((e) => e.kind).toList(),
        [
          SimSoundKind.escArm,
          SimSoundKind.countdownTick,
          SimSoundKind.countdownGo,
          SimSoundKind.gateClean,
          SimSoundKind.gateGraze,
          SimSoundKind.waterSplash,
          SimSoundKind.lowBattery,
          SimSoundKind.lowBattery,
        ],
      );
      expect(drained.last.value, 12.0);
    });
  });

  group('3. GamepadInputBridge (conexão, calibração, modos e remapeamento)', () {
    test('detecta conexão, calibra centro, aplica deadzone/modo e captura botão', () {
      final controller = _RecordingSimulatorController();
      final bridge = GamepadInputBridge(controller: controller);

      var notifiedConnected = false;
      bridge.connectedListenable.addListener(() {
        notifiedConnected = bridge.connectedListenable.value;
      });

      expect(bridge.isConnected, isFalse);

      // Envia eixos com leve drift para calibrar centro.
      bridge.handleAxisEvent(
        leftX: 0.06,
        leftY: -0.05,
        rightX: 0.03,
        rightY: 0.04,
        deviceName: 'Xbox Wireless Controller',
      );
      expect(bridge.isConnected, isTrue);
      expect(notifiedConnected, isTrue);
      expect(bridge.connectedDeviceName, 'Xbox Wireless Controller');

      final offsets = bridge.captureCenterCalibration();
      expect(offsets['lx'], closeTo(0.06, 1e-6));
      expect(offsets['ly'], closeTo(-0.05, 1e-6));
      expect(offsets['rx'], closeTo(0.03, 1e-6));
      expect(offsets['ry'], closeTo(0.04, 1e-6));

      // Aplica ControlSettings com Modo 1, deadzone 0.15 e offsets calibrados.
      bridge.updateControlSettings(
        ControlSettings(
          stickMode: StickMode.mode1,
          deadzone: 0.15,
          gamepadCalibrationOffsets: offsets,
          gamepadButtonOverrides: const {'toggle_camera': 'BTN_LB'},
        ),
      );

      // Com os mesmos valores brutos do centro calibrado, a saída vira 0.
      bridge.handleAxisEvent(
        leftX: 0.06,
        leftY: -0.05,
        rightX: 0.03,
        rightY: 0.04,
      );
      expect(controller.lastThrottle, 0.0);
      expect(controller.lastYaw, 0.0);
      expect(controller.lastPitch, 0.0);
      expect(controller.lastRoll, 0.0);

      // No Modo 1: rightY -> throttle (-rightY), leftY -> pitch (-leftY).
      bridge.handleAxisEvent(
        leftX: 0.06,
        leftY: -0.85,
        rightX: 0.03,
        rightY: -0.96,
      );
      expect(controller.lastThrottle, greaterThan(0.8));
      expect(controller.lastPitch, greaterThan(0.7));

      // Captura de remapeamento de botão não dispara ação de voo.
      String? captured;
      final cameraBefore = controller.cameraMode;
      bridge.startButtonCapture('rth', (code) => captured = code);
      expect(bridge.isCapturingButton, isTrue);

      bridge.handleRawButtonEvent(
        buttonCode: 'BTN_LB',
        defaultAction: 'toggle_camera',
      );
      expect(captured, 'BTN_LB');
      expect(bridge.isCapturingButton, isFalse);
      expect(controller.cameraMode, cameraBefore);

      // Fora da captura, override 'BTN_LB' -> 'toggle_camera' executa a ação.
      bridge.handleRawButtonEvent(buttonCode: 'BTN_LB');
      expect(controller.cameraMode, isNot(cameraBefore));

      controller.dispose();
    });
  });

  group('4. BlackboxChartWidget & PauseMenuOverlay em 640x360', () {
    testWidgets('BlackboxChartWidget renderiza sem overflow em 640x360', (tester) async {
      tester.view.physicalSize = const Size(640, 360);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final samples = List<BlackboxSample>.generate(
        20,
        (i) => BlackboxSample(
          timeSec: i * 0.1,
          speedMs: 4.0 + i * 0.6,
          altitudeM: 5.0 + i * 0.8,
          throttle: 0.4 + (i % 5) * 0.1,
          batteryPercent: 100.0 - i * 0.4,
          voltageV: 16.8 - i * 0.02,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 340,
                child: BlackboxChartWidget(samples: samples),
              ),
            ),
          ),
        ),
      );

      expect(find.text('CAIXA PRETA'), findsOneWidget);
      expect(find.byType(CustomPaint), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('PauseMenuOverlay renderiza sem overflow em 640x360 e exige confirmação para reiniciar/sair', (tester) async {
      tester.view.physicalSize = const Size(640, 360);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      var resumed = 0;
      var openedSettings = 0;
      var restarted = 0;
      var exited = 0;
      WeatherPreset? selectedWeather;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                PauseMenuOverlay(
                  onResume: () => resumed++,
                  onOpenSettings: () => openedSettings++,
                  onRestart: () => restarted++,
                  onExitToHome: () => exited++,
                  audioMixer: const AudioMixerSettings(),
                  onAudioMixerChanged: (_) {},
                  fpvLensEffect: true,
                  onFpvLensChanged: (_) {},
                  weatherPreset: WeatherPreset.clear,
                  onWeatherPresetChanged: (p) => selectedWeather = p,
                ),
              ],
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('SIMULAÇÃO PAUSADA'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_pause_resume')));
      await tester.pump();
      expect(resumed, 1);

      await tester.tap(find.byKey(const Key('btn_pause_settings')));
      await tester.pump();
      expect(openedSettings, 1);

      // Reiniciar exige confirmação.
      await tester.tap(find.byKey(const Key('btn_pause_restart')));
      await tester.pump();
      expect(restarted, 0);
      expect(find.byKey(const Key('btn_confirm_restart')), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_cancel_confirmation')));
      await tester.pump();
      expect(restarted, 0);
      expect(find.byKey(const Key('pause_confirmation_banner')), findsNothing);

      await tester.tap(find.byKey(const Key('btn_pause_restart')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('btn_confirm_restart')));
      await tester.pump();
      expect(restarted, 1);

      // Sair exige confirmação.
      await tester.tap(find.byKey(const Key('btn_pause_exit')));
      await tester.pump();
      expect(exited, 0);
      expect(find.byKey(const Key('btn_confirm_exit')), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_confirm_exit')));
      await tester.pump();
      expect(exited, 1);

      // Seleção rápida de clima funciona inline.
      await tester.ensureVisible(find.text('Ventoso'));
      await tester.tap(find.text('Ventoso'));
      await tester.pump();
      expect(selectedWeather, WeatherPreset.windy);
      expect(tester.takeException(), isNull);
    });
  });
}

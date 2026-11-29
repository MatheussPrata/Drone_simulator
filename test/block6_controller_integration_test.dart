import 'package:drone_simulator/models/flight_map.dart';
import 'package:drone_simulator/services/feedback_service.dart';
import 'package:drone_simulator/services/records_repository.dart';
import 'package:drone_simulator/simulation/race_manager.dart';
import 'package:drone_simulator/simulation/simulator_controller.dart';
import 'package:drone_simulator/simulation/world_generator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  SimulatorController createController() {
    final repo = RecordsRepository(store: InMemoryKeyValueStore());
    final controller = SimulatorController(records: repo);
    addTearDown(controller.dispose);
    return controller;
  }

  group('Bloco 6 — Integração central no SimulatorController', () {
    test('CCD detecta colisão contra pilar em alta velocidade sem tunneling', () {
      final controller = createController();
      // Cânion tem pillar_0 em x = -180, y = -60, width = 7, depth = 7, height = 26.
      controller.selectTakeoffLocation(FlightMap.fpvArena);
      controller.armAndTakeoff();
      controller.setPosition(-186.0, -60.0, 12.0);
      controller.setManualInput(pitch: 0.1); // garante status flying

      // Aplica velocidade muito alta (+600 m/s em X) para atravessar o pilar de 7m num único frame dt=0.02s (+12m).
      controller.sixDof.applyExternalCollisionCorrection(
        correctedPosition: const Vec3(-186.0, -60.0, 12.0),
        correctedVelocity: const Vec3(600.0, 0.0, 0.0),
      );
      controller.update(0.02);

      // Sem CCD o drone terminaria em x ≈ -174 (atravessando o pilar); com CCD colide e dá crash!
      expect(controller.isCrashed, true);
      expect(controller.x, lessThan(-180.0));
    });

    test('Contato com WaterZone dispara splash, corta motores e limpa no reset', () {
      final controller = createController();
      controller.selectTakeoffLocation(FlightMap.fpvArena);
      expect(controller.waterZones, isNotEmpty);

      controller.armAndTakeoff();
      controller.feedback.drainPendingSounds(); // limpa escArm

      // Posiciona dentro do reservatório do Cânion (x=10, y=-250) bem na superfície da água.
      controller.setPosition(10.0, -250.0, 0.10);
      controller.update(0.016);

      expect(controller.isInWater, true);
      expect(controller.isCrashed, true);
      expect(controller.isArmed, false);
      final sounds = controller.feedback.drainPendingSounds();
      expect(sounds.any((s) => s.kind == SimSoundKind.waterSplash), true);

      controller.reset();
      expect(controller.isInWater, false);
    });

    test('respawnAtLastGate reposiciona no último portal passado e retoma corrida', () {
      final controller = createController();
      controller.setSimulatorMode(SimulatorMode.gateRace);
      controller.armAndTakeoff();

      final gate0 = controller.raceCourse!.gates[0];
      controller.setPosition(gate0.x, gate0.y, gate0.z);
      controller.update(0.016);
      expect(controller.raceManager!.lastPassedGateIndex, 0);

      // Simula queda violenta (crash) em 2 frames para popular previousVz e impactar o solo.
      controller.setPosition(gate0.x, gate0.y, 0.20);
      controller.sixDof.applyExternalCollisionCorrection(
        correctedPosition: Vec3(gate0.x, gate0.y, 0.20),
        correctedVelocity: const Vec3(0.0, 0.0, -10.0),
      );
      controller.update(0.016);
      controller.update(0.016);
      expect(controller.isCrashed, true);
      expect(controller.raceManager!.status, RaceStatus.failed);

      final ok = controller.respawnAtLastGate();
      expect(ok, true);
      expect(controller.isCrashed, false);
      expect(controller.isInWater, false);
      expect(controller.isArmed, true);
      expect(controller.status, SimulatorStatus.hovering);
      expect(controller.raceManager!.status, RaceStatus.racing);
      expect(controller.x, closeTo(gate0.x, 0.01));
      expect(controller.y, closeTo(gate0.y, 0.01));
    });

    test('Replay universal em Freestyle grava frames e replayMarkers', () {
      final controller = createController();
      controller.setSimulatorMode(SimulatorMode.freestyle);
      controller.setFlightMode(FlightControlMode.acro);
      controller.armAndTakeoff();
      controller.setPosition(0.0, 0.0, 25.0);

      // Grava trajetória por ~1.5s executando roll rápido para disparar manobra.
      for (var i = 0; i < 90; i++) {
        controller.setManualInput(throttle: 0.2, roll: 1.0);
        controller.update(0.016);
      }

      expect(controller.hasReplayAvailable, true);
      expect(controller.replayDurationSeconds, greaterThan(0.5));
      expect(controller.startReplay(), true);
      expect(controller.isReplaying, true);
      controller.stopReplay();
      expect(controller.isReplaying, false);
    });

    test('BlackboxRecorder registra amostras em voo e limpa no reset', () {
      final controller = createController();
      controller.armAndTakeoff();
      for (var i = 0; i < 30; i++) {
        controller.update(0.016);
      }

      expect(controller.blackboxRecorder.isEmpty, false);
      expect(controller.blackboxRecorder.samples.length, greaterThanOrEqualTo(3));

      controller.reset();
      expect(controller.blackboxRecorder.isEmpty, true);
    });

    test('WeatherProfile, bateria não linear, falhas realistas e ESC Arm funcionam', () {
      final controller = createController();
      controller.setWeatherPreset(WeatherPreset.storm);
      expect(controller.weatherProfile.preset, WeatherPreset.storm);
      expect(controller.windSpeedMps, greaterThan(5.0));

      controller.setWeatherProfile(
        WeatherProfile.forPreset(
          WeatherPreset.windy,
          realisticFailuresEnabled: true,
          gpsLossEnabled: true,
          criticalBatteryRthEnabled: true,
        ),
      );

      controller.armAndTakeoff();
      final armSounds = controller.feedback.drainPendingSounds();
      expect(armSounds.any((s) => s.kind == SimSoundKind.escArm), true);

      controller.setBattery(10.0);
      controller.update(0.016);
      expect(controller.batteryVoltageV, lessThan(3.5));
      expect(controller.effectivePowerScale, lessThan(0.95));
      expect(controller.isGpsLost, true);
      expect(controller.isCriticalBatteryFailsafe, true);
      expect(controller.movingObstaclesSnapshot, isNotEmpty);
      expect(
        controller.movingObstaclesSnapshot.length,
        WorldGenerator.generateFor(controller.activeMap)
            .where((o) => o.isMoving)
            .length,
      );
    });

    test('SimulatorMode.training atualiza e conclui exercícios na Escola de Voo', () {
      final controller = createController();
      controller.setSimulatorMode(SimulatorMode.training);
      expect(controller.isTrainingMode, true);
      expect(controller.trainingManager.currentIndex, 0);

      // Seleciona exercício gatePass (índice 2) e passa pelo alvo.
      controller.selectTrainingExercise(2);
      expect(controller.trainingManager.currentExercise.id,
          TrainingExerciseId.gatePass);
      final target = controller.trainingManager.currentExercise;

      controller.armAndTakeoff();
      controller.setPosition(target.targetX, target.targetY, target.targetZ);
      controller.update(0.016);

      expect(
        controller.trainingManager.completedIds
            .contains(TrainingExerciseId.gatePass),
        true,
      );

      controller.resetTraining();
      expect(controller.trainingManager.completedIds, isEmpty);
      expect(controller.trainingManager.currentIndex, 0);
    });
  });
}

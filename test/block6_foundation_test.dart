import 'package:flutter_test/flutter_test.dart';
import 'package:drone_simulator/services/feedback_service.dart';
import 'package:drone_simulator/services/records_repository.dart';
import 'package:drone_simulator/simulation/simulator_controller.dart';

SimulatorController _createController() {
  return SimulatorController(
    records: RecordsRepository(store: InMemoryKeyValueStore()),
  );
}

void main() {
  group('Bloco 6 — Relógio com acumulador (dt real)', () {
    test('Acumula frações de frame até completar um passo fixo', () {
      final controller = _createController();
      addTearDown(controller.dispose);
      controller.setSimulatorMode(SimulatorMode.gateRace);

      controller.stepSimulationForTest(0.01);
      expect(controller.raceElapsedSeconds, closeTo(0.0, 1e-9));
      expect(
        controller.accumulatedSimulationSeconds,
        closeTo(0.01, 1e-9),
      );

      controller.stepSimulationForTest(0.01);
      expect(
        controller.raceElapsedSeconds,
        closeTo(SimulatorController.simulationStepSeconds, 1e-9),
      );
      expect(
        controller.accumulatedSimulationSeconds,
        closeTo(0.02 - SimulatorController.simulationStepSeconds, 1e-9),
      );
    });

    test('Executa múltiplos subpassos fixos por tick', () {
      final controller = _createController();
      addTearDown(controller.dispose);
      controller.setSimulatorMode(SimulatorMode.gateRace);

      controller.stepSimulationForTest(0.05);

      expect(
        controller.raceElapsedSeconds,
        closeTo(3 * SimulatorController.simulationStepSeconds, 1e-9),
      );
      expect(controller.accumulatedSimulationSeconds, closeTo(0.0, 1e-9));
    });

    test('Faz clamp do delta real em maxFrameDeltaSeconds', () {
      final controller = _createController();
      addTearDown(controller.dispose);
      controller.setSimulatorMode(SimulatorMode.gateRace);

      controller.stepSimulationForTest(1.0);

      expect(
        controller.raceElapsedSeconds,
        closeTo(SimulatorController.maxFrameDeltaSeconds, 1e-9),
      );
      expect(
        controller.raceElapsedSeconds,
        lessThanOrEqualTo(SimulatorController.maxFrameDeltaSeconds + 1e-9),
      );
      expect(controller.accumulatedSimulationSeconds, closeTo(0.0, 1e-9));
    });

    test('Ignora deltas nulos ou negativos', () {
      final controller = _createController();
      addTearDown(controller.dispose);
      controller.setSimulatorMode(SimulatorMode.gateRace);

      controller.stepSimulationForTest(0.0);
      controller.stepSimulationForTest(-1.0);

      expect(controller.raceElapsedSeconds, 0.0);
      expect(controller.accumulatedSimulationSeconds, 0.0);
    });
  });

  group('Bloco 6 — Pausa real do núcleo', () {
    test('pause congela física, cronômetro e inputs; resume retoma', () {
      final controller = _createController();
      addTearDown(controller.dispose);
      controller.setSimulatorMode(SimulatorMode.gateRace);
      controller.armAndTakeoff();

      controller.stepSimulationForTest(0.05);
      final zBefore = controller.z;
      final elapsedBefore = controller.raceElapsedSeconds;

      controller.pause();
      expect(controller.isPaused, isTrue);

      controller.setManualInput(throttle: 1.0, pitch: 1.0, roll: 1.0);
      controller.stepSimulationForTest(1.0);

      expect(controller.z, zBefore);
      expect(controller.raceElapsedSeconds, elapsedBefore);
      expect(controller.accumulatedSimulationSeconds, 0.0);

      controller.resume();
      expect(controller.isPaused, isFalse);

      controller.stepSimulationForTest(0.1);
      expect(controller.z, greaterThan(zBefore));
      expect(controller.raceElapsedSeconds, greaterThan(elapsedBefore));
    });

    test('togglePause alterna pausado/retomado', () {
      final controller = _createController();
      addTearDown(controller.dispose);

      expect(controller.isPaused, isFalse);
      controller.togglePause();
      expect(controller.isPaused, isTrue);
      controller.togglePause();
      expect(controller.isPaused, isFalse);
    });

    test('Input manual aplicado durante a pausa é descartado', () {
      final controller = _createController();
      addTearDown(controller.dispose);

      controller.pause();
      controller.setManualInput(pitch: 1.0, roll: 1.0);
      controller.resume();

      controller.stepSimulationForTest(0.2);
      expect(controller.visualPitch, closeTo(0.0, 1e-6));
      expect(controller.visualRoll, closeTo(0.0, 1e-6));

      controller.setManualInput(pitch: 1.0, roll: 1.0);
      controller.stepSimulationForTest(0.2);
      expect(controller.visualPitch, lessThan(-5.0));
      expect(controller.visualRoll, greaterThan(5.0));
    });

    test('Replay congelado durante pause e retomado em resume', () {
      final controller = _createController();
      addTearDown(controller.dispose);
      controller.setSimulatorMode(SimulatorMode.timeAttack);

      // Encerra o Time Attack imediatamente para gerar frames de replay.
      controller.raceManager!.remainingSeconds = 0.01;
      controller.stepSimulationForTest(0.1);
      expect(controller.hasReplayAvailable, isTrue);

      expect(controller.startReplay(), isTrue);
      controller.seekReplay(0.0);
      final replayTimeBefore = controller.replayTimeSeconds;

      controller.pause();
      controller.stepSimulationForTest(1.0);
      expect(controller.replayTimeSeconds, replayTimeBefore);

      controller.resume();
      controller.stepSimulationForTest(0.1);
      expect(controller.replayTimeSeconds, greaterThan(replayTimeBefore));
    });

    test('Fila de áudio fica congelada durante a pausa', () {
      final feedback = FeedbackService();
      feedback.triggerGatePassed(2);
      expect(feedback.drainPendingSounds(), isNotEmpty);

      feedback.triggerGatePassed(3);
      feedback.paused = true;
      expect(feedback.drainPendingSounds(), isEmpty);

      feedback.paused = false;
      final drained = feedback.drainPendingSounds();
      expect(drained, hasLength(1));
      expect(drained.single.kind, SimSoundKind.gate);
    });
  });
}

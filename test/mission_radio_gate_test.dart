import 'package:flutter_test/flutter_test.dart';
import 'package:drone_simulator/models/flight_map.dart';
import 'package:drone_simulator/models/radio.dart';
import 'package:drone_simulator/models/world_obstacle.dart';
import 'package:drone_simulator/services/records_repository.dart';
import 'package:drone_simulator/simulation/game_mode_session.dart';
import 'package:drone_simulator/simulation/mission_radio_evaluator.dart';
import 'package:drone_simulator/simulation/simulator_controller.dart';
import 'package:drone_simulator/simulation/world_generator.dart';

RadioModel _customRadio({
  required String id,
  required double rangeM,
  required double penetration,
}) {
  return RadioModel(
    id: id,
    name: id,
    subtitle: '',
    tier: 1,
    priceCoins: 0,
    baseRangeM: rangeM,
    rangeStepM: 0,
    maxUpgradeLevel: 1,
    upgradeBaseCost: 0,
    upgradeCostStep: 0,
    obstaclePenetration: penetration,
    latencyFactor: 1.0,
    antennaStyle: RadioAntennaStyle.stubby,
    bodyColorHex: 0xFF000000,
    accentColorHex: 0xFFFFFFFF,
  );
}

AerialMission _singlePointMission(double x, double y, double z) {
  return AerialMission(
    id: 'synthetic_radio_mission',
    mapId: 'synthetic',
    name: 'Sintética',
    description: 'Missão de teste de rádio',
    kind: MissionKind.cargoDelivery,
    checkpoints: [
      MissionCheckpoint(index: 0, label: 'Alvo', x: x, y: y, z: z),
    ],
  );
}

AerialMission _missionWithId(String id, double x, double y, double z) {
  return AerialMission(
    id: id,
    mapId: 'synthetic',
    name: id,
    description: 'Missão sintética para teste de elegibilidade',
    kind: MissionKind.cargoDelivery,
    checkpoints: [
      MissionCheckpoint(index: 0, label: 'Alvo', x: x, y: y, z: z),
    ],
  );
}

void main() {
  setUp(RadioCatalog.resetToDefaults);
  tearDown(RadioCatalog.resetToDefaults);

  final starter = RadioCatalog.byId('radio_starter_4ch')!;
  final crossfire = RadioCatalog.byId('radio_crossfire_900')!;
  final master = RadioCatalog.byId('radio_master_elrs')!;

  group('MissionRadioEvaluator — alcance e penalidade', () {
    test(
        'entrega curta tier 1 é elegível com Starter 4CH nível 1 em todos os mapas',
        () {
      for (final map in FlightMap.availableMaps) {
        final obstacles = WorldGenerator.generateFor(map);
        final missions = AerialMission.forMap(map);
        final shortCargo = missions
            .where((m) => m.kind == MissionKind.cargoDelivery && m.tier == 1)
            .toList();
        expect(shortCargo, isNotEmpty,
            reason: '${map.id} deve ter ao menos uma entrega curta');

        final mission = shortCargo.first;
        expect(mission.maxDistanceFromHomeM, lessThanOrEqualTo(82.0),
            reason: '${map.id}/${mission.id} deve ficar a até 82m do Home');

        final assessment = MissionRadioEvaluator.evaluate(
          mission: mission,
          radio: starter,
          radioLevel: 1,
          obstacles: obstacles,
        );
        expect(assessment.isEligible, isTrue,
            reason: '${map.id}/${mission.id}: '
                '${assessment.statusReason}');
        expect(assessment.outOfRangeCheckpointIndices, isEmpty);
        expect(assessment.worstPointSignalPercent, greaterThanOrEqualTo(0.0));
        expect(assessment.worstPointSignalPercent, lessThanOrEqualTo(100.0));
      }
    });

    test('penetração de obstáculos reduz o alcance efetivo', () {
      final mission = _singlePointMission(100.0, 0.0, 10.0);
      const obstacle = WorldObstacle(
        id: 'blocker',
        type: ObstacleType.building,
        x: 50.0,
        y: 0.0,
        width: 24.0,
        depth: 24.0,
        height: 30.0,
      );
      final lowPenetration = _customRadio(
        id: 'low_pen',
        rangeM: 120.0,
        penetration: 0.0,
      );
      final highPenetration = _customRadio(
        id: 'high_pen',
        rangeM: 120.0,
        penetration: 1.0,
      );

      final low = MissionRadioEvaluator.evaluate(
        mission: mission,
        radio: lowPenetration,
        radioLevel: 1,
        obstacles: const [obstacle],
      );
      final high = MissionRadioEvaluator.evaluate(
        mission: mission,
        radio: highPenetration,
        radioLevel: 1,
        obstacles: const [obstacle],
      );

      expect(low.isEligible, isFalse);
      expect(high.isEligible, isTrue);
      expect(low.requiredRadioRangeM, greaterThan(high.requiredRadioRangeM));
      expect(low.outOfRangeCheckpointIndices, contains(0));
    });

    test('obstáculo suspenso (baseHeight) acima da linha não bloqueia a LOS',
        () {
      final mission = _singlePointMission(100.0, 0.0, 10.0);
      const suspended = WorldObstacle(
        id: 'bridge',
        type: ObstacleType.bridgeDeck,
        x: 50.0,
        y: 0.0,
        width: 24.0,
        depth: 24.0,
        height: 70.0,
        baseHeight: 40.0,
      );
      final radio = _customRadio(
        id: 'range_120',
        rangeM: 120.0,
        penetration: 0.0,
      );
      final assessment = MissionRadioEvaluator.evaluate(
        mission: mission,
        radio: radio,
        radioLevel: 1,
        obstacles: const [suspended],
      );
      // A LOS passa por baixo da ponte: sem penalidade, alcance suficiente.
      expect(assessment.isEligible, isTrue);
    });

    test('upgrade do próprio Starter 4CH desbloqueia alvo médio', () {
      final mission = _singlePointMission(100.0, 0.0, 10.0);
      final level1 = MissionRadioEvaluator.evaluate(
        mission: mission,
        radio: starter,
        radioLevel: 1,
        obstacles: const [],
      );
      final level2 = MissionRadioEvaluator.evaluate(
        mission: mission,
        radio: starter,
        radioLevel: 2,
        obstacles: const [],
      );

      expect(level1.isEligible, isFalse);
      expect(level1.recommendedRadioId, starter.id);
      expect(level1.statusReason, contains('Requer alcance'));
      expect(level1.statusReason, contains('atual'));
      expect(level2.isEligible, isTrue);
      expect(level2.outOfRangeCheckpointIndices, isEmpty);
    });
  });

  group('MissionRadioEvaluator — missões reais do Porto', () {
    test('Starter bloqueia missão de tier 2 e Crossfire 900 desbloqueia', () {
      final map = FlightMap.portoCosteiro;
      final obstacles = WorldGenerator.generateFor(map);
      final mission = AerialMission.forMap(map)
          .firstWhere((m) => m.id == 'cargo_terminal_leste');

      final starterAssessment = MissionRadioEvaluator.evaluate(
        mission: mission,
        radio: starter,
        radioLevel: 1,
        obstacles: obstacles,
      );
      expect(starterAssessment.isEligible, isFalse);
      expect(starterAssessment.outOfRangeCheckpointIndices, isNotEmpty);
      expect(starterAssessment.recommendedRadioId, isNotNull);

      final crossfireAssessment = MissionRadioEvaluator.evaluate(
        mission: mission,
        radio: crossfire,
        radioLevel: 1,
        obstacles: obstacles,
      );
      expect(crossfireAssessment.isEligible, isTrue);
    });

    test('Master ELRS com upgrade cobre a entrega offshore tier 4', () {
      final map = FlightMap.portoCosteiro;
      final obstacles = WorldGenerator.generateFor(map);
      final mission = AerialMission.forMap(map)
          .firstWhere((m) => m.id == 'cargo_offshore_cargueiro');

      final starterAssessment = MissionRadioEvaluator.evaluate(
        mission: mission,
        radio: starter,
        radioLevel: 1,
        obstacles: obstacles,
      );
      expect(starterAssessment.isEligible, isFalse);

      final masterLevel1 = MissionRadioEvaluator.evaluate(
        mission: mission,
        radio: master,
        radioLevel: 1,
        obstacles: obstacles,
      );
      expect(masterLevel1.isEligible, isFalse);

      final masterLevel2 = MissionRadioEvaluator.evaluate(
        mission: mission,
        radio: master,
        radioLevel: 2,
        obstacles: obstacles,
      );
      expect(masterLevel2.isEligible, isTrue);
      expect(masterLevel2.maxCheckpointDistanceM, greaterThan(600.0));
    });
  });

  group('MissionEligibilityService — gate centralizado', () {
    const knownLegacyIds = {
      'circuit_4gates',
      'perimeter_scan',
      'runway_run',
      'fpv_slalom',
      'industrial_slalom',
      'porto_long_range',
      'alpine_panorama',
      'tower_inspection',
      'roof_precision_landing',
      'nfz_safe_patrol',
    };

    test('expõe a fonte única dos IDs legados', () {
      expect(
        MissionEligibilityService.legacyMissionIds,
        equals(knownLegacyIds),
      );
      for (final id in knownLegacyIds) {
        expect(MissionEligibilityService.isLegacyMissionId(id), isTrue,
            reason: '$id deveria ser legado');
      }
      expect(
        MissionEligibilityService.isLegacyMissionId('cargo_terminal_leste'),
        isFalse,
      );
    });

    test('missão legada ignora o gate mesmo fora do alcance do rádio', () {
      final mission = _missionWithId('circuit_4gates', 500.0, 0.0, 10.0);
      const obstacles = <WorldObstacle>[];

      final raw = MissionRadioEvaluator.evaluate(
        mission: mission,
        radio: starter,
        radioLevel: 1,
        obstacles: obstacles,
      );
      expect(raw.isEligible, isFalse,
          reason: 'Sem a isenção a missão estaria fora do alcance');

      expect(MissionEligibilityService.requiresRadioGate(mission), isFalse);
      expect(
        MissionEligibilityService.isEligible(
          mission: mission,
          radio: starter,
          radioLevel: 1,
          obstacles: obstacles,
        ),
        isTrue,
      );
    });

    test('missão atual continua exigindo cobertura de rádio', () {
      final mission = _missionWithId('cargo_terminal_leste', 500.0, 0.0, 10.0);
      const obstacles = <WorldObstacle>[];

      expect(MissionEligibilityService.requiresRadioGate(mission), isTrue);
      expect(
        MissionEligibilityService.isEligible(
          mission: mission,
          radio: starter,
          radioLevel: 1,
          obstacles: obstacles,
        ),
        isFalse,
      );
      expect(
        MissionEligibilityService.isEligible(
          mission: mission,
          radio: master,
          radioLevel: 2,
          obstacles: obstacles,
        ),
        isTrue,
      );
    });
  });

  group('GameModeSession — ciclo de vida', () {
    test('adaptador dispara start/update/restart/abort/dispose', () {
      var starts = 0;
      var updates = 0;
      var restarts = 0;
      var aborts = 0;
      var disposes = 0;

      final session = GameModeSessionFactory.create(
        SimulatorMode.freestyle,
        onStart: () => starts++,
        onUpdate: (_) => updates++,
        onRestart: () => restarts++,
        onAbort: () => aborts++,
        onDispose: () => disposes++,
      );

      expect(session.mode, SimulatorMode.freestyle);
      expect(session.isRunning, isFalse);

      session.start();
      expect(session.isRunning, isTrue);
      expect(starts, 1);

      session.update(0.5);
      expect(session.elapsedSeconds, closeTo(0.5, 1e-9));
      expect(updates, 1);

      session.update(-1.0);
      expect(session.elapsedSeconds, closeTo(0.5, 1e-9));
      expect(updates, 1);

      session.restart();
      expect(session.elapsedSeconds, 0.0);
      expect(restarts, 1);

      session.abort();
      expect(session.isRunning, isFalse);
      expect(aborts, 1);

      session.dispose();
      expect(disposes, 1);

      session.start();
      expect(starts, 1, reason: 'Sessão descartada não deve reiniciar');
    });

    test('fábrica instancia o adaptador correto para cada modo', () {
      const expected = <SimulatorMode, Type>{
        SimulatorMode.freeFlight: FreeFlightSession,
        SimulatorMode.gateRace: GateRaceSession,
        SimulatorMode.timeAttack: TimeAttackSession,
        SimulatorMode.freestyle: FreestyleSession,
        SimulatorMode.missions: MissionSession,
        SimulatorMode.training: TrainingSession,
      };

      expected.forEach((mode, type) {
        final session = GameModeSessionFactory.create(mode);
        expect(session.mode, mode);
        expect(session.runtimeType, type);
      });
    });
  });

  group('SimulatorController — gate de rádio', () {
    test('selectMission bloqueia e libera após equipar Crossfire 900',
        () async {
      final repo = RecordsRepository(
        store: InMemoryKeyValueStore(),
        infiniteCoins: true,
      );
      await repo.loadAll();
      final controller = SimulatorController(records: repo);
      addTearDown(controller.dispose);

      controller.selectTakeoffLocation(FlightMap.portoCosteiro);
      controller.setSimulatorMode(SimulatorMode.missions);

      // Missão de tier 2 fora do alcance do Starter 4CH (90m).
      final blocked = controller.selectMission('cargo_terminal_leste');
      expect(blocked, isFalse);
      expect(controller.lastMissionBlockReason, isNotNull);
      expect(controller.lastMissionBlockReason, contains('Requer alcance'));

      // A avaliação da missão selecionada continua disponível na API.
      expect(controller.activeMission, isNotNull);
      expect(controller.activeMissionAssessment, isNotNull);
      expect(controller.missionAssessmentsForActiveMap, isNotEmpty);

      // Equipa o Crossfire 900 (compra seleciona automaticamente).
      expect(await controller.purchaseRadio('radio_crossfire_900'), isTrue);
      expect(controller.activeRadioModel.id, 'radio_crossfire_900');

      final unlocked = controller.selectMission('cargo_terminal_leste');
      expect(unlocked, isTrue);
      expect(controller.lastMissionBlockReason, isNull);
      expect(controller.activeMission?.id, 'cargo_terminal_leste');
    });

    test('troca de modo mantém a sessão sincronizada', () async {
      final repo = RecordsRepository(
        store: InMemoryKeyValueStore(),
        infiniteCoins: true,
      );
      await repo.loadAll();
      final controller = SimulatorController(records: repo);
      addTearDown(controller.dispose);

      expect(controller.modeSession, isA<FreeFlightSession>());
      expect(controller.modeSession?.mode, SimulatorMode.freeFlight);

      controller.setSimulatorMode(SimulatorMode.timeAttack);
      expect(controller.modeSession, isA<TimeAttackSession>());
      expect(controller.modeSession?.mode, SimulatorMode.timeAttack);
      expect(controller.modeSession?.isRunning, isTrue);

      controller.setSimulatorMode(SimulatorMode.missions);
      expect(controller.modeSession, isA<MissionSession>());
      expect(controller.modeSession?.mode, SimulatorMode.missions);
      expect(controller.isMissionMode, isTrue);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:drone_simulator/models/flight_map.dart';
import 'package:drone_simulator/models/radio.dart';
import 'package:drone_simulator/models/world_obstacle.dart';
import 'package:drone_simulator/services/records_repository.dart';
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

void main() {
  setUp(RadioCatalog.resetToDefaults);
  tearDown(RadioCatalog.resetToDefaults);

  final starter = RadioCatalog.byId('radio_starter_4ch')!;
  final crossfire = RadioCatalog.byId('radio_crossfire_900')!;
  final master = RadioCatalog.byId('radio_master_elrs')!;

  group('MissionRadioEvaluator — alcance e penalidade', () {
    test('entrega curta tier 1 é elegível com Starter 4CH nível 1 em todos os mapas',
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

  group('SimulatorController — gate de rádio', () {
    test('selectMission bloqueia e libera após equipar Crossfire 900', () async {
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
  });
}

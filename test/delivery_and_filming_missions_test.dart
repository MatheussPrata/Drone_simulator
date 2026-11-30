import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:drone_simulator/models/drone_profile.dart';
import 'package:drone_simulator/models/flight_map.dart';
import 'package:drone_simulator/models/workshop.dart';
import 'package:drone_simulator/simulation/mission_manager.dart';
import 'package:drone_simulator/simulation/quadrotor_physics_6dof.dart';

AerialMission _shortCargoFor(FlightMap map) {
  return AerialMission.forMap(map).firstWhere(
    (m) => m.kind == MissionKind.cargoDelivery && m.tier == 1,
  );
}

void _tick(
  MissionManager manager, {
  required double x,
  required double y,
  required double z,
  double dt = 0.2,
  double headingRad = 0.0,
  double verticalSpeedMs = 0.0,
  bool isLanded = false,
  bool isGrounded = false,
  bool isOnGround = false,
  double groundHeightM = 0.0,
}) {
  manager.update(
    dt: dt,
    x: x,
    y: y,
    z: z,
    isLanded: isLanded,
    isGrounded: isGrounded,
    groundHeightM: groundHeightM,
    crashed: false,
    inNoFlyZone: false,
    geofenceBreach: false,
    headingRad: headingRad,
    verticalSpeedMs: verticalSpeedMs,
    isOnGround: isOnGround,
  );
}

void main() {
  group('Missões ricas por mapa', () {
    test('cada mapa tem entrega curta e filmagem aérea', () {
      for (final map in FlightMap.availableMaps) {
        final missions = AerialMission.forMap(map);
        final cargo = missions
            .where((m) => m.kind == MissionKind.cargoDelivery)
            .toList();
        final filming =
            missions.where((m) => m.kind == MissionKind.aerialFilming).toList();

        expect(cargo, isNotEmpty, reason: '${map.id} sem cargoDelivery');
        expect(filming, isNotEmpty, reason: '${map.id} sem aerialFilming');

        final short = cargo.where((m) => m.tier == 1).toList();
        expect(short, isNotEmpty, reason: '${map.id} sem entrega tier 1');
        expect(short.any((m) => m.maxDistanceFromHomeM <= 82.0), isTrue,
            reason: '${map.id} sem entrega curta <= 82m para o Starter 4CH');

        final cargoMission = cargo.firstWhere((m) => m.tier == 1);
        expect(cargoMission.cargoMassKg, greaterThan(0.0));
        expect(cargoMission.checkpoints.first.effectiveAction,
            CheckpointAction.pickupCargo);
        expect(cargoMission.checkpoints.last.effectiveAction,
            CheckpointAction.dropoffCargo);

        final filmMission = filming.first;
        final filmCp = filmMission.checkpoints.first;
        expect(filmCp.effectiveAction, CheckpointAction.filmSubject);
        expect(filmCp.subjectX, isNotNull);
        expect(filmCp.subjectY, isNotNull);
        expect(filmCp.subjectZ, isNotNull);
        expect(filmCp.filmingDurationSec, greaterThan(0.0));

        final json = filmCp.toJson();
        expect(json['action'], 'filmSubject');
        expect(json['subjectX'], isNotNull);
        expect(json['filmingDurationSec'], isNotNull);
      }
    });

    test('CheckpointAction.effectiveAction preserva comportamento legado', () {
      const flyThrough = MissionCheckpoint(
        index: 0,
        label: 'Passagem',
        x: 0,
        y: 0,
        z: 10,
      );
      const hover = MissionCheckpoint(
        index: 1,
        label: 'Hover',
        x: 0,
        y: 0,
        z: 10,
        requiredHoverSec: 2.0,
      );
      const land = MissionCheckpoint(
        index: 2,
        label: 'Pouso',
        x: 0,
        y: 0,
        z: 10,
        requireLanding: true,
      );
      const explicit = MissionCheckpoint(
        index: 3,
        label: 'Coleta',
        x: 0,
        y: 0,
        z: 10,
        action: CheckpointAction.pickupCargo,
      );

      expect(flyThrough.effectiveAction, CheckpointAction.flyThrough);
      expect(hover.effectiveAction, CheckpointAction.hover);
      expect(land.effectiveAction, CheckpointAction.land);
      expect(explicit.effectiveAction, CheckpointAction.pickupCargo);
    });
  });

  group('Entrega de carga A → B', () {
    test('pickup aumenta a massa física e dropoff suave entrega e restaura',
        () {
      final mission = _shortCargoFor(FlightMap.dronePark);
      final manager = MissionManager(mission: mission)..start();

      final engine = QuadrotorPhysicsEngine(
        params: QuadrotorPhysicsEngine.paramsForProfile(
          DroneProfile.mini249g,
        ),
      );
      final baseMassKg = engine.params.massKg;

      final pickup = manager.activeCheckpoint!;
      for (var i = 0; i < 8 && !manager.isCarryingCargo; i++) {
        _tick(manager, x: pickup.x, y: pickup.y, z: pickup.z);
      }
      expect(manager.isCarryingCargo, isTrue);
      expect(manager.activeCargoMassKg, closeTo(mission.cargoMassKg, 1e-9));

      engine.updatePayloadMassKg(manager.activeCargoMassKg);
      expect(
        engine.params.massKg,
        closeTo(baseMassKg + mission.cargoMassKg, 1e-9),
      );

      final dropoff = manager.activeCheckpoint!;
      expect(dropoff.effectiveAction, CheckpointAction.dropoffCargo);
      for (var i = 0; i < 12 && !manager.cargoDelivered; i++) {
        _tick(manager, x: dropoff.x, y: dropoff.y, z: dropoff.z);
      }

      expect(manager.cargoDelivered, isTrue);
      expect(manager.isCarryingCargo, isFalse);
      expect(manager.activeCargoMassKg, 0.0);
      expect(manager.status, MissionStatus.completed);

      engine.updatePayloadMassKg(manager.activeCargoMassKg);
      expect(engine.params.massKg, closeTo(baseMassKg, 1e-9));
    });

    test('impacto vertical forte no dropoff danifica a carga', () {
      final mission = _shortCargoFor(FlightMap.dronePark);
      final manager = MissionManager(mission: mission)..start();

      final pickup = manager.activeCheckpoint!;
      for (var i = 0; i < 8 && !manager.isCarryingCargo; i++) {
        _tick(manager, x: pickup.x, y: pickup.y, z: pickup.z);
      }
      expect(manager.isCarryingCargo, isTrue);

      final dropoff = manager.activeCheckpoint!;
      _tick(
        manager,
        x: dropoff.x,
        y: dropoff.y,
        z: dropoff.z,
        verticalSpeedMs: mission.maxDropoffSpeedMs + 2.0,
        isLanded: true,
        isGrounded: true,
        isOnGround: true,
        groundHeightM: dropoff.z,
      );

      expect(manager.status, MissionStatus.failed);
      expect(manager.failureReason, contains('Carga danificada'));
    });
  });

  group('Filmagem aérea', () {
    const mission = AerialMission(
      id: 'test_filming',
      mapId: 'test',
      name: 'Filmagem de Teste',
      description: 'Alvo a leste',
      kind: MissionKind.aerialFilming,
      checkpoints: [
        MissionCheckpoint(
          index: 0,
          label: 'Filmagem',
          x: 0.0,
          y: 0.0,
          z: 20.0,
          captureRadius: 20.0,
          action: CheckpointAction.filmSubject,
          subjectX: 100.0,
          subjectY: 0.0,
          subjectZ: 20.0,
          filmingYawToleranceDeg: 35.0,
          filmingDurationSec: 2.0,
        ),
      ],
    );

    test('REC só progride com o alvo enquadrado na direção correta', () {
      final manager = MissionManager(mission: mission)..start();

      // Heading Norte (0) enquanto o alvo está a Leste: fora da tolerância.
      for (var i = 0; i < 4; i++) {
        _tick(manager, x: 0.0, y: 0.0, z: 20.0, headingRad: 0.0);
      }
      expect(manager.isSubjectFramed, isFalse);
      expect(manager.isRecording, isFalse);
      expect(manager.filmingProgress, 0.0);
      expect(manager.framingAngleErrorDeg, greaterThan(35.0));
      expect(manager.framingHint, contains('Gire'));

      // Heading Leste (pi/2): alvo enquadrado, gravação avança.
      const east = math.pi / 2.0;
      _tick(manager, x: 0.0, y: 0.0, z: 20.0, headingRad: east, dt: 0.5);
      expect(manager.isSubjectFramed, isTrue);
      expect(manager.isRecording, isTrue);
      _tick(manager, x: 0.0, y: 0.0, z: 20.0, headingRad: east, dt: 0.5);
      expect(manager.filmingProgress, greaterThan(0.0));
      expect(manager.filmingProgress, lessThan(1.0));

      // Completa os 2s de filmagem.
      _tick(manager, x: 0.0, y: 0.0, z: 20.0, headingRad: east, dt: 0.5);
      _tick(manager, x: 0.0, y: 0.0, z: 20.0, headingRad: east, dt: 0.5);
      expect(manager.status, MissionStatus.completed);
      expect(manager.filmingProgress, 1.0);
    });
  });

  group('Recompensas progressivas', () {
    test('mantém os valores antigos sem kind/tier/carga', () {
      expect(CoinRewardCalculator.forMission(isFirstCompletion: true), 120);
      expect(CoinRewardCalculator.forMission(isFirstCompletion: false), 20);
    });

    test('cargo/filmagem e tier escalam a recompensa', () {
      final legacyFirst =
          CoinRewardCalculator.forMission(isFirstCompletion: true);
      final cargoTier1 = CoinRewardCalculator.forMission(
        isFirstCompletion: true,
        kind: MissionKind.cargoDelivery,
        tier: 1,
        cargoMassKg: 0.20,
      );
      final cargoTier4 = CoinRewardCalculator.forMission(
        isFirstCompletion: true,
        kind: MissionKind.cargoDelivery,
        tier: 4,
        cargoMassKg: 0.90,
      );
      final filmingTier2 = CoinRewardCalculator.forMission(
        isFirstCompletion: true,
        kind: MissionKind.aerialFilming,
        tier: 2,
      );
      final cargoRepeat = CoinRewardCalculator.forMission(
        isFirstCompletion: false,
        kind: MissionKind.cargoDelivery,
        tier: 4,
        cargoMassKg: 0.90,
      );

      expect(cargoTier1, greaterThan(legacyFirst));
      expect(cargoTier4, greaterThan(cargoTier1));
      expect(filmingTier2, greaterThan(legacyFirst));
      expect(cargoRepeat, greaterThan(0));
      expect(cargoRepeat, lessThan(cargoTier4));
    });
  });
}

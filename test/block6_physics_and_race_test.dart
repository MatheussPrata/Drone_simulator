import 'dart:convert';
import 'dart:math' as math;

import 'package:drone_simulator/models/flight_map.dart';
import 'package:drone_simulator/models/race_course.dart';
import 'package:drone_simulator/models/world_obstacle.dart';
import 'package:drone_simulator/simulation/quadrotor_physics_6dof.dart';
import 'package:drone_simulator/simulation/race_manager.dart';
import 'package:drone_simulator/simulation/world_generator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WaterZone e obstáculos móveis', () {
    test('WaterZone retangular e circular detectam pontos e serializam JSON', () {
      const rect = WaterZone(
        id: 'reservoir',
        x: 10,
        y: -250,
        width: 100,
        depth: 50,
        surfaceZ: 0.12,
      );
      expect(rect.isCircular, false);
      expect(rect.containsPoint(10, -250), true);
      expect(rect.containsPoint(59, -226), true);
      expect(rect.containsPoint(65, -250), false);
      final rectJson = rect.toJson();
      expect(rectJson['id'], 'reservoir');
      expect(rectJson['surfaceZ'], 0.12);
      expect(rectJson['level'], 0.12);

      const pond = WaterZone(
        id: 'pond',
        x: 100,
        y: 100,
        radius: 20,
        surfaceZ: 0.09,
      );
      expect(pond.isCircular, true);
      expect(pond.containsPoint(110, 100), true);
      expect(pond.containsPoint(125, 100), false);
    });

    test('WorldGenerator gera zonas de água e obstáculos móveis por cenário', () {
      final canyonWater = WorldGenerator.waterZonesFor(FlightMap.fpvArena);
      expect(canyonWater, isNotEmpty);
      expect(canyonWater.first.id, 'canyon_reservoir');

      final forestWater = WorldGenerator.waterZonesFor(FlightMap.aeroclube);
      expect(forestWater, isNotEmpty);

      final urbanWater = WorldGenerator.waterZonesFor(FlightMap.dronePark);
      expect(urbanWater, isEmpty);

      for (final map in FlightMap.predefinedTakeoffLocations) {
        final obstacles = WorldGenerator.generateFor(map);
        final moving = obstacles.where((o) => o.isMoving).toList();
        expect(moving.length, inInclusiveRange(2, 4),
            reason: 'Mapa ${map.id} deve ter 2-4 obstáculos móveis');

        final decoded =
            jsonDecode(WorldGenerator.obstaclesJson(map)) as Map<String, dynamic>;
        expect(decoded['waterZones'], isA<List>());
        expect(decoded['obstacles'], isA<List>());
      }
    });

    test('WorldObstacle.atTime interpola posição de obstáculos móveis e mantém estáticos', () {
      const staticObs = WorldObstacle(
        id: 's1',
        type: ObstacleType.building,
        x: 20,
        y: 30,
        width: 10,
        depth: 10,
        height: 25,
      );
      expect(identical(staticObs.atTime(5.0), staticObs), true);

      const boat = WorldObstacle(
        id: 'boat_1',
        type: ObstacleType.hangar,
        x: 0,
        y: 0,
        width: 8,
        depth: 4,
        height: 3.5,
        isMoving: true,
        patrolAmpX: 50,
        patrolAmpY: 20,
        patrolSpeed: 1.0,
        patrolPhase: 0.0,
      );

      final atZero = boat.atTime(0.0);
      expect(atZero.x, closeTo(0.0, 1e-6));
      expect(atZero.y, closeTo(20.0, 1e-6));

      final atHalfPi = boat.atTime(math.pi / 2);
      expect(atHalfPi.x, closeTo(50.0, 1e-6));
      expect(atHalfPi.y, closeTo(0.0, 1e-6));

      final json = boat.toJson();
      expect(json['isMoving'], true);
      expect(json['patrolAmpX'], 50.0);
      expect(json['patrolAmpY'], 20.0);
    });
  });

  group('QuadrotorPhysicsEngine — powerScale e externalTurbulenceForce', () {
    test('powerScale reduz empuxo e altitude atingida sob throttle máximo', () {
      final fullEngine = QuadrotorPhysicsEngine(
        baseWindWorld: Vec3.zero,
        turbulenceIntensity: 0.0,
      )
        ..reset(position: const Vec3(0, 0, 5))
        ..setArmed(true);

      final reducedEngine = QuadrotorPhysicsEngine(
        baseWindWorld: Vec3.zero,
        turbulenceIntensity: 0.0,
      )
        ..reset(position: const Vec3(0, 0, 5))
        ..setArmed(true);

      const fullThrottle = PilotStickInput(throttle: 1.0);
      PhysicsSnapshot snapFull = fullEngine.snapshot;
      PhysicsSnapshot snapReduced = reducedEngine.snapshot;

      for (var i = 0; i < 60; i++) {
        snapFull = fullEngine.step(
          input: fullThrottle,
          dt: 1 / 60,
          mode: FlightControlMode.acro,
          powerScale: 1.0,
        );
        snapReduced = reducedEngine.step(
          input: fullThrottle,
          dt: 1 / 60,
          mode: FlightControlMode.acro,
          powerScale: 0.45,
        );
      }

      expect(snapFull.position.z, greaterThan(snapReduced.position.z + 2.0));
    });

    test('externalTurbulenceForce desloca o drone na direção aplicada', () {
      final engine = QuadrotorPhysicsEngine(
        baseWindWorld: Vec3.zero,
        turbulenceIntensity: 0.0,
      )
        ..reset(position: const Vec3(0, 0, 15))
        ..setArmed(true);

      PhysicsSnapshot snap = engine.snapshot;
      for (var i = 0; i < 45; i++) {
        snap = engine.step(
          input: PilotStickInput.neutral,
          dt: 1 / 60,
          mode: FlightControlMode.stabilized,
          externalTurbulenceForce: const Vec3(12.0, 0.0, 0.0),
        );
      }

      expect(snap.position.x, greaterThan(1.0));
      expect(snap.velocity.x, greaterThan(1.0));
    });
  });

  group('RaceManager — semáforo 3-2-1-GO!, penalidades e respawnGate', () {
    test('start(withCountdown: true) executa 3-2-1-GO! sem avançar elapsedSeconds', () {
      final ticks = <int>[];
      final manager = RaceManager(
        course: RaceCourse.forMap(FlightMap.dronePark),
        onCountdownTick: ticks.add,
      )..start(withCountdown: true);

      expect(manager.status, RaceStatus.countdown);
      expect(manager.isCountdown, true);
      expect(manager.countdownRemaining, closeTo(3.0, 1e-6));
      expect(ticks, [3]);

      // Avança 1.1s -> deve anunciar 2 e manter elapsedSeconds == 0.
      manager.update(dt: 1.1, x: 0, y: 0, z: 10, speedKmh: 0, crashed: false);
      expect(manager.status, RaceStatus.countdown);
      expect(manager.elapsedSeconds, 0.0);
      expect(ticks, [3, 2]);

      // Avança 1.0s -> deve anunciar 1.
      manager.update(dt: 1.0, x: 0, y: 0, z: 10, speedKmh: 0, crashed: false);
      expect(manager.status, RaceStatus.countdown);
      expect(ticks, [3, 2, 1]);

      // Avança 1.0s -> zera e anuncia 0 (GO!), entrando em racing.
      manager.update(dt: 1.0, x: 0, y: 0, z: 10, speedKmh: 0, crashed: false);
      expect(manager.status, RaceStatus.racing);
      expect(manager.elapsedSeconds, 0.0);
      expect(ticks, [3, 2, 1, 0]);

      // Próximo frame já conta tempo de corrida.
      manager.update(dt: 0.5, x: 0, y: 0, z: 10, speedKmh: 0, crashed: false);
      expect(manager.elapsedSeconds, closeTo(0.5, 1e-6));
    });

    test('start() sem argumentos mantém retrocompatibilidade direta em racing', () {
      final manager = RaceManager(course: RaceCourse.forMap(FlightMap.dronePark))
        ..start();
      expect(manager.status, RaceStatus.racing);
      expect(manager.countdownRemaining, 0.0);
    });

    test('Pular portal atual para portal futuro aplica penalidade +3.0s e avança', () {
      final missed = <(int, double)>[];
      final manager = RaceManager(
        course: RaceCourse.forMap(FlightMap.dronePark),
        onGateMissed: (idx, pen) => missed.add((idx, pen)),
      )..start();

      // Antes de passar qualquer portal, respawnGate é o portal 0.
      expect(manager.respawnGate?.index, 0);

      // Cruza diretamente o portal 1 pulando o portal 0.
      final gate1 = manager.course.gates[1];
      manager.update(
        dt: 0.1,
        x: gate1.x,
        y: gate1.y,
        z: gate1.z,
        speedKmh: 30,
        crashed: false,
      );

      expect(manager.missedGatesCount, 1);
      expect(manager.penaltySeconds, closeTo(3.0, 1e-6));
      expect(manager.elapsedSeconds, greaterThanOrEqualTo(3.1 - 1e-6));
      expect(manager.currentGateIndex, 2);
      expect(manager.lastPassedGateIndex, 1);
      expect(manager.respawnGate?.index, 1);
      expect(manager.lastGateWasClean, true);
      expect(missed, [(0, 3.0)]);
    });

    test('Cruzar o plano do portal atual por fora aplica penalidade +3.0s e avança', () {
      final manager = RaceManager(course: RaceCourse.forMap(FlightMap.dronePark))
        ..start();

      final gate0 = manager.course.gates[0];
      final (nx, ny) = gate0.planeNormal;
      // Tangente no plano XY perpendicular à normal.
      final tx = -ny;
      final ty = nx;
      final lateralOffset = gate0.radius * 2.2;

      // Posição antes do plano, deslocada lateralmente fora do anel.
      manager.update(
        dt: 0.1,
        x: gate0.x - nx * 2.0 + tx * lateralOffset,
        y: gate0.y - ny * 2.0 + ty * lateralOffset,
        z: gate0.z,
        speedKmh: 40,
        crashed: false,
      );
      expect(manager.missedGatesCount, 0);

      // Posição depois do plano (cruzou fora do raio do portal).
      manager.update(
        dt: 0.1,
        x: gate0.x + nx * 2.0 + tx * lateralOffset,
        y: gate0.y + ny * 2.0 + ty * lateralOffset,
        z: gate0.z,
        speedKmh: 40,
        crashed: false,
      );

      expect(manager.missedGatesCount, 1);
      expect(manager.penaltySeconds, closeTo(3.0, 1e-6));
      expect(manager.currentGateIndex, 1);
    });
  });
}

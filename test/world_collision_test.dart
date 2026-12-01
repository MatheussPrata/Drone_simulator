import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:drone_simulator/simulation/flight_physics.dart';
import 'package:drone_simulator/simulation/quadrotor_physics_6dof.dart';

void main() {
  group('Etapa 2 — Planta única de obstáculos e colisão sólida', () {
    test('WorldGenerator é determinístico e cobre os 3 cenários', () {
      final a = WorldGenerator.generateFor(FlightMap.dronePark);
      final b = WorldGenerator.generateFor(FlightMap.dronePark);
      expect(a.length, b.length);
      for (var i = 0; i < a.length; i++) {
        expect(a[i].x, b[i].x);
        expect(a[i].y, b[i].y);
        expect(a[i].height, b[i].height);
      }

      expect(
          WorldGenerator.scenarioFor(FlightMap.dronePark), WorldScenario.urban);
      expect(WorldGenerator.scenarioFor(FlightMap.aeroclube),
          WorldScenario.forest);
      expect(
          WorldGenerator.scenarioFor(FlightMap.fpvArena), WorldScenario.canyon);

      expect(
        WorldGenerator.generateFor(FlightMap.dronePark)
            .where((o) => o.type == ObstacleType.building),
        isNotEmpty,
      );
      expect(
        WorldGenerator.generateFor(FlightMap.aeroclube)
            .where((o) => o.type == ObstacleType.building),
        isEmpty,
      );
      expect(
        WorldGenerator.generateFor(FlightMap.fpvArena)
            .where((o) => o.type == ObstacleType.dam),
        isNotEmpty,
      );
    });

    test('Obstáculos nunca ocupam o heliponto central nem passam dos 500m', () {
      for (final map in [
        FlightMap.dronePark,
        FlightMap.aeroclube,
        FlightMap.fpvArena,
      ]) {
        for (final o in WorldGenerator.generateFor(map)) {
          final dist = (o.x * o.x + o.y * o.y);
          expect(dist, greaterThan(8.0 * 8.0),
              reason: 'Obstáculo em cima do Home (${o.id})');
          expect(dist, lessThan(560.0 * 560.0),
              reason: 'Obstáculo fora do raio de voo (${o.id})');
        }
      }
    });

    test('Drone não atravessa a torre de rádio em voo baixo', () {
      final physics = FlightPhysics(initialMap: FlightMap.dronePark);
      final tower = WorldGenerator.generateFor(FlightMap.dronePark)
          .firstWhere((o) => o.type == ObstacleType.tower);

      physics.takeoff();
      // Posiciona 12m ao sul da torre, voando para o norte
      physics.syncExternal(
        east: tower.x,
        north: tower.y - 12.0,
        altitude: 10.0,
        heading: 0.0,
      );
      physics.setManualInput(0.0, 0.0, 1.0, 0.0);

      for (var i = 0; i < 300; i++) {
        physics.update(0.016);
      }

      // Deve parar antes de penetrar o cilindro da torre
      final dx = physics.eastMeters - tower.x;
      final dy = physics.northMeters - tower.y;
      final distance = (dx * dx + dy * dy);
      expect(distance, greaterThan(pow2(tower.radius + 0.55)),
          reason: 'O drone penetrou a torre');
    });

    test('Voo acima da torre passa livremente', () {
      final physics = FlightPhysics(initialMap: FlightMap.dronePark);
      final tower = WorldGenerator.generateFor(FlightMap.dronePark)
          .firstWhere((o) => o.type == ObstacleType.tower);

      physics.takeoff();
      physics.syncExternal(
        east: tower.x,
        north: tower.y - 12.0,
        altitude: tower.height + 5.0,
        heading: 0.0,
      );
      physics.setManualInput(0.0, 0.0, 1.0, 0.0);

      for (var i = 0; i < 300; i++) {
        physics.update(0.016);
      }

      expect(physics.northMeters, greaterThan(tower.y + 2.0));
    });

    test('Colisão em alta velocidade marca crashed e o drone cai ao solo', () {
      final physics = FlightPhysics(initialMap: FlightMap.dronePark);
      final tower = WorldGenerator.generateFor(FlightMap.dronePark)
          .firstWhere((o) => o.type == ObstacleType.tower);

      physics.takeoff();
      physics.syncExternal(
        east: tower.x,
        north: tower.y - 120.0,
        altitude: 10.0,
        heading: 0.0,
      );
      physics.setManualInput(0.0, 0.0, 1.0, 0.0);

      var crashed = false;
      for (var i = 0; i < 1500; i++) {
        physics.update(0.016);
        if (physics.state.isCrashed) {
          crashed = true;
          break;
        }
      }
      expect(crashed, true, reason: 'Impacto acima de 35 km/h deve derrubar');

      for (var i = 0; i < 800; i++) {
        physics.update(0.016);
        if (!physics.state.isCrashed) break;
      }
      expect(physics.state.altitude, 0.0);
      expect(physics.state.flightMode, FlightMode.disarmed);
    });

    test('Pouso suave sobre o telhado de um prédio é permitido', () {
      final physics = FlightPhysics(initialMap: FlightMap.dronePark);
      final building = WorldGenerator.generateFor(FlightMap.dronePark)
          .firstWhere((o) => o.type == ObstacleType.building && o.height < 60);

      physics.takeoff();
      physics.syncExternal(
        east: building.x,
        north: building.y,
        altitude: building.height + 12.0,
        heading: 0.0,
      );
      physics.setManualInput(-1.0, 0.0, 0.0, 0.0); // desce

      for (var i = 0; i < 400; i++) {
        physics.update(0.016);
        if (physics.state.altitude <= building.height + 0.01) break;
      }

      expect(physics.state.altitude, closeTo(building.height, 0.35),
          reason: 'O drone deve pousar no teto, não atravessar o prédio');
      expect(physics.state.isCrashed, false);
    });
  });

  group('Etapa 4 — Heliponto e POIs fora da água em todos os mapas', () {
    // Distância positiva quando o ponto está fora da zona, negativa quando
    // dentro. Para caixas usa a folga do eixo mais crítico (conservador).
    double clearanceToWater(WaterZone zone, double px, double py) {
      if (zone.isCircular) {
        final dx = px - zone.x;
        final dy = py - zone.y;
        return sqrt(dx * dx + dy * dy) - zone.radius;
      }
      final dx = (px - zone.x).abs() - zone.width / 2.0;
      final dy = (py - zone.y).abs() - zone.depth / 2.0;
      return max(dx, dy);
    }

    // POIs que representam a própria massa d'água (ex.: "Lago Alpino").
    const intentionallyAquatic = {'lago'};

    test('Home (0,0) fica fora de qualquer WaterZone com margem >= 15m', () {
      for (final map in FlightMap.availableMaps) {
        for (final zone in WorldGenerator.waterZonesFor(map)) {
          expect(
            clearanceToWater(zone, 0.0, 0.0),
            greaterThanOrEqualTo(15.0),
            reason: 'Home (0,0) na água/à beira em ${map.id} (${zone.id})',
          );
        }
      }
    });

    test('Nenhum POI fica submerso indevidamente em nenhum mapa', () {
      for (final map in FlightMap.availableMaps) {
        final zones = WorldGenerator.waterZonesFor(map);
        if (zones.isEmpty) continue;
        for (final poi in map.pois) {
          if (intentionallyAquatic.contains(poi.id)) continue;
          final offset = FlightMap.latLngToMeters(poi.position, map.center);
          for (final zone in zones) {
            expect(
              clearanceToWater(zone, offset.dx, offset.dy),
              greaterThan(0.0),
              reason: 'POI ${poi.id} (${map.id}) submerso em ${zone.id}',
            );
          }
        }
      }
    });

    test('Cânion mantém a represa ao sul sem cobrir o heliponto', () {
      final zones = WorldGenerator.waterZonesFor(FlightMap.fpvArena);
      expect(zones, isNotEmpty);
      final reservoir = zones.firstWhere((z) => z.id == 'canyon_reservoir');
      expect(reservoir.containsPoint(0.0, 0.0), false);
      // A água deve continuar cobrindo os barcos patrulha.
      expect(reservoir.containsPoint(-110.0, -170.0), true);
      expect(reservoir.containsPoint(120.0, -230.0), true);
      expect(reservoir.containsPoint(-40.0, -310.0), true);
    });
  });

  group('Etapa 5 — Colisores alinhados à geometria 3D', () {
    test('Silos industriais são cilindros sólidos (sem caixa de escala zero)',
        () {
      final obstacles = WorldGenerator.generateFor(FlightMap.bandoIndustrial);
      final silos =
          obstacles.where((o) => o.id.startsWith('industrial_silo_')).toList();

      expect(silos.length, 3);
      for (final silo in silos) {
        expect(silo.type, ObstacleType.building);
        expect(silo.isCylindrical, true);
        expect(silo.radius, greaterThan(0.0));
        expect(silo.width, 0.0);
        expect(silo.depth, 0.0);

        expect(
          silo.collidesAt(silo.x, silo.y, 0.6, silo.height * 0.5),
          true,
          reason: '${silo.id} deve bloquear o centro do cilindro',
        );
        expect(
          silo.collidesAt(
            silo.x + silo.radius + 2.0,
            silo.y,
            0.6,
            silo.height * 0.5,
          ),
          false,
          reason: '${silo.id} não deve colidir fora do raio',
        );
      }
    });

    test('Guindaste tem torre e lança (jib) sólidas no porto', () {
      final obstacles = WorldGenerator.generateFor(FlightMap.portoCosteiro);
      final crane = obstacles.firstWhere((o) => o.type == ObstacleType.crane);
      final jib = obstacles.firstWhere((o) => o.id == 'harbor_crane_jib_0');

      expect(crane.collidesAt(crane.x, crane.y, 0.6, 5.0), true);
      expect(jib.collisionOnly, true);
      expect(jib.width, greaterThan(crane.width));
      expect(
        jib.collidesAt(jib.x, jib.y, 0.6, jib.baseHeight + 0.5),
        true,
        reason: 'A lança deve bloquear a passagem na altura da viga',
      );
      expect(
        jib.collidesAt(jib.x, jib.y, 0.6, jib.baseHeight - 5.0),
        false,
        reason: 'O drone deve passar livremente por baixo da lança',
      );
    });

    test('Navio cargueiro bloqueia casco e superestrutura', () {
      final obstacles = WorldGenerator.generateFor(FlightMap.portoCosteiro);
      final ship = obstacles
          .firstWhere((o) => o.type == ObstacleType.ship && !o.isMoving);
      final bridge =
          obstacles.firstWhere((o) => o.id == 'harbor_cargo_ship_bridge');

      expect(ship.collidesAt(ship.x, ship.y, 0.6, ship.height * 0.5), true);
      expect(bridge.collisionOnly, true);
      expect(
        bridge.collidesAt(bridge.x, bridge.y, 0.6, ship.height + 1.0),
        true,
        reason: 'A ponte de comando deve ser sólida acima do convés',
      );
      expect(
        bridge.collidesAt(bridge.x, bridge.y, 0.6, ship.height - 2.0),
        false,
        reason: 'O convés deve permanecer caminhável abaixo da superestrutura',
      );
    });

    test('Farol é sólido incluindo galeria, lanterna e cúpula', () {
      final obstacles = WorldGenerator.generateFor(FlightMap.portoCosteiro);
      final lighthouse =
          obstacles.firstWhere((o) => o.type == ObstacleType.lighthouse);
      final lamp =
          obstacles.firstWhere((o) => o.id == 'harbor_lighthouse_lamp');

      expect(lighthouse.height, 42.0);
      expect(
        lighthouse.collidesAt(lighthouse.x, lighthouse.y, 0.6, 0.0),
        true,
        reason: 'A base do farol deve bloquear o voo rasante',
      );
      expect(lamp.collisionOnly, true);
      expect(lamp.baseHeight, closeTo(lighthouse.height, 0.01));
      expect(
        lamp.collidesAt(lamp.x, lamp.y, 0.6, lamp.baseHeight + 1.0),
        true,
        reason: 'A cúpula/lanterna não pode ser atravessada',
      );
      expect(
        lamp.collidesAt(lamp.x, lamp.y, 0.6, lamp.height + 0.5),
        false,
        reason: 'Acima do topo o drone deve passar',
      );
    });

    test('Ponte e paredões do cânion têm colisores na posição do 3D', () {
      final obstacles = WorldGenerator.generateFor(FlightMap.fpvArena);
      final deck = obstacles.firstWhere((o) => o.id == 'canyon_bridge_deck');

      expect(deck.x, closeTo(-5.0, 0.01));
      expect(deck.y, closeTo(-60.0, 0.01));
      expect(deck.width, closeTo(430.0, 0.01));
      expect(
        deck.collidesAt(deck.x, deck.y, 0.6, deck.baseHeight + 0.5),
        true,
      );
      expect(
        deck.collidesAt(deck.x, deck.y, 0.6, deck.baseHeight - 2.0),
        false,
        reason: 'O vão sob a ponte deve ficar livre',
      );

      final cliffs =
          obstacles.where((o) => o.id.startsWith('canyon_cliff_')).toList();
      expect(cliffs.length, 24);
      for (final cliff in cliffs) {
        expect(cliff.collisionOnly, true);
        expect(
          sqrt(cliff.x * cliff.x + cliff.y * cliff.y),
          closeTo(528.0, 1.0),
        );
        expect(
          cliff.collidesAt(cliff.x, cliff.y, 0.6, cliff.height * 0.5),
          true,
        );
      }
    });
  });
  group('Etapa 2.3 — CCD 3D (swept-sphere) em mergulhos verticais', () {
    test('Mergulho vertical contra telhado não atravessa a laje', () {
      final controller = SimulatorController();
      addTearDown(controller.dispose);
      controller.sixDof.baseWindWorld = Vec3.zero;
      controller.sixDof.turbulenceIntensity = 0.0;

      final building = WorldGenerator.generateFor(FlightMap.dronePark)
          .firstWhere((o) => o.type == ObstacleType.building && o.height < 60);

      controller.armAndTakeoff();
      for (var i = 0; i < 500; i++) {
        controller.update(0.016);
        if (controller.status == SimulatorStatus.hovering) break;
      }
      expect(controller.status, SimulatorStatus.hovering);

      controller.setFlightMode(FlightControlMode.acro);
      controller.setPosition(building.x, building.y, building.height + 30.0);
      controller.setManualInput(throttle: -1.0);

      var minZ = double.infinity;
      for (var i = 0; i < 400; i++) {
        controller.update(0.016);
        minZ = min(minZ, controller.z);
        if (controller.status == SimulatorStatus.crashed) break;
      }

      expect(
        minZ,
        greaterThanOrEqualTo(building.height - 0.5),
        reason: 'O drone não pode atravessar o telhado no mergulho',
      );
    });

    test('Mergulho vertical contra torre (não caminhável) para no topo', () {
      final controller = SimulatorController();
      addTearDown(controller.dispose);
      controller.sixDof.baseWindWorld = Vec3.zero;
      controller.sixDof.turbulenceIntensity = 0.0;

      final tower = WorldGenerator.generateFor(FlightMap.dronePark)
          .firstWhere((o) => o.type == ObstacleType.tower);

      controller.armAndTakeoff();
      for (var i = 0; i < 500; i++) {
        controller.update(0.016);
        if (controller.status == SimulatorStatus.hovering) break;
      }
      expect(controller.status, SimulatorStatus.hovering);

      controller.setFlightMode(FlightControlMode.acro);
      controller.setPosition(tower.x, tower.y, tower.height + 30.0);
      controller.setManualInput(throttle: -1.0);

      var minZ = double.infinity;
      Vec3? impact;
      for (var i = 0; i < 400; i++) {
        controller.update(0.016);
        minZ = min(minZ, controller.z);
        if (controller.status == SimulatorStatus.crashed) {
          impact = Vec3(controller.x, controller.y, controller.z);
          break;
        }
      }

      expect(
        minZ,
        greaterThanOrEqualTo(tower.height - 0.5),
        reason: 'O CCD 3D deve parar o drone no topo da torre',
      );
      if (impact != null) {
        final dist = sqrt(
          pow(impact.x - tower.x, 2) + pow(impact.y - tower.y, 2),
        );
        expect(
          dist,
          lessThan(tower.radius + 1.0),
          reason: 'O drone não deve ser ejetado lateralmente pelo topo',
        );
      }
    });
  });
}

double pow2(double v) => v * v;

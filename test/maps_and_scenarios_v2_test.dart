import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:drone_simulator/models/race_course.dart';
import 'package:drone_simulator/simulation/flight_physics.dart';

void main() {
  group('Bloco A v2 — mapas e cenários', () {
    test('6 mapas disponíveis preservam os 3 ids antigos e adicionam 3 novos',
        () {
      final maps = FlightMap.availableMaps;
      expect(maps.length, 6);
      expect(FlightMap.predefinedTakeoffLocations.length, 6);
      expect(maps.map((m) => m.id).toList(), [
        'distrito_urbano',
        'parque_florestal',
        'canion_represa',
        'bando_industrial',
        'porto_costeiro',
        'vale_alpino',
      ]);
      expect(FlightMap.portoCosteiro.radiusMeters, 850.0);
      expect(FlightMap.portoCosteiro.warningRadiusMeters, 780.0);
      expect(FlightMap.portoCosteiro.maxAltitudeMeters, 150.0);
      expect(FlightMap.valeAlpino.radiusMeters, 800.0);
      expect(FlightMap.valeAlpino.warningRadiusMeters, 730.0);
      expect(FlightMap.valeAlpino.maxAltitudeMeters, 160.0);
      expect(FlightMap.bandoIndustrial.radiusMeters, 500.0);
      expect(FlightMap.bandoIndustrial.warningRadiusMeters, 450.0);
      expect(FlightMap.bandoIndustrial.maxAltitudeMeters, 120.0);
    });

    test('categorias recomendadas e badges dos 6 mapas', () {
      expect(FlightMap.dronePark.recommendedModes,
          [MapCategory.mixed, MapCategory.missions]);
      expect(FlightMap.dronePark.badgeText, '500m · Urbano');
      expect(FlightMap.aeroclube.recommendedModes,
          [MapCategory.freeFlight, MapCategory.missions]);
      expect(FlightMap.aeroclube.badgeText, '550m · Natureza');
      expect(FlightMap.fpvArena.recommendedModes,
          [MapCategory.fpv, MapCategory.freeFlight]);
      expect(FlightMap.fpvArena.badgeText, '600m · FPV & Água');
      expect(FlightMap.bandoIndustrial.recommendedModes, [MapCategory.fpv]);
      expect(FlightMap.bandoIndustrial.badgeText, '500m · Bando FPV');
      expect(FlightMap.portoCosteiro.recommendedModes,
          [MapCategory.missions, MapCategory.freeFlight]);
      expect(FlightMap.portoCosteiro.badgeText, '850m · Longo Alcance');
      expect(FlightMap.valeAlpino.recommendedModes,
          [MapCategory.freeFlight, MapCategory.missions]);
      expect(FlightMap.valeAlpino.badgeText, '800m · Panorâmico');
    });

    test('porto tem POIs em 80m, 210m, 420m, 640m e 750m', () {
      final map = FlightMap.portoCosteiro;
      final distances = {
        for (final poi in map.pois)
          poi.id: FlightMap.latLngToMeters(poi.position, map.center),
      };
      expect(distances.keys,
          containsAll(['p80', 'p210', 'farol', 'cargueiro', 'ilha']));
      expect(distances['p80']!.distance, closeTo(80, 2));
      expect(distances['p210']!.distance, closeTo(210, 2));
      expect(distances['farol']!.distance, closeTo(420, 2));
      expect(distances['cargueiro']!.distance, closeTo(640, 2));
      expect(distances['ilha']!.distance, closeTo(750, 2));
    });

    test('geração determinística e zona segura de 28m ao redor do Home', () {
      for (final map in FlightMap.predefinedTakeoffLocations) {
        final a = WorldGenerator.generateFor(map);
        final b = WorldGenerator.generateFor(map);
        expect(a.length, b.length);
        for (var i = 0; i < a.length; i++) {
          expect(a[i].id, b[i].id);
          expect(a[i].x, b[i].x);
          expect(a[i].y, b[i].y);
          expect(a[i].height, b[i].height);
          expect(a[i].baseHeight, b[i].baseHeight);

          final probeZ = a[i].baseHeight > 0 ? a[i].baseHeight : 0.0;
          expect(
            a[i].collidesAt(0, 0, 28.0, probeZ),
            false,
            reason: '${map.id}: ${a[i].id} invade o Home (28m)',
          );
        }
      }
    });

    test(
        'bridgeDeck deixa passar por baixo, empurra para baixo e pousa no topo',
        () {
      final map = FlightMap.fpvArena;
      final deck = WorldGenerator.generateFor(map)
          .firstWhere((o) => o.type == ObstacleType.bridgeDeck);
      expect(deck.baseHeight, greaterThanOrEqualTo(10.0));
      expect(deck.isWalkableRoof, true);

      const radius = 0.6;
      // Abaixo do vão: passa livremente.
      expect(
        deck.collidesAt(deck.x, deck.y, radius, deck.baseHeight - radius - 0.5),
        false,
      );
      // Dentro da espessura do convés: colide.
      expect(
        deck.collidesAt(deck.x, deck.y, radius, deck.baseHeight + 0.5),
        true,
      );
      // Acima do topo: livre para pousar.
      expect(deck.collidesAt(deck.x, deck.y, radius, deck.height), false);

      final resolved = deck.resolve(
        deck.x,
        deck.y,
        radius,
        deck.baseHeight - 0.2,
      );
      expect(resolved.pushedDown, true);
      expect(resolved.z, closeTo(deck.baseHeight - radius, 1e-6));

      // Pouso real sobre a ponte via física.
      final physics = FlightPhysics(initialMap: map);
      physics.takeoff();
      physics.syncExternal(
        east: deck.x,
        north: deck.y,
        altitude: deck.height + 10.0,
        heading: 0.0,
      );
      physics.setManualInput(-1.0, 0.0, 0.0, 0.0);
      for (var i = 0; i < 500; i++) {
        physics.update(0.016);
        if (physics.state.altitude <= deck.height + 0.01) break;
      }
      expect(physics.state.altitude, closeTo(deck.height, 0.4));
      expect(physics.state.isCrashed, false);
    });

    test('containers e navio cargueiro são tetos caminháveis', () {
      final industrial = WorldGenerator.generateFor(FlightMap.bandoIndustrial);
      final containers =
          industrial.where((o) => o.type == ObstacleType.container).toList();
      expect(containers, isNotEmpty);
      for (final container in containers) {
        expect(container.isWalkableRoof, true);
        expect(
          container.collidesAt(
            container.x,
            container.y,
            0.6,
            container.height,
          ),
          false,
        );
      }

      final harbor = WorldGenerator.generateFor(FlightMap.portoCosteiro);
      final ship =
          harbor.firstWhere((o) => o.type == ObstacleType.ship && !o.isMoving);
      expect(ship.isWalkableRoof, true);
      expect(ship.coversPoint(ship.x, ship.y), true);

      final physics = FlightPhysics(initialMap: FlightMap.portoCosteiro);
      physics.takeoff();
      physics.syncExternal(
        east: ship.x,
        north: ship.y,
        altitude: ship.height + 10.0,
        heading: 0.0,
      );
      physics.setManualInput(-1.0, 0.0, 0.0, 0.0);
      for (var i = 0; i < 500; i++) {
        physics.update(0.016);
        if (physics.state.altitude <= ship.height + 0.01) break;
      }
      expect(physics.state.altitude, closeTo(ship.height, 0.4));
      expect(physics.state.isCrashed, false);
    });

    test('cenários industrial, harbor e alpine geram geometria própria', () {
      expect(WorldGenerator.scenarioFor(FlightMap.bandoIndustrial),
          WorldScenario.industrial);
      expect(WorldGenerator.scenarioFor(FlightMap.portoCosteiro),
          WorldScenario.harbor);
      expect(WorldGenerator.scenarioFor(FlightMap.valeAlpino),
          WorldScenario.alpine);

      final industrial = WorldGenerator.generateFor(FlightMap.bandoIndustrial);
      expect(industrial.where((o) => o.type == ObstacleType.bridgeDeck).length,
          greaterThanOrEqualTo(2));
      expect(industrial.where((o) => o.type == ObstacleType.container),
          isNotEmpty);
      expect(
        industrial.any((o) => o.height >= 60.0),
        true,
        reason: 'Industrial precisa de chaminés altas',
      );

      final harbor = WorldGenerator.generateFor(FlightMap.portoCosteiro);
      expect(
          harbor.where((o) => o.type == ObstacleType.lighthouse), isNotEmpty);
      expect(harbor.where((o) => o.type == ObstacleType.ship), isNotEmpty);
      expect(WorldGenerator.waterZonesFor(FlightMap.portoCosteiro), isNotEmpty);
      final farol = harbor.firstWhere((o) => o.type == ObstacleType.lighthouse);
      expect(
        math.sqrt(farol.x * farol.x + farol.y * farol.y),
        closeTo(420, 2),
      );
      final alpine = WorldGenerator.generateFor(FlightMap.valeAlpino);
      expect(
          alpine.where((o) => o.type == ObstacleType.bridgeDeck), isNotEmpty);
      expect(WorldGenerator.waterZonesFor(FlightMap.valeAlpino), isNotEmpty);
      expect(alpine.where((o) => o.type == ObstacleType.tower).length,
          greaterThanOrEqualTo(2));
    });

    test('RaceCourse e FreestyleChallenge existem nos novos mapas', () {
      for (final map in [
        FlightMap.bandoIndustrial,
        FlightMap.portoCosteiro,
        FlightMap.valeAlpino,
      ]) {
        final course = RaceCourse.forMap(map);
        expect(course.mapId, map.id);
        expect(course.gates.length, 10);
        final obstacles = WorldGenerator.generateFor(map);
        for (final gate in course.gates) {
          expect(gate.z, inInclusiveRange(8.0, 45.0));
          for (final obstacle in obstacles) {
            if (obstacle.collidesAt(gate.x, gate.y, gate.radius)) {
              expect(gate.z, greaterThan(obstacle.height),
                  reason: '${map.id} gate ${gate.index} em ${obstacle.id}');
            }
          }
        }

        final challenge = FreestyleChallenge.forMapId(map.id);
        expect(challenge.mapId, map.id);
        expect(challenge.targetScore, greaterThan(0.0));
      }
    });

    test('obstaclesJson expõe geofence, altitude e noFlyZones reais', () {
      final map = FlightMap.dronePark;
      final data =
          jsonDecode(WorldGenerator.obstaclesJson(map)) as Map<String, dynamic>;

      expect(data['geofenceRadiusMeters'], map.radiusMeters);
      expect(data['maxAltitudeMeters'], map.maxAltitudeMeters);

      final zones = data['noFlyZones'] as List<dynamic>;
      expect(zones.length, map.noFlyZones.length);
      expect(zones, isNotEmpty);

      final zone = zones.first as Map<String, dynamic>;
      final nfz = map.noFlyZones.first;
      final offset = FlightMap.latLngToMeters(nfz.center, map.center);

      expect(zone['id'], nfz.id);
      expect(zone['name'], nfz.name);
      expect(zone['label'], nfz.name);
      expect(zone['radius'], nfz.radiusMeters);
      expect(zone['x'], closeTo(offset.dx, 1.0));
      expect(zone['y'], closeTo(offset.dy, 1.0));
      expect(zone['x'], closeTo(120.0, 2.0));
      expect(zone['y'], closeTo(-280.0, 2.0));
    });

    test('obstaclesJson retorna noFlyZones vazio quando o mapa não tem NFZ',
        () {
      final map = FlightMap.aeroclube;
      final data =
          jsonDecode(WorldGenerator.obstaclesJson(map)) as Map<String, dynamic>;
      expect(data['noFlyZones'], isEmpty);
      expect(data['geofenceRadiusMeters'], map.radiusMeters);
      expect(data['maxAltitudeMeters'], map.maxAltitudeMeters);
    });
  });
}

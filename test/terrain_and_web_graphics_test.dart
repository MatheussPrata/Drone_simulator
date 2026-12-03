import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:drone_simulator/models/drone_profile.dart';
import 'package:drone_simulator/models/radio.dart';
import 'package:drone_simulator/models/workshop.dart';
import 'package:drone_simulator/models/workshop_parts.dart';
import 'package:drone_simulator/services/records_repository.dart';
import 'package:drone_simulator/simulation/flight_physics.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TerrainElevation & sincronização física 3D', () {
    test('Home (0, 0) é exatamente plano (0.0 m) em todos os 6 cenários', () {
      for (final scenario in WorldScenario.values) {
        expect(
          TerrainElevation.heightAt(scenario, 0.0, 0.0),
          0.0,
          reason: '${scenario.name} deve ter elevação 0 em (0,0)',
        );
        expect(
          TerrainElevation.solidGroundHeightAt(scenario, 0.0, 0.0),
          0.0,
        );
      }
    });

    test('bacias submersas das 4 zonas de água são negativas e solo sólido >= 0',
        () {
      const waterCenters = <(WorldScenario, double, double, String)>[
        (WorldScenario.forest, 155.0, 165.0, 'forest_pond'),
        (WorldScenario.canyon, 10.0, -350.0, 'canyon_reservoir'),
        (WorldScenario.harbor, 0.0, -450.0, 'harbor_bay'),
        (WorldScenario.alpine, -220.0, -180.0, 'alpine_lake'),
      ];

      for (final (scenario, x, y, label) in waterCenters) {
        final raw = TerrainElevation.heightAt(scenario, x, y);
        final solid = TerrainElevation.solidGroundHeightAt(scenario, x, y);
        expect(
          raw,
          lessThan(-0.5),
          reason: 'Bacia submersa $label deve estar abaixo do nível zero',
        );
        expect(
          solid,
          0.0,
          reason: 'solidGroundHeightAt em $label deve ser clampado em 0.0',
        );
      }
    });

    test('todos os 6 mapas possuem relevo 3D real, determinismo e lookup por nome',
        () {
      for (final scenario in WorldScenario.values) {
        var maxH = 0.0;
        for (var x = -800.0; x <= 800.0; x += 50.0) {
          for (var y = -800.0; y <= 800.0; y += 50.0) {
            final h1 = TerrainElevation.heightAt(scenario, x, y);
            final h2 = TerrainElevation.heightAt(scenario, x, y);
            final byName =
                TerrainElevation.heightAtByName(scenario.name, x, y);
            expect(h1, h2);
            expect(byName, h1);
            if (h1 > maxH) maxH = h1;
            if (h1 >= 0.0) {
              expect(
                TerrainElevation.solidGroundHeightAt(scenario, x, y),
                h1,
              );
            }
          }
        }
        expect(
          maxH,
          greaterThan(10.0),
          reason: '${scenario.name} precisa de relevo positivo > 10m',
        );
        if (scenario == WorldScenario.alpine ||
            scenario == WorldScenario.canyon) {
          expect(
            maxH,
            greaterThan(60.0),
            reason: '${scenario.name} deve ter encostas/picos altos (> 60m)',
          );
        }
      }
    });

    test('SimulatorController respeita elevação do terreno e precedência de telhado',
        () async {
      final repo = RecordsRepository(
        store: InMemoryKeyValueStore(),
        devUnlockAll: true,
      );
      await repo.loadAll();

      final controller = SimulatorController(records: repo);
      addTearDown(controller.dispose);

      controller.configureSession(
        mode: SimulatorMode.freeFlight,
        map: FlightMap.valeAlpino,
        profile: DroneProfile.mini249g,
        flightMode: FlightControlMode.stabilized,
        timeOfDay: TimeOfDayPreset.day,
      );

      final alpineObstacles = WorldGenerator.generateFor(FlightMap.valeAlpino);
      double? sampleX;
      double? sampleY;
      double expectedTerrain = 0.0;

      for (var x = -520.0; x <= 520.0 && sampleX == null; x += 25.0) {
        for (var y = -520.0; y <= 520.0; y += 25.0) {
          final h =
              TerrainElevation.solidGroundHeightAt(WorldScenario.alpine, x, y);
          if (h > 12.0 && !alpineObstacles.any((o) => o.coversPoint(x, y))) {
            sampleX = x;
            sampleY = y;
            expectedTerrain = h;
            break;
          }
        }
      }

      expect(sampleX, isNotNull);
      expect(sampleY, isNotNull);

      controller.setPosition(sampleX!, sampleY!, 60.0);
      expect(controller.currentGroundHeightM, closeTo(expectedTerrain, 0.01));

      // Troca para o Distrito Urbano e valida precedência do telhado caminhável.
      controller.configureSession(
        mode: SimulatorMode.freeFlight,
        map: FlightMap.dronePark,
        profile: DroneProfile.mini249g,
        flightMode: FlightControlMode.stabilized,
        timeOfDay: TimeOfDayPreset.day,
      );
      final urbanObstacles = WorldGenerator.generateFor(FlightMap.dronePark);
      final walkableBuilding = urbanObstacles.firstWhere(
        (o) => o.isWalkableRoof && o.height > 8.0,
      );
      controller.setPosition(
        walkableBuilding.x,
        walkableBuilding.y,
        walkableBuilding.height + 10.0,
      );
      expect(
        controller.currentGroundHeightM,
        closeTo(walkableBuilding.height, 0.01),
      );
    });
  });

  group('Upgrade gráfico & bridge Web em assets/scene3d/index.html', () {
    test('contém pipeline PBR, céu GLSL, água animada, relevo 3D e bridge Web',
        () {
      final html = File('assets/scene3d/index.html').readAsStringSync();

      const requiredTokens = <String>[
        'THREE.PMREMGenerator',
        'THREE.sRGBEncoding',
        'skyDome',
        'waterUniforms',
        'function terrainHeightAt(',
        'function rebuildTerrainMesh(',
        'vertexColors: true',
        'cloudsGroup',
        'windsockPivot',
        'droneSimCall',
        'droneSimReady',
        "'industrial'",
        "'harbor'",
        "'alpine'",
      ];

      for (final token in requiredTokens) {
        expect(
          html.contains(token),
          isTrue,
          reason: 'assets/scene3d/index.html deve conter $token',
        );
      }

      expect(html.contains('http://'), isFalse);
      expect(html.contains('https://'), isFalse);
    });
  });

  group('RecordsRepository devUnlockAll & bloqueio padrão de campanha', () {
    test('devUnlockAll: true libera todos os mapas, drones, peças e rádios',
        () async {
      final repo = RecordsRepository(
        store: InMemoryKeyValueStore(),
        devUnlockAll: true,
      );
      await repo.loadAll();

      for (final map in FlightMap.availableMaps) {
        expect(repo.isMapUnlockedInCampaign(map.id), isTrue);
      }
      for (final drone in WorkshopCatalog.all) {
        expect(repo.isDroneUnlockedInCampaign(drone.id), isTrue);
      }
      for (final part in WorkshopPartsCatalog.motors) {
        expect(repo.isPartUnlockedInCampaign(part.id), isTrue);
      }
      for (final part in WorkshopPartsCatalog.propellers) {
        expect(repo.isPartUnlockedInCampaign(part.id), isTrue);
      }
      for (final part in WorkshopPartsCatalog.cameras) {
        expect(repo.isPartUnlockedInCampaign(part.id), isTrue);
      }
      for (final part in WorkshopPartsCatalog.batteries) {
        expect(repo.isPartUnlockedInCampaign(part.id), isTrue);
      }
      for (final part in WorkshopPartsCatalog.gpsModules) {
        expect(repo.isPartUnlockedInCampaign(part.id), isTrue);
      }
      for (final decal in WorkshopPartsCatalog.decals) {
        expect(repo.isPartUnlockedInCampaign(decal.id), isTrue);
      }
      for (final radio in RadioCatalog.all) {
        expect(repo.isRadioUnlockedInCampaign(radio.id), isTrue);
      }
    });

    test('devUnlockAll: false mantém Vale Alpino bloqueado inicialmente na campanha',
        () async {
      final repo = RecordsRepository(
        store: InMemoryKeyValueStore(),
        devUnlockAll: false,
      );
      await repo.loadAll();

      expect(
        repo.isMapUnlockedInCampaign(FlightMap.valeAlpino.id),
        isFalse,
      );
    });
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:drone_simulator/models/campaign_progression.dart';
import 'package:drone_simulator/models/flight_map.dart';
import 'package:drone_simulator/models/mission_objective.dart';
import 'package:drone_simulator/models/radio.dart';
import 'package:drone_simulator/models/workshop.dart';
import 'package:drone_simulator/models/workshop_parts.dart';
import 'package:drone_simulator/services/mission_catalog_service.dart';
import 'package:drone_simulator/simulation/mission_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MissionObjective & CampaignMissionDef', () {
    test('todos os 8 MissionObjectiveType convertem para MissionCheckpoint', () {
      final expectedActions = <MissionObjectiveType, CheckpointAction>{
        MissionObjectiveType.reachWaypoint: CheckpointAction.flyThrough,
        MissionObjectiveType.stealthNfz: CheckpointAction.flyThrough,
        MissionObjectiveType.hoverInspect: CheckpointAction.hover,
        MissionObjectiveType.precisionLand: CheckpointAction.land,
        MissionObjectiveType.returnHome: CheckpointAction.land,
        MissionObjectiveType.pickupCargo: CheckpointAction.pickupCargo,
        MissionObjectiveType.deliverCargo: CheckpointAction.dropoffCargo,
        MissionObjectiveType.filmSubject: CheckpointAction.filmSubject,
      };

      for (final type in MissionObjectiveType.values) {
        final obj = MissionObjective(
          id: 'obj_${type.name}',
          type: type,
          label: 'Passo ${type.name}',
          x: 15,
          y: 25,
          z: 12,
        );
        final cp = obj.toCheckpoint(0);
        expect(cp.effectiveAction, expectedActions[type]);
        final roundTrip = MissionObjective.fromJson(obj.toJson());
        expect(roundTrip.type, type);
        expect(roundTrip.label, obj.label);
      }
    });

    test('CampaignMissionDef calcula estrelas por tempo e converte para AerialMission',
        () {
      const def = CampaignMissionDef(
        id: 'test_mission',
        chapterId: 'cap1_distrito_urbano',
        order: 1,
        mapId: 'distrito_urbano',
        name: 'Teste',
        description: 'Desc',
        kind: MissionKind.noFlyPatrol,
        twoStarMaxSeconds: 90,
        threeStarMaxSeconds: 60,
        objectives: [
          MissionObjective(
            id: 'o1',
            type: MissionObjectiveType.stealthNfz,
            label: 'Ponto 1',
            x: 10,
            y: 10,
            z: 12,
          ),
          MissionObjective(
            id: 'o2',
            type: MissionObjectiveType.returnHome,
            label: 'Base',
            x: 0,
            y: 0,
            z: 0.5,
          ),
        ],
      );

      expect(def.starsForTime(55), 3);
      expect(def.starsForTime(80), 2);
      expect(def.starsForTime(120), 1);

      final aerial = def.toAerialMission();
      expect(aerial.id, 'test_mission');
      expect(aerial.forbidNoFlyZone, isTrue);
      expect(aerial.checkpoints.length, 2);
      expect(aerial.checkpoints.last.requireLanding, isTrue);
    });
  });

  group('Integridade de assets/missions/campaign_v1.json', () {
    test('todas as referências de capítulo, mapa e itens existem nos catálogos', () {
      final raw = File('assets/missions/campaign_v1.json').readAsStringSync();
      final missions = CampaignMissionDef.listFromJsonString(raw);
      expect(missions, isNotEmpty);

      final chapterIds = CampaignCatalog.chapters.map((c) => c.id).toSet();
      final mapIds = FlightMap.availableMaps.map((m) => m.id).toSet();
      final knownContentIds = <String>{
        ...mapIds,
        ...WorkshopCatalog.all.map((d) => d.id),
        ...WorkshopPartsCatalog.motors.map((p) => p.id),
        ...WorkshopPartsCatalog.propellers.map((p) => p.id),
        ...WorkshopPartsCatalog.cameras.map((p) => p.id),
        ...WorkshopPartsCatalog.batteries.map((p) => p.id),
        ...WorkshopPartsCatalog.gpsModules.map((p) => p.id),
        ...WorkshopPartsCatalog.decals.map((p) => p.id),
        ...RadioCatalog.all.map((r) => r.id),
      };

      final missionIds = <String>{};
      for (final m in missions) {
        expect(missionIds.add(m.id), isTrue, reason: 'ID duplicado: ${m.id}');
        expect(chapterIds.contains(m.chapterId), isTrue,
            reason: 'Capítulo inválido em ${m.id}: ${m.chapterId}');
        expect(mapIds.contains(m.mapId), isTrue,
            reason: 'Mapa inválido em ${m.id}: ${m.mapId}');
        expect(m.objectives, isNotEmpty,
            reason: 'Missão ${m.id} sem objetivos');

        for (final unlockId in [...m.unlockedIds, ...m.grantedItemIds]) {
          expect(knownContentIds.contains(unlockId), isTrue,
              reason: 'ID de recompensa desconhecido em ${m.id}: $unlockId');
        }
      }

      for (final ch in CampaignCatalog.chapters) {
        for (final mid in ch.missionIds) {
          expect(missionIds.contains(mid), isTrue,
              reason: 'Missão $mid de ${ch.id} ausente em campaign_v1.json');
        }
      }
    });

    test('MissionCatalogService carrega JSON e aplica overrides OTA', () async {
      final svc = MissionCatalogService.instance;
      svc.resetForTest();
      await svc.ensureLoaded();
      expect(svc.isLoaded, isTrue);
      expect(svc.allMissions.length, greaterThanOrEqualTo(7));
      expect(svc.missionsForChapter('cap1_distrito_urbano').length, 2);

      final resolved = svc.resolveAerialMission('circuit_4gates');
      expect(resolved, isNotNull);
      expect(resolved!.checkpoints.length, 4);

      svc.applyRemoteMissions(const [
        CampaignMissionDef(
          id: 'ota_bonus_1',
          chapterId: 'cap1_distrito_urbano',
          order: 99,
          mapId: 'distrito_urbano',
          name: 'Missão OTA',
          description: 'Contrato extra via servidor',
          kind: MissionKind.waypointRoute,
          objectives: [
            MissionObjective(
              id: 'ota_o1',
              type: MissionObjectiveType.reachWaypoint,
              label: 'Alvo OTA',
              x: 20,
              y: 20,
              z: 12,
            ),
          ],
        ),
      ]);
      expect(svc.missionById('ota_bonus_1')?.name, 'Missão OTA');
      svc.resetForTest();
    });
  });
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drone_simulator/models/drone_profile.dart';
import 'package:drone_simulator/models/mission_objective.dart';
import 'package:drone_simulator/services/mission_catalog_service.dart';
import 'package:drone_simulator/services/records_repository.dart';
import 'package:drone_simulator/services/remote_catalog_service.dart';
import 'package:drone_simulator/simulation/daily_contract_generator.dart';
import 'package:drone_simulator/simulation/mission_manager.dart';
import 'package:drone_simulator/ui/screens/home_menu_screen.dart';
import 'package:drone_simulator/ui/screens/workshop_screen.dart';
import 'package:drone_simulator/ui/widgets/campaign_missions_tab.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> configure640x360(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(640, 360));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  group('Fases 3, 4 e 5 — Campanha UI, Bloqueios na Oficina, Contratos & OTA',
      () {
    testWidgets(
        'HomeMenuScreen alterna para aba CAMPANHA em 640x360 sem overflow',
        (tester) async {
      await configure640x360(tester);
      MissionCatalogService.instance.resetForTest();
      final repo = RecordsRepository(
        store: InMemoryKeyValueStore(),
        infiniteCoins: false,
      );
      await repo.loadAll();

      await tester.pumpWidget(
        MaterialApp(
          home: HomeMenuScreen(recordsRepository: repo),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home_tab_campaign')), findsOneWidget);
      expect(find.byKey(const Key('home_tab_free_flight')), findsOneWidget);

      await tester.tap(find.byKey(const Key('home_tab_campaign')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('campaign_pilot_card')), findsOneWidget);
      expect(
          find.byKey(const Key('campaign_daily_contract_card')), findsOneWidget);
      final cap1 =
          find.byKey(const Key('campaign_chapter_cap1_distrito_urbano'));
      await tester.scrollUntilVisible(
        cap1,
        80,
        scrollable: find
            .descendant(
              of: find.byType(CampaignMissionsTab),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(cap1, findsOneWidget);
      expect(
        find.byKey(const Key('btn_campaign_start_mission')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'WorkshopScreen bloqueia drone de campanha e libera após concluir missão',
        (tester) async {
      await configure640x360(tester);
      final repo = RecordsRepository(
        store: InMemoryKeyValueStore(),
        infiniteCoins: false,
      );
      await repo.loadAll();
      await repo.addCoins(1000);

      await tester.pumpWidget(
        MaterialApp(
          home: WorkshopScreen(
            records: repo,
            initialTuning: const DroneTuning(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Seleciona cine_whoop (requer concluir circuit_4gates)
      final droneList = find.byType(ListView).first;
      await tester.drag(droneList, const Offset(0, -50));
      await tester.pumpAndSettle();
      final cineCard = find.byKey(const Key('workshop_drone_card_cine_whoop'));
      await tester.tap(cineCard);
      await tester.pumpAndSettle();

      // Botão principal exibe cadeado de campanha e não abre diálogo de compra.
      await tester.tap(find.byKey(const Key('workshop_action_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('workshop_purchase_confirm_dialog')),
        findsNothing,
      );
      expect(find.byType(SnackBar), findsOneWidget);

      // Conclui circuit_4gates com 1 estrela -> libera cine_whoop!
      await repo.recordCampaignMissionResult(
        missionId: 'circuit_4gates',
        stars: 1,
        xpEarned: 60,
        newlyUnlockedIds: const <String>['cine_whoop'],
      );
      expect(repo.isDroneUnlockedInCampaign('cine_whoop'), isTrue);
    });

    test('DailyContractGenerator é determinístico por data e mapas liberados',
        () {
      final d1 = DailyContractGenerator.generateForDate(
        DateTime(2026, 12, 1),
        unlockedMapIds: const ['distrito_urbano', 'porto_costeiro'],
      );
      final d2 = DailyContractGenerator.generateForDate(
        DateTime(2026, 12, 1),
        unlockedMapIds: const ['distrito_urbano', 'porto_costeiro'],
      );
      final dOther = DailyContractGenerator.generateForDate(
        DateTime(2026, 12, 2),
        unlockedMapIds: const ['distrito_urbano', 'porto_costeiro'],
      );

      expect(d1.id, 'daily_20261201');
      expect(d1.mission.name, d2.mission.name);
      expect(d1.bonusCoins, d2.bonusCoins);
      expect(dOther.id, 'daily_20261202');
      expect(d1.mission.objectives.length, 3);
    });

    test('RemoteCatalogService decodifica e aplica campaignMissions via OTA',
        () {
      MissionCatalogService.instance.resetForTest();
      final raw = jsonEncode({
        'schemaVersion': 1,
        'catalogVersion': '2026.12.01-ota',
        'updatedAt': '2026-12-01T18:00:00Z',
        'campaignMissions': [
          const CampaignMissionDef(
            id: 'ota_special_event',
            chapterId: 'cap1_distrito_urbano',
            order: 50,
            mapId: 'distrito_urbano',
            name: 'Evento Especial OTA',
            description: 'Missão baixada dinamicamente.',
            kind: MissionKind.waypointRoute,
            objectives: [
              MissionObjective(
                id: 'o1',
                type: MissionObjectiveType.reachWaypoint,
                label: 'Ponto OTA',
                x: 20,
                y: 20,
                z: 15,
              ),
            ],
          ).toJson(),
        ],
      });

      final payload = RemoteCatalogService.decodePayload(raw);
      expect(payload.campaignMissions.length, 1);
      RemoteCatalogService().applyPayloadToCatalogs(payload);
      expect(
        MissionCatalogService.instance.missionById('ota_special_event')?.name,
        'Evento Especial OTA',
      );
      MissionCatalogService.instance.resetForTest();
    });
  });
}

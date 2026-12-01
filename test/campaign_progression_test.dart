import 'dart:convert';

import 'package:drone_simulator/models/campaign_progression.dart';
import 'package:drone_simulator/services/records_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('1. CampaignCatalog.validateBalance', () {
    test('campanha é balanceada e não reporta problemas', () {
      expect(CampaignCatalog.validateBalance(), isTrue);
      expect(CampaignCatalog.balanceIssues(), isEmpty);
      expect(
        CampaignCatalog.balanceIssues().map((issue) => issue.toString()),
        isEmpty,
      );
    });

    test('campanha possui 5 capítulos ordenados do 1 ao 5', () {
      final chapters = CampaignCatalog.orderedChapters;
      expect(chapters.length, 5);
      for (var i = 0; i < chapters.length; i++) {
        expect(chapters[i].order, i + 1);
        expect(chapters[i].missionIds, isNotEmpty);
      }
      expect(
        chapters.map((chapter) => chapter.id),
        <String>[
          'cap1_distrito_urbano',
          'cap2_porto_costeiro',
          'cap3_bando_industrial',
          'cap4_canyon_represa',
          'cap5_vale_alpino',
        ],
      );
      expect(CampaignCatalog.chapterById('cap3_bando_industrial'), isNotNull);
      expect(CampaignCatalog.chapterById('cap9_inexistente'), isNull);
      expect(
        CampaignCatalog.allMissionIds,
        containsAll(<String>[
          'circuit_4gates',
          'perimeter_scan',
          'porto_long_range',
          'industrial_slalom',
          'fpv_slalom',
          'runway_run',
          'alpine_panorama',
        ]),
      );
    });

    test('requisito de capítulo aponta para missão de capítulo anterior', () {
      final chapters = CampaignCatalog.orderedChapters;
      for (final chapter in chapters) {
        final requirement = chapter.unlockRequirement;
        if (requirement.type != UnlockRequirementType.missionCompleted) {
          continue;
        }
        final owner = chapters.firstWhere(
          (candidate) => candidate.missionIds.contains(requirement.missionId),
          orElse: () => throw StateError(
            'missão inexistente referenciada: ${requirement.missionId}',
          ),
        );
        expect(
          owner.order,
          lessThan(chapter.order),
          reason: '${chapter.id} depende de uma missão posterior',
        );
      }
    });

    test('simulação pessimista abre os 5 capítulos sem soft-lock', () {
      var progress = PilotProgress.empty();
      var coins = 0;

      for (final chapter in CampaignCatalog.orderedChapters) {
        expect(
          chapter.isUnlocked(progress),
          isTrue,
          reason: '${chapter.id} deveria estar liberado neste ponto',
        );

        var cost = 0;
        for (final contentId in chapter.requiredContentIds) {
          final content = CampaignCatalog.contentById(contentId);
          expect(content, isNotNull,
              reason: 'conteúdo desconhecido: $contentId');
          expect(
            content!.requirement.isSatisfiedBy(
              progress,
              alreadyOwned: content.ownedByDefault,
            ),
            isTrue,
            reason: '$contentId obrigatório ainda bloqueado em ${chapter.id}',
          );
          cost += content.priceCoins;
        }
        expect(
          coins,
          greaterThanOrEqualTo(cost),
          reason: 'moedas insuficientes em ${chapter.id}',
        );
        coins -= cost;

        for (final missionId in chapter.missionIds) {
          progress = progress.recordMissionCompletion(
            missionId: missionId,
            stars: 1,
            xp: CampaignCatalog.missionXp,
          );
          coins += CampaignCatalog.missionCoins;
        }
        progress = progress.applyReward(chapter.reward);
        coins += chapter.reward.coins;

        // Mapas do capítulo precisam estar disponíveis quando ele abre.
        for (final mapId in chapter.mapIds) {
          expect(
            progress.isContentUnlocked(
              mapId,
              CampaignCatalog.requirementFor(mapId),
              alreadyOwned:
                  CampaignCatalog.contentById(mapId)?.ownedByDefault ?? false,
            ),
            isTrue,
            reason: 'mapa $mapId bloqueado em ${chapter.id}',
          );
        }
      }

      expect(
        progress.completedMissionIds.length,
        CampaignCatalog.allMissionIds.length,
      );
    });

    test('todo conteúdo fica acessível ao final do capítulo que o concede', () {
      var progress = PilotProgress.empty();
      for (final chapter in CampaignCatalog.orderedChapters) {
        for (final missionId in chapter.missionIds) {
          progress = progress.recordMissionCompletion(
            missionId: missionId,
            stars: 1,
            xp: CampaignCatalog.missionXp,
          );
        }
        progress = progress.applyReward(chapter.reward);

        for (final content in CampaignCatalog.contentUnlocks) {
          if (content.chapterId != chapter.id) continue;
          expect(
            progress.isContentUnlocked(
              content.contentId,
              content.requirement,
              alreadyOwned: content.ownedByDefault,
            ),
            isTrue,
            reason:
                '${content.contentId} inacessível ao final de ${chapter.id}',
          );
        }
      }
    });
  });

  group('2. UnlockRequirement', () {
    test('.always é satisfeito por qualquer progresso', () {
      const requirement = UnlockRequirement.always();
      expect(requirement.type, UnlockRequirementType.alwaysUnlocked);
      expect(requirement.missionId, isEmpty);
      expect(requirement.isSatisfiedBy(PilotProgress.empty()), isTrue);
      expect(
        requirement.describeRequirement(),
        'Disponível desde o início',
      );
    });

    test('.mission exige missão concluída com a nota mínima', () {
      const requirement =
          UnlockRequirement.mission('circuit_4gates', minStars: 2);
      expect(requirement.type, UnlockRequirementType.missionCompleted);
      expect(requirement.missionId, 'circuit_4gates');
      expect(requirement.minStars, 2);
      expect(requirement.isSatisfiedBy(PilotProgress.empty()), isFalse);

      final oneStar = PilotProgress.empty().recordMissionCompletion(
        missionId: 'circuit_4gates',
        stars: 1,
      );
      expect(requirement.isSatisfiedBy(oneStar), isFalse);

      final twoStars = oneStar.recordMissionCompletion(
        missionId: 'circuit_4gates',
        stars: 2,
      );
      expect(requirement.isSatisfiedBy(twoStars), isTrue);

      // Estrelas sem conclusão não bastam.
      final notCompleted = PilotProgress(missionStars: {'circuit_4gates': 3});
      expect(requirement.isSatisfiedBy(notCompleted), isFalse);

      // Missão inexistente nunca satisfaz o requisito.
      expect(
        const UnlockRequirement.mission('mission_inexistente')
            .isSatisfiedBy(twoStars),
        isFalse,
      );
      expect(
        requirement.describeRequirement(),
        contains('Circuito dos 4 Gates'),
      );
    });

    test('.stars usa o total de estrelas acumuladas na campanha', () {
      const requirement = UnlockRequirement.stars(3);
      expect(requirement.type, UnlockRequirementType.totalStars);
      expect(requirement.isSatisfiedBy(PilotProgress.empty()), isFalse);

      final progress = PilotProgress.empty()
          .recordMissionCompletion(missionId: 'a', stars: 2)
          .recordMissionCompletion(missionId: 'b', stars: 1);
      expect(progress.totalStars, 3);
      expect(requirement.isSatisfiedBy(progress), isTrue);
      expect(
        requirement.describeRequirement(),
        'Acumule 3 estrelas na campanha',
      );
    });

    test('.level usa o nível de piloto', () {
      const requirement = UnlockRequirement.level(5);
      expect(requirement.type, UnlockRequirementType.pilotLevel);
      expect(requirement.isSatisfiedBy(PilotProgress.empty()), isFalse);
      expect(requirement.isSatisfiedBy(PilotProgress(xp: 899)), isFalse);

      final levelFive = PilotProgress(xp: 900);
      expect(levelFive.level, 5);
      expect(requirement.isSatisfiedBy(levelFive), isTrue);
      expect(
        requirement.describeRequirement(),
        'Alcance o nível de piloto 5',
      );
    });

    test(
        'alreadyOwned=true libera o conteúdo mesmo com requisito não satisfeito',
        () {
      final empty = PilotProgress.empty();
      final requirements = <UnlockRequirement>[
        const UnlockRequirement.mission('mission_inexistente', minStars: 3),
        const UnlockRequirement.stars(99),
        const UnlockRequirement.level(7),
      ];

      for (final requirement in requirements) {
        expect(requirement.isSatisfiedBy(empty), isFalse);
        expect(requirement.isSatisfiedBy(empty, alreadyOwned: true), isTrue);
      }
    });

    test('devUnlockAll libera qualquer requisito', () {
      final dev = PilotProgress(devUnlockAll: true);
      expect(const UnlockRequirement.stars(99).isSatisfiedBy(dev), isTrue);
      expect(const UnlockRequirement.level(7).isSatisfiedBy(dev), isTrue);
      expect(const UnlockRequirement.mission('x').isSatisfiedBy(dev), isTrue);
    });

    test('toJson/fromJson preserva tipo, missão, estrelas, nível e descrição',
        () {
      const requirement = UnlockRequirement.mission(
        'porto_long_range',
        minStars: 2,
        description: 'Termine o voo longo',
      );
      final restored = UnlockRequirement.fromJson(requirement.toJson());
      expect(restored, requirement);
      expect(restored.hashCode, requirement.hashCode);
      expect(restored.typeName, 'missionCompleted');

      // Tipo desconhecido cai no fallback "sempre liberado".
      final unknown = UnlockRequirement.fromJson({'type': 'tipo_inexistente'});
      expect(unknown.type, UnlockRequirementType.alwaysUnlocked);
      expect(unknown.isSatisfiedBy(PilotProgress.empty()), isTrue);
    });
  });

  group('3. PilotProgress', () {
    test('level e rankTitle seguem os limiares de XP', () {
      expect(PilotProgress.empty().level, 1);
      expect(PilotProgress.empty().rankTitle, 'Piloto Novato');
      expect(PilotProgress(xp: 149).level, 1);
      expect(PilotProgress(xp: 150).level, 2);
      expect(PilotProgress(xp: 150).rankTitle, 'Piloto Aprendiz');
      expect(PilotProgress(xp: 349).level, 2);
      expect(PilotProgress(xp: 350).level, 3);
      expect(PilotProgress(xp: 350).rankTitle, 'Piloto de Voo');
      expect(PilotProgress(xp: 599).level, 3);
      expect(PilotProgress(xp: 600).level, 4);
      expect(PilotProgress(xp: 600).rankTitle, 'Piloto Operacional');
      expect(PilotProgress(xp: 899).level, 4);
      expect(PilotProgress(xp: 900).level, 5);
      expect(PilotProgress(xp: 900).rankTitle, 'Piloto Avançado');
      expect(PilotProgress(xp: 1249).level, 5);
      expect(PilotProgress(xp: 1250).level, 6);
      expect(PilotProgress(xp: 1250).rankTitle, 'Mestre do Voo');
      expect(PilotProgress(xp: 1599).level, 6);
      expect(PilotProgress(xp: 1600).level, 7);
      expect(PilotProgress(xp: 1600).rankTitle, 'Lenda do Ar');
      expect(PilotProgress(xp: 999999).level, 7);
      expect(PilotProgress(xp: 999999).rankTitle, 'Lenda do Ar');
    });

    test('XP negativo vira zero e xpToNextLevel fecha a progressão', () {
      expect(PilotProgress(xp: -50).xp, 0);
      expect(PilotProgress(xp: -50).level, 1);

      final progress = PilotProgress(xp: 200);
      expect(progress.xpToNextLevel, 150);
      expect(PilotProgress(xp: 5000).xpToNextLevel, 0);
    });

    test('totalStars soma as melhores notas por missão', () {
      final progress = PilotProgress.empty()
          .recordMissionCompletion(missionId: 'circuit_4gates', stars: 2)
          .recordMissionCompletion(missionId: 'perimeter_scan', stars: 3);

      expect(progress.totalStars, 5);
      expect(progress.starsForMission('circuit_4gates'), 2);
      expect(progress.starsForMission('perimeter_scan'), 3);
      expect(progress.starsForMission('missao_desconhecida'), 0);
      expect(progress.isMissionCompleted('circuit_4gates'), isTrue);
      expect(progress.isMissionCompleted('missao_pendente'), isFalse);
    });

    test('recordMissionCompletion mantém a maior nota e acumula XP', () {
      var progress = PilotProgress.empty().recordMissionCompletion(
        missionId: 'circuit_4gates',
        stars: 3,
        xp: 40,
      );
      expect(progress.starsForMission('circuit_4gates'), 3);
      expect(progress.xp, 40);

      progress = progress.recordMissionCompletion(
        missionId: 'circuit_4gates',
        stars: 1,
        xp: 40,
      );
      expect(progress.starsForMission('circuit_4gates'), 3);
      expect(progress.xp, 80);

      progress = progress.recordMissionCompletion(
        missionId: 'circuit_4gates',
        stars: 5,
        xp: 40,
      );
      expect(progress.starsForMission('circuit_4gates'), 3);
      expect(progress.xp, 120);

      progress = progress.recordMissionCompletion(
        missionId: 'perimeter_scan',
        stars: 1,
        xp: 10,
        unlockedContentIds: const ['cine_whoop', 'radio_sport_6ch'],
      );
      expect(progress.unlockedContentIds, contains('cine_whoop'));
      expect(progress.unlockedContentIds, contains('radio_sport_6ch'));
      expect(progress.completedMissionIds.length, 2);
      expect(progress.totalStars, 4);

      // Missão vazia é ignorada e XP negativo não é creditado.
      final unchanged = progress.recordMissionCompletion(
        missionId: '',
        stars: 3,
        xp: 50,
      );
      expect(unchanged.xp, progress.xp);
      expect(unchanged.completedMissionIds.length, 2);
      expect(
        progress
            .recordMissionCompletion(missionId: 'perimeter_scan', xp: -10)
            .xp,
        progress.xp,
      );
    });

    test('applyReward credita XP e libera conteúdo extra', () {
      const reward = CampaignReward(
        coins: 300,
        xp: 100,
        unlockedIds: ['radio_sport_6ch'],
        grantedItemIds: ['prop_2blade_eco'],
      );
      final progress = PilotProgress.empty().applyReward(reward);
      expect(progress.xp, 100);
      expect(progress.unlockedContentIds, contains('radio_sport_6ch'));
      expect(progress.unlockedContentIds, contains('prop_2blade_eco'));
      expect(reward.isEmpty, isFalse);
      expect(const CampaignReward().isEmpty, isTrue);
    });

    test('toJson/fromJson fazem round-trip completo', () {
      final original = PilotProgress(
        xp: 420,
        missionStars: const {
          'circuit_4gates': 3,
          'perimeter_scan': 2,
        },
        completedMissionIds: const {'circuit_4gates', 'perimeter_scan'},
        unlockedContentIds: const {'cine_whoop', 'prop_2blade_eco'},
      );

      final restored = PilotProgress.fromJson(original.toJson());
      expect(restored, original);
      expect(restored.hashCode, original.hashCode);
      expect(restored.level, original.level);
      expect(restored.rankTitle, original.rankTitle);
      expect(restored.totalStars, 5);
      expect(restored.starsForMission('circuit_4gates'), 3);
      expect(restored.unlockedContentIds, contains('prop_2blade_eco'));

      // devUnlockAll também é preservado no round-trip.
      final dev = PilotProgress(devUnlockAll: true);
      expect(PilotProgress.fromJson(dev.toJson()).devUnlockAll, isTrue);
    });

    test('fromJson saneia dados corrompidos', () {
      final dirty = PilotProgress.fromJson(<String, dynamic>{
        'xp': -10,
        'missionStars': {'m': 9, '': 2, 'bad': 'x'},
        'completedMissionIds': ['a', '', 3],
        'unlockedContentIds': ['b', ''],
        'devUnlockAll': 'sim',
      });

      expect(dirty.xp, 0);
      expect(dirty.missionStars, {'m': 3});
      expect(dirty.completedMissionIds, {'a'});
      expect(dirty.unlockedContentIds, {'b'});
      expect(dirty.devUnlockAll, isFalse);
    });
  });

  group('4. RecordsRepository: migração automática de saves v1', () {
    test('loadAll() migra missões concluídas e conteúdo já comprado', () async {
      final store = InMemoryKeyValueStore();
      await store.setString(
        RecordsRepository.storageKey,
        jsonEncode(<String, dynamic>{
          'distrito_urbano': <String, dynamic>{
            'mapId': 'distrito_urbano',
            'completedMissions': <String>['circuit_4gates'],
            'missionStars': <String, int>{'circuit_4gates': 2},
          },
          'porto_costeiro': <String, dynamic>{
            'mapId': 'porto_costeiro',
            'completedMissions': <String>['perimeter_scan'],
            'missionStars': <String, int>{'perimeter_scan': 1},
          },
        }),
      );
      await store.setString(
        RecordsRepository.workshopStorageKey,
        jsonEncode(<String, dynamic>{
          'coins': 800,
          'ownedDroneIds': <String>['cine_whoop'],
          'ownedPartIds': <String>['motor_eco_2004'],
          'radioState': <String, dynamic>{
            'ownedRadioIds': <String>['radio_sport_6ch'],
            'selectedRadioId': 'radio_sport_6ch',
            'upgradeLevelByRadioId': <String, int>{},
          },
        }),
      );

      final repo = RecordsRepository(store: store);
      await repo.loadAll();

      final progress = repo.pilotProgress;
      expect(progress.isMissionCompleted('circuit_4gates'), isTrue);
      expect(progress.starsForMission('circuit_4gates'), 2);
      expect(progress.isMissionCompleted('perimeter_scan'), isTrue);
      expect(progress.starsForMission('perimeter_scan'), 1);
      expect(progress.totalStars, 3);

      // Drones, peças e rádios já comprados ficam desbloqueados.
      expect(
        progress.unlockedContentIds,
        containsAll(<String>[
          'cine_whoop',
          'motor_eco_2004',
          'radio_sport_6ch',
        ]),
      );
      expect(repo.isDroneUnlockedInCampaign('cine_whoop'), isTrue);
      expect(repo.isPartUnlockedInCampaign('motor_eco_2004'), isTrue);
      expect(repo.isRadioUnlockedInCampaign('radio_sport_6ch'), isTrue);
      expect(repo.isMapUnlockedInCampaign('distrito_urbano'), isTrue);

      // Conteúdo que ainda não foi conquistado continua bloqueado.
      expect(repo.isMapUnlockedInCampaign('canion_represa'), isFalse);
      expect(repo.isMapUnlockedInCampaign('vale_alpino'), isFalse);
      expect(repo.isDroneUnlockedInCampaign('xclass_hyper'), isFalse);
      expect(repo.isRadioUnlockedInCampaign('radio_master_elrs'), isFalse);

      // A migração é persistida e sobrevive a um novo loadAll().
      final rawProgress =
          await store.getString('drone_simulator_pilot_progress_v1');
      expect(rawProgress, isNotNull);
      expect(jsonDecode(rawProgress!)['missionStars'], isNotNull);

      final reloaded = RecordsRepository(store: store);
      await reloaded.loadAll();
      expect(reloaded.pilotProgress.starsForMission('circuit_4gates'), 2);
      expect(
        reloaded.pilotProgress.unlockedContentIds,
        contains('radio_sport_6ch'),
      );
    });

    test('importBackupJson() de backup v1 reconstrói o progresso da campanha',
        () async {
      final store = InMemoryKeyValueStore();
      final repo = RecordsRepository(store: store);
      await repo.loadAll();

      final legacyBackup = jsonEncode(<String, dynamic>{
        'schemaVersion': 1,
        'exportedAt': '2026-11-29T21:00:00Z',
        'records': <String, dynamic>{
          'distrito_urbano': <String, dynamic>{
            'mapId': 'distrito_urbano',
            'completedMissions': <String>['circuit_4gates', 'perimeter_scan'],
            'missionStars': <String, int>{
              'circuit_4gates': 3,
              'perimeter_scan': 2,
            },
          },
        },
        'workshop': <String, dynamic>{
          'coins': 1200,
          'ownedDroneIds': <String>['pro_cine', 'fpv_racer'],
          'ownedPartIds': <String>['cam_action_4k'],
          'radioState': <String, dynamic>{
            'ownedRadioIds': <String>['radio_crossfire_900'],
            'selectedRadioId': 'radio_crossfire_900',
            'upgradeLevelByRadioId': <String, int>{},
          },
        },
      });

      await repo.importBackupJson(legacyBackup);

      final progress = repo.pilotProgress;
      expect(progress.starsForMission('circuit_4gates'), 3);
      expect(progress.starsForMission('perimeter_scan'), 2);
      expect(progress.totalStars, 5);
      expect(
        progress.unlockedContentIds,
        containsAll(<String>[
          'pro_cine',
          'fpv_racer',
          'cam_action_4k',
          'radio_crossfire_900',
        ]),
      );

      // Itens já comprados continuam liberados pela campanha.
      expect(repo.isDroneUnlockedInCampaign('pro_cine'), isTrue);
      expect(repo.isDroneUnlockedInCampaign('fpv_racer'), isTrue);
      expect(repo.isPartUnlockedInCampaign('cam_action_4k'), isTrue);
      expect(repo.isRadioUnlockedInCampaign('radio_crossfire_900'), isTrue);

      // Conteúdo não conquistado permanece bloqueado.
      expect(repo.isDroneUnlockedInCampaign('xclass_hyper'), isFalse);
      expect(repo.isPartUnlockedInCampaign('gps_rtk_dual'), isFalse);
      expect(repo.isRadioUnlockedInCampaign('radio_master_elrs'), isFalse);

      // A migração também é persistida.
      final reloaded = RecordsRepository(store: store);
      await reloaded.loadAll();
      expect(reloaded.pilotProgress.starsForMission('circuit_4gates'), 3);
      expect(
        reloaded.pilotProgress.unlockedContentIds,
        contains('radio_crossfire_900'),
      );
    });
  });

  group('5. RecordsRepository.recordCampaignMissionResult', () {
    test('soma XP/estrelas, libera unlockedIds e entrega itens no workshop',
        () async {
      final store = InMemoryKeyValueStore();
      final repo = RecordsRepository(store: store);
      await repo.loadAll();

      final progress = await repo.recordCampaignMissionResult(
        missionId: 'circuit_4gates',
        stars: 3,
        xpEarned: CampaignCatalog.missionXp,
        newlyUnlockedIds: const ['radio_sport_6ch', 'cine_whoop'],
        grantedItemIds: const ['prop_2blade_eco'],
      );

      expect(progress.xp, CampaignCatalog.missionXp);
      expect(progress.starsForMission('circuit_4gates'), 3);
      expect(progress.totalStars, 3);
      expect(progress.isMissionCompleted('circuit_4gates'), isTrue);
      expect(
        progress.unlockedContentIds,
        containsAll(<String>[
          'radio_sport_6ch',
          'cine_whoop',
          'prop_2blade_eco',
        ]),
      );

      // Drone e rádio liberados chegam à Oficina.
      expect(repo.workshopState.isOwned('cine_whoop'), isTrue);
      expect(repo.workshopState.radioState.isOwned('radio_sport_6ch'), isTrue);
      // Peça concedida também é entregue.
      expect(repo.workshopState.isPartOwned('prop_2blade_eco'), isTrue);
      // Nada é cobrado do jogador.
      expect(repo.coins, 0);

      // O estado é persistido.
      final reloaded = RecordsRepository(store: store);
      await reloaded.loadAll();
      expect(reloaded.pilotProgress.starsForMission('circuit_4gates'), 3);
      expect(reloaded.pilotProgress.xp, CampaignCatalog.missionXp);
      expect(reloaded.workshopState.isOwned('cine_whoop'), isTrue);
      expect(
        reloaded.workshopState.radioState.isOwned('radio_sport_6ch'),
        isTrue,
      );
      expect(reloaded.workshopState.isPartOwned('prop_2blade_eco'), isTrue);
    });

    test('replays acumulam XP e preservam a melhor nota', () async {
      final repo = RecordsRepository(store: InMemoryKeyValueStore());
      await repo.loadAll();

      var progress = await repo.recordCampaignMissionResult(
        missionId: 'circuit_4gates',
        stars: 1,
        xpEarned: 40,
      );
      expect(progress.starsForMission('circuit_4gates'), 1);
      expect(progress.xp, 40);

      progress = await repo.recordCampaignMissionResult(
        missionId: 'circuit_4gates',
        stars: 3,
        xpEarned: 40,
      );
      expect(progress.starsForMission('circuit_4gates'), 3);
      expect(progress.xp, 80);

      progress = await repo.recordCampaignMissionResult(
        missionId: 'circuit_4gates',
        stars: 2,
        xpEarned: 40,
      );
      expect(progress.starsForMission('circuit_4gates'), 3);
      expect(progress.xp, 120);
      expect(progress.totalStars, 3);
      expect(progress.completedMissionIds.length, 1);
    });

    test('missionId vazio não altera o progresso', () async {
      final repo = RecordsRepository(store: InMemoryKeyValueStore());
      await repo.loadAll();

      final progress = await repo.recordCampaignMissionResult(
        missionId: '',
        stars: 3,
        xpEarned: 50,
        newlyUnlockedIds: const ['cine_whoop'],
        grantedItemIds: const ['prop_2blade_eco'],
      );

      expect(progress.xp, 0);
      expect(progress.totalStars, 0);
      expect(progress.completedMissionIds, isEmpty);
      expect(progress.unlockedContentIds, isNot(contains('cine_whoop')));
      expect(progress.unlockedContentIds, isNot(contains('prop_2blade_eco')));
      expect(repo.workshopState.isOwned('cine_whoop'), isFalse);
      expect(repo.workshopState.isPartOwned('prop_2blade_eco'), isFalse);
    });
  });
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drone_simulator/models/drone_profile.dart';
import 'package:drone_simulator/models/radio.dart';
import 'package:drone_simulator/models/workshop.dart';
import 'package:drone_simulator/models/workshop_parts.dart';
import 'package:drone_simulator/services/records_repository.dart';
import 'package:drone_simulator/simulation/quadrotor_physics_6dof.dart';
import 'package:drone_simulator/simulation/simulator_controller.dart';
import 'package:drone_simulator/ui/screens/home_menu_screen.dart';
import 'package:drone_simulator/ui/screens/workshop_screen.dart';

void main() {
  setUp(() {
    WorkshopCatalog.resetToDefaults();
    RadioCatalog.resetToDefaults();
  });
  tearDown(() {
    WorkshopCatalog.resetToDefaults();
    RadioCatalog.resetToDefaults();
  });

  group('1. Catálogo & Estado da Oficina', () {
    test('WorkshopCatalog.all possui 8 modelos com IDs únicos e Modo Loja', () {
      expect(WorkshopCatalog.all.length, 8);
      expect(WorkshopCatalog.kDefaultAllUnlocked, isFalse);

      final ids = WorkshopCatalog.all.map((m) => m.id).toSet();
      expect(ids.length, 8);

      final frameTypes = WorkshopCatalog.all.map((m) => m.frameType).toSet();
      expect(frameTypes.length, DroneFrameType.values.length);
    });

    test('Por padrão o estado inicia em Modo Loja', () {
      final state = WorkshopState.initial();
      expect(state.allDronesUnlocked, isFalse);
      for (final model in WorkshopCatalog.all) {
        if (model.unlockedByDefault) {
          expect(
            state.isUnlocked(model),
            isTrue,
            reason: '${model.id} é gratuito e deveria estar liberado',
          );
        } else {
          expect(
            state.isUnlocked(model),
            isFalse,
            reason: '${model.id} deveria estar bloqueado no Modo Loja',
          );
        }
      }
      expect(state.selectedDroneModelId, 'mini_scout');
    });

    test(
        'No modo loja (allDronesUnlocked: false) apenas modelos padrão ficam liberados',
        () {
      final state = WorkshopState.initial().copyWith(allDronesUnlocked: false);
      expect(state.allDronesUnlocked, isFalse);

      for (final model in WorkshopCatalog.all) {
        if (model.unlockedByDefault) {
          expect(state.isUnlocked(model), isTrue);
          expect(state.isOwned(model.id), isTrue);
        } else {
          expect(state.isUnlocked(model), isFalse);
          expect(state.isOwned(model.id), isFalse);
        }
      }
      // Mini Scout é o modelo gratuito inicial.
      expect(state.selectedDroneModelId, 'mini_scout');
    });

    test('WorkshopState.toJson / fromJson preserva todos os campos', () {
      final original = WorkshopState(
        coins: 1375,
        ownedDroneIds: const {'mini_scout', 'cine_whoop', 'fpv_racer'},
        selectedDroneModelId: 'fpv_racer',
        allDronesUnlocked: false,
        rewardedTrainingIds: const {'hover_control', 'precision_landing'},
      );

      final json = original.toJson();
      final restored = WorkshopState.fromJson(json);

      expect(restored, equals(original));
      expect(restored.coins, 1375);
      expect(restored.ownedDroneIds,
          containsAll(['mini_scout', 'cine_whoop', 'fpv_racer']));
      expect(restored.selectedDroneModelId, 'fpv_racer');
      expect(restored.allDronesUnlocked, isFalse);
      expect(restored.rewardedTrainingIds,
          containsAll(['hover_control', 'precision_landing']));
    });
  });

  group('2. Economia & Persistência (RecordsRepository)', () {
    test('addCoins e purchaseDroneModel validam saldo, descontam e selecionam',
        () async {
      final store = InMemoryKeyValueStore();
      final repo = RecordsRepository(store: store, infiniteCoins: false);
      await repo.loadAll();
      await repo.setAllDronesUnlocked(false);

      expect(repo.coins, 0);
      await repo.addCoins(200);
      expect(repo.coins, 200);

      // CineWhoop custa 250 -> falha com saldo insuficiente.
      final failedBuy = await repo.purchaseDroneModel('cine_whoop');
      expect(failedBuy, isFalse);
      expect(repo.coins, 200);
      expect(repo.workshopState.isOwned('cine_whoop'), isFalse);

      // Adiciona mais 100 moedas -> saldo 300 -> compra com sucesso.
      await repo.addCoins(100);
      expect(repo.coins, 300);

      final okBuy = await repo.purchaseDroneModel('cine_whoop');
      expect(okBuy, isTrue);
      expect(repo.coins, 50);
      expect(repo.workshopState.isOwned('cine_whoop'), isTrue);
      expect(repo.selectedDroneModel.id, 'cine_whoop');

      // Recompra do mesmo modelo falha.
      expect(await repo.purchaseDroneModel('cine_whoop'), isFalse);

      // Recarrega em nova instância do repositório com o mesmo store.
      final reloaded = RecordsRepository(store: store, infiniteCoins: false);
      await reloaded.loadAll();
      expect(reloaded.coins, 50);
      expect(reloaded.workshopState.isOwned('cine_whoop'), isTrue);
      expect(reloaded.selectedDroneModel.id, 'cine_whoop');
      expect(reloaded.allDronesUnlocked, isFalse);
    });

    test('preço negativo é rejeitado e nunca adiciona moedas', () async {
      final store = InMemoryKeyValueStore();
      final repo = RecordsRepository(store: store, infiniteCoins: false);
      await repo.loadAll();
      await repo.addCoins(100);

      expect(repo.workshopState.canAfford(-1), isFalse);
      expect(
        repo.workshopState.copyWith(infiniteCoins: true).canAfford(-1),
        isFalse,
      );

      WorkshopCatalog.applyOverrides([
        const DroneModel(
          id: 'drone_preco_negativo',
          name: 'Preço Negativo',
          category: 'Teste',
          description: 'Modelo inválido usado para validar guarda de preço.',
          profile: DroneProfile.fpvRacer,
          frameType: DroneFrameType.racer,
          priceCoins: -500,
          defaultLedHex: '#ffffff',
          defaultArmHex: '#000000',
          speedRating: 0.5,
          agilityRating: 0.5,
          batteryRating: 0.5,
          stabilityRating: 0.5,
        ),
      ]);

      expect(await repo.purchaseDroneModel('drone_preco_negativo'), isFalse);
      expect(repo.coins, 100);
      expect(repo.workshopState.isOwned('drone_preco_negativo'), isFalse);

      RadioCatalog.applyOverrides([
        const RadioModel(
          id: 'radio_upgrade_negativo',
          name: 'Upgrade Negativo',
          subtitle: 'Rádio inválido usado para validar custo negativo.',
          tier: 1,
          priceCoins: 0,
          baseRangeM: 100,
          rangeStepM: 10,
          maxUpgradeLevel: 3,
          upgradeBaseCost: -300,
          upgradeCostStep: 0,
          obstaclePenetration: 0.5,
          latencyFactor: 1.0,
          antennaStyle: RadioAntennaStyle.stubby,
          bodyColorHex: 0xFF263238,
          accentColorHex: 0xFF00E5FF,
        ),
      ]);

      expect(await repo.upgradeRadio('radio_upgrade_negativo'), isFalse);
      expect(repo.coins, 100);
    });

    test('selectDroneModel rejeita modelo bloqueado no modo loja', () async {
      final repo = RecordsRepository(
          store: InMemoryKeyValueStore(), infiniteCoins: false);
      await repo.loadAll();
      await repo.setAllDronesUnlocked(false);

      final rejected = await repo.selectDroneModel('xclass_hyper');
      expect(rejected, isFalse);
      expect(repo.selectedDroneModel.id, 'mini_scout');

      final accepted = await repo.selectDroneModel('mini_scout');
      expect(accepted, isTrue);
      expect(repo.selectedDroneModel.id, 'mini_scout');
    });

    test(
        'setAllDronesUnlocked(false) faz fallback do modelo selecionado para um owned',
        () async {
      final repo = RecordsRepository(
          store: InMemoryKeyValueStore(), infiniteCoins: false);
      await repo.loadAll();

      // Ativa o modo preview e seleciona um drone pago não comprado.
      expect(repo.allDronesUnlocked, isFalse);
      await repo.setAllDronesUnlocked(true);
      expect(repo.allDronesUnlocked, isTrue);
      expect(await repo.selectDroneModel('heavy_hex'), isTrue);
      expect(repo.selectedDroneModel.id, 'heavy_hex');

      // Ao entrar no modo loja sem possuir heavy_hex, volta para um modelo owned.
      await repo.setAllDronesUnlocked(false);
      expect(repo.allDronesUnlocked, isFalse);
      expect(repo.workshopState.isOwned(repo.selectedDroneModel.id), isTrue);
      expect(repo.selectedDroneModel.id, 'mini_scout');
    });

    test(
        'exportBackupJson / importBackupJson faz round-trip completo da Oficina',
        () async {
      final source = RecordsRepository(
          store: InMemoryKeyValueStore(), infiniteCoins: false);
      await source.loadAll();
      await source.setAllDronesUnlocked(false);
      await source.addCoins(900);
      expect(await source.purchaseDroneModel('pro_cine'), isTrue);
      await source.markTrainingRewarded('hover_control');

      final backupJson = source.exportBackupJson();

      final target = RecordsRepository(
          store: InMemoryKeyValueStore(), infiniteCoins: false);
      await target.loadAll();
      await target.importBackupJson(backupJson);

      expect(target.coins, source.coins);
      expect(target.allDronesUnlocked, isFalse);
      expect(target.workshopState.ownedDroneIds,
          equals(source.workshopState.ownedDroneIds));
      expect(target.selectedDroneModel.id, 'pro_cine');
      expect(
          target.workshopState.rewardedTrainingIds, contains('hover_control'));
    });
  });

  group('2b. Dinheiro infinito (build Normal vs Desenvolvedor)', () {
    setUp(WorkshopEconomy.resetToDefaults);

    test('sem --dart-define o padrão é moedas normais (build Normal)', () {
      expect(WorkshopEconomy.kDefaultInfiniteCoins, isFalse);
      expect(WorkshopEconomy.defaultInfiniteCoins, isFalse);

      final state = WorkshopState.initial();
      expect(state.infiniteCoins, isFalse);
      expect(state.coinsLabel, '0');
      expect(state.canAfford(999999), isFalse);

      final repo = RecordsRepository(store: InMemoryKeyValueStore());
      expect(repo.infiniteCoins, isFalse);
      expect(repo.coinsLabel, '0');
    });

    test(
        'com infiniteCoins: true compra drone, peça, rádio e upgrade com saldo zero',
        () async {
      final store = InMemoryKeyValueStore();
      final repo = RecordsRepository(store: store, infiniteCoins: true);
      await repo.loadAll();

      expect(repo.infiniteCoins, isTrue);
      expect(repo.coins, 0);
      expect(repo.coinsLabel, '∞');

      expect(await repo.purchaseDroneModel('pro_cine'), isTrue);
      expect(await repo.purchasePart('motor_eco_2004'), isTrue);
      expect(await repo.purchaseRadio('radio_sport_6ch'), isTrue);
      expect(await repo.upgradeRadio('radio_sport_6ch'), isTrue);

      expect(repo.workshopState.isOwned('pro_cine'), isTrue);
      expect(repo.workshopState.isPartOwned('motor_eco_2004'), isTrue);
      expect(repo.workshopState.radioState.isOwned('radio_sport_6ch'), isTrue);
      expect(
        repo.workshopState.radioState.upgradeLevelFor('radio_sport_6ch'),
        2,
      );
      expect(repo.coins, 0);
      expect(repo.coinsLabel, '∞');
    });

    test('setInfiniteCoins(false) volta a cobrar normalmente', () async {
      final store = InMemoryKeyValueStore();
      final repo = RecordsRepository(store: store, infiniteCoins: true);
      await repo.loadAll();
      await repo.savePilotProgress(
          repo.pilotProgress.copyWith(devUnlockAll: true));
      await repo.addCoins(500);

      expect(repo.infiniteCoins, isTrue);
      await repo.setInfiniteCoins(false);
      expect(repo.infiniteCoins, isFalse);
      expect(repo.coinsLabel, '500');

      expect(await repo.purchaseDroneModel('pro_cine'), isTrue);
      expect(repo.coins, 50);
      expect(repo.coinsLabel, '50');

      final reloaded = RecordsRepository(store: store);
      await reloaded.loadAll();
      expect(reloaded.infiniteCoins, isFalse);
      expect(reloaded.coins, 50);
    });

    test('toJson/fromJson é retrocompatível quando infiniteCoins está ausente',
        () {
      final json = WorkshopState(coins: 120, infiniteCoins: false).toJson();
      expect(json['infiniteCoins'], isFalse);

      json.remove('infiniteCoins');
      final restored = WorkshopState.fromJson(json);
      expect(restored.infiniteCoins, isFalse);
      expect(restored.infiniteCoins, WorkshopEconomy.defaultInfiniteCoins);
      expect(restored.coins, 120);
    });

    test('backup round-trip preserva o modo de dinheiro infinito', () async {
      final source = RecordsRepository(
        store: InMemoryKeyValueStore(),
        infiniteCoins: true,
      );
      await source.loadAll();
      expect(source.infiniteCoins, isTrue);
      expect(await source.purchaseDroneModel('pro_cine'), isTrue);
      expect(await source.purchasePart('motor_eco_2004'), isTrue);
      expect(await source.purchaseRadio('radio_sport_6ch'), isTrue);
      final backupJson = source.exportBackupJson();

      final target = RecordsRepository(
        store: InMemoryKeyValueStore(),
        infiniteCoins: false,
      );
      await target.loadAll();
      expect(target.infiniteCoins, isFalse);

      await target.importBackupJson(backupJson);

      expect(target.infiniteCoins, isTrue);
      expect(target.coins, source.coins);
      expect(target.workshopState, equals(source.workshopState));
    });

    test('APK Normal sobrepõe estado salvo do APK Dev (infinito -> normal)',
        () async {
      final store = InMemoryKeyValueStore();
      final dev = RecordsRepository(store: store, infiniteCoins: true);
      await dev.loadAll();
      await dev.addCoins(500);
      await dev.setInfiniteCoins(true);
      expect(dev.infiniteCoins, isTrue);

      final normal = RecordsRepository(store: store, infiniteCoins: false);
      await normal.loadAll();

      expect(normal.infiniteCoins, isFalse);
      expect(normal.coins, 500);
      expect(normal.coinsLabel, '500');
      expect(await normal.purchaseDroneModel('pro_cine'), isTrue);
      expect(normal.coins, 50);
    });

    test('APK Dev sobrepõe estado salvo do APK Normal (normal -> infinito)',
        () async {
      final store = InMemoryKeyValueStore();
      final normal = RecordsRepository(store: store, infiniteCoins: false);
      await normal.loadAll();
      await normal.addCoins(300);
      await normal.setInfiniteCoins(false);
      expect(normal.infiniteCoins, isFalse);

      final dev = RecordsRepository(store: store, infiniteCoins: true);
      await dev.loadAll();

      expect(dev.infiniteCoins, isTrue);
      expect(dev.coins, 300);
      expect(dev.coinsLabel, '∞');
      expect(await dev.purchaseDroneModel('xclass_hyper'), isTrue);
      expect(dev.coins, 300);
    });
  });

  group('3. Física 6-DoF, Recompensas & SimulatorController', () {
    test(
        'QuadrotorPhysicsEngine.paramsForProfile aplica multiplicadores de DroneModel',
        () {
      final proCine = WorkshopCatalog.byId('pro_cine')!;
      final heavyHex = WorkshopCatalog.byId('heavy_hex')!;
      final longRange = WorkshopCatalog.byId('long_range_7')!;

      final baseParams = QuadrotorPhysicsEngine.paramsForProfile(
        proCine.profile,
        model: proCine,
      );
      final hexParams = QuadrotorPhysicsEngine.paramsForProfile(
        heavyHex.profile,
        model: heavyHex,
      );
      final lrParams = QuadrotorPhysicsEngine.paramsForProfile(
        longRange.profile,
        model: longRange,
      );

      expect(
        hexParams.massKg,
        closeTo(baseParams.massKg * heavyHex.massMultiplier, 1e-6),
      );
      expect(
        hexParams.maxTotalThrustN,
        closeTo(baseParams.maxTotalThrustN * heavyHex.thrustMultiplier, 1e-6),
      );
      expect(
        hexParams.batteryCapacityWh,
        closeTo(
            baseParams.batteryCapacityWh * heavyHex.batteryMultiplier, 1e-6),
      );

      expect(hexParams.massKg, greaterThan(baseParams.massKg));
      expect(
          hexParams.maxTotalThrustN, greaterThan(baseParams.maxTotalThrustN));
      expect(lrParams.batteryCapacityWh,
          greaterThan(baseParams.batteryCapacityWh));
      expect(
          lrParams.batteryCapacityWh, greaterThan(hexParams.batteryCapacityWh));
    });

    test('CoinRewardCalculator calcula recompensas coerentes por modo', () {
      final raceEasy = CoinRewardCalculator.forRace(
        difficulty: CourseDifficulty.easy,
        medal: RaceMedal.bronze,
        isNewRecord: false,
      );
      final raceProGoldRecord = CoinRewardCalculator.forRace(
        difficulty: CourseDifficulty.pro,
        medal: RaceMedal.gold,
        isNewRecord: true,
      );
      expect(raceEasy, greaterThan(0));
      expect(raceProGoldRecord, greaterThan(raceEasy));

      final taBase = CoinRewardCalculator.forTimeAttack(
        difficulty: CourseDifficulty.medium,
        medal: RaceMedal.silver,
        isNewRecord: false,
      );
      final taRecord = CoinRewardCalculator.forTimeAttack(
        difficulty: CourseDifficulty.medium,
        medal: RaceMedal.silver,
        isNewRecord: true,
      );
      expect(taBase, greaterThan(0));
      expect(taRecord, greaterThan(taBase));

      final freeBase = CoinRewardCalculator.forFreestyle(
        score: 1200,
        challengeNewlyCompleted: false,
      );
      final freeChallenge = CoinRewardCalculator.forFreestyle(
        score: 1200,
        challengeNewlyCompleted: true,
      );
      expect(freeBase, greaterThan(0));
      expect(freeChallenge, greaterThan(freeBase));

      final missionFirst =
          CoinRewardCalculator.forMission(isFirstCompletion: true);
      final missionRepeat =
          CoinRewardCalculator.forMission(isFirstCompletion: false);
      expect(missionFirst, greaterThan(missionRepeat));
      expect(missionRepeat, greaterThan(0));

      final trainFirst =
          CoinRewardCalculator.forTraining(isFirstCompletion: true);
      final trainRepeat =
          CoinRewardCalculator.forTraining(isFirstCompletion: false);
      expect(trainFirst, greaterThan(0));
      expect(trainRepeat, 0);
    });

    test(
        'SimulatorController: selectDroneModel, purchaseDroneModel e setAllDronesUnlocked',
        () async {
      final repo = RecordsRepository(
          store: InMemoryKeyValueStore(), infiniteCoins: false);
      await repo.loadAll();
      final controller = SimulatorController(records: repo);
      addTearDown(controller.dispose);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      // No modo preview pode selecionar qualquer modelo.
      await controller.setAllDronesUnlocked(true);
      expect(await controller.selectDroneModel('heavy_hex'), isTrue);
      expect(controller.selectedDroneModel.id, 'heavy_hex');
      expect(controller.activeProfile.type, DroneProfileType.proCine900g);

      // Alternando para modo loja sem possuir heavy_hex, faz fallback para mini_scout.
      await controller.setAllDronesUnlocked(false);
      expect(controller.workshopState.allDronesUnlocked, isFalse);
      expect(controller.selectedDroneModel.id, 'mini_scout');

      // Seleção de drone bloqueado falha.
      expect(await controller.selectDroneModel('cine_whoop'), isFalse);
      expect(controller.selectedDroneModel.id, 'mini_scout');

      // Compra sem saldo falha; com saldo funciona e aplica o modelo.
      expect(await controller.purchaseDroneModel('cine_whoop'), isFalse);
      await repo.addCoins(500);
      expect(await controller.purchaseDroneModel('cine_whoop'), isTrue);
      expect(controller.selectedDroneModel.id, 'cine_whoop');
      expect(controller.workshopState.coins, 250);
    });
  });

  group('3b. DroneStatsCalculator (ratings derivados da física)', () {
    test('normaliza velocidade, agilidade, autonomia e estabilidade', () {
      final racer = WorkshopCatalog.byId('fpv_racer')!;
      final longRange = WorkshopCatalog.byId('long_range_7')!;

      final stock = DroneStatsCalculator.forModel(racer);
      final lr = DroneStatsCalculator.forModel(longRange);

      for (final value in [
        stock.speed,
        stock.agility,
        stock.endurance,
        stock.stability,
        lr.speed,
        lr.agility,
        lr.endurance,
        lr.stability,
      ]) {
        expect(value, inInclusiveRange(0.0, 1.0));
      }

      expect(lr.endurance, greaterThan(stock.endurance));

      final turbo = DroneStatsCalculator.forModel(
        racer,
        tuning: const DroneTuning(
          motorPartId: 'motor_turbo_2508',
          propellerPartId: 'prop_4blade_torque',
        ),
      );
      expect(turbo.speed, greaterThan(stock.speed));
      expect(turbo.agility, greaterThan(stock.agility));

      final longBattery = DroneStatsCalculator.forModel(
        racer,
        tuning: const DroneTuning(batteryPartId: 'battery_liion_lr'),
      );
      expect(longBattery.endurance, greaterThan(stock.endurance));

      final ducted = DroneStatsCalculator.forModel(
        racer,
        tuning: const DroneTuning(
          propellerPartId: 'prop_ducted_stealth',
        ),
      );
      expect(ducted.stability, greaterThan(stock.stability));
    });
  });

  group('4. Asset 3D (assets/scene3d/index.html)', () {
    test('contém todos os 8 frameTypes, setDroneModel e rebuildDroneModels',
        () {
      final html = File('assets/scene3d/index.html').readAsStringSync();

      for (final frameType in const [
        'mini',
        'cinewhoop',
        'cinema',
        'racer',
        'freestyle',
        'longrange',
        'hexacopter',
        'xclass',
      ]) {
        expect(
          html,
          contains(frameType),
          reason:
              'assets/scene3d/index.html deve suportar frameType "$frameType"',
        );
      }

      expect(html, contains('setDroneModel'));
      expect(html, contains('rebuildDroneModels'));
    });
  });

  group('5. Testes de Widget em 640x360 (zero overflow)', () {
    Future<void> configureLandscape640x360(WidgetTester tester) async {
      tester.view.physicalSize = const Size(640, 360);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    }

    testWidgets(
        'WorkshopScreen renderiza em 640x360, inicia em Modo Loja, compra drone e abre aba Tuning',
        (tester) async {
      await configureLandscape640x360(tester);

      final repo = RecordsRepository(
          store: InMemoryKeyValueStore(), infiniteCoins: false);
      await repo.loadAll();
      await repo.savePilotProgress(
          repo.pilotProgress.copyWith(devUnlockAll: true));
      await repo.addCoins(500);

      DroneModel? lastSelected;
      await tester.pumpWidget(
        MaterialApp(
          home: WorkshopScreen(
            records: repo,
            initialTuning: const DroneTuning(),
            onModelSelected: (m) => lastSelected = m,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('workshop_coins_badge')), findsOneWidget);
      expect(find.text('500'), findsOneWidget);

      // Verifica que os 8 cards existem na lista (rolando até os últimos).
      final droneList = find.byType(ListView).first;
      Future<void> revealCard(Finder card, Offset step) async {
        if (card.evaluate().isEmpty) {
          await tester.dragUntilVisible(card, droneList, step);
          await tester.pumpAndSettle();
        }
      }

      for (final model in WorkshopCatalog.all) {
        final cardFinder = find.byKey(Key('workshop_drone_card_${model.id}'));
        await revealCard(cardFinder, const Offset(0, -120));
        expect(cardFinder, findsOneWidget);
      }
      expect(tester.takeException(), isNull);

      // Na build normal o toggle de preview fica oculto e o Modo Loja é padrão.
      expect(
        find.byKey(const Key('workshop_unlock_mode_toggle')),
        findsNothing,
      );
      expect(find.text('MODO LOJA'), findsNothing);
      expect(repo.allDronesUnlocked, isFalse);

      // Rola de volta para o topo e seleciona cine_whoop (custa 250 moedas).
      final cineCard = find.byKey(const Key('workshop_drone_card_cine_whoop'));
      await revealCard(cineCard, const Offset(0, 120));
      await tester.tap(cineCard);
      await tester.pumpAndSettle();

      // Compra cine_whoop pelo botão principal (com confirmação).
      final actionBtn = find.byKey(const Key('workshop_action_button'));
      expect(actionBtn, findsOneWidget);
      await tester.tap(actionBtn);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('workshop_purchase_confirm_dialog')),
        findsOneWidget,
      );

      // Cancelar mantém as moedas e não compra o drone.
      await tester.tap(find.byKey(const Key('workshop_purchase_cancel')));
      await tester.pumpAndSettle();
      expect(repo.workshopState.isOwned('cine_whoop'), isFalse);
      expect(repo.coins, 500);

      await tester.tap(actionBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('workshop_purchase_confirm')));
      await tester.pumpAndSettle();

      expect(repo.workshopState.isOwned('cine_whoop'), isTrue);
      expect(repo.selectedDroneModel.id, 'cine_whoop');
      expect(repo.coins, 250);
      expect(lastSelected?.id, 'cine_whoop');
      expect(tester.takeException(), isNull);

      // Alterna para aba TUNING.
      await tester.tap(find.byKey(const Key('workshop_tab_tuning')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        '"Restaurar somente visual" mantém peças e reseta apenas cores/adesivo',
        (tester) async {
      await configureLandscape640x360(tester);

      final repo = RecordsRepository(store: InMemoryKeyValueStore());
      await repo.loadAll();

      const tuning = DroneTuning(
        ledColorHex: '#ff2e4c',
        armColorHex: '#5c6773',
        decalId: 'cyber',
        decalAccentHex: 0xFF00E5FF,
        motorPartId: 'motor_pro_2306',
        motorColorHex: 0xFF42A5F5,
        propellerPartId: 'prop_ducted_stealth',
        propellerColorHex: 0xFFFFA726,
        cameraPartId: 'cam_action_4k',
        batteryPartId: 'battery_liion_lr',
        gpsPartId: 'gps_rtk_dual',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: WorkshopScreen(records: repo, initialTuning: tuning),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('workshop_tab_visual')));
      await tester.pumpAndSettle();

      final restoreBtn = find.byKey(const Key('workshop_restore_visual_btn'));
      await tester.ensureVisible(restoreBtn);
      await tester.tap(restoreBtn);
      await tester.pumpAndSettle();

      final saved = repo.droneTuning;
      expect(saved.ledColorHex, repo.selectedDroneModel.defaultLedHex);
      expect(saved.armColorHex, repo.selectedDroneModel.defaultArmHex);
      expect(saved.decalId, 'none');
      expect(
        saved.motorColorHex,
        WorkshopPartsCatalog.motorById('motor_pro_2306')!.defaultColorHex,
      );
      expect(
        saved.propellerColorHex,
        WorkshopPartsCatalog.propellerById('prop_ducted_stealth')!
            .defaultColorHex,
      );

      // Peças e tuning funcional permanecem intactos.
      expect(saved.motorPartId, 'motor_pro_2306');
      expect(saved.propellerPartId, 'prop_ducted_stealth');
      expect(saved.cameraPartId, 'cam_action_4k');
      expect(saved.batteryPartId, 'battery_liion_lr');
      expect(saved.gpsPartId, 'gps_rtk_dual');
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'HomeMenuScreen renderiza em 640x360 com badge de moedas e abre WorkshopScreen ao tocar em btn_workshop',
        (tester) async {
      await configureLandscape640x360(tester);

      final repo = RecordsRepository(
          store: InMemoryKeyValueStore(), infiniteCoins: false);
      await repo.loadAll();
      await repo.addCoins(320);

      await tester.pumpWidget(
        MaterialApp(
          home: HomeMenuScreen(recordsRepository: repo),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('home_coins_badge')), findsOneWidget);
      expect(find.text('🪙 320'), findsOneWidget);
      expect(find.byKey(const Key('btn_workshop')), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_workshop')));
      await tester.pumpAndSettle();

      expect(find.byType(WorkshopScreen), findsOneWidget);
      expect(find.byKey(const Key('workshop_coins_badge')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

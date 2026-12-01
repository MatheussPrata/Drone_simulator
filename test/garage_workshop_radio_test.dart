import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drone_simulator/models/drone_profile.dart';
import 'package:drone_simulator/models/radio.dart';
import 'package:drone_simulator/models/workshop.dart';
import 'package:drone_simulator/models/workshop_parts.dart';
import 'package:drone_simulator/services/backup_service.dart';
import 'package:drone_simulator/services/records_repository.dart';
import 'package:drone_simulator/services/remote_catalog_service.dart';
import 'package:drone_simulator/simulation/quadrotor_physics_6dof.dart';
import 'package:drone_simulator/simulation/simulator_controller.dart';
import 'package:drone_simulator/ui/screens/workshop_screen.dart';
import 'package:drone_simulator/widgets/game_hud_overlay.dart';

void main() {
  setUp(() {
    WorkshopCatalog.resetToDefaults();
    WorkshopPartsCatalog.resetToDefaults();
    RadioCatalog.resetToDefaults();
  });

  tearDown(() {
    WorkshopCatalog.resetToDefaults();
    WorkshopPartsCatalog.resetToDefaults();
    RadioCatalog.resetToDefaults();
  });

  group('1. Modelos de peças da Oficina', () {
    test('MotorPart preserva todos os campos no round-trip JSON', () {
      final original = WorkshopPartsCatalog.motorById('motor_pro_2306')!;
      final restored = MotorPart.fromJson(original.toJson());

      expect(restored, equals(original));
      expect(restored.thrustMultiplier, 1.15);
      expect(restored.batteryDrainMultiplier, 1.05);
      expect(restored.massMultiplier, 1.02);
      expect(restored.bellScale, 1.08);
    });

    test('PropellerPart limita bladeCount e mantém ducted no JSON', () {
      final original = WorkshopPartsCatalog.propellerById(
        'prop_ducted_stealth',
      )!;
      final restored = PropellerPart.fromJson(original.toJson());
      expect(restored, equals(original));
      expect(restored.ducted, isTrue);
      expect(restored.bladeCount, 3);

      final high = PropellerPart.fromJson({'bladeCount': 9});
      final low = PropellerPart.fromJson({'bladeCount': 0});
      expect(high.bladeCount, 4);
      expect(low.bladeCount, 2);
    });

    test('CameraPart aceita lensType textual/numérico e valores corrompidos',
        () {
      final original = WorkshopPartsCatalog.cameraById('cam_starlight_nv')!;
      final restored = CameraPart.fromJson(original.toJson());
      expect(restored, equals(original));
      expect(restored.lensType, CameraLensType.starlight);

      final numeric = CameraPart.fromJson({
        'lensType': CameraLensType.cinemaGimbal.index,
      });
      expect(numeric.lensType, CameraLensType.cinemaGimbal);

      final fallback = CameraPart.fromJson({'lensType': 'desconhecida'});
      expect(fallback.lensType, CameraLensType.analog);
    });

    test('DecalStyle interpreta padrão, preço e cor em hex/string', () {
      final original = WorkshopPartsCatalog.decalById('stripes')!;
      final restored = DecalStyle.fromJson(original.toJson());
      expect(restored, equals(original));
      expect(restored.pattern, DecalPattern.stripes);

      final fromString = DecalStyle.fromJson({
        'id': 'cyber',
        'pattern': 'cyber',
        'defaultAccentHex': '#00E5FF',
      });
      expect(fromString.pattern, DecalPattern.cyber);
      expect(fromString.defaultAccentHex, 0xFF00E5FF);

      final fromNumber = DecalStyle.fromJson({
        'pattern': DecalPattern.hazard.index,
        'defaultAccentHex': 0xFFFFC400,
      });
      expect(fromNumber.pattern, DecalPattern.hazard);
      expect(fromNumber.defaultAccentHex, 0xFFFFC400);
    });

    test('WorkshopPartsCatalog expõe busca, preços e peças gratuitas', () {
      expect(
          WorkshopPartsCatalog.motorById('motor_turbo_2508')?.priceCoins, 650);
      expect(
          WorkshopPartsCatalog.propellerById('prop_4blade_torque')!.bladeCount,
          4);
      expect(WorkshopPartsCatalog.cameraById('cam_action_4k')?.priceCoins, 260);
      expect(WorkshopPartsCatalog.decalById('lightning')?.priceCoins, 220);

      expect(WorkshopPartsCatalog.priceOf('motor_stock_2207'), 0);
      expect(WorkshopPartsCatalog.priceOf('inexistente'), isNull);
      expect(
        WorkshopPartsCatalog.freePartIds,
        containsAll(<String>[
          'motor_stock_2207',
          'prop_3blade_std',
          'cam_analog_std',
          'none',
        ]),
      );
    });
  });

  group('2. RadioModel e RadioState', () {
    test('capacidades evoluem por tier e serialização preserva o Set', () {
      final starter = RadioCatalog.byId('radio_starter_4ch')!;
      final sport = RadioCatalog.byId('radio_sport_6ch')!;
      final crossfire = RadioCatalog.byId('radio_crossfire_900')!;
      final master = RadioCatalog.byId('radio_master_elrs')!;

      expect(starter.capabilities, contains(RadioCapability.basicFlight));
      expect(starter.capabilities, isNot(contains(RadioCapability.flip360)));
      expect(sport.capabilities, contains(RadioCapability.flip360));
      expect(sport.capabilities, isNot(contains(RadioCapability.barrelRoll)));
      expect(crossfire.capabilities, contains(RadioCapability.barrelRoll));
      expect(crossfire.capabilities, contains(RadioCapability.dualRates));
      expect(
          crossfire.capabilities, isNot(contains(RadioCapability.powerFlip)));
      expect(master.capabilities, containsAll(RadioCapability.values));

      for (final radio in RadioCatalog.radios) {
        final restored = RadioModel.fromJson(radio.toJson());
        expect(restored, equals(radio));
      }
    });

    test('alcance e custo respeitam o teto maxUpgradeLevel', () {
      final starter = RadioCatalog.byId('radio_starter_4ch')!;

      expect(starter.rangeForLevel(0), starter.baseRangeM);
      expect(starter.rangeForLevel(1), starter.baseRangeM);
      expect(
        starter.rangeForLevel(starter.maxUpgradeLevel),
        starter.baseRangeM + (starter.maxUpgradeLevel - 1) * starter.rangeStepM,
      );
      expect(
        starter.rangeForLevel(999),
        starter.baseRangeM + (starter.maxUpgradeLevel - 1) * starter.rangeStepM,
      );
      expect(starter.upgradeCostForNextLevel(starter.maxUpgradeLevel), 0);
    });

    test('RadioState bloqueia upgrade acima do teto mesmo com moedas', () {
      final state = RadioState(
        upgradeLevelByRadioId: const {'radio_starter_4ch': 99},
      );

      expect(state.upgradeLevelFor('radio_starter_4ch'), 3);
      expect(state.canUpgrade('radio_starter_4ch', 999999), isFalse);
      expect(state.nextUpgradeCostFor('radio_starter_4ch'), isNull);
      expect(state.effectiveRangeFor('radio_starter_4ch'), 150.0);

      final atLevelOne = RadioState();
      expect(atLevelOne.canUpgrade('radio_starter_4ch', 0), isFalse);
      expect(atLevelOne.canUpgrade('radio_starter_4ch', 90), isTrue);
      expect(atLevelOne.nextUpgradeCostFor('radio_starter_4ch'), 90);
    });

    test('RadioState serializa e é retrocompatível com JSON antigo/vazio', () {
      final original = RadioState(
        ownedRadioIds: const {'radio_sport_6ch', 'radio_master_elrs'},
        selectedRadioId: 'radio_sport_6ch',
        upgradeLevelByRadioId: const {
          'radio_sport_6ch': 2,
          'radio_master_elrs': 1,
        },
      );

      final restored = RadioState.fromJson(original.toJson());
      expect(restored, equals(original));
      expect(restored.selectedRadioId, 'radio_sport_6ch');
      expect(restored.upgradeLevelFor('radio_sport_6ch'), 2);

      final legacy =
          RadioState.fromJson({'selectedRadioId': 'radio_sport_6ch'});
      expect(legacy.selectedRadioId, 'radio_sport_6ch');
      expect(legacy.upgradeLevelFor('radio_sport_6ch'), 1);
      expect(legacy.isOwned('radio_starter_4ch'), isTrue);
      expect(legacy.isOwned('radio_sport_6ch'), isFalse);

      final empty = RadioState.fromJson({});
      expect(empty.selectedRadioId, RadioState.defaultRadioId);
      expect(empty.isOwned(RadioState.defaultRadioId), isTrue);

      final unknownSelection = RadioState.fromJson({
        'selectedRadioId': 'radio_inexistente',
      });
      expect(unknownSelection.selectedRadioId, RadioState.defaultRadioId);
    });
  });

  group('3. Persistência híbrida e Backup', () {
    test('customização por drone e rádio global sobrevivem ao reload',
        () async {
      final store = InMemoryKeyValueStore();
      final repo = RecordsRepository(store: store);
      await repo.loadAll();
      await repo.setAllDronesUnlocked(true);
      await repo.addCoins(4000);

      const miniTuning = DroneTuning(
        ledColorHex: '#ff2e4c',
        armColorHex: '#5c6773',
        decalId: 'cyber',
        decalAccentHex: 0xFF00E5FF,
        motorPartId: 'motor_pro_2306',
        motorColorHex: 0xFF42A5F5,
        propellerPartId: 'prop_4blade_torque',
        propellerColorHex: 0xFFFFA726,
        cameraPartId: 'cam_action_4k',
        cameraFovDeg: 88.0,
      );
      const racerTuning = DroneTuning(
        ledColorHex: '#00ff66',
        armColorHex: '#3b5239',
        decalId: 'stripes',
        decalAccentHex: 0xFFFFD166,
        motorPartId: 'motor_eco_2004',
        motorColorHex: 0xFF4CAF50,
        propellerPartId: 'prop_2blade_eco',
        propellerColorHex: 0xFF66BB6A,
        cameraPartId: 'cam_starlight_nv',
        cameraFovDeg: 72.0,
      );

      expect(await repo.selectDroneModel('mini_scout'), isTrue);
      await repo.saveTuningForModel('mini_scout', miniTuning);
      expect(await repo.selectDroneModel('fpv_racer'), isTrue);
      await repo.saveTuningForModel('fpv_racer', racerTuning);

      expect(await repo.purchaseRadio('radio_sport_6ch'), isTrue);
      expect(await repo.upgradeRadio('radio_sport_6ch'), isTrue);
      final radioBefore = repo.workshopState.radioState;
      expect(radioBefore.selectedRadioId, 'radio_sport_6ch');
      expect(radioBefore.upgradeLevelFor('radio_sport_6ch'), 2);

      final reloaded = RecordsRepository(store: store);
      await reloaded.loadAll();

      expect(reloaded.tuningForModel('mini_scout'), equals(miniTuning));
      expect(reloaded.tuningForModel('fpv_racer'), equals(racerTuning));
      expect(reloaded.workshopState.radioState, equals(radioBefore));

      // O rádio é global: trocar o drone selecionado não o altera.
      expect(await reloaded.selectDroneModel('mini_scout'), isTrue);
      expect(reloaded.workshopState.radioState, equals(radioBefore));
      expect(reloaded.droneTuning, equals(miniTuning));
    });

    test('backup round-trip mantém schemaVersion 2 e estado híbrido', () async {
      final source = RecordsRepository(store: InMemoryKeyValueStore());
      await source.loadAll();
      await source.setAllDronesUnlocked(true);
      await source.addCoins(3000);

      const tuning = DroneTuning(
        ledColorHex: '#c04dff',
        armColorHex: '#d8e2ec',
        decalId: 'camo',
        decalAccentHex: 0xFF4E5D3A,
        motorPartId: 'motor_turbo_2508',
        motorColorHex: 0xFFFF7043,
        propellerPartId: 'prop_ducted_stealth',
        propellerColorHex: 0xFF455A64,
        cameraPartId: 'cam_cinema_gimbal',
        cameraFovDeg: 96.0,
        weightMultiplier: 1.12,
      );
      expect(await source.selectDroneModel('freestyle_apex'), isTrue);
      await source.saveTuningForModel('freestyle_apex', tuning);
      expect(await source.purchaseRadio('radio_crossfire_900'), isTrue);
      expect(await source.upgradeRadio('radio_crossfire_900'), isTrue);
      final radioBefore = source.workshopState.radioState;

      final rawBackup = source.exportBackupJson();
      final decoded = BackupService.decode(rawBackup);
      expect(decoded.schemaVersion, BackupPayload.currentSchemaVersion);
      expect(decoded.schemaVersion, 2);
      expect(decoded.workshop, isNotNull);
      expect(decoded.pilotProgress, isNotNull);
      expect(rawBackup, contains('"schemaVersion": 2'));

      final target = RecordsRepository(store: InMemoryKeyValueStore());
      await target.loadAll();
      await target.importBackupJson(rawBackup);

      expect(target.tuningForModel('freestyle_apex'), equals(tuning));
      expect(target.workshopState.radioState, equals(radioBefore));
      expect(target.workshopState.radioState.selectedRadioId,
          'radio_crossfire_900');
      expect(
          target.workshopState.radioState
              .upgradeLevelFor('radio_crossfire_900'),
          2);
    });
  });

  group('4. RemoteCatalogService', () {
    test('faz parsing do catálogo JSON versionado do repositório', () {
      final raw = File('catalog/workshop_catalog.json').readAsStringSync();
      final payload = RemoteCatalogService.decodePayload(raw);

      expect(payload.schemaVersion, RemoteCatalogPayload.currentSchemaVersion);
      expect(payload.catalogVersion, '2026.11.30');
      expect(payload.policy.defaultAllUnlocked, isTrue);
      expect(payload.drones.length, 8);
      expect(payload.motors.length, 4);
      expect(payload.propellers.length, 4);
      expect(payload.cameras.length, 4);
      expect(payload.decals.length, 7);
      expect(payload.radios.length, 4);
      expect(
        payload.radios.first.capabilities,
        contains(RadioCapability.returnToHome),
      );
    });

    test('atualiza dinamicamente preços, alcances, peças e política', () async {
      final payloadJson = jsonEncode({
        'schemaVersion': 1,
        'catalogVersion': 'remoto-teste',
        'policy': {
          'defaultAllUnlocked': false,
          'perDroneFields': ['priceCoins', 'name'],
          'globalFields': ['motors', 'radios'],
        },
        'drones': [
          {
            'id': 'mini_scout',
            'name': 'Mini Remoto',
            'category': 'Compacto',
            'description': 'Atualizado remotamente',
            'profileType': 'mini249g',
            'frameType': 'mini',
            'priceCoins': 123,
            'unlockedByDefault': true,
            'defaultLedHex': '#00d4ff',
            'defaultArmHex': '#181a1c',
            'massMultiplier': 1.0,
            'thrustMultiplier': 1.0,
            'batteryMultiplier': 1.0,
            'speedRating': 0.5,
            'agilityRating': 0.5,
            'batteryRating': 0.5,
            'stabilityRating': 0.5,
          },
        ],
        'motors': [
          {
            'id': 'motor_stock_2207',
            'name': 'Motor Remoto',
            'priceCoins': 777,
            'thrustMultiplier': 1.4,
          },
        ],
        'radios': [
          {
            'id': 'radio_starter_4ch',
            'name': 'Starter Remoto',
            'tier': 1,
            'priceCoins': 0,
            'baseRangeM': 1000,
            'rangeStepM': 100,
            'maxUpgradeLevel': 3,
            'upgradeBaseCost': 10,
            'upgradeCostStep': 5,
            'capabilities': ['basicFlight', 'returnToHome', 'flip360'],
          },
        ],
      });

      String? requestedUrl;
      final service = RemoteCatalogService(
        url: 'https://example.test/catalog.json',
        httpFetcher: (url) async {
          requestedUrl = url;
          return payloadJson;
        },
      );

      final applied = await service.fetchAndApply();
      expect(applied, isNotNull);
      expect(requestedUrl, 'https://example.test/catalog.json');
      expect(applied!.catalogVersion, 'remoto-teste');

      expect(WorkshopCatalog.defaultAllUnlocked, isFalse);
      expect(WorkshopCatalog.byId('mini_scout')!.name, 'Mini Remoto');
      expect(WorkshopCatalog.byId('mini_scout')!.priceCoins, 123);
      expect(
          WorkshopPartsCatalog.motorById('motor_stock_2207')!.priceCoins, 777);
      expect(RadioCatalog.byId('radio_starter_4ch')!.baseRangeM, 1000);
      expect(
        RadioCatalog.byId('radio_starter_4ch')!.capabilities,
        contains(RadioCapability.flip360),
      );

      // Merge parcial: itens ausentes no payload OTA permanecem no catálogo.
      expect(WorkshopCatalog.all, hasLength(8));
      expect(WorkshopCatalog.byId('fpv_racer'), isNotNull);
      expect(WorkshopPartsCatalog.motorById('motor_eco_2004'), isNotNull);
      expect(WorkshopPartsCatalog.propellerById('prop_2blade_eco'), isNotNull);
      expect(RadioCatalog.byId('radio_master_elrs'), isNotNull);
    });

    test('mescla payload OTA parcial sem apagar itens existentes', () {
      final payload = RemoteCatalogPayload(
        catalogVersion: 'parcial',
        drones: [WorkshopCatalog.defaultAll.first],
        motors: [WorkshopPartsCatalog.defaultMotors.first],
        radios: [RadioCatalog.defaultRadios.first],
      );

      final dronesBefore = WorkshopCatalog.all.length;
      final motorsBefore = WorkshopPartsCatalog.motors.length;
      final radiosBefore = RadioCatalog.all.length;

      RemoteCatalogService().applyPayloadToCatalogs(payload);

      expect(WorkshopCatalog.all.length, dronesBefore);
      expect(WorkshopPartsCatalog.motors.length, motorsBefore);
      expect(RadioCatalog.all.length, radiosBefore);
      expect(WorkshopCatalog.byId('fpv_racer'), isNotNull);
      expect(WorkshopPartsCatalog.motorById('motor_turbo_2508'), isNotNull);
      expect(RadioCatalog.byId('radio_master_elrs'), isNotNull);
    });

    test('rejeita schemaVersion inválido ou acima do suportado', () async {
      final unsupported = jsonEncode({
        'schemaVersion': RemoteCatalogPayload.kSupportedSchemaVersion + 1,
        'drones': [],
      });
      final invalid = jsonEncode({'schemaVersion': 'um', 'drones': []});
      final missing = jsonEncode({'catalogVersion': 'sem-schema'});

      expect(
        () => RemoteCatalogService.decodePayload(unsupported),
        throwsFormatException,
      );
      expect(
        () => RemoteCatalogService.decodePayload(invalid),
        throwsFormatException,
      );
      expect(
        () => RemoteCatalogService.decodePayload(missing),
        throwsFormatException,
      );

      final service = RemoteCatalogService(
        httpFetcher: (_) async => unsupported,
      );
      expect(await service.fetch(), isNull);
      expect(await service.fetchAndApply(), isNull);
      expect(WorkshopCatalog.byId('mini_scout')!.priceCoins, 0);
    });

    test('fallback seguro para erro de rede e JSON inválido', () async {
      final networkService = RemoteCatalogService(
        httpFetcher: (_) async => throw const SocketException('sem rede'),
      );
      expect(await networkService.fetch(), isNull);
      expect(await networkService.fetchAndApply(), isNull);

      final invalidJsonService = RemoteCatalogService(
        httpFetcher: (_) async => '{invalid json',
      );
      expect(await invalidJsonService.fetch(), isNull);
      expect(await invalidJsonService.fetchAndApply(), isNull);
      expect(RadioCatalog.byId('radio_starter_4ch')!.baseRangeM, 90);
      expect(WorkshopCatalog.byId('mini_scout')!.priceCoins, 0);
    });

    test('payload remoto sobrevive a round-trip toJson/fromJson', () {
      final original = RemoteCatalogPayload(
        catalogVersion: 'v1',
        updatedAt: '2026-11-30T00:00:00Z',
        policy: const RemoteCatalogPolicy(
          defaultAllUnlocked: false,
          perDroneFields: {'priceCoins'},
          globalFields: {'radios'},
        ),
        drones: WorkshopCatalog.defaultAll.take(2).toList(),
        motors: WorkshopPartsCatalog.defaultMotors.take(2).toList(),
        propellers: WorkshopPartsCatalog.defaultPropellers.take(1).toList(),
        cameras: WorkshopPartsCatalog.defaultCameras.take(1).toList(),
        decals: WorkshopPartsCatalog.defaultDecals.take(1).toList(),
        radios: RadioCatalog.defaultRadios.take(1).toList(),
      );

      final restored = RemoteCatalogPayload.fromJson(original.toJson());
      expect(restored.schemaVersion, 1);
      expect(restored.catalogVersion, 'v1');
      expect(restored.policy.defaultAllUnlocked, isFalse);
      expect(restored.drones.length, 2);
      expect(restored.radios.single.id, 'radio_starter_4ch');
    });
  });

  group('5. Física 6-DoF, RSSI e funções do rádio', () {
    test('peças de motor/hélice/câmera alteram os parâmetros 6-DoF', () {
      const stock = DroneTuning();
      const turbo = DroneTuning(
        motorPartId: 'motor_turbo_2508',
        propellerPartId: 'prop_4blade_torque',
      );
      const eco = DroneTuning(
        motorPartId: 'motor_eco_2004',
        propellerPartId: 'prop_2blade_eco',
      );
      const heavyCamera = DroneTuning(cameraPartId: 'cam_starlight_nv');

      final stockParams = QuadrotorPhysicsEngine.paramsForProfile(
        DroneProfile.fpvRacer,
        tuning: stock,
      );
      final turboParams = QuadrotorPhysicsEngine.paramsForProfile(
        DroneProfile.fpvRacer,
        tuning: turbo,
      );
      final ecoParams = QuadrotorPhysicsEngine.paramsForProfile(
        DroneProfile.fpvRacer,
        tuning: eco,
      );
      final cameraParams = QuadrotorPhysicsEngine.paramsForProfile(
        DroneProfile.fpvRacer,
        tuning: heavyCamera,
      );

      expect(turboParams.maxTotalThrustN,
          greaterThan(stockParams.maxTotalThrustN));
      expect(turboParams.massKg, greaterThan(stockParams.massKg));
      expect(turboParams.batteryCapacityWh,
          lessThan(stockParams.batteryCapacityWh));

      expect(ecoParams.maxTotalThrustN, lessThan(stockParams.maxTotalThrustN));
      expect(ecoParams.massKg, lessThan(stockParams.massKg));
      expect(ecoParams.batteryCapacityWh,
          greaterThan(stockParams.batteryCapacityWh));

      expect(
        cameraParams.massKg,
        closeTo(stockParams.massKg + (40.0 - 18.0) / 1000.0, 1e-9),
      );
    });

    test('degrada RSSI progressivamente conforme distância vs radioMaxRangeM',
        () async {
      final controller = SimulatorController(
        records: RecordsRepository(store: InMemoryKeyValueStore()),
      );
      addTearDown(controller.dispose);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(controller.activeRadioModel.id, 'radio_starter_4ch');
      expect(controller.radioMaxRangeM, 90.0);

      controller.armAndTakeoff();
      controller.setPosition(0, 0, 10);
      final near = controller.radioSignalStrength;
      controller.setPosition(45, 0, 10);
      final mid = controller.radioSignalStrength;
      controller.setPosition(89, 0, 10);
      final far = controller.radioSignalStrength;

      expect(near, greaterThan(mid));
      expect(mid, greaterThan(far));
      expect(far, lessThan(0.05));
    });

    test('ativa e recupera o failsafe de rádio por perda e retorno de sinal',
        () async {
      final controller = SimulatorController(
        records: RecordsRepository(store: InMemoryKeyValueStore()),
      );
      addTearDown(controller.dispose);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      controller.setWindMultiplier(0.0);

      controller.armAndTakeoff();
      controller.setPosition(0, 0, 12);
      controller.update(0.016);
      expect(controller.status, SimulatorStatus.hovering);

      controller.setManualInput(pitch: 0.2);
      controller.update(0.016);
      controller.setManualInput();
      expect(controller.status, SimulatorStatus.flying);

      for (var i = 0; i < 120 && !controller.isRadioFailsafeActive; i++) {
        controller.setPosition(180, 0, 20);
        controller.update(0.016);
      }

      expect(controller.isRadioFailsafeActive, isTrue);
      expect(controller.status, SimulatorStatus.rth);

      controller.setPosition(0, 0, 20);
      controller.update(0.016);
      expect(controller.isRadioFailsafeActive, isFalse);
    });

    test('triggerAutoManeuver, dual rates e auto hover respeitam capacidades',
        () async {
      final repo = RecordsRepository(store: InMemoryKeyValueStore());
      await repo.loadAll();
      await repo.savePilotProgress(
          repo.pilotProgress.copyWith(devUnlockAll: true));
      await repo.addCoins(5000);
      final controller = SimulatorController(records: repo);
      addTearDown(controller.dispose);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      controller.setWindMultiplier(0.0);

      // Starter não possui flip, roll, power flip, dual rates nem auto hover.
      expect(controller.hasRadioCapability(RadioCapability.flip360), isFalse);
      expect(
          controller.hasRadioCapability(RadioCapability.barrelRoll), isFalse);
      expect(controller.hasRadioCapability(RadioCapability.powerFlip), isFalse);
      expect(controller.toggleDualRates(), isFalse);
      expect(controller.toggleAutoHover(), isFalse);

      expect(await controller.purchaseRadio('radio_master_elrs'), isTrue);
      expect(controller.activeRadioModel.id, 'radio_master_elrs');
      expect(controller.hasRadioCapability(RadioCapability.autoHover), isTrue);

      Future<void> prepareFlying({double altitude = 20.0}) async {
        controller.reset();
        controller.armAndTakeoff();
        controller.setPosition(0, 0, altitude);
        controller.update(0.016);
        controller.setManualInput(pitch: 0.2);
        controller.update(0.016);
        controller.setManualInput();
      }

      await prepareFlying();
      expect(controller.status, SimulatorStatus.flying);

      // Altitude mínima de segurança bloqueia a manobra.
      controller.setPosition(0, 0, 2);
      expect(
        controller.triggerAutoManeuver(AutoManeuverType.flipForward),
        isFalse,
      );

      controller.setPosition(0, 0, 20);
      expect(
        controller.triggerAutoManeuver(AutoManeuverType.flipForward),
        isTrue,
      );
      expect(controller.activeAutoManeuver, AutoManeuverType.flipForward);
      for (var i = 0; i < 60; i++) {
        controller.update(0.016);
      }
      expect(controller.activeAutoManeuver, isNull);
      expect(controller.autoManeuverCooldownS, greaterThan(0.0));
      expect(
        controller.triggerAutoManeuver(AutoManeuverType.barrelRollRight),
        isFalse,
      );

      await prepareFlying();
      expect(
        controller.triggerAutoManeuver(AutoManeuverType.barrelRollRight),
        isTrue,
      );
      expect(controller.activeAutoManeuver, AutoManeuverType.barrelRollRight);

      await prepareFlying();
      expect(
        controller.triggerAutoManeuver(AutoManeuverType.powerFlip),
        isTrue,
      );
      expect(controller.activeAutoManeuver, AutoManeuverType.powerFlip);

      expect(controller.toggleDualRates(), isTrue);
      expect(controller.dualRatesActive, isTrue);
      expect(controller.toggleDualRates(), isTrue);
      expect(controller.dualRatesActive, isFalse);

      expect(controller.toggleAutoHover(), isTrue);
      expect(controller.autoHoverActive, isTrue);
      expect(controller.toggleAutoHover(), isTrue);
      expect(controller.autoHoverActive, isFalse);
    });
  });

  group('5b. Hélices com dutos e latência do rádio', () {
    test('PropellerPart.ducted aumenta amortecimento e arrasto no 6-DoF', () {
      const stock = DroneTuning();
      const ducted = DroneTuning(
        propellerPartId: 'prop_ducted_stealth',
      );

      final stockParams = QuadrotorPhysicsEngine.paramsForProfile(
        DroneProfile.fpvRacer,
        tuning: stock,
      );
      final ductedParams = QuadrotorPhysicsEngine.paramsForProfile(
        DroneProfile.fpvRacer,
        tuning: ducted,
      );

      expect(
        ductedParams.angularDamping,
        greaterThan(stockParams.angularDamping),
      );
      expect(
        ductedParams.bladeFlappingDrag,
        greaterThan(stockParams.bladeFlappingDrag),
      );
      expect(
        ductedParams.dragAreaCdA.x,
        greaterThan(stockParams.dragAreaCdA.x),
      );
      expect(
        ductedParams.maxTotalThrustN,
        lessThan(stockParams.maxTotalThrustN),
      );
    });

    test('latencyFactor suaviza sticks: rádio melhor responde mais rápido',
        () async {
      expect(
        SimulatorController.manualInputSmoothingAlpha(0.60, 0.016),
        greaterThan(
          SimulatorController.manualInputSmoothingAlpha(1.0, 0.016),
        ),
      );
      expect(
        SimulatorController.manualInputSmoothingAlpha(0.60, 0.0),
        0.0,
      );

      final repo = RecordsRepository(store: InMemoryKeyValueStore());
      await repo.loadAll();
      await repo.savePilotProgress(
          repo.pilotProgress.copyWith(devUnlockAll: true));
      await repo.addCoins(5000);
      final controller = SimulatorController(records: repo);
      addTearDown(controller.dispose);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      controller.setWindMultiplier(0.0);

      expect(controller.radioInputLatencyFactor, 1.0);
      controller.setManualInput(pitch: 1.0);
      controller.update(0.016);
      final slowResponse = controller.smoothedManualPitch;
      expect(slowResponse, greaterThan(0.0));
      expect(slowResponse, lessThan(1.0));

      controller.reset();
      expect(await controller.purchaseRadio('radio_master_elrs'), isTrue);
      expect(controller.radioInputLatencyFactor, 0.60);
      expect(controller.smoothedManualPitch, 0.0);

      controller.setManualInput(pitch: 1.0);
      controller.update(0.016);
      final fastResponse = controller.smoothedManualPitch;
      expect(fastResponse, greaterThan(slowResponse));
      expect(fastResponse, lessThanOrEqualTo(1.0));
    });
  });

  group('6. Verificação estática de assets/scene3d/index.html', () {
    test('contém preview da oficina, decals, rádio e nenhuma CDN externa', () {
      final html = File('assets/scene3d/index.html').readAsStringSync();

      expect(html, contains('createDecalTexture'));
      expect(html, contains('buildRadioMesh'));
      expect(html, contains('window.setWorkshopPreviewMode'));
      expect(html, contains('window.resetWorkshopCamera'));
      expect(html, contains('window.setWorkshopAutoRotate'));

      expect(html, isNot(contains('cdn.jsdelivr.net')));
      expect(html, isNot(contains('unpkg.com')));
      expect(html, isNot(contains('cdnjs.cloudflare.com')));
      expect(html, isNot(contains('http://')));
      expect(html, isNot(contains('https://')));
    });
  });

  group('7. Widgets em 640x360 sem overflow', () {
    Future<void> configureLandscape640x360(WidgetTester tester) async {
      tester.view.physicalSize = const Size(640, 360);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    }

    Finder findLargestScrollable() {
      return find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first;
    }

    testWidgets(
        'WorkshopScreen navega pelas 5 abas e troca cor/peça/adesivo/rádio',
        (tester) async {
      await configureLandscape640x360(tester);

      final repo = RecordsRepository(store: InMemoryKeyValueStore());
      await repo.loadAll();
      await repo.savePilotProgress(
          repo.pilotProgress.copyWith(devUnlockAll: true));
      await repo.addCoins(5000);

      await tester.pumpWidget(
        MaterialApp(
          home: WorkshopScreen(
            records: repo,
            initialTuning: const DroneTuning(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('workshop_coins_badge')), findsOneWidget);

      // DRONES: garante que os cards da lista são navegáveis.
      final droneCard = find.byKey(const Key('workshop_drone_card_mini_scout'));
      await tester.scrollUntilVisible(
        droneCard,
        100,
        scrollable: findLargestScrollable(),
      );
      expect(droneCard, findsOneWidget);
      expect(tester.takeException(), isNull);

      // VISUAL: troca a cor dos braços e o adesivo.
      await tester.tap(find.byKey(const Key('workshop_tab_visual')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final armSwatch = find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).color ==
                const Color(0xFF5C6773),
      );
      expect(armSwatch, findsWidgets);
      await tester.ensureVisible(armSwatch.first);
      await tester.tap(armSwatch.first);
      await tester.pumpAndSettle();
      expect(repo.droneTuning.armColorHex, '#5c6773');

      final decal = find.byKey(const Key('workshop_decal_stripes'));
      await tester.ensureVisible(decal);
      await tester.tap(decal);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('workshop_purchase_confirm_dialog')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('workshop_purchase_confirm')));
      await tester.pumpAndSettle();
      expect(repo.droneTuning.decalId, 'stripes');
      expect(tester.takeException(), isNull);

      // PEÇAS: equipa um motor e uma hélice.
      await tester.tap(find.byKey(const Key('workshop_tab_parts')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final motor = find.byKey(const Key('workshop_motor_motor_pro_2306'));
      await tester.ensureVisible(motor);
      await tester.tap(motor);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('workshop_purchase_confirm_dialog')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('workshop_purchase_confirm')));
      await tester.pumpAndSettle();
      expect(repo.droneTuning.motorPartId, 'motor_pro_2306');

      final propeller =
          find.byKey(const Key('workshop_prop_prop_4blade_torque'));
      await tester.ensureVisible(propeller);
      await tester.tap(propeller);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('workshop_purchase_confirm_dialog')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('workshop_purchase_confirm')));
      await tester.pumpAndSettle();
      expect(repo.droneTuning.propellerPartId, 'prop_4blade_torque');
      expect(tester.takeException(), isNull);

      // Deixa o SnackBar de compra expirar para não cobrir o botão da rádio.
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      // RÁDIO: compra e depois melhora a antena.
      await tester.tap(find.byKey(const Key('workshop_tab_radio')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(
        find.byKey(const Key('workshop_radio_card_radio_sport_6ch')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('workshop_radio_action_btn')),
      );
      await tester.tap(find.byKey(const Key('workshop_radio_action_btn')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('workshop_purchase_confirm_dialog')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('workshop_purchase_confirm')));
      await tester.pumpAndSettle();

      expect(repo.workshopState.radioState.isOwned('radio_sport_6ch'), isTrue);
      expect(repo.workshopState.radioState.selectedRadioId, 'radio_sport_6ch');

      final upgradeBtn = find.byKey(const Key('workshop_radio_upgrade_btn'));
      await tester.ensureVisible(upgradeBtn);
      await tester.tap(upgradeBtn);
      await tester.pumpAndSettle();
      expect(
        repo.workshopState.radioState.upgradeLevelFor('radio_sport_6ch'),
        2,
      );
      expect(tester.takeException(), isNull);

      // TUNING: última aba também renderiza sem overflow.
      await tester.tap(find.byKey(const Key('workshop_tab_tuning')));
      await tester.pumpAndSettle();
      expect(
          find.byKey(const Key('workshop_tuning_reset_btn')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'GameHudOverlay mostra badge de sinal e botões conforme o rádio',
        (tester) async {
      await configureLandscape640x360(tester);

      final repo = RecordsRepository(store: InMemoryKeyValueStore());
      await repo.loadAll();
      final controller = SimulatorController(records: repo);
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: GameHudOverlay(controller: controller)),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('hud_radio_signal_badge')), findsOneWidget);
      expect(find.byKey(const Key('hud_radio_actions_bar')), findsNothing);
      expect(find.byKey(const Key('btn_radio_flip')), findsNothing);

      await repo.addCoins(5000);
      expect(await controller.purchaseRadio('radio_master_elrs'), isTrue);
      await tester.pump();

      expect(find.byKey(const Key('hud_radio_signal_badge')), findsOneWidget);
      expect(find.byKey(const Key('hud_radio_actions_bar')), findsOneWidget);
      expect(find.byKey(const Key('btn_radio_flip')), findsOneWidget);
      expect(find.byKey(const Key('btn_radio_roll')), findsOneWidget);
      expect(find.byKey(const Key('btn_radio_power_flip')), findsOneWidget);
      expect(find.byKey(const Key('btn_radio_turbo')), findsOneWidget);
      expect(find.byKey(const Key('btn_radio_hover')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

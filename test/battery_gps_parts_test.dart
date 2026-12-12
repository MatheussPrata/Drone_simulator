import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drone_simulator/models/drone_profile.dart';
import 'package:drone_simulator/models/workshop.dart';
import 'package:drone_simulator/models/workshop_parts.dart';
import 'package:drone_simulator/services/backup_service.dart';
import 'package:drone_simulator/services/records_repository.dart';
import 'package:drone_simulator/services/remote_catalog_service.dart';
import 'package:drone_simulator/simulation/quadrotor_physics_6dof.dart';
import 'package:drone_simulator/simulation/simulator_controller.dart';
import 'package:drone_simulator/ui/screens/workshop_screen.dart';
import 'package:drone_simulator/widgets/map_settings_modal.dart';

void main() {
  setUp(() {
    WorkshopCatalog.resetToDefaults();
    WorkshopPartsCatalog.resetToDefaults();
  });

  tearDown(() {
    WorkshopCatalog.resetToDefaults();
    WorkshopPartsCatalog.resetToDefaults();
  });

  group('1. BatteryPart e GpsPart — JSON e igualdade', () {
    test('BatteryPart preserva todos os campos no round-trip JSON', () {
      const original = BatteryPart(
        id: 'battery_custom_test',
        name: 'Teste Li-Ion',
        description: 'Pacote de teste com todos os campos.',
        priceCoins: 432,
        capacityMultiplier: 1.62,
        massGrams: 88.5,
        dischargeMultiplier: 0.91,
        defaultColorHex: '#12AB34',
        packScale: 1.27,
        cellCount: 5,
        visualStyle: 'liion_cells',
      );

      final restored = BatteryPart.fromJson(original.toJson());

      expect(restored, equals(original));
      expect(restored.hashCode, original.hashCode);
      expect(
        restored,
        isNot(equals(
          const BatteryPart(
            id: 'battery_custom_test',
            name: 'Teste Li-Ion',
            description: 'Pacote de teste com todos os campos.',
            priceCoins: 432,
            capacityMultiplier: 1.62,
            massGrams: 88.5,
            dischargeMultiplier: 0.91,
            defaultColorHex: '#12AB34',
            packScale: 1.27,
            cellCount: 5,
            visualStyle: 'heavy_6s',
          ),
        )),
      );
    });

    test('GpsPart preserva todos os campos no round-trip JSON', () {
      const original = GpsPart(
        id: 'gps_custom_test',
        name: 'RTK de Teste',
        description: 'Módulo de teste com todos os campos.',
        priceCoins: 777,
        positionAccuracyM: 0.21,
        stabilityMultiplier: 1.42,
        windRejection: 0.61,
        failureResistance: 0.92,
        rthReliability: 0.985,
        massGrams: 39.5,
        defaultColorHex: '#A1B2C3',
        antennaScale: 1.33,
        visualStyle: 'rtk_dual',
      );

      final restored = GpsPart.fromJson(original.toJson());

      expect(restored, equals(original));
      expect(restored.hashCode, original.hashCode);
      expect(restored.positionAccuracyM, 0.21);
      expect(restored.windRejection, 0.61);
      expect(restored.rthReliability, 0.985);
    });

    test('fromJson usa padrões stock quando o JSON está incompleto', () {
      final battery = BatteryPart.fromJson({'id': 'battery_x'});
      expect(battery.capacityMultiplier, 1.0);
      expect(battery.massGrams, 0.0);
      expect(battery.cellCount, 3);
      expect(battery.visualStyle, 'compact_lipo');

      final gps = GpsPart.fromJson({'id': 'gps_x'});
      expect(gps.positionAccuracyM, 3.2);
      expect(gps.failureResistance, 0.0);
      expect(gps.rthReliability, 0.6);
      expect(gps.visualStyle, 'integrated');
    });
  });

  group('2. Retrocompatibilidade e persistência do DroneTuning', () {
    test('fromJson sem batteryPartId/gpsPartId cai nos módulos stock', () {
      final tuning = DroneTuning.fromJson({
        'ledColorHex': '#ff7a00',
        'motorPartId': 'motor_pro_2306',
        'propellerPartId': 'prop_4blade_torque',
      });

      expect(tuning.motorPartId, 'motor_pro_2306');
      expect(tuning.propellerPartId, 'prop_4blade_torque');
      expect(tuning.batteryPartId, 'battery_stock_3s');
      expect(tuning.gpsPartId, 'gps_basic');
    });

    test('RecordsRepository persiste tuning por modelo e BackupService restaura',
        () async {
      final store = InMemoryKeyValueStore();
      final repo = RecordsRepository(store: store);
      await repo.loadAll();
      await repo.setAllDronesUnlocked(true);

      expect(await repo.selectDroneModel('mini_scout'), isTrue);
      const miniTuning = DroneTuning(
        motorPartId: 'motor_eco_2004',
        batteryPartId: 'battery_liion_lr',
        gpsPartId: 'gps_rtk_dual',
      );
      await repo.saveDroneTuning(miniTuning);
      expect(repo.droneTuning, miniTuning);

      expect(await repo.selectDroneModel('fpv_racer'), isTrue);
      const raceTuning = DroneTuning(
        decalId: 'stripes',
        batteryPartId: 'battery_lipo_4s_race',
        gpsPartId: 'gps_mast_pro',
      );
      await repo.saveDroneTuning(raceTuning);
      expect(repo.droneTuning, raceTuning);
      expect(repo.tuningForModel('mini_scout'), miniTuning);

      final reloaded = RecordsRepository(store: store);
      await reloaded.loadAll();
      expect(reloaded.tuningForModel('mini_scout'), miniTuning);
      expect(reloaded.tuningForModel('fpv_racer'), raceTuning);
      expect(reloaded.droneTuning, raceTuning);

      final backupJson = reloaded.exportBackupJson();
      final payload = BackupService.decode(backupJson);
      expect(payload.droneTuning, isNotNull);
      expect(
        DroneTuning.fromJson(payload.droneTuning!),
        raceTuning,
      );

      final restored = RecordsRepository(store: InMemoryKeyValueStore());
      await restored.loadAll();
      await restored.importBackupJson(backupJson);
      expect(restored.tuningForModel('mini_scout'), miniTuning);
      expect(restored.tuningForModel('fpv_racer'), raceTuning);
    });
  });

  group('3. Catálogo OTA (RemoteCatalogService)', () {
    test('catalog/workshop_catalog.json traz batteries e gpsModules', () {
      final raw = File('catalog/workshop_catalog.json').readAsStringSync();
      final payload = RemoteCatalogService.decodePayload(raw);

      expect(payload.catalogVersion, isNotEmpty);
      expect(payload.batteries, hasLength(4));
      expect(payload.gpsModules, hasLength(4));

      final batteryIds = payload.batteries.map((b) => b.id).toList();
      expect(
        batteryIds,
        containsAll([
          'battery_stock_3s',
          'battery_lipo_4s_race',
          'battery_lipo_6s_pro',
          'battery_liion_lr',
        ]),
      );

      final gpsIds = payload.gpsModules.map((g) => g.id).toList();
      expect(
        gpsIds,
        containsAll([
          'gps_basic',
          'gps_m10_mini',
          'gps_mast_pro',
          'gps_rtk_dual',
        ]),
      );

      final liion = payload.batteries
          .firstWhere((b) => b.id == 'battery_liion_lr');
      expect(liion.capacityMultiplier, 1.72);
      expect(liion.massGrams, 95.0);

      final rtk =
          payload.gpsModules.firstWhere((g) => g.id == 'gps_rtk_dual');
      expect(rtk.failureResistance, 0.9);
      expect(rtk.rthReliability, 0.99);
    });

    test('fetch OTA via httpFetcher aplica batteries e gpsModules customizados',
        () async {
      final otaJson = jsonEncode({
        'schemaVersion': 1,
        'catalogVersion': '2026.11.30-test',
        'updatedAt': '2026-11-30T00:00:00Z',
        'policy': {'defaultAllUnlocked': true},
        'batteries': [
          {
            'id': 'battery_ota_test',
            'name': 'OTA LiPo',
            'description': 'Bateria remota de teste.',
            'priceCoins': 123,
            'capacityMultiplier': 1.33,
            'massGrams': 55.0,
            'dischargeMultiplier': 0.95,
            'defaultColorHex': '#334455',
            'packScale': 1.10,
            'cellCount': 4,
            'visualStyle': 'race_pack',
          }
        ],
        'gpsModules': [
          {
            'id': 'gps_ota_test',
            'name': 'OTA RTK',
            'description': 'GPS remoto de teste.',
            'priceCoins': 321,
            'positionAccuracyM': 0.4,
            'stabilityMultiplier': 1.3,
            'windRejection': 0.5,
            'failureResistance': 0.88,
            'rthReliability': 0.97,
            'massGrams': 30.0,
            'defaultColorHex': '#556677',
            'antennaScale': 1.25,
            'visualStyle': 'rtk_dual',
          }
        ],
      });

      String? requestedUrl;
      final service = RemoteCatalogService(
        url: 'https://example.test/catalog.json',
        httpFetcher: (url) async {
          requestedUrl = url;
          return otaJson;
        },
      );

      final payload = await service.fetch();
      expect(requestedUrl, 'https://example.test/catalog.json');
      expect(payload, isNotNull);
      expect(payload!.catalogVersion, '2026.11.30-test');

      service.applyPayloadToCatalogs(payload);
      expect(
        WorkshopPartsCatalog.batteryById('battery_ota_test')?.massGrams,
        55.0,
      );
      expect(
        WorkshopPartsCatalog.gpsModuleById('gps_ota_test')?.rthReliability,
        0.97,
      );
    });
  });

  group('4. Física 6-DoF — baterias e GPS', () {
    final base = QuadrotorPhysicsEngine.paramsForProfile(
      DroneProfile.fpvRacer,
    );
    final stock = QuadrotorPhysicsEngine.paramsForProfile(
      DroneProfile.fpvRacer,
      tuning: const DroneTuning(),
    );

    test('bateria stock é neutra frente aos parâmetros base', () {
      expect(stock.massKg, closeTo(base.massKg, 1e-9));
      expect(stock.maxTotalThrustN, closeTo(base.maxTotalThrustN, 1e-9));
      expect(stock.batteryCapacityWh, closeTo(base.batteryCapacityWh, 1e-9));
      expect(stock.angularDamping, closeTo(base.angularDamping, 1e-9));
    });

    test('battery_liion_lr aumenta capacidade e massa', () {
      final liion = QuadrotorPhysicsEngine.paramsForProfile(
        DroneProfile.fpvRacer,
        tuning: const DroneTuning(batteryPartId: 'battery_liion_lr'),
      );

      expect(liion.massKg, greaterThan(stock.massKg));
      expect(liion.massKg, closeTo(stock.massKg + 0.095, 1e-9));
      expect(liion.batteryCapacityWh, greaterThan(stock.batteryCapacityWh));
      expect(
        liion.batteryCapacityWh,
        closeTo(stock.batteryCapacityWh * (1.72 / 0.85), 1e-6),
      );
    });

    test('battery_lipo_4s_race privilegia descarga e fica abaixo da Li-Ion', () {
      final racePart =
          WorkshopPartsCatalog.batteryById('battery_lipo_4s_race')!;
      final race = QuadrotorPhysicsEngine.paramsForProfile(
        DroneProfile.fpvRacer,
        tuning: const DroneTuning(batteryPartId: 'battery_lipo_4s_race'),
      );
      final liion = QuadrotorPhysicsEngine.paramsForProfile(
        DroneProfile.fpvRacer,
        tuning: const DroneTuning(batteryPartId: 'battery_liion_lr'),
      );

      expect(racePart.dischargeMultiplier, greaterThan(1.0));
      expect(race.massKg, greaterThan(stock.massKg));
      expect(
        race.batteryCapacityWh,
        closeTo(stock.batteryCapacityWh * (1.12 / 1.15), 1e-6),
      );
      expect(race.batteryCapacityWh, lessThan(liion.batteryCapacityWh));
    });

    test('gps_rtk_dual eleva angularDamping e estabilidade frente ao stock', () {
      final rtk = QuadrotorPhysicsEngine.paramsForProfile(
        DroneProfile.fpvRacer,
        tuning: const DroneTuning(gpsPartId: 'gps_rtk_dual'),
      );
      final rtkPart = WorkshopPartsCatalog.gpsModuleById('gps_rtk_dual')!;
      final basicPart = WorkshopPartsCatalog.gpsModuleById('gps_basic')!;

      expect(rtkPart.stabilityMultiplier,
          greaterThan(basicPart.stabilityMultiplier));
      expect(rtk.angularDamping, greaterThan(stock.angularDamping));
      expect(
        rtk.angularDamping,
        closeTo(
          base.angularDamping + (rtkPart.stabilityMultiplier - 1.0) * 0.35,
          1e-9,
        ),
      );
      expect(rtk.massKg, closeTo(stock.massKg + 0.042, 1e-9));
    });
  });

  group('5. SimulatorController — vento, falha de GPS e RTH', () {
    SimulatorController createController(DroneTuning tuning) {
      final controller = SimulatorController(
        records: RecordsRepository(store: InMemoryKeyValueStore()),
      );
      controller.setDroneTuning(tuning, persist: false);
      return controller;
    }

    test('gps_rtk_dual rejeita mais vento/turbulência que o gps_basic', () {
      final basic = createController(const DroneTuning());
      addTearDown(basic.dispose);
      basic.setWeatherPreset(WeatherPreset.windy);

      final rtk = createController(
        const DroneTuning(gpsPartId: 'gps_rtk_dual'),
      );
      addTearDown(rtk.dispose);
      rtk.setWeatherPreset(WeatherPreset.windy);

      expect(basic.activeGpsPart.windRejection, 0.0);
      expect(
        rtk.activeGpsPart.windRejection,
        greaterThan(basic.activeGpsPart.windRejection),
      );
      expect(
        rtk.sixDof.baseWindWorld.length,
        closeTo(basic.sixDof.baseWindWorld.length, 1e-9),
      );
      expect(
        rtk.sixDof.turbulenceIntensity,
        lessThan(basic.sixDof.turbulenceIntensity),
      );
    });

    test('gps_basic perde GPS em clima moderado; gps_rtk_dual resiste', () {
      final weather = WeatherProfile.forPreset(
        WeatherPreset.rainy,
        realisticFailuresEnabled: true,
        gpsLossEnabled: true,
      );

      final basic = createController(const DroneTuning());
      addTearDown(basic.dispose);
      basic.setWeatherProfile(weather);
      basic.update(0.016);
      expect(basic.isGpsLost, isTrue);

      final rtk = createController(
        const DroneTuning(gpsPartId: 'gps_rtk_dual'),
      );
      addTearDown(rtk.dispose);
      rtk.setWeatherProfile(weather);
      rtk.update(0.016);
      expect(rtk.isGpsLost, isFalse);
    });

    test('failsafe de rádio usa RTH com alta rthReliability mesmo sem GPS', () {
      final controller = createController(
        const DroneTuning(gpsPartId: 'gps_rtk_dual'),
      );
      addTearDown(controller.dispose);
      controller.setWeatherProfile(
        WeatherProfile.forPreset(
          WeatherPreset.storm,
          realisticFailuresEnabled: true,
          gpsLossEnabled: true,
        ),
      );

      controller.armAndTakeoff();
      for (var i = 0; i < 400; i++) {
        controller.update(0.016);
        if (controller.status == SimulatorStatus.hovering) break;
      }
      expect(controller.isGpsLost, isTrue);
      expect(controller.status, SimulatorStatus.hovering);

      controller.setPosition(150.0, 0.0, 100.0);
      for (var i = 0;
          i < 300 && !controller.isRadioFailsafeActive;
          i++) {
        controller.update(0.016);
      }

      expect(controller.isRadioFailsafeActive, isTrue);
      expect(controller.status, SimulatorStatus.rth);
      expect(controller.isRTH, isTrue);
    });

    test('gps_basic sem GPS degrada o failsafe para pouso local', () {
      final controller = createController(const DroneTuning());
      addTearDown(controller.dispose);
      controller.setWeatherProfile(
        WeatherProfile.forPreset(
          WeatherPreset.rainy,
          realisticFailuresEnabled: true,
          gpsLossEnabled: true,
        ),
      );

      controller.armAndTakeoff();
      for (var i = 0; i < 400; i++) {
        controller.update(0.016);
        if (controller.status == SimulatorStatus.hovering) break;
      }
      expect(controller.isGpsLost, isTrue);

      controller.setPosition(150.0, 0.0, 100.0);
      for (var i = 0;
          i < 300 && !controller.isRadioFailsafeActive;
          i++) {
        controller.update(0.016);
      }

      expect(controller.isRadioFailsafeActive, isTrue);
      expect(controller.status, SimulatorStatus.landing);
      expect(controller.isRTH, isFalse);
    });
  });

  group('6. Cena Three.js — módulos visuais de bateria e GPS', () {
    test('index.html contém montagens, estilos e ids de bateria/GPS', () {
      final html = File('assets/scene3d/index.html').readAsStringSync();
      const tokens = [
        'addBatteryModule',
        'addGpsModule',
        'batteryMounts',
        'gpsMounts',
        'compact_lipo',
        'race_pack',
        'heavy_6s',
        'liion_cells',
        'integrated',
        'ceramic_fin',
        'mast_puck',
        'rtk_dual',
        'batteryPartId',
        'gpsPartId',
      ];

      for (final token in tokens) {
        expect(html.contains(token), isTrue, reason: 'token ausente: $token');
      }
    });
  });

  group('7. Widgets em 640x360 sem overflow', () {
    Future<void> configureLandscape640x360(WidgetTester tester) async {
      tester.view.physicalSize = const Size(640, 360);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    }

    testWidgets(
        'WorkshopScreen aba PEÇAS equipa bateria Li-Ion e GPS RTK no repositório',
        (tester) async {
      await configureLandscape640x360(tester);

      final repo = RecordsRepository(store: InMemoryKeyValueStore());
      await repo.loadAll();
      await repo.savePilotProgress(
          repo.pilotProgress.copyWith(devUnlockAll: true));
      await repo.addCoins(2000);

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

      await tester.tap(find.byKey(const Key('workshop_tab_parts')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final battery =
          find.byKey(const Key('workshop_battery_battery_liion_lr'));
      expect(battery, findsOneWidget);
      await tester.ensureVisible(battery);
      await tester.pumpAndSettle();
      await tester.tap(battery);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('workshop_purchase_confirm_dialog')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('workshop_purchase_confirm')));
      await tester.pumpAndSettle();

      expect(repo.droneTuning.batteryPartId, 'battery_liion_lr');
      expect(tester.takeException(), isNull);

      // Deixa o SnackBar de compra expirar para não cobrir o item de GPS.
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      final gps = find.byKey(const Key('workshop_gps_gps_rtk_dual'));
      expect(gps, findsOneWidget);
      await tester.ensureVisible(gps);
      await tester.pumpAndSettle();
      await tester.tap(gps);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('workshop_purchase_confirm_dialog')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('workshop_purchase_confirm')));
      await tester.pumpAndSettle();

      expect(repo.droneTuning.gpsPartId, 'gps_rtk_dual');
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'MapSettingsModal exibe bateria e GPS ativos sem overflow em 640x360',
        (tester) async {
      await configureLandscape640x360(tester);

      final controller = SimulatorController(
        records: RecordsRepository(store: InMemoryKeyValueStore()),
      );
      addTearDown(controller.dispose);
      controller.setDroneTuning(
        const DroneTuning(
          batteryPartId: 'battery_liion_lr',
          gpsPartId: 'gps_rtk_dual',
        ),
        persist: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MapSettingsModal(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const Key('modal_workshop_summary')),
        findsOneWidget,
      );
      expect(find.textContaining('Li-Ion Longo Alcance'), findsOneWidget);
      expect(find.textContaining('RTK Banda Dupla Pro'), findsOneWidget);
    });
  });
}

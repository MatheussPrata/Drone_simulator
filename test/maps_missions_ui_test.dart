import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:drone_simulator/models/flight_map.dart';
import 'package:drone_simulator/services/records_repository.dart';
import 'package:drone_simulator/simulation/simulator_controller.dart';
import 'package:drone_simulator/ui/screens/home_menu_screen.dart';
import 'package:drone_simulator/widgets/game_hud_overlay.dart';
import 'package:drone_simulator/widgets/mini_map_widget.dart';

Future<RecordsRepository> _repository({bool withMasterRadio = false}) async {
  final repo = RecordsRepository(
    store: InMemoryKeyValueStore(),
    infiniteCoins: true,
  );
  await repo.loadAll();
  if (withMasterRadio) {
    final purchased = await repo.purchaseRadio('radio_master_elrs');
    expect(purchased, isTrue);
    final selected = await repo.selectRadio('radio_master_elrs');
    expect(selected, isTrue);
  }
  return repo;
}

void main() {
  group('Bloco D — UI, HUD e Minimapa', () {
    testWidgets(
        'HomeMenuScreen mostra 6 mapas, filtros de foco e gate de missão '
        'Starter 4CH vs Master ELRS em 640x360', (tester) async {
      await tester.binding.setSurfaceSize(const Size(640, 360));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final starterRepo = await _repository();
      await tester.pumpWidget(
        MaterialApp(home: HomeMenuScreen(recordsRepository: starterRepo)),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      for (final map in FlightMap.availableMaps) {
        expect(find.byKey(Key('home_map_${map.id}')), findsOneWidget);
      }

      // Filtro rápido: FPV mostra apenas os mapas com foco FPV.
      await tester.tap(find.byKey(const Key('home_map_filter_fpv')));
      await tester.pump();
      expect(
          find.byKey(const Key('home_map_bando_industrial')), findsOneWidget);
      expect(find.byKey(const Key('home_map_canion_represa')), findsOneWidget);
      expect(find.byKey(const Key('home_map_distrito_urbano')), findsNothing);

      await tester.tap(find.byKey(const Key('home_map_filter_all')));
      await tester.pump();
      await tester.ensureVisible(
        find.byKey(const Key('home_map_porto_costeiro')),
      );
      await tester.tap(find.byKey(const Key('home_map_porto_costeiro')));
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('mode_missions')));
      await tester.tap(find.byKey(const Key('mode_missions')));
      await tester.pump();

      final blockedMission =
          find.byKey(const Key('home_mission_cargo_terminal_leste'));
      expect(blockedMission, findsOneWidget);
      expect(
        find.byKey(const Key('home_mission_improve_cargo_terminal_leste')),
        findsOneWidget,
      );
      expect(find.text('MELHORAR RÁDIO'), findsWidgets);
      expect(find.textContaining('Requer rádio ≥'), findsWidgets);

      await tester.ensureVisible(blockedMission);
      await tester.tap(blockedMission);
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.textContaining('Requer alcance'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      // Com Master ELRS a mesma missão fica desbloqueada e sem cadeado.
      final masterRepo = await _repository(withMasterRadio: true);
      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey('app_master_radio'),
          home: HomeMenuScreen(
            key: const ValueKey('home_master_radio'),
            recordsRepository: masterRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('home_map_porto_costeiro')),
      );
      await tester.tap(find.byKey(const Key('home_map_porto_costeiro')));
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('mode_missions')));
      await tester.tap(find.byKey(const Key('mode_missions')));
      await tester.pump();

      expect(
        find.byKey(const Key('home_mission_cargo_terminal_leste')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('home_mission_improve_cargo_terminal_leste')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('GameHudOverlay exibe badge de carga e badge REC em 640x360',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(640, 360));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      // ── Carga: coleta no Ponto A e badge de carga ativa. ──
      final cargoController = SimulatorController(
        records: await _repository(),
      );
      addTearDown(cargoController.dispose);
      cargoController.setSimulatorMode(SimulatorMode.missions);
      final cargoMission =
          AerialMission.forMap(cargoController.activeMap).firstWhere(
        (m) => m.kind == MissionKind.cargoDelivery && m.tier == 1,
      );
      expect(cargoController.selectMission(cargoMission), isTrue);

      final cargoManager = cargoController.missionManager!;
      if (!cargoManager.isActive) cargoManager.start();
      final pickup = cargoManager.activeCheckpoint!;
      final pickupTicks = ((pickup.requiredHoverSec / 0.2).ceil().clamp(1, 50)) + 2;
      for (var i = 0; i < pickupTicks; i++) {
        cargoManager.update(
          dt: 0.2,
          x: pickup.x,
          y: pickup.y,
          z: pickup.z,
          isLanded: false,
          isGrounded: false,
          groundHeightM: 0,
          crashed: false,
          inNoFlyZone: false,
          geofenceBreach: false,
        );
      }
      expect(cargoManager.isCarryingCargo, isTrue);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: GameHudOverlay(controller: cargoController)),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('hud_cargo_badge')), findsOneWidget);
      expect(find.textContaining('📦 CARGA:'), findsOneWidget);
      expect(find.text('Entregue suavemente no Ponto B'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // ── Filmagem: alvo enquadrado inicia REC e barra de progresso. ──
      final filmController = SimulatorController(
        records: await _repository(withMasterRadio: true),
      );
      addTearDown(filmController.dispose);
      filmController.setSimulatorMode(SimulatorMode.missions);
      final filmMission = AerialMission.forMap(filmController.activeMap)
          .firstWhere((m) => m.kind == MissionKind.aerialFilming);
      expect(filmController.selectMission(filmMission), isTrue);

      final filmManager = filmController.missionManager!;
      final filmCp = filmManager.activeCheckpoint!;
      final heading = math.atan2(
        filmCp.subjectX! - filmCp.x,
        filmCp.subjectY! - filmCp.y,
      );
      filmManager.update(
        dt: 0.5,
        x: filmCp.x,
        y: filmCp.y,
        z: filmCp.z,
        isLanded: false,
        isGrounded: false,
        groundHeightM: 0,
        crashed: false,
        inNoFlyZone: false,
        geofenceBreach: false,
        headingRad: heading,
      );
      expect(filmManager.isRecording, isTrue);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: GameHudOverlay(controller: filmController)),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('hud_filming_rec_badge')), findsOneWidget);
      expect(find.textContaining('● REC'), findsOneWidget);
      expect(
        find.byKey(const Key('hud_filming_progress_bar')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'MiniMapWidget desenha o alcance do rádio mantendo uma única '
        'CircleLayer', (tester) async {
      await tester.binding.setSurfaceSize(const Size(640, 360));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = SimulatorController(records: await _repository());
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox.expand(
              child: MiniMapWidget(
                controller: controller,
                showControls: false,
                offlineVectorMode: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(CircleLayer), findsOneWidget);
      final layer = tester.widget<CircleLayer>(find.byType(CircleLayer));
      final radioCircle = layer.circles.where(
        (circle) =>
            circle.useRadiusInMeter &&
            (circle.radius - controller.radioMaxRangeM).abs() < 0.01,
      );
      expect(radioCircle, isNotEmpty);
      expect(tester.takeException(), isNull);
    });
  });
}

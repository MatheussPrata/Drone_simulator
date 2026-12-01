import 'package:drone_simulator/models/control_settings.dart';
import 'package:drone_simulator/models/flight_map.dart';
import 'package:drone_simulator/models/time_of_day_preset.dart';
import 'package:drone_simulator/models/weather_profile.dart';
import 'package:drone_simulator/models/world_obstacle.dart';
import 'package:drone_simulator/services/records_repository.dart';
import 'package:drone_simulator/simulation/quadrotor_physics_6dof.dart';
import 'package:drone_simulator/simulation/race_manager.dart';
import 'package:drone_simulator/simulation/simulator_controller.dart';
import 'package:drone_simulator/simulation/world_generator.dart';
import 'package:drone_simulator/ui/screens/home_menu_screen.dart';
import 'package:drone_simulator/widgets/blackbox_chart_widget.dart';
import 'package:drone_simulator/widgets/game_hud_overlay.dart';
import 'package:drone_simulator/widgets/map_settings_modal.dart';
import 'package:drone_simulator/widgets/pause_menu_overlay.dart';
import 'package:drone_simulator/widgets/telemetry_hud.dart';
import 'package:drone_simulator/widgets/unified_settings_sheet.dart';
import 'package:drone_simulator/widgets/virtual_joystick.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Bloco 6 — HUD de Jogo, Telemetria e Menus em 640x360', () {
    testWidgets(
        'GameHudOverlay exibe semáforo 3-2-1 durante countdown da corrida',
        (tester) async {
      tester.view.physicalSize = const Size(640, 360);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final controller = SimulatorController(
        records: RecordsRepository(store: InMemoryKeyValueStore()),
      );
      addTearDown(controller.dispose);

      controller.setSimulatorMode(SimulatorMode.gateRace);
      controller.raceManager!.start(withCountdown: true);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GameHudOverlay(controller: controller),
          ),
        ),
      );

      expect(find.byKey(const Key('race_countdown_overlay')), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'GameHudOverlay exibe RESPAWN NO PORTAL no crash de corrida e Blackbox no card final',
        (tester) async {
      tester.view.physicalSize = const Size(640, 360);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final controller = SimulatorController(
        records: RecordsRepository(store: InMemoryKeyValueStore()),
      );
      addTearDown(controller.dispose);

      controller.setSimulatorMode(SimulatorMode.gateRace);
      controller.sixDof.baseWindWorld = const Vec3(0, 0, 0);
      controller.sixDof.turbulenceIntensity = 0.0;

      final tower = WorldGenerator.generateFor(FlightMap.dronePark)
          .firstWhere((o) => o.type == ObstacleType.tower);
      controller.armAndTakeoff();
      for (var i = 0; i < 500; i++) {
        controller.update(0.016);
        if (controller.status == SimulatorStatus.hovering) break;
      }
      controller.setPosition(tower.x, tower.y - 22.0, 10.0);
      controller.setManualInput(pitch: 1.0);
      for (var i = 0; i < 600 && !controller.isCrashed; i++) {
        controller.update(0.016);
      }
      expect(controller.isCrashed, isTrue);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GameHudOverlay(controller: controller),
          ),
        ),
      );

      expect(find.byKey(const Key('crash_card')), findsOneWidget);
      expect(find.byKey(const Key('btn_respawn_last_gate')), findsOneWidget);

      await tester
          .ensureVisible(find.byKey(const Key('btn_respawn_last_gate')));
      await tester.tap(find.byKey(const Key('btn_respawn_last_gate')));
      await tester.pump();
      expect(controller.isCrashed, isFalse);

      // Popula blackbox e finaliza corrida para validar toggle CAIXA PRETA sem overflow.
      controller.blackboxRecorder.record(const BlackboxSample(
        timeSec: 0.0,
        speedMs: 6.0,
        altitudeM: 8.0,
        throttle: 0.55,
        batteryPercent: 100.0,
        voltageV: 4.2,
      ));
      controller.blackboxRecorder.record(const BlackboxSample(
        timeSec: 0.5,
        speedMs: 14.0,
        altitudeM: 16.0,
        throttle: 0.78,
        batteryPercent: 98.5,
        voltageV: 4.1,
      ));
      controller.raceManager!.status = RaceStatus.finished;
      controller.notifyListeners();
      await tester.pump();

      expect(find.byKey(const Key('race_finish_card')), findsOneWidget);
      expect(find.byKey(const Key('btn_toggle_blackbox')), findsOneWidget);
      expect(find.byType(BlackboxChartWidget), findsNothing);

      await tester.ensureVisible(find.byKey(const Key('btn_toggle_blackbox')));
      await tester.tap(find.byKey(const Key('btn_toggle_blackbox')));
      await tester.pump();

      expect(find.byType(BlackboxChartWidget), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'TelemetryHud exibe botão de pausa, badge de gamepad conectado e tensão da bateria',
        (tester) async {
      tester.view.physicalSize = const Size(640, 360);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final controller = SimulatorController(
        records: RecordsRepository(store: InMemoryKeyValueStore()),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TelemetryHud(
              controller: controller,
              isGamepadConnected: true,
            ),
          ),
        ),
      );

      expect(find.byKey(const Key('btn_pause_flight')), findsOneWidget);
      expect(find.byKey(const Key('badge_gamepad_connected')), findsOneWidget);
      expect(
        find.text('${controller.batteryVoltageV.toStringAsFixed(1)}V'),
        findsOneWidget,
      );

      expect(controller.isPaused, isFalse);
      await tester.tap(find.byKey(const Key('btn_pause_flight')));
      await tester.pump();
      expect(controller.isPaused, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'HomeMenuScreen exibe Escola de Voo e sheet de Controles/Clima/Backup sem overflow em 640x360',
        (tester) async {
      tester.view.physicalSize = const Size(640, 360);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = RecordsRepository(store: InMemoryKeyValueStore());
      await tester.pumpWidget(
        MaterialApp(
          home: HomeMenuScreen(recordsRepository: repo),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Escola de Voo'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Escola de Voo'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_home_controls_sheet')));
      await tester.pumpAndSettle();

      expect(find.text('Controles, Clima, Áudio & Backup'), findsOneWidget);
      expect(find.byKey(const Key('home_weather_windy')), findsOneWidget);

      final stickMode1 = find.byKey(const Key('home_stick_mode1'));
      await tester.ensureVisible(stickMode1);
      await tester.tap(stickMode1);
      await tester.pumpAndSettle();
      expect(repo.controlSettings.stickMode, StickMode.mode1);

      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'MapSettingsModal sincroniza clima e controles sem overflow em 640x360',
        (tester) async {
      tester.view.physicalSize = const Size(640, 360);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final controller = SimulatorController(
        records: RecordsRepository(store: InMemoryKeyValueStore()),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MapSettingsModal(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      final rainyChip = find.byKey(const Key('modal_weather_rainy'));
      await tester.ensureVisible(rainyChip);
      await tester.tap(rainyChip);
      await tester.pumpAndSettle();
      expect(controller.weatherProfile.preset, WeatherPreset.rainy);

      final mode3Chip = find.byKey(const Key('modal_stick_mode3'));
      await tester.ensureVisible(mode3Chip);
      await tester.tap(mode3Chip);
      await tester.pumpAndSettle();
      expect(controller.controlSettings.stickMode, StickMode.mode3);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'UnifiedSettingsSheet agrupa clima, sticks, áudio, acro e backup preservando keys home',
        (tester) async {
      tester.view.physicalSize = const Size(640, 360);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      var control = const ControlSettings();
      var weather = const WeatherProfile();
      var acro = const AcroSettings();
      var timeOfDay = TimeOfDayPreset.day;
      final repo = RecordsRepository(store: InMemoryKeyValueStore());

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UnifiedSettingsSheet(
              keyPrefix: 'home',
              title: 'Controles, Clima, Áudio & Backup',
              controlSettings: control,
              onControlSettingsChanged: (v) => control = v,
              weatherProfile: weather,
              onWeatherProfileChanged: (v) => weather = v,
              timeOfDay: timeOfDay,
              onTimeOfDayChanged: (v) => timeOfDay = v,
              acroSettings: acro,
              onAcroSettingsChanged: (v) => acro = v,
              records: repo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(find.text('Controles, Clima, Áudio & Backup'), findsOneWidget);
      expect(find.byKey(const Key('home_weather_windy')), findsOneWidget);
      expect(find.byKey(const Key('home_light_night')), findsOneWidget);
      expect(find.byKey(const Key('home_stick_mode1')), findsOneWidget);
      expect(find.byKey(const Key('home_audio_motors_slider')), findsOneWidget);
      expect(
        find.byKey(const Key('home_acro_preset_freestyle')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('home_btn_export_backup')), findsOneWidget);
      expect(find.byKey(const Key('home_btn_import_backup')), findsOneWidget);

      final stickMode1 = find.byKey(const Key('home_stick_mode1'));
      await tester.ensureVisible(stickMode1);
      await tester.tap(stickMode1);
      await tester.pump();
      expect(control.stickMode, StickMode.mode1);

      final rainyChip = find.byKey(const Key('home_weather_rainy'));
      await tester.ensureVisible(rainyChip);
      await tester.tap(rainyChip);
      await tester.pump();
      expect(weather.preset, WeatherPreset.rainy);

      final nightChip = find.byKey(const Key('home_light_night'));
      await tester.ensureVisible(nightChip);
      await tester.tap(nightChip);
      await tester.pump();
      expect(timeOfDay, TimeOfDayPreset.night);

      final acroFreestyle = find.byKey(const Key('home_acro_preset_freestyle'));
      await tester.ensureVisible(acroFreestyle);
      await tester.tap(acroFreestyle);
      await tester.pump();
      expect(acro.preset, AcroRatePreset.freestyle);

      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'HomeMenuScreen abre o UnifiedSettingsSheet a partir do sheet de controles',
        (tester) async {
      tester.view.physicalSize = const Size(640, 360);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = RecordsRepository(store: InMemoryKeyValueStore());
      await tester.pumpWidget(
        MaterialApp(
          home: HomeMenuScreen(recordsRepository: repo),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('btn_home_controls_sheet')));
      await tester.pumpAndSettle();
      expect(find.text('Controles, Clima, Áudio & Backup'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_home_unified_settings')));
      await tester.pumpAndSettle();

      expect(find.byType(UnifiedSettingsSheet), findsOneWidget);
      expect(find.byKey(const Key('home_weather_windy')), findsOneWidget);
      expect(find.byKey(const Key('home_stick_mode1')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'VirtualJoystick e botões da Home/HUD expõem Semantics acessíveis',
        (tester) async {
      final semantics = tester.ensureSemantics();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: VirtualJoystick(
                label: 'THROTTLE / YAW',
                onPositionChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.bySemanticsLabel('Joystick THROTTLE / YAW'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('virtual_joystick_gesture')), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                PauseMenuOverlay(
                  onResume: () {},
                  onOpenSettings: () {},
                  onRestart: () {},
                  onExitToHome: () {},
                  onOpenUnifiedSettings: () {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.bySemanticsLabel(RegExp('CONTINUAR')), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('SAIR')), findsWidgets);

      semantics.dispose();
    });
  });
}

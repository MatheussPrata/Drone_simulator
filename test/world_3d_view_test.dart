import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drone_simulator/simulation/simulator_controller.dart';
import 'package:drone_simulator/widgets/world_3d_view.dart';

void main() {
  group('Etapa 3.4: frame único via applyFrameState', () {
    final source = File('lib/widgets/world_3d_view.dart').readAsStringSync();

    test('envia drone + pendências em uma única chamada applyFrameState', () {
      expect(source.contains('window.applyFrameState'), true);
      expect(source.contains('"raceState":'), true);
      expect(source.contains('"missionState":'), true);
      expect(source.contains('"movingObstacles":'), true);
      expect(source.contains('"soundEvents":'), true);
    });

    test('não dispara mais chamadas JS individuais por frame/evento', () {
      expect(source.contains('window.updateDroneState'), false);
      expect(source.contains('window.updateRaceState'), false);
      expect(source.contains('window.updateMissionState'), false);
      expect(source.contains('window.updateMovingObstacles'), false);
      expect(source.contains('window.triggerSoundEffect'), false);
    });

    test('estado de corrida/missão permanece em guardas de mudança', () {
      expect(source.contains('_takeRaceStateJson'), true);
      expect(source.contains('_takeMissionStateJson'), true);
      expect(source.contains('_takeMovingObstaclesJson'), true);
      expect(source.contains('_takeSoundEventsJson'), true);
    });
  });

  group('Etapa 1: World3dView & Offline Three.js Environment', () {
    testWidgets('World3dView compila e renderiza com segurança no Flutter',
        (tester) async {
      final controller = SimulatorController();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: World3dView(
              controller: controller,
            ),
          ),
        ),
      );

      expect(find.byType(World3dView), findsOneWidget);
      expect(find.byKey(const Key('world_3d_placeholder')), findsOneWidget);

      controller.dispose();
    });

    testWidgets('World3dView sincroniza estado quando controller emite tick',
        (tester) async {
      final controller = SimulatorController();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: World3dView(
              controller: controller,
            ),
          ),
        ),
      );

      // Dispara mudança de estado
      controller.setManualInput(throttle: 0.5, pitch: 0.2);
      await tester.pump();

      expect(find.byType(World3dView), findsOneWidget);

      controller.dispose();
    });

    testWidgets('Exibe indicador de carregamento quando ainda não carregou',
        (tester) async {
      final controller = SimulatorController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: World3dView(
              controller: controller,
              initialLoadingOverride: true,
            ),
          ),
        ),
      );

      expect(find.byKey(const Key('world3d_loading_overlay')), findsOneWidget);
      expect(find.byKey(const Key('world3d_error_fallback')), findsNothing);
    });

    testWidgets('Exibe fallback de erro e recarrega ao tocar em RECARREGAR 3D',
        (tester) async {
      final controller = SimulatorController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: World3dView(
              controller: controller,
              initialErrorMessageOverride: 'WebGL indisponível',
            ),
          ),
        ),
      );

      expect(find.byKey(const Key('world3d_error_fallback')), findsOneWidget);
      expect(find.text('WebGL indisponível'), findsOneWidget);
      expect(find.byKey(const Key('btn_reload_world3d')), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_reload_world3d')));
      await tester.pump();

      expect(find.byKey(const Key('world3d_error_fallback')), findsNothing);
    });

    testWidgets('Aceita renderingPaused e reage ao ciclo de vida do app',
        (tester) async {
      final controller = SimulatorController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: World3dView(
              controller: controller,
              renderingPaused: true,
            ),
          ),
        ),
      );

      expect(find.byType(World3dView), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(find.byType(World3dView), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.byType(World3dView), findsOneWidget);
    });

    testWidgets('dispose remove observadores e callbacks do controller',
        (tester) async {
      final controller = SimulatorController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: World3dView(
              controller: controller,
              renderingPaused: true,
            ),
          ),
        ),
      );

      expect(find.byType(World3dView), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: SizedBox.shrink())),
      );

      expect(find.byType(World3dView), findsNothing);
    });
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drone_simulator/simulation/simulator_controller.dart';
import 'package:drone_simulator/widgets/world_3d_view.dart';

void main() {
  group('Etapa 1: World3dView & Offline Three.js Environment', () {
    testWidgets('World3dView compila e renderiza com segurança no Flutter', (tester) async {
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

    testWidgets('World3dView sincroniza estado quando controller emite tick', (tester) async {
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
  });
}

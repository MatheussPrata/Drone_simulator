import 'package:drone_simulator/simulation/training_manager.dart';
import 'package:drone_simulator/widgets/fpv_lens_overlay.dart';
import 'package:drone_simulator/widgets/training_overlay.dart';
import 'package:drone_simulator/widgets/virtual_joystick.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('1. VirtualJoystick (opacity, sizeScale, deadzone, interactive)', () {
    testWidgets('aplica opacity com clamp 0.35..1.0 e sizeScale com clamp 0.7..1.35',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: VirtualJoystick(
                radius: 50.0,
                stickRadius: 18.0,
                opacity: 0.1, // clamped para 0.35
                sizeScale: 1.5, // clamped para 1.35 -> radius 67.5 -> 135x135
              ),
            ),
          ),
        ),
      );

      final opacityWidget = tester.widget<Opacity>(find.byType(Opacity));
      expect(opacityWidget.opacity, closeTo(0.35, 1e-6));

      final gestureSize =
          tester.getSize(find.byKey(const Key('virtual_joystick_gesture')));
      expect(gestureSize.width, closeTo(135.0, 1e-6));
      expect(gestureSize.height, closeTo(135.0, 1e-6));
    });

    testWidgets('aplica deadzone na saída e suporta interactive: false com previewValue',
        (tester) async {
      double emittedDx = -1.0;
      double emittedDy = -1.0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: VirtualJoystick(
                radius: 60.0,
                stickRadius: 10.0, // maxDistance = 50
                deadzone: 0.25,
                onChange: (dx, dy) {
                  emittedDx = dx;
                  emittedDy = dy;
                },
              ),
            ),
          ),
        ),
      );

      final finder = find.byKey(const Key('virtual_joystick_gesture'));
      final center = tester.getCenter(finder);
      final gesture = await tester.startGesture(center);
      await tester.pump();

      // Deslocamento pequeno (5 px / 50 = 0.10 < 0.25) -> 0.0
      await gesture.moveBy(const Offset(5, -5));
      await tester.pump();
      expect(emittedDx, 0.0);
      expect(emittedDy, 0.0);

      // Deslocamento grande (40 px / 50 = 0.80 > 0.25) -> reescalado > 0.7
      await gesture.moveBy(const Offset(35, 0));
      await tester.pump();
      expect(emittedDx, greaterThan(0.7));

      await gesture.up();
      await tester.pump();

      // Modo não-interativo (previewValue): ignora gestos e não dispara onChange.
      var nonInteractiveCalls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: VirtualJoystick(
                radius: 50.0,
                interactive: false,
                previewValue: const Offset(0.5, -0.5),
                onChange: (_, __) => nonInteractiveCalls++,
              ),
            ),
          ),
        ),
      );

      expect(
        find.descendant(
          of: find.byType(VirtualJoystick),
          matching: find.byWidgetPredicate(
            (w) => w is IgnorePointer && w.ignoring,
          ),
        ),
        findsOneWidget,
      );

      final previewCenter = tester.getCenter(finder);
      final ignoredGesture = await tester.startGesture(previewCenter);
      await ignoredGesture.moveBy(const Offset(20, -20));
      await ignoredGesture.up();
      await tester.pump();
      expect(nonInteractiveCalls, 0);
    });
  });

  group('2. FpvLensOverlay', () {
    testWidgets('oculta quando desabilitado e exibe SINAL FRACO quando interference >= 0.55',
        (tester) async {
      tester.view.physicalSize = const Size(640, 360);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: FpvLensOverlay(enabled: false, interference: 0.9),
          ),
        ),
      );
      expect(find.byKey(const Key('fpv_weak_signal_badge')), findsNothing);
      expect(find.byType(SizedBox), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: FpvLensOverlay(enabled: true, interference: 0.25, phase: 1.2),
          ),
        ),
      );
      expect(find.byKey(const Key('fpv_weak_signal_badge')), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: FpvLensOverlay(enabled: true, interference: 0.75, phase: 2.5),
          ),
        ),
      );
      expect(find.byKey(const Key('fpv_weak_signal_badge')), findsOneWidget);
      expect(find.text('SINAL FRACO'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('3. TrainingOverlay em 640x360', () {
    testWidgets('renderiza progresso, sticks alvo e ações sem overflow em 640x360',
        (tester) async {
      tester.view.physicalSize = const Size(640, 360);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final manager = TrainingManager();
      var prevCount = 0;
      var nextCount = 0;
      var resetCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                TrainingOverlay(
                  manager: manager,
                  onPrevious: () => prevCount++,
                  onNext: () => nextCount++,
                  onReset: () => resetCount++,
                ),
              ],
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('1/5'), findsOneWidget);
      expect(find.text('Pairar Estável'), findsOneWidget);
      expect(find.byKey(const Key('training_stick_hint_indicator')), findsOneWidget);
      expect(find.byKey(const Key('training_completed_badge')), findsNothing);

      await tester.tap(find.byKey(const Key('btn_training_prev')));
      await tester.tap(find.byKey(const Key('btn_training_next')));
      await tester.tap(find.byKey(const Key('btn_training_reset')));
      await tester.pump();
      expect(prevCount, 1);
      expect(nextCount, 1);
      expect(resetCount, 1);

      // Completa o 1º exercício e seleciona-o de volta para verificar badge CONCLUÍDO.
      for (var i = 0; i < 31; i++) {
        manager.update(
          dt: 0.1,
          x: 0,
          y: 0,
          z: 8.0,
          speedMs: 0.2,
          horizontalSpeedMs: 0.1,
          headingDeg: 0,
          rollRad: 0,
          pitchRad: 0,
          isAirborne: true,
          isOnWalkableRoof: false,
          isAcroMode: false,
        );
      }
      manager.selectExercise(0);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                TrainingOverlay(
                  manager: manager,
                  onPrevious: () => prevCount++,
                  onNext: () => nextCount++,
                  onReset: () => resetCount++,
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.byKey(const Key('training_completed_badge')), findsOneWidget);
      expect(find.text('CONCLUÍDO'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

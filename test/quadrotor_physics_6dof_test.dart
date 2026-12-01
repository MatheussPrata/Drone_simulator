import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:drone_simulator/services/records_repository.dart';
import 'package:drone_simulator/simulation/quadrotor_physics_6dof.dart';
import 'package:drone_simulator/simulation/simulator_controller.dart';

void main() {
  const dt = 1.0 / 60.0;

  QuadrotorPhysicsEngine engineAt(double z) {
    final engine = QuadrotorPhysicsEngine(
      baseWindWorld: Vec3.zero,
      turbulenceIntensity: 0.0,
    );
    engine.reset(position: Vec3(0, 0, z));
    engine.setArmed(true);
    return engine;
  }

  group('QuadrotorPhysicsEngine 6-DOF', () {
    test('Hover no modo stabilized permanece estável por 3s (sem NaN)', () {
      final engine = engineAt(5.0);

      for (var i = 0; i < 180; i++) {
        engine.step(input: PilotStickInput.neutral, dt: dt);
      }

      final snap = engine.snapshot;
      expect(snap.position.z.isFinite, true);
      expect(snap.velocity.z.isFinite, true);
      expect(snap.position.z, closeTo(5.0, 0.8),
          reason: 'Altitude Hold deve manter o drone em torno de 5 m');
      expect(snap.speedKmh, lessThan(2.0));
      expect(snap.motorNormalizedRpm.length, 4);
      expect(snap.motorNormalizedRpm.every((m) => m.isFinite), true);
      expect(snap.motorNormalizedRpm.every((m) => m >= 0.0 && m <= 1.0), true);
    });

    test('Inércia e arrasto: desliza e desacelera suavemente após soltar', () {
      final engine = engineAt(10.0);
      engine.step(input: PilotStickInput.neutral, dt: dt);

      // Acelera com pitch = 1.0 por 1.5 s.
      for (var i = 0; i < 90; i++) {
        engine.step(
          input: const PilotStickInput(pitch: 1.0),
          dt: dt,
        );
      }
      final peakSpeed = engine.snapshot.speedKmh;
      expect(peakSpeed, greaterThan(5.0), reason: 'Deve ganhar velocidade');

      // Solta o stick: continua deslizando (não para instantaneamente).
      for (var i = 0; i < 6; i++) {
        engine.step(input: PilotStickInput.neutral, dt: dt);
      }
      final justAfter = engine.snapshot.speedKmh;
      expect(justAfter, greaterThan(peakSpeed * 0.4),
          reason: 'Inércia deve manter boa parte da velocidade');

      // E desacelera gradualmente.
      for (var i = 0; i < 120; i++) {
        engine.step(input: PilotStickInput.neutral, dt: dt);
      }
      final later = engine.snapshot.speedKmh;
      expect(later, lessThan(justAfter),
          reason: 'Arrasto deve reduzir a velocidade com o tempo');
    });

    test('Efeito solo: groundEffectFactor > 1.05 abaixo de 0.35m', () {
      final nearGround = engineAt(0.12);
      nearGround.step(input: PilotStickInput.neutral, dt: dt);
      expect(nearGround.snapshot.groundEffectFactor, greaterThan(1.05));
      expect(nearGround.snapshot.groundEffectFactor, lessThanOrEqualTo(1.38));

      final high = engineAt(20.0);
      high.step(input: PilotStickInput.neutral, dt: dt);
      expect(high.snapshot.groundEffectFactor, lessThan(1.01),
          reason: 'Longe do solo o efeito solo deve desaparecer');
    });

    test('Modo acro: throttle -1 faz a gravidade acelerar para baixo', () {
      final engine = engineAt(30.0);

      for (var i = 0; i < 60; i++) {
        engine.step(
          input: const PilotStickInput(throttle: -1.0),
          dt: dt,
          mode: FlightControlMode.acro,
        );
      }

      expect(engine.snapshot.velocity.z, lessThan(-1.0),
          reason: 'Motores em marcha lenta: gravidade domina');
      expect(engine.snapshot.position.z, lessThan(30.0));
    });

    test('Descarga de bateria é proporcional ao uso dos motores', () {
      final idle = engineAt(10.0);
      for (var i = 0; i < 300; i++) {
        idle.step(input: PilotStickInput.neutral, dt: dt);
      }

      final heavy = engineAt(40.0);
      for (var i = 0; i < 300; i++) {
        heavy.step(
          input: const PilotStickInput(throttle: 1.0),
          dt: dt,
          mode: FlightControlMode.acro,
        );
      }

      final idleDrop = 100.0 - idle.snapshot.batteryPercent;
      final heavyDrop = 100.0 - heavy.snapshot.batteryPercent;

      expect(idleDrop, greaterThan(0.0));
      expect(heavyDrop, greaterThan(idleDrop * 1.5),
          reason: 'Uso intenso dos motores deve consumir mais bateria');
      expect(heavyDrop, lessThan(100.0));
    });

    test(
        'Sub-stepping 240 Hz mantém quatérnio normalizado em manobras agressivas',
        () {
      final engine = engineAt(40.0);

      for (var i = 0; i < 240; i++) {
        engine.step(
          input: const PilotStickInput(
            throttle: 0.6,
            roll: 1.0,
            pitch: 1.0,
            yaw: 0.4,
          ),
          dt: dt,
          mode: FlightControlMode.acro,
        );
      }

      final q = engine.snapshot.orientation;
      final norm = math.sqrt(q.w * q.w + q.x * q.x + q.y * q.y + q.z * q.z);
      expect(norm, closeTo(1.0, 1e-6));
      expect(engine.snapshot.position.z.isFinite, true);
    });

    test('Correção externa de colisão aplica posição e velocidade corrigidas',
        () {
      final engine = engineAt(10.0);
      engine.step(
        input: const PilotStickInput(pitch: 1.0),
        dt: dt,
      );

      engine.applyExternalCollisionCorrection(
        correctedPosition: const Vec3(0.0, 4.8, 9.9),
        correctedVelocity: const Vec3(0.0, -1.2, 0.2),
        angularImpulseBody: const Vec3(0.6, -0.4, 0.1),
      );

      final snap = engine.snapshot;
      expect(snap.position.y, closeTo(4.8, 1e-9));
      expect(snap.velocity.y, closeTo(-1.2, 1e-9));
      expect(snap.angularVelocityBody.x, isNot(0.0));
      expect(snap.velocity.z.isFinite, true);
    });

    test('Reset restaura posição, bateria e zera os motores', () {
      final engine = engineAt(15.0);
      for (var i = 0; i < 60; i++) {
        engine.step(
          input: const PilotStickInput(throttle: 1.0, pitch: 0.5),
          dt: dt,
        );
      }

      engine.reset(position: const Vec3(1, 2, 3), batteryPercent: 80.0);
      final snap = engine.snapshot;
      expect(snap.position.z, 3.0);
      expect(snap.batteryPercent, 80.0);
      expect(snap.motorNormalizedRpm.every((m) => m < 0.2), true);
    });
  });

  group('Quat.slerp — interpolação suave de atitude', () {
    test('Extremos preservam as atitudes e o meio permanece unitário', () {
      final a = Quat.fromEuler(pitch: 0.25, roll: -0.35, yaw: 0.6);
      final b = Quat.fromEuler(pitch: -0.55, roll: 0.80, yaw: -1.2);

      final start = Quat.slerp(a, b, 0.0);
      final end = Quat.slerp(a, b, 1.0);
      expect(start.w, closeTo(a.w, 1e-9));
      expect(start.x, closeTo(a.x, 1e-9));
      expect(end.w, closeTo(b.w, 1e-9));
      expect(end.z, closeTo(b.z, 1e-9));

      final mid = Quat.slerp(a, b, 0.5);
      final norm = math
          .sqrt(mid.w * mid.w + mid.x * mid.x + mid.y * mid.y + mid.z * mid.z);
      expect(norm, closeTo(1.0, 1e-9));

      // O ponto médio deve ficar entre as duas atitudes (caminho mais curto).
      final dotA = mid.w * a.w + mid.x * a.x + mid.y * a.y + mid.z * a.z;
      final dotB = mid.w * b.w + mid.x * b.x + mid.y * b.y + mid.z * b.z;
      expect(dotA.abs(), lessThan(1.0));
      expect(dotB.abs(), lessThan(1.0));
    });

    test('Quatérnios equivalentes (q e -q) usam o caminho curto', () {
      final a = Quat.fromYaw(math.pi / 3.0);
      final negated = Quat(-a.w, -a.x, -a.y, -a.z);
      final mid = Quat.slerp(a, negated, 0.5);

      expect(mid.w, closeTo(a.w, 1e-9));
      expect(mid.x, closeTo(a.x, 1e-9));
      expect(mid.y, closeTo(a.y, 1e-9));
      expect(mid.z, closeTo(a.z, 1e-9));
    });

    test('SimulatorController expõe alpha e pose visual interpolados', () {
      final controller = SimulatorController(
        records: RecordsRepository(store: InMemoryKeyValueStore()),
      );
      addTearDown(controller.dispose);
      controller.sixDof.baseWindWorld = Vec3.zero;
      controller.sixDof.turbulenceIntensity = 0.0;

      controller.armAndTakeoff();
      for (var i = 0; i < 500; i++) {
        controller.update(dt);
        if (controller.status == SimulatorStatus.hovering) break;
      }
      expect(controller.status, SimulatorStatus.hovering);

      controller.setFlightMode(FlightControlMode.acro);
      controller.setManualInput(pitch: 0.6, roll: 0.3);
      final before = Vec3(controller.x, controller.y, controller.z);

      // 20 ms de relógio real: um passo fixo (16,666 ms) + resto no acumulador.
      controller.stepSimulationForTest(0.020);
      final after = Vec3(controller.x, controller.y, controller.z);
      final alpha = controller.visualInterpolationAlpha;
      expect(alpha, inInclusiveRange(0.0, 1.0));
      expect(alpha, greaterThan(0.0));

      final visual = controller.visualPosition;
      expect(
          visual.x, greaterThanOrEqualTo(math.min(before.x, after.x) - 1e-6));
      expect(visual.x, lessThanOrEqualTo(math.max(before.x, after.x) + 1e-6));
      expect(
          visual.y, greaterThanOrEqualTo(math.min(before.y, after.y) - 1e-6));
      expect(visual.y, lessThanOrEqualTo(math.max(before.y, after.y) + 1e-6));
      expect(
          visual.z, greaterThanOrEqualTo(math.min(before.z, after.z) - 1e-6));
      expect(visual.z, lessThanOrEqualTo(math.max(before.z, after.z) + 1e-6));

      final q = controller.visualOrientation;
      final qNorm = math.sqrt(q.w * q.w + q.x * q.x + q.y * q.y + q.z * q.z);
      expect(qNorm, closeTo(1.0, 1e-6));
    });
  });
}

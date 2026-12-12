import 'dart:math' as math;

import 'package:drone_simulator/models/blackbox_sample.dart';
import 'package:drone_simulator/models/control_settings.dart';
import 'package:drone_simulator/models/training_exercise.dart';
import 'package:drone_simulator/models/weather_profile.dart';
import 'package:drone_simulator/services/backup_service.dart';
import 'package:drone_simulator/simulation/quadrotor_physics_6dof.dart';
import 'package:drone_simulator/simulation/training_manager.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('1. ControlSettings & mapStickAxes', () {
    test('StickMode labels e descrições em pt-BR', () {
      expect(StickMode.mode1.labelPt, 'Modo 1');
      expect(StickMode.mode2.labelPt, 'Modo 2');
      expect(StickMode.mode3.labelPt, 'Modo 3');
      expect(StickMode.mode1.descriptionPt, contains('Arfagem'));
      expect(StickMode.mode2.descriptionPt, contains('Acelerador'));
      expect(StickMode.mode3.descriptionPt, contains('Rolagem'));
    });

    test('AudioMixerSettings e VisualEffectsSettings round-trip, clamp e igualdade', () {
      final audio = const AudioMixerSettings().copyWith(
        motorsVolume: 1.8,
        effectsVolume: -0.4,
        ambientVolume: 0.65,
      );
      expect(audio.motorsVolume, 1.0);
      expect(audio.effectsVolume, 0.0);
      expect(audio.ambientVolume, 0.65);

      final audioRestored = AudioMixerSettings.fromJson(audio.toJson());
      expect(audioRestored, audio);
      expect(audioRestored.hashCode, audio.hashCode);

      final visual = const VisualEffectsSettings().copyWith(
        fpvLensEffect: false,
        trailsEnabled: true,
        windParticlesEnabled: false,
      );
      final visualRestored = VisualEffectsSettings.fromJson(visual.toJson());
      expect(visualRestored, visual);
      expect(visualRestored.hashCode, visual.hashCode);
    });

    test('ControlSettings toJson/fromJson com clamp defensivo e igualdade profunda', () {
      const original = ControlSettings(
        stickMode: StickMode.mode3,
        joystickSizeScale: 1.2,
        joystickOpacity: 0.7,
        deadzone: 0.12,
        invertThrottle: true,
        invertYaw: false,
        invertPitch: true,
        invertRoll: false,
        audioMixer: AudioMixerSettings(
          motorsVolume: 0.8,
          effectsVolume: 0.6,
          ambientVolume: 0.4,
        ),
        visualEffects: VisualEffectsSettings(
          fpvLensEffect: false,
          trailsEnabled: true,
          windParticlesEnabled: false,
        ),
        gamepadCalibrationOffsets: {'lx': 0.02, 'ly': -0.03},
        gamepadButtonOverrides: {'arm': 'BUTTON_A', 'rth': 'BUTTON_Y'},
      );

      final restored = ControlSettings.fromJson(original.toJson());
      expect(restored, original);
      expect(restored.hashCode, original.hashCode);

      final clamped = ControlSettings.fromJson({
        'stickMode': 'inexistente',
        'joystickSizeScale': 9.9,
        'joystickOpacity': 0.01,
        'deadzone': -5.0,
        'gamepadCalibrationOffsets': {'lx': 4.0, 'bad': 'nan'},
        'gamepadButtonOverrides': {'arm': '  KEY_SPACE  ', 'empty': '   '},
      });
      expect(clamped.stickMode, StickMode.mode2);
      expect(clamped.joystickSizeScale, ControlSettings.maxJoystickSizeScale);
      expect(clamped.joystickOpacity, ControlSettings.minJoystickOpacity);
      expect(clamped.deadzone, ControlSettings.minDeadzone);
      expect(clamped.gamepadCalibrationOffsets, {'lx': 0.5});
      expect(clamped.gamepadButtonOverrides, {'arm': 'KEY_SPACE'});
    });

    test('mapStickAxes mapeia corretamente Modo 1, Modo 2, Modo 3 e inversões', () {
      const lx = 0.2;
      const ly = 0.4;
      const rx = -0.6;
      const ry = 0.8;

      final m2 = mapStickAxes(
        mode: StickMode.mode2,
        leftX: lx,
        leftY: ly,
        rightX: rx,
        rightY: ry,
      );
      expect(m2.throttle, ly);
      expect(m2.yaw, lx);
      expect(m2.pitch, ry);
      expect(m2.roll, rx);

      final m1 = mapStickAxes(
        mode: StickMode.mode1,
        leftX: lx,
        leftY: ly,
        rightX: rx,
        rightY: ry,
      );
      expect(m1.pitch, ly);
      expect(m1.yaw, lx);
      expect(m1.throttle, ry);
      expect(m1.roll, rx);

      final m3 = mapStickAxes(
        mode: StickMode.mode3,
        leftX: lx,
        leftY: ly,
        rightX: rx,
        rightY: ry,
        invertThrottle: true,
        invertYaw: true,
        invertPitch: true,
        invertRoll: true,
      );
      expect(m3.pitch, -ly);
      expect(m3.roll, -lx);
      expect(m3.throttle, -ry);
      expect(m3.yaw, -rx);
    });
  });

  group('2. WeatherProfile & WeatherPreset', () {
    test('WeatherPreset possui labelPt e factory forPreset coerente', () {
      for (final preset in WeatherPreset.values) {
        expect(preset.labelPt.isNotEmpty, isTrue);
        final profile = WeatherProfile.forPreset(
          preset,
          realisticFailuresEnabled: true,
          gpsLossEnabled: true,
          criticalBatteryRthEnabled: true,
        );
        expect(profile.preset, preset);
        expect(profile.realisticFailuresEnabled, isTrue);
        expect(profile.gpsLossEnabled, isTrue);
        expect(profile.criticalBatteryRthEnabled, isTrue);
      }

      final clear = WeatherProfile.forPreset(WeatherPreset.clear);
      final storm = WeatherProfile.forPreset(WeatherPreset.storm);
      expect(storm.baseWindMs, greaterThan(clear.baseWindMs));
      expect(storm.rainIntensity, greaterThan(clear.rainIntensity));
      expect(storm.gustIntensity, greaterThan(clear.gustIntensity));
    });

    test('computeWindVector é determinístico e responde a altitude, tempo e corredor', () {
      final windy = WeatherProfile.forPreset(WeatherPreset.windy);

      final v1 = windy.computeWindVector(x: 10, y: 20, z: 5, timeSec: 4.0);
      final v1Repeat = windy.computeWindVector(x: 10, y: 20, z: 5, timeSec: 4.0);
      expect(v1, v1Repeat);

      // Com rajada zerada, vento em maior altitude deve ter magnitude maior.
      final steady = windy.copyWith(gustIntensity: 0.0, baseWindMs: 8.0);
      final lowAlt = steady.computeWindVector(x: 0, y: 0, z: 5, timeSec: 0.0);
      final highAlt = steady.computeWindVector(x: 0, y: 0, z: 80, timeSec: 0.0);
      final lowMag = math.sqrt(lowAlt.wx * lowAlt.wx + lowAlt.wy * lowAlt.wy);
      final highMag = math.sqrt(highAlt.wx * highAlt.wx + highAlt.wy * highAlt.wy);
      expect(highMag, greaterThan(lowMag));

      // Efeito de corredor amplifica o vento horizontal e gera componente vertical.
      final open = steady.computeWindVector(
        x: 5,
        y: 5,
        z: 15,
        timeSec: 1.0,
        corridorFactor: 0.0,
      );
      final corridor = steady.computeWindVector(
        x: 5,
        y: 5,
        z: 15,
        timeSec: 1.0,
        corridorFactor: 1.0,
      );
      final openMag = math.sqrt(open.wx * open.wx + open.wy * open.wy);
      final corridorMag =
          math.sqrt(corridor.wx * corridor.wx + corridor.wy * corridor.wy);
      expect(corridorMag, greaterThan(openMag));
      expect(corridor.wz.abs(), greaterThan(open.wz.abs()));
    });

    test('WeatherProfile toJson/fromJson, copyWith e igualdade', () {
      final profile = WeatherProfile.forPreset(
        WeatherPreset.rainy,
        realisticFailuresEnabled: true,
        criticalBatteryRthEnabled: true,
      ).copyWith(windDirectionDeg: -45.0, fogDensity: 0.6);

      expect(profile.windDirectionDeg, 315.0);
      final restored = WeatherProfile.fromJson(profile.toJson());
      expect(restored, profile);
      expect(restored.hashCode, profile.hashCode);
    });
  });

  group('3. BlackboxSample & BlackboxRecorder', () {
    test('respeita intervalo mínimo, maxSamples e calcula estatísticas', () {
      final recorder = BlackboxRecorder(sampleIntervalSec: 0.1, maxSamples: 3);
      expect(recorder.isEmpty, isTrue);
      expect(recorder.maxSpeedMs, 0.0);
      expect(recorder.durationSec, 0.0);

      expect(
        recorder.record(const BlackboxSample(
          timeSec: 0.0,
          speedMs: 5.0,
          altitudeM: 10.0,
          throttle: 0.5,
          batteryPercent: 100.0,
          voltageV: 16.8,
        )),
        isTrue,
      );

      // Menor que 0.1s -> ignorado.
      expect(
        recorder.record(const BlackboxSample(
          timeSec: 0.05,
          speedMs: 99.0,
          altitudeM: 99.0,
          throttle: 1.0,
          batteryPercent: 50.0,
          voltageV: 14.0,
        )),
        isFalse,
      );

      recorder.record(const BlackboxSample(
        timeSec: 0.1,
        speedMs: 12.0,
        altitudeM: 25.0,
        throttle: 0.7,
        batteryPercent: 98.0,
        voltageV: 16.5,
      ));
      recorder.record(const BlackboxSample(
        timeSec: 0.2,
        speedMs: 8.0,
        altitudeM: 20.0,
        throttle: 0.6,
        batteryPercent: 95.0,
        voltageV: 16.2,
      ));

      expect(recorder.samples.length, 3);
      expect(recorder.maxSpeedMs, 12.0);
      expect(recorder.maxAltitudeM, 25.0);
      expect(recorder.avgThrottle, closeTo(0.6, 1e-9));
      expect(recorder.minBatteryPercent, 95.0);
      expect(recorder.batteryUsedPercent, closeTo(5.0, 1e-9));
      expect(recorder.durationSec, closeTo(0.2, 1e-9));

      // 4ª amostra descarta a mais antiga (maxSamples = 3).
      recorder.record(const BlackboxSample(
        timeSec: 0.3,
        speedMs: 15.0,
        altitudeM: 30.0,
        throttle: 0.8,
        batteryPercent: 92.0,
        voltageV: 15.9,
      ));
      expect(recorder.samples.length, 3);
      expect(recorder.samples.first.timeSec, closeTo(0.1, 1e-9));
      expect(recorder.maxSpeedMs, 15.0);
      expect(recorder.batteryUsedPercent, closeTo(6.0, 1e-9));
      expect(() => recorder.samples.add(recorder.samples.first),
          throwsUnsupportedError);

      recorder.clear();
      expect(recorder.isEmpty, isTrue);
    });
  });

  group('4. TrainingExercise & TrainingManager', () {
    test('currículo tem 5 exercícios na ordem e completa todos deterministicamente', () {
      final manager = TrainingManager();
      expect(manager.exercises.length, 5);
      expect(manager.exercises.map((e) => e.id).toList(), [
        TrainingExerciseId.stableHover,
        TrainingExerciseId.coordinatedTurn,
        TrainingExerciseId.gatePass,
        TrainingExerciseId.acroFlip,
        TrainingExerciseId.roofLanding,
      ]);
      expect(manager.currentExercise.recommendedFlightMode,
          FlightControlMode.stabilized);
      expect(manager.isAllCompleted, isFalse);

      // 1) stableHover: 3 segundos em z = 8 m, speed <= 1.2
      for (var i = 0; i < 30; i++) {
        manager.update(
          dt: 0.1,
          x: 0,
          y: 0,
          z: 8.0,
          speedMs: 0.3,
          horizontalSpeedMs: 0.2,
          headingDeg: 0,
          rollRad: 0,
          pitchRad: 0,
          isAirborne: true,
          isOnWalkableRoof: false,
          isAcroMode: false,
        );
      }
      expect(manager.completedIds, contains(TrainingExerciseId.stableHover));
      expect(manager.currentExercise.id, TrainingExerciseId.coordinatedTurn);

      // 2) coordinatedTurn: 180° com horizontalSpeedMs >= 2.0
      for (var deg = 0.0; deg <= 180.0; deg += 30.0) {
        manager.update(
          dt: 0.1,
          x: 5,
          y: 5,
          z: 10.0,
          speedMs: 4.0,
          horizontalSpeedMs: 4.0,
          headingDeg: deg,
          rollRad: 0.2,
          pitchRad: 0.1,
          isAirborne: true,
          isOnWalkableRoof: false,
          isAcroMode: false,
        );
      }
      expect(manager.completedIds, contains(TrainingExerciseId.coordinatedTurn));
      expect(manager.currentExercise.id, TrainingExerciseId.gatePass);

      // 3) gatePass: via flag passedTrainingGate
      final gateDone = manager.update(
        dt: 0.1,
        x: 0,
        y: 35,
        z: 10,
        speedMs: 8.0,
        horizontalSpeedMs: 8.0,
        headingDeg: 0,
        rollRad: 0,
        pitchRad: 0,
        isAirborne: true,
        isOnWalkableRoof: false,
        isAcroMode: false,
        passedTrainingGate: true,
      );
      expect(gateDone, isTrue);
      expect(manager.completedIds, contains(TrainingExerciseId.gatePass));
      expect(manager.currentExercise.id, TrainingExerciseId.acroFlip);
      expect(manager.currentExercise.requiresAcro, isTrue);

      // 4) acroFlip: sem modo Acro não completa
      manager.update(
        dt: 0.1,
        x: 0,
        y: 0,
        z: 20,
        speedMs: 2.0,
        horizontalSpeedMs: 1.0,
        headingDeg: 0,
        rollRad: 3.0,
        pitchRad: 0,
        isAirborne: true,
        isOnWalkableRoof: false,
        isAcroMode: false,
      );
      expect(manager.completedIds, isNot(contains(TrainingExerciseId.acroFlip)));

      // Com modo Acro: inverte e recupera
      manager.update(
        dt: 0.1,
        x: 0,
        y: 0,
        z: 20,
        speedMs: 2.0,
        horizontalSpeedMs: 1.0,
        headingDeg: 0,
        rollRad: 2.8,
        pitchRad: 0,
        isAirborne: true,
        isOnWalkableRoof: false,
        isAcroMode: true,
      );
      final flipDone = manager.update(
        dt: 0.1,
        x: 0,
        y: 0,
        z: 20,
        speedMs: 2.0,
        horizontalSpeedMs: 1.0,
        headingDeg: 0,
        rollRad: 0.1,
        pitchRad: 0,
        isAirborne: true,
        isOnWalkableRoof: false,
        isAcroMode: true,
      );
      expect(flipDone, isTrue);
      expect(manager.completedIds, contains(TrainingExerciseId.acroFlip));
      expect(manager.currentExercise.id, TrainingExerciseId.roofLanding);

      // 5) roofLanding: pousado em telhado caminhável com velocidade baixa
      final roofDone = manager.update(
        dt: 0.1,
        x: 25,
        y: 15,
        z: 12,
        speedMs: 0.1,
        horizontalSpeedMs: 0.05,
        headingDeg: 0,
        rollRad: 0,
        pitchRad: 0,
        isAirborne: false,
        isOnWalkableRoof: true,
        isAcroMode: false,
      );
      expect(roofDone, isTrue);
      expect(manager.isAllCompleted, isTrue);
      expect(manager.completedIds.length, 5);
    });

    test('selectExercise, nextExercise e reset funcionam corretamente', () {
      final manager = TrainingManager();
      manager.selectExercise(2);
      expect(manager.currentIndex, 2);
      expect(manager.currentExercise.id, TrainingExerciseId.gatePass);

      manager.nextExercise();
      expect(manager.currentIndex, 3);

      manager.selectExercise(4);
      manager.nextExercise();
      expect(manager.currentIndex, 0);

      expect(() => manager.selectExercise(99), throwsRangeError);

      manager.reset();
      expect(manager.currentIndex, 0);
      expect(manager.completedIds, isEmpty);
      expect(manager.progress, 0.0);
    });
  });

  group('5. BackupService & BackupPayload', () {
    test('encode e decode realizam round-trip completo com JSON formatado', () {
      final payload = BackupPayload(
        schemaVersion: BackupPayload.currentSchemaVersion,
        exportedAt: '2026-11-29T21:00:00Z',
        records: {
          'city': {'bestTimeSec': 42.5},
        },
        acroSettings: {'expo': 0.5},
        droneTuning: {'ledColorHex': '#00d4ff'},
        controlSettings: const ControlSettings().toJson(),
      );

      final encoded = BackupService.encode(payload);
      expect(encoded, contains('\n'));
      expect(encoded, contains('"schemaVersion": 2'));

      final decoded = BackupService.decode(encoded);
      expect(decoded.schemaVersion, 2);
      expect(decoded.exportedAt, '2026-11-29T21:00:00Z');
      expect(decoded.records['city'], {'bestTimeSec': 42.5});
      expect(decoded.acroSettings, {'expo': 0.5});
      expect(decoded.droneTuning, {'ledColorHex': '#00d4ff'});
      expect(decoded.controlSettings, isNotNull);
    });

    test('decode rejeita JSON inválido, schema ausente ou incompatível com FormatException', () {
      expect(() => BackupService.decode(''), throwsFormatException);
      expect(() => BackupService.decode('{invalido'), throwsFormatException);
      expect(() => BackupService.decode('[1, 2, 3]'), throwsFormatException);

      // schemaVersion ausente
      expect(
        () => BackupService.decode(
          '{"exportedAt": "2026-11-29T21:00:00Z", "records": {}}',
        ),
        throwsFormatException,
      );

      // schemaVersion tipo errado
      expect(
        () => BackupService.decode(
          '{"schemaVersion": "1", "exportedAt": "2026-11-29T21:00:00Z", "records": {}}',
        ),
        throwsFormatException,
      );

      // schemaVersion incompatível
      expect(
        () => BackupService.decode(
          '{"schemaVersion": 99, "exportedAt": "2026-11-29T21:00:00Z", "records": {}}',
        ),
        throwsFormatException,
      );

      // exportedAt inválido
      expect(
        () => BackupService.decode(
          '{"schemaVersion": 1, "exportedAt": "nao-e-data", "records": {}}',
        ),
        throwsFormatException,
      );

      // records ausente
      expect(
        () => BackupService.decode(
          '{"schemaVersion": 1, "exportedAt": "2026-11-29T21:00:00Z"}',
        ),
        throwsFormatException,
      );

      // campo opcional com tipo inválido
      expect(
        () => BackupService.decode(
          '{"schemaVersion": 1, "exportedAt": "2026-11-29T21:00:00Z", "records": {}, "controlSettings": []}',
        ),
        throwsFormatException,
      );
    });

    test('decode aceita backups v1 antigos e lê o bloco pilotProgress', () {
      const legacy = '{"schemaVersion": 1, '
          '"exportedAt": "2026-11-29T21:00:00Z", '
          '"records": {"distrito_urbano": {"mapId": "distrito_urbano"}}}';

      final decodedLegacy = BackupService.decode(legacy);
      expect(decodedLegacy.schemaVersion, 1);
      expect(decodedLegacy.records.containsKey('distrito_urbano'), isTrue);
      expect(decodedLegacy.pilotProgress, isNull);

      final withProgress = BackupService.decode(
        '{"schemaVersion": 2, '
        '"exportedAt": "2026-11-29T21:00:00Z", '
        '"records": {}, '
        '"pilotProgress": {"xp": 120, "missionStars": {"circuit_4gates": 2}}}',
      );
      expect(withProgress.schemaVersion, 2);
      expect(withProgress.pilotProgress!['xp'], 120);

      // Schema acima do suportado continua sendo rejeitado.
      expect(
        () => BackupService.decode(
          '{"schemaVersion": 3, "exportedAt": "2026-11-29T21:00:00Z", "records": {}}',
        ),
        throwsFormatException,
      );
    });
  });
}

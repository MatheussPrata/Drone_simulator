import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Etapa 3 — Câmera cinemática no cenário Three.js', () {
    final html = File('assets/scene3d/index.html').readAsStringSync();

    test('Transição FPV ↔ 3ª pessoa é interpolada em ~0.45s (sem teleporte)',
        () {
      expect(html.contains('cameraTransition'), true);
      expect(html.contains('1.0 / 0.45'), true);
      expect(html.contains('smoothstep') || html.contains('3.0 - 2.0'), true);
      expect(
          html.contains('droneGroup.visible = cameraTransition > 0.02'), true);
    });

    test('Chase cam usa amortecimento exponencial independente por eixo', () {
      expect(html.contains('Math.exp(-3.2 * dt)'), true,
          reason: 'Curvas de yaw devem ser elásticas (horizontal)');
      expect(html.contains('Math.exp(-8.0 * dt)'), true,
          reason: 'Eixo vertical deve responder mais rápido');
      expect(html.contains('chaseSpringPos'), true);
      expect(html.contains('chaseSpringLook'), true);
    });

    test('Horizonte inclina apenas roll * 0.25 na 3ª pessoa', () {
      expect(html.contains('rollRad * 0.25 * blend'), true);
    });

    test('Cena carrega Three.js local, sem CDN', () {
      expect(html.contains('three.min.js'), true);
      expect(html.contains('cdn.jsdelivr.net'), false);
      expect(html.contains('unpkg.com'), false);
      expect(html.contains('cdnjs.cloudflare.com'), false);
    });

    test('Cena recebe planta de obstáculos e estado do drone do Flutter', () {
      expect(html.contains('window.loadWorldObstacles'), true);
      expect(html.contains('window.updateDroneState'), true);
    });

    test('Cena desenha portais 3D e seta guia da corrida', () {
      expect(html.contains('window.updateRaceState'), true);
      expect(html.contains('TorusGeometry'), true);
      expect(html.contains('guideArrow'), true);
      expect(html.contains('raceActiveIndex'), true);
      expect(html.contains('raceModeOn'), true);
    });

    test('Cena tem efeitos de crash (faíscas, fumaça, shake e LED)', () {
      expect(html.contains('spawnCrashEffect'), true);
      expect(html.contains('crashParticles'), true);
      expect(html.contains('crashShakeTime'), true);
      expect(html.contains('crashLed'), true);
      expect(html.contains('droneState.isCrashed'), true);
    });

    test('Cena usa atitude em radianos e RPM individual das 4 hélices', () {
      expect(html.contains('pitchRad'), true);
      expect(html.contains('rollRad'), true);
      expect(html.contains('yawRad'), true);
      expect(html.contains('droneState.motors'), true);
      expect(html.contains('motorNorm'), true);
    });

    test('Geofence e NoFlyZones vêm do payload, sem constantes fixas', () {
      expect(html.contains('geofenceRadiusMeters'), true);
      expect(html.contains('maxAltitudeMeters'), true);
      expect(html.contains('noFlyZones'), true);
      expect(html.contains('var fenceRadius = 500.0'), false);
      expect(html.contains('var fenceHeight = 240.0'), false);
      expect(html.contains('var nfzX = 120.0'), false);
      expect(html.contains('var nfzZ = 280.0'), false);
      expect(html.contains('buildGeofenceAndNoFlyZones(data)'), true);
    });

    test('Loop de renderização pode ser pausado e retomado', () {
      expect(html.contains('window.setRenderingPaused'), true);
      expect(html.contains('cancelAnimationFrame(rafId)'), true);
      expect(html.contains('rafId = requestAnimationFrame(animate)'), true);
      expect(html.contains('renderingPaused = !!paused'), true);
      expect(
          html.contains("document.addEventListener('visibilitychange'"), true);
      expect(html.contains('pageHidden = document.hidden'), true);
    });

    test('applyFrameState aplica em lote apenas os blocos presentes', () {
      expect(html.contains('window.applyFrameState'), true);
      expect(html.contains('window.updateDroneState(data.drone)'), true);
      expect(html.contains('window.updateRaceState(data.raceState)'), true);
      expect(
          html.contains('window.updateMissionState(data.missionState)'), true);
      expect(html.contains('Array.isArray(data.movingObstacles)'), true);
      expect(
          html.contains('window.updateMovingObstacles(data.movingObstacles)'),
          true);
      expect(html.contains('window.setWeatherState(data.weatherState)'), true);
      expect(html.contains('Array.isArray(data.soundEvents)'), true);
      expect(
          html.contains('AudioEngine.triggerEffect(ev.kind, ev.value)'), true);
      // Apenas aplica blocos presentes: cada bloco é validado antes de usar.
      expect(html.contains('if (data.drone && typeof data.drone'), true);
      expect(
          html.contains('if (data.raceState && typeof data.raceState'), true);
    });

    test('AudioEngine limita polifonia de SFX (evita saturação)', () {
      expect(html.contains('var maxVoices = 12;'), true);
      expect(html.contains('function reserveVoice(duration)'), true);
      expect(html.contains('activeVoiceCount'), true);
      expect(html.contains('if (!reserveVoice(duration)) return;'), true);
      expect(html.contains('MIN_EFFECT_GAP_MS'), true);
      expect(html.contains('lastEffectAt'), true);
    });

    test('AudioEngine suporta mute mestre (muted / masterGain)', () {
      expect(html.contains('var masterMuted = false;'), true);
      expect(html.contains('var masterLevel = 0.25;'), true);
      expect(html.contains("typeof levels.muted === 'boolean'"), true);
      expect(html.contains("typeof levels.masterGain === 'number'"), true);
      expect(html.contains('function applyMasterGain()'), true);
      expect(html.contains('masterMuted ? 0.0 : masterLevel'), true);
    });

    test('visibilitychange suspende áudio e loop de renderização', () {
      final visibilityHandler = html.substring(
        html.indexOf("document.addEventListener('visibilitychange'"),
        html.indexOf("document.addEventListener('visibilitychange'") + 260,
      );
      expect(
          visibilityHandler.contains('AudioEngine.setPageHidden(pageHidden)'),
          true);
      expect(visibilityHandler.contains('pageHidden = document.hidden'), true);
      expect(visibilityHandler.contains('applyRenderingPaused()'), true);
      expect(html.contains('setPageHidden: setPageHidden'), true);
    });

    test('Textura do solo é cacheada por tipo visual equivalente', () {
      expect(html.contains('groundTextureCache'), true);
      expect(html.contains('function groundVisualTypeFor(scenario)'), true);
      expect(html.contains("groundTextureCache[visualType]"), true);
      expect(html.contains('cachedTexture.dispose()'), true);
      expect(html.contains("visualType === 'forest'"), true);
      expect(html.contains("visualType === 'canyon'"), true);
    });

    test('Câmera de sombra segue o drone com frustum de ±260m', () {
      expect(html.contains('sunLight.shadow.camera.left = -260;'), true);
      expect(html.contains('sunLight.shadow.camera.right = 260;'), true);
      expect(html.contains('sunLight.shadow.camera.top = 260;'), true);
      expect(html.contains('sunLight.shadow.camera.bottom = -260;'), true);
      expect(html.contains('function updateSunShadowFollow(dt)'), true);
      expect(html.contains('updateSunShadowFollow(frameDt)'), true);
      expect(html.contains('sunLight.target.position.copy(sunShadowTarget)'),
          true);
    });
  });
}

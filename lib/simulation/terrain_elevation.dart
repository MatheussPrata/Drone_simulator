import 'dart:math' as math;

/// Cenário geométrico/temático de um mapa de voo.
enum WorldScenario { urban, forest, canyon, industrial, harbor, alpine }

/// Modelo determinístico único de elevação de terreno (relevo 3D).
///
/// Compartilhado entre a física 6-DoF ([SimulatorController]) e a malha
/// esculpida em Three.js (`assets/scene3d/index.html`) para que colinas,
/// encostas, vales, margens e bacias de água tenham a mesma geometria na
/// simulação física e na renderização 3D.
///
/// Coordenadas em metros no referencial ENU relativo ao Home (0, 0):
/// - [x] cresce para Leste
/// - [y] cresce para Norte
/// - Retorno positivo = solo acima do nível de referência;
///   retorno negativo = leito submerso sob zonas de água.
class TerrainElevation {
  const TerrainElevation._();

  /// Retorna a altura do terreno em metros (pode ser negativa em bacias de água).
  static double heightAt(WorldScenario scenario, double x, double y) {
    final r = math.sqrt(x * x + y * y);
    final homeMask = _smoothstep(28.0, 58.0, r);

    switch (scenario) {
      case WorldScenario.urban:
        return _urbanHeight(x, y, r) * homeMask;
      case WorldScenario.forest:
        return _forestHeight(x, y, r, homeMask);
      case WorldScenario.canyon:
        return _canyonHeight(x, y, r, homeMask);
      case WorldScenario.industrial:
        return _industrialHeight(x, y, r) * homeMask;
      case WorldScenario.harbor:
        return _harborHeight(x, y, r, homeMask);
      case WorldScenario.alpine:
        return _alpineHeight(x, y, r, homeMask);
    }
  }

  /// Retorna a elevação pelo nome do cenário (`WorldScenario.name`).
  static double heightAtByName(String scenarioName, double x, double y) {
    for (final scenario in WorldScenario.values) {
      if (scenario.name == scenarioName) {
        return heightAt(scenario, x, y);
      }
    }
    return heightAt(WorldScenario.urban, x, y);
  }

  /// Altura sólida caminhável do terreno (>= 0.0) usada para colisão/pouso.
  static double solidGroundHeightAt(
    WorldScenario scenario,
    double x,
    double y,
  ) =>
      math.max(0.0, heightAt(scenario, x, y));

  static double _urbanHeight(double x, double y, double r) {
    // Núcleo urbano (r <= 465m) plano para manter ruas, calçadas e prédios
    // nivelados; ao redor da cidade sobem colinas verdes suaves até ~68m.
    final hillStart = _smoothstep(465.0, 900.0, r);
    if (hillStart <= 0.0) return 0.0;
    final hills = 18.0 +
        34.0 * _fbm(x * 0.0028 + 0.8, y * 0.0028 - 0.4) +
        18.0 * _ridgeNoise(x * 0.0020 + 1.4, y * 0.0020 + 0.6);
    return hillStart * hills;
  }

  static double _forestHeight(double x, double y, double r, double homeMask) {
    final trailX = _smoothstep(9.0, 26.0, x.abs());
    final trailY = _smoothstep(9.0, 26.0, y.abs());
    final ringTrail = _smoothstep(9.0, 24.0, (r - 210.0).abs());
    final trailMask = trailX * trailY * ringTrail;

    // Platôs planos para a cabana e a torre de vigia.
    final cabinPad = _smoothstep(14.0, 32.0, _dist(x, y, -155.0, -145.0));
    final towerPad = _smoothstep(10.0, 26.0, _dist(x, y, 215.0, -175.0));
    final padMask = cabinPad * towerPad;

    // Bacia do lago florestal em (155, 165), raio 36m.
    final pondDist = _dist(x, y, 155.0, 165.0);
    final pondShoreMask = _smoothstep(34.0, 56.0, pondDist);
    final pondBasin = -3.2 * (1.0 - _smoothstep(14.0, 37.5, pondDist));

    final innerUndulation = 5.4 *
        _fbm(x * 0.0065 + 2.1, y * 0.0065 - 1.3) *
        homeMask *
        trailMask *
        padMask;
    final outerHills = _smoothstep(360.0, 960.0, r) *
        (26.0 +
            42.0 * _fbm(x * 0.0030 - 0.5, y * 0.0030 + 1.1) +
            26.0 * _ridgeNoise(x * 0.0022 + 0.3, y * 0.0022 - 0.9));

    return (innerUndulation + outerHills) * pondShoreMask + pondBasin;
  }

  static double _canyonHeight(double x, double y, double r, double homeMask) {
    // Corredor da ponte (-5, -60) e faixa da barragem (-330, 0) preservados.
    final bridgeMask = (x + 5.0).abs() < 235.0
        ? _smoothstep(12.0, 32.0, (y + 60.0).abs())
        : 1.0;
    final damMask = (y.abs() < 325.0)
        ? _smoothstep(20.0, 44.0, (x + 330.0).abs())
        : 1.0;
    final stationPad = _smoothstep(16.0, 34.0, _dist(x, y, -292.0, -185.0));

    // Bacia da represa: x em [-316, 465], y em [-565, -128].
    final inResX =
        _smoothstep(-318.0, -294.0, x) * (1.0 - _smoothstep(430.0, 470.0, x));
    final inResY = (1.0 - _smoothstep(-142.0, -120.0, y)) *
        _smoothstep(-570.0, -535.0, y);
    final reservoirFactor = inResX * inResY * stationPad * damMask;
    final reservoirDepth = -5.5 * reservoirFactor;

    final innerDesert = 3.2 *
        _fbm(x * 0.0058 - 1.7, y * 0.0058 + 2.4) *
        homeMask *
        bridgeMask *
        damMask;

    final rawMesas = _smoothstep(320.0, 880.0, r) *
        (30.0 +
            46.0 * _fbm(x * 0.0035 + 4.2, y * 0.0035 - 1.8) +
            36.0 * _ridgeNoise(x * 0.0026 - 0.7, y * 0.0026 + 2.1));
    final terracedMesas = _terrace(rawMesas, 14.0) * damMask;

    return (innerDesert + terracedMesas) * (1.0 - reservoirFactor) +
        reservoirDepth;
  }

  static double _industrialHeight(double x, double y, double r) {
    final hillStart = _smoothstep(320.0, 880.0, r);
    if (hillStart <= 0.0) return 0.0;

    // Mantém as bases das 4 chaminés niveladas.
    final c1 = _smoothstep(14.0, 34.0, _dist(x, y, 250.0, 220.0));
    final c2 = _smoothstep(14.0, 34.0, _dist(x, y, 305.0, 175.0));
    final c3 = _smoothstep(14.0, 34.0, _dist(x, y, -265.0, 235.0));
    final c4 = _smoothstep(14.0, 34.0, _dist(x, y, -285.0, -225.0));
    final padMask = c1 * c2 * c3 * c4;

    final hills = 16.0 +
        26.0 * _fbm(x * 0.0034 + 0.9, y * 0.0034 - 1.2) +
        14.0 * _ridgeNoise(x * 0.0025 - 0.4, y * 0.0025 + 1.7);
    return hillStart * hills * padMask;
  }

  static double _harborHeight(double x, double y, double r, double homeMask) {
    // Promontório do farol (420, 0) e ilha costeira (750, 0).
    final lighthouseDist = _dist(x, y, 420.0, 0.0);
    final lighthouseCape = 1.0 - _smoothstep(16.0, 44.0, lighthouseDist);
    final lighthousePad = _smoothstep(10.0, 22.0, lighthouseDist);

    final islandDist = _dist(x, y, 750.0, 0.0);
    final islandMask = 1.0 - _smoothstep(38.0, 82.0, islandDist);
    final islandPadMask = _smoothstep(18.0, 34.0, islandDist) *
        _smoothstep(10.0, 22.0, _dist(x, y, 785.0, 30.0));
    final islandElevation = islandMask *
        islandPadMask *
        (4.5 * _fbm(x * 0.025, y * 0.025) + 1.2);

    // Faixa do cais principal (y entre -105 e 78, x entre -340 e 195).
    final quayMask = (1.0 - _smoothstep(175.0, 230.0, x)) *
        _smoothstep(-360.0, -310.0, x) *
        _smoothstep(-116.0, -96.0, y) *
        (1.0 - _smoothstep(68.0, 92.0, y));

    // Baía e oceano ao sul (y < -112) e leste (x > 205 e y < 45).
    final southSea = 1.0 - _smoothstep(-126.0, -98.0, y);
    final eastSea = _smoothstep(185.0, 240.0, x) *
        (1.0 - _smoothstep(22.0, 62.0, y));
    final rawWater = math.max(southSea, eastSea);
    final landOverride = math.max(lighthouseCape, islandMask);
    final waterFactor =
        _clamp01(rawWater * (1.0 - landOverride) * (1.0 - quayMask));
    final seaDepth = -7.5 * waterFactor;

    // Morros costeiros ao norte atrás do porto (y > 80m).
    final northHills = _smoothstep(78.0, 560.0, y) *
        homeMask *
        (16.0 +
            38.0 * _fbm(x * 0.0030 - 1.1, y * 0.0030 + 0.7) +
            24.0 * _ridgeNoise(x * 0.0022 + 0.5, y * 0.0022 - 0.8));

    final lighthouseRockyLift =
        lighthouseCape * lighthousePad * 1.4 * _fbm(x * 0.04, y * 0.04);

    return (northHills + islandElevation + lighthouseRockyLift) *
            (1.0 - waterFactor) +
        seaDepth;
  }

  static double _alpineHeight(double x, double y, double r, double homeMask) {
    // Lago glacial em (-220, -180), raio 165m.
    final lakeDist = _dist(x, y, -220.0, -180.0);
    final lakeShoreMask = _smoothstep(156.0, 192.0, lakeDist);
    final lakeBasin = -6.0 * (1.0 - _smoothstep(95.0, 168.0, lakeDist));

    // Platôs planos para chalés, ponte e torres do teleférico.
    final c0 = _smoothstep(16.0, 34.0, _dist(x, y, -80.0, 210.0));
    final c1 = _smoothstep(14.0, 32.0, _dist(x, y, -190.0, 120.0));
    final c2 = _smoothstep(14.0, 32.0, _dist(x, y, 160.0, 160.0));
    final lookoutPad = _smoothstep(12.0, 30.0, _dist(x, y, 260.0, -180.0));
    final t1 = _smoothstep(10.0, 24.0, _dist(x, y, -40.0, -40.0));
    final t2 = _smoothstep(10.0, 24.0, _dist(x, y, -140.0, -120.0));
    final bridgeCorridor =
        x.abs() < 92.0 ? _smoothstep(12.0, 30.0, (y - 120.0).abs()) : 1.0;
    final padMask = c0 * c1 * c2 * lookoutPad * t1 * t2 * bridgeCorridor;

    final valleyMeadow = 6.5 *
        _fbm(x * 0.0052 + 1.2, y * 0.0052 - 0.8) *
        homeMask *
        padMask;

    final peaks = _smoothstep(295.0, 940.0, r) *
        (34.0 +
            78.0 * _ridgeNoise(x * 0.0024 + 0.7, y * 0.0024 - 0.5) +
            54.0 * _fbm(x * 0.0031 - 1.4, y * 0.0031 + 0.9)) *
        lookoutPad;

    return (valleyMeadow + peaks) * lakeShoreMask + lakeBasin;
  }

  static double _dist(double x1, double y1, double x2, double y2) {
    final dx = x1 - x2;
    final dy = y1 - y2;
    return math.sqrt(dx * dx + dy * dy);
  }

  static double _clamp01(double v) => v < 0.0 ? 0.0 : (v > 1.0 ? 1.0 : v);

  static double _smoothstep(double edge0, double edge1, double x) {
    final t = _clamp01((x - edge0) / (edge1 - edge0));
    return t * t * (3.0 - 2.0 * t);
  }

  /// Ruído fBm trigonométrico determinístico rotacionado (4 oitavas, [0..1]).
  static double _fbm(double x, double y) {
    var px = x;
    var py = y;
    var sum = 0.0;
    var amp = 0.52;
    var norm = 0.0;
    for (var i = 0; i < 4; i++) {
      final n = 0.5 +
          0.25 * math.sin(px * 1.37 + math.cos(py * 1.13) * 1.4) +
          0.25 * math.cos(py * 1.29 - math.sin(px * 1.41) * 1.2);
      sum += n * amp;
      norm += amp;
      // Rotação 37° para evitar alinhamento axial artificial.
      final nx = px * 1.62 - py * 1.21 + 3.17;
      final ny = px * 1.21 + py * 1.62 - 2.43;
      px = nx;
      py = ny;
      amp *= 0.5;
    }
    return _clamp01(sum / norm);
  }

  /// Ruído de cristas montanhosas (picos mais agudos para serras e cânions).
  static double _ridgeNoise(double x, double y) {
    var px = x;
    var py = y;
    var sum = 0.0;
    var amp = 0.58;
    var norm = 0.0;
    for (var i = 0; i < 3; i++) {
      final wave = math.sin(px * 1.21 + math.cos(py * 0.97) * 1.5) *
          math.cos(py * 1.17 - math.sin(px * 1.09) * 1.3);
      final ridge = 1.0 - wave.abs();
      sum += (ridge * ridge) * amp;
      norm += amp;
      final nx = px * 1.72 - py * 1.14 + 1.93;
      final ny = px * 1.14 + py * 1.72 + 2.71;
      px = nx;
      py = ny;
      amp *= 0.48;
    }
    return _clamp01(sum / norm);
  }

  /// Degraus geológicos suaves para paredões de cânion.
  static double _terrace(double h, double stepSize) {
    if (h <= 0.0 || stepSize <= 0.0) return h;
    final scaled = h / stepSize;
    final baseStep = scaled.floorToDouble();
    final frac = scaled - baseStep;
    final smoothFrac = _smoothstep(0.18, 0.82, frac);
    return (baseStep + smoothFrac) * stepSize;
  }
}

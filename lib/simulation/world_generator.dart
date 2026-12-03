import 'dart:convert';
import 'dart:math';

import 'package:drone_simulator/models/flight_map.dart';
import 'package:drone_simulator/models/world_obstacle.dart';
import 'package:drone_simulator/simulation/terrain_elevation.dart';

export 'package:drone_simulator/simulation/terrain_elevation.dart'
    show TerrainElevation, WorldScenario;

/// Gerador determinístico único da planta de obstáculos.
///
/// A lista produzida aqui é a **fonte da verdade**: a mesma estrutura é usada
/// pela colisão em Dart, pela cena Three.js (via JSON) e pelo minimapa.
class WorldGenerator {
  static const int _seed = 20261119;

  static final Map<String, List<WorldObstacle>> _cache = {};

  /// Identifica o cenário a partir do id/nome do mapa (aceita os ids antigos
  /// e os novos nomes temáticos).
  static WorldScenario scenarioFor(FlightMap map) {
    switch (map.id) {
      case 'distrito_urbano':
      case 'drone_park':
        return WorldScenario.urban;
      case 'parque_florestal':
      case 'aeroclube':
        return WorldScenario.forest;
      case 'canion_represa':
      case 'fpv_arena':
        return WorldScenario.canyon;
      case 'bando_industrial':
        return WorldScenario.industrial;
      case 'porto_costeiro':
        return WorldScenario.harbor;
      case 'vale_alpino':
        return WorldScenario.alpine;
      default:
        return WorldScenario.urban;
    }
  }

  /// Retorna a elevação determinística do terreno no ponto ([x], [y]) em metros.
  static double terrainHeightAt(FlightMap map, double x, double y) =>
      TerrainElevation.heightAt(scenarioFor(map), x, y);

  /// Retorna a planta de obstáculos do mapa (determinística e memoizada).
  static List<WorldObstacle> generateFor(FlightMap map) {
    final key = '${map.id}:${scenarioFor(map).name}';
    final cached = _cache[key];
    if (cached != null) return cached;

    final scenario = scenarioFor(map);
    final obstacles = switch (scenario) {
      WorldScenario.urban => _buildUrban(),
      WorldScenario.forest => _buildForest(),
      WorldScenario.canyon => _buildCanyon(),
      WorldScenario.industrial => _buildIndustrial(),
      WorldScenario.harbor => _buildHarbor(),
      WorldScenario.alpine => _buildAlpine(),
    };

    _cache[key] = obstacles;
    return obstacles;
  }

  /// Retorna as zonas de água do mapa (represa, lagos, canais).
  static List<WaterZone> waterZonesFor(FlightMap map) {
    final scenario = scenarioFor(map);
    switch (scenario) {
      case WorldScenario.canyon:
        return const [
          WaterZone(
            id: 'canyon_reservoir',
            x: 10.0,
            y: -350.0,
            width: 920.0,
            depth: 440.0,
            surfaceZ: 0.09,
          ),
        ];
      case WorldScenario.forest:
        return const [
          WaterZone(
            id: 'forest_pond',
            x: 155.0,
            y: 165.0,
            radius: 36.0,
            surfaceZ: 0.09,
          ),
        ];
      case WorldScenario.urban:
        return const [];
      case WorldScenario.industrial:
        return const [];
      case WorldScenario.harbor:
        return const [
          WaterZone(
            id: 'harbor_bay',
            x: 0.0,
            y: -450.0,
            width: 1700.0,
            depth: 800.0,
            surfaceZ: 0.09,
          ),
        ];
      case WorldScenario.alpine:
        return const [
          WaterZone(
            id: 'alpine_lake',
            x: -220.0,
            y: -180.0,
            radius: 165.0,
            surfaceZ: 0.09,
          ),
        ];
    }
  }

  /// Serializa a planta + tema visual + zonas de água para envio ao WebView.
  static String obstaclesJson(FlightMap map) {
    final scenario = scenarioFor(map);
    final list = generateFor(map).map((o) => o.toJson()).toList();
    final waterList = waterZonesFor(map).map((w) => w.toJson()).toList();
    final noFlyZones = map.noFlyZones.map((zone) {
      final offset = FlightMap.latLngToMeters(zone.center, map.center);
      return {
        'id': zone.id,
        'name': zone.name,
        'label': zone.name,
        'x': offset.dx,
        'y': offset.dy,
        'radius': zone.radiusMeters,
        'reason': zone.reason,
      };
    }).toList();
    return jsonEncode({
      'scenario': scenario.name,
      'label': map.name,
      'hasNoFlyZone': map.noFlyZones.isNotEmpty,
      'geofenceRadiusMeters': map.radiusMeters,
      'maxAltitudeMeters': map.maxAltitudeMeters,
      'noFlyZones': noFlyZones,
      'theme': themeFor(scenario),
      'waterZones': waterList,
      'obstacles': list,
    });
  }

  /// Paleta do terreno, céu e neblina de cada cenário.
  static Map<String, dynamic> themeFor(WorldScenario scenario) {
    switch (scenario) {
      case WorldScenario.urban:
        return {
          'sky': '#8cb5df',
          'fogDensity': 0.0015,
          'ground': '#ffffff',
          'water': false,
        };
      case WorldScenario.forest:
        return {
          'sky': '#9dc3d6',
          'fogDensity': 0.0024,
          'ground': '#cfe8bd',
          'water': false,
        };
      case WorldScenario.canyon:
        return {
          'sky': '#e2cdae',
          'fogDensity': 0.0018,
          'ground': '#c9b48c',
          'water': true,
        };
      case WorldScenario.industrial:
        return {
          'sky': '#9aa4ad',
          'fogDensity': 0.0026,
          'ground': '#8d8f8a',
          'water': false,
        };
      case WorldScenario.harbor:
        return {
          'sky': '#7fb4d6',
          'fogDensity': 0.0016,
          'ground': '#d9c9a3',
          'water': true,
        };
      case WorldScenario.alpine:
        return {
          'sky': '#a9cbe8',
          'fogDensity': 0.0013,
          'ground': '#b9d3a6',
          'water': true,
        };
    }
  }

  // ────────────────────────────────────────────────────────────
  // Distrito Urbano — prédios altos, torre de rádio e heliponto
  // ────────────────────────────────────────────────────────────

  static List<WorldObstacle> _buildUrban() {
    final rand = _Mulberry32(_seed);
    final obstacles = <WorldObstacle>[];

    var placed = 0;
    for (var i = 0; i < 400 && placed < 70; i++) {
      final angle = rand.next() * pi * 2;
      final dist = 35 + rand.next() * 440;
      final bx = cos(angle) * dist;
      final by = sin(angle) * dist;

      // Heliponto central livre
      if (sqrt(bx * bx + by * by) < 26) continue;
      // Eixo das avenidas (cruzamento)
      if (bx.abs() < 16 || by.abs() < 16) continue;
      // Zona no-fly da subestação (x: 120, y: -280)
      if (sqrt(pow(bx - 120, 2) + pow(by + 280, 2)) < 85) continue;

      final width = 16 + rand.next() * 22;
      final depth = 16 + rand.next() * 22;
      final height = 20 + rand.next() * 65;

      // Área segura de decolagem ao redor do Home.
      if (bx.abs() < 28 + width / 2 && by.abs() < 28 + depth / 2) continue;

      obstacles.add(WorldObstacle(
        id: 'bld_$placed',
        type: ObstacleType.building,
        x: bx,
        y: by,
        width: width,
        depth: depth,
        height: height,
      ));
      placed++;
    }

    // Árvores dos quarteirões, evitando prédios e vias
    var trees = 0;
    for (var i = 0; i < 600 && trees < 140; i++) {
      final angle = rand.next() * pi * 2;
      final dist = 14 + rand.next() * 460;
      final tx = cos(angle) * dist;
      final ty = sin(angle) * dist;

      if (sqrt(tx * tx + ty * ty) < 32) continue;
      if (tx.abs() < 11 || ty.abs() < 11) continue;
      if (_overlapsAny(obstacles, tx, ty, 6.0)) continue;

      final scale = 0.75 + rand.next() * 0.6;
      obstacles.add(WorldObstacle(
        id: 'tree_$trees',
        type: ObstacleType.tree,
        x: tx,
        y: ty,
        height: 9.5 * scale,
        radius: 2.2 * scale,
      ));
      trees++;
    }

    // Torre de rádio (mesma posição do POI do mapa)
    obstacles.add(const WorldObstacle(
      id: 'radio_tower',
      type: ObstacleType.tower,
      x: -220,
      y: 180,
      height: 45,
      radius: 2.6,
    ));

    // Galpões urbanos de apoio em quarteirões afastados
    for (final (id, hx, hy) in [
      ('urban_hangar_1', -85.0, -95.0),
      ('urban_hangar_2', 215.0, -90.0),
      ('urban_hangar_3', -95.0, 235.0),
    ]) {
      if (!_overlapsAny(obstacles, hx, hy, 12.0)) {
        obstacles.add(WorldObstacle(
          id: id,
          type: ObstacleType.hangar,
          x: hx,
          y: hy,
          width: 18,
          depth: 14,
          height: 11,
        ));
      }
    }

    // Veículos e drones de patrulha urbana (fora da linha dos portais)
    obstacles.addAll(const [
      WorldObstacle(
        id: 'urban_vehicle_ns',
        type: ObstacleType.hangar,
        x: 6.0,
        y: 165.0,
        width: 3.2,
        depth: 7.0,
        height: 3.4,
        isMoving: true,
        patrolAmpX: 0.0,
        patrolAmpY: 85.0,
        patrolSpeed: 0.35,
        patrolPhase: 0.0,
      ),
      WorldObstacle(
        id: 'urban_vehicle_ew',
        type: ObstacleType.hangar,
        x: -165.0,
        y: -6.0,
        width: 7.0,
        depth: 3.2,
        height: 3.4,
        isMoving: true,
        patrolAmpX: 85.0,
        patrolAmpY: 0.0,
        patrolSpeed: 0.32,
        patrolPhase: 1.2,
      ),
      WorldObstacle(
        id: 'urban_patrol_craft',
        type: ObstacleType.pillar,
        x: 185.0,
        y: 185.0,
        width: 3.0,
        depth: 3.0,
        height: 5.5,
        isMoving: true,
        patrolAmpX: 28.0,
        patrolAmpY: 28.0,
        patrolSpeed: 0.55,
        patrolPhase: 2.1,
      ),
    ]);

    return obstacles;
  }

  // ────────────────────────────────────────────────────────────
  // Parque Florestal — bosque denso, clareira, pedras e torre de vigia
  // ────────────────────────────────────────────────────────────

  static List<WorldObstacle> _buildForest() {
    final rand = _Mulberry32(_seed + 101);
    final obstacles = <WorldObstacle>[];

    // Cabana / base de apoio florestal fora da clareira central
    obstacles.add(const WorldObstacle(
      id: 'forest_cabin',
      type: ObstacleType.hangar,
      x: -155,
      y: -145,
      width: 14,
      depth: 10,
      height: 7.5,
    ));

    // Torre de vigia florestal (sem atrapalhar o circuito do bosque)
    obstacles.add(const WorldObstacle(
      id: 'forest_watchtower',
      type: ObstacleType.tower,
      x: 215,
      y: -175,
      height: 32,
      radius: 2.8,
    ));

    // Rochas naturais nas bordas da floresta
    var rocks = 0;
    for (var i = 0; i < 120 && rocks < 14; i++) {
      final angle = rand.next() * pi * 2;
      final dist = 165 + rand.next() * 285;
      final rx = cos(angle) * dist;
      final ry = sin(angle) * dist;

      if (rx.abs() < 16 || ry.abs() < 16) continue;
      if (_overlapsAny(obstacles, rx, ry, 10.0)) continue;

      final scale = 0.7 + rand.next() * 1.1;
      obstacles.add(WorldObstacle(
        id: 'forest_rock_$rocks',
        type: ObstacleType.rock,
        x: rx,
        y: ry,
        height: 7.0 * scale,
        radius: 3.4 * scale,
      ));
      rocks++;
    }

    var trees = 0;
    for (var i = 0; i < 900 && trees < 190; i++) {
      final angle = rand.next() * pi * 2;
      final dist = 18 + rand.next() * 460;
      final tx = cos(angle) * dist;
      final ty = sin(angle) * dist;

      // Clareira de decolagem no centro
      if (sqrt(tx * tx + ty * ty) < 34) continue;
      // Trilhas de terra em cruz
      if (tx.abs() < 10 || ty.abs() < 10) continue;
      if (_overlapsAny(obstacles, tx, ty, 5.0)) continue;

      final scale = 0.9 + rand.next() * 0.9;
      obstacles.add(WorldObstacle(
        id: 'forest_tree_$trees',
        type: ObstacleType.tree,
        x: tx,
        y: ty,
        height: 11.0 * scale,
        radius: 2.6 * scale,
      ));
      trees++;
    }

    // Veículos de patrulha florestal nas trilhas (fora da linha dos portais)
    obstacles.addAll(const [
      WorldObstacle(
        id: 'forest_ranger_ns',
        type: ObstacleType.hangar,
        x: 0.0,
        y: -170.0,
        width: 3.0,
        depth: 5.8,
        height: 2.8,
        isMoving: true,
        patrolAmpX: 0.0,
        patrolAmpY: 75.0,
        patrolSpeed: 0.28,
        patrolPhase: 0.4,
      ),
      WorldObstacle(
        id: 'forest_patrol_ew',
        type: ObstacleType.hangar,
        x: 175.0,
        y: 0.0,
        width: 5.8,
        depth: 3.0,
        height: 2.8,
        isMoving: true,
        patrolAmpX: 70.0,
        patrolAmpY: 0.0,
        patrolSpeed: 0.25,
        patrolPhase: 1.7,
      ),
    ]);

    return obstacles;
  }

  // ────────────────────────────────────────────────────────────
  // Cânion & Represa — água, barragem, pilares de ponte e rochas
  // ────────────────────────────────────────────────────────────

  static List<WorldObstacle> _buildCanyon() {
    final rand = _Mulberry32(_seed + 202);
    final obstacles = <WorldObstacle>[];

    // Barragem de concreto cortando o mapa a oeste
    obstacles.add(const WorldObstacle(
      id: 'dam_wall',
      type: ObstacleType.dam,
      x: -330,
      y: 0,
      width: 24,
      depth: 620,
      height: 34,
    ));

    // Estação técnica da barragem
    obstacles.add(const WorldObstacle(
      id: 'dam_station',
      type: ObstacleType.hangar,
      x: -292,
      y: -185,
      width: 22,
      depth: 16,
      height: 11,
    ));

    // Pilares da ponte sobre a represa (exatamente 6, alinhados em Y)
    for (var i = 0; i < 6; i++) {
      obstacles.add(WorldObstacle(
        id: 'pillar_$i',
        type: ObstacleType.pillar,
        x: -180.0 + i * 70.0,
        y: -60,
        width: 7,
        depth: 7,
        height: 26,
      ));
    }

    // Ponte suspensa sobre a represa (vão livre para passagem por baixo).
    // Dimensões casam com o tabuleiro desenhado pelo Three.js (centro em
    // x = -5, y = -60, 430 m de comprimento, topo em ~27 m).
    obstacles.add(const WorldObstacle(
      id: 'canyon_bridge_deck',
      type: ObstacleType.bridgeDeck,
      x: -5,
      y: -60,
      width: 430,
      depth: 11,
      height: 27.4,
      baseHeight: 25.9,
    ));

    // Formação rochosa escalonada nas margens e bordas do cânion
    var rocks = 0;
    for (var i = 0; i < 240 && rocks < 34; i++) {
      final angle = rand.next() * pi * 2;
      final dist = 285 + rand.next() * 195;
      final rx = cos(angle) * dist;
      final ry = sin(angle) * dist;

      // Mantém o setor da barragem, ponte e ilha central livres
      if (rx < -250 || (ry + 60).abs() < 26) continue;
      if (_overlapsAny(obstacles, rx, ry, 10.0)) continue;

      final scale = 0.8 + rand.next() * 1.5;
      obstacles.add(WorldObstacle(
        id: 'rock_$rocks',
        type: ObstacleType.rock,
        x: rx,
        y: ry,
        height: 13.0 * scale,
        radius: 4.5 * scale,
      ));
      rocks++;
    }

    // Paredões rochosos que fecham o cânion (~528 m). São apenas colisores:
    // a geometria visível dos cones é desenhada pelo Three.js no cenário.
    for (var c = 0; c < 24; c++) {
      final ang = (c / 24) * pi * 2;
      final cliffWidth = 90.0 + (c % 3) * 28.0;
      final cliffHeight = 46.0 + (c % 5) * 14.0;
      obstacles.add(WorldObstacle(
        id: 'canyon_cliff_$c',
        type: ObstacleType.rock,
        x: cos(ang) * 528.0,
        y: sin(ang) * 528.0,
        height: cliffHeight,
        radius: cliffWidth * 0.65,
        collisionOnly: true,
      ));
    }

    // Barcos patrulhando a água da represa (fora da linha dos portais)
    obstacles.addAll(const [
      WorldObstacle(
        id: 'canyon_boat_1',
        type: ObstacleType.hangar,
        x: -110.0,
        y: -170.0,
        width: 9.0,
        depth: 4.0,
        height: 3.4,
        isMoving: true,
        patrolAmpX: 90.0,
        patrolAmpY: 18.0,
        patrolSpeed: 0.24,
        patrolPhase: 0.0,
      ),
      WorldObstacle(
        id: 'canyon_boat_2',
        type: ObstacleType.hangar,
        x: 120.0,
        y: -230.0,
        width: 8.0,
        depth: 3.6,
        height: 3.2,
        isMoving: true,
        patrolAmpX: 80.0,
        patrolAmpY: 24.0,
        patrolSpeed: 0.30,
        patrolPhase: 1.8,
      ),
      WorldObstacle(
        id: 'canyon_boat_3',
        type: ObstacleType.hangar,
        x: -40.0,
        y: -310.0,
        width: 10.0,
        depth: 4.2,
        height: 3.6,
        isMoving: true,
        patrolAmpX: 110.0,
        patrolAmpY: 12.0,
        patrolSpeed: 0.20,
        patrolPhase: 3.1,
      ),
    ]);

    return obstacles;
  }

  // ────────────────────────────────────────────────────────────
  // Complexo Industrial — containers, galpões, silos, chaminés e pórticos
  // ────────────────────────────────────────────────────────────

  static List<WorldObstacle> _buildIndustrial() {
    final rand = _Mulberry32(_seed + 303);
    final obstacles = <WorldObstacle>[];

    // Dois pórticos suspensos (passagem livre por baixo).
    obstacles.addAll(const [
      WorldObstacle(
        id: 'industrial_portal_n',
        type: ObstacleType.bridgeDeck,
        x: -120,
        y: 150,
        width: 130,
        depth: 12,
        height: 18,
        baseHeight: 12,
      ),
      WorldObstacle(
        id: 'industrial_portal_s',
        type: ObstacleType.bridgeDeck,
        x: 150,
        y: -180,
        width: 130,
        depth: 12,
        height: 16,
        baseHeight: 10,
      ),
    ]);

    // Chaminés altas 60-75m em posições fixas, longe da rota dos portais.
    obstacles.addAll(const [
      WorldObstacle(
        id: 'industrial_chimney_1',
        type: ObstacleType.tower,
        x: 250,
        y: 220,
        height: 68,
        radius: 5.0,
      ),
      WorldObstacle(
        id: 'industrial_chimney_2',
        type: ObstacleType.tower,
        x: 305,
        y: 175,
        height: 72,
        radius: 4.5,
      ),
      WorldObstacle(
        id: 'industrial_chimney_3',
        type: ObstacleType.tower,
        x: -265,
        y: 235,
        height: 62,
        radius: 4.2,
      ),
      WorldObstacle(
        id: 'industrial_chimney_4',
        type: ObstacleType.tower,
        x: -285,
        y: -225,
        height: 75,
        radius: 5.2,
      ),
    ]);

    // Silos cilíndricos.
    for (final (id, sx, sy, sr, sh) in [
      ('industrial_silo_1', -210.0, 40.0, 8.0, 30.0),
      ('industrial_silo_2', -210.0, 70.0, 8.0, 30.0),
      ('industrial_silo_3', 210.0, -40.0, 9.0, 34.0),
    ]) {
      obstacles.add(WorldObstacle(
        id: id,
        type: ObstacleType.building,
        x: sx,
        y: sy,
        height: sh,
        radius: sr,
      ));
    }

    // Galpões de apoio.
    for (final (id, hx, hy, hw, hd) in [
      ('industrial_hangar_1', -80.0, 210.0, 26.0, 16.0),
      ('industrial_hangar_2', 90.0, 60.0, 24.0, 15.0),
      ('industrial_hangar_3', -160.0, -30.0, 22.0, 14.0),
    ]) {
      if (!_overlapsAny(obstacles, hx, hy, 10.0)) {
        obstacles.add(WorldObstacle(
          id: id,
          type: ObstacleType.hangar,
          x: hx,
          y: hy,
          width: hw,
          depth: hd,
          height: 11,
        ));
      }
    }

    // Pátio de containers (caixas caminháveis).
    var containers = 0;
    for (var i = 0; i < 700 && containers < 52; i++) {
      final angle = rand.next() * pi * 2;
      final dist = 40 + rand.next() * 410;
      final cx = cos(angle) * dist;
      final cy = sin(angle) * dist;

      if (sqrt(cx * cx + cy * cy) < 40) continue;
      if (_overlapsAny(obstacles, cx, cy, 8.0)) continue;

      final width = 10 + rand.next() * 8;
      final depth = 4 + rand.next() * 3;
      final height = 5 + rand.next() * 3;
      if (cx.abs() < 28 + width / 2 && cy.abs() < 28 + depth / 2) continue;
      obstacles.add(WorldObstacle(
        id: 'industrial_container_$containers',
        type: ObstacleType.container,
        x: cx,
        y: cy,
        width: width,
        depth: depth,
        height: height,
      ));
      containers++;
    }

    // Empilhadeiras em patrulha (2 obstáculos móveis).
    obstacles.addAll(const [
      WorldObstacle(
        id: 'industrial_forklift_1',
        type: ObstacleType.container,
        x: 70.0,
        y: -70.0,
        width: 4.0,
        depth: 7.0,
        height: 3.6,
        isMoving: true,
        patrolAmpX: 45.0,
        patrolAmpY: 0.0,
        patrolSpeed: 0.30,
        patrolPhase: 0.0,
      ),
      WorldObstacle(
        id: 'industrial_forklift_2',
        type: ObstacleType.container,
        x: -90.0,
        y: 90.0,
        width: 4.0,
        depth: 7.0,
        height: 3.6,
        isMoving: true,
        patrolAmpX: 0.0,
        patrolAmpY: 40.0,
        patrolSpeed: 0.26,
        patrolPhase: 1.5,
      ),
    ]);

    return obstacles;
  }

  // ────────────────────────────────────────────────────────────
  // Porto & Costa — baía, cais, guindastes, farol, cargueiro e ilha
  // ────────────────────────────────────────────────────────────

  static List<WorldObstacle> _buildHarbor() {
    final rand = _Mulberry32(_seed + 404);
    final obstacles = <WorldObstacle>[];

    // Terminal e galpões do cais.
    obstacles.addAll(const [
      WorldObstacle(
        id: 'harbor_terminal',
        type: ObstacleType.hangar,
        x: 80,
        y: 0,
        width: 34,
        depth: 22,
        height: 12,
      ),
      WorldObstacle(
        id: 'harbor_warehouse_1',
        type: ObstacleType.hangar,
        x: -120,
        y: 20,
        width: 28,
        depth: 18,
        height: 10,
      ),
      WorldObstacle(
        id: 'harbor_warehouse_2',
        type: ObstacleType.hangar,
        x: -240,
        y: 10,
        width: 24,
        depth: 16,
        height: 9,
      ),
    ]);

    // Guindastes do cais: torre + lança horizontal.
    for (var i = 0; i < 5; i++) {
      final craneX = -220.0 + i * 90.0;
      const craneY = -105.0;
      const craneWidth = 9.0;
      const craneHeight = 32.0;
      obstacles.add(WorldObstacle(
        id: 'harbor_crane_$i',
        type: ObstacleType.crane,
        x: craneX,
        y: craneY,
        width: craneWidth,
        depth: 9,
        height: craneHeight,
      ));

      // Lança do guindaste (mesma geometria desenhada pelo Three.js). É um
      // colisor suspenso: o drone passa por baixo, mas não atravessa a viga.
      const half = craneWidth * 0.32;
      final boomLen = max(16.0, craneWidth * 2.4);
      final jibMinX = craneX - boomLen * 0.32;
      final jibMaxX = craneX + boomLen - half;
      obstacles.add(WorldObstacle(
        id: 'harbor_crane_jib_$i',
        type: ObstacleType.bridgeDeck,
        x: (jibMinX + jibMaxX) * 0.5,
        y: craneY,
        width: jibMaxX - jibMinX,
        depth: 2.4,
        height: craneHeight + 0.6,
        baseHeight: craneHeight - 1.6,
        collisionOnly: true,
      ));
    }

    // Containers enfileirados no cais.
    var containers = 0;
    for (var i = 0; i < 160 && containers < 36; i++) {
      final angle = rand.next() * pi * 2;
      final dist = 48 + rand.next() * 330;
      final cx = cos(angle) * dist;
      final cy = -30 - rand.next() * 45;
      if (sqrt(cx * cx + cy * cy) < 46) continue;
      if (_overlapsAny(obstacles, cx, cy, 6.0)) continue;

      final width = 10 + rand.next() * 6;
      final depth = 4 + rand.next() * 2;
      if (cx.abs() < 28 + width / 2 && cy.abs() < 28 + depth / 2) continue;
      final height = 5 + rand.next() * 3;
      obstacles.add(WorldObstacle(
        id: 'harbor_container_$containers',
        type: ObstacleType.container,
        x: cx,
        y: cy,
        width: width,
        depth: depth,
        height: height,
      ));
      containers++;
    }

    // Farol costeiro (~420m).
    obstacles.add(const WorldObstacle(
      id: 'harbor_lighthouse',
      type: ObstacleType.lighthouse,
      x: 420,
      y: 0,
      height: 42,
      radius: 5.5,
    ));

    // Galeria/lanterna/cúpula acima da torre: colisor complementar (a malha
    // 3D já desenha essa peça sobre o farol principal).
    obstacles.add(const WorldObstacle(
      id: 'harbor_lighthouse_lamp',
      type: ObstacleType.tower,
      x: 420,
      y: 0,
      height: 47.5,
      baseHeight: 42,
      radius: 5.5,
      collisionOnly: true,
    ));

    // Navio cargueiro com convés caminhável (~640m).
    const shipWidth = 116.0;
    const shipDepth = 28.0;
    const shipHeight = 13.0;
    obstacles.add(const WorldObstacle(
      id: 'harbor_cargo_ship',
      type: ObstacleType.ship,
      x: 640,
      y: 0,
      width: shipWidth,
      depth: shipDepth,
      height: shipHeight,
    ));

    // Superestrutura (ponte de comando) do cargueiro: bloco sólido acima do
    // convés, alinhado à geometria branca desenhada na cena 3D.
    const bridgeWidth = shipWidth * 0.16;
    const bridgeDepth = shipDepth * 0.72;
    const bridgeHeight = (shipHeight) * 0.42;
    const bridgeX = 640.0 - shipWidth * 0.5 + bridgeWidth * 0.6;
    obstacles.add(const WorldObstacle(
      id: 'harbor_cargo_ship_bridge',
      type: ObstacleType.hangar,
      x: bridgeX,
      y: 0,
      width: bridgeWidth,
      depth: bridgeDepth,
      height: shipHeight + bridgeHeight + 0.4,
      baseHeight: shipHeight,
      collisionOnly: true,
    ));

    // Ilha com heliponto e torre (~750m).
    obstacles.addAll(const [
      WorldObstacle(
        id: 'harbor_island_pad',
        type: ObstacleType.hangar,
        x: 750,
        y: 0,
        width: 26,
        depth: 22,
        height: 10,
      ),
      WorldObstacle(
        id: 'harbor_island_tower',
        type: ObstacleType.tower,
        x: 785,
        y: 30,
        height: 34,
        radius: 4.0,
      ),
    ]);

    // Embarcações em patrulha na baía (3 obstáculos móveis).
    obstacles.addAll(const [
      WorldObstacle(
        id: 'harbor_boat_1',
        type: ObstacleType.ship,
        x: -100.0,
        y: -220.0,
        width: 12.0,
        depth: 5.0,
        height: 4.0,
        isMoving: true,
        patrolAmpX: 120.0,
        patrolAmpY: 16.0,
        patrolSpeed: 0.22,
        patrolPhase: 0.0,
      ),
      WorldObstacle(
        id: 'harbor_boat_2',
        type: ObstacleType.ship,
        x: 180.0,
        y: -300.0,
        width: 14.0,
        depth: 5.5,
        height: 4.5,
        isMoving: true,
        patrolAmpX: 100.0,
        patrolAmpY: 20.0,
        patrolSpeed: 0.28,
        patrolPhase: 1.3,
      ),
      WorldObstacle(
        id: 'harbor_boat_3',
        type: ObstacleType.ship,
        x: 380.0,
        y: -260.0,
        width: 10.0,
        depth: 4.5,
        height: 3.8,
        isMoving: true,
        patrolAmpX: 80.0,
        patrolAmpY: 18.0,
        patrolSpeed: 0.20,
        patrolPhase: 2.6,
      ),
    ]);

    return obstacles;
  }

  // ────────────────────────────────────────────────────────────
  // Vale Alpino — lago, ponte, chalés, teleférico e mirantes
  // ────────────────────────────────────────────────────────────

  static List<WorldObstacle> _buildAlpine() {
    final rand = _Mulberry32(_seed + 505);
    final obstacles = <WorldObstacle>[];

    // Ponte sobre o vale (passagem livre por baixo).
    obstacles.add(const WorldObstacle(
      id: 'alpine_bridge',
      type: ObstacleType.bridgeDeck,
      x: 0,
      y: 120,
      width: 150,
      depth: 12,
      height: 20,
      baseHeight: 12,
    ));

    // Chalés de montanha.
    for (final (id, hx, hy, hw, hd, hh) in [
      ('alpine_chalet_base', -80.0, 210.0, 18.0, 14.0, 9.0),
      ('alpine_chalet_1', -190.0, 120.0, 15.0, 12.0, 8.0),
      ('alpine_chalet_2', 160.0, 160.0, 16.0, 12.0, 8.5),
    ]) {
      if (!_overlapsAny(obstacles, hx, hy, 8.0)) {
        obstacles.add(WorldObstacle(
          id: id,
          type: ObstacleType.hangar,
          x: hx,
          y: hy,
          width: hw,
          depth: hd,
          height: hh,
        ));
      }
    }

    // Mirante e torres do teleférico.
    obstacles.addAll(const [
      WorldObstacle(
        id: 'alpine_lookout',
        type: ObstacleType.tower,
        x: 260,
        y: -180,
        height: 45,
        radius: 4.2,
      ),
      WorldObstacle(
        id: 'alpine_cable_tower_1',
        type: ObstacleType.tower,
        x: -40,
        y: -40,
        height: 38,
        radius: 3.6,
      ),
      WorldObstacle(
        id: 'alpine_cable_tower_2',
        type: ObstacleType.tower,
        x: -140,
        y: -120,
        height: 34,
        radius: 3.4,
      ),
    ]);

    // Rochas e árvores ao redor do lago e das encostas.
    var rocks = 0;
    for (var i = 0; i < 220 && rocks < 26; i++) {
      final angle = rand.next() * pi * 2;
      final dist = 120 + rand.next() * 560;
      final rx = cos(angle) * dist;
      final ry = sin(angle) * dist;

      if (sqrt(rx * rx + ry * ry) < 40) continue;
      // Mantém o espelho do lago livre.
      if (sqrt(pow(rx + 220, 2) + pow(ry + 180, 2)) < 180) continue;
      if (_overlapsAny(obstacles, rx, ry, 9.0)) continue;

      final scale = 0.8 + rand.next() * 1.4;
      obstacles.add(WorldObstacle(
        id: 'alpine_rock_$rocks',
        type: ObstacleType.rock,
        x: rx,
        y: ry,
        height: 10.0 * scale,
        radius: 3.8 * scale,
      ));
      rocks++;
    }

    var trees = 0;
    for (var i = 0; i < 700 && trees < 130; i++) {
      final angle = rand.next() * pi * 2;
      final dist = 20 + rand.next() * 590;
      final tx = cos(angle) * dist;
      final ty = sin(angle) * dist;

      if (sqrt(tx * tx + ty * ty) < 34) continue;
      if (sqrt(pow(tx + 220, 2) + pow(ty + 180, 2)) < 175) continue;
      if (_overlapsAny(obstacles, tx, ty, 6.0)) continue;

      final scale = 0.9 + rand.next() * 0.9;
      obstacles.add(WorldObstacle(
        id: 'alpine_tree_$trees',
        type: ObstacleType.tree,
        x: tx,
        y: ty,
        height: 11.0 * scale,
        radius: 2.5 * scale,
      ));
      trees++;
    }

    // Cabines do teleférico em movimento (2 obstáculos móveis).
    obstacles.addAll(const [
      WorldObstacle(
        id: 'alpine_cabin_1',
        type: ObstacleType.hangar,
        x: -40.0,
        y: -40.0,
        width: 3.0,
        depth: 3.0,
        height: 3.0,
        isMoving: true,
        patrolAmpX: -100.0,
        patrolAmpY: -80.0,
        patrolSpeed: 0.18,
        patrolPhase: 0.0,
      ),
      WorldObstacle(
        id: 'alpine_cabin_2',
        type: ObstacleType.hangar,
        x: 120.0,
        y: 90.0,
        width: 3.0,
        depth: 3.0,
        height: 3.0,
        isMoving: true,
        patrolAmpX: 70.0,
        patrolAmpY: 60.0,
        patrolSpeed: 0.21,
        patrolPhase: 2.0,
      ),
    ]);

    return obstacles;
  }

  static bool _overlapsAny(
    List<WorldObstacle> obstacles,
    double x,
    double y,
    double margin,
  ) {
    for (final o in obstacles) {
      if (o.isCylindrical) {
        if (sqrt(pow(x - o.x, 2) + pow(y - o.y, 2)) < o.radius + margin) {
          return true;
        }
      } else if ((x - o.x).abs() < o.width / 2 + margin &&
          (y - o.y).abs() < o.depth / 2 + margin) {
        return true;
      }
    }
    return false;
  }
}

/// PRNG determinístico (mulberry32) — mesma sequência em todas as plataformas.
class _Mulberry32 {
  int _state;

  _Mulberry32(int seed) : _state = seed & 0xFFFFFFFF;

  double next() {
    _state = (_state + 0x6D2B79F5) & 0xFFFFFFFF;
    var t = _state;
    t = _imul(t ^ (t >>> 15), 1 | t) & 0xFFFFFFFF;
    t = (t + _imul(t ^ (t >>> 7), 61 | t)) & 0xFFFFFFFF;
    return ((t ^ (t >>> 14)) & 0xFFFFFFFF) / 4294967296.0;
  }

  /// Multiplicação 32x32 sem sinal, exata mesmo com inteiros de 64 bits.
  static int _imul(int a, int b) {
    final aLow = a & 0xFFFF;
    final aHigh = (a >>> 16) & 0xFFFF;
    final bLow = b & 0xFFFF;
    final bHigh = (b >>> 16) & 0xFFFF;
    final low = aLow * bLow;
    final mid = ((aLow * bHigh) + (aHigh * bLow)) & 0xFFFF;
    return (low + (mid << 16)) & 0xFFFFFFFF;
  }
}

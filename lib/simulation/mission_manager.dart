import 'dart:convert';
import 'dart:math' as math;

import 'package:drone_simulator/models/flight_map.dart';
import 'package:drone_simulator/models/world_obstacle.dart';
import 'package:drone_simulator/simulation/world_generator.dart';

/// Categorias de missão aérea jogáveis e autônomas.
enum MissionKind {
  waypointRoute,
  towerInspection,
  roofPrecisionLanding,
  noFlyPatrol,
  cargoDelivery,
  aerialFilming,
}

/// Ação específica executada ao alcançar um checkpoint.
enum CheckpointAction {
  flyThrough,
  hover,
  land,
  pickupCargo,
  dropoffCargo,
  filmSubject,
}

/// Estado operacional de uma missão.
enum MissionStatus { ready, active, completed, failed }

/// Ponto de passagem ou pouso de precisão dentro de uma missão aérea.
class MissionCheckpoint {
  final int index;
  final String label;
  final double x;
  final double y;
  final double z;
  final double captureRadius;
  final double requiredHoverSec;
  final bool requireLanding;
  final CheckpointAction? action;
  final double? subjectX;
  final double? subjectY;
  final double? subjectZ;
  final double filmingYawToleranceDeg;
  final double filmingDurationSec;

  const MissionCheckpoint({
    required this.index,
    required this.label,
    required this.x,
    required this.y,
    required this.z,
    this.captureRadius = 6.5,
    this.requiredHoverSec = 0.0,
    this.requireLanding = false,
    this.action,
    this.subjectX,
    this.subjectY,
    this.subjectZ,
    this.filmingYawToleranceDeg = 35.0,
    this.filmingDurationSec = 5.0,
  });

  /// Ação efetiva do checkpoint, preservando o comportamento legado quando
  /// nenhuma [action] explícita foi definida.
  CheckpointAction get effectiveAction {
    if (action != null) return action!;
    if (requireLanding) return CheckpointAction.land;
    if (requiredHoverSec > 0.0) return CheckpointAction.hover;
    return CheckpointAction.flyThrough;
  }

  Map<String, dynamic> toJson() => {
        'index': index,
        'label': label,
        'x': double.parse(x.toStringAsFixed(2)),
        'y': double.parse(y.toStringAsFixed(2)),
        'z': double.parse(z.toStringAsFixed(2)),
        'captureRadius': double.parse(captureRadius.toStringAsFixed(2)),
        'requiredHoverSec': double.parse(requiredHoverSec.toStringAsFixed(2)),
        'requireLanding': requireLanding,
        'action': action?.name,
        'subjectX': subjectX == null
            ? null
            : double.parse(subjectX!.toStringAsFixed(2)),
        'subjectY': subjectY == null
            ? null
            : double.parse(subjectY!.toStringAsFixed(2)),
        'subjectZ': subjectZ == null
            ? null
            : double.parse(subjectZ!.toStringAsFixed(2)),
        'filmingYawToleranceDeg':
            double.parse(filmingYawToleranceDeg.toStringAsFixed(2)),
        'filmingDurationSec':
            double.parse(filmingDurationSec.toStringAsFixed(2)),
      };
}

/// Definição determinística de uma missão aérea para determinado mapa.
class AerialMission {
  final String id;
  final String mapId;
  final String name;
  final String description;
  final MissionKind kind;
  final List<MissionCheckpoint> checkpoints;
  final bool forbidNoFlyZone;
  final bool supportsAutopilot;
  final double recommendedWindMultiplier;
  final double targetTimeSec;
  final double cargoMassKg;
  final String cargoLabel;
  final double maxDropoffSpeedMs;
  final int tier;
  final double estimatedDistanceM;

  /// Limite de tempo opcional para concluir a missão.
  ///
  /// Quando omitido, o limite é derivado do [kind] (sempre > 0). Um valor
  /// menor ou igual a zero desativa o limite, tornando a missão livre.
  final double? timeLimitSec;

  const AerialMission({
    required this.id,
    required this.mapId,
    required this.name,
    required this.description,
    required this.kind,
    required this.checkpoints,
    this.forbidNoFlyZone = false,
    this.supportsAutopilot = true,
    this.recommendedWindMultiplier = 1.0,
    this.targetTimeSec = 75.0,
    this.cargoMassKg = 0.0,
    this.cargoLabel = '',
    this.maxDropoffSpeedMs = 3.2,
    this.tier = 1,
    this.estimatedDistanceM = 0.0,
    this.timeLimitSec,
  });

  /// Limite de tempo efetivo da missão (null quando não há limite).
  double? get effectiveTimeLimitSec {
    final configured = timeLimitSec;
    if (configured != null) {
      return configured > 0.0 ? configured : null;
    }
    return defaultTimeLimitForKind(kind);
  }

  /// Limite padrão por tipo de missão, sempre positivo.
  static double defaultTimeLimitForKind(MissionKind kind) => switch (kind) {
        MissionKind.waypointRoute => 180.0,
        MissionKind.towerInspection => 120.0,
        MissionKind.roofPrecisionLanding => 100.0,
        MissionKind.noFlyPatrol => 120.0,
        MissionKind.cargoDelivery => 240.0,
        MissionKind.aerialFilming => 210.0,
      };

  bool get hasTimeLimit => effectiveTimeLimitSec != null;

  /// Maior distância 3D entre o Home (0,0,1.5) e os pontos da missão.
  ///
  /// Quando [estimatedDistanceM] é maior que zero, ele é usado diretamente;
  /// caso contrário o valor é calculado dinamicamente a partir dos checkpoints
  /// e dos pontos de interesse de filmagem.
  double get maxDistanceFromHomeM {
    if (estimatedDistanceM > 0.0) return estimatedDistanceM;
    var maxDist = 0.0;
    void consider(double x, double y, double z) {
      final dx = x;
      final dy = y;
      final dz = z - 1.5;
      final dist = math.sqrt(dx * dx + dy * dy + dz * dz);
      if (dist > maxDist) maxDist = dist;
    }

    for (final cp in checkpoints) {
      consider(cp.x, cp.y, cp.z);
      final sx = cp.subjectX;
      final sy = cp.subjectY;
      final sz = cp.subjectZ;
      if (sx != null && sy != null && sz != null) {
        consider(sx, sy, sz);
      }
    }
    return maxDist;
  }

  String toJsonString({int activeIndex = 0, bool active = true}) => jsonEncode({
        'active': active,
        'id': id,
        'mapId': mapId,
        'name': name,
        'activeIndex': activeIndex,
        'checkpoints': checkpoints.map((c) => c.toJson()).toList(),
      });

  static final Map<String, List<AerialMission>> _cache = {};

  static List<AerialMission> forMap(FlightMap map) {
    final cached = _cache[map.id];
    if (cached != null) return cached;

    final obstacles = WorldGenerator.generateFor(map);
    final missions = <AerialMission>[];

    // 1. Converte as PresetMissions já definidas no FlightMap.
    for (final preset in map.presetMissions) {
      final cps = <MissionCheckpoint>[];
      for (var i = 0; i < preset.waypoints.length; i++) {
        final wp = preset.waypoints[i];
        final offset = FlightMap.latLngToMeters(wp.position, map.center);
        final safe = _safePositionAvoidingNfz(
          offset.dx,
          offset.dy,
          map,
          forbidNfz: preset.id == 'perimeter_scan',
        );
        final safeZ = _safeHeight(
          safe.$1,
          safe.$2,
          wp.targetAltitude.clamp(4.0, map.maxAltitudeMeters - 5.0),
          obstacles,
        );
        cps.add(MissionCheckpoint(
          index: i,
          label: 'WP ${i + 1}',
          x: safe.$1,
          y: safe.$2,
          z: safeZ,
          captureRadius: 7.0,
          requiredHoverSec: math.min(1.5, wp.hoverSeconds * 0.5),
        ));
      }
      missions.add(AerialMission(
        id: preset.id,
        mapId: map.id,
        name: preset.name,
        description: preset.description,
        kind: MissionKind.waypointRoute,
        checkpoints: cps,
        forbidNoFlyZone: preset.id == 'perimeter_scan',
        targetTimeSec: 60.0 + cps.length * 8.0,
      ));
    }

    // 2. Missão de Inspeção de Torre / Estrutura.
    missions.add(_buildTowerInspectionMission(map, obstacles));

    // 3. Missão de Pouso de Precisão em Telhado.
    missions.add(_buildRoofLandingMission(map));

    // 4. Patrulha Segura sem invadir No-Fly Zones.
    missions.add(_buildNoFlyPatrolMission(map, obstacles));

    // 5. Missões ricas de entrega de carga e filmagem aérea.
    missions.addAll(_buildRichMissions(map, obstacles));

    final frozen = List<AerialMission>.unmodifiable(missions);
    _cache[map.id] = frozen;
    return frozen;
  }

  static AerialMission _buildTowerInspectionMission(
    FlightMap map,
    List<WorldObstacle> obstacles,
  ) {
    WorldObstacle? target;
    for (final o in obstacles) {
      if (o.type == ObstacleType.tower) {
        target = o;
        break;
      }
    }
    target ??= obstacles.firstWhere(
      (o) => o.id == 'pillar_2',
      orElse: () => obstacles.first,
    );

    final isTower = target.type == ObstacleType.tower;
    final orbitR = isTower ? 18.0 : 16.0;
    final orbitZ = (target.height * 0.72).clamp(12.0, 50.0);
    final topZ = (target.height + 6.0).clamp(14.0, 65.0);

    final rawPoints = <(String, double, double, double)>[
      ('Sul', target.x, target.y - orbitR, orbitZ),
      ('Leste', target.x + orbitR, target.y, orbitZ),
      ('Norte', target.x, target.y + orbitR, orbitZ),
      ('Oeste', target.x - orbitR, target.y, orbitZ),
      ('Topo', target.x, target.y, topZ),
    ];

    final cps = <MissionCheckpoint>[];
    for (var i = 0; i < rawPoints.length; i++) {
      final (dirLabel, px, py, pz) = rawPoints[i];
      final safeZ = _safeHeight(px, py, pz, obstacles, radius: 5.0);
      cps.add(MissionCheckpoint(
        index: i,
        label: 'Inspeção $dirLabel',
        x: px,
        y: py,
        z: safeZ,
        captureRadius: 7.5,
        requiredHoverSec: 1.0,
      ));
    }

    return AerialMission(
      id: 'tower_inspection',
      mapId: map.id,
      name: isTower ? 'Inspeção da Torre' : 'Inspeção da Ponte',
      description: isTower
          ? 'Orbitar a torre em 4 pontos cardeais e validar o topo.'
          : 'Inspecionar o pilar central da ponte sobre a represa.',
      kind: MissionKind.towerInspection,
      checkpoints: cps,
      forbidNoFlyZone: map.noFlyZones.isNotEmpty,
      targetTimeSec: 85.0,
    );
  }

  static AerialMission _buildRoofLandingMission(FlightMap map) {
    final obstacles = WorldGenerator.generateFor(map);
    WorldObstacle? roof;
    for (final o in obstacles) {
      if (o.type == ObstacleType.hangar) {
        roof = o;
        break;
      }
    }
    roof ??= obstacles.firstWhere(
      (o) => o.isWalkableRoof,
      orElse: () => const WorldObstacle(
        id: 'fallback_pad',
        type: ObstacleType.hangar,
        x: 0,
        y: 60,
        width: 14,
        depth: 14,
        height: 8,
      ),
    );

    final minSpan = roof.isCylindrical
        ? roof.radius * 1.4
        : math.min(roof.width, roof.depth);
    final padRadius = (minSpan * 0.48).clamp(4.0, 9.0);

    return AerialMission(
      id: 'roof_precision_landing',
      mapId: map.id,
      name: 'Pouso em Telhado',
      description:
          'Aproxime do galpão com vento lateral e pouse no centro do telhado.',
      kind: MissionKind.roofPrecisionLanding,
      forbidNoFlyZone: map.noFlyZones.isNotEmpty,
      recommendedWindMultiplier: 1.35,
      targetTimeSec: 65.0,
      checkpoints: [
        MissionCheckpoint(
          index: 0,
          label: 'Aproximação',
          x: roof.x,
          y: roof.y,
          z: roof.height + 10.0,
          captureRadius: 8.0,
          requiredHoverSec: 0.0,
        ),
        MissionCheckpoint(
          index: 1,
          label: 'Pouso no Telhado',
          x: roof.x,
          y: roof.y,
          z: roof.height,
          captureRadius: padRadius,
          requiredHoverSec: 0.0,
          requireLanding: true,
        ),
      ],
    );
  }

  static AerialMission _buildNoFlyPatrolMission(
    FlightMap map,
    List<WorldObstacle> obstacles,
  ) {
    final raw = <(String, double, double, double)>[
      ('Setor Norte', 0.0, 210.0, 28.0),
      ('Setor Leste', 210.0, 40.0, 32.0),
      ('Setor Sul-Oeste', -120.0, -220.0, 30.0),
      ('Setor Oeste', -210.0, 60.0, 26.0),
      ('Retorno Base', 0.0, 0.0, 14.0),
    ];

    final cps = <MissionCheckpoint>[];
    for (var i = 0; i < raw.length; i++) {
      final (label, rx, ry, rz) = raw[i];
      final safe = _safePositionAvoidingNfz(rx, ry, map, forbidNfz: true);
      final safeZ = _safeHeight(safe.$1, safe.$2, rz, obstacles, radius: 6.0);
      cps.add(MissionCheckpoint(
        index: i,
        label: label,
        x: safe.$1,
        y: safe.$2,
        z: safeZ,
        captureRadius: 7.5,
        requiredHoverSec: 0.5,
      ));
    }

    return AerialMission(
      id: 'nfz_safe_patrol',
      mapId: map.id,
      name: 'Patrulha Sem NFZ',
      description:
          'Cumprir a ronda pelos setores sem invadir nenhuma zona restrita.',
      kind: MissionKind.noFlyPatrol,
      forbidNoFlyZone: true,
      targetTimeSec: 90.0,
      checkpoints: cps,
    );
  }

  static List<AerialMission> _buildRichMissions(
    FlightMap map,
    List<WorldObstacle> obstacles,
  ) {
    switch (map.id) {
      case 'porto_costeiro':
        return [
          _cargoMission(
            map: map,
            obstacles: obstacles,
            id: 'cargo_cais_1',
            name: 'Entrega Cais 1',
            description: 'Levar suprimentos leves da Base até o Cais Principal.',
            pickupX: 0.0,
            pickupY: 18.0,
            dropoffX: 70.0,
            dropoffY: 25.0,
            dropoffZ: 12.0,
            tier: 1,
            cargoMassKg: 0.20,
            cargoLabel: 'Caixa do Cais',
          ),
          _cargoMission(
            map: map,
            obstacles: obstacles,
            id: 'cargo_terminal_leste',
            name: 'Entrega Terminal Leste',
            description: 'Transportar carga ao terminal de containers a leste.',
            pickupX: 0.0,
            pickupY: 18.0,
            dropoffX: 195.0,
            dropoffY: 30.0,
            dropoffZ: 16.0,
            tier: 2,
            cargoMassKg: 0.40,
            cargoLabel: 'Container Médio',
            targetTimeSec: 110.0,
          ),
          _filmingMission(
            map: map,
            obstacles: obstacles,
            id: 'film_guindastes',
            name: 'Filmagem Guindastes',
            description: 'Contornar os guindastes do cais com a câmera estável.',
            viewpointX: -190.0,
            viewpointY: -75.0,
            viewpointZ: 38.0,
            subjectX: -200.0,
            subjectY: -105.0,
            subjectZ: 32.0,
            tier: 2,
            durationSec: 6.0,
            targetTimeSec: 95.0,
          ),
          _cargoMission(
            map: map,
            obstacles: obstacles,
            id: 'cargo_farol',
            name: 'Entrega Farol',
            description: 'Levar peças de reposição até o farol costeiro.',
            pickupX: 0.0,
            pickupY: 18.0,
            dropoffX: 405.0,
            dropoffY: 25.0,
            dropoffZ: 24.0,
            tier: 3,
            cargoMassKg: 0.60,
            cargoLabel: 'Peças do Farol',
            targetTimeSec: 140.0,
          ),
          _cargoMission(
            map: map,
            obstacles: obstacles,
            id: 'cargo_offshore_cargueiro',
            name: 'Entrega Offshore Cargueiro',
            description:
                'Transportar carga pesada até o convés do navio cargueiro.',
            pickupX: 0.0,
            pickupY: 18.0,
            dropoffX: 620.0,
            dropoffY: 0.0,
            dropoffZ: 20.0,
            tier: 4,
            cargoMassKg: 0.90,
            cargoLabel: 'Carga Pesada Offshore',
            pickupHoverSec: 1.5,
            dropoffHoverSec: 2.0,
            targetTimeSec: 190.0,
          ),
          _filmingMission(
            map: map,
            obstacles: obstacles,
            id: 'film_ilha_farol',
            name: 'Filmagem Ilha do Farol',
            description:
                'Gravar a ilha e o heliponto com enquadramento estável.',
            viewpointX: 705.0,
            viewpointY: 20.0,
            viewpointZ: 42.0,
            subjectX: 725.0,
            subjectY: 0.0,
            subjectZ: 12.0,
            tier: 4,
            durationSec: 9.0,
            captureRadius: 24.0,
            targetTimeSec: 190.0,
          ),
        ];
      case 'vale_alpino':
        return [
          _cargoMission(
            map: map,
            obstacles: obstacles,
            id: 'cargo_chale',
            name: 'Entrega Chalé',
            description: 'Entregar mantimentos no chalé próximo à base.',
            pickupX: 0.0,
            pickupY: 18.0,
            dropoffX: 78.0,
            dropoffY: 0.0,
            dropoffZ: 18.0,
            tier: 1,
            cargoMassKg: 0.20,
            cargoLabel: 'Suprimentos do Chalé',
          ),
          _filmingMission(
            map: map,
            obstacles: obstacles,
            id: 'film_lago_alpino',
            name: 'Filmagem Lago Alpino',
            description: 'Enquadrar o espelho do lago com o vale ao fundo.',
            viewpointX: -100.0,
            viewpointY: -110.0,
            viewpointZ: 32.0,
            subjectX: -140.0,
            subjectY: -120.0,
            subjectZ: 4.0,
            tier: 2,
            durationSec: 6.0,
            targetTimeSec: 100.0,
          ),
          _cargoMission(
            map: map,
            obstacles: obstacles,
            id: 'cargo_mirante_norte',
            name: 'Entrega Mirante Norte',
            description: 'Levar equipamento de filmagem até o mirante Norte.',
            pickupX: 0.0,
            pickupY: 18.0,
            dropoffX: 300.0,
            dropoffY: -230.0,
            dropoffZ: 45.0,
            tier: 3,
            cargoMassKg: 0.45,
            cargoLabel: 'Equipamento do Mirante',
            targetTimeSec: 145.0,
          ),
          _filmingMission(
            map: map,
            obstacles: obstacles,
            id: 'film_expedicao_vale',
            name: 'Expedição Cinematográfica Vale',
            description:
                'Expedição longa para capturar o panorama completo do vale.',
            viewpointX: 450.0,
            viewpointY: -470.0,
            viewpointZ: 55.0,
            subjectX: 455.0,
            subjectY: -475.0,
            subjectZ: 35.0,
            tier: 4,
            durationSec: 10.0,
            captureRadius: 26.0,
            targetTimeSec: 210.0,
          ),
        ];
      case 'bando_industrial':
        return [
          _cargoMission(
            map: map,
            obstacles: obstacles,
            id: 'cargo_patio_containers',
            name: 'Entrega Pátio Containers',
            description: 'Entregar uma carga leve no pátio de containers.',
            pickupX: 0.0,
            pickupY: 18.0,
            dropoffX: 75.0,
            dropoffY: 20.0,
            dropoffZ: 22.0,
            tier: 1,
            cargoMassKg: 0.20,
            cargoLabel: 'Caixa de Ferramentas',
          ),
          _filmingMission(
            map: map,
            obstacles: obstacles,
            id: 'film_chamines_ponte',
            name: 'Filmagem Chaminés & Ponte',
            description:
                'Compor as chaminés industriais com o pórtico suspenso.',
            viewpointX: -60.0,
            viewpointY: 175.0,
            viewpointZ: 32.0,
            subjectX: -120.0,
            subjectY: 150.0,
            subjectZ: 18.0,
            tier: 2,
            durationSec: 6.0,
            targetTimeSec: 100.0,
          ),
        ];
      case 'distrito_urbano':
        return [
          _cargoMission(
            map: map,
            obstacles: obstacles,
            id: 'cargo_entrega_expressa',
            name: 'Entrega Expressa',
            description: 'Entrega curta e rápida por uma avenida livre de NFZ.',
            pickupX: 0.0,
            pickupY: 18.0,
            dropoffX: 72.0,
            dropoffY: 0.0,
            dropoffZ: 12.0,
            tier: 1,
            cargoMassKg: 0.20,
            cargoLabel: 'Pacote Leve',
          ),
          _filmingMission(
            map: map,
            obstacles: obstacles,
            id: 'film_torre_radio',
            name: 'Filmagem Torre de Rádio',
            description: 'Contornar a torre de rádio com enquadramento estável.',
            viewpointX: -150.0,
            viewpointY: 125.0,
            viewpointZ: 35.0,
            subjectX: -220.0,
            subjectY: 180.0,
            subjectZ: 45.0,
            tier: 2,
            durationSec: 6.0,
            targetTimeSec: 105.0,
          ),
        ];
      case 'parque_florestal':
        return [
          _cargoMission(
            map: map,
            obstacles: obstacles,
            id: 'cargo_entrega_bosque',
            name: 'Entrega no Bosque',
            description:
                'Levar suprimentos por uma trilha livre de árvores altas.',
            pickupX: 0.0,
            pickupY: 18.0,
            dropoffX: 72.0,
            dropoffY: 0.0,
            dropoffZ: 14.0,
            tier: 1,
            cargoMassKg: 0.20,
            cargoLabel: 'Kit de Trilha',
          ),
          _filmingMission(
            map: map,
            obstacles: obstacles,
            id: 'film_torre_vigia',
            name: 'Filmagem Torre de Vigia',
            description: 'Enquadrar a torre de vigia sobre o bosque.',
            viewpointX: 155.0,
            viewpointY: -125.0,
            viewpointZ: 30.0,
            subjectX: 215.0,
            subjectY: -175.0,
            subjectZ: 32.0,
            tier: 2,
            durationSec: 6.0,
            targetTimeSec: 100.0,
          ),
        ];
      case 'canion_represa':
        return [
          _cargoMission(
            map: map,
            obstacles: obstacles,
            id: 'cargo_entrega_margem',
            name: 'Entrega na Margem',
            description: 'Entrega curta na margem segura da represa.',
            pickupX: 0.0,
            pickupY: 18.0,
            dropoffX: 72.0,
            dropoffY: 0.0,
            dropoffZ: 14.0,
            tier: 1,
            cargoMassKg: 0.20,
            cargoLabel: 'Caixa de Sensores',
          ),
          _filmingMission(
            map: map,
            obstacles: obstacles,
            id: 'film_ponte_represa',
            name: 'Filmagem Ponte da Represa',
            description: 'Gravar a ponte suspensa e o espelho da represa.',
            viewpointX: 0.0,
            viewpointY: -190.0,
            viewpointZ: 30.0,
            subjectX: 0.0,
            subjectY: -250.0,
            subjectZ: 20.0,
            tier: 2,
            durationSec: 6.0,
            targetTimeSec: 105.0,
          ),
        ];
      default:
        return [
          _cargoMission(
            map: map,
            obstacles: obstacles,
            id: 'cargo_entrega_curta',
            name: 'Entrega Curta',
            description: 'Entrega curta de carga leve.',
            pickupX: 0.0,
            pickupY: 18.0,
            dropoffX: 70.0,
            dropoffY: 0.0,
            dropoffZ: 14.0,
            tier: 1,
            cargoMassKg: 0.20,
            cargoLabel: 'Carga Leve',
          ),
          _filmingMission(
            map: map,
            obstacles: obstacles,
            id: 'film_panorama',
            name: 'Filmagem Panorâmica',
            description: 'Filmagem aérea panorâmica do mapa.',
            viewpointX: 150.0,
            viewpointY: -120.0,
            viewpointZ: 35.0,
            subjectX: 0.0,
            subjectY: 0.0,
            subjectZ: 8.0,
            tier: 1,
            durationSec: 5.0,
          ),
        ];
    }
  }

  static AerialMission _cargoMission({
    required FlightMap map,
    required List<WorldObstacle> obstacles,
    required String id,
    required String name,
    required String description,
    required double pickupX,
    required double pickupY,
    required double dropoffX,
    required double dropoffY,
    required int tier,
    required double cargoMassKg,
    required String cargoLabel,
    double pickupZ = 12.0,
    double dropoffZ = 12.0,
    double pickupHoverSec = 1.0,
    double dropoffHoverSec = 1.5,
    double maxDropoffSpeedMs = 3.2,
    double captureRadius = 7.0,
    double targetTimeSec = 90.0,
  }) {
    final pickup = _safePositionAvoidingNfz(
      pickupX,
      pickupY,
      map,
      forbidNfz: true,
    );
    final dropoff = _safePositionAvoidingNfz(
      dropoffX,
      dropoffY,
      map,
      forbidNfz: true,
    );
    final pickupSafeZ = _safeHeight(
      pickup.$1,
      pickup.$2,
      pickupZ,
      obstacles,
    );
    final dropoffSafeZ = _safeHeight(
      dropoff.$1,
      dropoff.$2,
      dropoffZ,
      obstacles,
    );

    return AerialMission(
      id: id,
      mapId: map.id,
      name: name,
      description: description,
      kind: MissionKind.cargoDelivery,
      forbidNoFlyZone: true,
      tier: tier,
      cargoMassKg: cargoMassKg,
      cargoLabel: cargoLabel,
      maxDropoffSpeedMs: maxDropoffSpeedMs,
      targetTimeSec: targetTimeSec,
      checkpoints: [
        MissionCheckpoint(
          index: 0,
          label: 'Coleta: $cargoLabel',
          x: pickup.$1,
          y: pickup.$2,
          z: pickupSafeZ,
          captureRadius: captureRadius,
          requiredHoverSec: pickupHoverSec,
          action: CheckpointAction.pickupCargo,
        ),
        MissionCheckpoint(
          index: 1,
          label: 'Entrega: $name',
          x: dropoff.$1,
          y: dropoff.$2,
          z: dropoffSafeZ,
          captureRadius: captureRadius,
          requiredHoverSec: dropoffHoverSec,
          action: CheckpointAction.dropoffCargo,
        ),
      ],
    );
  }

  static AerialMission _filmingMission({
    required FlightMap map,
    required List<WorldObstacle> obstacles,
    required String id,
    required String name,
    required String description,
    required double viewpointX,
    required double viewpointY,
    required double viewpointZ,
    required double subjectX,
    required double subjectY,
    required double subjectZ,
    required int tier,
    double durationSec = 5.0,
    double yawToleranceDeg = 35.0,
    double captureRadius = 20.0,
    double targetTimeSec = 85.0,
  }) {
    final viewpoint = _safePositionAvoidingNfz(
      viewpointX,
      viewpointY,
      map,
      forbidNfz: true,
    );
    final subject = _safePositionAvoidingNfz(
      subjectX,
      subjectY,
      map,
      forbidNfz: true,
    );
    final safeViewZ = _safeHeight(
      viewpoint.$1,
      viewpoint.$2,
      viewpointZ,
      obstacles,
      radius: 8.0,
    );

    return AerialMission(
      id: id,
      mapId: map.id,
      name: name,
      description: description,
      kind: MissionKind.aerialFilming,
      forbidNoFlyZone: true,
      tier: tier,
      targetTimeSec: targetTimeSec,
      checkpoints: [
        MissionCheckpoint(
          index: 0,
          label: 'Filmagem: $name',
          x: viewpoint.$1,
          y: viewpoint.$2,
          z: safeViewZ,
          captureRadius: captureRadius,
          requiredHoverSec: 0.0,
          action: CheckpointAction.filmSubject,
          subjectX: subject.$1,
          subjectY: subject.$2,
          subjectZ: subjectZ,
          filmingYawToleranceDeg: yawToleranceDeg,
          filmingDurationSec: durationSec,
        ),
      ],
    );
  }

  static (double, double) _safePositionAvoidingNfz(
    double x,
    double y,
    FlightMap map, {
    required bool forbidNfz,
  }) {
    if (!forbidNfz || map.noFlyZones.isEmpty) return (x, y);
    var px = x;
    var py = y;
    for (final nfz in map.noFlyZones) {
      final nfzMeters = FlightMap.latLngToMeters(nfz.center, map.center);
      final dx = px - nfzMeters.dx;
      final dy = py - nfzMeters.dy;
      final dist = math.sqrt(dx * dx + dy * dy);
      final minAllowed = nfz.radiusMeters + 25.0;
      if (dist < minAllowed) {
        final nx = dist > 1e-3 ? dx / dist : 0.0;
        final ny = dist > 1e-3 ? dy / dist : 1.0;
        px = nfzMeters.dx + nx * minAllowed;
        py = nfzMeters.dy + ny * minAllowed;
      }
    }
    final r = math.sqrt(px * px + py * py);
    final maxR = map.warningRadiusMeters - 20.0;
    if (r > maxR && r > 1e-3) {
      px = px * (maxR / r);
      py = py * (maxR / r);
    }
    return (px, py);
  }

  static double _safeHeight(
    double x,
    double y,
    double baseZ,
    List<WorldObstacle> obstacles, {
    double radius = 5.5,
  }) {
    var z = baseZ;
    for (final o in obstacles) {
      if (o.collidesAt(x, y, radius)) {
        final clearance = o.height + 4.0;
        if (clearance > z) z = clearance;
      }
    }
    return z;
  }
}

/// Controlador de progresso de missões aéreas (waypoints, hover, pouso e NFZ).
class MissionManager {
  final AerialMission mission;
  final void Function(int checkpointIndex, int total)? onCheckpointReached;
  final void Function(MissionManager manager)? onFinished;
  final void Function(MissionManager manager, String reason)? onFailed;

  MissionStatus status = MissionStatus.ready;
  int currentCheckpointIndex = 0;
  int checkpointsCompleted = 0;
  double elapsedSeconds = 0.0;
  double currentHoverProgressSec = 0.0;
  double score = 0.0;
  String? failureReason;
  bool autopilotEnabled = false;
  double? remainingTimeSec;

  bool _isCarryingCargo = false;
  bool _cargoDelivered = false;
  bool _isRecording = false;
  bool _subjectFramed = false;
  double _filmingElapsedSec = 0.0;
  double _filmingProgress = 0.0;
  double _framingErrorDeg = 0.0;
  double _framingSignedErrorRad = 0.0;

  MissionManager({
    required this.mission,
    this.onCheckpointReached,
    this.onFinished,
    this.onFailed,
  });

  int get totalCheckpoints => mission.checkpoints.length;
  bool get isActive => status == MissionStatus.active;
  bool get isCompleted => status == MissionStatus.completed;
  bool get isFailed => status == MissionStatus.failed;

  double? get timeLimitSec => mission.effectiveTimeLimitSec;
  bool get isTimed => mission.effectiveTimeLimitSec != null;
  bool get isTimedOut =>
      isFailed && (failureReason?.contains('Tempo limite') ?? false);

  /// Último checkpoint concluído (ou o primeiro, se nenhum foi concluído).
  MissionCheckpoint? get lastCompletedCheckpoint {
    if (mission.checkpoints.isEmpty) return null;
    final idx = currentCheckpointIndex - 1;
    if (idx >= 0 && idx < mission.checkpoints.length) {
      return mission.checkpoints[idx];
    }
    return mission.checkpoints.first;
  }

  bool get isCarryingCargo => _isCarryingCargo;
  double get activeCargoMassKg =>
      _isCarryingCargo ? mission.cargoMassKg : 0.0;
  bool get cargoDelivered => _cargoDelivered;
  bool get isSubjectFramed => _subjectFramed;
  bool get isRecording => _isRecording;
  double get filmingProgress => _filmingProgress.clamp(0.0, 1.0);
  double get framingAngleErrorDeg => _framingErrorDeg;

  String get framingHint {
    final cp = activeCheckpoint;
    if (cp == null ||
        cp.effectiveAction != CheckpointAction.filmSubject ||
        cp.subjectX == null ||
        cp.subjectY == null ||
        cp.subjectZ == null) {
      return 'Sem alvo de filmagem.';
    }
    if (_subjectFramed) return 'Alvo enquadrado — gravando!';
    final side = _framingSignedErrorRad >= 0.0 ? 'direita' : 'esquerda';
    return 'Gire ${_framingErrorDeg.round()}° à $side para enquadrar o alvo.';
  }

  MissionCheckpoint? get activeCheckpoint =>
      currentCheckpointIndex < mission.checkpoints.length
          ? mission.checkpoints[currentCheckpointIndex]
          : null;

  double get hoverProgressFraction {
    final cp = activeCheckpoint;
    if (cp == null || cp.requiredHoverSec <= 0.0) return 0.0;
    return (currentHoverProgressSec / cp.requiredHoverSec).clamp(0.0, 1.0);
  }

  double distanceToActiveCheckpoint(double x, double y, double z) {
    final cp = activeCheckpoint;
    if (cp == null) return 0.0;
    final dx = cp.x - x;
    final dy = cp.y - y;
    final dz = cp.z - z;
    return math.sqrt(dx * dx + dy * dy + dz * dz);
  }

  void start({bool autopilot = false}) {
    status = MissionStatus.active;
    currentCheckpointIndex = 0;
    checkpointsCompleted = 0;
    elapsedSeconds = 0.0;
    currentHoverProgressSec = 0.0;
    score = 0.0;
    failureReason = null;
    remainingTimeSec = mission.effectiveTimeLimitSec;
    autopilotEnabled = autopilot && mission.supportsAutopilot;
    _isCarryingCargo = false;
    _cargoDelivered = false;
    _isRecording = false;
    _subjectFramed = false;
    _filmingElapsedSec = 0.0;
    _filmingProgress = 0.0;
    _framingErrorDeg = 0.0;
    _framingSignedErrorRad = 0.0;
  }

  void restart({bool? autopilot}) {
    start(autopilot: autopilot ?? autopilotEnabled);
  }

  /// Abandona a missão atual marcando-a como falha.
  void abandon({String reason = 'Missão abandonada.'}) {
    if (status == MissionStatus.completed || status == MissionStatus.failed) {
      return;
    }
    _fail(reason);
  }

  /// Retoma a missão a partir do último checkpoint concluído após falha/crash.
  ///
  /// Mantém o progresso (checkpoints, pontuação e tempo decorrido), zera as
  /// acumulações do checkpoint ativo e renova o orçamento de tempo.
  bool retryFromLastCheckpoint() {
    if (status != MissionStatus.failed || mission.checkpoints.isEmpty) {
      return false;
    }
    status = MissionStatus.active;
    failureReason = null;
    autopilotEnabled = false;
    currentHoverProgressSec = 0.0;
    remainingTimeSec = mission.effectiveTimeLimitSec;
    _isRecording = false;
    _subjectFramed = false;
    _filmingElapsedSec = 0.0;
    _filmingProgress = 0.0;
    _framingErrorDeg = 0.0;
    _framingSignedErrorRad = 0.0;
    return true;
  }

  void setAutopilot(bool enabled) {
    autopilotEnabled = enabled && mission.supportsAutopilot;
  }

  void update({
    required double dt,
    required double x,
    required double y,
    required double z,
    required bool isLanded,
    required bool isGrounded,
    required double groundHeightM,
    required bool crashed,
    required bool inNoFlyZone,
    required bool geofenceBreach,
    double headingRad = 0.0,
    double verticalSpeedMs = 0.0,
    bool isOnGround = false,
  }) {
    if (status != MissionStatus.active) return;

    elapsedSeconds += dt;

    final limit = mission.effectiveTimeLimitSec;
    if (limit != null) {
      remainingTimeSec =
          math.max(0.0, (remainingTimeSec ?? limit) - dt);
      if (remainingTimeSec! <= 0.0) {
        _fail('Tempo limite excedido.');
        return;
      }
    }

    if (crashed) {
      _fail('Queda do drone durante a missão.');
      return;
    }

    if (mission.forbidNoFlyZone && inNoFlyZone) {
      _fail('Invasão de Zona de Exclusão Aérea (Zona Proibida).');
      return;
    }

    if (mission.forbidNoFlyZone && geofenceBreach) {
      _fail('Violação do perímetro autorizado (Cerca Virtual).');
      return;
    }

    final cp = activeCheckpoint;
    if (cp == null) return;

    final action = cp.effectiveAction;
    bool reached = false;

    switch (action) {
      case CheckpointAction.land:
        final dx = x - cp.x;
        final dy = y - cp.y;
        final horizDist = math.sqrt(dx * dx + dy * dy);
        if (horizDist <= cp.captureRadius &&
            (isLanded || isGrounded) &&
            (z - cp.z).abs() <= 1.2 &&
            (groundHeightM - cp.z).abs() <= 1.2) {
          reached = true;
        }
        break;

      case CheckpointAction.pickupCargo:
        final dist3d = distanceToActiveCheckpoint(x, y, z);
        if (dist3d <= cp.captureRadius) {
          if (cp.requiredHoverSec <= 0.0) {
            reached = true;
          } else {
            currentHoverProgressSec += dt;
            if (currentHoverProgressSec >= cp.requiredHoverSec) {
              reached = true;
            }
          }
        } else {
          _decayHover(dt);
        }
        if (reached) {
          _isCarryingCargo = true;
        }
        break;

      case CheckpointAction.dropoffCargo:
        final dist3d = distanceToActiveCheckpoint(x, y, z);
        if (dist3d <= cp.captureRadius) {
          final touching = isOnGround ||
              isLanded ||
              isGrounded ||
              (z - cp.z).abs() <= 0.75;
          if (touching &&
              verticalSpeedMs.abs() > mission.maxDropoffSpeedMs) {
            _fail('Carga danificada no pouso brusco!');
            return;
          }
          if (cp.requiredHoverSec <= 0.0) {
            reached = true;
          } else {
            currentHoverProgressSec += dt;
            if (currentHoverProgressSec >= cp.requiredHoverSec) {
              reached = true;
            }
          }
        } else {
          _decayHover(dt);
        }
        if (reached) {
          _isCarryingCargo = false;
          _cargoDelivered = true;
        }
        break;

      case CheckpointAction.filmSubject:
        final dist3d = distanceToActiveCheckpoint(x, y, z);
        if (dist3d <= cp.captureRadius) {
          _updateFraming(cp, x, y, headingRad);
          if (_subjectFramed) {
            _isRecording = true;
            _filmingElapsedSec += dt;
            final duration =
                cp.filmingDurationSec <= 0.0 ? 0.1 : cp.filmingDurationSec;
            _filmingProgress =
                (_filmingElapsedSec / duration).clamp(0.0, 1.0);
            if (_filmingElapsedSec >= duration - 1e-9) {
              reached = true;
            }
          } else {
            _isRecording = false;
          }
        } else {
          _isRecording = false;
          _subjectFramed = false;
        }
        break;

      case CheckpointAction.hover:
        final dist3d = distanceToActiveCheckpoint(x, y, z);
        if (dist3d <= cp.captureRadius) {
          if (cp.requiredHoverSec <= 0.0) {
            reached = true;
          } else {
            currentHoverProgressSec += dt;
            if (currentHoverProgressSec >= cp.requiredHoverSec) {
              reached = true;
            }
          }
        } else {
          _decayHover(dt);
        }
        break;

      case CheckpointAction.flyThrough:
        final dist3d = distanceToActiveCheckpoint(x, y, z);
        if (dist3d <= cp.captureRadius) {
          reached = true;
        }
        break;
    }

    if (!reached) return;

    final heavyCheckpoint =
        action == CheckpointAction.land || action == CheckpointAction.dropoffCargo;
    score += heavyCheckpoint ? 400.0 : 200.0;
    checkpointsCompleted++;
    final reachedIdx = currentCheckpointIndex;
    currentCheckpointIndex++;
    currentHoverProgressSec = 0.0;
    _isRecording = false;
    _subjectFramed = false;
    _filmingElapsedSec = 0.0;
    if (action == CheckpointAction.filmSubject) {
      _filmingProgress = 1.0;
    }

    onCheckpointReached?.call(reachedIdx, totalCheckpoints);

    if (currentCheckpointIndex >= mission.checkpoints.length) {
      final timeBonus = math.max(0.0, mission.targetTimeSec - elapsedSeconds) * 5.0;
      score = (score + timeBonus).roundToDouble();
      status = MissionStatus.completed;
      autopilotEnabled = false;
      onFinished?.call(this);
    }
  }

  void _decayHover(double dt) {
    if (currentHoverProgressSec > 0.0) {
      currentHoverProgressSec =
          math.max(0.0, currentHoverProgressSec - dt * 1.5);
    }
  }

  void _updateFraming(
    MissionCheckpoint cp,
    double x,
    double y,
    double headingRad,
  ) {
    final sx = cp.subjectX;
    final sy = cp.subjectY;
    if (sx == null || sy == null) {
      _subjectFramed = false;
      _framingErrorDeg = 180.0;
      _framingSignedErrorRad = math.pi;
      return;
    }
    final dx = sx - x;
    final dy = sy - y;
    if (dx * dx + dy * dy < 1e-6) {
      _subjectFramed = true;
      _framingErrorDeg = 0.0;
      _framingSignedErrorRad = 0.0;
      return;
    }
    // Convenção do SimulatorController: heading 0 = Norte (+Y),
    // +pi/2 = Leste (+X), crescendo no sentido horário.
    final targetRad = math.atan2(dx, dy);
    final error = _normalizeAngle(targetRad - headingRad);
    _framingSignedErrorRad = error;
    _framingErrorDeg = error.abs() * 180.0 / math.pi;
    _subjectFramed = _framingErrorDeg <= cp.filmingYawToleranceDeg;
  }

  static double _normalizeAngle(double angle) {
    var a = angle;
    while (a > math.pi) {
      a -= 2.0 * math.pi;
    }
    while (a < -math.pi) {
      a += 2.0 * math.pi;
    }
    return a;
  }

  void _fail(String reason) {
    status = MissionStatus.failed;
    failureReason = reason;
    autopilotEnabled = false;
    _isRecording = false;
    onFailed?.call(this, reason);
  }
}

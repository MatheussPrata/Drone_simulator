import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:drone_simulator/core/utils/geo_math.dart';
import 'package:drone_simulator/models/waypoint.dart';

enum PoiType {
  gate,
  tower,
  obstacle,
  landingPad,
  windsock,
}

/// Categorias de voo recomendadas para um mapa.
enum MapCategory { freeFlight, fpv, missions, mixed }

class MapPoi {
  final String id;
  final String name;
  final LatLng position;
  final PoiType type;
  final double altitudeMeters;
  final String? label;

  const MapPoi({
    required this.id,
    required this.name,
    required this.position,
    required this.type,
    this.altitudeMeters = 0.0,
    this.label,
  });
}

class NoFlyZone {
  final String id;
  final String name;
  final LatLng center;
  final double radiusMeters;
  final String reason;

  const NoFlyZone({
    required this.id,
    required this.name,
    required this.center,
    required this.radiusMeters,
    required this.reason,
  });
}

class PresetMission {
  final String id;
  final String name;
  final String description;
  final List<Waypoint> waypoints;

  const PresetMission({
    required this.id,
    required this.name,
    required this.description,
    required this.waypoints,
  });
}

class FlightMap {
  final String id;
  final String name;
  final String description;
  final LatLng center;
  final LatLng homePosition;
  final double radiusMeters;
  final double warningRadiusMeters;
  final double maxAltitudeMeters;
  final double initialZoom;
  final List<NoFlyZone> noFlyZones;
  final List<MapPoi> pois;
  final List<PresetMission> presetMissions;
  final List<MapCategory> recommendedModes;
  final String badgeText;

  const FlightMap({
    required this.id,
    required this.name,
    required this.description,
    required this.center,
    required this.homePosition,
    this.radiusMeters = 500.0,
    this.warningRadiusMeters = 450.0,
    this.maxAltitudeMeters = 120.0,
    this.initialZoom = 16.5,
    this.noFlyZones = const [],
    this.pois = const [],
    this.presetMissions = const [],
    this.recommendedModes = const [MapCategory.mixed],
    this.badgeText = '',
  });

  /// Coordenada central padrão para o ponto Home (0,0) (Parque Villa-Lobos / Drone Park)
  static const LatLng defaultHome = LatLng(-23.5475, -46.7230);

  /// Converte deslocamento cartesiano (x, y) em metros do DroneState para coordenadas geográficas [LatLng].
  ///
  /// [x]: metros para leste (+X) ou oeste (-X)
  /// [y]: metros para norte (+Y) ou sul (-Y)
  /// [origin]: ponto central de referência (padrão: [defaultHome])
  static LatLng metersToLatLng(double x, double y,
      [LatLng origin = defaultHome]) {
    return GeoMath.offsetByMeters(origin, x, y);
  }

  /// Converte coordenadas geográficas [LatLng] para deslocamento cartesiano (x, y) em metros em relação a [origin].
  static Offset latLngToMeters(LatLng position, [LatLng origin = defaultHome]) {
    final dLat = position.latitude - origin.latitude;
    final dLon = position.longitude - origin.longitude;
    const earthRadius = 6371000.0;
    final y = dLat * (pi / 180.0) * earthRadius;
    final x =
        dLon * (pi / 180.0) * earthRadius * cos(origin.latitude * pi / 180.0);
    return Offset(x, y);
  }

  /// Converte (x, y) em metros relativos a este mapa para [LatLng].
  LatLng positionToLatLng(double x, double y) {
    return GeoMath.offsetByMeters(center, x, y);
  }

  LatLngBounds get bounds {
    final sw = GeoMath.offsetByMeters(
        center, -radiusMeters - 200, -radiusMeters - 200);
    final ne =
        GeoMath.offsetByMeters(center, radiusMeters + 200, radiusMeters + 200);
    return LatLngBounds(sw, ne);
  }

  // ────────────────────────────────────────────────────────────
  // Cenários modelados prontos com dimensões ideais de voo
  // ────────────────────────────────────────────────────────────

  /// 1. Drone Park (Campo de Treinamento Oficial - 500m de raio / 1 km²)
  static final FlightMap dronePark = () {
    const center = defaultHome;
    final g1 = GeoMath.offsetByMeters(center, 0, 160);
    final g2 = GeoMath.offsetByMeters(center, 180, 0);
    final g3 = GeoMath.offsetByMeters(center, 0, -160);
    final g4 = GeoMath.offsetByMeters(center, -180, 0);
    final nfzCenter = GeoMath.offsetByMeters(center, 120, -280);
    final towerPos = GeoMath.offsetByMeters(center, -220, 180);
    final windsockPos = GeoMath.offsetByMeters(center, 40, 40);

    return FlightMap(
      id: 'distrito_urbano',
      name: 'Distrito Urbano',
      description:
          'Quarteirões com prédios de 20m a 85m, avenidas asfaltadas, torre de rádio e heliponto central.',
      center: center,
      homePosition: center,
      radiusMeters: 500.0,
      warningRadiusMeters: 450.0,
      maxAltitudeMeters: 120.0,
      initialZoom: 16.5,
      recommendedModes: const [MapCategory.mixed, MapCategory.missions],
      badgeText: '500m · Urbano',
      noFlyZones: [
        NoFlyZone(
          id: 'nfz_substation',
          name: 'Subestação Elétrica',
          center: nfzCenter,
          radiusMeters: 75.0,
          reason: 'Cabos de alta tensão e interferência de RF.',
        ),
      ],
      pois: [
        MapPoi(
            id: 'g1',
            name: 'Gate 1 (Norte)',
            position: g1,
            type: PoiType.gate,
            altitudeMeters: 15,
            label: 'G1'),
        MapPoi(
            id: 'g2',
            name: 'Gate 2 (Leste)',
            position: g2,
            type: PoiType.gate,
            altitudeMeters: 15,
            label: 'G2'),
        MapPoi(
            id: 'g3',
            name: 'Gate 3 (Sul)',
            position: g3,
            type: PoiType.gate,
            altitudeMeters: 15,
            label: 'G3'),
        MapPoi(
            id: 'g4',
            name: 'Gate 4 (Oeste)',
            position: g4,
            type: PoiType.gate,
            altitudeMeters: 15,
            label: 'G4'),
        MapPoi(
            id: 'tower',
            name: 'Torre de Rádio',
            position: towerPos,
            type: PoiType.tower,
            altitudeMeters: 45,
            label: 'Torre'),
        MapPoi(
            id: 'windsock',
            name: 'Biruta de Vento',
            position: windsockPos,
            type: PoiType.windsock,
            altitudeMeters: 5,
            label: 'Biruta'),
      ],
      presetMissions: [
        PresetMission(
          id: 'circuit_4gates',
          name: 'Circuito dos 4 Gates',
          description:
              'Navegação sequencial pelos quatro portões de treinamento.',
          waypoints: [
            Waypoint(
                id: 1, position: g1, targetAltitude: 20.0, hoverSeconds: 2.0),
            Waypoint(
                id: 2, position: g2, targetAltitude: 20.0, hoverSeconds: 2.0),
            Waypoint(
                id: 3, position: g3, targetAltitude: 20.0, hoverSeconds: 2.0),
            Waypoint(
                id: 4, position: g4, targetAltitude: 20.0, hoverSeconds: 2.0),
            Waypoint(
                id: 5,
                position: center,
                targetAltitude: 5.0,
                hoverSeconds: 3.0),
          ],
        ),
        PresetMission(
          id: 'perimeter_scan',
          name: 'Varredura Perimetral 360°',
          description:
              'Patrulha perimetral nos limites seguros da área autorizada.',
          waypoints: [
            Waypoint(
                id: 1,
                position: GeoMath.offsetByMeters(center, 0, 320),
                targetAltitude: 35.0,
                hoverSeconds: 1.5),
            Waypoint(
                id: 2,
                position: GeoMath.offsetByMeters(center, 280, 200),
                targetAltitude: 35.0,
                hoverSeconds: 1.5),
            Waypoint(
                id: 3,
                position: GeoMath.offsetByMeters(center, 280, -200),
                targetAltitude: 35.0,
                hoverSeconds: 1.5),
            Waypoint(
                id: 4,
                position: GeoMath.offsetByMeters(center, 0, -320),
                targetAltitude: 35.0,
                hoverSeconds: 1.5),
            Waypoint(
                id: 5,
                position: GeoMath.offsetByMeters(center, -280, -200),
                targetAltitude: 35.0,
                hoverSeconds: 1.5),
            Waypoint(
                id: 6,
                position: GeoMath.offsetByMeters(center, -280, 200),
                targetAltitude: 35.0,
                hoverSeconds: 1.5),
            Waypoint(
                id: 7,
                position: center,
                targetAltitude: 10.0,
                hoverSeconds: 2.0),
          ],
        ),
      ],
    );
  }();

  /// 2. Parque Florestal (500m de raio / 1 km²)
  static final FlightMap aeroclube = () {
    const center = LatLng(-23.5080, -46.6380);
    final p1 = GeoMath.offsetByMeters(center, -300, 0);
    final p2 = GeoMath.offsetByMeters(center, 300, 0);

    return FlightMap(
      id: 'parque_florestal',
      name: 'Parque Florestal',
      description:
          'Terreno gramado amplo, trilhas de terra, bosque denso e clareira de decolagem.',
      center: center,
      homePosition: center,
      radiusMeters: 550.0,
      warningRadiusMeters: 495.0,
      maxAltitudeMeters: 120.0,
      initialZoom: 16.0,
      recommendedModes: const [
        MapCategory.freeFlight,
        MapCategory.missions,
      ],
      badgeText: '550m · Natureza',
      noFlyZones: const [],
      pois: [
        MapPoi(
            id: 'clearing',
            name: 'Clareira de Decolagem',
            position: center,
            type: PoiType.landingPad,
            altitudeMeters: 0,
            label: 'Clareira'),
        MapPoi(
            id: 'trail_n',
            name: 'Trilha Norte',
            position: p1,
            type: PoiType.windsock,
            altitudeMeters: 0,
            label: 'Norte'),
        MapPoi(
            id: 'trail_s',
            name: 'Trilha Sul',
            position: p2,
            type: PoiType.windsock,
            altitudeMeters: 0,
            label: 'Sul'),
      ],
      presetMissions: [
        PresetMission(
          id: 'runway_run',
          name: 'Travessia do Bosque',
          description:
              'Voo baixo entre as trilhas da floresta, contornando o arvoredo.',
          waypoints: [
            Waypoint(
                id: 1, position: p1, targetAltitude: 15.0, hoverSeconds: 2.0),
            Waypoint(
                id: 2, position: p2, targetAltitude: 15.0, hoverSeconds: 2.0),
            Waypoint(
                id: 3,
                position: center,
                targetAltitude: 8.0,
                hoverSeconds: 2.0),
          ],
        ),
      ],
    );
  }();

  /// 3. Cânion & Represa (500m de raio / 1 km²)
  static final FlightMap fpvArena = () {
    const center = LatLng(-23.5420, -46.7150);
    final g1 = GeoMath.offsetByMeters(center, -80, 60);
    final g2 = GeoMath.offsetByMeters(center, 80, 70);
    final g3 = GeoMath.offsetByMeters(center, 120, -20);
    final g4 = GeoMath.offsetByMeters(center, 40, -90);
    final g5 = GeoMath.offsetByMeters(center, -60, -80);
    final g6 = GeoMath.offsetByMeters(center, -110, -10);

    return FlightMap(
      id: 'canion_represa',
      name: 'Cânion & Represa',
      description:
          'Grande espelho d\'água, barragem de concreto, pilares de ponte e rochas nas bordas.',
      center: center,
      homePosition: center,
      radiusMeters: 600.0,
      warningRadiusMeters: 540.0,
      maxAltitudeMeters: 120.0,
      initialZoom: 16.5,
      recommendedModes: const [MapCategory.fpv, MapCategory.freeFlight],
      badgeText: '600m · FPV & Água',
      pois: [
        MapPoi(
            id: 'g1',
            name: 'Gate 1',
            position: g1,
            type: PoiType.gate,
            altitudeMeters: 8,
            label: '1'),
        MapPoi(
            id: 'g2',
            name: 'Gate 2',
            position: g2,
            type: PoiType.gate,
            altitudeMeters: 8,
            label: '2'),
        MapPoi(
            id: 'g3',
            name: 'Gate 3',
            position: g3,
            type: PoiType.gate,
            altitudeMeters: 8,
            label: '3'),
        MapPoi(
            id: 'g4',
            name: 'Gate 4',
            position: g4,
            type: PoiType.gate,
            altitudeMeters: 8,
            label: '4'),
        MapPoi(
            id: 'g5',
            name: 'Gate 5',
            position: g5,
            type: PoiType.gate,
            altitudeMeters: 8,
            label: '5'),
        MapPoi(
            id: 'g6',
            name: 'Gate 6',
            position: g6,
            type: PoiType.gate,
            altitudeMeters: 8,
            label: '6'),
      ],
      presetMissions: [
        PresetMission(
          id: 'fpv_slalom',
          name: 'Travessia dos Pilares',
          description:
              'Passagem sobre a represa desviando dos pilares da ponte.',
          waypoints: [
            Waypoint(
                id: 1, position: g1, targetAltitude: 10.0, hoverSeconds: 0.5),
            Waypoint(
                id: 2, position: g2, targetAltitude: 10.0, hoverSeconds: 0.5),
            Waypoint(
                id: 3, position: g3, targetAltitude: 10.0, hoverSeconds: 0.5),
            Waypoint(
                id: 4, position: g4, targetAltitude: 10.0, hoverSeconds: 0.5),
            Waypoint(
                id: 5, position: g5, targetAltitude: 10.0, hoverSeconds: 0.5),
            Waypoint(
                id: 6, position: g6, targetAltitude: 10.0, hoverSeconds: 0.5),
            Waypoint(
                id: 7,
                position: center,
                targetAltitude: 4.0,
                hoverSeconds: 1.0),
          ],
        ),
      ],
    );
  }();

  /// 4. Complexo Industrial (500m de raio) — pátio de containers e pórticos.
  static final FlightMap bandoIndustrial = () {
    const center = LatLng(-23.5850, -46.6900);
    final g1 = GeoMath.offsetByMeters(center, 0, 120);
    final g2 = GeoMath.offsetByMeters(center, 140, 0);
    final g3 = GeoMath.offsetByMeters(center, 0, -120);
    final g4 = GeoMath.offsetByMeters(center, -140, 0);
    final northGate = GeoMath.offsetByMeters(center, -120, 150);
    final southGate = GeoMath.offsetByMeters(center, 150, -180);
    final chimney = GeoMath.offsetByMeters(center, 250, 220);

    return FlightMap(
      id: 'bando_industrial',
      name: 'Complexo Industrial',
      description:
          'Pátio de containers, galpões, silos, chaminés altas e dois pórticos para voo rasante.',
      center: center,
      homePosition: center,
      radiusMeters: 500.0,
      warningRadiusMeters: 450.0,
      maxAltitudeMeters: 120.0,
      initialZoom: 16.5,
      recommendedModes: const [MapCategory.fpv],
      badgeText: '500m · Bando FPV',
      pois: [
        MapPoi(
            id: 'g1',
            name: 'Gate 1 (Norte)',
            position: g1,
            type: PoiType.gate,
            altitudeMeters: 12,
            label: 'G1'),
        MapPoi(
            id: 'g2',
            name: 'Gate 2 (Leste)',
            position: g2,
            type: PoiType.gate,
            altitudeMeters: 12,
            label: 'G2'),
        MapPoi(
            id: 'g3',
            name: 'Gate 3 (Sul)',
            position: g3,
            type: PoiType.gate,
            altitudeMeters: 12,
            label: 'G3'),
        MapPoi(
            id: 'g4',
            name: 'Gate 4 (Oeste)',
            position: g4,
            type: PoiType.gate,
            altitudeMeters: 12,
            label: 'G4'),
        MapPoi(
            id: 'portal_n',
            name: 'Pórtico Norte',
            position: northGate,
            type: PoiType.obstacle,
            altitudeMeters: 16,
            label: 'Pórtico N'),
        MapPoi(
            id: 'portal_s',
            name: 'Pórtico Sul',
            position: southGate,
            type: PoiType.obstacle,
            altitudeMeters: 16,
            label: 'Pórtico S'),
        MapPoi(
            id: 'chimney',
            name: 'Chaminé Principal',
            position: chimney,
            type: PoiType.tower,
            altitudeMeters: 65,
            label: 'Chaminé'),
      ],
      presetMissions: [
        PresetMission(
          id: 'industrial_slalom',
          name: 'Slalom dos Containers',
          description:
              'Voar pelos quatro gates e cruzar os pórticos industriais em baixa altitude.',
          waypoints: [
            Waypoint(
                id: 1, position: g1, targetAltitude: 14.0, hoverSeconds: 1.0),
            Waypoint(
                id: 2,
                position: northGate,
                targetAltitude: 12.0,
                hoverSeconds: 0.5),
            Waypoint(
                id: 3, position: g2, targetAltitude: 14.0, hoverSeconds: 1.0),
            Waypoint(
                id: 4,
                position: southGate,
                targetAltitude: 12.0,
                hoverSeconds: 0.5),
            Waypoint(
                id: 5, position: g3, targetAltitude: 14.0, hoverSeconds: 1.0),
            Waypoint(
                id: 6, position: g4, targetAltitude: 14.0, hoverSeconds: 1.0),
            Waypoint(
                id: 7,
                position: center,
                targetAltitude: 6.0,
                hoverSeconds: 2.0),
          ],
        ),
      ],
    );
  }();

  /// 5. Porto & Costa (850m de raio) — baía, cais, farol, cargueiro e ilha.
  static final FlightMap portoCosteiro = () {
    const center = LatLng(-23.6100, -46.7800);
    final p80 = GeoMath.offsetByMeters(center, 80, 0);
    final p210 = GeoMath.offsetByMeters(center, 210, 0);
    final farol = GeoMath.offsetByMeters(center, 420, 0);
    final cargueiro = GeoMath.offsetByMeters(center, 640, 0);
    final ilha = GeoMath.offsetByMeters(center, 750, 0);

    return FlightMap(
      id: 'porto_costeiro',
      name: 'Porto & Costa',
      description:
          'Baía aberta, cais com containers e guindastes, farol costeiro, navio cargueiro e ilha com heliponto.',
      center: center,
      homePosition: center,
      radiusMeters: 850.0,
      warningRadiusMeters: 780.0,
      maxAltitudeMeters: 150.0,
      initialZoom: 15.5,
      recommendedModes: const [
        MapCategory.missions,
        MapCategory.freeFlight,
      ],
      badgeText: '850m · Long Range',
      pois: [
        MapPoi(
            id: 'p80',
            name: 'Cais Principal',
            position: p80,
            type: PoiType.landingPad,
            altitudeMeters: 6,
            label: '80m'),
        MapPoi(
            id: 'p210',
            name: 'Terminal de Containers',
            position: p210,
            type: PoiType.obstacle,
            altitudeMeters: 18,
            label: '210m'),
        MapPoi(
            id: 'farol',
            name: 'Farol',
            position: farol,
            type: PoiType.tower,
            altitudeMeters: 42,
            label: 'Farol 420m'),
        MapPoi(
            id: 'cargueiro',
            name: 'Cargueiro',
            position: cargueiro,
            type: PoiType.landingPad,
            altitudeMeters: 12,
            label: 'Cargueiro 640m'),
        MapPoi(
            id: 'ilha',
            name: 'Ilha',
            position: ilha,
            type: PoiType.landingPad,
            altitudeMeters: 10,
            label: 'Ilha 750m'),
      ],
      presetMissions: [
        PresetMission(
          id: 'porto_long_range',
          name: 'Patrulha da Costa',
          description:
              'Seguir do cais ao farol, pousar no cargueiro e alcançar a ilha.',
          waypoints: [
            Waypoint(
                id: 1, position: p80, targetAltitude: 20.0, hoverSeconds: 1.5),
            Waypoint(
                id: 2, position: p210, targetAltitude: 25.0, hoverSeconds: 1.0),
            Waypoint(
                id: 3,
                position: farol,
                targetAltitude: 45.0,
                hoverSeconds: 1.5),
            Waypoint(
                id: 4,
                position: cargueiro,
                targetAltitude: 18.0,
                hoverSeconds: 2.0),
            Waypoint(
                id: 5, position: ilha, targetAltitude: 14.0, hoverSeconds: 2.0),
          ],
        ),
      ],
    );
  }();

  /// 6. Vale Alpino (800m de raio) — lago, ponte e mirante panorâmico.
  static final FlightMap valeAlpino = () {
    const center = LatLng(-23.4700, -46.5900);
    final lago = GeoMath.offsetByMeters(center, -220, -180);
    final ponte = GeoMath.offsetByMeters(center, 0, 120);
    final mirante = GeoMath.offsetByMeters(center, 260, -180);
    final chalet = GeoMath.offsetByMeters(center, -80, 210);

    return FlightMap(
      id: 'vale_alpino',
      name: 'Vale Alpino',
      description:
          'Lago alpino, ponte sobre o vale, chalés de montanha e torres de teleférico com mirantes.',
      center: center,
      homePosition: center,
      radiusMeters: 800.0,
      warningRadiusMeters: 730.0,
      maxAltitudeMeters: 160.0,
      initialZoom: 15.3,
      recommendedModes: const [
        MapCategory.freeFlight,
        MapCategory.missions,
      ],
      badgeText: '800m · Panorâmico',
      pois: [
        MapPoi(
            id: 'lago',
            name: 'Lago Alpino',
            position: lago,
            type: PoiType.obstacle,
            altitudeMeters: 0,
            label: 'Lago'),
        MapPoi(
            id: 'ponte',
            name: 'Ponte do Vale',
            position: ponte,
            type: PoiType.obstacle,
            altitudeMeters: 18,
            label: 'Ponte'),
        MapPoi(
            id: 'mirante',
            name: 'Mirante',
            position: mirante,
            type: PoiType.tower,
            altitudeMeters: 45,
            label: 'Mirante'),
        MapPoi(
            id: 'chalet',
            name: 'Chalé Base',
            position: chalet,
            type: PoiType.landingPad,
            altitudeMeters: 8,
            label: 'Chalé'),
      ],
      presetMissions: [
        PresetMission(
          id: 'alpine_panorama',
          name: 'Panorama do Vale',
          description:
              'Contornar o lago, cruzar a ponte e subir até o mirante alpino.',
          waypoints: [
            Waypoint(
                id: 1, position: lago, targetAltitude: 25.0, hoverSeconds: 2.0),
            Waypoint(
                id: 2,
                position: chalet,
                targetAltitude: 30.0,
                hoverSeconds: 1.5),
            Waypoint(
                id: 3,
                position: ponte,
                targetAltitude: 20.0,
                hoverSeconds: 1.5),
            Waypoint(
                id: 4,
                position: mirante,
                targetAltitude: 50.0,
                hoverSeconds: 2.0),
            Waypoint(
                id: 5,
                position: center,
                targetAltitude: 10.0,
                hoverSeconds: 2.0),
          ],
        ),
      ],
    );
  }();

  static List<FlightMap> get availableMaps => [
        dronePark,
        aeroclube,
        fpvArena,
        bandoIndustrial,
        portoCosteiro,
        valeAlpino,
      ];

  /// Lista dos cenários temáticos de decolagem (sem nomes de cidades reais).
  static List<FlightMap> get predefinedTakeoffLocations => [
        dronePark,
        aeroclube,
        fpvArena,
        bandoIndustrial,
        portoCosteiro,
        valeAlpino,
      ];
}

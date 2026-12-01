import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:drone_simulator/models/flight_map.dart';
import 'package:drone_simulator/models/race_course.dart';
import 'package:drone_simulator/models/world_obstacle.dart';
import 'package:drone_simulator/simulation/simulator_controller.dart';
import 'package:drone_simulator/simulation/world_generator.dart';

/// Radar tático 2D sincronizado em tempo real com os obstáculos, portais e geofence do 3D.
///
/// Pode ser utilizado como mapa principal em tela cheia (com controles) ou como
/// radar tático Drone-Up no card Picture-in-Picture.
class MiniMapWidget extends StatefulWidget {
  final SimulatorController? controller;
  final double droneX;
  final double droneY;
  final double droneZ;
  final double yaw;
  final FlightMap? flightMap;
  final bool followDrone;
  final bool isSatellite;
  final double initialZoom;
  final bool showControls;
  final bool? rotateWithDrone;
  final bool? tacticalDarkMode;
  final bool offlineVectorMode;
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;
  final VoidCallback? onTap;

  const MiniMapWidget({
    super.key,
    this.controller,
    this.droneX = 0.0,
    this.droneY = 0.0,
    this.droneZ = 0.0,
    this.yaw = 0.0,
    this.flightMap,
    this.followDrone = true,
    this.isSatellite = true,
    this.initialZoom = 16.5,
    this.showControls = true,
    this.rotateWithDrone,
    this.tacticalDarkMode,
    this.offlineVectorMode = false,
    this.width,
    this.height,
    this.borderRadius,
    this.onTap,
  });

  @override
  State<MiniMapWidget> createState() => _MiniMapWidgetState();
}

class _MiniMapWidgetState extends State<MiniMapWidget> {
  final MapController _mapController = MapController();
  late bool _isSatellite;
  late bool _followDrone;
  late bool _rotateWithDrone;
  late bool _tacticalDarkMode;
  bool? _manualOfflineOverride;
  bool _tileErrorDetected = false;
  String? _lastMapId;

  // Estado do último enquadramento aplicado (evita moveAndRotate por micro-variações).
  LatLng? _lastAppliedCenter;
  double? _lastAppliedRotationDeg;
  double? _lastAppliedZoom;

  // Memoização da geometria estática do mapa (polígonos, NFZs e rotas).
  String? _cachedScenarioKey;
  List<Polygon> _cachedScenarioPolygons = const [];
  String? _cachedNfzCircleKey;
  List<CircleMarker> _cachedNfzCircles = const [];
  String? _cachedNfzMarkerKey;
  List<Marker> _cachedNfzMarkers = const [];
  RaceCourse? _cachedRaceCourse;
  String? _cachedRaceMapId;
  Polyline? _cachedRaceRoute;
  AerialMission? _cachedMission;
  String? _cachedMissionMapId;
  Polyline? _cachedMissionRoute;

  @override
  void initState() {
    super.initState();
    _isSatellite = widget.controller?.isSatellite ?? widget.isSatellite;
    _followDrone = widget.followDrone;
    _rotateWithDrone = widget.rotateWithDrone ?? !widget.showControls;
    _tacticalDarkMode = widget.tacticalDarkMode ?? !widget.showControls;
    if (widget.offlineVectorMode) {
      _manualOfflineOverride = true;
    }
    widget.controller?.addListener(_onControllerUpdate);
  }

  @override
  void didUpdateWidget(MiniMapWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onControllerUpdate);
      widget.controller?.addListener(_onControllerUpdate);
    }
    if (widget.controller != null) {
      _isSatellite = widget.controller!.isSatellite;
    }
    if (oldWidget.rotateWithDrone != widget.rotateWithDrone &&
        widget.rotateWithDrone != null) {
      _rotateWithDrone = widget.rotateWithDrone!;
    }
    if (oldWidget.tacticalDarkMode != widget.tacticalDarkMode &&
        widget.tacticalDarkMode != null) {
      _tacticalDarkMode = widget.tacticalDarkMode!;
    }
    if (oldWidget.offlineVectorMode != widget.offlineVectorMode) {
      _manualOfflineOverride = widget.offlineVectorMode ? true : null;
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onControllerUpdate);
    super.dispose();
  }

  void _safeMove(LatLng center, double zoom, double rotationDeg) {
    try {
      _mapController.moveAndRotate(center, zoom, rotationDeg);
      _rememberCamera(center, zoom, rotationDeg);
    } catch (_) {
      // MapController pode ainda não estar anexado antes do 1º frame em testes.
    }
  }

  bool _shouldApplyCamera(LatLng center, double zoom, double rotationDeg) {
    final last = _lastAppliedCenter;
    if (last == null) return true;
    final dLat = (center.latitude - last.latitude) * 111320.0;
    final dLng = (center.longitude - last.longitude) *
        111320.0 *
        cos(last.latitude * pi / 180.0);
    final movedMeters = sqrt(dLat * dLat + dLng * dLng);
    final rotRaw =
        (rotationDeg - (_lastAppliedRotationDeg ?? rotationDeg)).abs();
    final rotDelta = min(rotRaw, 360.0 - rotRaw);
    final zoomDelta = (zoom - (_lastAppliedZoom ?? zoom)).abs();
    return movedMeters > 0.4 || rotDelta > 1.0 || zoomDelta > 0.05;
  }

  void _rememberCamera(LatLng center, double zoom, double rotationDeg) {
    _lastAppliedCenter = center;
    _lastAppliedZoom = zoom;
    _lastAppliedRotationDeg = rotationDeg;
  }

  void _onControllerUpdate() {
    if (!mounted) return;
    final ctrl = widget.controller;
    if (ctrl != null) {
      if (_isSatellite != ctrl.isSatellite) {
        _isSatellite = ctrl.isSatellite;
      }
      final rotDeg = _rotateWithDrone ? -ctrl.radarHeadingDeg : 0.0;
      if (_followDrone) {
        final activeMap = widget.flightMap ?? ctrl.physics.activeMap;
        final currentLatLng =
            FlightMap.metersToLatLng(ctrl.x, ctrl.y, activeMap.center);
        try {
          final zoom = _mapController.camera.zoom;
          if (_shouldApplyCamera(currentLatLng, zoom, rotDeg)) {
            _mapController.moveAndRotate(currentLatLng, zoom, rotDeg);
            _rememberCamera(currentLatLng, zoom, rotDeg);
          }
        } catch (_) {}
      } else if (_rotateWithDrone) {
        final lastRot = _lastAppliedRotationDeg;
        final rotRaw = lastRot == null ? 360.0 : (rotDeg - lastRot).abs();
        final rotDelta = min(rotRaw, 360.0 - rotRaw);
        if (lastRot == null || rotDelta > 1.0) {
          try {
            _mapController.rotate(rotDeg);
            _lastAppliedRotationDeg = rotDeg;
          } catch (_) {}
        }
      }
    }
    setState(() {});
  }

  void _checkMapChange(FlightMap activeMap) {
    if (_lastMapId != activeMap.id) {
      _lastMapId = activeMap.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          final zoom = widget.showControls
              ? activeMap.initialZoom
              : max(activeMap.initialZoom, 16.8);
          _safeMove(activeMap.center, zoom, 0.0);
        }
      });
    }
  }

  Polygon _rectPolygon({
    required LatLng origin,
    required double cx,
    required double cy,
    required double width,
    required double depth,
    required Color fill,
    required Color border,
    double borderWidth = 1.0,
  }) {
    final hw = width * 0.5;
    final hd = depth * 0.5;
    return Polygon(
      points: [
        FlightMap.metersToLatLng(cx - hw, cy - hd, origin),
        FlightMap.metersToLatLng(cx + hw, cy - hd, origin),
        FlightMap.metersToLatLng(cx + hw, cy + hd, origin),
        FlightMap.metersToLatLng(cx - hw, cy + hd, origin),
      ],
      color: fill,
      borderColor: border,
      borderStrokeWidth: borderWidth,
      isFilled: true,
    );
  }

  Color _offlineBackdropColor(WorldScenario scenario) {
    if (_tacticalDarkMode) return const Color(0xFF08111B);
    switch (scenario) {
      case WorldScenario.urban:
        return const Color(0xFF1A222C);
      case WorldScenario.forest:
        return const Color(0xFF14261B);
      case WorldScenario.canyon:
        return const Color(0xFF261E16);
      case WorldScenario.industrial:
        return const Color(0xFF20262B);
      case WorldScenario.harbor:
        return const Color(0xFF142430);
      case WorldScenario.alpine:
        return const Color(0xFF17281E);
    }
  }

  /// Polígonos estáticos do cenário, recalculados apenas quando o mapa ou o
  /// estilo offline/tático mudam.
  List<Polygon> _scenarioPolygonsFor({
    required FlightMap activeMap,
    required WorldScenario scenario,
    required bool tacticalDarkMode,
    required bool useOfflineVector,
  }) {
    final key =
        '${activeMap.id}|${scenario.name}|$tacticalDarkMode|$useOfflineVector';
    if (_cachedScenarioKey == key) return _cachedScenarioPolygons;

    final polygons = <Polygon>[];
    if (scenario == WorldScenario.canyon) {
      polygons.add(_rectPolygon(
        origin: activeMap.center,
        cx: 10,
        cy: -250,
        width: 900,
        depth: 560,
        fill: const Color(0x551B7BA6),
        border: const Color(0x8838BDF8),
        borderWidth: 1.0,
      ));
      polygons.add(_rectPolygon(
        origin: activeMap.center,
        cx: -5,
        cy: -60,
        width: 430,
        depth: 11,
        fill: const Color(0x7794A3B8),
        border: const Color(0xBBCBD5E1),
        borderWidth: 1.0,
      ));
    } else if (scenario == WorldScenario.urban &&
        (tacticalDarkMode || useOfflineVector)) {
      polygons.add(_rectPolygon(
        origin: activeMap.center,
        cx: 0,
        cy: 0,
        width: 22,
        depth: 980,
        fill: const Color(0x55334155),
        border: const Color(0x4464748B),
        borderWidth: 0.6,
      ));
      polygons.add(_rectPolygon(
        origin: activeMap.center,
        cx: 0,
        cy: 0,
        width: 980,
        depth: 22,
        fill: const Color(0x55334155),
        border: const Color(0x4464748B),
        borderWidth: 0.6,
      ));
    } else if (scenario == WorldScenario.forest &&
        (tacticalDarkMode || useOfflineVector)) {
      polygons.add(_rectPolygon(
        origin: activeMap.center,
        cx: 0,
        cy: 0,
        width: 14,
        depth: 960,
        fill: const Color(0x446D4C41),
        border: const Color(0x558D6E63),
        borderWidth: 0.6,
      ));
      polygons.add(_rectPolygon(
        origin: activeMap.center,
        cx: 0,
        cy: 0,
        width: 960,
        depth: 14,
        fill: const Color(0x446D4C41),
        border: const Color(0x558D6E63),
        borderWidth: 0.6,
      ));
    }

    _cachedScenarioKey = key;
    _cachedScenarioPolygons = polygons;
    return polygons;
  }

  List<CircleMarker> _nfzCirclesFor(FlightMap map) {
    final key = '${map.id}|${map.noFlyZones.length}';
    if (_cachedNfzCircleKey == key) return _cachedNfzCircles;
    final circles = map.noFlyZones
        .map(
          (nfz) => CircleMarker(
            point: nfz.center,
            radius: nfz.radiusMeters,
            useRadiusInMeter: true,
            color: Colors.red.withOpacity(0.26),
            borderColor: Colors.redAccent,
            borderStrokeWidth: 2.0,
          ),
        )
        .toList();
    _cachedNfzCircleKey = key;
    _cachedNfzCircles = circles;
    return circles;
  }

  List<Marker> _nfzMarkersFor(FlightMap map) {
    final key = '${map.id}|${map.noFlyZones.length}';
    if (_cachedNfzMarkerKey == key) return _cachedNfzMarkers;
    final markers = map.noFlyZones
        .map(
          (nfz) => Marker(
            point: nfz.center,
            width: 100,
            height: 24,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: Colors.redAccent, width: 1),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.block, color: Colors.redAccent, size: 11),
                  const SizedBox(width: 3),
                  Flexible(
                    child: Text(
                      nfz.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.redAccent,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        )
        .toList();
    _cachedNfzMarkerKey = key;
    _cachedNfzMarkers = markers;
    return markers;
  }

  Polyline _raceRouteFor(RaceCourse course, FlightMap map) {
    if (identical(_cachedRaceCourse, course) &&
        _cachedRaceMapId == map.id &&
        _cachedRaceRoute != null) {
      return _cachedRaceRoute!;
    }
    final routePoints = [
      ...course.gates
          .map((g) => FlightMap.metersToLatLng(g.x, g.y, map.center)),
      FlightMap.metersToLatLng(
          course.gates.first.x, course.gates.first.y, map.center),
    ];
    final polyline = Polyline(
      points: routePoints,
      color: Colors.white24,
      strokeWidth: 1.2,
    );
    _cachedRaceCourse = course;
    _cachedRaceMapId = map.id;
    _cachedRaceRoute = polyline;
    return polyline;
  }

  Polyline? _missionRouteFor(AerialMission mission, FlightMap map) {
    if (identical(_cachedMission, mission) &&
        _cachedMissionMapId == map.id &&
        _cachedMissionRoute != null) {
      return _cachedMissionRoute!;
    }
    if (mission.checkpoints.length < 2) return null;
    final polyline = Polyline(
      points: mission.checkpoints
          .map((c) => FlightMap.metersToLatLng(c.x, c.y, map.center))
          .toList(),
      color: Colors.tealAccent.withOpacity(0.45),
      strokeWidth: 1.6,
    );
    _cachedMission = mission;
    _cachedMissionMapId = map.id;
    _cachedMissionRoute = polyline;
    return polyline;
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final activeMap =
        widget.flightMap ?? ctrl?.physics.activeMap ?? FlightMap.dronePark;
    final double curX = ctrl != null ? ctrl.x : widget.droneX;
    final double curY = ctrl != null ? ctrl.y : widget.droneY;
    final double curZ = ctrl != null ? ctrl.z : widget.droneZ;
    final double curYaw = ctrl != null
        ? (ctrl.yaw != 0.0 ? ctrl.yaw : ctrl.physics.state.heading)
        : widget.yaw;
    final double radarHeading = ctrl?.radarHeadingDeg ?? curYaw;
    final double mapRotationDeg = _rotateWithDrone ? -radarHeading : 0.0;
    final bool isGeofenceWarning = ctrl?.isGeofenceWarning ??
        ctrl?.physics.state.isGeofenceWarning ??
        false;
    final bool useOfflineVector = _manualOfflineOverride ?? _tileErrorDetected;

    _checkMapChange(activeMap);

    final LatLng dronePosition =
        FlightMap.metersToLatLng(curX, curY, activeMap.center);

    final scenario = WorldGenerator.scenarioFor(activeMap);
    final obstacles = WorldGenerator.generateFor(activeMap);
    final backdropColor = _offlineBackdropColor(scenario);

    // ── Geometria do cenário + obstáculos retangulares (prédios, barragem, pilares) ──
    final polygons = <Polygon>[
      ..._scenarioPolygonsFor(
        activeMap: activeMap,
        scenario: scenario,
        tacticalDarkMode: _tacticalDarkMode,
        useOfflineVector: useOfflineVector,
      ),
    ];

    final obstacleCircles = <CircleMarker>[];
    for (final o in obstacles) {
      final atRisk = o.height >= curZ - 1.5;
      if (o.isCylindrical) {
        late Color fill;
        late Color border;
        if (o.type == ObstacleType.tower) {
          fill = atRisk ? const Color(0xBBFF3B30) : const Color(0x77F97316);
          border = Colors.redAccent;
        } else if (atRisk) {
          fill = const Color(0x77EF4444);
          border = const Color(0xBBFCA5A5);
        } else {
          fill = o.type == ObstacleType.tree
              ? const Color(0x4422C55E)
              : const Color(0x4494A3B8);
          border = Colors.transparent;
        }
        obstacleCircles.add(CircleMarker(
          point: FlightMap.metersToLatLng(o.x, o.y, activeMap.center),
          radius: max(o.radius, o.type == ObstacleType.tower ? 3.5 : 2.2),
          useRadiusInMeter: true,
          color: fill,
          borderColor: border,
          borderStrokeWidth: o.type == ObstacleType.tower ? 1.5 : 0.8,
        ));
      } else {
        final fill = atRisk ? const Color(0x88EF4444) : const Color(0x3D38BDF8);
        final border = atRisk ? Colors.redAccent : const Color(0x7738BDF8);
        polygons.add(_rectPolygon(
          origin: activeMap.center,
          cx: o.x,
          cy: o.y,
          width: o.width,
          depth: o.depth,
          fill: fill,
          border: border,
          borderWidth: atRisk ? 1.2 : 0.7,
        ));
      }
    }

    // ── Linhas táticas: grade offline, rastro, cone de visão e rota para portais ──
    final polylines = <Polyline>[];
    if (useOfflineVector || _tacticalDarkMode) {
      final gridColor =
          Colors.cyanAccent.withOpacity(useOfflineVector ? 0.16 : 0.08);
      for (var d = -500.0; d <= 500.0; d += 100.0) {
        polylines.add(Polyline(
          points: [
            FlightMap.metersToLatLng(d, -500.0, activeMap.center),
            FlightMap.metersToLatLng(d, 500.0, activeMap.center),
          ],
          color: gridColor,
          strokeWidth: d == 0.0 ? 1.2 : 0.7,
        ));
        polylines.add(Polyline(
          points: [
            FlightMap.metersToLatLng(-500.0, d, activeMap.center),
            FlightMap.metersToLatLng(500.0, d, activeMap.center),
          ],
          color: gridColor,
          strokeWidth: d == 0.0 ? 1.2 : 0.7,
        ));
      }
    }

    // Cone de visão frontal (28m à frente, ±26°)
    final yawRad = curYaw * pi / 180.0;
    const coneRange = 28.0;
    const halfFov = 26.0 * pi / 180.0;
    final leftCone = FlightMap.metersToLatLng(
      curX + sin(yawRad - halfFov) * coneRange,
      curY + cos(yawRad - halfFov) * coneRange,
      activeMap.center,
    );
    final rightCone = FlightMap.metersToLatLng(
      curX + sin(yawRad + halfFov) * coneRange,
      curY + cos(yawRad + halfFov) * coneRange,
      activeMap.center,
    );
    polylines.add(Polyline(
      points: [leftCone, dronePosition, rightCone],
      color: Colors.cyanAccent.withOpacity(0.55),
      strokeWidth: 1.4,
    ));

    // Rastro recente de voo
    final trail = ctrl?.flightTrail ?? const <(double, double)>[];
    if (trail.length >= 2) {
      polylines.add(Polyline(
        points: [
          ...trail.map(
              (p) => FlightMap.metersToLatLng(p.$1, p.$2, activeMap.center)),
          dronePosition,
        ],
        color: Colors.cyanAccent.withOpacity(0.65),
        strokeWidth: 2.0,
      ));
    }

    // Portais e rota do circuito (Corrida / Time Attack)
    final raceCourse =
        (ctrl != null && ctrl.isRaceMode) ? ctrl.raceCourse : null;
    final gateCircles = <CircleMarker>[];
    final gateMarkers = <Marker>[];
    if (raceCourse != null && raceCourse.gates.isNotEmpty) {
      final activeIndex = ctrl!.raceGateIndex;
      final nextIndex = (activeIndex + 1) % raceCourse.gates.length;

      polylines.add(_raceRouteFor(raceCourse, activeMap));

      final activeGate = raceCourse.gates[activeIndex];
      final activeGateLatLng = FlightMap.metersToLatLng(
          activeGate.x, activeGate.y, activeMap.center);
      polylines.add(Polyline(
        points: [dronePosition, activeGateLatLng],
        color: Colors.amberAccent,
        strokeWidth: 2.2,
        isDotted: true,
      ));

      for (var i = 0; i < raceCourse.gates.length; i++) {
        final g = raceCourse.gates[i];
        final isActive = i == activeIndex;
        final isNext = i == nextIndex;
        final gateColor = isActive
            ? Colors.cyanAccent
            : (isNext ? Colors.greenAccent : Colors.white54);
        final pos = FlightMap.metersToLatLng(g.x, g.y, activeMap.center);

        gateCircles.add(CircleMarker(
          point: pos,
          radius: isActive ? g.radius * 1.4 : g.radius,
          useRadiusInMeter: true,
          color: gateColor.withOpacity(isActive ? 0.35 : 0.14),
          borderColor: gateColor,
          borderStrokeWidth: isActive ? 2.2 : 1.0,
        ));

        if (isActive || isNext || widget.showControls) {
          gateMarkers.add(Marker(
            point: pos,
            width: isActive ? 22 : 16,
            height: isActive ? 22 : 16,
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isActive
                    ? Colors.cyanAccent
                    : (isNext ? Colors.greenAccent : Colors.black87),
                border: Border.all(
                  color: Colors.black,
                  width: 1.2,
                ),
              ),
              child: Text(
                '${i + 1}',
                style: TextStyle(
                  color: (isActive || isNext) ? Colors.black : Colors.white,
                  fontSize: isActive ? 10 : 8,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ));
        }
      }
    }

    // Checkpoints e rota de missão (Modo Missões & Trabalho Aéreo)
    final activeMission =
        (ctrl != null && ctrl.isMissionMode) ? ctrl.activeMission : null;
    final missionManager =
        (ctrl != null && ctrl.isMissionMode) ? ctrl.missionManager : null;
    final missionAssessment =
        activeMission != null ? ctrl?.activeMissionAssessment : null;
    final outOfRangeCheckpoints =
        missionAssessment?.outOfRangeCheckpointIndices.toSet() ?? const <int>{};
    final missionCircles = <CircleMarker>[];
    final missionMarkers = <Marker>[];
    if (activeMission != null && activeMission.checkpoints.isNotEmpty) {
      final activeIndex = missionManager?.currentCheckpointIndex ?? 0;
      final missionRoute = _missionRouteFor(activeMission, activeMap);
      if (missionRoute != null) {
        polylines.add(missionRoute);
      }
      if (activeIndex < activeMission.checkpoints.length) {
        final activeCp = activeMission.checkpoints[activeIndex];
        polylines.add(Polyline(
          points: [
            dronePosition,
            FlightMap.metersToLatLng(activeCp.x, activeCp.y, activeMap.center),
          ],
          color: Colors.amberAccent,
          strokeWidth: 2.2,
          isDotted: true,
        ));
      }
      for (var i = 0; i < activeMission.checkpoints.length; i++) {
        final cp = activeMission.checkpoints[i];
        final isActive = i == activeIndex;
        final isDone = i < activeIndex;
        final isOutOfRange = outOfRangeCheckpoints.contains(i);
        final action = cp.effectiveAction;

        late Color cpColor;
        late String markerLabel;
        switch (action) {
          case CheckpointAction.pickupCargo:
            cpColor = Colors.amberAccent;
            markerLabel = 'A';
            break;
          case CheckpointAction.dropoffCargo:
            cpColor = Colors.greenAccent;
            markerLabel = 'B';
            break;
          case CheckpointAction.filmSubject:
            cpColor = isActive ? Colors.pinkAccent : Colors.cyanAccent;
            markerLabel = 'REC';
            break;
          default:
            cpColor = cp.requireLanding
                ? Colors.greenAccent
                : (isActive
                    ? Colors.amberAccent
                    : (isDone ? Colors.white38 : Colors.tealAccent));
            markerLabel = cp.requireLanding ? 'P' : 'W${i + 1}';
        }
        if (isOutOfRange) cpColor = Colors.redAccent;

        final pos = FlightMap.metersToLatLng(cp.x, cp.y, activeMap.center);
        missionCircles.add(CircleMarker(
          point: pos,
          radius: isActive ? cp.captureRadius * 1.25 : cp.captureRadius,
          useRadiusInMeter: true,
          color: cpColor.withOpacity(isActive ? 0.30 : 0.12),
          borderColor: cpColor,
          borderStrokeWidth: isActive || isOutOfRange ? 2.2 : 1.0,
        ));
        final isFilm = action == CheckpointAction.filmSubject;
        final markerExtent =
            isFilm ? (isActive ? 32.0 : 26.0) : (isActive ? 26.0 : 20.0);
        missionMarkers.add(Marker(
          point: pos,
          width: markerExtent,
          height: markerExtent,
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: (isActive || isOutOfRange) ? cpColor : Colors.black87,
              border: Border.all(
                color: isActive ? Colors.black : cpColor,
                width: 1.2,
              ),
            ),
            child: Text(
              markerLabel,
              style: TextStyle(
                color: (isActive || isOutOfRange) ? Colors.black : cpColor,
                fontSize:
                    isFilm ? (isActive ? 7.5 : 6.5) : (isActive ? 9 : 7.5),
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ));
      }
    }

    final ghost = ctrl?.currentGhostFrame;

    final Widget mapContent = Stack(
      children: [
        // ── Camada FlutterMap com Tiles Reais + Radar Tático 3D / Fallback Vetorial ──
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: activeMap.center,
            initialZoom: widget.showControls
                ? widget.initialZoom
                : max(widget.initialZoom, 16.8),
            initialRotation: mapRotationDeg,
            backgroundColor: backdropColor,
            cameraConstraint: CameraConstraint.containCenter(
              bounds: activeMap.bounds,
            ),
            interactionOptions: InteractionOptions(
              flags: widget.showControls
                  ? InteractiveFlag.all
                  : InteractiveFlag.none,
            ),
          ),
          children: [
            // 1. Provedor de Tiles Reais (Satélite Esri / Ruas OpenStreetMap)
            TileLayer(
              urlTemplate: _isSatellite
                  ? 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}'
                  : 'https://tile.openstreetmap.org/{z}/{y}/{x}.png',
              userAgentPackageName: 'com.dronesim.drone_simulator',
              errorTileCallback: (_, __, ___) {
                if (!_tileErrorDetected && mounted) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && !_tileErrorDetected) {
                      setState(() => _tileErrorDetected = true);
                    }
                  });
                }
              },
            ),

            // Fundo vetorial sólido (quando offline/forçado) ou máscara tática escura
            if (useOfflineVector)
              IgnorePointer(
                child: Container(color: backdropColor),
              )
            else if (_tacticalDarkMode)
              IgnorePointer(
                child: Container(color: const Color(0xD808111B)),
              ),

            // 2. Polígonos do cenário e obstáculos retangulares (coloridos por altitude)
            PolygonLayer(polygons: polygons),

            // 3. Círculos Geofence (500m), No-Fly Zones, obstáculos cilíndricos e portais
            CircleLayer(
              circles: [
                if (useOfflineVector || _tacticalDarkMode) ...[
                  CircleMarker(
                    point: activeMap.center,
                    radius: 100.0,
                    useRadiusInMeter: true,
                    color: Colors.transparent,
                    borderColor: Colors.cyanAccent.withOpacity(0.18),
                    borderStrokeWidth: 0.9,
                  ),
                  CircleMarker(
                    point: activeMap.center,
                    radius: 250.0,
                    useRadiusInMeter: true,
                    color: Colors.transparent,
                    borderColor: Colors.cyanAccent.withOpacity(0.20),
                    borderStrokeWidth: 0.9,
                  ),
                ],
                CircleMarker(
                  point: activeMap.center,
                  radius: activeMap.radiusMeters,
                  useRadiusInMeter: true,
                  color: isGeofenceWarning
                      ? Colors.red.withOpacity(0.08)
                      : Colors.cyan.withOpacity(0.04),
                  borderColor: isGeofenceWarning
                      ? Colors.redAccent
                      : Colors.cyanAccent.withOpacity(0.75),
                  borderStrokeWidth: 2.0,
                ),
                CircleMarker(
                  point: activeMap.center,
                  radius: activeMap.warningRadiusMeters,
                  useRadiusInMeter: true,
                  color: Colors.transparent,
                  borderColor: Colors.amberAccent.withOpacity(0.35),
                  borderStrokeWidth: 1.2,
                ),
                ..._nfzCirclesFor(activeMap),
                ...obstacleCircles,
                ...gateCircles,
                ...missionCircles,
                CircleMarker(
                  point: activeMap.homePosition,
                  radius: 14.0,
                  useRadiusInMeter: true,
                  color: Colors.blue.withOpacity(0.18),
                  borderColor: Colors.blueAccent.withOpacity(0.85),
                  borderStrokeWidth: 1.5,
                ),
                if (ctrl != null && ctrl.radioMaxRangeM > 0.0)
                  CircleMarker(
                    point: activeMap.homePosition,
                    radius: ctrl.radioMaxRangeM,
                    useRadiusInMeter: true,
                    color: Colors.amberAccent.withOpacity(0.045),
                    borderColor: Colors.amberAccent.withOpacity(0.55),
                    borderStrokeWidth: 1.4,
                  ),
              ],
            ),

            // 4. Cone de visão, rastro de voo e linha até próximo portal
            PolylineLayer(polylines: polylines),

            // 5. Marcadores de Home, NFZs, Portais, Ghost e Drone
            MarkerLayer(
              markers: [
                Marker(
                  point: activeMap.homePosition,
                  width: widget.showControls ? 28 : 20,
                  height: widget.showControls ? 28 : 20,
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.blue.shade700,
                      border: Border.all(color: Colors.white, width: 1.5),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.5),
                          blurRadius: 4,
                        ),
                      ],
                    ),
                    child: Center(
                      child: Text(
                        'H',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: widget.showControls ? 13 : 10,
                        ),
                      ),
                    ),
                  ),
                ),
                if (widget.showControls) ..._nfzMarkersFor(activeMap),
                ...gateMarkers,
                ...missionMarkers,
                if (ghost != null)
                  Marker(
                    point: FlightMap.metersToLatLng(
                        ghost.x, ghost.y, activeMap.center),
                    width: 16,
                    height: 16,
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.cyanAccent.withOpacity(0.45),
                        border: Border.all(color: Colors.white70, width: 1),
                      ),
                    ),
                  ),
                Marker(
                  point: dronePosition,
                  width: widget.showControls ? 48 : 36,
                  height: widget.showControls ? 48 : 36,
                  child: Transform.rotate(
                    angle: (curYaw + mapRotationDeg) * pi / 180.0,
                    child: CustomPaint(
                      size: Size(widget.showControls ? 48 : 36,
                          widget.showControls ? 48 : 36),
                      painter: _MiniMapDronePainter(altitude: curZ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),

        if (widget.showControls && useOfflineVector)
          Positioned(
            top: 75,
            left: 12,
            child: Container(
              key: const Key('badge_offline_vector'),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.78),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.cyanAccent.withOpacity(0.65)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.grid_on, color: Colors.cyanAccent, size: 12),
                  SizedBox(width: 4),
                  Text(
                    'VETORIAL OFFLINE',
                    style: TextStyle(
                      color: Colors.cyanAccent,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                    ),
                  ),
                ],
              ),
            ),
          ),

        // ── Controles Flutuantes do Mapa (quando em tela cheia) ──
        if (widget.showControls)
          Positioned(
            right: 12,
            top: 75,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.75),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white24),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: Icon(
                      _isSatellite ? Icons.satellite_alt : Icons.map,
                      color: Colors.cyanAccent,
                      size: 19,
                    ),
                    tooltip: _isSatellite
                        ? 'Mudar para Mapa de Ruas'
                        : 'Mudar para Satélite',
                    onPressed: () {
                      setState(() {
                        _isSatellite = !_isSatellite;
                      });
                      widget.controller?.setSatellite(_isSatellite);
                    },
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 34, minHeight: 32),
                  ),
                  IconButton(
                    key: const Key('btn_toggle_offline_vector'),
                    icon: Icon(
                      useOfflineVector ? Icons.grid_on : Icons.grid_off,
                      color:
                          useOfflineVector ? Colors.cyanAccent : Colors.white60,
                      size: 19,
                    ),
                    tooltip: 'Alternar Mapa Vetorial Offline',
                    onPressed: () {
                      setState(() {
                        _manualOfflineOverride = !useOfflineVector;
                      });
                    },
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 34, minHeight: 32),
                  ),
                  IconButton(
                    icon: Icon(
                      _tacticalDarkMode ? Icons.radar : Icons.layers_clear,
                      color: _tacticalDarkMode
                          ? Colors.cyanAccent
                          : Colors.white60,
                      size: 19,
                    ),
                    tooltip: _tacticalDarkMode
                        ? 'Desativar Radar Escuro'
                        : 'Ativar Radar Escuro',
                    onPressed: () {
                      setState(() => _tacticalDarkMode = !_tacticalDarkMode);
                    },
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 34, minHeight: 32),
                  ),
                  IconButton(
                    icon: Icon(
                      _rotateWithDrone ? Icons.explore : Icons.north,
                      color: _rotateWithDrone
                          ? Colors.amberAccent
                          : Colors.white60,
                      size: 19,
                    ),
                    tooltip: _rotateWithDrone
                        ? 'Orientação: Proa para cima'
                        : 'Orientação: Norte fixo',
                    onPressed: () {
                      setState(() {
                        _rotateWithDrone = !_rotateWithDrone;
                        if (!_rotateWithDrone) {
                          try {
                            _mapController.rotate(0.0);
                          } catch (_) {}
                        }
                      });
                    },
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 34, minHeight: 32),
                  ),
                  const Divider(color: Colors.white24, height: 6),
                  IconButton(
                    icon: Icon(
                      _followDrone ? Icons.gps_fixed : Icons.gps_not_fixed,
                      color: _followDrone ? Colors.greenAccent : Colors.white60,
                      size: 19,
                    ),
                    tooltip:
                        _followDrone ? 'Câmera seguindo drone' : 'Seguir drone',
                    onPressed: () {
                      setState(() {
                        _followDrone = !_followDrone;
                        if (_followDrone) {
                          _safeMove(dronePosition, _mapController.camera.zoom,
                              mapRotationDeg);
                        }
                      });
                    },
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 34, minHeight: 32),
                  ),
                  const Divider(color: Colors.white24, height: 6),
                  IconButton(
                    icon: const Icon(Icons.add, color: Colors.white, size: 19),
                    tooltip: 'Aproximar',
                    onPressed: () {
                      _safeMove(
                        _mapController.camera.center,
                        (_mapController.camera.zoom + 0.5).clamp(12.0, 19.0),
                        mapRotationDeg,
                      );
                    },
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 34, minHeight: 32),
                  ),
                  IconButton(
                    icon:
                        const Icon(Icons.remove, color: Colors.white, size: 19),
                    tooltip: 'Afastar',
                    onPressed: () {
                      _safeMove(
                        _mapController.camera.center,
                        (_mapController.camera.zoom - 0.5).clamp(12.0, 19.0),
                        mapRotationDeg,
                      );
                    },
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 34, minHeight: 32),
                  ),
                ],
              ),
            ),
          ),
      ],
    );

    if (widget.width != null ||
        widget.height != null ||
        widget.borderRadius != null) {
      return ClipRRect(
        borderRadius: widget.borderRadius ?? BorderRadius.zero,
        child: SizedBox(
          width: widget.width,
          height: widget.height,
          child: mapContent,
        ),
      );
    }

    return SizedBox.expand(child: mapContent);
  }
}

/// Desenha o ícone do quadricóptero com braços em X, motores e luzes de navegação
class _MiniMapDronePainter extends CustomPainter {
  final double altitude;

  _MiniMapDronePainter({this.altitude = 0.0});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final armLength = size.width * 0.35;

    if (altitude > 0.5) {
      final shadowOffset = Offset(2 + (altitude / 10).clamp(0.0, 6.0),
          3 + (altitude / 10).clamp(0.0, 6.0));
      final shadowPaint = Paint()
        ..color = Colors.black.withOpacity(0.4)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.0);
      canvas.drawCircle(center + shadowOffset, 10, shadowPaint);
    }

    final armPaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(center + Offset(-armLength, -armLength),
        center + Offset(armLength, armLength), armPaint);
    canvas.drawLine(center + Offset(armLength, -armLength),
        center + Offset(-armLength, armLength), armPaint);

    const motorRadius = 3.6;
    final frontLedPaint = Paint()..color = Colors.redAccent;
    final backLedPaint = Paint()..color = Colors.greenAccent;

    canvas.drawCircle(
        center + Offset(-armLength, -armLength), motorRadius, frontLedPaint);
    canvas.drawCircle(
        center + Offset(armLength, -armLength), motorRadius, frontLedPaint);
    canvas.drawCircle(
        center + Offset(-armLength, armLength), motorRadius, backLedPaint);
    canvas.drawCircle(
        center + Offset(armLength, armLength), motorRadius, backLedPaint);

    final bodyPaint = Paint()..color = Colors.cyanAccent;
    canvas.drawCircle(center, 5.5, bodyPaint);

    final bodyBorder = Paint()
      ..color = const Color(0xFF003844)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawCircle(center, 5.5, bodyBorder);

    final arrowPaint = Paint()
      ..color = Colors.yellowAccent
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(center, center + Offset(0, -armLength - 4), arrowPaint);
  }

  @override
  bool shouldRepaint(covariant _MiniMapDronePainter oldDelegate) {
    return oldDelegate.altitude != altitude;
  }
}

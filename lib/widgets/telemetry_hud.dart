import 'dart:math';
import 'package:flutter/material.dart';
import 'package:drone_simulator/simulation/simulator_controller.dart';
import 'package:drone_simulator/widgets/map_settings_modal.dart';

/// Posição dos botões de ação do HUD
enum HudActionsPlacement {
  top,
  side,
  none,
}

/// Widget de barra superior de telemetria e controle de voo.
///
/// Exibe:
/// - Altitude (z)
/// - Velocidade
/// - Distância do Home (0,0)
/// - Bateria (%)
/// - Banners de alerta vermelho quando [isGeofenceWarning] ou [isNoFlyWarning] estão ativos.
/// - Botões de ação rápida: Decolar, Pousar, RTH e Reset.
///
/// Pode ser utilizado de forma puramente declarativa com valores primitivos
/// e callbacks, ou integrado diretamente a um [SimulatorController].
class TelemetryHud extends StatelessWidget {
  final double altitude;
  final double speed;
  final double distanceToHome;
  final double battery;
  final bool isGeofenceWarning;
  final bool isNoFlyWarning;
  final String? warningMessage;

  final VoidCallback? onTakeoff;
  final VoidCallback? onLand;
  final VoidCallback? onRth;
  final VoidCallback? onReset;
  final VoidCallback? onToggleCameraMode;
  final VoidCallback? onOpenHomeMenu;

  final CameraViewMode cameraMode;
  final SimulatorController? controller;
  final HudActionsPlacement actionsPlacement;
  final bool isGamepadConnected;

  const TelemetryHud({
    super.key,
    this.altitude = 0.0,
    this.speed = 0.0,
    this.distanceToHome = 0.0,
    this.battery = 100.0,
    this.isGeofenceWarning = false,
    this.isNoFlyWarning = false,
    this.warningMessage,
    this.onTakeoff,
    this.onLand,
    this.onRth,
    this.onReset,
    this.onToggleCameraMode,
    this.onOpenHomeMenu,
    this.cameraMode = CameraViewMode.fpv,
    this.controller,
    this.actionsPlacement = HudActionsPlacement.top,
    this.isGamepadConnected = false,
  });

  @override
  Widget build(BuildContext context) {
    if (controller != null) {
      return AnimatedBuilder(
        animation: controller!,
        builder: (context, _) {
          final c = controller!;
          final dist = sqrt(c.x * c.x + c.y * c.y);
          final spd = c.speedKmh;
          final geofenceWarn =
              dist >= c.activeMap.warningRadiusMeters || c.isGeofenceWarning;
          final noFlyWarn = c.inNoFlyZone || c.physics.state.inNoFlyZone;

          return _buildHudContent(
            context: context,
            curAlt: c.z,
            curSpeed: spd,
            curDist: dist,
            curBattery: c.battery,
            curBatteryVoltageV: c.batteryVoltageV,
            curCameraMode: c.cameraMode,
            curGeofenceWarn: isGeofenceWarning || geofenceWarn,
            curNoFlyWarn: isNoFlyWarning || noFlyWarn,
            flightModeLabel: c.flightModeLabel,
            onCycleFlightMode: c.cycleFlightMode,
            showVrs: c.inVortexRingState,
            windSpeedMps: c.windSpeedMps,
            windDirectionDeg: c.windDirectionDeg,
            takeoffCb: onTakeoff ?? (c.isLanded ? c.armAndTakeoff : null),
            landCb: onLand ?? (!c.isLanded ? c.land : null),
            rthCb: onRth ?? (!c.isLanded ? c.triggerRTH : null),
            resetCb: onReset ?? c.reset,
            toggleCameraCb: onToggleCameraMode ?? c.toggleCameraMode,
          );
        },
      );
    }

    return _buildHudContent(
      context: context,
      curAlt: altitude,
      curSpeed: speed,
      curDist: distanceToHome,
      curBattery: battery,
      curCameraMode: cameraMode,
      curGeofenceWarn: isGeofenceWarning,
      curNoFlyWarn: isNoFlyWarning,
      takeoffCb: onTakeoff,
      landCb: onLand,
      rthCb: onRth,
      resetCb: onReset,
      toggleCameraCb: onToggleCameraMode,
    );
  }

  Widget _buildHudContent({
    required BuildContext context,
    required double curAlt,
    required double curSpeed,
    required double curDist,
    required double curBattery,
    double? curBatteryVoltageV,
    required CameraViewMode curCameraMode,
    required bool curGeofenceWarn,
    required bool curNoFlyWarn,
    String? flightModeLabel,
    VoidCallback? onCycleFlightMode,
    bool showVrs = false,
    double? windSpeedMps,
    double windDirectionDeg = 0.0,
    required VoidCallback? takeoffCb,
    required VoidCallback? landCb,
    required VoidCallback? rthCb,
    required VoidCallback? resetCb,
    required VoidCallback? toggleCameraCb,
  }) {
    return SafeArea(
      bottom: false,
      child: RepaintBoundary(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Barra Superior de Telemetria ──
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 10),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.85),
                borderRadius:
                    const BorderRadius.vertical(bottom: Radius.circular(12)),
                border: Border.all(
                  color: (curGeofenceWarn || curNoFlyWarn)
                      ? Colors.redAccent
                      : Colors.cyanAccent.withOpacity(0.3),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.5),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: SizedBox(
                width: double.infinity,
                // A barra inteira cabe na largura do landscape: se a tela for
                // muito estreita, o conteúdo reduz de escala em vez de cortar.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.center,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Grupo de Telemetria (linha única)
                      Wrap(
                        spacing: 6,
                        children: [
                          _buildPill(
                            icon: Icons.height,
                            label: 'ALTITUDE',
                            value: '${curAlt.toStringAsFixed(1)} m',
                            valueColor: Colors.cyanAccent,
                          ),
                          _buildPill(
                            icon: Icons.speed,
                            label: 'VELOCIDADE',
                            value: '${curSpeed.toStringAsFixed(1)} km/h',
                            valueColor: Colors.white,
                          ),
                          _buildPill(
                            icon: Icons.home_outlined,
                            label: 'BASE',
                            value: '${curDist.toStringAsFixed(0)} m',
                            valueColor: Colors.white,
                          ),
                          if (windSpeedMps != null)
                            _buildWindPill(windSpeedMps, windDirectionDeg),
                          _buildBatteryPill(
                            curBattery,
                            voltageV: curBatteryVoltageV,
                          ),
                          if (isGamepadConnected) _buildGamepadBadge(),
                        ],
                      ),

                      const SizedBox(width: 14),

                      // Grupo de Modo de Câmera e Ações de Voo (topo)
                      if (actionsPlacement == HudActionsPlacement.top)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (controller != null) ...[
                              _buildPauseButton(controller!),
                              const SizedBox(width: 6),
                            ],
                            if (onOpenHomeMenu != null) ...[
                              _buildMenuButton(onOpenHomeMenu!),
                              const SizedBox(width: 6),
                            ],
                            if (controller != null) ...[
                              _buildSimModeButton(
                                mode: controller!.simulatorMode,
                                onTap: controller!.toggleSimulatorMode,
                              ),
                              const SizedBox(width: 6),
                            ],
                            if (flightModeLabel != null) ...[
                              _buildFlightModeButton(
                                label: flightModeLabel,
                                onTap: onCycleFlightMode,
                              ),
                              const SizedBox(width: 6),
                            ],
                            if (showVrs) ...[
                              _buildVrsBadge(),
                              const SizedBox(width: 6),
                            ],
                            _buildCameraModeButton(
                              cameraMode: curCameraMode,
                              onToggle: toggleCameraCb,
                            ),
                            const SizedBox(width: 6),
                            _buildMapSettingsButton(context),
                            const SizedBox(width: 6),
                            FlightActionButtons(
                              onTakeoff: takeoffCb,
                              onLand: landCb,
                              onRth: rthCb,
                              onReset: resetCb,
                              orientation: Axis.horizontal,
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),

            // ── Banners de Alerta Vermelho ──
            if (curNoFlyWarn)
              _buildWarningBanner(
                key: const Key('banner_nofly'),
                icon: Icons.block,
                message: warningMessage ??
                    'ALERTA: ZONA DE EXCLUSÃO AÉREA (PROIBIDA)!',
              ),
            if (curGeofenceWarn)
              _buildWarningBanner(
                key: const Key('banner_geofence'),
                icon: Icons.warning_amber_rounded,
                message: warningMessage ??
                    'ALERTA: LIMITE MÁXIMO DE CERCA VIRTUAL (500M) PRÓXIMO!',
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPauseButton(SimulatorController c) {
    final isPaused = c.isPaused;
    final color = isPaused ? Colors.amberAccent : Colors.white70;
    return Semantics(
      label: isPaused ? 'Retomar voo' : 'Pausar voo',
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const Key('btn_pause_flight'),
        onTap: c.togglePause,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: isPaused
                ? Colors.amberAccent.withOpacity(0.18)
                : Colors.white10,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isPaused ? Colors.amberAccent : Colors.white24,
              width: 1.0,
            ),
          ),
          child: Icon(
            isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
            size: 16,
            color: color,
          ),
          ),
        ),
      ),
    );
  }

  Widget _buildGamepadBadge() {
    return Container(
      key: const Key('badge_gamepad_connected'),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.greenAccent.withOpacity(0.16),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.greenAccent.withOpacity(0.6)),
      ),
      child: const Icon(
        Icons.sports_esports,
        size: 15,
        color: Colors.greenAccent,
      ),
    );
  }

  Widget _buildMenuButton(VoidCallback onTap) {
    const color = Colors.white70;
    return Semantics(
      label: 'Abrir menu inicial',
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const Key('btn_open_home_menu'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white10,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.white24, width: 1.0),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.home, size: 14, color: color),
              SizedBox(width: 4),
              Text(
                'Menu',
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          ),
        ),
      ),
    );
  }

  Widget _buildWindPill(double windSpeedMps, double windDirectionDeg) {
    final kmh = windSpeedMps * 3.6;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Transform.rotate(
            angle: windDirectionDeg * pi / 180.0,
            child: const Icon(Icons.navigation,
                color: Colors.lightBlueAccent, size: 14),
          ),
          const SizedBox(width: 5),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'VENTO',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 8,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
              Text(
                '${kmh.toStringAsFixed(0)} km/h',
                style: const TextStyle(
                  color: Colors.lightBlueAccent,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSimModeButton({
    required SimulatorMode mode,
    VoidCallback? onTap,
  }) {
    final (label, icon, color) = switch (mode) {
      SimulatorMode.freeFlight => (
          'VOO LIVRE',
          Icons.flight,
          Colors.lightGreenAccent
        ),
      SimulatorMode.gateRace => (
          'MODO JOGO',
          Icons.flag,
          Colors.lightGreenAccent
        ),
      SimulatorMode.timeAttack => (
          'CONTRA O TEMPO',
          Icons.timer,
          Colors.orangeAccent
        ),
      SimulatorMode.freestyle => (
          'ESTILO LIVRE',
          Icons.cyclone,
          Colors.purpleAccent
        ),
      SimulatorMode.missions => (
          'MISSÕES',
          Icons.assignment_turned_in,
          Colors.tealAccent
        ),
      SimulatorMode.training => (
          'TREINO',
          Icons.school,
          Colors.lightBlueAccent
        ),
    };
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: const Key('btn_sim_mode'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: color.withOpacity(0.16),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withOpacity(0.6), width: 1.0),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFlightModeButton({required String label, VoidCallback? onTap}) {
    const color = Colors.amberAccent;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: const Key('btn_flight_mode'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: color.withOpacity(0.16),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withOpacity(0.55), width: 1.0),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.tune, size: 14, color: color),
              const SizedBox(width: 5),
              Text(
                label,
                style: const TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVrsBadge() {
    return Container(
      key: const Key('badge_vrs'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.deepOrange.withOpacity(0.25),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.deepOrangeAccent, width: 1.0),
      ),
      child: const Text(
        'VRS',
        style: TextStyle(
          color: Colors.deepOrangeAccent,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildCameraModeButton({
    required CameraViewMode cameraMode,
    required VoidCallback? onToggle,
  }) {
    final (label, icon) = switch (cameraMode) {
      CameraViewMode.fpv => ('1ª Pessoa (FPV)', Icons.videocam),
      CameraViewMode.thirdPerson => ('3ª Pessoa', Icons.accessibility_new),
      CameraViewMode.orbit => ('Órbita', Icons.threesixty),
    };
    final isEnabled = onToggle != null;
    const color = Colors.cyanAccent;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: const Key('btn_camera_mode'),
        onTap: onToggle,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: isEnabled ? color.withOpacity(0.18) : Colors.white10,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isEnabled ? color.withOpacity(0.6) : Colors.white24,
              width: 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color: isEnabled ? color : Colors.white38,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  color: isEnabled ? color : Colors.white38,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMapSettingsButton(BuildContext context) {
    if (controller == null) return const SizedBox.shrink();

    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: const Key('btn_map_settings'),
        onTap: () => MapSettingsModal.show(context, controller!),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.cyanAccent.withOpacity(0.18),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: Colors.cyanAccent.withOpacity(0.6),
              width: 1.0,
            ),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.layers,
                size: 14,
                color: Colors.cyanAccent,
              ),
              SizedBox(width: 4),
              Text(
                'Camadas',
                style: TextStyle(
                  color: Colors.cyanAccent,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPill({
    required IconData icon,
    required String label,
    required String value,
    required Color valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.cyanAccent, size: 16),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 8,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
              Text(
                value,
                style: TextStyle(
                  color: valueColor,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBatteryPill(double battery, {double? voltageV}) {
    final isLow = battery <= 20;
    Color color;
    IconData icon;
    if (battery > 50) {
      color = Colors.greenAccent;
      icon = Icons.battery_full;
    } else if (battery > 20) {
      color = Colors.amberAccent;
      icon = Icons.battery_4_bar;
    } else {
      color = Colors.redAccent;
      icon = Icons.battery_alert;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isLow
            ? Colors.red.shade900.withOpacity(0.55)
            : const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isLow ? Colors.redAccent : color.withOpacity(0.4),
          width: isLow ? 1.4 : 1.0,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'BATERIA',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 8,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${battery.toStringAsFixed(0)}%',
                    style: TextStyle(
                      color: color,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (voltageV != null) ...[
                    const SizedBox(width: 4),
                    Text(
                      '${voltageV.toStringAsFixed(1)}V',
                      style: TextStyle(
                        color: isLow ? Colors.redAccent : Colors.white60,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWarningBanner({
    required Key key,
    required IconData icon,
    required String message,
  }) {
    return Container(
      key: key,
      margin: const EdgeInsets.only(top: 4, left: 12, right: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.red.shade900.withOpacity(0.92),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.redAccent, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.red.withOpacity(0.4),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: Colors.white, size: 18),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 12,
                letterSpacing: 0.6,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Painel de botões de comando de voo (Decolar, Pousar, RTH e Reset).
///
/// Pode ser disposto horizontalmente (no topo) ou verticalmente (na lateral).
class FlightActionButtons extends StatelessWidget {
  final VoidCallback? onTakeoff;
  final VoidCallback? onLand;
  final VoidCallback? onRth;
  final VoidCallback? onReset;
  final Axis orientation;

  const FlightActionButtons({
    super.key,
    this.onTakeoff,
    this.onLand,
    this.onRth,
    this.onReset,
    this.orientation = Axis.horizontal,
  });

  @override
  Widget build(BuildContext context) {
    final buttons = [
      _buildButton(
        key: const Key('btn_takeoff'),
        icon: Icons.flight_takeoff,
        label: 'Decolar',
        color: Colors.greenAccent,
        onPressed: onTakeoff,
      ),
      _buildButton(
        key: const Key('btn_land'),
        icon: Icons.flight_land,
        label: 'Pousar',
        color: Colors.amberAccent,
        onPressed: onLand,
      ),
      _buildButton(
        key: const Key('btn_rth'),
        icon: Icons.home_work_outlined,
        label: 'RTH',
        color: Colors.cyanAccent,
        onPressed: onRth,
      ),
      _buildButton(
        key: const Key('btn_reset'),
        icon: Icons.refresh,
        label: 'Reiniciar',
        color: Colors.redAccent,
        onPressed: onReset,
      ),
    ];

    if (orientation == Axis.vertical) {
      return Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: Colors.black87,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: buttons
              .map((b) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: b,
                  ))
              .toList(),
        ),
      );
    }

    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: buttons,
    );
  }

  Widget _buildButton({
    required Key key,
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback? onPressed,
  }) {
    final isEnabled = onPressed != null;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: key,
        onTap: onPressed,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: isEnabled ? color.withOpacity(0.18) : Colors.white10,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isEnabled ? color.withOpacity(0.6) : Colors.white24,
              width: 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color: isEnabled ? color : Colors.white38,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  color: isEnabled ? color : Colors.white38,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

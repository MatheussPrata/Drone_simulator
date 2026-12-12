import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:drone_simulator/models/radio.dart';
import 'package:drone_simulator/services/records_repository.dart';
import 'package:drone_simulator/simulation/freestyle_manager.dart';
import 'package:drone_simulator/simulation/race_manager.dart';
import 'package:drone_simulator/simulation/simulator_controller.dart';
import 'package:drone_simulator/widgets/blackbox_chart_widget.dart';

/// HUD do Modo Jogo (Corrida, Time Attack, Freestyle, Missões) + cards de queda, vitória e replay.
class GameHudOverlay extends StatefulWidget {
  final SimulatorController controller;
  final VoidCallback? onOpenHomeMenu;

  const GameHudOverlay({
    super.key,
    required this.controller,
    this.onOpenHomeMenu,
  });

  static String formatTime(double seconds) {
    final total = seconds.clamp(0.0, 5999.9);
    final minutes = total ~/ 60;
    final rest = total - minutes * 60;
    return '${minutes.toString().padLeft(2, '0')}:'
        '${rest.toStringAsFixed(1).padLeft(4, '0')}';
  }

  @override
  State<GameHudOverlay> createState() => _GameHudOverlayState();
}

class _GameHudOverlayState extends State<GameHudOverlay> {
  bool _showBlackbox = false;

  SimulatorController get controller => widget.controller;
  VoidCallback? get onOpenHomeMenu => widget.onOpenHomeMenu;
  static String formatTime(double seconds) =>
      GameHudOverlay.formatTime(seconds);

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final isRace = controller.isRaceMode;
        final isFreestyle = controller.isFreestyle;
        final isMission = controller.isMissionMode;
        final raceManager = controller.raceManager;
        final raceStatus = controller.raceStatus;
        final isCountdown = isRace && (raceManager?.isCountdown ?? false);
        final freestyle = controller.freestyleManager;
        final mission = controller.missionManager;
        final replaying = controller.isReplaying;
        final crashed = !replaying && controller.isCrashed;
        final missionFailed =
            !replaying && !crashed && isMission && (mission?.isFailed ?? false);
        final finished = !replaying &&
            ((isRace && raceStatus == RaceStatus.finished) ||
                (isFreestyle && (freestyle?.isFinished ?? false)) ||
                (isMission && (mission?.isCompleted ?? false)));

        final penaltySeconds = raceManager?.penaltySeconds ?? 0.0;
        final hasTopAlertBadges = controller.isGpsLost ||
            controller.isCriticalBatteryFailsafe ||
            (isRace && penaltySeconds > 0.0);
        final hasRadioActions =
            controller.hasRadioCapability(RadioCapability.flip360) ||
                controller.hasRadioCapability(RadioCapability.barrelRoll) ||
                controller.hasRadioCapability(RadioCapability.powerFlip) ||
                controller.hasRadioCapability(RadioCapability.dualRates) ||
                controller.hasRadioCapability(RadioCapability.autoHover);
        final showRadioActions = hasRadioActions &&
            !replaying &&
            !crashed &&
            !finished &&
            !controller.isPaused;

        final screenWidth = MediaQuery.sizeOf(context).width;
        final isWideHud = screenWidth >= 740;
        const modePanelTop = 48.0;
        const alertTop = 94.0;

        return SafeArea(
          child: RepaintBoundary(
            child: Stack(
              children: [
                if (replaying)
                  Positioned(
                    top: alertTop,
                    left: 12,
                    right: 12,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 620),
                        child: RepaintBoundary(
                          child: _buildReplayBar(context),
                        ),
                      ),
                    ),
                  ),
                if (hasTopAlertBadges && !replaying)
                  Positioned(
                    top: alertTop,
                    left: 12,
                    right: 12,
                    child: IgnorePointer(
                      child: Center(
                        child: RepaintBoundary(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            alignment: WrapAlignment.center,
                            children: [
                              if (controller.isGpsLost)
                                _statusBadge(
                                  key: const Key('badge_gps_lost'),
                                  icon: Icons.gps_off_rounded,
                                  label: 'SEM GPS · MANUAL',
                                  color: Colors.amberAccent,
                                ),
                              if (controller.isCriticalBatteryFailsafe)
                                _statusBadge(
                                  key: const Key('badge_critical_battery'),
                                  icon: Icons.battery_alert_rounded,
                                  label: 'BATERIA CRÍTICA',
                                  color: Colors.redAccent,
                                ),
                              if (isRace && penaltySeconds > 0.0)
                                _statusBadge(
                                  key: const Key('badge_race_penalty'),
                                  icon: Icons.timer_off_outlined,
                                  label:
                                      '+${penaltySeconds.toStringAsFixed(0)}s',
                                  color: Colors.deepOrangeAccent,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                if ((isRace || isFreestyle) &&
                    !replaying &&
                    !crashed &&
                    !finished)
                  Positioned(
                    top: modePanelTop,
                    left: isWideHud ? null : 14,
                    right: isWideHud ? 72 : null,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: isWideHud ? 310 : 200,
                      ),
                      child: RepaintBoundary(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: isWideHud
                              ? CrossAxisAlignment.end
                              : CrossAxisAlignment.start,
                          children: [
                            if (isRace)
                              IgnorePointer(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: isWideHud
                                      ? Alignment.topRight
                                      : Alignment.topLeft,
                                  child: _buildRacePanel(),
                                ),
                              ),
                            if (isFreestyle && freestyle != null)
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: isWideHud
                                    ? Alignment.topRight
                                    : Alignment.topLeft,
                                child: _buildFreestylePanel(freestyle),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (isMission &&
                    mission != null &&
                    !replaying &&
                    !crashed &&
                    !missionFailed &&
                    !finished)
                  Positioned(
                    top: modePanelTop,
                    left: isWideHud ? null : 14,
                    right: isWideHud ? 72 : null,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: isWideHud ? 340 : 204,
                      ),
                      child: RepaintBoundary(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: isWideHud
                              ? Alignment.topRight
                              : Alignment.topLeft,
                          child: _buildMissionPanel(mission),
                        ),
                      ),
                    ),
                  ),
                if (isCountdown && !replaying && !crashed)
                  Center(
                    child: IgnorePointer(
                      child: RepaintBoundary(
                        child: _buildCountdownOverlay(raceManager!),
                      ),
                    ),
                  ),
                if (crashed)
                  Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: RepaintBoundary(
                        child: _buildCrashCard(context),
                      ),
                    ),
                  ),
                if (missionFailed && mission != null)
                  Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: RepaintBoundary(
                        child: _buildMissionFailedCard(context, mission),
                      ),
                    ),
                  ),
                if (finished)
                  Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: RepaintBoundary(
                        child: _buildFinishCard(context),
                      ),
                    ),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 6,
                  child: IgnorePointer(
                    ignoring: !showRadioActions,
                    child: RepaintBoundary(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildRadioSignalBadge(),
                          if (showRadioActions) ...[
                            const SizedBox(height: 4),
                            _buildRadioActionsBar(),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _statusBadge({
    required Key key,
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      key: key,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.8),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.85)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRadioSignalBadge() {
    final failsafe = controller.isRadioFailsafeActive;
    final weak = controller.isRadioSignalWeak;
    final percent =
        (controller.radioSignalStrength * 100).round().clamp(0, 100);
    final distance = controller.radioDistanceM;
    final range = controller.radioMaxRangeM;
    final color = failsafe
        ? Colors.redAccent
        : (weak ? Colors.amberAccent : Colors.greenAccent);
    final label = failsafe
        ? 'SEGURANÇA RÁDIO'
        : '$percent% · ${distance.toStringAsFixed(0)}/'
            '${range.toStringAsFixed(0)}m';

    return IgnorePointer(
      child: Container(
        key: const Key('hud_radio_signal_badge'),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.74),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withOpacity(0.80)),
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(0.18),
              blurRadius: 8,
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              failsafe
                  ? Icons.wifi_off_rounded
                  : Icons.settings_input_antenna_rounded,
              size: 12,
              color: color,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 9,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRadioActionsBar() {
    final cooldown = controller.autoManeuverCooldownS;
    final active = controller.activeAutoManeuver;
    final buttons = <Widget>[];

    String maneuverLabel(String base, AutoManeuverType type) {
      if (active == type) return '$base ON';
      if (cooldown > 0.0) return '$base ${cooldown.toStringAsFixed(1)}s';
      return base;
    }

    if (controller.hasRadioCapability(RadioCapability.flip360)) {
      buttons.add(
        _radioActionButton(
          key: const Key('btn_radio_flip'),
          icon: Icons.flip_rounded,
          label: maneuverLabel('GIRO', AutoManeuverType.flipForward),
          active: active == AutoManeuverType.flipForward,
          enabled: cooldown <= 0.0 && active == null,
          onTap: () => controller.triggerAutoManeuver(
            AutoManeuverType.flipForward,
          ),
        ),
      );
    }
    if (controller.hasRadioCapability(RadioCapability.barrelRoll)) {
      buttons.add(
        _radioActionButton(
          key: const Key('btn_radio_roll'),
          icon: Icons.threesixty_rounded,
          label: maneuverLabel('ROLAR', AutoManeuverType.barrelRollRight),
          active: active == AutoManeuverType.barrelRollRight,
          enabled: cooldown <= 0.0 && active == null,
          onTap: () => controller.triggerAutoManeuver(
            AutoManeuverType.barrelRollRight,
          ),
        ),
      );
    }
    if (controller.hasRadioCapability(RadioCapability.powerFlip)) {
      buttons.add(
        _radioActionButton(
          key: const Key('btn_radio_power_flip'),
          icon: Icons.bolt_rounded,
          label: maneuverLabel('GIRO+', AutoManeuverType.powerFlip),
          active: active == AutoManeuverType.powerFlip,
          enabled: cooldown <= 0.0 && active == null,
          onTap: () => controller.triggerAutoManeuver(
            AutoManeuverType.powerFlip,
          ),
        ),
      );
    }
    if (controller.hasRadioCapability(RadioCapability.dualRates)) {
      buttons.add(
        _radioActionButton(
          key: const Key('btn_radio_turbo'),
          icon: Icons.speed_rounded,
          label: controller.dualRatesActive ? 'TURBO LIG.' : 'TURBO',
          active: controller.dualRatesActive,
          enabled: true,
          onTap: () => controller.toggleDualRates(),
        ),
      );
    }
    if (controller.hasRadioCapability(RadioCapability.autoHover)) {
      buttons.add(
        _radioActionButton(
          key: const Key('btn_radio_hover'),
          icon: Icons.vertical_align_center_rounded,
          label: controller.autoHoverActive ? 'PAIRAR LIG.' : 'PAIRAR',
          active: controller.autoHoverActive,
          enabled: true,
          onTap: () => controller.toggleAutoHover(),
        ),
      );
    }

    if (buttons.isEmpty) return const SizedBox.shrink();

    final children = <Widget>[];
    for (var i = 0; i < buttons.length; i++) {
      if (i > 0) children.add(const SizedBox(width: 4));
      children.add(buttons[i]);
    }

    return Container(
      key: const Key('hud_radio_actions_bar'),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.62),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.cyanAccent.withOpacity(0.35)),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );
  }

  Widget _radioActionButton({
    required Key key,
    required IconData icon,
    required String label,
    required bool active,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    final color = active
        ? Colors.amberAccent
        : (enabled ? Colors.cyanAccent : Colors.white38);
    return Material(
      key: key,
      color: active
          ? Colors.amberAccent.withOpacity(0.18)
          : Colors.black.withOpacity(0.45),
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: enabled ? onTap : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: active
                  ? Colors.amberAccent
                  : (enabled
                      ? Colors.cyanAccent.withOpacity(0.55)
                      : Colors.white12),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 12, color: color),
              const SizedBox(width: 3),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 8.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCountdownOverlay(RaceManager raceManager) {
    final rem = raceManager.countdownRemaining;
    final step = rem.ceil().clamp(0, 3);
    final label = step <= 0 ? 'GO!' : '$step';
    final isGo = step <= 0;

    Color ledColor(int index) {
      if (isGo) return Colors.greenAccent;
      if (index == 0) return step <= 3 ? Colors.redAccent : Colors.white12;
      if (index == 1) return step <= 2 ? Colors.amberAccent : Colors.white12;
      return step <= 1 ? Colors.greenAccent : Colors.white12;
    }

    return Container(
      key: const Key('race_countdown_overlay'),
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.82),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isGo ? Colors.greenAccent : Colors.amberAccent,
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: (isGo ? Colors.greenAccent : Colors.amberAccent)
                .withOpacity(0.35),
            blurRadius: 18,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(3, (i) {
              final c = ledColor(i);
              return Container(
                width: 16,
                height: 16,
                margin: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: c,
                  shape: BoxShape.circle,
                  boxShadow: c != Colors.white12
                      ? [BoxShadow(color: c.withOpacity(0.7), blurRadius: 8)]
                      : null,
                ),
              );
            }),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              color: isGo ? Colors.greenAccent : Colors.white,
              fontSize: 34,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReplayBar(BuildContext context) {
    final duration = math.max(0.1, controller.replayDurationSeconds);
    final current = controller.replayTimeSeconds.clamp(0.0, duration);
    final (cameraLabel, cameraIcon) = switch (controller.cameraMode) {
      CameraViewMode.fpv => ('FPV', Icons.videocam),
      CameraViewMode.thirdPerson => ('3ªP', Icons.accessibility_new),
      CameraViewMode.orbit => ('ÓRBITA', Icons.threesixty),
    };

    return Container(
      key: const Key('replay_controls_bar'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.84),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.cyanAccent.withOpacity(0.7)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.55),
            blurRadius: 12,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withOpacity(0.22),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Colors.redAccent),
                ),
                child: const Text(
                  'REVER',
                  style: TextStyle(
                    color: Colors.redAccent,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${formatTime(controller.replayTimeSeconds)} / '
                '${formatTime(controller.replayDurationSeconds)}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (controller.replayMarkers.isNotEmpty)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final usable =
                                  math.max(1.0, constraints.maxWidth - 24.0);
                              return Stack(
                                children: [
                                  for (final marker in controller.replayMarkers)
                                    Positioned(
                                      left: 12.0 +
                                          (marker.timeSec / duration)
                                                  .clamp(0.0, 1.0) *
                                              usable -
                                          2.0,
                                      top: 5,
                                      child: Container(
                                        width: 4,
                                        height: 8,
                                        decoration: BoxDecoration(
                                          color: marker.kind == 'trick'
                                              ? Colors.purpleAccent
                                              : marker.kind == 'checkpoint'
                                                  ? Colors.tealAccent
                                                  : Colors.amberAccent,
                                          borderRadius:
                                              BorderRadius.circular(2),
                                        ),
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3,
                        thumbShape:
                            const RoundSliderThumbShape(enabledThumbRadius: 6),
                        overlayShape:
                            const RoundSliderOverlayShape(overlayRadius: 12),
                      ),
                      child: Slider(
                        key: const Key('replay_progress_slider'),
                        value: current,
                        min: 0.0,
                        max: duration,
                        activeColor: Colors.cyanAccent,
                        inactiveColor: Colors.white24,
                        onChanged: controller.replayDurationSeconds > 0.0
                            ? controller.seekReplay
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _replayActionButton(
                  key: const Key('btn_replay_play_pause'),
                  icon: controller.isReplayPaused
                      ? Icons.play_arrow
                      : Icons.pause,
                  label: controller.isReplayPaused ? 'Play' : 'Pausar',
                  color: Colors.cyanAccent,
                  onTap: controller.toggleReplayPause,
                ),
                const SizedBox(width: 6),
                _replayActionButton(
                  key: const Key('btn_replay_restart'),
                  icon: Icons.replay,
                  label: 'Início',
                  color: Colors.white70,
                  onTap: controller.restartReplay,
                ),
                const SizedBox(width: 6),
                _replayActionButton(
                  key: const Key('btn_replay_speed'),
                  icon: Icons.speed,
                  label: '${controller.replaySpeed}x',
                  color: Colors.amberAccent,
                  onTap: controller.cycleReplaySpeed,
                ),
                const SizedBox(width: 6),
                _replayActionButton(
                  key: const Key('btn_replay_camera'),
                  icon: cameraIcon,
                  label: cameraLabel,
                  color: Colors.lightGreenAccent,
                  onTap: controller.toggleCameraMode,
                ),
                const SizedBox(width: 6),
                _replayActionButton(
                  key: const Key('btn_replay_exit'),
                  icon: Icons.close,
                  label: 'Sair',
                  color: Colors.redAccent,
                  onTap: controller.stopReplay,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _replayActionButton({
    required Key key,
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return OutlinedButton.icon(
      key: key,
      onPressed: onTap,
      icon: Icon(icon, size: 14, color: color),
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color.withOpacity(0.55)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        minimumSize: const Size(0, 30),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      label: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildRacePanel() {
    final isTimeAttack = controller.isTimeAttack;
    final gateNumber = (controller.raceGateIndex + 1).clamp(1, 99);
    final total = controller.raceTotalGates;
    final combo = controller.raceCombo;
    final rem = controller.raceRemainingSeconds;
    final lowTime = isTimeAttack && rem <= 6.0;

    return Container(
      key: const Key('race_panel'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.72),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: lowTime
              ? Colors.redAccent.withOpacity(0.85)
              : Colors.cyanAccent.withOpacity(0.55),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
Text(
              isTimeAttack
                  ? 'CONTRA O TEMPO · ${controller.activeMap.name.toUpperCase()}'
                : '${controller.raceCourse?.displayName ?? 'CORRIDA'} · '
                    '${controller.activeMap.name.toUpperCase()}',
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 9,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isTimeAttack) ...[
                _metric(
                  'RESTANTE',
                  formatTime(rem),
                  lowTime ? Colors.redAccent : Colors.orangeAccent,
                ),
                _divider(),
                _metric(
                  'PORTAIS',
                  '${controller.raceGatesCleared}',
                  Colors.cyanAccent,
                ),
              ] else ...[
                _metric('PORTAL', '$gateNumber/$total', Colors.cyanAccent),
                _divider(),
                _metric('TEMPO', formatTime(controller.raceElapsedSeconds),
                    Colors.white),
              ],
              _divider(),
              _metric('PONTOS', '${controller.raceScore.round()} pts',
                  Colors.amberAccent),
              _divider(),
              _metric(
                  'PRÓXIMO',
                  '${controller.raceDistanceToGate.toStringAsFixed(0)} m',
                  Colors.greenAccent),
              if (combo > 1) ...[
                _divider(),
                _metric('COMBO', 'x$combo', Colors.deepOrangeAccent),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFreestylePanel(FreestyleManager fs) {
    final showTrickBanner =
        fs.lastTrickLabel != null && fs.lastTrickAgeSec < 2.2;
    final challenge = fs.challenge;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IgnorePointer(
          child: Container(
            key: const Key('freestyle_panel'),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.72),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.purpleAccent.withOpacity(0.6)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _metric('TEMPO', formatTime(fs.remainingSeconds), Colors.white),
                _divider(),
                _metric('MANOBRAS', '${fs.tricksCount}', Colors.purpleAccent),
                _divider(),
                _metric(
                    'PONTOS', '${fs.score.round()} pts', Colors.amberAccent),
                if (fs.combo > 1) ...[
                  _divider(),
                  _metric('COMBO', 'x${fs.combo}', Colors.deepOrangeAccent),
                ],
              ],
            ),
          ),
        ),
        if (controller.hasReplayAvailable) ...[
          const SizedBox(height: 4),
          OutlinedButton.icon(
            key: const Key('btn_watch_replay'),
            onPressed: controller.startReplay,
            icon: const Icon(Icons.play_circle_outline, size: 13),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.cyanAccent,
              backgroundColor: Colors.black.withOpacity(0.68),
              side: BorderSide(color: Colors.cyanAccent.withOpacity(0.65)),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              minimumSize: const Size(0, 24),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            label: const Text(
              'ASSISTIR REPLAY',
              style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold),
            ),
          ),
        ],
        if (challenge != null) ...[
          const SizedBox(height: 5),
          Container(
            key: const Key('freestyle_challenge_pill'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.72),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: fs.challengeCompleted
                    ? Colors.greenAccent
                    : (challenge.requireNoCrash && fs.hadCrash
                        ? Colors.redAccent
                        : Colors.purpleAccent.withOpacity(0.7)),
              ),
            ),
            child: Text(
              fs.challengeCompleted
                  ? 'DESAFIO CONCLUÍDO! (${challenge.title})'
                  : (challenge.requireNoCrash && fs.hadCrash
                      ? 'DESAFIO FALHOU · QUEDA REGISTRADA'
                      : 'META: ${fs.score.round()}/${challenge.targetScore.round()} pts · '
                          '${fs.trickBreakdown.length}/${challenge.minDistinctTricks} manobras'),
              style: TextStyle(
                color: fs.challengeCompleted
                    ? Colors.greenAccent
                    : (challenge.requireNoCrash && fs.hadCrash
                        ? Colors.redAccent
                        : Colors.white70),
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
        if (showTrickBanner) ...[
          const SizedBox(height: 6),
          Container(
            key: const Key('freestyle_trick_banner'),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.purple.shade900.withOpacity(0.88),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.amberAccent),
            ),
            child: Text(
              '${fs.lastTrickLabel}  +${fs.lastTrickPoints.round()} pts',
              style: const TextStyle(
                color: Colors.amberAccent,
                fontSize: 12,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.8,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMissionPanel(MissionManager mm) {
    final cp = mm.activeCheckpoint;
    final cpNumber = (mm.currentCheckpointIndex + 1)
        .clamp(1, math.max(1, mm.totalCheckpoints));
    final dist = cp != null
        ? mm.distanceToActiveCheckpoint(
            controller.x, controller.y, controller.z)
        : 0.0;
    final auto = mm.autopilotEnabled;

    return Container(
      key: const Key('mission_panel'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.76),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.tealAccent.withOpacity(0.65)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      mm.mission.name.toUpperCase(),
                      style: const TextStyle(
                        color: Colors.tealAccent,
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.7,
                      ),
                    ),
                    Text(
                      cp == null
                          ? 'Concluída'
                          : (cp.requireLanding
                              ? '${cp.label} (pouse no alvo)'
                              : cp.requiredHoverSec > 0.0
                                  ? '${cp.label} · HOLD ${(mm.hoverProgressFraction * 100).round()}%'
                                  : cp.label),
                      style: const TextStyle(
                          color: Colors.white70, fontSize: 10.5),
                    ),
                  ],
                ),
                const SizedBox(width: 10),
                _divider(),
                _metric('ALVO', '$cpNumber/${mm.totalCheckpoints}',
                    Colors.tealAccent),
                _divider(),
                _metric(
                    'DIST', '${dist.toStringAsFixed(0)} m', Colors.greenAccent),
                _divider(),
                _metric('TEMPO', formatTime(mm.elapsedSeconds), Colors.white),
                _divider(),
                _metric('RÁDIO', '${controller.radioMaxRangeM.round()}m',
                    Colors.cyanAccent),
                const SizedBox(width: 8),
                if (mm.mission.supportsAutopilot)
                  OutlinedButton.icon(
                    key: const Key('btn_mission_autopilot'),
                    onPressed: controller.toggleMissionAutopilot,
                    icon: Icon(
                      auto ? Icons.smart_toy : Icons.sports_esports,
                      size: 14,
                      color: auto ? Colors.tealAccent : Colors.white70,
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor:
                          auto ? Colors.tealAccent : Colors.white70,
                      side: BorderSide(
                        color: auto ? Colors.tealAccent : Colors.white24,
                      ),
                      backgroundColor: auto
                          ? Colors.tealAccent.withOpacity(0.16)
                          : Colors.transparent,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      minimumSize: const Size(0, 30),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    label: Text(
                      auto ? 'AUTO ON' : 'AUTO OFF',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (mm.mission.kind == MissionKind.cargoDelivery ||
              mm.mission.kind == MissionKind.aerialFilming) ...[
            const SizedBox(height: 5),
            SizedBox(
              width: 340,
              child: mm.mission.kind == MissionKind.cargoDelivery
                  ? _buildCargoMissionStrip(mm, cp, dist)
                  : _buildFilmingMissionStrip(mm, cp),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCargoMissionStrip(
    MissionManager mm,
    MissionCheckpoint? cp,
    double distanceToTarget,
  ) {
    final carrying = mm.isCarryingCargo;
    final isDropoff = cp?.effectiveAction == CheckpointAction.dropoffCargo;
    final descentSpeed = controller.state.verticalSpeedMs.abs();
    final highDescent = isDropoff &&
        distanceToTarget <= 25.0 &&
        descentSpeed > mm.mission.maxDropoffSpeedMs;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.38),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color:
              carrying ? Colors.amberAccent.withOpacity(0.65) : Colors.white24,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (carrying)
            Container(
              key: const Key('hud_cargo_badge'),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.amberAccent.withOpacity(0.16),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.amberAccent),
              ),
              child: Text(
                '📦 CARGA: ${mm.mission.cargoLabel} '
                '(${mm.mission.cargoMassKg.toStringAsFixed(2)}kg)',
                style: const TextStyle(
                  color: Colors.amberAccent,
                  fontSize: 9,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.3,
                ),
              ),
            ),
          if (carrying) const SizedBox(height: 3),
          Text(
            carrying
                ? 'Entregue suavemente no Ponto B'
                : 'Voe ao Ponto A para coletar',
            style: TextStyle(
              color: carrying ? Colors.greenAccent : Colors.amberAccent,
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              const Text(
                'A',
                style: TextStyle(
                  color: Colors.amberAccent,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Expanded(
                child: Container(
                  height: 3,
                  margin: const EdgeInsets.symmetric(horizontal: 5),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: LinearGradient(
                      colors: carrying
                          ? [Colors.amberAccent, Colors.greenAccent]
                          : [Colors.amberAccent, Colors.white24],
                    ),
                  ),
                ),
              ),
              const Text(
                'B',
                style: TextStyle(
                  color: Colors.greenAccent,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                isDropoff
                    ? '${distanceToTarget.toStringAsFixed(0)}m · '
                        'descida ≤ ${mm.mission.maxDropoffSpeedMs.toStringAsFixed(1)} m/s'
                    : 'alvo A',
                style: const TextStyle(color: Colors.white54, fontSize: 8.5),
              ),
            ],
          ),
          if (highDescent) ...[
            const SizedBox(height: 3),
            Text(
              '⚠️ Descida forte: ${descentSpeed.toStringAsFixed(1)} m/s '
              '(máx ${mm.mission.maxDropoffSpeedMs.toStringAsFixed(1)} m/s)',
              key: const Key('hud_cargo_descent_warning'),
              style: const TextStyle(
                color: Colors.redAccent,
                fontSize: 8.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFilmingMissionStrip(
    MissionManager mm,
    MissionCheckpoint? cp,
  ) {
    final isFilmTarget = cp?.effectiveAction == CheckpointAction.filmSubject;
    final recording = mm.isRecording;
    final percent = (mm.filmingProgress * 100).round().clamp(0, 100);
    final color = recording
        ? Colors.redAccent
        : (isFilmTarget ? Colors.amberAccent : Colors.cyanAccent);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.38),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                key: const Key('hud_filming_rec_badge'),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.16),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: color),
                ),
                child: Text(
                  '● REC $percent%',
                  style: TextStyle(
                    color: color,
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  recording
                      ? 'Gravando o alvo'
                      : (isFilmTarget
                          ? mm.framingHint
                          : 'Voe até o ponto de filmagem'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: recording ? Colors.redAccent : Colors.white70,
                    fontSize: 8.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              key: const Key('hud_filming_progress_bar'),
              value: mm.filmingProgress,
              minHeight: 4,
              backgroundColor: Colors.white12,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _metric(String label, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 9,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 14,
              fontWeight: FontWeight.bold,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _divider() => Container(
        width: 1,
        height: 26,
        color: Colors.white12,
      );

  Widget _buildCrashCard(BuildContext context) {
    return Container(
      key: const Key('crash_card'),
      width: 340,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF2A0E0E).withOpacity(0.92),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.redAccent, width: 2),
        boxShadow: const [
          BoxShadow(color: Colors.black54, blurRadius: 24, spreadRadius: 4),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.warning_amber_rounded,
              color: Colors.redAccent, size: 42),
          const SizedBox(height: 8),
          const Text(
            'QUEDA DETECTADA',
            style: TextStyle(
              color: Colors.redAccent,
              fontSize: 20,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Impacto a ${controller.crashImpactSpeedKmh.toStringAsFixed(1)} km/h',
            style: const TextStyle(color: Colors.white70, fontSize: 14),
          ),
          const SizedBox(height: 16),
          if (controller.isRaceMode) ...[
            SizedBox(
              width: double.infinity,
              height: 42,
              child: OutlinedButton.icon(
                key: const Key('btn_respawn_last_gate'),
                onPressed: controller.respawnAtLastGate,
                icon: const Icon(Icons.redo_rounded, size: 18),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.amberAccent,
                  side: const BorderSide(color: Colors.amberAccent),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                label: const Text(
                  'RESPAWN NO PORTAL',
                  style: TextStyle(
                      fontWeight: FontWeight.bold, letterSpacing: 0.9),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton.icon(
              key: const Key('btn_restart_flight'),
              onPressed: () {
                if (controller.isRaceMode ||
                    controller.isFreestyle ||
                    controller.isMissionMode) {
                  controller.restartRace();
                } else {
                  controller.respawn();
                }
              },
              icon: const Icon(Icons.refresh),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              label: const Text(
                'REINICIAR VOO',
                style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1),
              ),
            ),
          ),
          if (onOpenHomeMenu != null) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: onOpenHomeMenu,
              child: const Text('VOLTAR AO MENU INICIAL',
                  style: TextStyle(color: Colors.white70, fontSize: 12)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMissionFailedCard(BuildContext context, MissionManager mm) {
    return Container(
      key: const Key('mission_failed_card'),
      width: 350,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF281210).withOpacity(0.94),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.orangeAccent, width: 2),
        boxShadow: const [
          BoxShadow(color: Colors.black54, blurRadius: 24, spreadRadius: 4),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.gpp_bad, color: Colors.orangeAccent, size: 40),
          const SizedBox(height: 8),
          const Text(
            'MISSÃO INTERROMPIDA',
            style: TextStyle(
              color: Colors.orangeAccent,
              fontSize: 18,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            mm.failureReason ?? 'Falha nos critérios da missão.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton.icon(
              key: const Key('btn_restart_mission'),
              onPressed: controller.restartRace,
              icon: const Icon(Icons.refresh),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orangeAccent.shade700,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              label: const Text(
                'REINICIAR MISSÃO',
                style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1),
              ),
            ),
          ),
          if (onOpenHomeMenu != null) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: onOpenHomeMenu,
              child: const Text('VOLTAR AO MENU INICIAL',
                  style: TextStyle(color: Colors.white70, fontSize: 12)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFinishCard(BuildContext context) {
    final isTimeAttack = controller.isTimeAttack;
    final isFreestyle = controller.isFreestyle;
    final isMission = controller.isMissionMode;
    final fs = controller.freestyleManager;
    final mm = controller.missionManager;
    final best = controller.raceBestTime;
    final medal = isTimeAttack || isFreestyle || isMission
        ? MedalTier.none
        : medalForRaceTime(controller.raceElapsedSeconds);

    final title = isTimeAttack
        ? 'CONTRA O TEMPO ENCERRADO!'
        : (isFreestyle
            ? 'ESTILO LIVRE CONCLUÍDO!'
            : (isMission ? 'MISSÃO CONCLUÍDA!' : 'CIRCUITO CONCLUÍDO!'));

    return Container(
      key: const Key('race_finish_card'),
      width: 370,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF0D2418).withOpacity(0.94),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.greenAccent, width: 2),
        boxShadow: const [
          BoxShadow(color: Colors.black54, blurRadius: 24, spreadRadius: 4),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.emoji_events, color: Colors.amberAccent, size: 42),
          const SizedBox(height: 6),
          Text(
            title,
            style: const TextStyle(
              color: Colors.greenAccent,
              fontSize: 18,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.0,
            ),
          ),
          if (controller.lastRunWasNewRecord) ...[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.amberAccent.withOpacity(0.2),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.amberAccent),
              ),
              child: const Text(
                'NOVO RECORDE!',
                style: TextStyle(
                  color: Colors.amberAccent,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (isMission && mm != null) ...[
            Text(
              'Missão: ${mm.mission.name}',
              style: const TextStyle(color: Colors.white, fontSize: 15),
            ),
            const SizedBox(height: 4),
            Text(
              'Tempo: ${formatTime(mm.elapsedSeconds)} · Pontuação: ${mm.score.round()} pts',
              style: const TextStyle(color: Colors.amberAccent, fontSize: 14),
            ),
          ] else if (isTimeAttack) ...[
            Text(
              'Portais cruzados: ${controller.raceGatesCleared}',
              style: const TextStyle(color: Colors.white, fontSize: 15),
            ),
            const SizedBox(height: 4),
            Text(
              'Pontuação: ${controller.raceScore.round()} pts',
              style: const TextStyle(color: Colors.amberAccent, fontSize: 15),
            ),
          ] else if (isFreestyle && fs != null) ...[
            Text(
              'Manobras realizadas: ${fs.tricksCount}',
              style: const TextStyle(color: Colors.white, fontSize: 15),
            ),
            const SizedBox(height: 4),
            Text(
              'Pontuação: ${fs.score.round()} pts · Melhor Combo x${fs.bestCombo}',
              style: const TextStyle(color: Colors.amberAccent, fontSize: 14),
            ),
            if (fs.challenge != null) ...[
              const SizedBox(height: 4),
              Text(
                fs.challengeCompleted
                    ? 'Desafio concluído: ${fs.challenge!.title}'
                    : 'Desafio pendente: ${fs.challenge!.title}',
                style: TextStyle(
                  color: fs.challengeCompleted
                      ? Colors.greenAccent
                      : Colors.white70,
                  fontSize: 12.5,
                ),
              ),
            ],
          ] else ...[
            Text(
              'Tempo: ${formatTime(controller.raceElapsedSeconds)}',
              style: const TextStyle(color: Colors.white, fontSize: 15),
            ),
            const SizedBox(height: 4),
            Text(
              'Pontuação: ${controller.raceScore.round()} pts',
              style: const TextStyle(color: Colors.amberAccent, fontSize: 15),
            ),
            if (medal != MedalTier.none) ...[
              const SizedBox(height: 4),
              Text(
                'Medalha: ${_medalLabel(medal)}',
                style: const TextStyle(
                    color: Colors.amberAccent,
                    fontSize: 13,
                    fontWeight: FontWeight.bold),
              ),
            ],
            if (best != null) ...[
              const SizedBox(height: 4),
              Text(
                'Recorde (${controller.activeProfile.name}): ${formatTime(best)}',
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
          ],
          if (controller.lastEarnedCoins > 0) ...[
            const SizedBox(height: 8),
            Container(
              key: const Key('hud_coins_earned_badge'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFFFC107).withOpacity(0.18),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: Colors.amberAccent.withOpacity(0.85),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '+${controller.lastEarnedCoins} 🪙',
                    style: const TextStyle(
                      color: Colors.amberAccent,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                    ),
                  ),
                  if (controller.lastCoinRewardReason != null &&
                      controller.lastCoinRewardReason!.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '· ${controller.lastCoinRewardReason!}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (controller.blackboxRecorder.samples.isNotEmpty) ...[
            SizedBox(
              width: double.infinity,
              height: 34,
              child: OutlinedButton.icon(
                key: const Key('btn_toggle_blackbox'),
                onPressed: () => setState(() => _showBlackbox = !_showBlackbox),
                icon: Icon(
                  _showBlackbox ? Icons.expand_less : Icons.show_chart_rounded,
                  size: 16,
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.amberAccent,
                  side: BorderSide(color: Colors.amberAccent.withOpacity(0.7)),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                label: Text(
                  _showBlackbox ? 'OCULTAR CAIXA PRETA' : 'CAIXA PRETA',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ),
            if (_showBlackbox) ...[
              const SizedBox(height: 8),
              BlackboxChartWidget(
                samples: controller.blackboxRecorder.samples,
                maxSpeedMs: controller.blackboxRecorder.maxSpeedMs,
                maxAltitudeM: controller.blackboxRecorder.maxAltitudeM,
                avgThrottle: controller.blackboxRecorder.avgThrottle,
                batteryUsedPercent:
                    controller.blackboxRecorder.batteryUsedPercent,
                height: 92,
              ),
            ],
            const SizedBox(height: 8),
          ],
          if (controller.hasReplayAvailable) ...[
            SizedBox(
              width: double.infinity,
              height: 40,
              child: OutlinedButton.icon(
                key: const Key('btn_watch_replay'),
                onPressed: controller.startReplay,
                icon: const Icon(Icons.play_circle_outline, size: 18),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.cyanAccent,
                  side: const BorderSide(color: Colors.cyanAccent),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                label: const Text(
                  'ASSISTIR REPLAY',
                  style:
                      TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton.icon(
              key: const Key('btn_race_replay'),
              onPressed: controller.restartRace,
              icon: const Icon(Icons.replay),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.greenAccent.shade700,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              label: const Text(
                'JOGAR NOVAMENTE',
                style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1),
              ),
            ),
          ),
          if (onOpenHomeMenu != null) ...[
            const SizedBox(height: 8),
            TextButton(
              key: const Key('btn_finish_home'),
              onPressed: onOpenHomeMenu,
              child: const Text('VOLTAR AO MENU INICIAL',
                  style: TextStyle(color: Colors.white70, fontSize: 12)),
            ),
          ],
        ],
      ),
    );
  }

  static String _medalLabel(MedalTier medal) {
    switch (medal) {
      case MedalTier.gold:
        return 'OURO';
      case MedalTier.silver:
        return 'PRATA';
      case MedalTier.bronze:
        return 'BRONZE';
      case MedalTier.none:
        return '';
    }
  }
}

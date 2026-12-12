import 'dart:async';

import 'package:flutter/material.dart';
import 'package:drone_simulator/models/drone_profile.dart';
import 'package:drone_simulator/models/flight_map.dart';
import 'package:drone_simulator/models/workshop.dart';
import 'package:drone_simulator/simulation/simulator_controller.dart';
import 'package:drone_simulator/ui/screens/workshop_screen.dart';
import 'package:drone_simulator/widgets/unified_settings_sheet.dart';

/// Modal para configuração de camadas de mapa (Satélite / Ruas)
/// e seleção de locais pré-definidos de decolagem (Home 0,0).
class MapSettingsModal extends StatelessWidget {
  final SimulatorController controller;

  const MapSettingsModal({
    super.key,
    required this.controller,
  });

  /// Exibe o modal como BottomSheet estilizado com tema DJI escuro
  static Future<void> show(
      BuildContext context, SimulatorController controller) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => MapSettingsModal(controller: controller),
    );
  }

  /// Sincroniza modelo e tuning salvos na Oficina com o controlador em voo.
  Future<void> _syncDroneFromRecords() async {
    final savedModel = controller.records.selectedDroneModel;
    if (savedModel.id != controller.selectedDroneModel.id) {
      await controller.selectDroneModel(savedModel.id);
    }
    controller.setDroneTuning(
      controller.records.tuningForModel(
        controller.selectedDroneModel.id,
        fallback: controller.droneTuning,
      ),
    );
  }

  Future<void> _openWorkshop(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WorkshopScreen(
          records: controller.records,
          initialTuning: controller.droneTuning,
          onModelSelected: (model) {
            unawaited(controller.selectDroneModel(model.id));
          },
          onTuningChanged: controller.setDroneTuning,
        ),
      ),
    );
    if (!context.mounted) return;
    await _syncDroneFromRecords();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final isSat = controller.isSatellite;
        final currentMapId = controller.activeMap.id;
        final activeRadio = controller.activeRadioModel;
        final activeRadioRange = controller.radioMaxRangeM;
        final activeRadioLevel = controller.activeRadioUpgradeLevel;

        return SafeArea(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF141A22).withOpacity(0.96),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Colors.cyanAccent.withOpacity(0.65),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.75),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Cabeçalho com Título e Botão Fechar ──
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.layers,
                              color: Colors.cyanAccent, size: 20),
                          SizedBox(width: 8),
                          Text(
                            'Camadas e Locais de Voo',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            key: const Key('btn_modal_unified_settings'),
                            icon: const Icon(Icons.tune_rounded,
                                color: Colors.cyanAccent, size: 20),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            tooltip: 'Ajustes Unificados',
                            onPressed: () {
                              UnifiedSettingsSheet.show(
                                context,
                                keyPrefix: 'modal_unified',
                                title: 'Ajustes Unificados',
                                controlSettings: controller.controlSettings,
                                onControlSettingsChanged:
                                    controller.updateControlSettings,
                                weatherProfile: controller.weatherProfile,
                                onWeatherProfileChanged:
                                    controller.setWeatherProfile,
                                timeOfDay: controller.timeOfDay,
                                onTimeOfDayChanged: controller.setTimeOfDay,
                                acroSettings: controller.acroSettings,
                                onAcroSettingsChanged:
                                    controller.setAcroSettings,
                                records: controller.records,
                              );
                            },
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            key: const Key('modal_close_button'),
                            icon: const Icon(Icons.close,
                                color: Colors.white70, size: 20),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: () {
                              unawaited(_syncDroneFromRecords());
                              Navigator.of(context).pop();
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // ── Seção 1: Camada de Mapa (Satélite vs Ruas) ──
                  const Text(
                    'TIPO DE MAPA (TILES)',
                    style: TextStyle(
                      color: Colors.cyanAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _buildTileOption(
                          key: const Key('btn_layer_satellite'),
                          title: 'Satélite',
                          subtitle: 'ArcGIS Imagery',
                          icon: Icons.satellite_alt,
                          isSelected: isSat,
                          onTap: () => controller.setSatellite(true),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildTileOption(
                          key: const Key('btn_layer_streets'),
                          title: 'Ruas',
                          subtitle: 'OpenStreetMap',
                          icon: Icons.map,
                          isSelected: !isSat,
                          onTap: () => controller.setSatellite(false),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // ── Seção 2: Locais Pré-definidos de Decolagem ──
                  const Text(
                    'LOCAIS DE DECOLAGEM (REDEFINE BASE 0,0)',
                    style: TextStyle(
                      color: Colors.cyanAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...FlightMap.predefinedTakeoffLocations.map((loc) {
                    final isSelected = currentMapId == loc.id;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _buildLocationTile(
                        context: context,
                        location: loc,
                        isSelected: isSelected,
                        onTap: () {
                          controller.selectTakeoffLocation(loc);
                        },
                      ),
                    );
                  }),
                  const SizedBox(height: 14),

                  // ── Seção 3: Modo de Jogo & Perfil de Drone ──
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'MODO DE JOGO & DRONE',
                        style: TextStyle(
                          color: Colors.cyanAccent,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.0,
                        ),
                      ),
                      Container(
                        key: const Key('modal_coins_badge'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.amberAccent.withOpacity(0.16),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.amberAccent.withOpacity(0.75),
                          ),
                        ),
                        child: Text(
                          '🪙 ${controller.coinsLabel}',
                          style: const TextStyle(
                            color: Colors.amberAccent,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _modeChip('Voo Livre', SimulatorMode.freeFlight),
                      _modeChip('Corrida 10 Portais', SimulatorMode.gateRace),
                      _modeChip('Contra o Tempo', SimulatorMode.timeAttack),
                      _modeChip('Estilo Livre Acro', SimulatorMode.freestyle),
                      _modeChip('Missões', SimulatorMode.missions),
                      _modeChip('Escola de Voo', SimulatorMode.training),
                    ],
                  ),
                  if (controller.isRaceMode) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        ChoiceChip(
                          key: const Key('modal_course_dir_standard'),
                          label: const Text('Pista Padrão',
                              style: TextStyle(fontSize: 10.5)),
                          selected: controller.courseDirection ==
                              CourseDirection.standard,
                          selectedColor: Colors.cyanAccent.withOpacity(0.24),
                          onSelected: (_) => controller.setCourseVariant(
                            direction: CourseDirection.standard,
                          ),
                        ),
                        ChoiceChip(
                          key: const Key('modal_course_dir_reverse'),
                          label: const Text('Reversa',
                              style: TextStyle(fontSize: 10.5)),
                          selected: controller.courseDirection ==
                              CourseDirection.reverse,
                          selectedColor: Colors.cyanAccent.withOpacity(0.24),
                          onSelected: (_) => controller.setCourseVariant(
                            direction: CourseDirection.reverse,
                          ),
                        ),
                        ChoiceChip(
                          key: const Key('modal_course_diff_easy'),
                          label: const Text('Fácil',
                              style: TextStyle(fontSize: 10.5)),
                          selected: controller.courseDifficulty ==
                              CourseDifficulty.easy,
                          selectedColor: Colors.greenAccent.withOpacity(0.24),
                          onSelected: (_) => controller.setCourseVariant(
                            difficulty: CourseDifficulty.easy,
                          ),
                        ),
                        ChoiceChip(
                          key: const Key('modal_course_diff_medium'),
                          label: const Text('Médio',
                              style: TextStyle(fontSize: 10.5)),
                          selected: controller.courseDifficulty ==
                              CourseDifficulty.medium,
                          selectedColor: Colors.amberAccent.withOpacity(0.24),
                          onSelected: (_) => controller.setCourseVariant(
                            difficulty: CourseDifficulty.medium,
                          ),
                        ),
                        ChoiceChip(
                          key: const Key('modal_course_diff_pro'),
                          label: const Text('Pro',
                              style: TextStyle(fontSize: 10.5)),
                          selected: controller.courseDifficulty ==
                              CourseDifficulty.pro,
                          selectedColor: Colors.redAccent.withOpacity(0.24),
                          onSelected: (_) => controller.setCourseVariant(
                            difficulty: CourseDifficulty.pro,
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (controller.isMissionMode) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: controller.availableMissionsForActiveMap
                          .map((mission) {
                        final assessment =
                            controller.evaluateMissionRadio(mission);
                        final selected =
                            controller.activeMission?.id == mission.id;
                        final blocked =
                            MissionEligibilityService.requiresRadioGate(
                                  mission,
                                ) &&
                                !assessment.isEligible;
                        final required = assessment.requiredRadioRangeM.round();
                        final current = assessment.currentRadioRangeM.round();
                        return Tooltip(
                          message: assessment.statusReason,
                          child: ChoiceChip(
                            key: Key('modal_mission_${mission.id}'),
                            avatar: blocked
                                ? const Icon(
                                    Icons.lock,
                                    size: 13,
                                    color: Colors.redAccent,
                                  )
                                : (selected
                                    ? const Icon(
                                        Icons.check_circle,
                                        size: 13,
                                        color: Colors.tealAccent,
                                      )
                                    : null),
                            label: Text(
                              blocked
                                  ? '${mission.name} · 🔒 ${required}m'
                                  : '${mission.name} · $current m',
                              style: TextStyle(
                                fontSize: 10,
                                color: blocked ? Colors.white54 : Colors.white,
                              ),
                            ),
                            selected: selected,
                            selectedColor: Colors.tealAccent.withOpacity(0.25),
                            onSelected: (_) {
                              if (blocked) {
                                final messenger =
                                    ScaffoldMessenger.maybeOf(context);
                                messenger?.hideCurrentSnackBar();
                                messenger?.showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Missão bloqueada: '
                                      '${assessment.statusReason}',
                                    ),
                                    backgroundColor:
                                        Colors.orangeAccent.shade700,
                                    duration: const Duration(seconds: 3),
                                  ),
                                );
                                return;
                              }
                              controller.selectMission(mission);
                            },
                          ),
                        );
                      }).toList(),
                    ),
                    SwitchListTile(
                      key: const Key('modal_mission_autopilot_switch'),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Piloto Automático da Missão',
                        style: TextStyle(color: Colors.white, fontSize: 12),
                      ),
                      value: controller.isMissionAutopilotActive,
                      activeColor: Colors.tealAccent,
                      onChanged: controller.setMissionAutopilot,
                    ),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: DroneProfile.all.map((p) {
                      final selected = controller.activeProfile.type == p.type;
                      return ChoiceChip(
                        label:
                            Text(p.name, style: const TextStyle(fontSize: 11)),
                        selected: selected,
                        selectedColor: Colors.orangeAccent.withOpacity(0.28),
                        onSelected: (_) => controller.selectDroneProfile(p),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'MODELOS DA OFICINA',
                    style: TextStyle(
                      color: Colors.white60,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.9,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: WorkshopCatalog.all.map((model) {
                      final unlocked =
                          controller.workshopState.isUnlocked(model);
                      final selected =
                          controller.selectedDroneModel.id == model.id;
                      return ChoiceChip(
                        key: Key('modal_workshop_model_${model.id}'),
                        avatar: unlocked
                            ? null
                            : const Icon(
                                Icons.lock_outline,
                                size: 13,
                                color: Colors.amberAccent,
                              ),
                        label: Text(
                          unlocked
                              ? model.name
                              : '${model.name} · 🔒 ${model.priceCoins} 🪙',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: unlocked ? Colors.white : Colors.white60,
                          ),
                        ),
                        selected: selected,
                        selectedColor: Colors.cyanAccent.withOpacity(0.28),
                        onSelected: (_) {
                          if (unlocked) {
                            controller.selectDroneModel(model.id);
                          } else {
                            final messenger =
                                ScaffoldMessenger.maybeOf(context);
                            messenger?.hideCurrentSnackBar();
                            messenger?.showSnackBar(
                              SnackBar(
                                content: Text(
                                  '${model.name} bloqueado (${model.priceCoins} 🪙). Compre na Oficina no menu inicial.',
                                ),
                                duration: const Duration(seconds: 2),
                              ),
                            );
                          }
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),

                  // ── Seção 4: Iluminação & Vento ──
                  const Text(
                    'ILUMINAÇÃO & VENTO',
                    style: TextStyle(
                      color: Colors.cyanAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _lightChip('Dia', TimeOfDayPreset.day),
                      _lightChip('Pôr do Sol', TimeOfDayPreset.sunset),
                      _lightChip('Noite', TimeOfDayPreset.night),
                      _windChip('Sem Vento', 0.0),
                      _windChip('Vento Padrão', 1.0),
                      _windChip('Rajadas Fortes', 1.8),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // ── Seção 5: Calibração do Modo Acro / FPV & Áudio ──
                  const Text(
                    'AJUSTES ACRO / FPV & FEEDBACK',
                    style: TextStyle(
                      color: Colors.amberAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    children: [
                      _acroChip('Suave', AcroRatePreset.smooth),
                      _acroChip('Padrão', AcroRatePreset.standard),
                      _acroChip('Estilo Livre', AcroRatePreset.freestyle),
                      _acroChip('Acro Puro', AcroRatePreset.pureAcro),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      SizedBox(
                        width: 120,
                        child: Text(
                          'Exponencial: ${(controller.acroSettings.expo * 100).round()}%',
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 11.5),
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          value: controller.acroSettings.expo.clamp(0.0, 0.85),
                          min: 0.0,
                          max: 0.85,
                          activeColor: Colors.amberAccent,
                          onChanged: (v) => controller.setAcroSettings(
                            controller.acroSettings.copyWith(expo: v),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      SizedBox(
                        width: 120,
                        child: Text(
                          'Inclinação FPV: ${controller.acroSettings.fpvUptiltDeg.round()}°',
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 11.5),
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          value: controller.acroSettings.fpvUptiltDeg
                              .clamp(0.0, 30.0),
                          min: 0.0,
                          max: 30.0,
                          activeColor: Colors.amberAccent,
                          onChanged: (v) => controller.setAcroSettings(
                            controller.acroSettings.copyWith(fpvUptiltDeg: v),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    key: const Key('modal_acro_horizon_switch'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Assistência de Horizonte no Acro',
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                    value: controller.acroSettings.horizonAssist > 0.05,
                    activeColor: Colors.amberAccent,
                    onChanged: (v) => controller.setAcroSettings(
                      controller.acroSettings.copyWith(
                        horizonAssist: v ? 0.48 : 0.0,
                      ),
                    ),
                  ),
                  SwitchListTile(
                    key: const Key('modal_acro_coordinated_switch'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Curva Coordenada no Acro (Guinada Auto.)',
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                    value: controller.acroSettings.coordinatedTurn,
                    activeColor: Colors.amberAccent,
                    onChanged: (v) => controller.setAcroSettings(
                      controller.acroSettings.copyWith(coordinatedTurn: v),
                    ),
                  ),
                  SwitchListTile(
                    key: const Key('modal_acro_floating_sticks_switch'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Alavanca Flutuante (toque livre)',
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                    value: controller.acroSettings.floatingJoysticks,
                    activeColor: Colors.amberAccent,
                    onChanged: (v) => controller.setAcroSettings(
                      controller.acroSettings.copyWith(floatingJoysticks: v),
                    ),
                  ),
                  SwitchListTile(
                    key: const Key('modal_acro_manual_throttle_switch'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Acelerador Livre no Acro (sem auto-centro)',
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                    value: controller.acroSettings.manualAcroThrottle,
                    activeColor: Colors.amberAccent,
                    onChanged: (v) => controller.setAcroSettings(
                      controller.acroSettings.copyWith(manualAcroThrottle: v),
                    ),
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Fantasma do Recorde na Corrida',
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                    value: controller.ghostEnabled,
                    activeColor: Colors.cyanAccent,
                    onChanged: controller.setGhostEnabled,
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Som dos Motores e Vibração Tátil',
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                    value: controller.audioEnabled,
                    activeColor: Colors.cyanAccent,
                    onChanged: (v) {
                      controller.setAudioEnabled(v);
                      controller.setHapticsEnabled(v);
                    },
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'OFICINA & GARAGEM (EM VOO)',
                    style: TextStyle(
                      color: Colors.cyanAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    key: const Key('modal_workshop_summary'),
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.28),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.airplanemode_active_rounded,
                              size: 14,
                              color: Colors.cyanAccent,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                controller.selectedDroneModel.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const Text(
                              'DRONE ATIVO',
                              style: TextStyle(
                                color: Colors.cyanAccent,
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            const Icon(
                              Icons.settings_input_antenna_rounded,
                              size: 14,
                              color: Colors.amberAccent,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '${activeRadio.name} · '
                                '${activeRadioRange.round()}m',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.amberAccent,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              'Nv $activeRadioLevel/${activeRadio.maxUpgradeLevel}',
                              style: const TextStyle(
                                color: Colors.white60,
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            const Icon(
                              Icons.battery_charging_full_rounded,
                              size: 14,
                              color: Colors.greenAccent,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '${controller.activeBatteryPart.cellCount}S · '
                                '${controller.activeBatteryPart.name}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.greenAccent,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            const Icon(
                              Icons.gps_fixed_rounded,
                              size: 14,
                              color: Colors.cyanAccent,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                controller.activeGpsPart.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.cyanAccent,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 7),
                  SizedBox(
                    width: double.infinity,
                    height: 34,
                    child: ElevatedButton.icon(
                      key: const Key('modal_open_workshop_button'),
                      onPressed: () => unawaited(_openWorkshop(context)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.cyanAccent,
                        foregroundColor: const Color(0xFF04131E),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      icon: const Icon(Icons.build_rounded, size: 16),
                      label: const Text(
                        'ABRIR OFICINA COMPLETA',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  const Text(
                    'BRAÇOS / CHASSI',
                    style: TextStyle(
                      color: Colors.white60,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (var i = 0; i < DroneTuning.armPalette.length; i++)
                        GestureDetector(
                          key: Key('modal_garage_arm_$i'),
                          onTap: () => controller.setDroneTuning(
                            controller.droneTuning.copyWith(
                              armColorHex: DroneTuning.armPalette[i],
                            ),
                          ),
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Color(
                                int.parse(
                                  'FF${DroneTuning.armPalette[i].substring(1)}',
                                  radix: 16,
                                ),
                              ),
                              border: Border.all(
                                color: controller.droneTuning.armColorHex ==
                                        DroneTuning.armPalette[i]
                                    ? Colors.white
                                    : Colors.white24,
                                width: controller.droneTuning.armColorHex ==
                                        DroneTuning.armPalette[i]
                                    ? 2.2
                                    : 1.0,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'LEDS',
                    style: TextStyle(
                      color: Colors.white60,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (var i = 0; i < DroneTuning.ledPalette.length; i++)
                        GestureDetector(
                          key: Key('modal_garage_led_$i'),
                          onTap: () => controller.setDroneTuning(
                            controller.droneTuning.copyWith(
                              ledColorHex: DroneTuning.ledPalette[i],
                            ),
                          ),
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Color(
                                int.parse(
                                  'FF${DroneTuning.ledPalette[i].substring(1)}',
                                  radix: 16,
                                ),
                              ),
                              border: Border.all(
                                color: controller.droneTuning.ledColorHex ==
                                        DroneTuning.ledPalette[i]
                                    ? Colors.white
                                    : Colors.white24,
                                width: controller.droneTuning.ledColorHex ==
                                        DroneTuning.ledPalette[i]
                                    ? 2.2
                                    : 1.0,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      SizedBox(
                        width: 120,
                        child: Text(
                          'FOV 3D: ${controller.droneTuning.cameraFovDeg.round()}°',
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 11.5),
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          key: const Key('modal_garage_fov_slider'),
                          value: controller.droneTuning.cameraFovDeg
                              .clamp(55.0, 105.0),
                          min: 55.0,
                          max: 105.0,
                          activeColor: Colors.cyanAccent,
                          onChanged: (v) => controller.setDroneTuning(
                            controller.droneTuning.copyWith(cameraFovDeg: v),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // ── Seção 6: Clima & Modo Realista ──
                  const Text(
                    'CLIMA & MODO REALISTA',
                    style: TextStyle(
                      color: Colors.lightBlueAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final preset in WeatherPreset.values)
                        ChoiceChip(
                          key: Key('modal_weather_${preset.name}'),
                          label: Text(
                            preset.labelPt,
                            style: const TextStyle(fontSize: 10.5),
                          ),
                          selected: controller.weatherProfile.preset == preset,
                          selectedColor:
                              Colors.lightBlueAccent.withOpacity(0.26),
                          onSelected: (_) => controller.setWeatherProfile(
                            WeatherProfile.forPreset(
                              preset,
                              realisticFailuresEnabled: controller
                                  .weatherProfile.realisticFailuresEnabled,
                              gpsLossEnabled:
                                  controller.weatherProfile.gpsLossEnabled,
                              criticalBatteryRthEnabled: controller
                                  .weatherProfile.criticalBatteryRthEnabled,
                            ),
                          ),
                        ),
                    ],
                  ),
                  SwitchListTile(
                    key: const Key('modal_realistic_failures_switch'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Modo Realista (Falhas Ativas)',
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                    value: controller.weatherProfile.realisticFailuresEnabled,
                    activeColor: Colors.orangeAccent,
                    onChanged: (v) => controller.setWeatherProfile(
                      controller.weatherProfile
                          .copyWith(realisticFailuresEnabled: v),
                    ),
                  ),
                  if (controller.weatherProfile.realisticFailuresEnabled) ...[
                    SwitchListTile(
                      key: const Key('modal_gps_loss_switch'),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Perda de GPS (Voo Manual)',
                        style: TextStyle(color: Colors.white70, fontSize: 11.5),
                      ),
                      value: controller.weatherProfile.gpsLossEnabled,
                      activeColor: Colors.amberAccent,
                      onChanged: (v) => controller.setWeatherProfile(
                        controller.weatherProfile.copyWith(gpsLossEnabled: v),
                      ),
                    ),
                    SwitchListTile(
                      key: const Key('modal_critical_battery_rth_switch'),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Bateria Crítica → RTH Automático',
                        style: TextStyle(color: Colors.white70, fontSize: 11.5),
                      ),
                      value:
                          controller.weatherProfile.criticalBatteryRthEnabled,
                      activeColor: Colors.redAccent,
                      onChanged: (v) => controller.setWeatherProfile(
                        controller.weatherProfile
                            .copyWith(criticalBatteryRthEnabled: v),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),

                  // ── Seção 7: Controles, Mixer de Áudio & Efeitos Visuais ──
                  const Text(
                    'CONTROLES, ÁUDIO & VISUAL FPV',
                    style: TextStyle(
                      color: Colors.cyanAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final mode in StickMode.values)
                        ChoiceChip(
                          key: Key('modal_stick_${mode.name}'),
                          label: Text(
                            mode.labelPt,
                            style: const TextStyle(fontSize: 10.5),
                          ),
                          selected:
                              controller.controlSettings.stickMode == mode,
                          selectedColor: Colors.cyanAccent.withOpacity(0.25),
                          onSelected: (_) => controller.updateControlSettings(
                            controller.controlSettings
                                .copyWith(stickMode: mode),
                          ),
                        ),
                    ],
                  ),
                  _compactSlider(
                    key: const Key('modal_stick_size_slider'),
                    label:
                        'Tamanho: ${(controller.controlSettings.joystickSizeScale * 100).round()}%',
                    value: controller.controlSettings.joystickSizeScale,
                    min: ControlSettings.minJoystickSizeScale,
                    max: ControlSettings.maxJoystickSizeScale,
                    onChanged: (v) => controller.updateControlSettings(
                      controller.controlSettings.copyWith(joystickSizeScale: v),
                    ),
                  ),
                  _compactSlider(
                    key: const Key('modal_stick_opacity_slider'),
                    label:
                        'Opacidade: ${(controller.controlSettings.joystickOpacity * 100).round()}%',
                    value: controller.controlSettings.joystickOpacity,
                    min: ControlSettings.minJoystickOpacity,
                    max: ControlSettings.maxJoystickOpacity,
                    onChanged: (v) => controller.updateControlSettings(
                      controller.controlSettings.copyWith(joystickOpacity: v),
                    ),
                  ),
                  _compactSlider(
                    key: const Key('modal_stick_deadzone_slider'),
                    label:
                        'Zona Morta: ${(controller.controlSettings.deadzone * 100).round()}%',
                    value: controller.controlSettings.deadzone,
                    min: ControlSettings.minDeadzone,
                    max: ControlSettings.maxDeadzone,
                    onChanged: (v) => controller.updateControlSettings(
                      controller.controlSettings.copyWith(deadzone: v),
                    ),
                  ),
                  _compactSlider(
                    key: const Key('modal_audio_motors_slider'),
                    label:
                        'Motores: ${(controller.controlSettings.audioMixer.motorsVolume * 100).round()}%',
                    value: controller.controlSettings.audioMixer.motorsVolume,
                    min: 0.0,
                    max: 1.0,
                    onChanged: (v) => controller.updateControlSettings(
                      controller.controlSettings.copyWith(
                        audioMixer: controller.controlSettings.audioMixer
                            .copyWith(motorsVolume: v),
                      ),
                    ),
                  ),
                  _compactSlider(
                    key: const Key('modal_audio_effects_slider'),
                    label:
                        'Efeitos: ${(controller.controlSettings.audioMixer.effectsVolume * 100).round()}%',
                    value: controller.controlSettings.audioMixer.effectsVolume,
                    min: 0.0,
                    max: 1.0,
                    onChanged: (v) => controller.updateControlSettings(
                      controller.controlSettings.copyWith(
                        audioMixer: controller.controlSettings.audioMixer
                            .copyWith(effectsVolume: v),
                      ),
                    ),
                  ),
                  _compactSlider(
                    key: const Key('modal_audio_ambient_slider'),
                    label:
                        'Ambiente: ${(controller.controlSettings.audioMixer.ambientVolume * 100).round()}%',
                    value: controller.controlSettings.audioMixer.ambientVolume,
                    min: 0.0,
                    max: 1.0,
                    onChanged: (v) => controller.updateControlSettings(
                      controller.controlSettings.copyWith(
                        audioMixer: controller.controlSettings.audioMixer
                            .copyWith(ambientVolume: v),
                      ),
                    ),
                  ),
                  SwitchListTile(
                    key: const Key('modal_fpv_lens_switch'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Lente FPV (Vinheta & Interferência)',
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                    value:
                        controller.controlSettings.visualEffects.fpvLensEffect,
                    activeColor: Colors.cyanAccent,
                    onChanged: (v) => controller.updateControlSettings(
                      controller.controlSettings.copyWith(
                        visualEffects: controller.controlSettings.visualEffects
                            .copyWith(fpvLensEffect: v),
                      ),
                    ),
                  ),
                  SwitchListTile(
                    key: const Key('modal_trails_switch'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Rastro de Hélices / Voo',
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                    value:
                        controller.controlSettings.visualEffects.trailsEnabled,
                    activeColor: Colors.cyanAccent,
                    onChanged: (v) => controller.updateControlSettings(
                      controller.controlSettings.copyWith(
                        visualEffects: controller.controlSettings.visualEffects
                            .copyWith(trailsEnabled: v),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _compactSlider({
    Key? key,
    required String label,
    required double value,
    required double min,
    required double max,
    required ValueChanged<double> onChanged,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 126,
          child: Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 11.5),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Expanded(
          child: Slider(
            key: key,
            value: value.clamp(min, max),
            min: min,
            max: max,
            activeColor: Colors.cyanAccent,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }

  Widget _modeChip(String label, SimulatorMode mode) {
    final selected = controller.simulatorMode == mode;
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 11)),
      selected: selected,
      selectedColor: Colors.lightGreenAccent.withOpacity(0.25),
      onSelected: (_) => controller.setSimulatorMode(mode),
    );
  }

  Widget _lightChip(String label, TimeOfDayPreset preset) {
    final selected = controller.timeOfDay == preset;
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 11)),
      selected: selected,
      selectedColor: Colors.cyanAccent.withOpacity(0.25),
      onSelected: (_) => controller.setTimeOfDay(preset),
    );
  }

  Widget _windChip(String label, double mult) {
    final selected = (controller.windMultiplier - mult).abs() < 0.05;
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 11)),
      selected: selected,
      selectedColor: Colors.lightBlueAccent.withOpacity(0.25),
      onSelected: (_) => controller.setWindMultiplier(mult),
    );
  }

  Widget _acroChip(String label, AcroRatePreset preset) {
    final selected = controller.acroSettings.preset == preset;
    return ChoiceChip(
      key: Key('modal_acro_preset_${preset.name}'),
      label: Text(label, style: const TextStyle(fontSize: 11)),
      selected: selected,
      selectedColor: Colors.amberAccent.withOpacity(0.25),
      onSelected: (_) => controller.setAcroPreset(preset),
    );
  }

  Widget _buildTileOption({
    required Key key,
    required String title,
    required String subtitle,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      key: key,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? Colors.cyanAccent.withOpacity(0.18)
              : Colors.white.withOpacity(0.04),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color:
                isSelected ? Colors.cyanAccent : Colors.white.withOpacity(0.15),
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 22,
              color: isSelected ? Colors.cyanAccent : Colors.white60,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: isSelected ? Colors.cyanAccent : Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: isSelected
                          ? Colors.cyanAccent.withOpacity(0.75)
                          : Colors.white38,
                      fontSize: 9.5,
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              const Icon(
                Icons.check_circle,
                size: 16,
                color: Colors.cyanAccent,
              ),
          ],
        ),
      ),
    );
  }

  String _mapCategoryLabel(MapCategory category) {
    switch (category) {
      case MapCategory.freeFlight:
        return 'Voo Livre';
      case MapCategory.fpv:
        return 'FPV';
      case MapCategory.missions:
        return 'Missões';
      case MapCategory.mixed:
        return 'Misto';
    }
  }

  Widget _buildLocationTile({
    required BuildContext context,
    required FlightMap location,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final keyName = 'loc_${location.id}';
    return GestureDetector(
      key: Key(keyName),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? Colors.cyanAccent.withOpacity(0.16)
              : Colors.white.withOpacity(0.03),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color:
                isSelected ? Colors.cyanAccent : Colors.white.withOpacity(0.12),
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.location_on,
              size: 20,
              color: isSelected ? Colors.cyanAccent : Colors.white60,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    location.name,
                    style: TextStyle(
                      color: isSelected ? Colors.cyanAccent : Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    location.description,
                    style: TextStyle(
                      color: isSelected
                          ? Colors.cyanAccent.withOpacity(0.75)
                          : Colors.white38,
                      fontSize: 10.5,
                    ),
                  ),
                  if (location.badgeText.isNotEmpty ||
                      location.recommendedModes.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 4,
                      runSpacing: 3,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (location.badgeText.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.amberAccent.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: Colors.amberAccent.withOpacity(0.45),
                              ),
                            ),
                            child: Text(
                              location.badgeText,
                              style: const TextStyle(
                                color: Colors.amberAccent,
                                fontSize: 8.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        for (final category in location.recommendedModes)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.cyanAccent.withOpacity(0.10),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: Colors.cyanAccent.withOpacity(0.32),
                              ),
                            ),
                            child: Text(
                              _mapCategoryLabel(category),
                              style: const TextStyle(
                                color: Colors.cyanAccent,
                                fontSize: 8.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (isSelected)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.cyanAccent.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'ATIVO',
                  style: TextStyle(
                    color: Colors.cyanAccent,
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

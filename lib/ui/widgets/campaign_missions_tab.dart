import 'package:flutter/material.dart';

import 'package:drone_simulator/models/campaign_progression.dart';
import 'package:drone_simulator/models/flight_map.dart';
import 'package:drone_simulator/models/mission_objective.dart';
import 'package:drone_simulator/models/radio.dart';
import 'package:drone_simulator/models/workshop.dart';
import 'package:drone_simulator/models/workshop_parts.dart';
import 'package:drone_simulator/services/mission_catalog_service.dart';
import 'package:drone_simulator/services/records_repository.dart';
import 'package:drone_simulator/simulation/daily_contract_generator.dart';

/// Aba de Campanha & Missões na tela inicial, com capítulos, estrelas,
/// recompensas exclusivas desbloqueáveis e Contrato Diário.
class CampaignMissionsTab extends StatefulWidget {
  final RecordsRepository records;
  final void Function(CampaignMissionDef mission) onStartMission;
  final VoidCallback onOpenWorkshopRadio;

  const CampaignMissionsTab({
    super.key,
    required this.records,
    required this.onStartMission,
    required this.onOpenWorkshopRadio,
  });

  @override
  State<CampaignMissionsTab> createState() => _CampaignMissionsTabState();
}

class _CampaignMissionsTabState extends State<CampaignMissionsTab> {
  String _selectedChapterId = CampaignCatalog.chapters.first.id;
  String? _selectedMissionId;
  bool _dailySelected = false;

  @override
  void initState() {
    super.initState();
    _syncDefaultSelection();
  }

  void _syncDefaultSelection() {
    final missions =
        MissionCatalogService.instance.missionsForChapter(_selectedChapterId);
    if (missions.isNotEmpty) {
      _selectedMissionId = missions.first.id;
    }
  }

  String _resolveItemLabel(String id) {
    for (final m in FlightMap.availableMaps) {
      if (m.id == id) return 'Mapa ${m.name}';
    }
    final drone = WorkshopCatalog.byId(id);
    if (drone != null) return drone.name;
    final radio = RadioCatalog.byId(id);
    if (radio != null) return radio.name;
    for (final p in WorkshopPartsCatalog.motors) {
      if (p.id == id) return p.name;
    }
    for (final p in WorkshopPartsCatalog.propellers) {
      if (p.id == id) return p.name;
    }
    for (final p in WorkshopPartsCatalog.cameras) {
      if (p.id == id) return p.name;
    }
    for (final p in WorkshopPartsCatalog.batteries) {
      if (p.id == id) return p.name;
    }
    for (final p in WorkshopPartsCatalog.gpsModules) {
      if (p.id == id) return p.name;
    }
    for (final p in WorkshopPartsCatalog.decals) {
      if (p.id == id) return p.name;
    }
    return id;
  }

  @override
  Widget build(BuildContext context) {
    final progress = widget.records.pilotProgress;
    final unlockedMapIds = [
      for (final m in FlightMap.availableMaps)
        if (widget.records.isMapUnlockedInCampaign(m.id)) m.id,
    ];
    final dailyContract = DailyContractGenerator.generateForDate(
      DateTime.now(),
      unlockedMapIds: unlockedMapIds,
    );
    final dailyCompleted = progress.isMissionCompleted(dailyContract.id);

    const chapters = CampaignCatalog.chapters;
    final selectedChapter = chapters.firstWhere(
      (c) => c.id == _selectedChapterId,
      orElse: () => chapters.first,
    );
    final chapterUnlocked = progress.devUnlockAll ||
        selectedChapter.unlockRequirement.isSatisfiedBy(progress);
    final chapterMissions =
        MissionCatalogService.instance.missionsForChapter(selectedChapter.id);

    final CampaignMissionDef? activeMission = _dailySelected
        ? dailyContract.mission
        : (chapterMissions.cast<CampaignMissionDef?>().firstWhere(
              (m) => m?.id == _selectedMissionId,
              orElse: () =>
                  chapterMissions.isNotEmpty ? chapterMissions.first : null,
            ));

    final radioRangeM =
        widget.records.workshopState.radioState.effectiveRangeFor();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Coluna Esquerda: Progresso do Piloto + Contrato Diário + Capítulos
        Expanded(
          flex: 44,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.32),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white12),
            ),
            child: ListView(
              children: [
                _buildPilotHeader(progress),
                const SizedBox(height: 8),
                _buildDailyContractTile(dailyContract, dailyCompleted),
                const SizedBox(height: 8),
                const Text(
                  'CAPÍTULOS DA CAMPANHA',
                  style: TextStyle(
                    color: Colors.white54,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 6),
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: chapters.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final ch = chapters[index];
                      final unlocked = progress.devUnlockAll ||
                          ch.unlockRequirement.isSatisfiedBy(progress);
                      final selected =
                          !_dailySelected && ch.id == selectedChapter.id;
                      final chStars = ch.missionIds.fold<int>(
                        0,
                        (sum, id) => sum + progress.starsForMission(id),
                      );
                      final maxStars = ch.missionIds.length * 3;
                      return InkWell(
                        key: Key('campaign_chapter_${ch.id}'),
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          setState(() {
                            _dailySelected = false;
                            _selectedChapterId = ch.id;
                            final list = MissionCatalogService.instance
                                .missionsForChapter(ch.id);
                            _selectedMissionId =
                                list.isNotEmpty ? list.first.id : null;
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: selected
                                ? Colors.tealAccent.withOpacity(0.14)
                                : Colors.white.withOpacity(0.04),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: selected
                                  ? Colors.tealAccent
                                  : (unlocked
                                      ? Colors.white12
                                      : Colors.amberAccent.withOpacity(0.25)),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                unlocked
                                    ? Icons.flag_rounded
                                    : Icons.lock_outline_rounded,
                                size: 16,
                                color: unlocked
                                    ? Colors.tealAccent
                                    : Colors.amberAccent,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Cap. ${ch.order} · ${ch.title}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: unlocked
                                            ? Colors.white
                                            : Colors.white60,
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      unlocked
                                          ? ch.subtitle
                                          : ch.unlockRequirement
                                              .describeRequirement(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: unlocked
                                            ? Colors.white54
                                            : Colors.amberAccent
                                                .withOpacity(0.85),
                                        fontSize: 10,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (unlocked)
                                Text(
                                  '★ $chStars/$maxStars',
                                  style: const TextStyle(
                                    color: Colors.amberAccent,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        // Coluna Direita: Detalhes & Missões do Capítulo (ou Contrato Diário)
        Expanded(
          flex: 56,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.32),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!_dailySelected) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'CAPÍTULO ${selectedChapter.order}: ${selectedChapter.title.toUpperCase()}',
                          style: const TextStyle(
                            color: Colors.tealAccent,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                      if (!chapterUnlocked)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.amberAccent.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: Colors.amberAccent),
                          ),
                          child: const Text(
                            'BLOQUEADO',
                            style: TextStyle(
                              color: Colors.amberAccent,
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (chapterMissions.isNotEmpty)
                    SizedBox(
                      height: 36,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: chapterMissions.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (context, idx) {
                          final m = chapterMissions[idx];
                          final stars = progress.starsForMission(m.id);
                          final isSelected = activeMission?.id == m.id;
                          return ChoiceChip(
                            key: Key('campaign_mission_chip_${m.id}'),
                            label: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  m.name,
                                  style: const TextStyle(fontSize: 11),
                                ),
                                if (stars > 0) ...[
                                  const SizedBox(width: 4),
                                  Text(
                                    '★' * stars,
                                    style: const TextStyle(
                                      color: Colors.amberAccent,
                                      fontSize: 10,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            selected: isSelected,
                            selectedColor: Colors.tealAccent.withOpacity(0.24),
                            onSelected: (_) {
                              setState(() {
                                _dailySelected = false;
                                _selectedMissionId = m.id;
                              });
                            },
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 8),
                ],
                Expanded(
                  child: activeMission == null
                      ? const Center(
                          child: Text(
                            'Nenhuma missão disponível neste capítulo.',
                            style: TextStyle(color: Colors.white54),
                          ),
                        )
                      : _buildMissionDetail(
                          mission: activeMission,
                          progress: progress,
                          chapterUnlocked: _dailySelected || chapterUnlocked,
                          chapter: selectedChapter,
                          radioRangeM: radioRangeM,
                        ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPilotHeader(PilotProgress progress) {
    final xpCurrent = progress.xp;
    const thresholds = PilotProgress.levelThresholds;
    final idx = (progress.level - 1).clamp(0, thresholds.length - 1);
    final prevLevelXp = thresholds[idx];
    final nextLevelXp = idx + 1 < thresholds.length
        ? thresholds[idx + 1]
        : thresholds.last + 400;
    final span = (nextLevelXp - prevLevelXp).clamp(1, 999999);
    final frac = ((xpCurrent - prevLevelXp) / span).clamp(0.0, 1.0);

    return Container(
      key: const Key('campaign_pilot_card'),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.tealAccent.withOpacity(0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.tealAccent.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Nv. ${progress.level} · ${progress.rankTitle}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '★ ${progress.totalStars}',
                style: const TextStyle(
                  color: Colors.amberAccent,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          LinearProgressIndicator(
            value: frac,
            minHeight: 5,
            borderRadius: BorderRadius.circular(4),
            backgroundColor: Colors.white12,
            color: Colors.tealAccent,
          ),
          const SizedBox(height: 3),
          Text(
            '$xpCurrent XP (${progress.xpToNextLevel} XP p/ próximo nível)',
            style: const TextStyle(color: Colors.white54, fontSize: 9.5),
          ),
        ],
      ),
    );
  }

  Widget _buildDailyContractTile(DailyContract contract, bool completed) {
    return InkWell(
      key: const Key('campaign_daily_contract_card'),
      borderRadius: BorderRadius.circular(10),
      onTap: () {
        setState(() {
          _dailySelected = true;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: _dailySelected
              ? Colors.amberAccent.withOpacity(0.16)
              : Colors.amberAccent.withOpacity(0.07),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: _dailySelected
                ? Colors.amberAccent
                : Colors.amberAccent.withOpacity(0.35),
          ),
        ),
        child: Row(
          children: [
            Icon(
              completed ? Icons.verified_rounded : Icons.today_rounded,
              size: 16,
              color: completed ? Colors.greenAccent : Colors.amberAccent,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    contract.mission.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    completed
                        ? 'Concluído hoje · Pode repetir por moedas'
                        : '+${contract.bonusCoins} 🪙 · +${contract.bonusXp} XP',
                    style: TextStyle(
                      color: completed ? Colors.greenAccent : Colors.white70,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMissionDetail({
    required CampaignMissionDef mission,
    required PilotProgress progress,
    required bool chapterUnlocked,
    required CampaignChapter chapter,
    required double radioRangeM,
  }) {
    final stars = progress.starsForMission(mission.id);
    final radioOk = radioRangeM >= mission.minRadioRangeM;
    final canLaunch = chapterUnlocked && radioOk;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        mission.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      stars > 0 ? '★' * stars + '☆' * (3 - stars) : '☆☆☆',
                      style: const TextStyle(
                        color: Colors.amberAccent,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  mission.description,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _infoChip(
                      icon: Icons.flag_outlined,
                      label: '${mission.objectives.length} objetivos',
                      color: Colors.cyanAccent,
                    ),
                    _infoChip(
                      icon: Icons.timer_outlined,
                      label: '3★ ≤ ${mission.threeStarMaxSeconds.round()}s',
                      color: Colors.amberAccent,
                    ),
                    _infoChip(
                      icon: Icons.settings_input_antenna_rounded,
                      label: 'Rádio ≥ ${mission.minRadioRangeM.round()}m',
                      color: radioOk ? Colors.greenAccent : Colors.redAccent,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  'RECOMPENSAS & DESBLOQUEIOS',
                  style: TextStyle(
                    color: Colors.white54,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.9,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _infoChip(
                      icon: Icons.monetization_on_outlined,
                      label: '+${mission.rewardCoins} moedas',
                      color: Colors.amberAccent,
                    ),
                    _infoChip(
                      icon: Icons.bolt_rounded,
                      label: '+${mission.rewardXp} XP',
                      color: Colors.tealAccent,
                    ),
                    for (final id in mission.unlockedIds)
                      _infoChip(
                        icon: Icons.lock_open_rounded,
                        label: 'Libera: ${_resolveItemLabel(id)}',
                        color: Colors.lightBlueAccent,
                      ),
                    for (final id in mission.grantedItemIds)
                      _infoChip(
                        icon: Icons.card_giftcard_rounded,
                        label: 'Grátis: ${_resolveItemLabel(id)}',
                        color: Colors.greenAccent,
                      ),
                  ],
                ),
                if (!chapterUnlocked) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Requisito do capítulo: ${chapter.unlockRequirement.describeRequirement()}',
                    style: const TextStyle(
                      color: Colors.amberAccent,
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ] else if (!radioOk) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Seu rádio atual (${radioRangeM.round()}m) tem alcance menor que ${mission.minRadioRangeM.round()}m.',
                          style: const TextStyle(
                            color: Colors.redAccent,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: widget.onOpenWorkshopRadio,
                        child: const Text('MELHORAR RÁDIO'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          const SizedBox(height: 8),
          ElevatedButton.icon(
            key: const Key('btn_campaign_start_mission'),
            onPressed: canLaunch ? () => widget.onStartMission(mission) : null,
            icon: const Icon(Icons.flight_takeoff_rounded),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.tealAccent,
              foregroundColor: Colors.black,
              disabledBackgroundColor: Colors.white12,
              disabledForegroundColor: Colors.white38,
              padding: const EdgeInsets.symmetric(vertical: 9),
            ),
            label: Text(
              canLaunch
                  ? 'INICIAR MISSÃO'
                  : (!chapterUnlocked
                      ? 'CAPÍTULO BLOQUEADO'
                      : 'MELHORE SEU RÁDIO'),
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoChip({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 10.5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

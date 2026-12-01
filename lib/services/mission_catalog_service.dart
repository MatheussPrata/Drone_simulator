import 'package:flutter/services.dart' show rootBundle;

import 'package:drone_simulator/models/campaign_progression.dart';
import 'package:drone_simulator/models/flight_map.dart';
import 'package:drone_simulator/models/mission_objective.dart';
import 'package:drone_simulator/simulation/mission_manager.dart';

/// Carrega e resolve missões da campanha a partir de JSON local e overrides OTA.
class MissionCatalogService {
  MissionCatalogService._();

  static final MissionCatalogService instance = MissionCatalogService._();

  static const String defaultAssetPath = 'assets/missions/campaign_v1.json';

  final Map<String, CampaignMissionDef> _missionsById =
      <String, CampaignMissionDef>{};
  bool _loaded = false;

  bool get isLoaded => _loaded;

  List<CampaignMissionDef> get allMissions {
    final list = _missionsById.values.toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    return List<CampaignMissionDef>.unmodifiable(list);
  }

  /// Carrega o catálogo local `assets/missions/campaign_v1.json` se ainda não carregado.
  Future<void> ensureLoaded({String assetPath = defaultAssetPath}) async {
    if (_loaded) return;
    try {
      final raw = await rootBundle.loadString(assetPath);
      loadFromJsonString(raw);
    } catch (_) {
      _loaded = true;
    }
  }

  /// Carrega missões diretamente a partir de uma string JSON (útil para testes e asset).
  void loadFromJsonString(String rawJson) {
    final parsed = CampaignMissionDef.listFromJsonString(rawJson);
    _missionsById.clear();
    for (final m in parsed) {
      _missionsById[m.id] = m;
    }
    _loaded = true;
  }

  /// Aplica missões extras ou atualizações vindas do catálogo remoto (OTA).
  void applyRemoteMissions(List<CampaignMissionDef> remoteMissions) {
    for (final m in remoteMissions) {
      _missionsById[m.id] = m;
    }
    _loaded = true;
  }

  CampaignMissionDef? missionById(String missionId) => _missionsById[missionId];

  List<CampaignMissionDef> missionsForChapter(String chapterId) {
    final list = _missionsById.values
        .where((m) => m.chapterId == chapterId)
        .toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    return List<CampaignMissionDef>.unmodifiable(list);
  }

  List<CampaignMissionDef> missionsForMap(String mapId) {
    final list = _missionsById.values.where((m) => m.mapId == mapId).toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    return List<CampaignMissionDef>.unmodifiable(list);
  }

  /// Resolve uma [AerialMission] pelo [missionId] usando o catálogo JSON ou
  /// fallback legado de [AerialMission.forMap] no [chapter.mapId].
  AerialMission? resolveAerialMission(
    String missionId, {
    String? fallbackMapId,
  }) {
    final def = _missionsById[missionId];
    if (def != null) return def.toAerialMission();

    if (fallbackMapId != null) {
      final mapId = _findChapterMapId(missionId) ?? fallbackMapId;
      final map = FlightMap.availableMaps
          .cast<FlightMap?>()
          .firstWhere((m) => m?.id == mapId, orElse: () => null);
      if (map != null) {
        for (final m in AerialMission.forMap(map)) {
          if (m.id == missionId) return m;
        }
      }
    }
    return null;
  }

  String? _findChapterMapId(String missionId) {
    for (final chapter in CampaignCatalog.chapters) {
      if (chapter.missionIds.contains(missionId)) return chapter.mapId;
    }
    return null;
  }

  /// Reseta o estado em memória (para testes).
  void resetForTest() {
    _missionsById.clear();
    _loaded = false;
  }
}

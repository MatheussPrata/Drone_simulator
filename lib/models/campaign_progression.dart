/// Progressão da campanha do Drone Simulator.
///
/// Este arquivo é um modelo puro (sem dependência de Flutter) que descreve:
/// - os requisitos de desbloqueio de conteúdo (mapas, rádios, drones e peças);
/// - o progresso do piloto (XP, estrelas, missões concluídas);
/// - o catálogo de capítulos da campanha com validação anti-soft-lock.
library;

/// Títulos amigáveis das missões usadas pela campanha.
const Map<String, String> kCampaignMissionTitles = {
  'circuit_4gates': 'Circuito dos 4 Gates',
  'perimeter_scan': 'Varredura Perimetral 360°',
  'porto_long_range': 'Voo Longo do Porto',
  'industrial_slalom': 'Slalom Industrial',
  'fpv_slalom': 'Slalom FPV',
  'runway_run': 'Corrida na Pista',
  'alpine_panorama': 'Panorama Alpino',
};

/// Converte um identificador técnico em um texto legível ("circuit_4gates"
/// vira "Circuit 4gates"). Usado como fallback quando a missão não possui
/// título amigável no [kCampaignMissionTitles].
String prettyCampaignId(String id) {
  if (id.isEmpty) return '';
  final words = id.split('_').where((part) => part.isNotEmpty).toList();
  if (words.isEmpty) return id;
  final first = words.first;
  final head = first.substring(0, 1).toUpperCase() + first.substring(1);
  return ([head, ...words.skip(1)]).join(' ');
}

/// Tipos de requisito que podem liberar um conteúdo da campanha.
enum UnlockRequirementType {
  /// Conteúdo disponível desde o início (ex.: mapa inicial, rádio de fábrica).
  alwaysUnlocked,

  /// Exige uma missão específica concluída com uma quantidade mínima de estrelas.
  missionCompleted,

  /// Exige uma quantidade total de estrelas acumulada na campanha.
  totalStars,

  /// Exige que o piloto alcance um nível de experiência mínimo.
  pilotLevel,
}

/// Requisito de desbloqueio de um conteúdo (mapa, rádio, drone ou peça).
///
/// Cada requisito sabe se está satisfeito dado um [PilotProgress] e sabe se
/// descrever a condição em texto para a interface.
class UnlockRequirement {
  /// Tipo do requisito.
  final UnlockRequirementType type;

  /// Id da missão exigida (apenas para [UnlockRequirementType.missionCompleted]).
  /// String vazia quando o requisito não depende de uma missão específica.
  final String missionId;

  /// Mínimo de estrelas: total acumulado para
  /// [UnlockRequirementType.totalStars] ou estrelas da missão para
  /// [UnlockRequirementType.missionCompleted].
  final int minStars;

  /// Nível mínimo do piloto (apenas para [UnlockRequirementType.pilotLevel]).
  final int minLevel;

  /// Texto opcional exibido na interface no lugar da descrição padrão.
  final String? description;

  const UnlockRequirement({
    required this.type,
    this.missionId = '',
    this.minStars = 0,
    this.minLevel = 0,
    this.description,
  });

  /// Conteúdo sempre disponível.
  const UnlockRequirement.always({this.description})
      : type = UnlockRequirementType.alwaysUnlocked,
        missionId = '',
        minStars = 0,
        minLevel = 0;

  /// Exige a missão [missionId] concluída com ao menos [minStars] estrelas.
  const UnlockRequirement.mission(
    this.missionId, {
    this.minStars = 1,
    this.description,
  })  : type = UnlockRequirementType.missionCompleted,
        minLevel = 0;

  /// Exige [minStars] estrelas acumuladas na campanha.
  const UnlockRequirement.stars(
    this.minStars, {
    this.description,
  })  : type = UnlockRequirementType.totalStars,
        missionId = '',
        minLevel = 0;

  /// Exige que o piloto alcance o nível [minLevel].
  const UnlockRequirement.level(
    this.minLevel, {
    this.description,
  })  : type = UnlockRequirementType.pilotLevel,
        missionId = '',
        minStars = 0;

  /// Indica se o requisito é satisfeito por [progress].
  ///
  /// Quando [alreadyOwned] é `true` o conteúdo já pertence ao piloto e o
  /// requisito é considerado satisfeito sem qualquer verificação adicional.
  bool isSatisfiedBy(PilotProgress progress, {bool alreadyOwned = false}) {
    if (alreadyOwned) return true;
    if (progress.devUnlockAll) return true;
    switch (type) {
      case UnlockRequirementType.alwaysUnlocked:
        return true;
      case UnlockRequirementType.missionCompleted:
        if (missionId.isEmpty) return false;
        return progress.isMissionCompleted(missionId) &&
            progress.starsForMission(missionId) >= minStars;
      case UnlockRequirementType.totalStars:
        return progress.totalStars >= minStars;
      case UnlockRequirementType.pilotLevel:
        return progress.level >= minLevel;
    }
  }

  /// Descrição legível (PT-BR) da condição de desbloqueio.
  String describeRequirement() {
    final custom = description;
    if (custom != null && custom.trim().isNotEmpty) return custom;
    switch (type) {
      case UnlockRequirementType.alwaysUnlocked:
        return 'Disponível desde o início';
      case UnlockRequirementType.missionCompleted:
        final id = missionId;
        final title = kCampaignMissionTitles[id] ?? prettyCampaignId(id);
        final stars = minStars == 1 ? '1 estrela' : '$minStars estrelas';
        return 'Conclua "$title" com pelo menos $stars';
      case UnlockRequirementType.totalStars:
        final stars = minStars == 1 ? '1 estrela' : '$minStars estrelas';
        return 'Acumule $stars na campanha';
      case UnlockRequirementType.pilotLevel:
        return 'Alcance o nível de piloto $minLevel';
    }
  }

  /// Identificador estável do tipo, usado na serialização.
  String get typeName => type.name;

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'missionId': missionId,
        'minStars': minStars,
        'minLevel': minLevel,
        'description': description,
      };

  factory UnlockRequirement.fromJson(Map<String, dynamic> json) {
    var type = UnlockRequirementType.alwaysUnlocked;
    final rawType = json['type'];
    if (rawType is String) {
      for (final value in UnlockRequirementType.values) {
        if (value.name == rawType) {
          type = value;
          break;
        }
      }
    }
    final rawMission = json['missionId'];
    final rawStars = json['minStars'];
    final rawLevel = json['minLevel'];
    final rawDescription = json['description'];
    return UnlockRequirement(
      type: type,
      missionId: rawMission is String ? rawMission : '',
      minStars: rawStars is num ? rawStars.toInt() : 0,
      minLevel: rawLevel is num ? rawLevel.toInt() : 0,
      description: rawDescription is String && rawDescription.isNotEmpty
          ? rawDescription
          : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UnlockRequirement &&
          runtimeType == other.runtimeType &&
          type == other.type &&
          missionId == other.missionId &&
          minStars == other.minStars &&
          minLevel == other.minLevel &&
          description == other.description;

  @override
  int get hashCode => Object.hash(
        type,
        missionId,
        minStars,
        minLevel,
        description,
      );
}

/// Recompensa concedida ao concluir um capítulo da campanha.
class CampaignReward {
  /// Moedas creditadas ao piloto.
  final int coins;

  /// Experiência creditada ao piloto.
  final int xp;

  /// Conteúdos (mapas, rádios, drones) liberados automaticamente.
  final List<String> unlockedIds;

  /// Itens (peças) concedidos gratuitamente ao piloto.
  final List<String> grantedItemIds;

  const CampaignReward({
    this.coins = 0,
    this.xp = 0,
    this.unlockedIds = const <String>[],
    this.grantedItemIds = const <String>[],
  });

  /// Verdadeiro quando a recompensa não concede nada.
  bool get isEmpty => coins <= 0 && xp <= 0 && unlockedIds.isEmpty && grantedItemIds.isEmpty;

  Map<String, dynamic> toJson() => {
        'coins': coins,
        'xp': xp,
        'unlockedIds': unlockedIds.toList(),
        'grantedItemIds': grantedItemIds.toList(),
      };

  factory CampaignReward.fromJson(Map<String, dynamic> json) {
    final rawCoins = json['coins'];
    final rawXp = json['xp'];
    return CampaignReward(
      coins: rawCoins is num ? rawCoins.toInt() : 0,
      xp: rawXp is num ? rawXp.toInt() : 0,
      unlockedIds: _stringList(json['unlockedIds']),
      grantedItemIds: _stringList(json['grantedItemIds']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CampaignReward &&
          runtimeType == other.runtimeType &&
          coins == other.coins &&
          xp == other.xp &&
          _listEquals(unlockedIds, other.unlockedIds) &&
          _listEquals(grantedItemIds, other.grantedItemIds);

  @override
  int get hashCode => Object.hash(
        coins,
        xp,
        Object.hashAll(unlockedIds),
        Object.hashAll(grantedItemIds),
      );
}

/// Um capítulo da campanha: agrupa missões de um mesmo cenário temático.
class CampaignChapter {
  /// Identificador único do capítulo.
  final String id;

  /// Ordem de progressão (1 = primeiro capítulo).
  final int order;

  /// Título exibido na interface.
  final String title;

  /// Subtítulo exibido na interface.
  final String subtitle;

  /// Mapa principal do capítulo.
  final String mapId;

  /// Mapas adicionais liberados junto com o capítulo (opcional).
  final List<String> additionalMapIds;

  /// Condição para liberar o capítulo.
  final UnlockRequirement unlockRequirement;

  /// Missões que compõem o capítulo.
  final List<String> missionIds;

  /// Recompensa concedida ao concluir o capítulo.
  final CampaignReward reward;

  /// Conteúdos obrigatórios (comprados com moedas) para tentar o capítulo.
  final List<String> requiredContentIds;

  const CampaignChapter({
    required this.id,
    required this.order,
    required this.title,
    required this.subtitle,
    required this.mapId,
    required this.unlockRequirement,
    this.missionIds = const <String>[],
    this.additionalMapIds = const <String>[],
    this.reward = const CampaignReward(),
    this.requiredContentIds = const <String>[],
  });

  /// Todos os mapas liberados por este capítulo.
  List<String> get mapIds =>
      List<String>.unmodifiable(<String>[mapId, ...additionalMapIds]);

  /// Indica se o capítulo já está liberado para [progress].
  bool isUnlocked(PilotProgress progress, {bool alreadyOwned = false}) =>
      unlockRequirement.isSatisfiedBy(progress, alreadyOwned: alreadyOwned);

  Map<String, dynamic> toJson() => {
        'id': id,
        'order': order,
        'title': title,
        'subtitle': subtitle,
        'mapId': mapId,
        'additionalMapIds': additionalMapIds.toList(),
        'unlockRequirement': unlockRequirement.toJson(),
        'missionIds': missionIds.toList(),
        'reward': reward.toJson(),
        'requiredContentIds': requiredContentIds.toList(),
      };

  factory CampaignChapter.fromJson(Map<String, dynamic> json) {
    final rawRequirement = json['unlockRequirement'];
    final rawReward = json['reward'];
    return CampaignChapter(
      id: _stringValue(json['id'], ''),
      order: json['order'] is num ? (json['order'] as num).toInt() : 0,
      title: _stringValue(json['title'], ''),
      subtitle: _stringValue(json['subtitle'], ''),
      mapId: _stringValue(json['mapId'], ''),
      additionalMapIds: _stringList(json['additionalMapIds']),
      unlockRequirement: rawRequirement is Map
          ? UnlockRequirement.fromJson(Map<String, dynamic>.from(rawRequirement))
          : const UnlockRequirement.always(),
      missionIds: _stringList(json['missionIds']),
      reward: rawReward is Map
          ? CampaignReward.fromJson(Map<String, dynamic>.from(rawReward))
          : const CampaignReward(),
      requiredContentIds: _stringList(json['requiredContentIds']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CampaignChapter &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          order == other.order &&
          title == other.title &&
          subtitle == other.subtitle &&
          mapId == other.mapId &&
          unlockRequirement == other.unlockRequirement &&
          _listEquals(missionIds, other.missionIds) &&
          _listEquals(additionalMapIds, other.additionalMapIds) &&
          reward == other.reward &&
          _listEquals(requiredContentIds, other.requiredContentIds);

  @override
  int get hashCode => Object.hash(
        id,
        order,
        title,
        subtitle,
        mapId,
        unlockRequirement,
        Object.hashAll(missionIds),
        Object.hashAll(additionalMapIds),
        reward,
        Object.hashAll(requiredContentIds),
      );
}

/// Progresso persistente do piloto na campanha.
class PilotProgress {
  /// Experiência acumulada.
  final int xp;

  /// Melhor nota obtida em cada missão concluída.
  final Map<String, int> missionStars;

  /// Ids das missões concluídas.
  final Set<String> completedMissionIds;

  /// Ids dos conteúdos liberados (mapas, rádios, drones e peças).
  final Set<String> unlockedContentIds;

  /// Atalho de desenvolvimento: libera todo o conteúdo.
  final bool devUnlockAll;

  /// XP mínimo para cada nível (o índice + 1 é o nível correspondente).
  static const List<int> levelThresholds = <int>[0, 150, 350, 600, 900, 1250, 1600];

  /// Títulos PT-BR de cada nível de piloto.
  static const List<String> rankTitles = <String>[
    'Piloto Novato',
    'Piloto Aprendiz',
    'Piloto de Voo',
    'Piloto Operacional',
    'Piloto Avançado',
    'Mestre do Voo',
    'Lenda do Ar',
  ];

  PilotProgress({
    int xp = 0,
    Map<String, int> missionStars = const <String, int>{},
    Set<String> completedMissionIds = const <String>{},
    Set<String> unlockedContentIds = const <String>{},
    this.devUnlockAll = false,
  })  : xp = xp < 0 ? 0 : xp,
        missionStars = Map<String, int>.unmodifiable({
          for (final entry in missionStars.entries)
            if (entry.key.isNotEmpty && entry.value > 0)
              entry.key: entry.value.clamp(1, 3),
        }),
        completedMissionIds = Set<String>.unmodifiable({
          for (final id in completedMissionIds)
            if (id.isNotEmpty) id,
        }),
        unlockedContentIds = Set<String>.unmodifiable({
          for (final id in unlockedContentIds)
            if (id.isNotEmpty) id,
        });

  /// Progresso zerado.
  factory PilotProgress.empty() => PilotProgress();

  /// Nível atual do piloto (1 = mais baixo).
  int get level {
    var result = 1;
    for (var i = 0; i < levelThresholds.length; i++) {
      if (xp >= levelThresholds[i]) {
        result = i + 1;
      } else {
        break;
      }
    }
    return result.clamp(1, rankTitles.length);
  }

  /// Título PT-BR do nível atual.
  String get rankTitle {
    final index = (level - 1).clamp(0, rankTitles.length - 1);
    return rankTitles[index];
  }

  /// XP ainda necessário para o próximo nível (0 quando já é o máximo).
  int get xpToNextLevel {
    if (level >= rankTitles.length) return 0;
    return levelThresholds[level] - xp;
  }

  /// Total de estrelas acumuladas na campanha.
  int get totalStars {
    var total = 0;
    for (final value in missionStars.values) {
      total += value;
    }
    return total;
  }

  /// Melhor nota da missão [missionId] (0 quando ainda não concluída).
  int starsForMission(String missionId) => missionStars[missionId] ?? 0;

  /// Indica se a missão [missionId] já foi concluída.
  bool isMissionCompleted(String missionId) =>
      completedMissionIds.contains(missionId);

  /// Indica se um conteúdo está liberado para o piloto.
  ///
  /// O conteúdo é considerado liberado quando já consta em
  /// [unlockedContentIds], quando o modo de desenvolvimento está ativo, quando
  /// o piloto já é dono ([alreadyOwned]) ou quando o [requirement] é satisfeito.
  bool isContentUnlocked(
    String contentId,
    UnlockRequirement requirement, {
    bool alreadyOwned = false,
  }) {
    if (devUnlockAll) return true;
    if (unlockedContentIds.contains(contentId)) return true;
    return requirement.isSatisfiedBy(this, alreadyOwned: alreadyOwned);
  }

  /// Registra a conclusão de uma missão e devolve o novo progresso.
  ///
  /// Mantém a melhor nota já obtida, credita o XP informado e adiciona os
  /// conteúdos liberados extras.
  PilotProgress recordMissionCompletion({
    required String missionId,
    int stars = 1,
    int xp = 0,
    List<String> unlockedContentIds = const <String>[],
  }) {
    if (missionId.isEmpty) return this;
    final safeStars = stars.clamp(0, 3);
    final nextStars = Map<String, int>.from(missionStars);
    final current = nextStars[missionId] ?? 0;
    nextStars[missionId] = safeStars > current ? safeStars : current;
    final nextCompleted = Set<String>.from(completedMissionIds)..add(missionId);
    final nextUnlocked = Set<String>.from(this.unlockedContentIds)
      ..addAll(unlockedContentIds);
    return copyWith(
      xp: this.xp + (xp < 0 ? 0 : xp),
      missionStars: nextStars,
      completedMissionIds: nextCompleted,
      unlockedContentIds: nextUnlocked,
    );
  }

  /// Aplica uma [CampaignReward] ao progresso (sem missões).
  PilotProgress applyReward(CampaignReward reward) {
    if (reward.isEmpty) return this;
    final nextUnlocked = Set<String>.from(unlockedContentIds)
      ..addAll(reward.unlockedIds)
      ..addAll(reward.grantedItemIds);
    return copyWith(
      xp: xp + (reward.xp < 0 ? 0 : reward.xp),
      unlockedContentIds: nextUnlocked,
    );
  }

  PilotProgress copyWith({
    int? xp,
    Map<String, int>? missionStars,
    Set<String>? completedMissionIds,
    Set<String>? unlockedContentIds,
    bool? devUnlockAll,
  }) {
    return PilotProgress(
      xp: xp ?? this.xp,
      missionStars: missionStars ?? this.missionStars,
      completedMissionIds: completedMissionIds ?? this.completedMissionIds,
      unlockedContentIds: unlockedContentIds ?? this.unlockedContentIds,
      devUnlockAll: devUnlockAll ?? this.devUnlockAll,
    );
  }

  Map<String, dynamic> toJson() => {
        'xp': xp,
        'missionStars': Map<String, int>.from(missionStars),
        'completedMissionIds': completedMissionIds.toList()..sort(),
        'unlockedContentIds': unlockedContentIds.toList()..sort(),
        'devUnlockAll': devUnlockAll,
      };

  factory PilotProgress.fromJson(Map<String, dynamic> json) {
    final rawXp = json['xp'];
    final rawStars = json['missionStars'];
    final rawCompleted = json['completedMissionIds'];
    final rawUnlocked = json['unlockedContentIds'];
    final rawDev = json['devUnlockAll'];

    final stars = <String, int>{};
    if (rawStars is Map) {
      for (final entry in rawStars.entries) {
        final key = entry.key;
        final value = entry.value;
        if (key is String && key.isNotEmpty && value is num) {
          stars[key] = value.toInt().clamp(1, 3);
        }
      }
    }

    return PilotProgress(
      xp: rawXp is num ? rawXp.toInt() : 0,
      missionStars: stars,
      completedMissionIds: _stringSet(rawCompleted),
      unlockedContentIds: _stringSet(rawUnlocked),
      devUnlockAll: rawDev is bool ? rawDev : false,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PilotProgress &&
          runtimeType == other.runtimeType &&
          xp == other.xp &&
          devUnlockAll == other.devUnlockAll &&
          _mapEquals(missionStars, other.missionStars) &&
          _setEquals(completedMissionIds, other.completedMissionIds) &&
          _setEquals(unlockedContentIds, other.unlockedContentIds);

  @override
  int get hashCode => Object.hash(
        xp,
        devUnlockAll,
        _mapHash(missionStars),
        _setHash(completedMissionIds),
        _setHash(unlockedContentIds),
      );
}

/// Natureza do conteúdo controlado pela campanha.
enum CampaignContentKind {
  /// Cenário de voo.
  map,

  /// Rádio/controlador.
  radio,

  /// Modelo de drone.
  drone,

  /// Peça de oficina (motor, hélice, câmera, bateria, GPS ou adesivo).
  part,
}

/// Regra de desbloqueio de um item de conteúdo do catálogo.
class CampaignContentUnlock {
  /// Identificador do conteúdo (mesmo id usado nos catálogos da Oficina).
  final String contentId;

  /// Tipo do conteúdo.
  final CampaignContentKind kind;

  /// Nome exibido na interface.
  final String name;

  /// Preço em moedas (0 quando já vem de fábrica).
  final int priceCoins;

  /// Condição para liberar o conteúdo.
  final UnlockRequirement requirement;

  /// Verdadeiro quando o conteúdo já pertence ao piloto desde o início.
  final bool ownedByDefault;

  /// Capítulo da campanha que libera este conteúdo (opcional).
  final String? chapterId;

  const CampaignContentUnlock({
    required this.contentId,
    required this.kind,
    required this.name,
    required this.requirement,
    this.priceCoins = 0,
    this.ownedByDefault = false,
    this.chapterId,
  });

  Map<String, dynamic> toJson() => {
        'contentId': contentId,
        'kind': kind.name,
        'name': name,
        'priceCoins': priceCoins,
        'requirement': requirement.toJson(),
        'ownedByDefault': ownedByDefault,
        'chapterId': chapterId,
      };

  factory CampaignContentUnlock.fromJson(Map<String, dynamic> json) {
    final rawRequirement = json['requirement'];
    var kind = CampaignContentKind.part;
    final rawKind = json['kind'];
    if (rawKind is String) {
      for (final value in CampaignContentKind.values) {
        if (value.name == rawKind) {
          kind = value;
          break;
        }
      }
    }
    final rawPrice = json['priceCoins'];
    final rawDefault = json['ownedByDefault'];
    final rawChapter = json['chapterId'];
    return CampaignContentUnlock(
      contentId: _stringValue(json['contentId'], ''),
      kind: kind,
      name: _stringValue(json['name'], ''),
      priceCoins: rawPrice is num ? rawPrice.toInt() : 0,
      requirement: rawRequirement is Map
          ? UnlockRequirement.fromJson(Map<String, dynamic>.from(rawRequirement))
          : const UnlockRequirement.always(),
      ownedByDefault: rawDefault is bool ? rawDefault : false,
      chapterId: rawChapter is String && rawChapter.isNotEmpty ? rawChapter : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CampaignContentUnlock &&
          runtimeType == other.runtimeType &&
          contentId == other.contentId &&
          kind == other.kind &&
          name == other.name &&
          priceCoins == other.priceCoins &&
          requirement == other.requirement &&
          ownedByDefault == other.ownedByDefault &&
          chapterId == other.chapterId;

  @override
  int get hashCode => Object.hash(
        contentId,
        kind,
        name,
        priceCoins,
        requirement,
        ownedByDefault,
        chapterId,
      );
}

/// Problema encontrado na validação de balanceamento da campanha.
class CampaignBalanceIssue {
  /// Capítulo relacionado ao problema (vazio quando é global).
  final String chapterId;

  /// Descrição legível do problema.
  final String message;

  const CampaignBalanceIssue({required this.chapterId, required this.message});

  @override
  String toString() =>
      chapterId.isEmpty ? message : '$chapterId: $message';
}

/// Catálogo estático da campanha: capítulos, conteúdo e validação de balance.
class CampaignCatalog {
  const CampaignCatalog._();

  /// Moedas concedidas pela primeira conclusão de uma missão da campanha.
  static const int missionCoins = 120;

  /// XP concedido pela conclusão de uma missão da campanha.
  static const int missionXp = 40;

  /// Capítulos da campanha, em ordem de progressão.
  static const List<CampaignChapter> chapters = <CampaignChapter>[
    CampaignChapter(
      id: 'cap1_distrito_urbano',
      order: 1,
      title: 'Distrito Urbano',
      subtitle: 'Primeiros voos sobre a cidade',
      mapId: 'distrito_urbano',
      unlockRequirement: UnlockRequirement.always(),
      missionIds: <String>['circuit_4gates', 'perimeter_scan'],
      reward: CampaignReward(
        coins: 300,
        xp: 100,
        unlockedIds: <String>['radio_sport_6ch', 'cine_whoop'],
        grantedItemIds: <String>['prop_2blade_eco'],
      ),
      requiredContentIds: <String>['mini_scout'],
    ),
    CampaignChapter(
      id: 'cap2_porto_costeiro',
      order: 2,
      title: 'Porto Costeiro',
      subtitle: 'Carga e longa distância sobre a baía',
      mapId: 'porto_costeiro',
      unlockRequirement: UnlockRequirement.mission('circuit_4gates'),
      missionIds: <String>['porto_long_range'],
      reward: CampaignReward(
        coins: 450,
        xp: 180,
        unlockedIds: <String>['pro_cine', 'fpv_racer'],
        grantedItemIds: <String>['gps_m10_mini'],
      ),
      requiredContentIds: <String>['radio_sport_6ch'],
    ),
    CampaignChapter(
      id: 'cap3_bando_industrial',
      order: 3,
      title: 'Bando Industrial',
      subtitle: 'Manobras apertadas entre chaminés e containers',
      mapId: 'bando_industrial',
      unlockRequirement: UnlockRequirement.mission('perimeter_scan'),
      missionIds: <String>['industrial_slalom'],
      reward: CampaignReward(
        coins: 600,
        xp: 260,
        unlockedIds: <String>[
          'freestyle_apex',
          'heavy_hex',
          'radio_crossfire_900',
        ],
        grantedItemIds: <String>['motor_eco_2004'],
      ),
      requiredContentIds: <String>['pro_cine'],
    ),
    CampaignChapter(
      id: 'cap4_canyon_represa',
      order: 4,
      title: 'Cânion da Represa',
      subtitle: 'Slalom FPV e pousos junto à água',
      mapId: 'canion_represa',
      additionalMapIds: <String>['parque_florestal'],
      unlockRequirement: UnlockRequirement.mission('industrial_slalom'),
      missionIds: <String>['fpv_slalom', 'runway_run'],
      reward: CampaignReward(
        coins: 800,
        xp: 360,
        unlockedIds: <String>['long_range_7', 'xclass_hyper'],
        grantedItemIds: <String>['battery_lipo_6s_pro'],
      ),
      requiredContentIds: <String>['fpv_racer'],
    ),
    CampaignChapter(
      id: 'cap5_vale_alpino',
      order: 5,
      title: 'Vale Alpino',
      subtitle: 'Panoramas entre picos, geleiras e o mirante',
      mapId: 'vale_alpino',
      unlockRequirement: UnlockRequirement.mission('fpv_slalom'),
      missionIds: <String>['alpine_panorama'],
      reward: CampaignReward(
        coins: 1100,
        xp: 500,
        unlockedIds: <String>['radio_master_elrs'],
        grantedItemIds: <String>['gps_rtk_dual'],
      ),
      requiredContentIds: <String>['long_range_7'],
    ),
  ];

  /// Regras de desbloqueio de mapas, rádios, drones e peças.
  static const List<CampaignContentUnlock> contentUnlocks = <CampaignContentUnlock>[
    // ---------------------------------------------------------------------
    // Mapas
    // ---------------------------------------------------------------------
    CampaignContentUnlock(
      contentId: 'distrito_urbano',
      kind: CampaignContentKind.map,
      name: 'Distrito Urbano',
      requirement: UnlockRequirement.always(),
      ownedByDefault: true,
      chapterId: 'cap1_distrito_urbano',
    ),
    CampaignContentUnlock(
      contentId: 'porto_costeiro',
      kind: CampaignContentKind.map,
      name: 'Porto Costeiro',
      requirement: UnlockRequirement.mission('circuit_4gates'),
      chapterId: 'cap2_porto_costeiro',
    ),
    CampaignContentUnlock(
      contentId: 'bando_industrial',
      kind: CampaignContentKind.map,
      name: 'Bando Industrial',
      requirement: UnlockRequirement.mission('perimeter_scan'),
      chapterId: 'cap3_bando_industrial',
    ),
    CampaignContentUnlock(
      contentId: 'canion_represa',
      kind: CampaignContentKind.map,
      name: 'Cânion da Represa',
      requirement: UnlockRequirement.mission('industrial_slalom'),
      chapterId: 'cap4_canyon_represa',
    ),
    CampaignContentUnlock(
      contentId: 'parque_florestal',
      kind: CampaignContentKind.map,
      name: 'Parque Florestal',
      requirement: UnlockRequirement.mission('industrial_slalom'),
      chapterId: 'cap4_canyon_represa',
    ),
    CampaignContentUnlock(
      contentId: 'vale_alpino',
      kind: CampaignContentKind.map,
      name: 'Vale Alpino',
      requirement: UnlockRequirement.mission('fpv_slalom'),
      chapterId: 'cap5_vale_alpino',
    ),

    // ---------------------------------------------------------------------
    // Rádios
    // ---------------------------------------------------------------------
    CampaignContentUnlock(
      contentId: 'radio_starter_4ch',
      kind: CampaignContentKind.radio,
      name: 'Starter 4CH',
      requirement: UnlockRequirement.always(),
      ownedByDefault: true,
      chapterId: 'cap1_distrito_urbano',
    ),
    CampaignContentUnlock(
      contentId: 'radio_sport_6ch',
      kind: CampaignContentKind.radio,
      name: 'Sport 6CH',
      priceCoins: 350,
      requirement: UnlockRequirement.mission('circuit_4gates'),
      chapterId: 'cap1_distrito_urbano',
    ),
    CampaignContentUnlock(
      contentId: 'radio_crossfire_900',
      kind: CampaignContentKind.radio,
      name: 'Crossfire 900',
      priceCoins: 850,
      requirement: UnlockRequirement.mission('porto_long_range'),
      chapterId: 'cap3_bando_industrial',
    ),
    CampaignContentUnlock(
      contentId: 'radio_master_elrs',
      kind: CampaignContentKind.radio,
      name: 'Master ELRS',
      priceCoins: 1600,
      requirement: UnlockRequirement.level(5),
      chapterId: 'cap5_vale_alpino',
    ),

    // ---------------------------------------------------------------------
    // Drones
    // ---------------------------------------------------------------------
    CampaignContentUnlock(
      contentId: 'mini_scout',
      kind: CampaignContentKind.drone,
      name: 'Mini Scout 249g',
      requirement: UnlockRequirement.always(),
      ownedByDefault: true,
      chapterId: 'cap1_distrito_urbano',
    ),
    CampaignContentUnlock(
      contentId: 'cine_whoop',
      kind: CampaignContentKind.drone,
      name: 'CineWhoop 3.5"',
      priceCoins: 250,
      requirement: UnlockRequirement.mission('circuit_4gates'),
      chapterId: 'cap1_distrito_urbano',
    ),
    CampaignContentUnlock(
      contentId: 'pro_cine',
      kind: CampaignContentKind.drone,
      name: 'Pro Cine 900g',
      priceCoins: 450,
      requirement: UnlockRequirement.stars(3),
      chapterId: 'cap2_porto_costeiro',
    ),
    CampaignContentUnlock(
      contentId: 'fpv_racer',
      kind: CampaignContentKind.drone,
      name: 'Vortex 5" Racer',
      priceCoins: 600,
      requirement: UnlockRequirement.mission('porto_long_range'),
      chapterId: 'cap2_porto_costeiro',
    ),
    CampaignContentUnlock(
      contentId: 'freestyle_apex',
      kind: CampaignContentKind.drone,
      name: 'Apex 5" Freestyle',
      priceCoins: 850,
      requirement: UnlockRequirement.stars(4),
      chapterId: 'cap3_bando_industrial',
    ),
    CampaignContentUnlock(
      contentId: 'heavy_hex',
      kind: CampaignContentKind.drone,
      name: 'Titan Hexa-6',
      priceCoins: 1500,
      requirement: UnlockRequirement.stars(4),
      chapterId: 'cap3_bando_industrial',
    ),
    CampaignContentUnlock(
      contentId: 'long_range_7',
      kind: CampaignContentKind.drone,
      name: 'Nomad 7" LR',
      priceCoins: 1100,
      requirement: UnlockRequirement.mission('industrial_slalom'),
      chapterId: 'cap4_canyon_represa',
    ),
    CampaignContentUnlock(
      contentId: 'xclass_hyper',
      kind: CampaignContentKind.drone,
      name: 'Hyperion X-Class',
      priceCoins: 2200,
      requirement: UnlockRequirement.stars(6),
      chapterId: 'cap4_canyon_represa',
    ),

    // ---------------------------------------------------------------------
    // Peças
    // ---------------------------------------------------------------------
    CampaignContentUnlock(
      contentId: 'motor_stock_2207',
      kind: CampaignContentKind.part,
      name: 'Motor Original 2207',
      requirement: UnlockRequirement.always(),
      ownedByDefault: true,
      chapterId: 'cap1_distrito_urbano',
    ),
    CampaignContentUnlock(
      contentId: 'motor_eco_2004',
      kind: CampaignContentKind.part,
      name: 'Motor Eco 2004',
      priceCoins: 180,
      requirement: UnlockRequirement.mission('circuit_4gates'),
      chapterId: 'cap1_distrito_urbano',
    ),
    CampaignContentUnlock(
      contentId: 'motor_pro_2306',
      kind: CampaignContentKind.part,
      name: 'Motor Pro 2306',
      priceCoins: 380,
      requirement: UnlockRequirement.stars(3),
      chapterId: 'cap3_bando_industrial',
    ),
    CampaignContentUnlock(
      contentId: 'motor_turbo_2508',
      kind: CampaignContentKind.part,
      name: 'Motor Turbo 2508',
      priceCoins: 650,
      requirement: UnlockRequirement.stars(5),
      chapterId: 'cap4_canyon_represa',
    ),
    CampaignContentUnlock(
      contentId: 'prop_3blade_std',
      kind: CampaignContentKind.part,
      name: 'Hélice 3 pás Padrão',
      requirement: UnlockRequirement.always(),
      ownedByDefault: true,
      chapterId: 'cap1_distrito_urbano',
    ),
    CampaignContentUnlock(
      contentId: 'prop_2blade_eco',
      kind: CampaignContentKind.part,
      name: 'Hélice 2 pás Eco',
      priceCoins: 140,
      requirement: UnlockRequirement.mission('circuit_4gates'),
      chapterId: 'cap1_distrito_urbano',
    ),
    CampaignContentUnlock(
      contentId: 'prop_4blade_torque',
      kind: CampaignContentKind.part,
      name: 'Hélice 4 pás Torque',
      priceCoins: 280,
      requirement: UnlockRequirement.stars(3),
      chapterId: 'cap3_bando_industrial',
    ),
    CampaignContentUnlock(
      contentId: 'prop_ducted_stealth',
      kind: CampaignContentKind.part,
      name: 'Hélice Ducted Stealth',
      priceCoins: 320,
      requirement: UnlockRequirement.level(4),
      chapterId: 'cap4_canyon_represa',
    ),
    CampaignContentUnlock(
      contentId: 'cam_analog_std',
      kind: CampaignContentKind.part,
      name: 'Câmera Analógica Padrão',
      requirement: UnlockRequirement.always(),
      ownedByDefault: true,
      chapterId: 'cap1_distrito_urbano',
    ),
    CampaignContentUnlock(
      contentId: 'cam_action_4k',
      kind: CampaignContentKind.part,
      name: 'Câmera Action 4K',
      priceCoins: 260,
      requirement: UnlockRequirement.stars(2),
      chapterId: 'cap1_distrito_urbano',
    ),
    CampaignContentUnlock(
      contentId: 'cam_cinema_gimbal',
      kind: CampaignContentKind.part,
      name: 'Câmera Cinema Gimbal',
      priceCoins: 420,
      requirement: UnlockRequirement.stars(4),
      chapterId: 'cap3_bando_industrial',
    ),
    CampaignContentUnlock(
      contentId: 'cam_starlight_nv',
      kind: CampaignContentKind.part,
      name: 'Câmera Starlight NV',
      priceCoins: 550,
      requirement: UnlockRequirement.level(5),
      chapterId: 'cap5_vale_alpino',
    ),
    CampaignContentUnlock(
      contentId: 'battery_stock_3s',
      kind: CampaignContentKind.part,
      name: 'LiPo 3S Padrão',
      requirement: UnlockRequirement.always(),
      ownedByDefault: true,
      chapterId: 'cap1_distrito_urbano',
    ),
    CampaignContentUnlock(
      contentId: 'battery_lipo_4s_race',
      kind: CampaignContentKind.part,
      name: 'LiPo 4S Corrida HV',
      priceCoins: 180,
      requirement: UnlockRequirement.mission('perimeter_scan'),
      chapterId: 'cap2_porto_costeiro',
    ),
    CampaignContentUnlock(
      contentId: 'battery_lipo_6s_pro',
      kind: CampaignContentKind.part,
      name: 'LiPo 6S Pesada Pro',
      priceCoins: 360,
      requirement: UnlockRequirement.stars(4),
      chapterId: 'cap3_bando_industrial',
    ),
    CampaignContentUnlock(
      contentId: 'battery_liion_lr',
      kind: CampaignContentKind.part,
      name: 'Li-Ion Longo Alcance',
      priceCoins: 520,
      requirement: UnlockRequirement.level(5),
      chapterId: 'cap4_canyon_represa',
    ),
    CampaignContentUnlock(
      contentId: 'gps_basic',
      kind: CampaignContentKind.part,
      name: 'GPS Integrado',
      requirement: UnlockRequirement.always(),
      ownedByDefault: true,
      chapterId: 'cap1_distrito_urbano',
    ),
    CampaignContentUnlock(
      contentId: 'gps_m10_mini',
      kind: CampaignContentKind.part,
      name: 'GPS M10 Cerâmico',
      priceCoins: 200,
      requirement: UnlockRequirement.mission('perimeter_scan'),
      chapterId: 'cap2_porto_costeiro',
    ),
    CampaignContentUnlock(
      contentId: 'gps_mast_pro',
      kind: CampaignContentKind.part,
      name: 'Torre GPS Pro',
      priceCoins: 380,
      requirement: UnlockRequirement.stars(4),
      chapterId: 'cap4_canyon_represa',
    ),
    CampaignContentUnlock(
      contentId: 'gps_rtk_dual',
      kind: CampaignContentKind.part,
      name: 'RTK Banda Dupla Pro',
      priceCoins: 640,
      requirement: UnlockRequirement.level(6),
      chapterId: 'cap5_vale_alpino',
    ),
  ];

  /// Capítulos ordenados por [CampaignChapter.order].
  static List<CampaignChapter> get orderedChapters {
    final list = List<CampaignChapter>.from(chapters)
      ..sort((a, b) => a.order.compareTo(b.order));
    return List<CampaignChapter>.unmodifiable(list);
  }

  /// Capítulo com o id informado.
  static CampaignChapter? chapterById(String id) {
    for (final chapter in chapters) {
      if (chapter.id == id) return chapter;
    }
    return null;
  }

  /// Capítulo que tem o mapa informado como cenário principal ou adicional.
  static CampaignChapter? chapterForMap(String mapId) {
    for (final chapter in orderedChapters) {
      if (chapter.mapIds.contains(mapId)) return chapter;
    }
    return null;
  }

  /// Regra de desbloqueio de um conteúdo pelo id.
  static CampaignContentUnlock? contentById(String contentId) {
    for (final content in contentUnlocks) {
      if (content.contentId == contentId) return content;
    }
    return null;
  }

  /// Conteúdos de um dado tipo.
  static List<CampaignContentUnlock> contentOfKind(CampaignContentKind kind) =>
      List<CampaignContentUnlock>.unmodifiable(
        contentUnlocks.where((content) => content.kind == kind),
      );

  /// Requisito de desbloqueio de um conteúdo (fallback: sempre liberado).
  static UnlockRequirement requirementFor(String contentId) =>
      contentById(contentId)?.requirement ?? const UnlockRequirement.always();

  /// Preço de um conteúdo em moedas (0 quando desconhecido).
  static int priceFor(String contentId) =>
      contentById(contentId)?.priceCoins ?? 0;

  /// Todas as missões da campanha, na ordem dos capítulos.
  static List<String> get allMissionIds {
    final ids = <String>[];
    for (final chapter in orderedChapters) {
      ids.addAll(chapter.missionIds);
    }
    return List<String>.unmodifiable(ids);
  }

  /// Verifica se a campanha não possui soft-lock.
  ///
  /// A validação percorre os capítulos simulating o pior caso do jogador
  /// (uma estrela por missão) e garante que:
  /// - todo requisito de capítulo aponta para uma missão de capítulo anterior;
  /// - todo conteúdo obrigatório está liberado e é comprável com as moedas
  ///   acumuladas até aquele ponto;
  /// - nenhum requisito de conteúdo depende de estrelas ou níveis que a
  ///   campanha inteira não consegue entregar.
  ///
  /// Retorna `true` quando não há problemas.
  static bool validateBalance() => balanceIssues().isEmpty;

  /// Lista os problemas encontrados por [validateBalance].
  static List<CampaignBalanceIssue> balanceIssues() {
    final issues = <CampaignBalanceIssue>[];
    final ordered = orderedChapters;

    // sanidade estrutural dos capítulos
    for (var i = 0; i < ordered.length; i++) {
      final chapter = ordered[i];
      if (chapter.order != i + 1) {
        issues.add(CampaignBalanceIssue(
          chapterId: chapter.id,
          message: 'Ordem do capítulo inválida (${chapter.order}, esperado ${i + 1}).',
        ));
      }
      if (chapter.missionIds.isEmpty) {
        issues.add(CampaignBalanceIssue(
          chapterId: chapter.id,
          message: 'Capítulo sem missões.',
        ));
      }
      final seen = <String>{};
      for (final missionId in chapter.missionIds) {
        if (!seen.add(missionId)) {
          issues.add(CampaignBalanceIssue(
            chapterId: chapter.id,
            message: 'Missão duplicada no capítulo: $missionId.',
          ));
        }
      }
    }

    // simulação do jogador no pior caso (1 estrela por missão)
    var progress = PilotProgress.empty();
    var coins = 0;
    var maxLevel = 1;
    var worstCaseStars = 0;

    for (final chapter in ordered) {
      final requirement = chapter.unlockRequirement;
      if (!requirement.isSatisfiedBy(progress)) {
        issues.add(CampaignBalanceIssue(
          chapterId: chapter.id,
          message: 'Capítulo bloqueado: ${requirement.describeRequirement()}.',
        ));
      }

      final missionIndex = _missionChapterIndex(requirement.missionId);
      if (requirement.type == UnlockRequirementType.missionCompleted &&
          (missionIndex == null || missionIndex >= chapter.order)) {
        issues.add(CampaignBalanceIssue(
          chapterId: chapter.id,
          message: 'Requisito aponta para missão indisponível neste ponto: '
              '${requirement.missionId}.',
        ));
      }
      if (requirement.type == UnlockRequirementType.missionCompleted &&
          (requirement.minStars < 1 || requirement.minStars > 3)) {
        issues.add(CampaignBalanceIssue(
          chapterId: chapter.id,
          message: 'Requisito de missão com estrelas inválidas '
              '(${requirement.minStars}).',
        ));
      }

      // mapas do capítulo precisam estar liberados quando ele abre
      for (final mapId in chapter.mapIds) {
        final mapContent = contentById(mapId);
        if (mapContent == null) {
          issues.add(CampaignBalanceIssue(
            chapterId: chapter.id,
            message: 'Mapa do capítulo sem regra de desbloqueio: $mapId.',
          ));
          continue;
        }
        if (!mapContent.requirement.isSatisfiedBy(
          progress,
          alreadyOwned: mapContent.ownedByDefault,
        )) {
          issues.add(CampaignBalanceIssue(
            chapterId: chapter.id,
            message: 'Mapa "$mapId" ainda não está liberado: '
                '${mapContent.requirement.describeRequirement()}.',
          ));
        }
      }

      var chapterCost = 0;
      for (final contentId in chapter.requiredContentIds) {
        final content = contentById(contentId);
        if (content == null) {
          issues.add(CampaignBalanceIssue(
            chapterId: chapter.id,
            message: 'Conteúdo obrigatório desconhecido: $contentId.',
          ));
          continue;
        }
        if (!content.requirement.isSatisfiedBy(
          progress,
          alreadyOwned: content.ownedByDefault,
        )) {
          issues.add(CampaignBalanceIssue(
            chapterId: chapter.id,
            message: 'Conteúdo obrigatório "$contentId" ainda não está '
                'liberado: ${content.requirement.describeRequirement()}.',
          ));
        }
        chapterCost += content.priceCoins;
      }

      if (coins < chapterCost) {
        issues.add(CampaignBalanceIssue(
          chapterId: chapter.id,
          message: 'Moedas insuficientes ($coins) para o conteúdo obrigatório '
              '($chapterCost).',
        ));
      }
      coins -= chapterCost;

      // simula a conclusão do capítulo
      for (final missionId in chapter.missionIds) {
        progress = progress.recordMissionCompletion(
          missionId: missionId,
          stars: 1,
          xp: missionXp,
        );
        coins += missionCoins;
      }
      progress = progress.applyReward(chapter.reward);
      coins += chapter.reward.coins;
      if (progress.level > maxLevel) maxLevel = progress.level;
      if (progress.totalStars > worstCaseStars) {
        worstCaseStars = progress.totalStars;
      }

      // conteúdos liberados pela recompensa precisam estar disponíveis
      for (final contentId in chapter.reward.unlockedIds) {
        final content = contentById(contentId);
        if (content == null) {
          issues.add(CampaignBalanceIssue(
            chapterId: chapter.id,
            message: 'Recompensa libera conteúdo desconhecido: $contentId.',
          ));
          continue;
        }
        if (!content.requirement.isSatisfiedBy(
          progress,
          alreadyOwned: content.ownedByDefault,
        )) {
          issues.add(CampaignBalanceIssue(
            chapterId: chapter.id,
            message: 'Conteúdo liberado por recompensa "$contentId" ainda não '
                'cumpre o requisito: ${content.requirement.describeRequirement()}.',
          ));
        }
      }

      // todo conteúdo atribuído a este capítulo precisa estar liberado aqui
      for (final content in contentUnlocks) {
        if (content.chapterId != chapter.id) continue;
        if (content.requirement.isSatisfiedBy(
          progress,
          alreadyOwned: content.ownedByDefault,
        )) {
          continue;
        }
        issues.add(CampaignBalanceIssue(
          chapterId: chapter.id,
          message: 'Conteúdo "${content.contentId}" não fica acessível ao '
              'final deste capítulo: '
              '${content.requirement.describeRequirement()}.',
        ));
      }
    }

    // requisitos globais de conteúdo
    final totalMissions = allMissionIds.length;
    // No pior caso o jogador conquista apenas 1 estrela por missão; o limite
    // absoluto da campanha é 3 estrelas por missão.
    final maxStars = totalMissions * 3;
    for (final content in contentUnlocks) {
      final requirement = content.requirement;
      switch (requirement.type) {
        case UnlockRequirementType.alwaysUnlocked:
          break;
        case UnlockRequirementType.missionCompleted:
          final missionId = requirement.missionId;
          final index = _missionChapterIndex(missionId);
          if (missionId.isEmpty || index == null) {
            issues.add(CampaignBalanceIssue(
              chapterId: content.chapterId ?? '',
              message: 'Conteúdo "${content.contentId}" exige missão '
                  'inexistente: $missionId.',
            ));
          }
          if (requirement.minStars > 3) {
            issues.add(CampaignBalanceIssue(
              chapterId: content.chapterId ?? '',
              message: 'Conteúdo "${content.contentId}" exige mais de 3 '
                  'estrelas em uma missão.',
            ));
          }
          break;
        case UnlockRequirementType.totalStars:
          if (requirement.minStars > maxStars) {
            issues.add(CampaignBalanceIssue(
              chapterId: content.chapterId ?? '',
              message: 'Conteúdo "${content.contentId}" exige '
                  '${requirement.minStars} estrelas, mas a campanha entrega no '
                  'máximo $maxStars.',
            ));
          }
          break;
        case UnlockRequirementType.pilotLevel:
          if (requirement.minLevel > maxLevel) {
            issues.add(CampaignBalanceIssue(
              chapterId: content.chapterId ?? '',
              message: 'Conteúdo "${content.contentId}" exige nível '
                  '${requirement.minLevel}, mas a campanha entrega no máximo o '
                  'nível $maxLevel.',
            ));
          }
          break;
      }
    }

    return List<CampaignBalanceIssue>.unmodifiable(issues);
  }

  /// Índice (posição) do capítulo que contém a missão informada.
  static int? _missionChapterIndex(String? missionId) {
    if (missionId == null || missionId.isEmpty) return null;
    for (final chapter in orderedChapters) {
      if (chapter.missionIds.contains(missionId)) return chapter.order;
    }
    return null;
  }
}

// ---------------------------------------------------------------------------
// Helpers locais de sanitização (mantêm o modelo tolerante a JSON antigo).
// ---------------------------------------------------------------------------

String _stringValue(dynamic raw, String fallback) =>
    raw is String && raw.isNotEmpty ? raw : fallback;

List<String> _stringList(dynamic raw) {
  if (raw is! List) return const <String>[];
  return List<String>.unmodifiable([
    for (final item in raw)
      if (item is String && item.isNotEmpty) item,
  ]);
}

Set<String> _stringSet(dynamic raw) {
  if (raw is! List) return const <String>{};
  return Set<String>.unmodifiable([
    for (final item in raw)
      if (item is String && item.isNotEmpty) item,
  ]);
}

bool _listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _setEquals(Set<String> a, Set<String> b) {
  if (a.length != b.length) return false;
  for (final value in a) {
    if (!b.contains(value)) return false;
  }
  return true;
}

bool _mapEquals(Map<String, int> a, Map<String, int> b) {
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (b[entry.key] != entry.value) return false;
  }
  return true;
}

int _setHash(Set<String> values) => Object.hashAll(values.toList()..sort());

int _mapHash(Map<String, int> values) {
  final keys = values.keys.toList()..sort();
  return Object.hashAll([
    for (final key in keys) key,
    for (final key in keys) values[key],
  ]);
}

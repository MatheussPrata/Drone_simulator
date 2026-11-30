enum RadioCapability {
  basicFlight,
  cameraControl,
  returnToHome,
  flip360,
  barrelRoll,
  powerFlip,
  dualRates,
  autoHover,
}

enum RadioAntennaStyle { stubby, dipole, crossfireT, dualElrs }

T _radioEnumByName<T extends Enum>(List<T> values, dynamic raw, T fallback) {
  if (raw is String) {
    for (final value in values) {
      if (value.name == raw) return value;
    }
  } else if (raw is num) {
    final index = raw.toInt();
    if (index >= 0 && index < values.length) return values[index];
  }
  return fallback;
}

int _radioParseHexColor(dynamic raw, int fallback) {
  if (raw is int) return raw & 0xFFFFFFFF;
  if (raw is num) return raw.toInt() & 0xFFFFFFFF;
  if (raw is String) {
    var value = raw.trim();
    if (value.isEmpty) return fallback;
    if (value.startsWith('#')) value = value.substring(1);
    if (value.startsWith('0x') || value.startsWith('0X')) {
      value = value.substring(2);
    }
    if (value.length == 6) value = 'FF$value';
    final parsed = int.tryParse(value, radix: 16);
    if (parsed != null) return parsed & 0xFFFFFFFF;
  }
  return fallback;
}

class RadioModel {
  final String id;
  final String name;
  final String subtitle;
  final int tier;
  final int priceCoins;
  final double baseRangeM;
  final double rangeStepM;
  final int maxUpgradeLevel;
  final int upgradeBaseCost;
  final int upgradeCostStep;
  final double obstaclePenetration;
  final double latencyFactor;
  final RadioAntennaStyle antennaStyle;
  final int bodyColorHex;
  final int accentColorHex;
  final Set<RadioCapability> capabilities;

  const RadioModel({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.tier,
    required this.priceCoins,
    required this.baseRangeM,
    required this.rangeStepM,
    required this.maxUpgradeLevel,
    required this.upgradeBaseCost,
    required this.upgradeCostStep,
    required this.obstaclePenetration,
    required this.latencyFactor,
    required this.antennaStyle,
    required this.bodyColorHex,
    required this.accentColorHex,
    this.capabilities = const {},
  });

  double rangeForLevel(int level) {
    final safeMax = maxUpgradeLevel < 1 ? 1 : maxUpgradeLevel;
    final safeLevel = level.clamp(1, safeMax).toInt();
    return baseRangeM + (safeLevel - 1) * rangeStepM;
  }

  int upgradeCostForNextLevel(int currentLevel) {
    if (currentLevel >= maxUpgradeLevel) return 0;
    final safeLevel = currentLevel < 1 ? 1 : currentLevel;
    return upgradeBaseCost + (safeLevel - 1) * upgradeCostStep;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'subtitle': subtitle,
        'tier': tier,
        'priceCoins': priceCoins,
        'baseRangeM': baseRangeM,
        'rangeStepM': rangeStepM,
        'maxUpgradeLevel': maxUpgradeLevel,
        'upgradeBaseCost': upgradeBaseCost,
        'upgradeCostStep': upgradeCostStep,
        'obstaclePenetration': obstaclePenetration,
        'latencyFactor': latencyFactor,
        'antennaStyle': antennaStyle.name,
        'bodyColorHex': bodyColorHex,
        'accentColorHex': accentColorHex,
        'capabilities': capabilities.map((c) => c.name).toList(),
      };

  factory RadioModel.fromJson(Map<String, dynamic> json) {
    final rawCapabilities = json['capabilities'];
    final capabilities = <RadioCapability>{};
    if (rawCapabilities is List) {
      for (final raw in rawCapabilities) {
        if (raw is String) {
          for (final capability in RadioCapability.values) {
            if (capability.name == raw) capabilities.add(capability);
          }
        } else if (raw is num &&
            raw.toInt() >= 0 &&
            raw.toInt() < RadioCapability.values.length) {
          capabilities.add(RadioCapability.values[raw.toInt()]);
        }
      }
    }

    return RadioModel(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      subtitle: (json['subtitle'] as String?) ?? '',
      tier: (json['tier'] as num?)?.toInt() ?? 1,
      priceCoins: (json['priceCoins'] as num?)?.toInt() ?? 0,
      baseRangeM: (json['baseRangeM'] as num?)?.toDouble() ?? 0.0,
      rangeStepM: (json['rangeStepM'] as num?)?.toDouble() ?? 0.0,
      maxUpgradeLevel: (json['maxUpgradeLevel'] as num?)?.toInt() ?? 1,
      upgradeBaseCost: (json['upgradeBaseCost'] as num?)?.toInt() ?? 0,
      upgradeCostStep: (json['upgradeCostStep'] as num?)?.toInt() ?? 0,
      obstaclePenetration:
          (json['obstaclePenetration'] as num?)?.toDouble() ?? 0.0,
      latencyFactor: (json['latencyFactor'] as num?)?.toDouble() ?? 1.0,
      antennaStyle: _radioEnumByName(
        RadioAntennaStyle.values,
        json['antennaStyle'],
        RadioAntennaStyle.stubby,
      ),
      bodyColorHex: _radioParseHexColor(json['bodyColorHex'], 0xFF263238),
      accentColorHex: _radioParseHexColor(json['accentColorHex'], 0xFF00E5FF),
      capabilities: Set<RadioCapability>.unmodifiable(capabilities),
    );
  }
  static bool _setEquals(Set<RadioCapability> a, Set<RadioCapability> b) {
    if (a.length != b.length) return false;
    for (final value in a) {
      if (!b.contains(value)) return false;
    }
    return true;
  }

  static int _setHash(Set<RadioCapability> values) {
    final sorted = values.toList()..sort((a, b) => a.index - b.index);
    return Object.hashAll(sorted);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RadioModel &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          subtitle == other.subtitle &&
          tier == other.tier &&
          priceCoins == other.priceCoins &&
          baseRangeM == other.baseRangeM &&
          rangeStepM == other.rangeStepM &&
          maxUpgradeLevel == other.maxUpgradeLevel &&
          upgradeBaseCost == other.upgradeBaseCost &&
          upgradeCostStep == other.upgradeCostStep &&
          obstaclePenetration == other.obstaclePenetration &&
          latencyFactor == other.latencyFactor &&
          antennaStyle == other.antennaStyle &&
          bodyColorHex == other.bodyColorHex &&
          accentColorHex == other.accentColorHex &&
          _setEquals(capabilities, other.capabilities);

  @override
  int get hashCode => Object.hash(
        id,
        name,
        subtitle,
        tier,
        priceCoins,
        baseRangeM,
        rangeStepM,
        maxUpgradeLevel,
        upgradeBaseCost,
        upgradeCostStep,
        obstaclePenetration,
        latencyFactor,
        antennaStyle,
        bodyColorHex,
        accentColorHex,
        _setHash(capabilities),
      );
}

class RadioCatalog {
  static const List<RadioModel> defaultRadios = [
    RadioModel(
      id: 'radio_starter_4ch',
      name: 'Starter 4CH',
      subtitle: 'Rádio básico de 4 canais incluso com o drone.',
      tier: 1,
      priceCoins: 0,
      baseRangeM: 90,
      rangeStepM: 30,
      maxUpgradeLevel: 3,
      upgradeBaseCost: 90,
      upgradeCostStep: 70,
      obstaclePenetration: 0.58,
      latencyFactor: 1.0,
      antennaStyle: RadioAntennaStyle.stubby,
      bodyColorHex: 0xFF37474F,
      accentColorHex: 0xFF00E5FF,
      capabilities: {
        RadioCapability.basicFlight,
        RadioCapability.cameraControl,
        RadioCapability.returnToHome,
      },
    ),
    RadioModel(
      id: 'radio_sport_6ch',
      name: 'Sport 6CH',
      subtitle:
          'Mais alcance e acrobacias simples para pilotos intermediários.',
      tier: 2,
      priceCoins: 350,
      baseRangeM: 180,
      rangeStepM: 50,
      maxUpgradeLevel: 3,
      upgradeBaseCost: 160,
      upgradeCostStep: 110,
      obstaclePenetration: 0.72,
      latencyFactor: 0.85,
      antennaStyle: RadioAntennaStyle.dipole,
      bodyColorHex: 0xFF1B5E20,
      accentColorHex: 0xFF00FF66,
      capabilities: {
        RadioCapability.basicFlight,
        RadioCapability.cameraControl,
        RadioCapability.returnToHome,
        RadioCapability.flip360,
      },
    ),
    RadioModel(
      id: 'radio_crossfire_900',
      name: 'Crossfire 900',
      subtitle: 'Longo alcance com penetração de obstáculos e roll de barril.',
      tier: 3,
      priceCoins: 850,
      baseRangeM: 340,
      rangeStepM: 90,
      maxUpgradeLevel: 3,
      upgradeBaseCost: 260,
      upgradeCostStep: 160,
      obstaclePenetration: 0.86,
      latencyFactor: 0.72,
      antennaStyle: RadioAntennaStyle.crossfireT,
      bodyColorHex: 0xFF4A148C,
      accentColorHex: 0xFFC04DFF,
      capabilities: {
        RadioCapability.basicFlight,
        RadioCapability.cameraControl,
        RadioCapability.returnToHome,
        RadioCapability.flip360,
        RadioCapability.barrelRoll,
        RadioCapability.dualRates,
      },
    ),
    RadioModel(
      id: 'radio_master_elrs',
      name: 'Master ELRS',
      subtitle: 'Rádio profissional de longo alcance com todas as capacidades.',
      tier: 4,
      priceCoins: 1600,
      baseRangeM: 600,
      rangeStepM: 175,
      maxUpgradeLevel: 3,
      upgradeBaseCost: 380,
      upgradeCostStep: 220,
      obstaclePenetration: 0.95,
      latencyFactor: 0.60,
      antennaStyle: RadioAntennaStyle.dualElrs,
      bodyColorHex: 0xFF0D47A1,
      accentColorHex: 0xFFFFD166,
      capabilities: {
        RadioCapability.basicFlight,
        RadioCapability.cameraControl,
        RadioCapability.returnToHome,
        RadioCapability.flip360,
        RadioCapability.barrelRoll,
        RadioCapability.powerFlip,
        RadioCapability.dualRates,
        RadioCapability.autoHover,
      },
    ),
  ];

  static List<RadioModel> _radios = defaultRadios;

  static List<RadioModel> get all => _radios;
  static List<RadioModel> get radios => _radios;

  static void applyOverrides([List<RadioModel>? radios]) {
    if (radios != null && radios.isNotEmpty) {
      _radios = List<RadioModel>.unmodifiable(radios);
    }
  }

  static void resetToDefaults() {
    _radios = defaultRadios;
  }

  static RadioModel? byId(String id) {
    for (final radio in _radios) {
      if (radio.id == id) return radio;
    }
    return null;
  }

  static Set<String> get freeRadioIds => Set<String>.unmodifiable({
        for (final radio in _radios)
          if (radio.priceCoins <= 0) radio.id,
      });
}

class RadioState {
  static const String defaultRadioId = 'radio_starter_4ch';

  final Set<String> ownedRadioIds;
  final String selectedRadioId;
  final Map<String, int> upgradeLevelByRadioId;

  RadioState({
    Set<String> ownedRadioIds = const {},
    String selectedRadioId = defaultRadioId,
    Map<String, int> upgradeLevelByRadioId = const {},
  })  : ownedRadioIds = Set<String>.unmodifiable({
          ...RadioCatalog.freeRadioIds,
          for (final id in ownedRadioIds)
            if (id.isNotEmpty) id,
        }),
        selectedRadioId = selectedRadioId.isEmpty
            ? defaultRadioId
            : (RadioCatalog.byId(selectedRadioId)?.id ?? defaultRadioId),
        upgradeLevelByRadioId = Map<String, int>.unmodifiable({
          for (final entry in upgradeLevelByRadioId.entries)
            if (entry.key.isNotEmpty)
              entry.key: _normalizeLevel(entry.key, entry.value),
        });

  factory RadioState.initial() => RadioState();

  static int _normalizeLevel(String radioId, int level) {
    final model = RadioCatalog.byId(radioId);
    final max = model == null ? 1 : model.maxUpgradeLevel;
    final safeMax = max < 1 ? 1 : max;
    return level.clamp(1, safeMax).toInt();
  }

  bool isOwned([String? radioId]) {
    final id = radioId ?? selectedRadioId;
    if (ownedRadioIds.contains(id)) return true;
    final model = RadioCatalog.byId(id);
    return model != null && model.priceCoins <= 0;
  }

  int upgradeLevelFor([String? radioId]) {
    final id = radioId ?? selectedRadioId;
    return _normalizeLevel(id, upgradeLevelByRadioId[id] ?? 1);
  }

  double effectiveRangeFor([String? radioId]) {
    final id = radioId ?? selectedRadioId;
    final model = RadioCatalog.byId(id);
    if (model == null) return 0.0;
    return model.rangeForLevel(upgradeLevelFor(id));
  }

  bool canUpgrade(String radioId, [int? coins]) {
    final model = RadioCatalog.byId(radioId);
    if (model == null || !isOwned(radioId)) return false;
    final level = upgradeLevelFor(radioId);
    if (level >= model.maxUpgradeLevel) return false;
    if (coins == null) return true;
    return coins >= model.upgradeCostForNextLevel(level);
  }

  int? nextUpgradeCostFor([String? radioId]) {
    final id = radioId ?? selectedRadioId;
    final model = RadioCatalog.byId(id);
    if (model == null) return null;
    final level = upgradeLevelFor(id);
    if (level >= model.maxUpgradeLevel) return null;
    return model.upgradeCostForNextLevel(level);
  }

  RadioState copyWith({
    Set<String>? ownedRadioIds,
    String? selectedRadioId,
    Map<String, int>? upgradeLevelByRadioId,
  }) {
    return RadioState(
      ownedRadioIds: ownedRadioIds ?? this.ownedRadioIds,
      selectedRadioId: selectedRadioId ?? this.selectedRadioId,
      upgradeLevelByRadioId:
          upgradeLevelByRadioId ?? this.upgradeLevelByRadioId,
    );
  }

  Map<String, dynamic> toJson() {
    final levels = upgradeLevelByRadioId.keys.toList()..sort();
    return {
      'ownedRadioIds': ownedRadioIds.toList()..sort(),
      'selectedRadioId': selectedRadioId,
      'upgradeLevelByRadioId': {
        for (final id in levels) id: upgradeLevelByRadioId[id],
      },
    };
  }

  factory RadioState.fromJson(Map<String, dynamic> json) {
    final rawOwned = json['ownedRadioIds'];
    final rawSelected = json['selectedRadioId'];
    final rawLevels = json['upgradeLevelByRadioId'];

    return RadioState(
      ownedRadioIds: <String>{
        if (rawOwned is List)
          for (final id in rawOwned)
            if (id is String && id.isNotEmpty) id,
      },
      selectedRadioId: rawSelected is String && rawSelected.isNotEmpty
          ? rawSelected
          : defaultRadioId,
      upgradeLevelByRadioId: <String, int>{
        if (rawLevels is Map)
          for (final entry in rawLevels.entries)
            if (entry.key is String && entry.value is num)
              entry.key as String: (entry.value as num).toInt(),
      },
    );
  }

  static bool _setEquals(Set<String> a, Set<String> b) {
    if (a.length != b.length) return false;
    for (final value in a) {
      if (!b.contains(value)) return false;
    }
    return true;
  }

  static bool _mapEquals(Map<String, int> a, Map<String, int> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  static int _setHash(Set<String> values) {
    final sorted = values.toList()..sort();
    return Object.hashAll(sorted);
  }

  static int _mapHash(Map<String, int> values) {
    final keys = values.keys.toList()..sort();
    return Object.hashAll([
      for (final key in keys) key,
      for (final key in keys) values[key],
    ]);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RadioState &&
          runtimeType == other.runtimeType &&
          selectedRadioId == other.selectedRadioId &&
          _setEquals(ownedRadioIds, other.ownedRadioIds) &&
          _mapEquals(upgradeLevelByRadioId, other.upgradeLevelByRadioId);

  @override
  int get hashCode => Object.hash(
        selectedRadioId,
        _setHash(ownedRadioIds),
        _mapHash(upgradeLevelByRadioId),
      );
}

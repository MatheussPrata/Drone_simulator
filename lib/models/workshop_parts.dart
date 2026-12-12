enum DecalPattern { none, stripes, carbon, cyber, hazard, camo, lightning }

enum CameraLensType { analog, action4k, cinemaGimbal, starlight }

T _enumByName<T extends Enum>(List<T> values, dynamic raw, T fallback) {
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

String _parseHexString(dynamic raw, String fallback) {
  if (raw is String) {
    final value = raw.trim();
    if (value.isEmpty) return fallback;
    return value.startsWith('#') ? value : '#$value';
  }
  if (raw is num) {
    final value = raw.toInt() & 0xFFFFFF;
    return '#${value.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }
  return fallback;
}

int _parseHexColor(dynamic raw, int fallback) {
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

class DecalStyle {
  final String id;
  final String name;
  final DecalPattern pattern;
  final int defaultAccentHex;
  final int priceCoins;

  const DecalStyle({
    required this.id,
    required this.name,
    required this.pattern,
    required this.defaultAccentHex,
    required this.priceCoins,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'pattern': pattern.name,
        'defaultAccentHex': defaultAccentHex,
        'priceCoins': priceCoins,
      };

  factory DecalStyle.fromJson(Map<String, dynamic> json) {
    return DecalStyle(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      pattern: _enumByName(
        DecalPattern.values,
        json['pattern'],
        DecalPattern.none,
      ),
      defaultAccentHex: _parseHexColor(json['defaultAccentHex'], 0xFF00E5FF),
      priceCoins: (json['priceCoins'] as num?)?.toInt() ?? 0,
    );
  }
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DecalStyle &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          pattern == other.pattern &&
          defaultAccentHex == other.defaultAccentHex &&
          priceCoins == other.priceCoins;

  @override
  int get hashCode => Object.hash(
        id,
        name,
        pattern,
        defaultAccentHex,
        priceCoins,
      );
}

class MotorPart {
  final String id;
  final String name;
  final String description;
  final int priceCoins;
  final double thrustMultiplier;
  final double batteryDrainMultiplier;
  final double massMultiplier;
  final double bellScale;
  final int defaultColorHex;

  const MotorPart({
    required this.id,
    required this.name,
    required this.description,
    required this.priceCoins,
    this.thrustMultiplier = 1.0,
    this.batteryDrainMultiplier = 1.0,
    this.massMultiplier = 1.0,
    this.bellScale = 1.0,
    this.defaultColorHex = 0xFF90A4AE,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'priceCoins': priceCoins,
        'thrustMultiplier': thrustMultiplier,
        'batteryDrainMultiplier': batteryDrainMultiplier,
        'massMultiplier': massMultiplier,
        'bellScale': bellScale,
        'defaultColorHex': defaultColorHex,
      };

  factory MotorPart.fromJson(Map<String, dynamic> json) {
    return MotorPart(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      description: (json['description'] as String?) ?? '',
      priceCoins: (json['priceCoins'] as num?)?.toInt() ?? 0,
      thrustMultiplier: (json['thrustMultiplier'] as num?)?.toDouble() ?? 1.0,
      batteryDrainMultiplier:
          (json['batteryDrainMultiplier'] as num?)?.toDouble() ?? 1.0,
      massMultiplier: (json['massMultiplier'] as num?)?.toDouble() ?? 1.0,
      bellScale: (json['bellScale'] as num?)?.toDouble() ?? 1.0,
      defaultColorHex: _parseHexColor(json['defaultColorHex'], 0xFF90A4AE),
    );
  }
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MotorPart &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          description == other.description &&
          priceCoins == other.priceCoins &&
          thrustMultiplier == other.thrustMultiplier &&
          batteryDrainMultiplier == other.batteryDrainMultiplier &&
          massMultiplier == other.massMultiplier &&
          bellScale == other.bellScale &&
          defaultColorHex == other.defaultColorHex;

  @override
  int get hashCode => Object.hash(
        id,
        name,
        description,
        priceCoins,
        thrustMultiplier,
        batteryDrainMultiplier,
        massMultiplier,
        bellScale,
        defaultColorHex,
      );
}

class PropellerPart {
  final String id;
  final String name;
  final String description;
  final int priceCoins;
  final int bladeCount;
  final bool ducted;
  final double thrustMultiplier;
  final double efficiencyMultiplier;
  final double stabilityMultiplier;
  final int defaultColorHex;

  const PropellerPart({
    required this.id,
    required this.name,
    required this.description,
    required this.priceCoins,
    this.bladeCount = 3,
    this.ducted = false,
    this.thrustMultiplier = 1.0,
    this.efficiencyMultiplier = 1.0,
    this.stabilityMultiplier = 1.0,
    this.defaultColorHex = 0xFF263238,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'priceCoins': priceCoins,
        'bladeCount': bladeCount,
        'ducted': ducted,
        'thrustMultiplier': thrustMultiplier,
        'efficiencyMultiplier': efficiencyMultiplier,
        'stabilityMultiplier': stabilityMultiplier,
        'defaultColorHex': defaultColorHex,
      };

  factory PropellerPart.fromJson(Map<String, dynamic> json) {
    final blades = (json['bladeCount'] as num?)?.toInt() ?? 3;
    return PropellerPart(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      description: (json['description'] as String?) ?? '',
      priceCoins: (json['priceCoins'] as num?)?.toInt() ?? 0,
      bladeCount: blades.clamp(2, 4).toInt(),
      ducted: (json['ducted'] as bool?) ?? false,
      thrustMultiplier: (json['thrustMultiplier'] as num?)?.toDouble() ?? 1.0,
      efficiencyMultiplier:
          (json['efficiencyMultiplier'] as num?)?.toDouble() ?? 1.0,
      stabilityMultiplier:
          (json['stabilityMultiplier'] as num?)?.toDouble() ?? 1.0,
      defaultColorHex: _parseHexColor(json['defaultColorHex'], 0xFF263238),
    );
  }
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PropellerPart &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          description == other.description &&
          priceCoins == other.priceCoins &&
          bladeCount == other.bladeCount &&
          ducted == other.ducted &&
          thrustMultiplier == other.thrustMultiplier &&
          efficiencyMultiplier == other.efficiencyMultiplier &&
          stabilityMultiplier == other.stabilityMultiplier &&
          defaultColorHex == other.defaultColorHex;

  @override
  int get hashCode => Object.hash(
        id,
        name,
        description,
        priceCoins,
        bladeCount,
        ducted,
        thrustMultiplier,
        efficiencyMultiplier,
        stabilityMultiplier,
        defaultColorHex,
      );
}

class CameraPart {
  final String id;
  final String name;
  final String description;
  final int priceCoins;
  final CameraLensType lensType;
  final double fovBonusDeg;
  final double noiseReduction;
  final double nightVisionBoost;
  final double massGrams;

  const CameraPart({
    required this.id,
    required this.name,
    required this.description,
    required this.priceCoins,
    this.lensType = CameraLensType.analog,
    this.fovBonusDeg = 0.0,
    this.noiseReduction = 0.0,
    this.nightVisionBoost = 0.0,
    this.massGrams = 0.0,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'priceCoins': priceCoins,
        'lensType': lensType.name,
        'fovBonusDeg': fovBonusDeg,
        'noiseReduction': noiseReduction,
        'nightVisionBoost': nightVisionBoost,
        'massGrams': massGrams,
      };

  factory CameraPart.fromJson(Map<String, dynamic> json) {
    return CameraPart(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      description: (json['description'] as String?) ?? '',
      priceCoins: (json['priceCoins'] as num?)?.toInt() ?? 0,
      lensType: _enumByName(
        CameraLensType.values,
        json['lensType'],
        CameraLensType.analog,
      ),
      fovBonusDeg: (json['fovBonusDeg'] as num?)?.toDouble() ?? 0.0,
      noiseReduction: (json['noiseReduction'] as num?)?.toDouble() ?? 0.0,
      nightVisionBoost: (json['nightVisionBoost'] as num?)?.toDouble() ?? 0.0,
      massGrams: (json['massGrams'] as num?)?.toDouble() ?? 0.0,
    );
  }
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CameraPart &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          description == other.description &&
          priceCoins == other.priceCoins &&
          lensType == other.lensType &&
          fovBonusDeg == other.fovBonusDeg &&
          noiseReduction == other.noiseReduction &&
          nightVisionBoost == other.nightVisionBoost &&
          massGrams == other.massGrams;

  @override
  int get hashCode => Object.hash(
        id,
        name,
        description,
        priceCoins,
        lensType,
        fovBonusDeg,
        noiseReduction,
        nightVisionBoost,
        massGrams,
      );
}

class BatteryPart {
  final String id;
  final String name;
  final String description;
  final int priceCoins;
  final double capacityMultiplier;
  final double massGrams;
  final double dischargeMultiplier;
  final String defaultColorHex;
  final double packScale;
  final int cellCount;
  final String visualStyle;

  const BatteryPart({
    required this.id,
    required this.name,
    required this.description,
    required this.priceCoins,
    this.capacityMultiplier = 1.0,
    this.massGrams = 0.0,
    this.dischargeMultiplier = 1.0,
    this.defaultColorHex = '#1E293B',
    this.packScale = 1.0,
    this.cellCount = 3,
    this.visualStyle = 'compact_lipo',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'priceCoins': priceCoins,
        'capacityMultiplier': capacityMultiplier,
        'massGrams': massGrams,
        'dischargeMultiplier': dischargeMultiplier,
        'defaultColorHex': defaultColorHex,
        'packScale': packScale,
        'cellCount': cellCount,
        'visualStyle': visualStyle,
      };

  factory BatteryPart.fromJson(Map<String, dynamic> json) {
    return BatteryPart(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      description: (json['description'] as String?) ?? '',
      priceCoins: (json['priceCoins'] as num?)?.toInt() ?? 0,
      capacityMultiplier:
          (json['capacityMultiplier'] as num?)?.toDouble() ?? 1.0,
      massGrams: (json['massGrams'] as num?)?.toDouble() ?? 0.0,
      dischargeMultiplier:
          (json['dischargeMultiplier'] as num?)?.toDouble() ?? 1.0,
      defaultColorHex: _parseHexString(json['defaultColorHex'], '#1E293B'),
      packScale: (json['packScale'] as num?)?.toDouble() ?? 1.0,
      cellCount: (json['cellCount'] as num?)?.toInt() ?? 3,
      visualStyle: (json['visualStyle'] as String?) ?? 'compact_lipo',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BatteryPart &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          description == other.description &&
          priceCoins == other.priceCoins &&
          capacityMultiplier == other.capacityMultiplier &&
          massGrams == other.massGrams &&
          dischargeMultiplier == other.dischargeMultiplier &&
          defaultColorHex == other.defaultColorHex &&
          packScale == other.packScale &&
          cellCount == other.cellCount &&
          visualStyle == other.visualStyle;

  @override
  int get hashCode => Object.hash(
        id,
        name,
        description,
        priceCoins,
        capacityMultiplier,
        massGrams,
        dischargeMultiplier,
        defaultColorHex,
        packScale,
        cellCount,
        visualStyle,
      );
}

class GpsPart {
  final String id;
  final String name;
  final String description;
  final int priceCoins;
  final double positionAccuracyM;
  final double stabilityMultiplier;
  final double windRejection;
  final double failureResistance;
  final double rthReliability;
  final double massGrams;
  final String defaultColorHex;
  final double antennaScale;
  final String visualStyle;

  const GpsPart({
    required this.id,
    required this.name,
    required this.description,
    required this.priceCoins,
    this.positionAccuracyM = 3.2,
    this.stabilityMultiplier = 1.0,
    this.windRejection = 0.0,
    this.failureResistance = 0.0,
    this.rthReliability = 0.6,
    this.massGrams = 0.0,
    this.defaultColorHex = '#64748B',
    this.antennaScale = 1.0,
    this.visualStyle = 'integrated',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'priceCoins': priceCoins,
        'positionAccuracyM': positionAccuracyM,
        'stabilityMultiplier': stabilityMultiplier,
        'windRejection': windRejection,
        'failureResistance': failureResistance,
        'rthReliability': rthReliability,
        'massGrams': massGrams,
        'defaultColorHex': defaultColorHex,
        'antennaScale': antennaScale,
        'visualStyle': visualStyle,
      };

  factory GpsPart.fromJson(Map<String, dynamic> json) {
    return GpsPart(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      description: (json['description'] as String?) ?? '',
      priceCoins: (json['priceCoins'] as num?)?.toInt() ?? 0,
      positionAccuracyM: (json['positionAccuracyM'] as num?)?.toDouble() ?? 3.2,
      stabilityMultiplier:
          (json['stabilityMultiplier'] as num?)?.toDouble() ?? 1.0,
      windRejection: (json['windRejection'] as num?)?.toDouble() ?? 0.0,
      failureResistance: (json['failureResistance'] as num?)?.toDouble() ?? 0.0,
      rthReliability: (json['rthReliability'] as num?)?.toDouble() ?? 0.6,
      massGrams: (json['massGrams'] as num?)?.toDouble() ?? 0.0,
      defaultColorHex: _parseHexString(json['defaultColorHex'], '#64748B'),
      antennaScale: (json['antennaScale'] as num?)?.toDouble() ?? 1.0,
      visualStyle: (json['visualStyle'] as String?) ?? 'integrated',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GpsPart &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          description == other.description &&
          priceCoins == other.priceCoins &&
          positionAccuracyM == other.positionAccuracyM &&
          stabilityMultiplier == other.stabilityMultiplier &&
          windRejection == other.windRejection &&
          failureResistance == other.failureResistance &&
          rthReliability == other.rthReliability &&
          massGrams == other.massGrams &&
          defaultColorHex == other.defaultColorHex &&
          antennaScale == other.antennaScale &&
          visualStyle == other.visualStyle;

  @override
  int get hashCode => Object.hash(
        id,
        name,
        description,
        priceCoins,
        positionAccuracyM,
        stabilityMultiplier,
        windRejection,
        failureResistance,
        rthReliability,
        massGrams,
        defaultColorHex,
        antennaScale,
        visualStyle,
      );
}

class WorkshopPartsCatalog {
  static const List<MotorPart> defaultMotors = [
    MotorPart(
      id: 'motor_stock_2207',
      name: 'Motor Original 2207',
      description: 'Motor equilibrado que acompanha o drone de fábrica.',
      priceCoins: 0,
      thrustMultiplier: 1.0,
      batteryDrainMultiplier: 1.0,
      massMultiplier: 1.0,
      bellScale: 1.0,
      defaultColorHex: 0xFF90A4AE,
    ),
    MotorPart(
      id: 'motor_eco_2004',
      name: 'Motor Eco 2004',
      description: 'Mais eficiente e leve, prioriza autonomia de voo.',
      priceCoins: 180,
      thrustMultiplier: 0.92,
      batteryDrainMultiplier: 0.82,
      massMultiplier: 0.85,
      bellScale: 0.88,
      defaultColorHex: 0xFF4CAF50,
    ),
    MotorPart(
      id: 'motor_pro_2306',
      name: 'Motor Pro 2306',
      description: 'Empuxo reforçado para manobras precisas e resposta rápida.',
      priceCoins: 380,
      thrustMultiplier: 1.15,
      batteryDrainMultiplier: 1.05,
      massMultiplier: 1.02,
      bellScale: 1.08,
      defaultColorHex: 0xFF42A5F5,
    ),
    MotorPart(
      id: 'motor_turbo_2508',
      name: 'Motor Turbo 2508',
      description: 'Potência máxima para acelerações e corridas extremas.',
      priceCoins: 650,
      thrustMultiplier: 1.35,
      batteryDrainMultiplier: 1.28,
      massMultiplier: 1.15,
      bellScale: 1.20,
      defaultColorHex: 0xFFFF7043,
    ),
  ];

  static const List<PropellerPart> defaultPropellers = [
    PropellerPart(
      id: 'prop_3blade_std',
      name: 'Hélice 3 pás Padrão',
      description: 'Configuração padrão equilibrada para voo geral.',
      priceCoins: 0,
      bladeCount: 3,
      thrustMultiplier: 1.0,
      efficiencyMultiplier: 1.0,
      stabilityMultiplier: 1.0,
      defaultColorHex: 0xFF263238,
    ),
    PropellerPart(
      id: 'prop_2blade_eco',
      name: 'Hélice 2 pás Eco',
      description: 'Menor arrasto e maior eficiência energética.',
      priceCoins: 140,
      bladeCount: 2,
      thrustMultiplier: 0.92,
      efficiencyMultiplier: 1.15,
      stabilityMultiplier: 0.92,
      defaultColorHex: 0xFF66BB6A,
    ),
    PropellerPart(
      id: 'prop_4blade_torque',
      name: 'Hélice 4 pás Torque',
      description: 'Mais empuxo e estabilidade em acelerações fortes.',
      priceCoins: 280,
      bladeCount: 4,
      thrustMultiplier: 1.14,
      efficiencyMultiplier: 0.88,
      stabilityMultiplier: 1.08,
      defaultColorHex: 0xFFFFA726,
    ),
    PropellerPart(
      id: 'prop_ducted_stealth',
      name: 'Hélice Ducted Stealth',
      description:
          'Dutos reduzem ruído e aumentam estabilidade em baixa altura.',
      priceCoins: 320,
      bladeCount: 3,
      ducted: true,
      thrustMultiplier: 0.98,
      efficiencyMultiplier: 0.95,
      stabilityMultiplier: 1.18,
      defaultColorHex: 0xFF455A64,
    ),
  ];

  static const List<CameraPart> defaultCameras = [
    CameraPart(
      id: 'cam_analog_std',
      name: 'Câmera Analógica Padrão',
      description: 'Câmera analógica básica com latência previsível.',
      priceCoins: 0,
      lensType: CameraLensType.analog,
      fovBonusDeg: 0.0,
      noiseReduction: 0.0,
      nightVisionBoost: 0.0,
      massGrams: 18.0,
    ),
    CameraPart(
      id: 'cam_action_4k',
      name: 'Câmera Action 4K',
      description: 'Gravação 4K com campo de visão ampliado.',
      priceCoins: 260,
      lensType: CameraLensType.action4k,
      fovBonusDeg: 8.0,
      noiseReduction: 0.15,
      nightVisionBoost: 0.05,
      massGrams: 32.0,
    ),
    CameraPart(
      id: 'cam_cinema_gimbal',
      name: 'Câmera Cinema Gimbal',
      description: 'Estabilização cinematográfica e imagem limpa.',
      priceCoins: 420,
      lensType: CameraLensType.cinemaGimbal,
      fovBonusDeg: 4.0,
      noiseReduction: 0.28,
      nightVisionBoost: 0.10,
      massGrams: 85.0,
    ),
    CameraPart(
      id: 'cam_starlight_nv',
      name: 'Câmera Starlight NV',
      description: 'Visão noturna avançada para operações com pouca luz.',
      priceCoins: 550,
      lensType: CameraLensType.starlight,
      fovBonusDeg: 6.0,
      noiseReduction: 0.40,
      nightVisionBoost: 0.65,
      massGrams: 40.0,
    ),
  ];

  static const List<BatteryPart> defaultBatteries = [
    BatteryPart(
      id: 'battery_stock_3s',
      name: 'LiPo 3S Padrão',
      description: 'Bateria equilibrada que acompanha o drone de fábrica.',
      priceCoins: 0,
      capacityMultiplier: 1.0,
      massGrams: 0.0,
      dischargeMultiplier: 1.0,
      defaultColorHex: '#1E293B',
      packScale: 1.0,
      cellCount: 3,
      visualStyle: 'compact_lipo',
    ),
    BatteryPart(
      id: 'battery_lipo_4s_race',
      name: 'LiPo 4S Corrida HV',
      description: 'Descarga agressiva e resposta rápida para corridas.',
      priceCoins: 180,
      capacityMultiplier: 1.12,
      massGrams: 25.0,
      dischargeMultiplier: 1.15,
      defaultColorHex: '#F59E0B',
      packScale: 1.08,
      cellCount: 4,
      visualStyle: 'race_pack',
    ),
    BatteryPart(
      id: 'battery_lipo_6s_pro',
      name: 'LiPo 6S Pesada Pro',
      description: 'Pacote robusto com alta capacidade para voos exigentes.',
      priceCoins: 360,
      capacityMultiplier: 1.38,
      massGrams: 75.0,
      dischargeMultiplier: 1.08,
      defaultColorHex: '#EF4444',
      packScale: 1.24,
      cellCount: 6,
      visualStyle: 'heavy_6s',
    ),
    BatteryPart(
      id: 'battery_liion_lr',
      name: 'Li-Ion Longo Alcance',
      description: 'Células de alta autonomia para travessias longas.',
      priceCoins: 520,
      capacityMultiplier: 1.72,
      massGrams: 95.0,
      dischargeMultiplier: 0.85,
      defaultColorHex: '#10B981',
      packScale: 1.32,
      cellCount: 4,
      visualStyle: 'liion_cells',
    ),
  ];

  static const List<GpsPart> defaultGpsModules = [
    GpsPart(
      id: 'gps_basic',
      name: 'GPS Integrado',
      description: 'Módulo básico embutido, com precisão modesta.',
      priceCoins: 0,
      positionAccuracyM: 3.2,
      stabilityMultiplier: 1.0,
      windRejection: 0.0,
      failureResistance: 0.0,
      rthReliability: 0.6,
      massGrams: 0.0,
      defaultColorHex: '#64748B',
      antennaScale: 1.0,
      visualStyle: 'integrated',
    ),
    GpsPart(
      id: 'gps_m10_mini',
      name: 'GPS M10 Cerâmico',
      description: 'Antena cerâmica compacta com melhor fixação de satélites.',
      priceCoins: 200,
      positionAccuracyM: 1.6,
      stabilityMultiplier: 1.12,
      windRejection: 0.18,
      failureResistance: 0.35,
      rthReliability: 0.8,
      massGrams: 14.0,
      defaultColorHex: '#D97706',
      antennaScale: 1.08,
      visualStyle: 'ceramic_fin',
    ),
    GpsPart(
      id: 'gps_mast_pro',
      name: 'Torre GPS Pro',
      description: 'Mastro elevado que reduz interferências e melhora o RTH.',
      priceCoins: 380,
      positionAccuracyM: 0.9,
      stabilityMultiplier: 1.24,
      windRejection: 0.35,
      failureResistance: 0.65,
      rthReliability: 0.92,
      massGrams: 28.0,
      defaultColorHex: '#38BDF8',
      antennaScale: 1.2,
      visualStyle: 'mast_puck',
    ),
    GpsPart(
      id: 'gps_rtk_dual',
      name: 'RTK Banda Dupla Pro',
      description: 'Precisão centimétrica com dupla banda e RTH confiável.',
      priceCoins: 640,
      positionAccuracyM: 0.35,
      stabilityMultiplier: 1.36,
      windRejection: 0.52,
      failureResistance: 0.9,
      rthReliability: 0.99,
      massGrams: 42.0,
      defaultColorHex: '#FACC15',
      antennaScale: 1.3,
      visualStyle: 'rtk_dual',
    ),
  ];

  static const List<DecalStyle> defaultDecals = [
    DecalStyle(
      id: 'none',
      name: 'Sem adesivo',
      pattern: DecalPattern.none,
      defaultAccentHex: 0xFF00E5FF,
      priceCoins: 0,
    ),
    DecalStyle(
      id: 'stripes',
      name: 'Listras',
      pattern: DecalPattern.stripes,
      defaultAccentHex: 0xFFFFD166,
      priceCoins: 80,
    ),
    DecalStyle(
      id: 'carbon',
      name: 'Fibra de Carbono',
      pattern: DecalPattern.carbon,
      defaultAccentHex: 0xFF263238,
      priceCoins: 120,
    ),
    DecalStyle(
      id: 'cyber',
      name: 'Cyber',
      pattern: DecalPattern.cyber,
      defaultAccentHex: 0xFF00E5FF,
      priceCoins: 160,
    ),
    DecalStyle(
      id: 'hazard',
      name: 'Hazard',
      pattern: DecalPattern.hazard,
      defaultAccentHex: 0xFFFFC400,
      priceCoins: 140,
    ),
    DecalStyle(
      id: 'camo',
      name: 'Camuflado',
      pattern: DecalPattern.camo,
      defaultAccentHex: 0xFF4E5D3A,
      priceCoins: 180,
    ),
    DecalStyle(
      id: 'lightning',
      name: 'Relâmpago',
      pattern: DecalPattern.lightning,
      defaultAccentHex: 0xFFB388FF,
      priceCoins: 220,
    ),
  ];

  static List<MotorPart> _motors = defaultMotors;
  static List<PropellerPart> _propellers = defaultPropellers;
  static List<CameraPart> _cameras = defaultCameras;
  static List<BatteryPart> _batteries = defaultBatteries;
  static List<GpsPart> _gpsModules = defaultGpsModules;
  static List<DecalStyle> _decals = defaultDecals;

  static List<MotorPart> get motors => _motors;
  static List<PropellerPart> get propellers => _propellers;
  static List<CameraPart> get cameras => _cameras;
  static List<BatteryPart> get batteries => _batteries;
  static List<GpsPart> get gpsModules => _gpsModules;
  static List<DecalStyle> get decals => _decals;

  static void applyOverrides({
    List<MotorPart>? motors,
    List<PropellerPart>? propellers,
    List<CameraPart>? cameras,
    List<BatteryPart>? batteries,
    List<GpsPart>? gpsModules,
    List<DecalStyle>? decals,
  }) {
    if (motors != null && motors.isNotEmpty) {
      _motors = List<MotorPart>.unmodifiable(motors);
    }
    if (propellers != null && propellers.isNotEmpty) {
      _propellers = List<PropellerPart>.unmodifiable(propellers);
    }
    if (cameras != null && cameras.isNotEmpty) {
      _cameras = List<CameraPart>.unmodifiable(cameras);
    }
    if (batteries != null && batteries.isNotEmpty) {
      _batteries = List<BatteryPart>.unmodifiable(batteries);
    }
    if (gpsModules != null && gpsModules.isNotEmpty) {
      _gpsModules = List<GpsPart>.unmodifiable(gpsModules);
    }
    if (decals != null && decals.isNotEmpty) {
      _decals = List<DecalStyle>.unmodifiable(decals);
    }
  }

  static void resetToDefaults() {
    _motors = defaultMotors;
    _propellers = defaultPropellers;
    _cameras = defaultCameras;
    _batteries = defaultBatteries;
    _gpsModules = defaultGpsModules;
    _decals = defaultDecals;
  }

  static MotorPart? motorById(String id) {
    for (final motor in _motors) {
      if (motor.id == id) return motor;
    }
    return null;
  }

  static PropellerPart? propellerById(String id) {
    for (final propeller in _propellers) {
      if (propeller.id == id) return propeller;
    }
    return null;
  }

  static CameraPart? cameraById(String id) {
    for (final camera in _cameras) {
      if (camera.id == id) return camera;
    }
    return null;
  }

  static BatteryPart? batteryById(String id) {
    for (final battery in _batteries) {
      if (battery.id == id) return battery;
    }
    return null;
  }

  static GpsPart? gpsModuleById(String id) {
    for (final gps in _gpsModules) {
      if (gps.id == id) return gps;
    }
    return null;
  }

  static DecalStyle? decalById(String id) {
    for (final decal in _decals) {
      if (decal.id == id) return decal;
    }
    return null;
  }

  static Iterable<Object> get allParts sync* {
    yield* _motors;
    yield* _propellers;
    yield* _cameras;
    yield* _batteries;
    yield* _gpsModules;
    yield* _decals;
  }

  static int? priceOf(String partId) {
    final motor = motorById(partId);
    if (motor != null) return motor.priceCoins;
    final propeller = propellerById(partId);
    if (propeller != null) return propeller.priceCoins;
    final camera = cameraById(partId);
    if (camera != null) return camera.priceCoins;
    final battery = batteryById(partId);
    if (battery != null) return battery.priceCoins;
    final gps = gpsModuleById(partId);
    if (gps != null) return gps.priceCoins;
    final decal = decalById(partId);
    if (decal != null) return decal.priceCoins;
    return null;
  }

  static Set<String> get freePartIds => Set<String>.unmodifiable({
        for (final motor in _motors)
          if (motor.priceCoins <= 0) motor.id,
        for (final propeller in _propellers)
          if (propeller.priceCoins <= 0) propeller.id,
        for (final camera in _cameras)
          if (camera.priceCoins <= 0) camera.id,
        for (final battery in _batteries)
          if (battery.priceCoins <= 0) battery.id,
        for (final gps in _gpsModules)
          if (gps.priceCoins <= 0) gps.id,
        for (final decal in _decals)
          if (decal.priceCoins <= 0) decal.id,
      });
}

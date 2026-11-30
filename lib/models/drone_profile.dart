enum DroneProfileType { mini249g, proCine900g, fpvRacer }

/// Ajustes persistíveis da Garagem (aparência 3D, FOV FPV e tuning físico).
class DroneTuning {
  static const List<String> ledPalette = [
    '#00d4ff',
    '#00ff66',
    '#ff7a00',
    '#c04dff',
    '#ff2e4c',
    '#ffd166',
  ];

  static const List<String> armPalette = [
    '#181a1c',
    '#5c6773',
    '#d8e2ec',
    '#3b5239',
    '#8b1e24',
  ];

  static final RegExp _hexPattern = RegExp(r'^#[0-9a-fA-F]{6}$');

  final String ledColorHex;
  final String armColorHex;
  final double cameraFovDeg;
  final double weightMultiplier;
  final double batteryCapacityMultiplier;
  final String decalId;
  final int decalAccentHex;
  final String motorPartId;
  final int motorColorHex;
  final String propellerPartId;
  final int propellerColorHex;
  final String cameraPartId;
  final String batteryPartId;
  final String gpsPartId;

  const DroneTuning({
    this.ledColorHex = '#00d4ff',
    this.armColorHex = '#181a1c',
    this.cameraFovDeg = 64.0,
    this.weightMultiplier = 1.0,
    this.batteryCapacityMultiplier = 1.0,
    this.decalId = 'none',
    this.decalAccentHex = 0xFF00E5FF,
    this.motorPartId = 'motor_stock_2207',
    this.motorColorHex = 0xFF90A4AE,
    this.propellerPartId = 'prop_3blade_std',
    this.propellerColorHex = 0xFF263238,
    this.cameraPartId = 'cam_analog_std',
    this.batteryPartId = 'battery_stock_3s',
    this.gpsPartId = 'gps_basic',
  });

  static String _sanitizeHex(dynamic raw, String fallback) {
    if (raw is String && _hexPattern.hasMatch(raw)) {
      return raw.toLowerCase();
    }
    return fallback;
  }

  static String _sanitizeId(dynamic raw, String fallback) {
    if (raw is String && raw.trim().isNotEmpty) return raw.trim();
    return fallback;
  }

  static int _sanitizeColor(dynamic raw, int fallback) {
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

  DroneTuning copyWith({
    String? ledColorHex,
    String? armColorHex,
    double? cameraFovDeg,
    double? weightMultiplier,
    double? batteryCapacityMultiplier,
    String? decalId,
    int? decalAccentHex,
    String? motorPartId,
    int? motorColorHex,
    String? propellerPartId,
    int? propellerColorHex,
    String? cameraPartId,
    String? batteryPartId,
    String? gpsPartId,
  }) {
    return DroneTuning(
      ledColorHex: ledColorHex != null
          ? _sanitizeHex(ledColorHex, this.ledColorHex)
          : this.ledColorHex,
      armColorHex: armColorHex != null
          ? _sanitizeHex(armColorHex, this.armColorHex)
          : this.armColorHex,
      cameraFovDeg:
          (cameraFovDeg ?? this.cameraFovDeg).clamp(55.0, 105.0).toDouble(),
      weightMultiplier: (weightMultiplier ?? this.weightMultiplier)
          .clamp(0.80, 1.30)
          .toDouble(),
      batteryCapacityMultiplier:
          (batteryCapacityMultiplier ?? this.batteryCapacityMultiplier)
              .clamp(0.75, 1.50)
              .toDouble(),
      decalId:
          decalId != null ? _sanitizeId(decalId, this.decalId) : this.decalId,
      decalAccentHex: decalAccentHex != null
          ? _sanitizeColor(decalAccentHex, this.decalAccentHex)
          : this.decalAccentHex,
      motorPartId: motorPartId != null
          ? _sanitizeId(motorPartId, this.motorPartId)
          : this.motorPartId,
      motorColorHex: motorColorHex != null
          ? _sanitizeColor(motorColorHex, this.motorColorHex)
          : this.motorColorHex,
      propellerPartId: propellerPartId != null
          ? _sanitizeId(propellerPartId, this.propellerPartId)
          : this.propellerPartId,
      propellerColorHex: propellerColorHex != null
          ? _sanitizeColor(propellerColorHex, this.propellerColorHex)
          : this.propellerColorHex,
      cameraPartId: cameraPartId != null
          ? _sanitizeId(cameraPartId, this.cameraPartId)
          : this.cameraPartId,
      batteryPartId: batteryPartId != null
          ? _sanitizeId(batteryPartId, this.batteryPartId)
          : this.batteryPartId,
      gpsPartId: gpsPartId != null
          ? _sanitizeId(gpsPartId, this.gpsPartId)
          : this.gpsPartId,
    );
  }

  Map<String, dynamic> toJson() => {
        'ledColorHex': ledColorHex,
        'armColorHex': armColorHex,
        'cameraFovDeg': cameraFovDeg,
        'weightMultiplier': weightMultiplier,
        'batteryCapacityMultiplier': batteryCapacityMultiplier,
        'decalId': decalId,
        'decalAccentHex': decalAccentHex,
        'motorPartId': motorPartId,
        'motorColorHex': motorColorHex,
        'propellerPartId': propellerPartId,
        'propellerColorHex': propellerColorHex,
        'cameraPartId': cameraPartId,
        'batteryPartId': batteryPartId,
        'gpsPartId': gpsPartId,
      };

  factory DroneTuning.fromJson(Map<String, dynamic> json) {
    return DroneTuning(
      ledColorHex: _sanitizeHex(json['ledColorHex'], '#00d4ff'),
      armColorHex: _sanitizeHex(json['armColorHex'], '#181a1c'),
      cameraFovDeg:
          (json['cameraFovDeg'] as num?)?.toDouble().clamp(55.0, 105.0) ?? 64.0,
      weightMultiplier:
          (json['weightMultiplier'] as num?)?.toDouble().clamp(0.80, 1.30) ??
              1.0,
      batteryCapacityMultiplier: (json['batteryCapacityMultiplier'] as num?)
              ?.toDouble()
              .clamp(0.75, 1.50) ??
          1.0,
      decalId: _sanitizeId(json['decalId'], 'none'),
      decalAccentHex: _sanitizeColor(json['decalAccentHex'], 0xFF00E5FF),
      motorPartId: _sanitizeId(json['motorPartId'], 'motor_stock_2207'),
      motorColorHex: _sanitizeColor(json['motorColorHex'], 0xFF90A4AE),
      propellerPartId: _sanitizeId(json['propellerPartId'], 'prop_3blade_std'),
      propellerColorHex: _sanitizeColor(json['propellerColorHex'], 0xFF263238),
      cameraPartId: _sanitizeId(json['cameraPartId'], 'cam_analog_std'),
      batteryPartId: _sanitizeId(json['batteryPartId'], 'battery_stock_3s'),
      gpsPartId: _sanitizeId(json['gpsPartId'], 'gps_basic'),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DroneTuning &&
          runtimeType == other.runtimeType &&
          ledColorHex == other.ledColorHex &&
          armColorHex == other.armColorHex &&
          cameraFovDeg == other.cameraFovDeg &&
          weightMultiplier == other.weightMultiplier &&
          batteryCapacityMultiplier == other.batteryCapacityMultiplier &&
          decalId == other.decalId &&
          decalAccentHex == other.decalAccentHex &&
          motorPartId == other.motorPartId &&
          motorColorHex == other.motorColorHex &&
          propellerPartId == other.propellerPartId &&
          propellerColorHex == other.propellerColorHex &&
          cameraPartId == other.cameraPartId &&
          batteryPartId == other.batteryPartId &&
          gpsPartId == other.gpsPartId;

  @override
  int get hashCode => Object.hash(
        ledColorHex,
        armColorHex,
        cameraFovDeg,
        weightMultiplier,
        batteryCapacityMultiplier,
        decalId,
        decalAccentHex,
        motorPartId,
        motorColorHex,
        propellerPartId,
        propellerColorHex,
        cameraPartId,
        batteryPartId,
        gpsPartId,
      );
}

class DroneProfile {
  final DroneProfileType type;
  final String name;
  final double weightGrams;
  final double maxSpeedKmh;
  final double accelerationMs2;
  final double maxAscentMs;
  final double maxDescentMs;
  final int batteryMinutes;
  final double baseDrainPerSecond;
  final double windSensitivity;

  const DroneProfile({
    required this.type,
    required this.name,
    required this.weightGrams,
    required this.maxSpeedKmh,
    required this.accelerationMs2,
    required this.maxAscentMs,
    required this.maxDescentMs,
    required this.batteryMinutes,
    required this.baseDrainPerSecond,
    required this.windSensitivity,
  });

  static const DroneProfile mini249g = DroneProfile(
    type: DroneProfileType.mini249g,
    name: 'Mini 249g',
    weightGrams: 249,
    maxSpeedKmh: 46,
    accelerationMs2: 3.0,
    maxAscentMs: 5.0,
    maxDescentMs: 3.5,
    batteryMinutes: 25,
    baseDrainPerSecond: 100.0 / (25 * 60),
    windSensitivity: 1.5,
  );

  static const DroneProfile proCine900g = DroneProfile(
    type: DroneProfileType.proCine900g,
    name: 'Pro Cine 900g',
    weightGrams: 900,
    maxSpeedKmh: 54,
    accelerationMs2: 2.0,
    maxAscentMs: 6.0,
    maxDescentMs: 3.0,
    batteryMinutes: 30,
    baseDrainPerSecond: 100.0 / (30 * 60),
    windSensitivity: 0.6,
  );

  static const DroneProfile fpvRacer = DroneProfile(
    type: DroneProfileType.fpvRacer,
    name: 'FPV Racer',
    weightGrams: 580,
    maxSpeedKmh: 110,
    accelerationMs2: 8.0,
    maxAscentMs: 10.0,
    maxDescentMs: 8.0,
    batteryMinutes: 8,
    baseDrainPerSecond: 100.0 / (8 * 60),
    windSensitivity: 1.0,
  );

  static const List<DroneProfile> all = [mini249g, proCine900g, fpvRacer];
}

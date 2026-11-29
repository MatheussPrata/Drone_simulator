import 'dart:math' as math;

/// Presets climáticos disponíveis para simulação atmosférica.
enum WeatherPreset {
  clear,
  windy,
  rainy,
  foggy,
  storm;

  String get labelPt {
    switch (this) {
      case WeatherPreset.clear:
        return 'Céu Limpo';
      case WeatherPreset.windy:
        return 'Ventoso';
      case WeatherPreset.rainy:
        return 'Chuva';
      case WeatherPreset.foggy:
        return 'Neblina';
      case WeatherPreset.storm:
        return 'Tempestade';
    }
  }
}

/// Perfil climático com modelagem de vento por altitude, rajadas,
/// efeito de corredor/esteira e opções de falhas realistas.
class WeatherProfile {
  final WeatherPreset preset;
  final double baseWindMs;
  final double windDirectionDeg;
  final double altitudeWindFactor;
  final double gustIntensity;
  final double rainIntensity;
  final double fogDensity;
  final bool realisticFailuresEnabled;
  final bool gpsLossEnabled;
  final bool criticalBatteryRthEnabled;

  const WeatherProfile({
    this.preset = WeatherPreset.clear,
    this.baseWindMs = 1.5,
    this.windDirectionDeg = 45.0,
    this.altitudeWindFactor = 0.012,
    this.gustIntensity = 0.15,
    this.rainIntensity = 0.0,
    this.fogDensity = 0.0,
    this.realisticFailuresEnabled = false,
    this.gpsLossEnabled = false,
    this.criticalBatteryRthEnabled = false,
  });

  factory WeatherProfile.forPreset(
    WeatherPreset preset, {
    bool realisticFailuresEnabled = false,
    bool gpsLossEnabled = false,
    bool criticalBatteryRthEnabled = false,
  }) {
    switch (preset) {
      case WeatherPreset.clear:
        return WeatherProfile(
          preset: WeatherPreset.clear,
          baseWindMs: 1.5,
          windDirectionDeg: 45.0,
          altitudeWindFactor: 0.010,
          gustIntensity: 0.12,
          rainIntensity: 0.0,
          fogDensity: 0.0,
          realisticFailuresEnabled: realisticFailuresEnabled,
          gpsLossEnabled: gpsLossEnabled,
          criticalBatteryRthEnabled: criticalBatteryRthEnabled,
        );
      case WeatherPreset.windy:
        return WeatherProfile(
          preset: WeatherPreset.windy,
          baseWindMs: 7.5,
          windDirectionDeg: 110.0,
          altitudeWindFactor: 0.020,
          gustIntensity: 0.65,
          rainIntensity: 0.0,
          fogDensity: 0.08,
          realisticFailuresEnabled: realisticFailuresEnabled,
          gpsLossEnabled: gpsLossEnabled,
          criticalBatteryRthEnabled: criticalBatteryRthEnabled,
        );
      case WeatherPreset.rainy:
        return WeatherProfile(
          preset: WeatherPreset.rainy,
          baseWindMs: 5.0,
          windDirectionDeg: 200.0,
          altitudeWindFactor: 0.016,
          gustIntensity: 0.45,
          rainIntensity: 0.70,
          fogDensity: 0.30,
          realisticFailuresEnabled: realisticFailuresEnabled,
          gpsLossEnabled: gpsLossEnabled,
          criticalBatteryRthEnabled: criticalBatteryRthEnabled,
        );
      case WeatherPreset.foggy:
        return WeatherProfile(
          preset: WeatherPreset.foggy,
          baseWindMs: 2.2,
          windDirectionDeg: 315.0,
          altitudeWindFactor: 0.010,
          gustIntensity: 0.20,
          rainIntensity: 0.05,
          fogDensity: 0.85,
          realisticFailuresEnabled: realisticFailuresEnabled,
          gpsLossEnabled: gpsLossEnabled,
          criticalBatteryRthEnabled: criticalBatteryRthEnabled,
        );
      case WeatherPreset.storm:
        return WeatherProfile(
          preset: WeatherPreset.storm,
          baseWindMs: 12.0,
          windDirectionDeg: 245.0,
          altitudeWindFactor: 0.025,
          gustIntensity: 0.95,
          rainIntensity: 1.0,
          fogDensity: 0.55,
          realisticFailuresEnabled: realisticFailuresEnabled,
          gpsLossEnabled: gpsLossEnabled,
          criticalBatteryRthEnabled: criticalBatteryRthEnabled,
        );
    }
  }

  /// Calcula o vetor de vento 3D `(wx, wy, wz)` em m/s na convenção ENU
  /// (`0° = Norte (+Y)`, `90° = Leste (+X)`), combinando vento base com
  /// ganho por altitude, rajadas senoidais determinísticas e efeito de corredor/esteira.
  ({double wx, double wy, double wz}) computeWindVector({
    required double x,
    required double y,
    required double z,
    required double timeSec,
    double corridorFactor = 0.0,
  }) {
    final safeZ = math.max(0.0, z);
    final safeCorridor = corridorFactor.clamp(0.0, 1.0).toDouble();

    // Vento aumenta com a altitude (com teto defensivo para altitudes extremas).
    final altitudeScale =
        (1.0 + safeZ * altitudeWindFactor).clamp(1.0, 3.0).toDouble();

    // Rajadas senoidais determinísticas dependentes do tempo e da posição.
    final spatialPhase = x * 0.035 + y * 0.028 + safeZ * 0.04;
    final primaryGust = math.sin(timeSec * 0.75 + spatialPhase);
    final secondaryGust = math.cos(timeSec * 1.65 - spatialPhase * 0.7);
    final gustWave = 0.65 * primaryGust + 0.35 * secondaryGust;
    final gustContribution = baseWindMs * gustIntensity * 0.55 * gustWave;

    // Efeito Venturi/corredor entre prédios acelera o fluxo horizontal e gera esteira.
    final corridorGain = 1.0 + safeCorridor * 0.45;
    final horizontalSpeed =
        math.max(0.0, (baseWindMs * altitudeScale + gustContribution) * corridorGain);

    // Pequena oscilação direcional durante rajadas e turbulência de corredor.
    final dirShiftDeg =
        (gustIntensity * 12.0 + safeCorridor * 10.0) * math.sin(timeSec * 0.45 + spatialPhase * 0.5);
    final dirRad = (windDirectionDeg + dirShiftDeg) * math.pi / 180.0;

    final wx = horizontalSpeed * math.sin(dirRad);
    final wy = horizontalSpeed * math.cos(dirRad);

    // Componente vertical (correntes ascendentes/descendentes e esteira de obstáculos).
    final verticalTurbulence =
        math.sin(timeSec * 1.35 + x * 0.05 - y * 0.05) *
            (0.35 * gustIntensity + 0.65 * safeCorridor);
    final wz = (baseWindMs * 0.14 + 0.8 * safeCorridor) * verticalTurbulence;

    return (wx: wx, wy: wy, wz: wz);
  }

  WeatherProfile copyWith({
    WeatherPreset? preset,
    double? baseWindMs,
    double? windDirectionDeg,
    double? altitudeWindFactor,
    double? gustIntensity,
    double? rainIntensity,
    double? fogDensity,
    bool? realisticFailuresEnabled,
    bool? gpsLossEnabled,
    bool? criticalBatteryRthEnabled,
  }) {
    return WeatherProfile(
      preset: preset ?? this.preset,
      baseWindMs: (baseWindMs ?? this.baseWindMs).clamp(0.0, 30.0).toDouble(),
      windDirectionDeg: ((windDirectionDeg ?? this.windDirectionDeg) % 360.0 + 360.0) % 360.0,
      altitudeWindFactor: (altitudeWindFactor ?? this.altitudeWindFactor)
          .clamp(0.0, 0.1)
          .toDouble(),
      gustIntensity:
          (gustIntensity ?? this.gustIntensity).clamp(0.0, 1.0).toDouble(),
      rainIntensity:
          (rainIntensity ?? this.rainIntensity).clamp(0.0, 1.0).toDouble(),
      fogDensity: (fogDensity ?? this.fogDensity).clamp(0.0, 1.0).toDouble(),
      realisticFailuresEnabled:
          realisticFailuresEnabled ?? this.realisticFailuresEnabled,
      gpsLossEnabled: gpsLossEnabled ?? this.gpsLossEnabled,
      criticalBatteryRthEnabled:
          criticalBatteryRthEnabled ?? this.criticalBatteryRthEnabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'preset': preset.name,
        'baseWindMs': baseWindMs,
        'windDirectionDeg': windDirectionDeg,
        'altitudeWindFactor': altitudeWindFactor,
        'gustIntensity': gustIntensity,
        'rainIntensity': rainIntensity,
        'fogDensity': fogDensity,
        'realisticFailuresEnabled': realisticFailuresEnabled,
        'gpsLossEnabled': gpsLossEnabled,
        'criticalBatteryRthEnabled': criticalBatteryRthEnabled,
      };

  factory WeatherProfile.fromJson(Map<String, dynamic> json) {
    final presetName = json['preset'];
    final preset = WeatherPreset.values.firstWhere(
      (e) => e.name == presetName,
      orElse: () => WeatherPreset.clear,
    );
    final defaults = WeatherProfile.forPreset(preset);

    final rawDir = (json['windDirectionDeg'] as num?)?.toDouble();
    final normalizedDir = rawDir != null
        ? ((rawDir % 360.0) + 360.0) % 360.0
        : defaults.windDirectionDeg;

    return WeatherProfile(
      preset: preset,
      baseWindMs: (json['baseWindMs'] as num?)
              ?.toDouble()
              .clamp(0.0, 30.0) ??
          defaults.baseWindMs,
      windDirectionDeg: normalizedDir,
      altitudeWindFactor: (json['altitudeWindFactor'] as num?)
              ?.toDouble()
              .clamp(0.0, 0.1) ??
          defaults.altitudeWindFactor,
      gustIntensity: (json['gustIntensity'] as num?)
              ?.toDouble()
              .clamp(0.0, 1.0) ??
          defaults.gustIntensity,
      rainIntensity: (json['rainIntensity'] as num?)
              ?.toDouble()
              .clamp(0.0, 1.0) ??
          defaults.rainIntensity,
      fogDensity: (json['fogDensity'] as num?)
              ?.toDouble()
              .clamp(0.0, 1.0) ??
          defaults.fogDensity,
      realisticFailuresEnabled: json['realisticFailuresEnabled'] is bool
          ? json['realisticFailuresEnabled'] as bool
          : false,
      gpsLossEnabled: json['gpsLossEnabled'] is bool
          ? json['gpsLossEnabled'] as bool
          : false,
      criticalBatteryRthEnabled: json['criticalBatteryRthEnabled'] is bool
          ? json['criticalBatteryRthEnabled'] as bool
          : false,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WeatherProfile &&
          runtimeType == other.runtimeType &&
          preset == other.preset &&
          baseWindMs == other.baseWindMs &&
          windDirectionDeg == other.windDirectionDeg &&
          altitudeWindFactor == other.altitudeWindFactor &&
          gustIntensity == other.gustIntensity &&
          rainIntensity == other.rainIntensity &&
          fogDensity == other.fogDensity &&
          realisticFailuresEnabled == other.realisticFailuresEnabled &&
          gpsLossEnabled == other.gpsLossEnabled &&
          criticalBatteryRthEnabled == other.criticalBatteryRthEnabled;

  @override
  int get hashCode => Object.hash(
        preset,
        baseWindMs,
        windDirectionDeg,
        altitudeWindFactor,
        gustIntensity,
        rainIntensity,
        fogDensity,
        realisticFailuresEnabled,
        gpsLossEnabled,
        criticalBatteryRthEnabled,
      );
}

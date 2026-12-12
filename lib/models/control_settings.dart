/// Modos de mapeamento dos sticks virtuais e controles físicos.
enum StickMode {
  mode1,
  mode2,
  mode3;

  String get labelPt {
    switch (this) {
      case StickMode.mode1:
        return 'Modo 1';
      case StickMode.mode2:
        return 'Modo 2';
      case StickMode.mode3:
        return 'Modo 3';
    }
  }

  String get descriptionPt {
    switch (this) {
      case StickMode.mode1:
        return 'Esq: Arfagem / Guinada · Dir: Acelerador / Rolagem';
      case StickMode.mode2:
        return 'Esq: Acelerador / Guinada · Dir: Arfagem / Rolagem (Padrão)';
      case StickMode.mode3:
        return 'Esq: Arfagem / Rolagem · Dir: Acelerador / Guinada';
    }
  }
}

/// Configurações independentes de volume do mixer de áudio.
class AudioMixerSettings {
  final double motorsVolume;
  final double effectsVolume;
  final double ambientVolume;

  const AudioMixerSettings({
    this.motorsVolume = 1.0,
    this.effectsVolume = 1.0,
    this.ambientVolume = 1.0,
  });

  AudioMixerSettings copyWith({
    double? motorsVolume,
    double? effectsVolume,
    double? ambientVolume,
  }) {
    return AudioMixerSettings(
      motorsVolume:
          (motorsVolume ?? this.motorsVolume).clamp(0.0, 1.0).toDouble(),
      effectsVolume:
          (effectsVolume ?? this.effectsVolume).clamp(0.0, 1.0).toDouble(),
      ambientVolume:
          (ambientVolume ?? this.ambientVolume).clamp(0.0, 1.0).toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
        'motorsVolume': motorsVolume,
        'effectsVolume': effectsVolume,
        'ambientVolume': ambientVolume,
      };

  factory AudioMixerSettings.fromJson(Map<String, dynamic> json) {
    return AudioMixerSettings(
      motorsVolume:
          (json['motorsVolume'] as num?)?.toDouble().clamp(0.0, 1.0) ?? 1.0,
      effectsVolume:
          (json['effectsVolume'] as num?)?.toDouble().clamp(0.0, 1.0) ?? 1.0,
      ambientVolume:
          (json['ambientVolume'] as num?)?.toDouble().clamp(0.0, 1.0) ?? 1.0,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AudioMixerSettings &&
          runtimeType == other.runtimeType &&
          motorsVolume == other.motorsVolume &&
          effectsVolume == other.effectsVolume &&
          ambientVolume == other.ambientVolume;

  @override
  int get hashCode => Object.hash(motorsVolume, effectsVolume, ambientVolume);
}

/// Configurações de efeitos visuais na cena 3D e na câmera FPV.
class VisualEffectsSettings {
  final bool fpvLensEffect;
  final bool trailsEnabled;
  final bool windParticlesEnabled;

  const VisualEffectsSettings({
    this.fpvLensEffect = true,
    this.trailsEnabled = true,
    this.windParticlesEnabled = true,
  });

  VisualEffectsSettings copyWith({
    bool? fpvLensEffect,
    bool? trailsEnabled,
    bool? windParticlesEnabled,
  }) {
    return VisualEffectsSettings(
      fpvLensEffect: fpvLensEffect ?? this.fpvLensEffect,
      trailsEnabled: trailsEnabled ?? this.trailsEnabled,
      windParticlesEnabled: windParticlesEnabled ?? this.windParticlesEnabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'fpvLensEffect': fpvLensEffect,
        'trailsEnabled': trailsEnabled,
        'windParticlesEnabled': windParticlesEnabled,
      };

  factory VisualEffectsSettings.fromJson(Map<String, dynamic> json) {
    return VisualEffectsSettings(
      fpvLensEffect: json['fpvLensEffect'] is bool
          ? json['fpvLensEffect'] as bool
          : true,
      trailsEnabled: json['trailsEnabled'] is bool
          ? json['trailsEnabled'] as bool
          : true,
      windParticlesEnabled: json['windParticlesEnabled'] is bool
          ? json['windParticlesEnabled'] as bool
          : true,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VisualEffectsSettings &&
          runtimeType == other.runtimeType &&
          fpvLensEffect == other.fpvLensEffect &&
          trailsEnabled == other.trailsEnabled &&
          windParticlesEnabled == other.windParticlesEnabled;

  @override
  int get hashCode =>
      Object.hash(fpvLensEffect, trailsEnabled, windParticlesEnabled);
}

/// Configurações completas de controles, mixer de áudio, efeitos visuais e gamepad.
class ControlSettings {
  static const double minJoystickSizeScale = 0.7;
  static const double maxJoystickSizeScale = 1.35;
  static const double minJoystickOpacity = 0.35;
  static const double maxJoystickOpacity = 1.0;
  static const double minDeadzone = 0.0;
  static const double maxDeadzone = 0.25;

  final StickMode stickMode;
  final double joystickSizeScale;
  final double joystickOpacity;
  final double deadzone;
  final bool invertThrottle;
  final bool invertYaw;
  final bool invertPitch;
  final bool invertRoll;
  final AudioMixerSettings audioMixer;
  final VisualEffectsSettings visualEffects;
  final Map<String, double> gamepadCalibrationOffsets;
  final Map<String, String> gamepadButtonOverrides;

  const ControlSettings({
    this.stickMode = StickMode.mode2,
    this.joystickSizeScale = 1.0,
    this.joystickOpacity = 0.70,
    this.deadzone = 0.08,
    this.invertThrottle = false,
    this.invertYaw = false,
    this.invertPitch = false,
    this.invertRoll = false,
    this.audioMixer = const AudioMixerSettings(),
    this.visualEffects = const VisualEffectsSettings(),
    this.gamepadCalibrationOffsets = const {},
    this.gamepadButtonOverrides = const {},
  });

  ControlSettings copyWith({
    StickMode? stickMode,
    double? joystickSizeScale,
    double? joystickOpacity,
    double? deadzone,
    bool? invertThrottle,
    bool? invertYaw,
    bool? invertPitch,
    bool? invertRoll,
    AudioMixerSettings? audioMixer,
    VisualEffectsSettings? visualEffects,
    Map<String, double>? gamepadCalibrationOffsets,
    Map<String, String>? gamepadButtonOverrides,
  }) {
    return ControlSettings(
      stickMode: stickMode ?? this.stickMode,
      joystickSizeScale: (joystickSizeScale ?? this.joystickSizeScale)
          .clamp(minJoystickSizeScale, maxJoystickSizeScale)
          .toDouble(),
      joystickOpacity: (joystickOpacity ?? this.joystickOpacity)
          .clamp(minJoystickOpacity, maxJoystickOpacity)
          .toDouble(),
      deadzone: (deadzone ?? this.deadzone)
          .clamp(minDeadzone, maxDeadzone)
          .toDouble(),
      invertThrottle: invertThrottle ?? this.invertThrottle,
      invertYaw: invertYaw ?? this.invertYaw,
      invertPitch: invertPitch ?? this.invertPitch,
      invertRoll: invertRoll ?? this.invertRoll,
      audioMixer: audioMixer ?? this.audioMixer,
      visualEffects: visualEffects ?? this.visualEffects,
      gamepadCalibrationOffsets: gamepadCalibrationOffsets != null
          ? Map<String, double>.unmodifiable(
              _sanitizeCalibrationOffsets(gamepadCalibrationOffsets),
            )
          : this.gamepadCalibrationOffsets,
      gamepadButtonOverrides: gamepadButtonOverrides != null
          ? Map<String, String>.unmodifiable(
              Map<String, String>.from(gamepadButtonOverrides),
            )
          : this.gamepadButtonOverrides,
    );
  }

  Map<String, dynamic> toJson() => {
        'stickMode': stickMode.name,
        'joystickSizeScale': joystickSizeScale,
        'joystickOpacity': joystickOpacity,
        'deadzone': deadzone,
        'invertThrottle': invertThrottle,
        'invertYaw': invertYaw,
        'invertPitch': invertPitch,
        'invertRoll': invertRoll,
        'audioMixer': audioMixer.toJson(),
        'visualEffects': visualEffects.toJson(),
        'gamepadCalibrationOffsets':
            Map<String, double>.from(gamepadCalibrationOffsets),
        'gamepadButtonOverrides':
            Map<String, String>.from(gamepadButtonOverrides),
      };

  factory ControlSettings.fromJson(Map<String, dynamic> json) {
    final modeName = json['stickMode'];
    final mode = StickMode.values.firstWhere(
      (e) => e.name == modeName,
      orElse: () => StickMode.mode2,
    );

    final rawAudio = json['audioMixer'];
    final audioMixer = rawAudio is Map<String, dynamic>
        ? AudioMixerSettings.fromJson(rawAudio)
        : rawAudio is Map
            ? AudioMixerSettings.fromJson(Map<String, dynamic>.from(rawAudio))
            : const AudioMixerSettings();

    final rawVisual = json['visualEffects'];
    final visualEffects = rawVisual is Map<String, dynamic>
        ? VisualEffectsSettings.fromJson(rawVisual)
        : rawVisual is Map
            ? VisualEffectsSettings.fromJson(
                Map<String, dynamic>.from(rawVisual),
              )
            : const VisualEffectsSettings();

    final offsets = <String, double>{};
    final rawOffsets = json['gamepadCalibrationOffsets'];
    if (rawOffsets is Map) {
      for (final entry in rawOffsets.entries) {
        final key = entry.key;
        final value = entry.value;
        if (key is String && value is num && value.isFinite) {
          offsets[key] = value.toDouble().clamp(-0.5, 0.5).toDouble();
        }
      }
    }

    final overrides = <String, String>{};
    final rawOverrides = json['gamepadButtonOverrides'];
    if (rawOverrides is Map) {
      for (final entry in rawOverrides.entries) {
        final key = entry.key;
        final value = entry.value;
        if (key is String && value is String && value.trim().isNotEmpty) {
          overrides[key] = value.trim();
        }
      }
    }

    return ControlSettings(
      stickMode: mode,
      joystickSizeScale: (json['joystickSizeScale'] as num?)
              ?.toDouble()
              .clamp(minJoystickSizeScale, maxJoystickSizeScale) ??
          1.0,
      joystickOpacity: (json['joystickOpacity'] as num?)
              ?.toDouble()
              .clamp(minJoystickOpacity, maxJoystickOpacity) ??
          0.70,
      deadzone: (json['deadzone'] as num?)
              ?.toDouble()
              .clamp(minDeadzone, maxDeadzone) ??
          0.08,
      invertThrottle: json['invertThrottle'] is bool
          ? json['invertThrottle'] as bool
          : false,
      invertYaw:
          json['invertYaw'] is bool ? json['invertYaw'] as bool : false,
      invertPitch:
          json['invertPitch'] is bool ? json['invertPitch'] as bool : false,
      invertRoll:
          json['invertRoll'] is bool ? json['invertRoll'] as bool : false,
      audioMixer: audioMixer,
      visualEffects: visualEffects,
      gamepadCalibrationOffsets: Map<String, double>.unmodifiable(offsets),
      gamepadButtonOverrides: Map<String, String>.unmodifiable(overrides),
    );
  }

  static Map<String, double> _sanitizeCalibrationOffsets(
    Map<String, double> source,
  ) {
    final result = <String, double>{};
    for (final entry in source.entries) {
      if (entry.value.isFinite) {
        result[entry.key] = entry.value.clamp(-0.5, 0.5).toDouble();
      }
    }
    return result;
  }

  static bool _mapEquals<K, V>(Map<K, V> a, Map<K, V> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key) || b[entry.key] != entry.value) {
        return false;
      }
    }
    return true;
  }

  static int _mapHash<K extends Comparable<Object>, V>(Map<K, V> map) {
    final keys = map.keys.toList()..sort();
    return Object.hashAll(
      keys.map((k) => Object.hash(k, map[k])),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ControlSettings &&
          runtimeType == other.runtimeType &&
          stickMode == other.stickMode &&
          joystickSizeScale == other.joystickSizeScale &&
          joystickOpacity == other.joystickOpacity &&
          deadzone == other.deadzone &&
          invertThrottle == other.invertThrottle &&
          invertYaw == other.invertYaw &&
          invertPitch == other.invertPitch &&
          invertRoll == other.invertRoll &&
          audioMixer == other.audioMixer &&
          visualEffects == other.visualEffects &&
          _mapEquals(
            gamepadCalibrationOffsets,
            other.gamepadCalibrationOffsets,
          ) &&
          _mapEquals(gamepadButtonOverrides, other.gamepadButtonOverrides);

  @override
  int get hashCode => Object.hash(
        stickMode,
        joystickSizeScale,
        joystickOpacity,
        deadzone,
        invertThrottle,
        invertYaw,
        invertPitch,
        invertRoll,
        audioMixer,
        visualEffects,
        _mapHash(gamepadCalibrationOffsets),
        _mapHash(gamepadButtonOverrides),
      );
}

/// Converte eixos físicos/virtuais dos dois sticks em comandos de voo
/// (`throttle`, `yaw`, `pitch`, `roll`) conforme o [StickMode] e inversões.
({double throttle, double yaw, double pitch, double roll}) mapStickAxes({
  required StickMode mode,
  required double leftX,
  required double leftY,
  required double rightX,
  required double rightY,
  bool invertThrottle = false,
  bool invertYaw = false,
  bool invertPitch = false,
  bool invertRoll = false,
}) {
  double throttle;
  double yaw;
  double pitch;
  double roll;

  switch (mode) {
    case StickMode.mode2:
      throttle = leftY;
      yaw = leftX;
      pitch = rightY;
      roll = rightX;
    case StickMode.mode1:
      pitch = leftY;
      yaw = leftX;
      throttle = rightY;
      roll = rightX;
    case StickMode.mode3:
      pitch = leftY;
      roll = leftX;
      throttle = rightY;
      yaw = rightX;
  }

  double applyInvert(double value, bool invert) {
    if (!invert) return value;
    return value == 0.0 ? 0.0 : -value;
  }

  return (
    throttle: applyInvert(throttle, invertThrottle),
    yaw: applyInvert(yaw, invertYaw),
    pitch: applyInvert(pitch, invertPitch),
    roll: applyInvert(roll, invertRoll),
  );
}

import 'dart:math' as math;

import 'package:drone_simulator/models/drone_profile.dart';
import 'package:drone_simulator/models/workshop.dart';
import 'package:drone_simulator/models/workshop_parts.dart';

/// Modos de voo reais suportados pelo controlador em cascata.
enum FlightControlMode {
  /// Estabilizado (estilo DJI Normal): auto-nivelamento + Altitude Hold.
  stabilized,

  /// Esportivo: maior inclinação máxima (45°), aceleração agressiva, menor amortecimento.
  sport,

  /// Acro / FPV Manual: controle direto de taxas angulares (deg/s) e empuxo manual.
  acro,
}

/// Presets de sensibilidade/agilidade para o modo Acro.
enum AcroRatePreset { smooth, standard, freestyle, pureAcro }

/// Configuração ajustável do modo Acro para pilotagem confortável em touch/FPV.
class AcroSettings {
  final AcroRatePreset preset;
  final double maxRateDegPerSec;
  final double expo;
  final double horizonAssist;
  final double fpvUptiltDeg;
  final bool coordinatedTurn;
  final bool floatingJoysticks;
  final bool manualAcroThrottle;

  const AcroSettings({
    this.preset = AcroRatePreset.standard,
    this.maxRateDegPerSec = 175.0,
    this.expo = 0.50,
    this.horizonAssist = 0.48,
    this.fpvUptiltDeg = 10.0,
    this.coordinatedTurn = true,
    this.floatingJoysticks = false,
    this.manualAcroThrottle = false,
  });

  factory AcroSettings.forPreset(
    AcroRatePreset preset, {
    double? expo,
    double? horizonAssist,
    double? fpvUptiltDeg,
    bool? coordinatedTurn,
    bool? floatingJoysticks,
    bool? manualAcroThrottle,
  }) {
    final defaultRate = switch (preset) {
      AcroRatePreset.smooth => 135.0,
      AcroRatePreset.standard => 175.0,
      AcroRatePreset.freestyle => 310.0,
      // Acro Puro: rates estilo Betaflight, sem assistência de horizonte.
      AcroRatePreset.pureAcro => 750.0,
    };
    final defaultAssist = switch (preset) {
      AcroRatePreset.smooth => 0.58,
      AcroRatePreset.standard => 0.48,
      AcroRatePreset.freestyle => 0.42,
      AcroRatePreset.pureAcro => 0.0,
    };
    final defaultUptilt = switch (preset) {
      AcroRatePreset.smooth => 8.0,
      AcroRatePreset.standard => 10.0,
      AcroRatePreset.freestyle => 14.0,
      AcroRatePreset.pureAcro => 25.0,
    };
    return AcroSettings(
      preset: preset,
      maxRateDegPerSec: defaultRate,
      // Expo 0.73 no Acro Puro: sensibilidade no centro ~200°/s
      // (750 * (1 - 0.73)), como nas Actual Rates do Betaflight.
      expo: expo ??
          switch (preset) {
            AcroRatePreset.pureAcro => 0.73,
            AcroRatePreset.freestyle => 0.55,
            _ => 0.50,
          },
      horizonAssist: horizonAssist ?? defaultAssist,
      fpvUptiltDeg: fpvUptiltDeg ?? defaultUptilt,
      coordinatedTurn: coordinatedTurn ?? preset != AcroRatePreset.pureAcro,
      floatingJoysticks: floatingJoysticks ?? false,
      manualAcroThrottle:
          manualAcroThrottle ?? preset == AcroRatePreset.pureAcro,
    );
  }

  AcroSettings copyWith({
    AcroRatePreset? preset,
    double? maxRateDegPerSec,
    double? expo,
    double? horizonAssist,
    double? fpvUptiltDeg,
    bool? coordinatedTurn,
    bool? floatingJoysticks,
    bool? manualAcroThrottle,
  }) {
    return AcroSettings(
      preset: preset ?? this.preset,
      maxRateDegPerSec: maxRateDegPerSec ?? this.maxRateDegPerSec,
      expo: expo ?? this.expo,
      horizonAssist: horizonAssist ?? this.horizonAssist,
      fpvUptiltDeg: fpvUptiltDeg ?? this.fpvUptiltDeg,
      coordinatedTurn: coordinatedTurn ?? this.coordinatedTurn,
      floatingJoysticks: floatingJoysticks ?? this.floatingJoysticks,
      manualAcroThrottle: manualAcroThrottle ?? this.manualAcroThrottle,
    );
  }

  Map<String, dynamic> toJson() => {
        'preset': preset.name,
        'maxRateDegPerSec': maxRateDegPerSec,
        'expo': expo,
        'horizonAssist': horizonAssist,
        'fpvUptiltDeg': fpvUptiltDeg,
        'coordinatedTurn': coordinatedTurn,
        'floatingJoysticks': floatingJoysticks,
        'manualAcroThrottle': manualAcroThrottle,
      };

  factory AcroSettings.fromJson(Map<String, dynamic> json) {
    final rawPreset = json['preset'];
    final preset = AcroRatePreset.values.firstWhere(
      (e) => e.name == rawPreset,
      orElse: () => AcroRatePreset.standard,
    );
    return AcroSettings(
      preset: preset,
      maxRateDegPerSec:
          (json['maxRateDegPerSec'] as num?)?.toDouble().clamp(60.0, 1000.0) ??
              175.0,
      expo: (json['expo'] as num?)?.toDouble().clamp(0.0, 0.90) ?? 0.50,
      horizonAssist:
          (json['horizonAssist'] as num?)?.toDouble().clamp(0.0, 0.75) ?? 0.48,
      fpvUptiltDeg:
          (json['fpvUptiltDeg'] as num?)?.toDouble().clamp(0.0, 30.0) ?? 10.0,
      coordinatedTurn: (json['coordinatedTurn'] as bool?) ?? true,
      floatingJoysticks: (json['floatingJoysticks'] as bool?) ?? false,
      manualAcroThrottle: (json['manualAcroThrottle'] as bool?) ?? false,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AcroSettings &&
          runtimeType == other.runtimeType &&
          preset == other.preset &&
          maxRateDegPerSec == other.maxRateDegPerSec &&
          expo == other.expo &&
          horizonAssist == other.horizonAssist &&
          fpvUptiltDeg == other.fpvUptiltDeg &&
          coordinatedTurn == other.coordinatedTurn &&
          floatingJoysticks == other.floatingJoysticks &&
          manualAcroThrottle == other.manualAcroThrottle;

  @override
  int get hashCode => Object.hash(
        preset,
        maxRateDegPerSec,
        expo,
        horizonAssist,
        fpvUptiltDeg,
        coordinatedTurn,
        floatingJoysticks,
        manualAcroThrottle,
      );
}

/// Vetor 3D imutável para cálculos de física em ENU (X=Leste/Direita, Y=Norte/Frente, Z=Cima).
class Vec3 {
  final double x;
  final double y;
  final double z;

  const Vec3(this.x, this.y, this.z);
  static const Vec3 zero = Vec3(0.0, 0.0, 0.0);

  Vec3 operator +(Vec3 o) => Vec3(x + o.x, y + o.y, z + o.z);
  Vec3 operator -(Vec3 o) => Vec3(x - o.x, y - o.y, z - o.z);
  Vec3 operator *(double s) => Vec3(x * s, y * s, z * s);
  Vec3 operator /(double s) => Vec3(x / s, y / s, z / s);
  Vec3 operator -() => Vec3(-x, -y, -z);

  double dot(Vec3 o) => x * o.x + y * o.y + z * o.z;

  Vec3 cross(Vec3 o) => Vec3(
        y * o.z - z * o.y,
        z * o.x - x * o.z,
        x * o.y - y * o.x,
      );

  double get lengthSquared => x * x + y * y + z * z;
  double get length => math.sqrt(lengthSquared);

  Vec3 normalized() {
    final len = length;
    if (len < 1e-9) return Vec3.zero;
    return this / len;
  }
}

/// Quatérnio unitário para orientação 3D livre de Gimbal Lock.
class Quat {
  final double w;
  final double x;
  final double y;
  final double z;

  const Quat(this.w, this.x, this.y, this.z);
  static const Quat identity = Quat(1.0, 0.0, 0.0, 0.0);

  Quat normalized() {
    final n = math.sqrt(w * w + x * x + y * y + z * z);
    if (n < 1e-9) return Quat.identity;
    return Quat(w / n, x / n, y / n, z / n);
  }

  Quat get conjugate => Quat(w, -x, -y, -z);

  Quat operator *(Quat o) => Quat(
        w * o.w - x * o.x - y * o.y - z * o.z,
        w * o.x + x * o.w + y * o.z - z * o.y,
        w * o.y - x * o.z + y * o.w + z * o.x,
        w * o.z + x * o.y - y * o.x + z * o.w,
      );

  /// Interpolação esférica (SLERP) entre [a] e [b] pelo parâmetro [t].
  ///
  /// Segue sempre o caminho mais curto (inverte um dos quatérnios quando o
  /// produto escalar é negativo) e usa interpolação linear normalizada no
  /// limite de quatérnios quase paralelos, evitando divisão por zero.
  static Quat slerp(Quat a, Quat b, double t) {
    final clampedT = t.clamp(0.0, 1.0);
    var dot = a.w * b.w + a.x * b.x + a.y * b.y + a.z * b.z;
    var target = b;
    if (dot < 0.0) {
      dot = -dot;
      target = Quat(-b.w, -b.x, -b.y, -b.z);
    }

    // Quatérnios quase paralelos: evita sin(theta) ~ 0 e o salto numérico.
    if (dot > 0.9995) {
      return Quat(
        a.w + (target.w - a.w) * clampedT,
        a.x + (target.x - a.x) * clampedT,
        a.y + (target.y - a.y) * clampedT,
        a.z + (target.z - a.z) * clampedT,
      ).normalized();
    }

    final theta0 = math.acos(dot.clamp(-1.0, 1.0));
    final sinTheta0 = math.sin(theta0);
    final theta = theta0 * clampedT;
    final sinTheta = math.sin(theta);
    final scaleA = math.cos(theta) - dot * sinTheta / sinTheta0;
    final scaleB = sinTheta / sinTheta0;
    return Quat(
      a.w * scaleA + target.w * scaleB,
      a.x * scaleA + target.x * scaleB,
      a.y * scaleA + target.y * scaleB,
      a.z * scaleA + target.z * scaleB,
    ).normalized();
  }

  /// Constrói quatérnio a partir de ângulos de Euler em radianos compatíveis com [toEulerRadians].
  static Quat fromEuler({
    required double pitch,
    required double roll,
    required double yaw,
  }) {
    final qYaw = Quat(math.cos(yaw * 0.5), 0.0, 0.0, math.sin(yaw * 0.5));
    final qPitch = Quat(math.cos(pitch * 0.5), math.sin(pitch * 0.5), 0.0, 0.0);
    final qRoll = Quat(math.cos(roll * 0.5), 0.0, math.sin(roll * 0.5), 0.0);
    return (qYaw * qPitch * qRoll).normalized();
  }

  /// Rotaciona um vetor do referencial do corpo (Body) para o mundo (World ENU).
  Vec3 rotateBodyToWorld(Vec3 v) {
    final qv = Vec3(x, y, z);
    final t = qv.cross(v) * 2.0;
    return v + (t * w) + qv.cross(t);
  }

  /// Rotaciona um vetor do referencial do mundo (World ENU) para o corpo (Body).
  Vec3 rotateWorldToBody(Vec3 v) => conjugate.rotateBodyToWorld(v);

  /// Integra a orientação dada uma velocidade angular no referencial do corpo (rad/s).
  Quat integrate(Vec3 omegaBody, double dt) {
    final dw = 0.5 * (-x * omegaBody.x - y * omegaBody.y - z * omegaBody.z);
    final dx = 0.5 * (w * omegaBody.x + y * omegaBody.z - z * omegaBody.y);
    final dy = 0.5 * (w * omegaBody.y - x * omegaBody.z + z * omegaBody.x);
    final dz = 0.5 * (w * omegaBody.z + x * omegaBody.y - y * omegaBody.x);
    return Quat(w + dw * dt, x + dx * dt, y + dy * dt, z + dz * dt)
        .normalized();
  }

  /// Extrai ângulos de Euler (radianos):
  /// - pitch: positivo = nariz para cima (+Y em direção a +Z)
  /// - roll: positivo = inclinação para direita (+X em direção a -Z)
  /// - yaw: positivo = giro anti-horário (+Y em direção a -X)
  ({double pitch, double roll, double yaw}) toEulerRadians() {
    final forward = rotateBodyToWorld(const Vec3(0.0, 1.0, 0.0));
    final right = rotateBodyToWorld(const Vec3(1.0, 0.0, 0.0));
    final up = rotateBodyToWorld(const Vec3(0.0, 0.0, 1.0));

    final pitch = math.asin(forward.z.clamp(-1.0, 1.0));
    final roll = math.atan2(-right.z, up.z);
    final yaw = math.atan2(-forward.x, forward.y);
    return (pitch: pitch, roll: roll, yaw: yaw);
  }

  /// Cria quatérnio a partir de yaw (radianos, CCW a partir do Norte).
  static Quat fromYaw(double yawRad) {
    final half = yawRad * 0.5;
    return Quat(math.cos(half), 0.0, 0.0, math.sin(half));
  }
}

/// Parâmetros físicos calibrados para um quadricóptero profissional (~1.2 kg).
class DronePhysicsParams {
  final double massKg;
  final double gravity;
  final double armLengthM;
  final double rotorRadiusM;
  final Vec3 inertia; // Momentos de inércia (Ixx, Iyy, Izz) em kg*m^2
  final double rotorInertia; // Inércia do rotor para precessão giroscópica
  final double maxMotorRadPerSec;
  final double maxTotalThrustN;
  final double torqueToThrustRatio;
  final double motorTimeConstantSec; // Lag real dos motores (ESC + hélice)
  final Vec3 dragAreaCdA; // Área de arrasto efetiva (Cd * A) no corpo (X, Y, Z)
  final double bladeFlappingDrag; // Arrasto induzido linear pelas hélices
  final double angularDamping;
  final double airDensitySeaLevel;
  final double batteryCapacityWh;

  const DronePhysicsParams({
    this.massKg = 1.2,
    this.gravity = 9.80665,
    this.armLengthM = 0.22,
    this.rotorRadiusM = 0.11,
    this.inertia = const Vec3(0.014, 0.014, 0.025),
    this.rotorInertia = 3.5e-5,
    this.maxMotorRadPerSec = 1100.0,
    this.maxTotalThrustN = 34.0,
    this.torqueToThrustRatio = 0.018,
    this.motorTimeConstantSec = 0.030,
    this.dragAreaCdA = const Vec3(0.055, 0.055, 0.125),
    // Calibrado p/ vmax ~40 km/h a 30° e ~54 km/h a 45° (antes 27/38).
    this.bladeFlappingDrag = 0.00006,
    this.angularDamping = 0.012,
    this.airDensitySeaLevel = 1.225,
    this.batteryCapacityWh = 45.0,
  });

  /// Coeficiente de empuxo kT (N / (rad/s)^2) por motor.
  double get kT =>
      (maxTotalThrustN / 4.0) / (maxMotorRadPerSec * maxMotorRadPerSec);

  /// Coeficiente de torque de reação kQ (N*m / (rad/s)^2) por motor.
  double get kQ => kT * torqueToThrustRatio;

  /// Distância projetada no eixo X/Y para frame em X (45°).
  double get armOffsetXY => armLengthM * 0.7071067811865476;

  DronePhysicsParams copyWith({
    double? massKg,
    double? gravity,
    double? armLengthM,
    double? rotorRadiusM,
    Vec3? inertia,
    double? rotorInertia,
    double? maxMotorRadPerSec,
    double? maxTotalThrustN,
    double? torqueToThrustRatio,
    double? motorTimeConstantSec,
    Vec3? dragAreaCdA,
    double? bladeFlappingDrag,
    double? angularDamping,
    double? airDensitySeaLevel,
    double? batteryCapacityWh,
  }) {
    return DronePhysicsParams(
      massKg: massKg ?? this.massKg,
      gravity: gravity ?? this.gravity,
      armLengthM: armLengthM ?? this.armLengthM,
      rotorRadiusM: rotorRadiusM ?? this.rotorRadiusM,
      inertia: inertia ?? this.inertia,
      rotorInertia: rotorInertia ?? this.rotorInertia,
      maxMotorRadPerSec: maxMotorRadPerSec ?? this.maxMotorRadPerSec,
      maxTotalThrustN: maxTotalThrustN ?? this.maxTotalThrustN,
      torqueToThrustRatio: torqueToThrustRatio ?? this.torqueToThrustRatio,
      motorTimeConstantSec: motorTimeConstantSec ?? this.motorTimeConstantSec,
      dragAreaCdA: dragAreaCdA ?? this.dragAreaCdA,
      bladeFlappingDrag: bladeFlappingDrag ?? this.bladeFlappingDrag,
      angularDamping: angularDamping ?? this.angularDamping,
      airDensitySeaLevel: airDensitySeaLevel ?? this.airDensitySeaLevel,
      batteryCapacityWh: batteryCapacityWh ?? this.batteryCapacityWh,
    );
  }
}

/// Comandos normalizados dos joysticks (-1.0 a 1.0).
class PilotStickInput {
  /// Esquerda vertical: -1 (descer/mínimo) a +1 (subir/máximo).
  final double throttle;

  /// Esquerda horizontal: -1 (girar esquerda/CCW) a +1 (girar direita/CW).
  final double yaw;

  /// Direita vertical: +1 (inclinar frente / acelerar) a -1 (ré).
  final double pitch;

  /// Direita horizontal: +1 (inclinar direita) a -1 (esquerda).
  final double roll;

  const PilotStickInput({
    this.throttle = 0.0,
    this.yaw = 0.0,
    this.pitch = 0.0,
    this.roll = 0.0,
  });

  static const PilotStickInput neutral = PilotStickInput();
}

/// Estado instantâneo exportado para o HUD, minimapa e cena 3D.
class PhysicsSnapshot {
  final Vec3 position;
  final Vec3 velocity;
  final Quat orientation;
  final Vec3 angularVelocityBody;
  final double pitchRad;
  final double rollRad;
  final double yawRad;
  final double speedMps;
  final double verticalSpeedMps;
  final List<double> motorNormalizedRpm; // 4 motores [0.0..1.0]
  final Vec3 windVelocityWorld;
  final double batteryPercent;
  final double groundEffectFactor;
  final bool inVortexRingState;
  final bool isGrounded;

  const PhysicsSnapshot({
    required this.position,
    required this.velocity,
    required this.orientation,
    required this.angularVelocityBody,
    required this.pitchRad,
    required this.rollRad,
    required this.yawRad,
    required this.speedMps,
    required this.verticalSpeedMps,
    required this.motorNormalizedRpm,
    required this.windVelocityWorld,
    required this.batteryPercent,
    required this.groundEffectFactor,
    required this.inVortexRingState,
    required this.isGrounded,
  });

  double get speedKmh => speedMps * 3.6;

  /// Bússola em graus [0, 360): 0° = Norte, 90° = Leste, 180° = Sul, 270° = Oeste.
  double get headingDegrees {
    final deg = (-yawRad * 180.0 / math.pi) % 360.0;
    return deg < 0 ? deg + 360.0 : deg;
  }
}

/// Controlador PID com filtro derivativo e anti-windup.
class _PidController {
  final double kp;
  final double ki;
  final double kd;
  final double integralLimit;
  final double outputLimit;

  double _integral = 0.0;
  double _prevError = 0.0;
  double _filteredDerivative = 0.0;
  bool _initialized = false;

  _PidController({
    required this.kp,
    required this.ki,
    required this.kd,
    required this.integralLimit,
    required this.outputLimit,
  });

  double update(double error, double dt) {
    if (dt <= 0.0) return 0.0;

    _integral = (_integral + error * dt).clamp(-integralLimit, integralLimit);

    double rawDeriv = 0.0;
    if (_initialized) {
      rawDeriv = (error - _prevError) / dt;
    } else {
      _initialized = true;
    }
    _prevError = error;

    // Filtro passa-baixa na derivada para evitar ruído em alta frequência.
    const alpha = 0.25;
    _filteredDerivative =
        _filteredDerivative * (1.0 - alpha) + rawDeriv * alpha;

    final out = kp * error + ki * _integral + kd * _filteredDerivative;
    return out.clamp(-outputLimit, outputLimit);
  }

  void reset() {
    _integral = 0.0;
    _prevError = 0.0;
    _filteredDerivative = 0.0;
    _initialized = false;
  }
}

/// Motor de Física 6-DOF profissional com sub-stepping a 240 Hz.
class QuadrotorPhysicsEngine {
  DronePhysicsParams params;
  AcroSettings acroSettings;

  /// Passo fixo interno (240 Hz) para garantir estabilidade numérica dos PIDs.
  static const double _fixedSubstepDt = 1.0 / 240.0;

  Vec3 _position = Vec3.zero;
  Vec3 _velocity = Vec3.zero;
  Quat _orientation = Quat.identity;
  Vec3 _omegaBody = Vec3.zero;

  /// Velocidade angular atual de cada motor (rad/s): [FR, RL, FL, RR].
  final List<double> _motorOmega = <double>[0.0, 0.0, 0.0, 0.0];

  double _batteryPercent = 100.0;
  double _simTime = 0.0;
  double _accumulator = 0.0;
  bool _armed = false;
  double _payloadMassKg = 0.0;
  bool _isGrounded = true;
  double _lastGroundEffect = 1.0;
  bool _inVrs = false;

  /// Vento base (m/s) + rajadas dinâmicas.
  Vec3 baseWindWorld;
  double turbulenceIntensity;

  /// Deadzone residual aplicada aos sticks dentro do motor físico.
  ///
  /// A deadzone configurável já é aplicada na camada de entrada
  /// (VirtualJoystick / GamepadInputBridge). O padrão 0.0 evita a aplicação
  /// em cascata e preserva a resposta linear dos comandos.
  double inputDeadzone;

  // Controladores internos de taxa angular (Body frame: Pitch=X, Roll=Y, Yaw=Z).
  final _PidController _pitchRatePid = _PidController(
    kp: 0.22,
    ki: 0.14,
    kd: 0.016,
    integralLimit: 0.25,
    outputLimit: 0.45,
  );
  final _PidController _rollRatePid = _PidController(
    kp: 0.22,
    ki: 0.14,
    kd: 0.016,
    integralLimit: 0.25,
    outputLimit: 0.45,
  );
  final _PidController _yawRatePid = _PidController(
    kp: 0.55,
    ki: 0.15,
    kd: 0.015,
    integralLimit: 0.30,
    outputLimit: 0.40,
  );
  final _PidController _vzPid = _PidController(
    kp: 0.18,
    ki: 0.08,
    kd: 0.025,
    integralLimit: 0.25,
    outputLimit: 0.55,
  );

  QuadrotorPhysicsEngine({
    this.params = const DronePhysicsParams(),
    this.acroSettings = const AcroSettings(),
    this.baseWindWorld = const Vec3(1.8, -0.9, 0.0),
    this.turbulenceIntensity = 1.0,
    this.inputDeadzone = 0.0,
  });

  static DronePhysicsParams paramsForProfile(
    DroneProfile profile, {
    DroneTuning? tuning,
    DroneModel? model,
    double payloadMassKg = 0.0,
  }) {
    final safePayload = payloadMassKg < 0.0 ? 0.0 : payloadMassKg;
    final DronePhysicsParams base;
    switch (profile.type) {
      case DroneProfileType.mini249g:
        base = const DronePhysicsParams();
        break;
      case DroneProfileType.proCine900g:
        base = const DronePhysicsParams(
          massKg: 1.65,
          armLengthM: 0.26,
          rotorRadiusM: 0.13,
          maxTotalThrustN: 42.0,
          motorTimeConstantSec: 0.038,
          inertia: Vec3(0.022, 0.022, 0.038),
          dragAreaCdA: Vec3(0.065, 0.065, 0.145),
          bladeFlappingDrag: 0.000075,
          angularDamping: 0.018,
          batteryCapacityWh: 62.0,
        );
        break;
      case DroneProfileType.fpvRacer:
        base = const DronePhysicsParams(
          massKg: 0.85,
          armLengthM: 0.13,
          rotorRadiusM: 0.075,
          maxTotalThrustN: 44.0,
          motorTimeConstantSec: 0.018,
          inertia: Vec3(0.009, 0.009, 0.016),
          dragAreaCdA: Vec3(0.038, 0.038, 0.090),
          bladeFlappingDrag: 0.000045,
          angularDamping: 0.006,
          batteryCapacityWh: 28.0,
        );
        break;
    }

    if (tuning == null && model == null) {
      return safePayload <= 0.0
          ? base
          : base.copyWith(massKg: base.massKg + safePayload);
    }

    final effectiveTuning = tuning ?? const DroneTuning();
    final motor = WorkshopPartsCatalog.motorById(effectiveTuning.motorPartId) ??
        WorkshopPartsCatalog.defaultMotors.first;
    final propeller =
        WorkshopPartsCatalog.propellerById(effectiveTuning.propellerPartId) ??
            WorkshopPartsCatalog.defaultPropellers.first;
    final camera =
        WorkshopPartsCatalog.cameraById(effectiveTuning.cameraPartId) ??
            WorkshopPartsCatalog.defaultCameras.first;
    final standardCamera = WorkshopPartsCatalog.cameraById('cam_analog_std') ??
        WorkshopPartsCatalog.defaultCameras.first;
    final battery =
        WorkshopPartsCatalog.batteryById(effectiveTuning.batteryPartId) ??
            WorkshopPartsCatalog.defaultBatteries.first;
    final gps = WorkshopPartsCatalog.gpsModuleById(effectiveTuning.gpsPartId) ??
        WorkshopPartsCatalog.defaultGpsModules.first;

    final tuningW = effectiveTuning.weightMultiplier.clamp(0.80, 1.30);
    final tuningB = effectiveTuning.batteryCapacityMultiplier.clamp(0.75, 1.50);
    final modelMass = model?.massMultiplier.clamp(0.60, 2.00) ?? 1.0;
    final modelThrust = model?.thrustMultiplier.clamp(0.60, 2.00) ?? 1.0;
    final modelBattery = model?.batteryMultiplier.clamp(0.50, 2.00) ?? 1.0;

    final motorMass = motor.massMultiplier.clamp(0.50, 2.00);
    final partThrust =
        (motor.thrustMultiplier * propeller.thrustMultiplier).clamp(0.30, 3.00);
    final partBattery =
        (propeller.efficiencyMultiplier / motor.batteryDrainMultiplier)
            .clamp(0.30, 3.00);
    final stability = propeller.stabilityMultiplier.clamp(0.50, 2.00);

    // Hélices com dutos ganham amortecimento e proteção contra raspões, ao
    // custo de um leve arrasto extra e de uma pequena perda de empuxo.
    final ducted = propeller.ducted;
    final ductedThrustScale = ducted ? 0.96 : 1.0;
    final ductedDragScale = ducted ? 1.06 : 1.0;
    final ductedBladeFlappingScale = ducted ? 1.12 : 1.0;
    final ductedAngularDampingBonus = ducted ? 0.008 : 0.0;

    // Massa extra em relação à câmera padrão: mantém o peso original quando o
    // conjunto stock/default está equipado (compatível com os testes de física).
    final cameraExtraMassKg =
        (camera.massGrams - standardCamera.massGrams) / 1000.0;

    // Bateria e GPS stock têm massa 0 g e multiplicadores neutros, preservando
    // exatamente os parâmetros físicos anteriores.
    final extraMassKg =
        cameraExtraMassKg + battery.massGrams / 1000.0 + gps.massGrams / 1000.0;

    final massScale = tuningW * modelMass * motorMass;
    final batteryScale = tuningB * modelBattery * partBattery;
    final batteryPartScale =
        (battery.capacityMultiplier / battery.dischargeMultiplier)
            .clamp(0.30, 3.00);

    return DronePhysicsParams(
      massKg: base.massKg * massScale + extraMassKg + safePayload,
      gravity: base.gravity,
      armLengthM: base.armLengthM,
      rotorRadiusM: base.rotorRadiusM,
      inertia: base.inertia * massScale,
      rotorInertia: base.rotorInertia,
      maxMotorRadPerSec: base.maxMotorRadPerSec,
      maxTotalThrustN:
          base.maxTotalThrustN * modelThrust * partThrust * ductedThrustScale,
      torqueToThrustRatio: base.torqueToThrustRatio,
      motorTimeConstantSec: base.motorTimeConstantSec,
      dragAreaCdA: base.dragAreaCdA * ductedDragScale,
      bladeFlappingDrag: base.bladeFlappingDrag * ductedBladeFlappingScale,
      angularDamping: base.angularDamping * (1.0 + (stability - 1.0) * 0.50) +
          (gps.stabilityMultiplier - 1.0) * 0.35 +
          ductedAngularDampingBonus,
      airDensitySeaLevel: base.airDensitySeaLevel,
      batteryCapacityWh:
          base.batteryCapacityWh * batteryScale * batteryPartScale,
    );
  }

  void updateParams(DronePhysicsParams newParams) {
    params = newParams;
    _payloadMassKg = 0.0;
  }

  /// Massa de carga atualmente considerada pelo motor de física.
  double get payloadMassKg => _payloadMassKg;

  /// Atualiza a massa de carga em voo sem resetar posição, velocidade ou
  /// atitude. A massa base é preservada e apenas o payload é recalculado.
  void updatePayloadMassKg(double payloadMassKg) {
    final safePayload = payloadMassKg < 0.0 ? 0.0 : payloadMassKg;
    if ((safePayload - _payloadMassKg).abs() < 1e-9) return;
    final baseMass = params.massKg - _payloadMassKg;
    if (baseMass <= 0.0) {
      _payloadMassKg = safePayload;
      params = params.copyWith(massKg: safePayload);
      return;
    }
    _payloadMassKg = safePayload;
    params = params.copyWith(massKg: baseMass + safePayload);
  }

  bool get isArmed => _armed;

  void setArmed(bool armed) {
    _armed = armed;
    if (!armed) {
      _resetControllers();
    }
  }

  void reset({
    Vec3 position = Vec3.zero,
    double yawRad = 0.0,
    double batteryPercent = 100.0,
  }) {
    _position = position;
    _velocity = Vec3.zero;
    _orientation = Quat.fromYaw(yawRad);
    _omegaBody = Vec3.zero;
    for (int i = 0; i < 4; i++) {
      _motorOmega[i] = 0.0;
    }
    _batteryPercent = batteryPercent.clamp(0.0, 100.0);
    _simTime = 0.0;
    _accumulator = 0.0;
    _isGrounded = position.z <= 0.02;
    _lastGroundEffect = 1.0;
    _inVrs = false;
    _resetControllers();
  }

  /// Permite que o sistema de colisões externo corrija posição/velocidade após impacto.
  void applyExternalCollisionCorrection({
    required Vec3 correctedPosition,
    required Vec3 correctedVelocity,
    Vec3? angularImpulseBody,
  }) {
    _position = correctedPosition;
    _velocity = correctedVelocity;
    if (angularImpulseBody != null) {
      _omegaBody = _omegaBody + angularImpulseBody;
    }
  }

  /// Avança a simulação usando o delta time do frame (com sub-stepping a 240 Hz).
  PhysicsSnapshot step({
    required PilotStickInput input,
    required double dt,
    FlightControlMode mode = FlightControlMode.stabilized,
    double groundHeightM = 0.0,
    Vec3? externalTurbulenceForce,
    double powerScale = 1.0,
  }) {
    final clampedDt = dt.clamp(0.0, 0.05);
    _accumulator += clampedDt;

    while (_accumulator >= _fixedSubstepDt) {
      _stepSubstep(
        input: input,
        dt: _fixedSubstepDt,
        mode: mode,
        groundHeightM: groundHeightM,
        externalTurbulenceForce: externalTurbulenceForce,
        powerScale: powerScale,
      );
      _accumulator -= _fixedSubstepDt;
    }

    return snapshot;
  }

  PhysicsSnapshot get snapshot {
    final euler = _orientation.toEulerRadians();
    final wind = _computeWindWorld(_simTime, _position.z);
    return PhysicsSnapshot(
      position: _position,
      velocity: _velocity,
      orientation: _orientation,
      angularVelocityBody: _omegaBody,
      pitchRad: euler.pitch,
      rollRad: euler.roll,
      yawRad: euler.yaw,
      speedMps: _velocity.length,
      verticalSpeedMps: _velocity.z,
      motorNormalizedRpm: List<double>.unmodifiable(
        _motorOmega.map((w) => (w / params.maxMotorRadPerSec).clamp(0.0, 1.0)),
      ),
      windVelocityWorld: wind,
      batteryPercent: _batteryPercent,
      groundEffectFactor: _lastGroundEffect,
      inVortexRingState: _inVrs,
      isGrounded: _isGrounded,
    );
  }

  void _stepSubstep({
    required PilotStickInput input,
    required double dt,
    required FlightControlMode mode,
    required double groundHeightM,
    Vec3? externalTurbulenceForce,
    double powerScale = 1.0,
  }) {
    _simTime += dt;

    // 1. Densidade do ar (ISA) e vento 3D com rajadas suaves.
    final altitudeM = math.max(0.0, _position.z);
    final densityRatio = math
        .pow((1.0 - 2.25577e-5 * altitudeM).clamp(0.2, 1.0), 4.25588)
        .toDouble();
    final airDensity = params.airDensitySeaLevel * densityRatio;
    final windWorld = _computeWindWorld(_simTime, altitudeM);

    // 2. Controlador de Voo -> comandos normalizados [0..1] para os 4 motores.
    final motorCmdNormalized = _computeFlightController(
      input: input,
      dt: dt,
      mode: mode,
      densityRatio: densityRatio,
    );

    // 3. Dinâmica de 1ª ordem dos motores (ESC + inércia das hélices) + queda de tensão/potência.
    final voltageSagFactor = 0.86 + 0.14 * (_batteryPercent / 100.0);
    final clampedPowerScale = powerScale.clamp(0.25, 1.25);
    final effectiveMaxOmega = params.maxMotorRadPerSec *
        voltageSagFactor *
        math.sqrt(clampedPowerScale);

    for (int i = 0; i < 4; i++) {
      final targetOmega = _armed
          ? effectiveMaxOmega * math.sqrt(motorCmdNormalized[i].clamp(0.0, 1.0))
          : 0.0;
      final dOmega =
          (targetOmega - _motorOmega[i]) / params.motorTimeConstantSec;
      _motorOmega[i] = math.max(0.0, _motorOmega[i] + dOmega * dt);
    }

    // 4. Efeito Solo (Cheeseman-Bennett) e Vortex Ring State (VRS).
    final heightAboveGround = math.max(0.05, _position.z - groundHeightM);
    final ratioR4z = params.rotorRadiusM / (4.0 * heightAboveGround);
    _lastGroundEffect =
        (1.0 / (1.0 - math.min(0.32, ratioR4z * ratioR4z))).clamp(1.0, 1.38);

    final horizSpeed =
        math.sqrt(_velocity.x * _velocity.x + _velocity.y * _velocity.y);
    double vrsFactor = 1.0;
    _inVrs = false;
    if (_velocity.z < -2.2 && horizSpeed < 3.0 && heightAboveGround > 1.5) {
      _inVrs = true;
      final severity = ((-_velocity.z - 2.2) / 4.5).clamp(0.0, 1.0);
      vrsFactor = 1.0 - 0.22 * severity;
    }

    // 5. Empuxos individuais e torques aerodinâmicos dos 4 rotores.
    final thrustScale = densityRatio * _lastGroundEffect * vrsFactor;
    final t0 =
        params.kT * _motorOmega[0] * _motorOmega[0] * thrustScale; // FR (CCW)
    final t1 =
        params.kT * _motorOmega[1] * _motorOmega[1] * thrustScale; // RL (CCW)
    final t2 =
        params.kT * _motorOmega[2] * _motorOmega[2] * thrustScale; // FL (CW)
    final t3 =
        params.kT * _motorOmega[3] * _motorOmega[3] * thrustScale; // RR (CW)

    final totalThrust = t0 + t1 + t2 + t3;
    final d = params.armOffsetXY;

    // Torques no referencial do corpo (X=Pitch, Y=Roll, Z=Yaw).
    final tauPitch = d * (t0 + t2 - t1 - t3);
    final tauRoll = d * (t1 + t2 - t0 - t3);
    final tauYaw = params.kQ *
        densityRatio *
        (_motorOmega[2] * _motorOmega[2] +
            _motorOmega[3] * _motorOmega[3] -
            _motorOmega[0] * _motorOmega[0] -
            _motorOmega[1] * _motorOmega[1]);

    // Precessão giroscópica dos rotores.
    final omegaNet =
        (_motorOmega[2] + _motorOmega[3]) - (_motorOmega[0] + _motorOmega[1]);
    final gyroTorque = Vec3(
      -_omegaBody.y * params.rotorInertia * omegaNet,
      _omegaBody.x * params.rotorInertia * omegaNet,
      0.0,
    );

    // Buffet turbulento no VRS.
    final vrsBuffet = _inVrs
        ? Vec3(
            0.09 * math.sin(_simTime * 19.3),
            0.09 * math.cos(_simTime * 23.1),
            0.03 * math.sin(_simTime * 13.7),
          )
        : Vec3.zero;

    // 6. Forças no referencial do mundo (Empuxo + Gravidade + Arrasto + Blade Flapping).
    final thrustWorld =
        _orientation.rotateBodyToWorld(Vec3(0.0, 0.0, totalThrust));
    final gravityWorld = Vec3(0.0, 0.0, -params.massKg * params.gravity);

    final vRelWorld = _velocity - windWorld;
    final vRelBody = _orientation.rotateWorldToBody(vRelWorld);

    // Arrasto parasita quadrático anisotrópico no corpo.
    final parasiticDragBody = Vec3(
      -0.5 * airDensity * params.dragAreaCdA.x * vRelBody.x * vRelBody.x.abs(),
      -0.5 * airDensity * params.dragAreaCdA.y * vRelBody.y * vRelBody.y.abs(),
      -0.5 * airDensity * params.dragAreaCdA.z * vRelBody.z * vRelBody.z.abs(),
    );

    // Arrasto induzido nas pás (Blade Flapping) no plano XY do corpo.
    final sumOmega =
        _motorOmega[0] + _motorOmega[1] + _motorOmega[2] + _motorOmega[3];
    final bladeDragBody = Vec3(
      -params.bladeFlappingDrag * sumOmega * vRelBody.x,
      -params.bladeFlappingDrag * sumOmega * vRelBody.y,
      0.0,
    );

    final aeroDragWorld =
        _orientation.rotateBodyToWorld(parasiticDragBody + bladeDragBody);

    final netForceWorld = thrustWorld +
        gravityWorld +
        aeroDragWorld +
        (externalTurbulenceForce ?? Vec3.zero);
    final accelWorld = netForceWorld / params.massKg;

    // 7. Dinâmica rotacional (Equação de Euler para corpo rígido):
    // I * dw/dt = tau - w x (I * w) - damping
    final iOmega = Vec3(
      params.inertia.x * _omegaBody.x,
      params.inertia.y * _omegaBody.y,
      params.inertia.z * _omegaBody.z,
    );
    final coriolis = _omegaBody.cross(iOmega);
    final dampingTorque = _omegaBody * (-params.angularDamping);
    final totalTorque = Vec3(tauPitch, tauRoll, tauYaw) +
        gyroTorque +
        dampingTorque +
        vrsBuffet -
        coriolis;

    final angularAccelBody = Vec3(
      totalTorque.x / params.inertia.x,
      totalTorque.y / params.inertia.y,
      totalTorque.z / params.inertia.z,
    );

    // 8. Integração Semi-Implícita de Euler (estável em 240 Hz).
    _velocity = _velocity + accelWorld * dt;
    _position = _position + _velocity * dt;

    _omegaBody = _omegaBody + angularAccelBody * dt;
    _orientation = _orientation.integrate(_omegaBody, dt);

    // 9. Contato com o solo (atrito, amortecimento e nivelamento dos skids).
    if (_position.z <= groundHeightM) {
      _position = Vec3(_position.x, _position.y, groundHeightM);

      if (!_armed && _velocity.z < -1.5) {
        // Queda livre desarmada: quica levemente e mantém o tombamento.
        _velocity = Vec3(
          _velocity.x * 0.65,
          _velocity.y * 0.65,
          -_velocity.z * 0.28,
        );
        _omegaBody = _omegaBody * 0.9;
        // Não nivela: o drone permanece tombado onde caiu.
      } else if (_armed) {
        if (_velocity.z < 0.0) {
          _velocity = Vec3(_velocity.x * 0.85, _velocity.y * 0.85, 0.0);
        }
        _omegaBody = _omegaBody * 0.7;
        // Pouso normal: nivela suavemente sobre o trem de pouso.
        final euler = _orientation.toEulerRadians();
        _orientation = Quat.fromYaw(euler.yaw);
      } else {
        // Desarmado em contato suave: apenas assenta, sem nivelar.
        if (_velocity.z < 0.0) {
          _velocity = Vec3(_velocity.x * 0.8, _velocity.y * 0.8, 0.0);
        }
        _omegaBody = _omegaBody * 0.8;
      }
      _isGrounded = true;
    } else {
      _isGrounded = false;
    }

    // 10. Descarga de bateria pela teoria do momento: P = T^1.5/sqrt(2*rho*A)
    // por rotor, dividido pela eficiência (figura de mérito + motor/ESC).
    // Escala sozinha com massa, empuxo, tamanho do disco e payload, em vez
    // de um coeficiente fixo igual para mini, cine e racer.
    if (_armed) {
      final diskArea = math.pi * params.rotorRadiusM * params.rotorRadiusM;
      final momentumDenom = math.sqrt(2.0 * airDensity * diskArea);
      const propEfficiency = 0.55;
      double mechPowerW = 0.0;
      for (final t in <double>[t0, t1, t2, t3]) {
        // Efeito solo reduz a potência induzida; desconta o ganho de empuxo.
        final tFree = math.max(0.0, t / _lastGroundEffect);
        mechPowerW +=
            math.pow(tFree, 1.5).toDouble() / momentumDenom / propEfficiency;
      }
      final avionicsW =
          (12.0 * math.sqrt(params.massKg / 1.2)).clamp(4.0, 14.0);
      final totalPowerW = mechPowerW + avionicsW;
      final whUsed = totalPowerW * (dt / 3600.0);
      _batteryPercent =
          (_batteryPercent - (whUsed / params.batteryCapacityWh) * 100.0)
              .clamp(0.0, 100.0);
      if (_batteryPercent <= 0.0) {
        _armed = false;
      }
    }
  }

  List<double> _computeFlightController({
    required PilotStickInput input,
    required double dt,
    required FlightControlMode mode,
    required double densityRatio,
  }) {
    if (!_armed) {
      return const <double>[0.0, 0.0, 0.0, 0.0];
    }

    final euler = _orientation.toEulerRadians();

    // A deadzone configurável é tratada na camada de entrada. Aqui só aplicamos
    // uma eventual deadzone residual explícita (padrão 0.0) para não encadear
    // múltiplas zonas mortas e alterar a curva final do stick.
    final residualDz = inputDeadzone.clamp(0.0, 0.5);
    double dz(double v) => v.abs() < residualDz ? 0.0 : v.clamp(-1.0, 1.0);

    final stickThrottle = dz(input.throttle);
    final stickPitch = dz(input.pitch);
    final stickRoll = dz(input.roll);
    final stickYaw = dz(input.yaw);

    // Taxas angulares desejadas (rad/s) e empuxo coletivo normalizado (0..1).
    double targetPitchRate;
    double targetRollRate;
    double targetYawRate;
    double collectiveNormalized;

    switch (mode) {
      case FlightControlMode.stabilized:
      case FlightControlMode.sport:
        // Cascata de ângulo: stick define inclinação alvo, P converte em taxa.
        final maxTilt = mode == FlightControlMode.sport
            ? 45.0 * math.pi / 180.0
            : 30.0 * math.pi / 180.0;
        const angleGain = 3.4; // 1/s

        final targetPitch = -stickPitch * maxTilt; // +stick = nariz para baixo
        final targetRoll = stickRoll * maxTilt;

        targetPitchRate = (targetPitch - euler.pitch) * angleGain;
        targetRollRate = (targetRoll - euler.roll) * angleGain;
        targetYawRate = -stickYaw * 1.8;

        // Altitude Hold: throttle comanda razão de subida (neutro = manter).
        // Coletivo com feedforward: compensa inclinação, densidade do ar e
        // queda de tensão da bateria, para não afundar em curva nem depender
        // só do integrador do PID de Vz. O efeito solo fica de fora de
        // propósito: o empuxo extra perto do chão é o colchão de decolagem
        // e pouso que o piloto espera sentir.
        final targetVz = stickThrottle * 2.6;
        final vzCmd = _vzPid.update(targetVz - _velocity.z, dt);
        final upBodyZ =
            _orientation.rotateBodyToWorld(const Vec3(0.0, 0.0, 1.0)).z;
        final voltageSag = 0.86 + 0.14 * (_batteryPercent / 100.0);
        final effectiveMaxThrust =
            params.maxTotalThrustN * voltageSag * voltageSag * densityRatio;
        final hoverCmd =
            (params.massKg * params.gravity / math.max(1.0, effectiveMaxThrust))
                .clamp(0.10, 0.80);
        final tiltComp = (1.0 / upBodyZ.clamp(0.50, 1.0)).clamp(1.0, 1.65);
        collectiveNormalized =
            (hoverCmd * (1.0 + vzCmd) * tiltComp).clamp(0.05, 0.95);
        break;

      case FlightControlMode.acro:
        // Mesma deadzone residual configurável usada nos modos estabilizados.
        double acroDz(double v) =>
            v.abs() < residualDz ? 0.0 : v.clamp(-1.0, 1.0);
        var rawPitch = acroDz(input.pitch);
        var rawRoll = acroDz(input.roll);
        final rawYaw = acroDz(input.yaw);

        // Suprime sangramento diagonal do polegar ao comandar flips/rolls retos na borda.
        if (rawPitch.abs() > 0.72 && rawRoll.abs() < 0.26) {
          rawRoll *= ((rawRoll.abs() - 0.14).clamp(0.0, 0.12) / 0.12);
        } else if (rawRoll.abs() > 0.72 && rawPitch.abs() < 0.26) {
          rawPitch *= ((rawPitch.abs() - 0.14).clamp(0.0, 0.12) / 0.12);
        }

        final expo = acroSettings.expo.clamp(0.0, 0.90);
        final maxRateRad = acroSettings.maxRateDegPerSec * math.pi / 180.0;
        double rateCurve(double v) => v * (1.0 - expo) + v * v * v * expo;

        // Orientação do vetor "para cima" do mundo no referencial do corpo (sem gimbal-lock).
        final upBodyZ =
            _orientation.rotateBodyToWorld(const Vec3(0.0, 0.0, 1.0)).z;
        final upInBody =
            _orientation.rotateWorldToBody(const Vec3(0.0, 0.0, 1.0));
        final levelPitchErr = -math.atan2(upInBody.y, upInBody.z);
        final levelRollErr = math.atan2(upInBody.x, upInBody.z);

        final assist = acroSettings.horizonAssist.clamp(0.0, 0.75);
        if (assist > 0.01) {
          // Modo Horizon-Flow:
          // - Até 75% do stick: voo suave limitado a ~42° com freio leve de deriva ao soltar.
          // - Acima de 75% do stick: libera taxa Acro total para flips e barrel rolls 360° limpos.
          double hybridAxis({
            required double stick,
            required double levelRateErr,
            required double currentAngle,
            required double brakeAngleRad,
          }) {
            final mag = stick.abs();
            if (mag > 0.75) {
              final ramp = ((mag - 0.75) / 0.25).clamp(0.0, 1.0);
              final smoothRamp = ramp * ramp * (3.0 - 2.0 * ramp);
              final acroRate =
                  stick.sign * (0.45 + 0.55 * smoothRamp) * maxRateRad;
              return acroRate;
            }
            if (upBodyZ < 0.45) {
              // Após um flip/roll, traz o drone rapidamente de volta ao horizonte pelo caminho mais curto.
              return (levelRateErr * (4.4 * assist + 1.6)).clamp(-4.8, 4.8);
            }
            const maxControlledTilt = 42.0 * math.pi / 180.0;
            final normStick = stick / 0.75;
            final desiredAngle = normStick * maxControlledTilt +
                (mag < 0.06 ? brakeAngleRad : 0.0);
            final angleGain = 3.8 + 1.8 * assist;
            return ((desiredAngle - currentAngle) * angleGain)
                .clamp(-maxRateRad * 0.85, maxRateRad * 0.85);
          }

          final velBody = _orientation.rotateWorldToBody(_velocity);
          final pitchBrake = (velBody.y * 0.024).clamp(-0.14, 0.14);
          final rollBrake = (-velBody.x * 0.024).clamp(-0.14, 0.14);

          targetPitchRate = hybridAxis(
            stick: -rawPitch,
            levelRateErr: levelPitchErr,
            currentAngle: euler.pitch,
            brakeAngleRad: pitchBrake,
          );
          targetRollRate = hybridAxis(
            stick: rawRoll,
            levelRateErr: levelRollErr,
            currentAngle: euler.roll,
            brakeAngleRad: rollBrake,
          );
          targetYawRate = -rateCurve(rawYaw) * maxRateRad * 0.68;
        } else {
          // Acro Puro (quando o piloto desativa explicitamente a assistência).
          targetPitchRate = -rateCurve(rawPitch) * maxRateRad;
          targetRollRate = rateCurve(rawRoll) * maxRateRad;
          targetYawRate = -rateCurve(rawYaw) * maxRateRad * 0.72;
        }

        // Virada coordenada em curvas FPV (alinha o nariz naturalmente ao inclinar no roll).
        if (acroSettings.coordinatedTurn &&
            rawYaw == 0.0 &&
            upBodyZ > 0.35 &&
            (_velocity.x * _velocity.x + _velocity.y * _velocity.y) > 2.25) {
          targetYawRate += (upInBody.x * 1.15).clamp(-1.4, 1.4);
        }

        // Controle vertical inteligente:
        // - Em stick <= -0.80 ou >= 0.80: empuxo manual extremo (corte de descida / potência máx).
        // - Invertido (upBodyZ < 0.25) durante 360°: corta empuxo invertido para não jogar contra o chão!
        // - Normal (-0.80 < stick < 0.80 e upBodyZ >= 0.25): mantém/ajusta altitude com compensação de inclinação.
        final voltageSag = 0.86 + 0.14 * (_batteryPercent / 100.0);
        final effectiveMaxThrust = params.maxTotalThrustN *
            voltageSag *
            voltageSag *
            densityRatio *
            _lastGroundEffect;
        final hoverCmd =
            (params.massKg * params.gravity / math.max(1.0, effectiveMaxThrust))
                .clamp(0.15, 0.72);

        if (acroSettings.manualAcroThrottle) {
          // Throttle contínuo direto estilo rádio FPV real (-1.0 = idle 4%, +1.0 = 100%).
          _vzPid.reset();
          final norm = ((stickThrottle + 1.0) * 0.5).clamp(0.0, 1.0);
          collectiveNormalized = (0.04 + norm * 0.96).clamp(0.04, 1.0);
        } else if (stickThrottle <= -0.80) {
          _vzPid.reset();
          final t = (stickThrottle + 1.0).clamp(0.0, 0.20) / 0.20;
          collectiveNormalized = 0.04 + (hoverCmd * 0.25) * t;
        } else if (stickThrottle >= 0.80) {
          _vzPid.reset();
          collectiveNormalized = hoverCmd + (1.0 - hoverCmd) * stickThrottle;
        } else if (upBodyZ < 0.25) {
          _vzPid.reset();
          collectiveNormalized = 0.04;
        } else {
          final targetVz = stickThrottle * 4.5;
          final vzCmd = _vzPid.update(targetVz - _velocity.z, dt);
          final tiltComp = (1.0 / upBodyZ.clamp(0.50, 1.0)).clamp(1.0, 1.65);
          collectiveNormalized =
              (hoverCmd * (1.0 + vzCmd) * tiltComp).clamp(0.05, 0.90);
        }
        break;
    }

    // PIDs de taxa angular escalados pela inércia do perfil de drone -> deltas do mixer.
    final scalePitch = (params.inertia.x / 0.014).clamp(0.55, 1.8);
    final scaleRoll = (params.inertia.y / 0.014).clamp(0.55, 1.8);
    final scaleYaw = (params.inertia.z / 0.025).clamp(0.55, 1.8);

    final pitchCmd =
        _pitchRatePid.update(targetPitchRate - _omegaBody.x, dt) * scalePitch;
    final rollCmd =
        _rollRatePid.update(targetRollRate - _omegaBody.y, dt) * scaleRoll;
    final yawCmd =
        _yawRatePid.update(targetYawRate - _omegaBody.z, dt) * scaleYaw;

    var base = collectiveNormalized.clamp(0.0, 1.0);
    final deltas = <double>[
      pitchCmd - rollCmd - yawCmd, // FR
      -pitchCmd + rollCmd - yawCmd, // RL
      pitchCmd + rollCmd + yawCmd, // FL
      -pitchCmd - rollCmd + yawCmd, // RR
    ];

    // Desaturação do mixer em todos os modos: escala os deltas diferenciais
    // sem distorcer a direção do torque e baixa o coletivo se estourar o teto.
    // AirMode (levantar o coletivo p/ preservar autoridade em throttle baixo)
    // continua só no Acro, exceto em cut completo (stickThrottle <= -0.85).
    {
      var minDelta = deltas[0];
      var maxDelta = deltas[0];
      for (int i = 1; i < 4; i++) {
        if (deltas[i] < minDelta) minDelta = deltas[i];
        if (deltas[i] > maxDelta) maxDelta = deltas[i];
      }
      final span = maxDelta - minDelta;
      if (span > 1.0) {
        final scale = 1.0 / span;
        for (int i = 0; i < 4; i++) {
          deltas[i] *= scale;
        }
        minDelta *= scale;
        maxDelta *= scale;
      }
      if (base + maxDelta > 1.0) {
        base = (1.0 - maxDelta).clamp(0.0, 1.0);
      }
      if (mode == FlightControlMode.acro &&
          stickThrottle > -0.85 &&
          base + minDelta < 0.02) {
        base = (0.02 - minDelta).clamp(0.0, 1.0);
      }
    }

    // Mixer em X (FR, RL, FL, RR) — consistente com os torques calculados:
    // tauPitch ∝ (t0+t2)-(t1+t3); tauRoll ∝ (t1+t2)-(t0+t3); tauYaw ∝ (t2+t3)-(t0+t1).
    final m0 = (base + deltas[0]).clamp(0.0, 1.0); // FR
    final m1 = (base + deltas[1]).clamp(0.0, 1.0); // RL
    final m2 = (base + deltas[2]).clamp(0.0, 1.0); // FL
    final m3 = (base + deltas[3]).clamp(0.0, 1.0); // RR

    return <double>[m0, m1, m2, m3];
  }

  void _resetControllers() {
    _pitchRatePid.reset();
    _rollRatePid.reset();
    _yawRatePid.reset();
    _vzPid.reset();
  }

  /// Vento 3D com rajadas suaves proporcionais à turbulência configurada.
  Vec3 _computeWindWorld(double t, double altitudeM) {
    if (turbulenceIntensity <= 0.0001) {
      return baseWindWorld;
    }
    final gust = turbulenceIntensity * (0.55 + 0.45 * math.sin(t * 0.37 + 0.6));
    return Vec3(
      baseWindWorld.x + gust * 0.55 * math.sin(t * 1.7),
      baseWindWorld.y + gust * 0.50 * math.cos(t * 1.3 + 0.4),
      baseWindWorld.z + gust * 0.18 * math.sin(t * 2.1),
    );
  }
}

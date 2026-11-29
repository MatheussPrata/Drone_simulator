import 'dart:math' as math;

/// Amostra pontual de telemetria gravada pela caixa-preta (Blackbox).
class BlackboxSample {
  final double timeSec;
  final double speedMs;
  final double altitudeM;
  final double throttle;
  final double batteryPercent;
  final double voltageV;

  const BlackboxSample({
    required this.timeSec,
    required this.speedMs,
    required this.altitudeM,
    required this.throttle,
    required this.batteryPercent,
    required this.voltageV,
  });

  Map<String, dynamic> toJson() => {
        'timeSec': timeSec,
        'speedMs': speedMs,
        'altitudeM': altitudeM,
        'throttle': throttle,
        'batteryPercent': batteryPercent,
        'voltageV': voltageV,
      };

  factory BlackboxSample.fromJson(Map<String, dynamic> json) {
    return BlackboxSample(
      timeSec: (json['timeSec'] as num?)?.toDouble() ?? 0.0,
      speedMs: (json['speedMs'] as num?)?.toDouble() ?? 0.0,
      altitudeM: (json['altitudeM'] as num?)?.toDouble() ?? 0.0,
      throttle: (json['throttle'] as num?)?.toDouble() ?? 0.0,
      batteryPercent: (json['batteryPercent'] as num?)?.toDouble() ?? 0.0,
      voltageV: (json['voltageV'] as num?)?.toDouble() ?? 0.0,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BlackboxSample &&
          runtimeType == other.runtimeType &&
          timeSec == other.timeSec &&
          speedMs == other.speedMs &&
          altitudeM == other.altitudeM &&
          throttle == other.throttle &&
          batteryPercent == other.batteryPercent &&
          voltageV == other.voltageV;

  @override
  int get hashCode => Object.hash(
        timeSec,
        speedMs,
        altitudeM,
        throttle,
        batteryPercent,
        voltageV,
      );
}

/// Gravador de telemetria de voo com amostragem controlada e janela limitada.
class BlackboxRecorder {
  final double sampleIntervalSec;
  final int maxSamples;
  final List<BlackboxSample> _samples = <BlackboxSample>[];

  BlackboxRecorder({
    this.sampleIntervalSec = 0.1,
    this.maxSamples = 1800,
  })  : assert(sampleIntervalSec > 0.0, 'sampleIntervalSec deve ser > 0'),
        assert(maxSamples > 0, 'maxSamples deve ser > 0');

  /// Registra [sample] se respeitar o intervalo mínimo desde a última amostra.
  /// Retorna `true` quando a amostra é aceita.
  bool record(BlackboxSample sample) {
    if (_samples.isNotEmpty) {
      final elapsed = sample.timeSec - _samples.last.timeSec;
      if (elapsed < sampleIntervalSec - 1e-9) {
        return false;
      }
    }
    if (_samples.length >= maxSamples) {
      _samples.removeAt(0);
    }
    _samples.add(sample);
    return true;
  }

  List<BlackboxSample> get samples => List<BlackboxSample>.unmodifiable(_samples);

  bool get isEmpty => _samples.isEmpty;

  double get maxSpeedMs {
    if (_samples.isEmpty) return 0.0;
    var best = _samples.first.speedMs;
    for (final s in _samples) {
      if (s.speedMs > best) best = s.speedMs;
    }
    return best;
  }

  double get maxAltitudeM {
    if (_samples.isEmpty) return 0.0;
    var best = _samples.first.altitudeM;
    for (final s in _samples) {
      if (s.altitudeM > best) best = s.altitudeM;
    }
    return best;
  }

  double get avgThrottle {
    if (_samples.isEmpty) return 0.0;
    var sum = 0.0;
    for (final s in _samples) {
      sum += s.throttle;
    }
    return sum / _samples.length;
  }

  double get minBatteryPercent {
    if (_samples.isEmpty) return 0.0;
    var lowest = _samples.first.batteryPercent;
    for (final s in _samples) {
      if (s.batteryPercent < lowest) lowest = s.batteryPercent;
    }
    return lowest;
  }

  double get batteryUsedPercent {
    if (_samples.length < 2) return 0.0;
    final used = _samples.first.batteryPercent - _samples.last.batteryPercent;
    return used.clamp(0.0, 100.0).toDouble();
  }

  double get durationSec {
    if (_samples.length < 2) return 0.0;
    return math.max(0.0, _samples.last.timeSec - _samples.first.timeSec);
  }

  void clear() {
    _samples.clear();
  }
}

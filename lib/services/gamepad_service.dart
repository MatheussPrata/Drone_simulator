import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:drone_simulator/models/control_settings.dart';
import 'package:drone_simulator/simulation/simulator_controller.dart';

/// Ponte de entrada para controles físicos (Gamepad/HID Android via MethodChannel)
/// e atalhos de teclado em desktop/emulador.
class GamepadInputBridge {
  static const MethodChannel channel =
      MethodChannel('com.dronesim.drone_simulator/gamepad');
  static const double axisDeadzone = 0.08;

  static final Set<LogicalKeyboardKey> _axisKeys = <LogicalKeyboardKey>{
    LogicalKeyboardKey.keyW,
    LogicalKeyboardKey.keyS,
    LogicalKeyboardKey.keyA,
    LogicalKeyboardKey.keyD,
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
  };

  static final Map<LogicalKeyboardKey, String> _actionKeyMap =
      <LogicalKeyboardKey, String>{
    LogicalKeyboardKey.space: 'arm_takeoff',
    LogicalKeyboardKey.keyL: 'land',
    LogicalKeyboardKey.keyH: 'rth',
    LogicalKeyboardKey.keyM: 'cycle_flight_mode',
    LogicalKeyboardKey.keyC: 'toggle_camera',
    LogicalKeyboardKey.keyR: 'reset',
  };

  final SimulatorController controller;

  final ValueNotifier<bool> _connectedNotifier = ValueNotifier<bool>(false);
  String? _connectedDeviceName;
  ControlSettings _controlSettings;

  double _lastRawLeftX = 0.0;
  double _lastRawLeftY = 0.0;
  double _lastRawRightX = 0.0;
  double _lastRawRightY = 0.0;

  String? _capturingAction;
  void Function(String buttonCode)? _onButtonCaptured;

  final Set<LogicalKeyboardKey> _pressedKeys = <LogicalKeyboardKey>{};
  bool _attached = false;

  GamepadInputBridge({
    required this.controller,
    ControlSettings controlSettings = const ControlSettings(),
  }) : _controlSettings = controlSettings;

  bool get isConnected => _connectedNotifier.value;
  bool get isGamepadConnected => _connectedNotifier.value;
  set isGamepadConnected(bool value) => _connectedNotifier.value = value;

  String? get connectedDeviceName => _connectedDeviceName;
  ValueListenable<bool> get connectedListenable => _connectedNotifier;
  ControlSettings get controlSettings => _controlSettings;

  bool get isCapturingButton => _capturingAction != null;
  String? get capturingAction => _capturingAction;

  void updateControlSettings(ControlSettings settings) {
    _controlSettings = settings;
  }

  /// Captura os últimos valores brutos dos 4 eixos como offsets de centro.
  Map<String, double> captureCenterCalibration() {
    return <String, double>{
      'lx': _lastRawLeftX.clamp(-0.5, 0.5).toDouble(),
      'ly': _lastRawLeftY.clamp(-0.5, 0.5).toDouble(),
      'rx': _lastRawRightX.clamp(-0.5, 0.5).toDouble(),
      'ry': _lastRawRightY.clamp(-0.5, 0.5).toDouble(),
    };
  }

  /// Inicia a captura do próximo botão/tecla pressionado para remapear [action].
  void startButtonCapture(
    String action,
    void Function(String buttonCode) onCaptured,
  ) {
    _capturingAction = action;
    _onButtonCaptured = onCaptured;
  }

  /// Cancela qualquer captura de botão pendente.
  void cancelButtonCapture() {
    _capturingAction = null;
    _onButtonCaptured = null;
  }

  /// Remove ruído próximo ao centro e reescala suavemente o restante até 1.0.
  static double applyDeadzone(double value, [double deadzone = axisDeadzone]) {
    final clamped = value.clamp(-1.0, 1.0);
    final dz = deadzone.clamp(0.0, 0.95);
    final absVal = clamped.abs();
    if (absVal < dz) return 0.0;
    final scaled = (absVal - dz) / (1.0 - dz);
    return clamped.sign * scaled.clamp(0.0, 1.0);
  }

  void attach() {
    if (_attached) return;
    _attached = true;
    try {
      channel.setMethodCallHandler(_onMethodCall);
    } catch (_) {
      // Testes unitários puros sem ServicesBinding inicializado.
    }
  }

  void detach() {
    if (!_attached) return;
    _attached = false;
    _pressedKeys.clear();
    cancelButtonCapture();
    try {
      channel.setMethodCallHandler(null);
    } catch (_) {
      // Sem binding ativo.
    }
  }

  void _markConnected(String? deviceName) {
    if (!_connectedNotifier.value) {
      _connectedNotifier.value = true;
    }
    if (deviceName != null && deviceName.isNotEmpty) {
      _connectedDeviceName = deviceName;
    }
  }

  Future<dynamic> _onMethodCall(MethodCall call) async {
    final args = call.arguments;
    if (args is! Map) return null;

    if (call.method == 'axes') {
      handleAxisEvent(
        leftX: (args['leftX'] as num?)?.toDouble() ?? 0.0,
        leftY: (args['leftY'] as num?)?.toDouble() ?? 0.0,
        rightX: (args['rightX'] as num?)?.toDouble() ?? 0.0,
        rightY: (args['rightY'] as num?)?.toDouble() ?? 0.0,
        deviceName: args['device'] as String?,
      );
    } else if (call.method == 'button') {
      final action = args['action'] as String?;
      final buttonCode = (args['button'] ?? args['code'] ?? action)?.toString();
      final deviceName = args['device'] as String?;
      if (buttonCode != null && buttonCode.isNotEmpty) {
        handleRawButtonEvent(
          buttonCode: buttonCode,
          defaultAction: action,
          deviceName: deviceName,
        );
      }
    }
    return null;
  }

  void handleAxisEvent({
    required double leftX,
    required double leftY,
    required double rightX,
    required double rightY,
    String? deviceName,
  }) {
    _markConnected(deviceName);

    _lastRawLeftX = leftX;
    _lastRawLeftY = leftY;
    _lastRawRightX = rightX;
    _lastRawRightY = rightY;

    final offsets = _controlSettings.gamepadCalibrationOffsets;
    final calLx = (leftX - (offsets['lx'] ?? 0.0)).clamp(-1.0, 1.0);
    final calLy = (leftY - (offsets['ly'] ?? 0.0)).clamp(-1.0, 1.0);
    final calRx = (rightX - (offsets['rx'] ?? 0.0)).clamp(-1.0, 1.0);
    final calRy = (rightY - (offsets['ry'] ?? 0.0)).clamp(-1.0, 1.0);

    final dz = _controlSettings.deadzone;
    final mapped = mapStickAxes(
      mode: _controlSettings.stickMode,
      leftX: applyDeadzone(calLx, dz),
      leftY: -applyDeadzone(calLy, dz),
      rightX: applyDeadzone(calRx, dz),
      rightY: -applyDeadzone(calRy, dz),
      invertThrottle: _controlSettings.invertThrottle,
      invertYaw: _controlSettings.invertYaw,
      invertPitch: _controlSettings.invertPitch,
      invertRoll: _controlSettings.invertRoll,
    );

    controller.setManualInput(
      throttle: mapped.throttle,
      yaw: mapped.yaw,
      pitch: mapped.pitch,
      roll: mapped.roll,
    );
  }

  /// Processa um botão bruto vindo do gamepad, suportando captura de remapeamento
  /// e resolução via [ControlSettings.gamepadButtonOverrides].
  void handleRawButtonEvent({
    required String buttonCode,
    String? defaultAction,
    String? deviceName,
  }) {
    _markConnected(deviceName);

    if (_capturingAction != null) {
      final callback = _onButtonCaptured;
      cancelButtonCapture();
      callback?.call(buttonCode);
      return;
    }

    final resolved = _resolveActionForButton(buttonCode, defaultAction);
    if (resolved != null) {
      handleButtonAction(resolved);
    }
  }

  String? _resolveActionForButton(String buttonCode, String? defaultAction) {
    final overrides = _controlSettings.gamepadButtonOverrides;
    for (final entry in overrides.entries) {
      if (entry.value == buttonCode) {
        return entry.key;
      }
    }
    return defaultAction;
  }

  void handleButtonAction(String action) {
    switch (action) {
      case 'arm_takeoff':
        if (controller.isLanded) {
          controller.armAndTakeoff();
        } else if (controller.isCrashed) {
          controller.respawn();
        }
        break;
      case 'land':
        controller.land();
        break;
      case 'rth':
        controller.triggerRTH();
        break;
      case 'cycle_flight_mode':
        controller.cycleFlightMode();
        break;
      case 'toggle_camera':
        controller.toggleCameraMode();
        break;
      case 'reset':
        if (controller.isRaceMode ||
            controller.isFreestyle ||
            controller.isMissionMode) {
          controller.restartRace();
        } else {
          controller.reset();
        }
        break;
    }
  }

  KeyEventResult handleKeyEvent(KeyEvent event) {
    final key = event.logicalKey;

    if (_capturingAction != null && event is KeyDownEvent) {
      final code = key.keyLabel.isNotEmpty
          ? 'KEY_${key.keyLabel.toUpperCase()}'
          : 'KEY_${key.keyId}';
      final callback = _onButtonCaptured;
      cancelButtonCapture();
      callback?.call(code);
      return KeyEventResult.handled;
    }

    if (_axisKeys.contains(key)) {
      if (event is KeyDownEvent) {
        _pressedKeys.add(key);
        _pushKeyboardAxes();
      } else if (event is KeyUpEvent) {
        _pressedKeys.remove(key);
        _pushKeyboardAxes();
      }
      return KeyEventResult.handled;
    }

    final keyCode = key.keyLabel.isNotEmpty
        ? 'KEY_${key.keyLabel.toUpperCase()}'
        : 'KEY_${key.keyId}';
    final action = _resolveActionForButton(keyCode, _actionKeyMap[key]);
    if (action != null) {
      if (event is KeyDownEvent) {
        handleButtonAction(action);
      }
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  void _pushKeyboardAxes() {
    double axis(LogicalKeyboardKey pos, LogicalKeyboardKey neg) {
      final p = _pressedKeys.contains(pos) ? 1.0 : 0.0;
      final n = _pressedKeys.contains(neg) ? 1.0 : 0.0;
      return p - n;
    }

    final mapped = mapStickAxes(
      mode: _controlSettings.stickMode,
      leftX: axis(LogicalKeyboardKey.keyD, LogicalKeyboardKey.keyA),
      leftY: axis(LogicalKeyboardKey.keyW, LogicalKeyboardKey.keyS),
      rightX: axis(LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowLeft),
      rightY: axis(LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.arrowDown),
      invertThrottle: _controlSettings.invertThrottle,
      invertYaw: _controlSettings.invertYaw,
      invertPitch: _controlSettings.invertPitch,
      invertRoll: _controlSettings.invertRoll,
    );

    controller.setManualInput(
      throttle: mapped.throttle,
      yaw: mapped.yaw,
      pitch: mapped.pitch,
      roll: mapped.roll,
    );
  }
}

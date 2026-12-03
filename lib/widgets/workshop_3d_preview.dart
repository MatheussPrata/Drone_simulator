import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'package:drone_simulator/models/drone_profile.dart';
import 'package:drone_simulator/models/radio.dart';
import 'package:drone_simulator/models/workshop.dart';
import 'package:drone_simulator/models/workshop_parts.dart';
import 'package:drone_simulator/widgets/scene3d_web_bridge.dart';

/// Preview 3D interativo da Oficina: usa o motor Three.js offline em WebView
/// (Android/iOS) e um CustomPainter de fallback limpo em ambiente de testes.
class Workshop3dPreview extends StatefulWidget {
  final String subject;
  final DroneModel? droneModel;
  final DroneTuning tuning;
  final RadioModel? radioModel;
  final int radioUpgradeLevel;
  final WebViewController? customWebViewController;
  final bool initialAutoRotate;

  const Workshop3dPreview({
    super.key,
    this.subject = 'drone',
    this.droneModel,
    this.tuning = const DroneTuning(),
    this.radioModel,
    this.radioUpgradeLevel = 1,
    this.customWebViewController,
    this.initialAutoRotate = true,
  });

  @override
  State<Workshop3dPreview> createState() => _Workshop3dPreviewState();
}

class _Workshop3dPreviewState extends State<Workshop3dPreview> {
  WebViewController? _webViewController;
  Scene3dWebController? _webBridgeController;
  bool _isPageLoaded = false;
  bool _hasLoadError = false;
  bool _autoRotate = true;
  bool _sentOnce = false;
  bool _resetRequested = true;
  double _lastScale = 1.0;

  @override
  void initState() {
    super.initState();
    _autoRotate = widget.initialAutoRotate;
    _initController();
  }

  void _initController() {
    if (widget.customWebViewController != null) {
      _webViewController = widget.customWebViewController;
      _isPageLoaded = true;
      _sendPreviewMode();
      return;
    }

    if (isScene3dWebSupported) {
      _webBridgeController = Scene3dWebController(
        onReady: () {
          if (!mounted) return;
          setState(() {
            _isPageLoaded = true;
            _hasLoadError = false;
          });
          _resetRequested = true;
          _sendPreviewMode();
        },
        onError: (_) {
          if (!mounted) return;
          setState(() {
            _isPageLoaded = false;
            _hasLoadError = true;
          });
        },
      );
      return;
    }

    if (WebViewPlatform.instance == null) return;

    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF05080D))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (String url) {
            if (!mounted) return;
            setState(() {
              _isPageLoaded = true;
              _hasLoadError = false;
            });
            _resetRequested = true;
            _sendPreviewMode();
          },
          onWebResourceError: (WebResourceError error) {
            debugPrint('Erro no Workshop3dPreview: ${error.description}');
            if (!mounted) return;
            setState(() {
              _isPageLoaded = false;
              _hasLoadError = true;
            });
          },
        ),
      )
      ..loadFlutterAsset('assets/scene3d/index.html');

    _webViewController = controller;
  }

  @override
  void didUpdateWidget(covariant Workshop3dPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.customWebViewController != widget.customWebViewController) {
      _initController();
      return;
    }
    if (oldWidget.subject != widget.subject ||
        oldWidget.droneModel != widget.droneModel ||
        oldWidget.tuning != widget.tuning ||
        oldWidget.radioModel != widget.radioModel ||
        oldWidget.radioUpgradeLevel != widget.radioUpgradeLevel) {
      _sendPreviewMode();
    }
  }

  void _setAutoRotate(bool value) {
    setState(() => _autoRotate = value);
    if (_webBridgeController != null) {
      _webBridgeController!.callFunction('setWorkshopAutoRotate', value);
      return;
    }
    _webViewController
        ?.runJavaScript('window.setWorkshopAutoRotate($value);')
        .catchError((Object error) {
      debugPrint('Erro ao alternar auto-rotação do preview: $error');
    });
  }

  void _resetCamera() {
    _resetRequested = true;
    if (_webBridgeController != null) {
      _webBridgeController!.callFunction('resetWorkshopCamera', null, false);
      return;
    }
    _webViewController
        ?.runJavaScript('window.resetWorkshopCamera();')
        .catchError((Object error) {
      debugPrint('Erro ao resetar câmera do preview: $error');
    });
  }

  Map<String, dynamic> _buildDronePayload() {
    final tuning = widget.tuning;
    final model = widget.droneModel ??
        WorkshopCatalog.defaultForProfile(DroneProfileType.fpvRacer);
    final decal = WorkshopPartsCatalog.decalById(tuning.decalId) ??
        WorkshopPartsCatalog.defaultDecals.first;
    final motor = WorkshopPartsCatalog.motorById(tuning.motorPartId) ??
        WorkshopPartsCatalog.defaultMotors.first;
    final propeller =
        WorkshopPartsCatalog.propellerById(tuning.propellerPartId) ??
            WorkshopPartsCatalog.defaultPropellers.first;
    final camera = WorkshopPartsCatalog.cameraById(tuning.cameraPartId) ??
        WorkshopPartsCatalog.defaultCameras.first;
    final batteryPart =
        WorkshopPartsCatalog.batteryById(tuning.batteryPartId) ??
            WorkshopPartsCatalog.defaultBatteries.first;
    final gpsPart = WorkshopPartsCatalog.gpsModuleById(tuning.gpsPartId) ??
        WorkshopPartsCatalog.defaultGpsModules.first;

    return {
      'frameType': model.frameType.name,
      'ledColor': tuning.ledColorHex,
      'armColor': tuning.armColorHex,
      'baseFov': tuning.cameraFovDeg,
      'decalId': tuning.decalId,
      'decalPattern': decal.pattern.name,
      'decalAccentHex': _hexString(tuning.decalAccentHex),
      'motorPartId': tuning.motorPartId,
      'motorColorHex': _hexString(tuning.motorColorHex),
      'bellScale': motor.bellScale,
      'propellerPartId': tuning.propellerPartId,
      'propellerColorHex': _hexString(tuning.propellerColorHex),
      'bladeCount': propeller.bladeCount,
      'ducted': propeller.ducted,
      'cameraPartId': tuning.cameraPartId,
      'cameraLensType': camera.lensType.name,
      'batteryPartId': tuning.batteryPartId,
      'batteryVisualStyle': batteryPart.visualStyle,
      'batteryColorHex': batteryPart.defaultColorHex,
      'batteryPackScale': batteryPart.packScale,
      'gpsPartId': tuning.gpsPartId,
      'gpsVisualStyle': gpsPart.visualStyle,
      'gpsColorHex': gpsPart.defaultColorHex,
      'gpsAntennaScale': gpsPart.antennaScale,
    };
  }

  Map<String, dynamic> _buildRadioPayload() {
    final radio = widget.radioModel ?? RadioCatalog.defaultRadios.first;
    return {
      'bodyColorHex': _hexString(radio.bodyColorHex),
      'accentColorHex': _hexString(radio.accentColorHex),
      'tier': radio.tier,
      'antennaStyle': radio.antennaStyle.name,
      'upgradeLevel': widget.radioUpgradeLevel.clamp(1, 3),
    };
  }

  void _sendPreviewMode() {
    final payload = <String, dynamic>{
      'enabled': true,
      'subject': widget.subject == 'radio' ? 'radio' : 'drone',
      'autoRotate': _autoRotate,
      'resetCamera': _resetRequested || !_sentOnce,
      'drone': _buildDronePayload(),
      'radio': _buildRadioPayload(),
    };
    final rawJson = jsonEncode(payload);
    if (_webBridgeController != null) {
      if (!_webBridgeController!.isReady) return;
      _webBridgeController!.callFunction('setWorkshopPreviewMode', rawJson);
      _sentOnce = true;
      _resetRequested = false;
      return;
    }

    final controller = _webViewController;
    if (controller == null) return;

    final json = rawJson.replaceAll("'", "\\'");
    controller
        .runJavaScript("window.setWorkshopPreviewMode('$json');")
        .then((_) {
      _sentOnce = true;
      _resetRequested = false;
    }).catchError((Object error) {
      debugPrint('Erro ao enviar preview 3D ao WebView: $error');
    });
  }

  static String _hexString(int value) {
    final rgb = value & 0xFFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toLowerCase()}';
  }

  bool get _hasWebView =>
      widget.customWebViewController != null ||
      _webBridgeController != null ||
      WebViewPlatform.instance != null;

  @override
  void dispose() {
    _webBridgeController?.dispose();
    _webBridgeController = null;
    _webViewController = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final droneModel = widget.droneModel ??
        WorkshopCatalog.defaultForProfile(DroneProfileType.fpvRacer);
    final radioModel = widget.radioModel ?? RadioCatalog.defaultRadios.first;

    return Container(
      key: const Key('workshop_3d_preview'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFF05080D),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0x3300E5FF)),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_hasWebView && _webBridgeController != null && !_hasLoadError)
            Listener(
              onPointerSignal: (event) {
                if (event is PointerScrollEvent) {
                  final factor = event.scrollDelta.dy > 0 ? 1.08 : 0.92;
                  _webBridgeController?.sendZoomDelta(factor);
                }
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onScaleStart: (_) => _lastScale = 1.0,
                onScaleUpdate: (details) {
                  final d = details.focalPointDelta;
                  if (d.dx != 0.0 || d.dy != 0.0) {
                    _webBridgeController?.sendOrbitDelta(d.dx, d.dy);
                  }
                  if ((details.scale - _lastScale).abs() > 0.01 &&
                      _lastScale > 0) {
                    final ratio = _lastScale / details.scale;
                    _lastScale = details.scale;
                    _webBridgeController?.sendZoomDelta(ratio.clamp(0.85, 1.18));
                  }
                },
                child: IgnorePointer(
                  ignoring: true,
                  child: Scene3dWebView(
                    key: const Key('workshop_3d_webview'),
                    controller: _webBridgeController!,
                  ),
                ),
              ),
            )
          else if (_hasWebView && _webViewController != null && !_hasLoadError)
            WebViewWidget(
              key: const Key('workshop_3d_webview'),
              controller: _webViewController!,
            )
          else
            RepaintBoundary(
              child: CustomPaint(
                key: const Key('workshop_3d_fallback'),
                painter: _Workshop3dFallbackPainter(
                  subject: widget.subject,
                  droneModel: droneModel,
                  tuning: widget.tuning,
                  radioModel: radioModel,
                  radioUpgradeLevel: widget.radioUpgradeLevel,
                ),
              ),
            ),
          Positioned(
            top: 10,
            left: 10,
            child: _buildBadge(),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: _buildControls(),
          ),
          if (_hasWebView && !_isPageLoaded && !_hasLoadError)
            const Positioned(
              left: 0,
              right: 0,
              bottom: 12,
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.0,
                    color: Colors.cyanAccent,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBadge() {
    return Container(
      key: const Key('workshop_3d_badge'),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF00E5FF), Color(0xFF7C4DFF)],
        ),
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(color: Color(0x5500E5FF), blurRadius: 10),
        ],
      ),
      child: const Text(
        '3D INTERATIVO',
        style: TextStyle(
          color: Colors.black,
          fontSize: 9,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Widget _buildControls() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _PreviewControlButton(
          key: const Key('workshop_btn_autorotate'),
          icon: _autoRotate ? Icons.autorenew_rounded : Icons.pause_rounded,
          tooltip: _autoRotate ? 'Pausar auto-girar' : 'Auto-girar',
          onTap: () => _setAutoRotate(!_autoRotate),
        ),
        const SizedBox(height: 6),
        _PreviewControlButton(
          key: const Key('workshop_btn_reset_camera'),
          icon: Icons.center_focus_strong_rounded,
          tooltip: 'Resetar câmera',
          onTap: _resetCamera,
        ),
      ],
    );
  }
}

class _PreviewControlButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _PreviewControlButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: const Color(0xCC0B1720),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(9),
          side: const BorderSide(color: Color(0x5500E5FF)),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(9),
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: Icon(icon, size: 17, color: Colors.cyanAccent),
          ),
        ),
      ),
    );
  }
}

class _Workshop3dFallbackPainter extends CustomPainter {
  final String subject;
  final DroneModel droneModel;
  final DroneTuning tuning;
  final RadioModel radioModel;
  final int radioUpgradeLevel;

  const _Workshop3dFallbackPainter({
    required this.subject,
    required this.droneModel,
    required this.tuning,
    required this.radioModel,
    required this.radioUpgradeLevel,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final subjectName = subject == 'radio' ? 'radio' : 'drone';
    final accent = _parseHexString(
      subjectName == 'radio'
          ? _intToHex(radioModel.accentColorHex)
          : tuning.ledColorHex,
      const Color(0xFF00E5FF),
    );
    _paintBackdrop(canvas, size, accent);

    canvas.save();
    final scale = math.min(size.width, size.height) / 260.0;
    canvas.translate(size.width / 2, size.height * 0.48);
    canvas.scale(scale, scale);
    if (subjectName == 'radio') {
      _paintRadio(canvas, accent);
    } else {
      _paintDrone(canvas, accent);
    }
    canvas.restore();
  }

  void _paintBackdrop(Canvas canvas, Size size, Color accent) {
    final rect = Offset.zero & size;
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF071018), Color(0xFF0A1420), Color(0xFF03060A)],
      ).createShader(rect);
    canvas.drawRect(rect, bgPaint);

    final glowCenter = Offset(size.width / 2, size.height * 0.7);
    final glowRadius = size.shortestSide * 0.44;
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [accent.withOpacity(0.22), Colors.transparent],
      ).createShader(
        Rect.fromCircle(center: glowCenter, radius: glowRadius),
      );
    canvas.drawCircle(glowCenter, glowRadius, glowPaint);

    final stageRect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * 0.76),
      width: size.width * 0.66,
      height: size.height * 0.14,
    );
    canvas.drawOval(
      stageRect,
      Paint()..color = const Color(0xFF0C141C),
    );
    canvas.drawOval(
      stageRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = accent.withOpacity(0.85),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: stageRect.center,
        width: stageRect.width * 0.62,
        height: stageRect.height * 0.62,
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = accent.withOpacity(0.35),
    );

    final gridPaint = Paint()
      ..color = accent.withOpacity(0.12)
      ..strokeWidth = 0.8;
    for (var i = -3; i <= 3; i++) {
      final y = stageRect.center.dy + i * stageRect.height * 0.12;
      canvas.drawLine(
        Offset(stageRect.left + 10, y),
        Offset(stageRect.right - 10, y),
        gridPaint,
      );
    }
  }

  void _paintDrone(Canvas canvas, Color ledColor) {
    final armColor =
        _parseHexString(tuning.armColorHex, const Color(0xFF181A1C));
    final motorColor = _hexToColor(tuning.motorColorHex);
    final propColor = _hexToColor(tuning.propellerColorHex);
    final decal = WorkshopPartsCatalog.decalById(tuning.decalId) ??
        WorkshopPartsCatalog.defaultDecals.first;
    final motorPart = WorkshopPartsCatalog.motorById(tuning.motorPartId) ??
        WorkshopPartsCatalog.defaultMotors.first;
    final propeller =
        WorkshopPartsCatalog.propellerById(tuning.propellerPartId) ??
            WorkshopPartsCatalog.defaultPropellers.first;
    final cameraPart = WorkshopPartsCatalog.cameraById(tuning.cameraPartId) ??
        WorkshopPartsCatalog.defaultCameras.first;
    final batteryPart =
        WorkshopPartsCatalog.batteryById(tuning.batteryPartId) ??
            WorkshopPartsCatalog.defaultBatteries.first;
    final gpsPart = WorkshopPartsCatalog.gpsModuleById(tuning.gpsPartId) ??
        WorkshopPartsCatalog.defaultGpsModules.first;
    final accent = _hexToColor(tuning.decalAccentHex);

    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 82), width: 150, height: 24),
      Paint()..color = Colors.black.withOpacity(0.35),
    );

    final points = <Offset>[
      const Offset(-70, -56),
      const Offset(70, -56),
      const Offset(-70, 56),
      const Offset(70, 56),
    ];

    final armPaint = Paint()
      ..color = armColor
      ..strokeWidth = droneModel.frameType == DroneFrameType.xclass ? 10 : 8
      ..strokeCap = StrokeCap.round;
    for (final point in points) {
      canvas.drawLine(Offset.zero, point, armPaint);
    }

    for (var i = 0; i < points.length; i++) {
      final point = points[i];
      const motorRadius = 15.0;
      canvas.drawCircle(point, motorRadius, Paint()..color = motorColor);
      canvas.drawCircle(
        point,
        motorRadius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white.withOpacity(0.18),
      );
      if (motorPart.bellScale > 1.05) {
        canvas.drawCircle(
          point,
          motorRadius + 3.5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4
            ..color = const Color(0xFFD8E2EC),
        );
      }

      final bladePaint = Paint()
        ..color = propColor.withOpacity(0.82)
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round;
      for (var b = 0; b < propeller.bladeCount; b++) {
        final angle = (math.pi * 2 / propeller.bladeCount) * b + i * 0.4;
        final end = point +
            Offset(math.cos(angle), math.sin(angle)) *
                (34 + motorRadius * 0.15);
        canvas.drawLine(point, end, bladePaint);
      }

      canvas.drawCircle(
        point + const Offset(-13, -11),
        4.2,
        Paint()..color = ledColor,
      );
      canvas.drawCircle(
        point + const Offset(-13, -11),
        7.0,
        Paint()..color = ledColor.withOpacity(0.24),
      );
    }

    final bodyRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-31, -46, 62, 92),
      const Radius.circular(12),
    );
    canvas.drawRRect(bodyRect, Paint()..color = const Color(0xFF24282C));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-24, -38, 48, 76),
        const Radius.circular(9),
      ),
      Paint()..color = const Color(0xFF1B1F23),
    );
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-24, -38, 48, 76),
        const Radius.circular(9),
      ),
    );
    _paintDecalPattern(canvas, decal.pattern, accent);
    canvas.restore();

    _paintBattery(canvas, batteryPart);
    _paintGpsModule(canvas, gpsPart);
    _paintCameraLens(canvas, cameraPart.lensType);
  }

  void _paintBattery(Canvas canvas, BatteryPart battery) {
    final packColor = _parseHexString(
      battery.defaultColorHex,
      const Color(0xFF1E293B),
    );
    final scale = battery.packScale.clamp(0.7, 1.5).toDouble();
    final black = Paint()..color = const Color(0xFF0B0D10);
    final metal = Paint()..color = const Color(0xFFC7D0D9);
    final style = battery.visualStyle;

    if (style == 'liion_cells') {
      final cells = battery.cellCount >= 4 ? 4 : 3;
      final cellW = 10.0 * scale;
      final startX = -cellW * (cells - 1) / 2;
      for (var c = 0; c < cells; c++) {
        final x = startX + c * cellW;
        final rect = Rect.fromCenter(
          center: Offset(x, 8),
          width: cellW * 0.82,
          height: 50 * scale,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(5)),
          Paint()..color = packColor,
        );
        canvas.drawRect(
          Rect.fromCenter(
            center: rect.topCenter,
            width: cellW * 0.82,
            height: 3,
          ),
          metal,
        );
        canvas.drawRect(
          Rect.fromCenter(
            center: rect.bottomCenter,
            width: cellW * 0.82,
            height: 3,
          ),
          metal,
        );
      }
      canvas.drawRect(
        Rect.fromCenter(
          center: const Offset(0, 8),
          width: cellW * cells,
          height: 8,
        ),
        black,
      );
      return;
    }

    final heavy = style == 'heavy_6s';
    final race = style == 'race_pack';
    final width = (heavy ? 46.0 : 34.0) * scale;
    final height = (heavy ? 60.0 : 48.0) * scale;
    final rect = Rect.fromCenter(
      center: Offset(0, heavy ? 10 : 6),
      width: width,
      height: height,
    );
    final packRect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(race ? 4 : 7),
    );
    final shellColor = race || heavy ? const Color(0xFF1B2026) : packColor;
    canvas.drawRRect(packRect, Paint()..color = shellColor);
    canvas.drawRRect(
      packRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = Colors.black.withOpacity(0.4),
    );

    if (race) {
      final stripe = Rect.fromCenter(
        center: rect.center,
        width: width * 0.34,
        height: height * 0.8,
      );
      canvas.save();
      canvas.clipRRect(packRect);
      canvas.drawRect(stripe, Paint()..color = packColor);
      canvas.drawRect(
        Rect.fromLTWH(rect.left, rect.top, width, height * 0.16),
        Paint()..color = const Color(0xFF11151A).withOpacity(0.6),
      );
      canvas.restore();
    } else if (heavy) {
      canvas.drawRect(
        Rect.fromCenter(
          center: rect.center,
          width: width * 0.30,
          height: height * 0.82,
        ),
        Paint()..color = packColor,
      );
    }

    final strapCount = heavy || race ? 2 : 1;
    for (var i = 0; i < strapCount; i++) {
      final y = strapCount == 1
          ? rect.center.dy
          : rect.top + height * (0.32 + i * 0.34);
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(rect.center.dx, y),
          width: width + 3,
          height: heavy ? 8 : 6,
        ),
        black,
      );
    }

    if (heavy) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(rect.center.dx + width * 0.2, rect.bottom - 6),
            width: 14,
            height: 8,
          ),
          const Radius.circular(2),
        ),
        black,
      );
    }

    if (style == 'compact_lipo') {
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(rect.center.dx, rect.center.dy - height * 0.12),
          width: width * 0.6,
          height: 5,
        ),
        Paint()..color = const Color(0xFFE2E8F0),
      );
    }

    if (race || heavy) {
      final cableY = rect.bottom + 4;
      final red = Paint()
        ..color = const Color(0xFFD12B2B)
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      final blackWire = Paint()
        ..color = const Color(0xFF141414)
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(rect.center.dx - 5, rect.bottom - 2),
        Offset(rect.center.dx - 5, cableY + 6),
        red,
      );
      canvas.drawLine(
        Offset(rect.center.dx + 5, rect.bottom - 2),
        Offset(rect.center.dx + 5, cableY + 6),
        blackWire,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(rect.center.dx, cableY + 9),
            width: 16,
            height: 8,
          ),
          const Radius.circular(2),
        ),
        Paint()..color = const Color(0xFFF5C518),
      );
    }
  }

  void _paintGpsModule(Canvas canvas, GpsPart gps) {
    final gpsColor = _parseHexString(
      gps.defaultColorHex,
      const Color(0xFF64748B),
    );
    final scale = gps.antennaScale.clamp(0.8, 1.6).toDouble();
    final black = Paint()..color = const Color(0xFF0B0D10);
    final carbon = Paint()..color = const Color(0xFF15181C);
    final white = Paint()..color = const Color(0xFFE8EDF2);
    final metal = Paint()..color = const Color(0xFFC7D0D9);
    final led = Paint()..color = const Color(0xFF1CFF6A);
    final style = gps.visualStyle;
    const base = Offset(0, 45);

    if (style == 'ceramic_fin') {
      final fin = Path()
        ..moveTo(base.dx - 12 * scale, base.dy + 14)
        ..lineTo(base.dx - 8 * scale, base.dy - 8 * scale)
        ..lineTo(base.dx + 8 * scale, base.dy - 8 * scale)
        ..lineTo(base.dx + 12 * scale, base.dy + 14)
        ..close();
      canvas.drawPath(fin, black);
      final patch = Rect.fromCenter(
        center: Offset(base.dx, base.dy - 6 * scale),
        width: 20 * scale,
        height: 10,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(patch, const Radius.circular(2)),
        Paint()..color = gpsColor,
      );
      canvas.drawCircle(
        Offset(base.dx, base.dy - 6 * scale),
        3.2 * scale,
        metal,
      );
      canvas.drawCircle(
        Offset(base.dx + 9 * scale, base.dy - 2),
        2.4,
        led,
      );
      return;
    }

    if (style == 'mast_puck') {
      final mastTop = base.dy + 32 * scale;
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(base.dx, (base.dy + mastTop) / 2),
          width: 4,
          height: mastTop - base.dy,
        ),
        carbon,
      );
      canvas.drawCircle(
        Offset(base.dx, mastTop),
        13 * scale,
        carbon,
      );
      canvas.drawCircle(
        Offset(base.dx, mastTop),
        8 * scale,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = gpsColor,
      );
      canvas.drawCircle(
        Offset(base.dx, mastTop + 2),
        2.6,
        led,
      );
      return;
    }

    if (style == 'rtk_dual') {
      final towerTop = base.dy + 26 * scale;
      for (final sx in <double>[-6, 6]) {
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(base.dx + sx * scale, (base.dy + towerTop) / 2),
            width: 3,
            height: towerTop - base.dy,
          ),
          carbon,
        );
      }
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(base.dx, towerTop),
          width: 34 * scale,
          height: 5,
        ),
        carbon,
      );
      canvas.drawCircle(
        Offset(base.dx - 7 * scale, towerTop - 8 * scale),
        11 * scale,
        white,
      );
      canvas.drawCircle(
        Offset(base.dx - 7 * scale, towerTop - 8 * scale),
        6 * scale,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = gpsColor,
      );
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(base.dx + 15 * scale, towerTop - 10 * scale),
          width: 3,
          height: 20 * scale,
        ),
        carbon,
      );
      canvas.drawCircle(
        Offset(base.dx + 15 * scale, towerTop - 20 * scale),
        4 * scale,
        Paint()..color = gpsColor,
      );
      canvas.drawCircle(
        Offset(base.dx - 7 * scale, towerTop - 6 * scale),
        3,
        led,
      );
      return;
    }

    // integrated
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: base,
          width: 24 * scale,
          height: 10,
        ),
        const Radius.circular(3),
      ),
      black,
    );
    canvas.drawCircle(base, 8 * scale, carbon);
    canvas.drawCircle(
      base,
      6 * scale,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = gpsColor,
    );
    canvas.drawCircle(
      Offset(base.dx + 8 * scale, base.dy - 3),
      2.2,
      led,
    );
  }

  void _paintDecalPattern(Canvas canvas, DecalPattern pattern, Color accent) {
    const rect = Rect.fromLTWH(-24, -38, 48, 76);
    if (pattern == DecalPattern.none) return;
    final paint = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4;
    if (pattern == DecalPattern.stripes) {
      for (var i = -4; i <= 4; i++) {
        canvas.drawLine(
          Offset(rect.left + i * 12, rect.bottom),
          Offset(rect.left + i * 12 + 40, rect.top),
          paint,
        );
      }
    } else if (pattern == DecalPattern.carbon) {
      const cell = 8.0;
      for (var y = rect.top; y < rect.bottom; y += cell) {
        for (var x = rect.left; x < rect.right; x += cell) {
          final even = (((x - rect.left) / cell).floor() +
                      ((y - rect.top) / cell).floor()) %
                  2 ==
              0;
          if (!even) {
            canvas.drawRect(
              Rect.fromLTWH(x, y, cell, cell),
              Paint()..color = accent.withOpacity(0.35),
            );
          }
        }
      }
    } else if (pattern == DecalPattern.cyber) {
      for (var y = rect.top; y <= rect.bottom; y += 12) {
        canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), paint);
      }
      for (var x = rect.left; x <= rect.right; x += 12) {
        canvas.drawLine(Offset(x, rect.top), Offset(x, rect.bottom), paint);
      }
      canvas.drawCircle(
        rect.center,
        9,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = accent,
      );
    } else if (pattern == DecalPattern.hazard) {
      for (var i = -5; i <= 5; i++) {
        canvas.drawLine(
          Offset(rect.left + i * 12, rect.bottom),
          Offset(rect.left + i * 12 - 28, rect.top),
          Paint()
            ..color = accent
            ..strokeWidth = 5,
        );
      }
    } else if (pattern == DecalPattern.camo) {
      final blobPaint = Paint()..color = accent.withOpacity(0.5);
      canvas.drawOval(
        Rect.fromCenter(
          center: rect.center + const Offset(-7, -10),
          width: 26,
          height: 16,
        ),
        blobPaint,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: rect.center + const Offset(9, 12),
          width: 22,
          height: 15,
        ),
        blobPaint,
      );
    } else if (pattern == DecalPattern.lightning) {
      final path = Path()
        ..moveTo(rect.center.dx - 6, rect.top + 6)
        ..lineTo(rect.center.dx + 10, rect.center.dy - 8)
        ..lineTo(rect.center.dx - 1, rect.center.dy - 2)
        ..lineTo(rect.center.dx + 8, rect.bottom - 6);
      canvas.drawPath(
        path,
        Paint()
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  void _paintCameraLens(Canvas canvas, CameraLensType lensType) {
    final dark = Paint()..color = const Color(0xFF0E1115);
    if (lensType == CameraLensType.analog) {
      canvas.drawCircle(const Offset(0, -52), 8, dark);
      canvas.drawCircle(
        const Offset(0, -52),
        4.4,
        Paint()..color = const Color(0xFF63E6FF),
      );
      return;
    }
    if (lensType == CameraLensType.action4k) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-22, -62, 44, 25),
          const Radius.circular(5),
        ),
        dark,
      );
      canvas.drawCircle(
        const Offset(0, -50),
        8.5,
        Paint()..color = const Color(0xFF1E252B),
      );
      canvas.drawCircle(
        const Offset(0, -50),
        4.8,
        Paint()..color = const Color(0xFF80E8FF),
      );
      return;
    }
    if (lensType == CameraLensType.cinemaGimbal) {
      canvas.drawRect(const Rect.fromLTWH(-30, -64, 60, 8), dark);
      canvas.drawRect(const Rect.fromLTWH(-30, -64, 8, 40), dark);
      canvas.drawRect(const Rect.fromLTWH(22, -64, 8, 40), dark);
      canvas.drawCircle(
        const Offset(0, -46),
        15,
        Paint()..color = const Color(0xFF151A1F),
      );
      canvas.drawCircle(
        const Offset(0, -46),
        8,
        Paint()..color = const Color(0xFF5FD8FF),
      );
      return;
    }
    // starlight
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-18, -62, 36, 24),
        const Radius.circular(5),
      ),
      dark,
    );
    canvas.drawCircle(
      const Offset(0, -50),
      11,
      Paint()..color = const Color(0x332BFF9A),
    );
    canvas.drawCircle(
      const Offset(0, -50),
      6.5,
      Paint()..color = const Color(0xFF2BFF9A),
    );
  }

  void _paintRadio(Canvas canvas, Color accent) {
    final bodyColor = _hexToColor(radioModel.bodyColorHex);
    final tier = radioModel.tier.clamp(1, 4).toInt();
    final upgrade = radioUpgradeLevel.clamp(1, 3).toInt();

    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 88), width: 140, height: 22),
      Paint()..color = Colors.black.withOpacity(0.35),
    );

    final body = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-58, -74, 116, 148),
      const Radius.circular(18),
    );
    canvas.drawRRect(body, Paint()..color = bodyColor);
    canvas.drawRRect(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white.withOpacity(0.14),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-66, -30, 14, 78),
        const Radius.circular(7),
      ),
      Paint()..color = bodyColor,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(52, -30, 14, 78),
        const Radius.circular(7),
      ),
      Paint()..color = bodyColor,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-66, -78, 132, 12),
        const Radius.circular(6),
      ),
      Paint()..color = const Color(0xFF10151A),
    );

    final screenRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-39, -56, 78, 40),
      const Radius.circular(6),
    );
    canvas.drawRRect(
      screenRect,
      Paint()..color = accent.withOpacity(0.18),
    );
    canvas.drawRRect(
      screenRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = accent,
    );
    final screenLine = Paint()
      ..color = accent.withOpacity(0.8)
      ..strokeWidth = 2;
    canvas.drawLine(
      const Offset(-31, -46),
      const Offset(20, -46),
      screenLine,
    );
    canvas.drawLine(
      const Offset(-31, -38),
      const Offset(4, -38),
      screenLine,
    );
    canvas.drawLine(
      const Offset(-31, -30),
      const Offset(28, -30),
      screenLine,
    );

    // Gimbals + sticks.
    for (final gx in <double>[-30, 30]) {
      canvas.drawCircle(
        Offset(gx, 8),
        16,
        Paint()..color = const Color(0xFF0B0F14),
      );
      canvas.drawCircle(
        Offset(gx, 8),
        16,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = accent.withOpacity(0.7),
      );
      final stickEnd = Offset(gx + (gx < 0 ? -5 : 5), 38);
      canvas.drawLine(
        Offset(gx, 8),
        stickEnd,
        Paint()
          ..color = const Color(0xFFC7D4E0)
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(
        stickEnd,
        6,
        Paint()..color = const Color(0xFFE4EBF2),
      );
    }

    // Switches superiores conforme o tier.
    final switchCount = math.max(2, math.min(6, tier + 1));
    for (var i = 0; i < switchCount; i++) {
      final x = switchCount > 1 ? -34 + (68 / (switchCount - 1)) * i : 0.0;
      canvas.drawLine(
        Offset(x, -80),
        Offset(x + (i.isEven ? 5 : -5), -92),
        Paint()
          ..color = const Color(0xFFC7D4E0)
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(
        Offset(x + (i.isEven ? 5 : -5), -92),
        3,
        Paint()..color = accent,
      );
    }

    _paintAntenna(canvas, accent, upgrade);
  }

  void _paintAntenna(Canvas canvas, Color accent, int upgradeLevel) {
    const base = Offset(40, -76);
    final paint = Paint()
      ..color = const Color(0xFFC7D4E0)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final style = radioModel.antennaStyle;
    var top = const Offset(40, -120);
    if (style == RadioAntennaStyle.stubby) {
      top = Offset(base.dx + 6, base.dy - (16 + upgradeLevel * 5));
      canvas.drawLine(base, top, paint..strokeWidth = 6);
    } else if (style == RadioAntennaStyle.dipole) {
      top = Offset(base.dx + 2, base.dy - (36 + upgradeLevel * 8));
      canvas.drawLine(base, top, paint);
      canvas.drawLine(
        Offset(top.dx + 4, top.dy + 14),
        Offset(top.dx + 18, top.dy + 2),
        paint,
      );
    } else if (style == RadioAntennaStyle.crossfireT) {
      top = Offset(base.dx + 2, base.dy - (34 + upgradeLevel * 8));
      canvas.drawLine(base, top, paint);
      canvas.drawLine(
        Offset(top.dx - 14, top.dy),
        Offset(top.dx + 14, top.dy),
        paint..strokeWidth = 4,
      );
    } else {
      // dualElrs
      top = Offset(base.dx - 6, base.dy - (34 + upgradeLevel * 8));
      canvas.drawLine(base, top, paint);
      canvas.drawLine(
        Offset(base.dx + 4, base.dy - 8),
        Offset(base.dx + 22, base.dy - (34 + upgradeLevel * 8)),
        paint,
      );
    }

    final ringCount = upgradeLevel + 1;
    for (var i = 0; i < ringCount; i++) {
      final center = Offset(
        base.dx + (top.dx - base.dx) * (0.35 + i * 0.18),
        base.dy + (top.dy - base.dy) * (0.35 + i * 0.18),
      );
      canvas.drawCircle(
        center,
        7 + i * 3.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = accent.withOpacity(0.65 - i * 0.12),
      );
    }
  }

  static Color _hexToColor(int value) => Color(0xFF000000 | (value & 0xFFFFFF));

  static String _intToHex(int value) =>
      '#${(value & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  static Color _parseHexString(String value, Color fallback) {
    var hex = value.trim().replaceAll('#', '');
    if (hex.length == 6) {
      final parsed = int.tryParse(hex, radix: 16);
      if (parsed != null) return Color(0xFF000000 | parsed);
    }
    return fallback;
  }

  @override
  bool shouldRepaint(covariant _Workshop3dFallbackPainter oldDelegate) {
    return oldDelegate.subject != subject ||
        oldDelegate.droneModel != droneModel ||
        oldDelegate.tuning != tuning ||
        oldDelegate.radioModel != radioModel ||
        oldDelegate.radioUpgradeLevel != radioUpgradeLevel;
  }
}

// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:async';
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';

/// Indica que o bridge 3D via `HtmlElementView` + `postMessage` está ativo no Web.
const bool isScene3dWebSupported = true;

/// Controlador da cena Three.js carregada em um `<iframe>` same-origin no Web.
class Scene3dWebController {
  static int _nextViewId = 0;

  final String viewType;
  final VoidCallback? onReady;
  final void Function(String message)? onError;
  late final html.IFrameElement _iframe;
  StreamSubscription<html.MessageEvent>? _messageSub;
  StreamSubscription<html.Event>? _loadSub;
  StreamSubscription<html.Event>? _errorSub;
  StreamSubscription<html.MouseEvent>? _mouseUnlockSub;
  StreamSubscription<html.TouchEvent>? _touchUnlockSub;
  StreamSubscription<html.KeyboardEvent>? _keyUnlockSub;
  bool _isReady = false;

  bool get isReady => _isReady;

  Scene3dWebController({this.onReady, this.onError})
      : viewType = 'drone_sim_scene3d_${++_nextViewId}' {
    _iframe = html.IFrameElement()
      ..src = _buildAssetUrl()
      ..allow = 'autoplay'
      ..style.border = 'none'
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.display = 'block'
      ..style.backgroundColor = '#0b1118'
      ..style.pointerEvents = 'none';

    ui_web.platformViewRegistry.registerViewFactory(
      viewType,
      (int _) => _iframe,
    );

    _messageSub = html.window.onMessage.listen(_handleMessage);
    _loadSub = _iframe.onLoad.listen((_) {
      // Caso o evento `droneSimReady` ocorra antes de o listener escutar,
      // garante a transição de pronto após o carregamento do iframe.
      Future<void>.delayed(const Duration(milliseconds: 120), () {
        if (!_isReady) {
          _markReady();
        }
      });
    });
    _errorSub = _iframe.onError.listen((_) {
      onError?.call('Falha ao carregar o motor 3D WebGL no navegador.');
    });
    _mouseUnlockSub =
        html.window.onMouseDown.listen((_) => _handleUserGesture());
    _touchUnlockSub =
        html.window.onTouchStart.listen((_) => _handleUserGesture());
    _keyUnlockSub = html.window.onKeyDown.listen((_) => _handleUserGesture());
  }

  void _handleUserGesture() {
    if (!_isReady) return;
    unlockAudio();
    _cancelUnlockListeners();
  }

  void _cancelUnlockListeners() {
    _mouseUnlockSub?.cancel();
    _mouseUnlockSub = null;
    _touchUnlockSub?.cancel();
    _touchUnlockSub = null;
    _keyUnlockSub?.cancel();
    _keyUnlockSub = null;
  }

  String _buildAssetUrl([int? cacheBust]) {
    final base = 'assets/assets/scene3d/index.html?bridgeId=$viewType';
    return cacheBust == null ? base : '$base&t=$cacheBust';
  }

  String get _targetOrigin {
    final origin = html.window.location.origin;
    if (origin.isEmpty || origin == 'null') return '*';
    return origin;
  }

  void _handleMessage(html.MessageEvent event) {
    final data = event.data;
    if (data is! Map) return;
    if (data['type'] != 'droneSimReady') return;
    final msgBridgeId = data['bridgeId'];
    if (msgBridgeId is String &&
        msgBridgeId.isNotEmpty &&
        msgBridgeId != viewType) {
      return;
    }
    _markReady();
  }

  void _markReady() {
    if (_isReady) return;
    _isReady = true;
    onReady?.call();
  }

  void callFunction(String fn, [dynamic arg, bool hasArg = true]) {
    if (!_isReady) return;
    final win = _iframe.contentWindow;
    if (win == null) return;
    win.postMessage(
      <String, dynamic>{
        'type': 'droneSimCall',
        'fn': fn,
        'hasArg': hasArg,
        if (hasArg) 'arg': arg,
      },
      _targetOrigin,
    );
  }

  void unlockAudio() {
    final win = _iframe.contentWindow;
    if (win == null) return;
    win.postMessage(
      const <String, dynamic>{'type': 'droneSimUnlockAudio'},
      _targetOrigin,
    );
  }

  void sendOrbitDelta(double dx, double dy) {
    final win = _iframe.contentWindow;
    if (win == null) return;
    win.postMessage(
      <String, dynamic>{
        'type': 'workshopOrbitDelta',
        'dx': dx,
        'dy': dy,
      },
      _targetOrigin,
    );
  }

  void sendZoomDelta(double factor) {
    final win = _iframe.contentWindow;
    if (win == null) return;
    win.postMessage(
      <String, dynamic>{
        'type': 'workshopZoomDelta',
        'factor': factor,
      },
      _targetOrigin,
    );
  }

  void reload() {
    _isReady = false;
    _iframe.src = _buildAssetUrl(DateTime.now().millisecondsSinceEpoch);
  }

  void dispose() {
    _cancelUnlockListeners();
    _messageSub?.cancel();
    _loadSub?.cancel();
    _errorSub?.cancel();
    _iframe.src = 'about:blank';
  }
}

/// Renderiza o `<iframe>` da cena 3D Three.js dentro da árvore Flutter Web.
class Scene3dWebView extends StatelessWidget {
  final Scene3dWebController controller;

  const Scene3dWebView({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return HtmlElementView(viewType: controller.viewType);
  }
}

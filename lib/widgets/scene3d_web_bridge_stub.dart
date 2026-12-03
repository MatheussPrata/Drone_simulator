import 'package:flutter/widgets.dart';

/// Indica se o bridge 3D via `HtmlElementView` + `postMessage` está ativo (Web).
const bool isScene3dWebSupported = false;

/// Stub no-op fora do Flutter Web (Android/iOS/Desktop/Testes).
class Scene3dWebController {
  final VoidCallback? onReady;
  final void Function(String message)? onError;

  Scene3dWebController({this.onReady, this.onError});

  bool get isReady => false;

  void callFunction(String fn, [dynamic arg, bool hasArg = true]) {}
  void unlockAudio() {}
  void sendOrbitDelta(double dx, double dy) {}
  void sendZoomDelta(double factor) {}
  void reload() {}
  void dispose() {}
}

/// Widget stub fora do Flutter Web.
class Scene3dWebView extends StatelessWidget {
  final Scene3dWebController controller;

  const Scene3dWebView({super.key, required this.controller});

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

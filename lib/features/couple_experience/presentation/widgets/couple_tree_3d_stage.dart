import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../core/theme/app_colors.dart';
import 'couple_tree_canvas.dart';

/// Palco 3D Interativo da Árvore do Casal (Three.js / WebGL offline em Android)
/// com fallback limpo para Linux Desktop e testes de widget (`FLUTTER_TEST`).
class CoupleTree3DStage extends StatefulWidget {
  const CoupleTree3DStage({
    super.key,
    required this.level,
    required this.equippedItemIds,
    required this.coupleInitials,
  });

  final int level;
  final List<String> equippedItemIds;
  final String coupleInitials;

  @override
  State<CoupleTree3DStage> createState() => _CoupleTree3DStageState();
}

class _CoupleTree3DStageState extends State<CoupleTree3DStage> {
  WebViewController? _webController;
  bool _pageLoaded = false;

  bool get _useWebView3D {
    if (kIsWeb) return false;
    if (Platform.environment.containsKey('FLUTTER_TEST')) return false;
    if (!Platform.isAndroid) return false;
    return WebViewPlatform.instance != null;
  }

  @override
  void initState() {
    super.initState();
    if (_useWebView3D) {
      final controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0xFF0C1733))
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageFinished: (_) {
              _pageLoaded = true;
              _pushStateToScene();
            },
          ),
        )
        ..loadFlutterAsset('assets/tree_3d/index.html');
      _webController = controller;
    }
  }

  @override
  void didUpdateWidget(covariant CoupleTree3DStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_webController != null &&
        _pageLoaded &&
        (oldWidget.level != widget.level ||
            oldWidget.coupleInitials != widget.coupleInitials ||
            !listEquals(oldWidget.equippedItemIds, widget.equippedItemIds))) {
      _pushStateToScene();
    }
  }

  void _pushStateToScene() {
    final controller = _webController;
    if (controller == null || !_pageLoaded) return;
    final payload = jsonEncode({
      'level': widget.level,
      'coupleInitials': widget.coupleInitials,
      'equippedItemIds': widget.equippedItemIds,
    });
    controller.runJavaScript('window.updateTreeState($payload);');
  }

  void _resetCamera() {
    final controller = _webController;
    if (controller != null && _pageLoaded) {
      controller.runJavaScript('if (window.resetTreeCamera) window.resetTreeCamera();');
    }
  }

  @override
  Widget build(BuildContext context) {
    final use3D = _webController != null;
    return Container(
      key: const ValueKey('couple_tree_stage'),
      height: 295,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (use3D)
            WebViewWidget(
              controller: _webController!,
              gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
                Factory<OneSequenceGestureRecognizer>(
                  () => EagerGestureRecognizer(),
                ),
              },
            )
          else
            CoupleTreeCanvas(
              level: widget.level,
              equippedItemIds: widget.equippedItemIds,
              coupleInitials: widget.coupleInitials,
              includeStageKey: false,
            ),

          // Botão discreto para Resetar Câmera no canto superior direito
          Positioned(
            top: 10,
            right: 10,
            child: Material(
              color: Colors.black.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                key: const ValueKey('reset_tree_camera_button'),
                borderRadius: BorderRadius.circular(999),
                onTap: _resetCamera,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.cameraswitch_outlined,
                        size: 14,
                        color: Colors.white,
                      ),
                      SizedBox(width: 5),
                      Text(
                        'Resetar Câmera',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Indicador sutil na base do palco 3D
          Positioned(
            bottom: 10,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: Container(
                  key: const ValueKey('tree_3d_hud_hint'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.42),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    use3D
                        ? 'Arraste para girar 360° • Toque para interagir'
                        : 'Árvore do Casal • 6 camadas & 54 itens',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

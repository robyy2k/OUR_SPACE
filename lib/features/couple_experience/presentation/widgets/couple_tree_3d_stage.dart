import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../core/theme/app_colors.dart';
import '../../data/models/couple_tree_model.dart';
import 'couple_tree_canvas.dart';
import 'tree_asset_http_server.dart';

/// Palco 3D Real estilo Blender (Three.js + WebGL + modelos `.glb` + Raycaster)
/// com suporte nativo em Android (`webview_flutter`) e Linux Desktop (WebKitGTK),
/// usando fallback leve apenas em `FLUTTER_TEST` ou sistemas sem WebView.
class CoupleTree3DStage extends StatefulWidget {
  const CoupleTree3DStage({
    super.key,
    required this.level,
    required this.equippedItemIds,
    required this.selectedTreeModel,
    required this.placedOrnaments,
    required this.coupleInitials,
    this.activePlacingItem,
    this.onOrnamentPlaced,
    this.onOrnamentSelected,
    this.onCancelPlacing,
  });

  final int level;
  final List<String> equippedItemIds;
  final String selectedTreeModel;
  final List<PlacedTreeOrnament> placedOrnaments;
  final String coupleInitials;
  final CoupleTreeItem? activePlacingItem;
  final ValueChanged<PlacedTreeOrnament>? onOrnamentPlaced;
  final void Function(String instanceId, String itemId)? onOrnamentSelected;
  final VoidCallback? onCancelPlacing;

  @override
  State<CoupleTree3DStage> createState() => _CoupleTree3DStageState();
}

class _CoupleTree3DStageState extends State<CoupleTree3DStage> {
  static const MethodChannel _linuxChannel =
      MethodChannel('our_space/linux_webview');

  final GlobalKey _stageKey = GlobalKey();
  WebViewController? _androidController;
  bool _linuxAvailable = false;
  bool _pageLoaded = false;
  String? _serverUrl;
  Rect? _lastLinuxRect;

  bool get _isRunningInFlutterTest =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  bool get _useAndroidWebView =>
      !kIsWeb &&
      !_isRunningInFlutterTest &&
      Platform.isAndroid &&
      WebViewPlatform.instance != null;

  bool get _useLinuxWebView => !_kIsWebAndNotLinux;

  bool get _kIsWebAndNotLinux =>
      kIsWeb || _isRunningInFlutterTest || !Platform.isLinux;

  @override
  void initState() {
    super.initState();
    if (_useAndroidWebView) {
      _initAndroidWebView();
    } else if (_useLinuxWebView) {
      _initLinuxWebView();
    }
  }

  Future<void> _initAndroidWebView() async {
    final url = await TreeAssetHttpServer.instance.ensureStarted();
    if (!mounted) return;
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0C1733))
      ..addJavaScriptChannel(
        'OurSpaceBridge',
        onMessageReceived: (msg) => _handleBridgeMessage(msg.message),
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            _pageLoaded = true;
            _pushStateToScene();
          },
        ),
      )
      ..loadRequest(Uri.parse(url));

    setState(() {
      _serverUrl = url;
      _androidController = controller;
    });
  }

  Future<void> _initLinuxWebView() async {
    try {
      final available =
          await _linuxChannel.invokeMethod<bool>('isAvailable') ?? false;
      if (!available || !mounted) return;
      final url = await TreeAssetHttpServer.instance.ensureStarted();
      if (!mounted) return;

      _linuxChannel.setMethodCallHandler((call) async {
        if (call.method == 'onPageFinished') {
          _pageLoaded = true;
          _pushStateToScene();
        } else if (call.method == 'onJsMessage' && call.arguments is String) {
          _handleBridgeMessage(call.arguments as String);
        }
      });

      setState(() {
        _linuxAvailable = true;
        _serverUrl = url;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncLinuxRect());
    } catch (_) {
      // Fallback silencioso caso WebKitGTK não esteja disponível.
    }
  }

  void _syncLinuxRect() {
    if (!_linuxAvailable || _serverUrl == null || !mounted) return;
    final box = _stageKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final offset = box.localToGlobal(Offset.zero);
    final rect = offset & box.size;

    if (_lastLinuxRect == null) {
      _lastLinuxRect = rect;
      _linuxChannel.invokeMethod('show', {
        'url': _serverUrl!,
        'x': rect.left,
        'y': rect.top,
        'w': rect.width,
        'h': rect.height,
      });
    } else if (_lastLinuxRect != rect) {
      _lastLinuxRect = rect;
      _linuxChannel.invokeMethod('updateRect', {
        'x': rect.left,
        'y': rect.top,
        'w': rect.width,
        'h': rect.height,
      });
    }
  }

  @override
  void didUpdateWidget(covariant CoupleTree3DStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_pageLoaded &&
        (oldWidget.level != widget.level ||
            oldWidget.coupleInitials != widget.coupleInitials ||
            oldWidget.selectedTreeModel != widget.selectedTreeModel ||
            !listEquals(oldWidget.equippedItemIds, widget.equippedItemIds) ||
            oldWidget.placedOrnaments.length != widget.placedOrnaments.length)) {
      _pushStateToScene();
    }
    if (oldWidget.activePlacingItem?.id != widget.activePlacingItem?.id) {
      _syncPlacingMode();
    }
    if (_linuxAvailable) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncLinuxRect());
    }
  }

  @override
  void dispose() {
    if (_linuxAvailable) {
      _linuxChannel.invokeMethod('hide');
      _linuxChannel.setMethodCallHandler(null);
    }
    super.dispose();
  }

  void _evalJs(String script) {
    if (!_pageLoaded) return;
    if (_androidController != null) {
      _androidController!.runJavaScript(script);
    } else if (_linuxAvailable) {
      _linuxChannel.invokeMethod('evalJs', script);
    }
  }

  void _pushStateToScene() {
    final payload = jsonEncode({
      'level': widget.level,
      'coupleInitials': widget.coupleInitials,
      'selectedTreeModel': widget.selectedTreeModel,
      'equippedItemIds': widget.equippedItemIds,
      'placedOrnaments':
          widget.placedOrnaments.map((o) => o.toMap()).toList(),
    });
    _evalJs('window.updateTreeState($payload);');
  }

  void _syncPlacingMode() {
    final item = widget.activePlacingItem;
    if (item == null) {
      _evalJs('if (window.cancelPlacingItem) window.cancelPlacingItem();');
    } else {
      final spec = jsonEncode({
        'itemId': item.id,
        'slot': item.slot.name,
        'meshIndex': widget.placedOrnaments.length % 8,
      });
      _evalJs('if (window.startPlacingItem) window.startPlacingItem($spec);');
    }
  }

  void _handleBridgeMessage(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      final type = decoded['type'];
      if (type == 'ornamentPlaced' && decoded['ornament'] is Map) {
        final orn = PlacedTreeOrnament.fromMap(
          Map<String, dynamic>.from(decoded['ornament'] as Map),
        );
        widget.onOrnamentPlaced?.call(orn);
      } else if (type == 'ornamentSelected') {
        final instanceId = decoded['instanceId'] as String?;
        final itemId = decoded['itemId'] as String?;
        if (instanceId != null && itemId != null) {
          widget.onOrnamentSelected?.call(instanceId, itemId);
        }
      }
    } catch (_) {}
  }

  void _resetCamera() {
    _evalJs('if (window.resetTreeCamera) window.resetTreeCamera();');
  }

  Offset? _normalizedPointer(Offset globalPos) {
    final box = _stageKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final local = box.globalToLocal(globalPos);
    return Offset(
      (local.dx / box.size.width).clamp(0.0, 1.0),
      (local.dy / box.size.height).clamp(0.0, 1.0),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasWebView = _androidController != null || _linuxAvailable;

    if (_linuxAvailable) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncLinuxRect());
    }

    return DragTarget<CoupleTreeItem>(
      onWillAcceptWithDetails: (details) {
        final item = details.data;
        final spec = jsonEncode({
          'itemId': item.id,
          'slot': item.slot.name,
          'meshIndex': widget.placedOrnaments.length % 8,
        });
        _evalJs('if (window.startPlacingItem) window.startPlacingItem($spec);');
        return true;
      },
      onMove: (details) {
        final norm = _normalizedPointer(details.offset);
        if (norm != null) {
          _evalJs(
            'if (window.updateDragPointer) window.updateDragPointer(${norm.dx}, ${norm.dy});',
          );
        }
      },
      onLeave: (_) {
        _evalJs('if (window.cancelPlacingItem) window.cancelPlacingItem();');
      },
      onAcceptWithDetails: (details) {
        final norm = _normalizedPointer(details.offset);
        if (norm != null && hasWebView && _pageLoaded) {
          _evalJs(
            'if (window.commitDragPointer) window.commitDragPointer(${norm.dx}, ${norm.dy});',
          );
        } else {
          // Fallback placement for tests / non-WebView
          final item = details.data;
          final isTop = item.slot == TreeItemSlot.top;
          final isGround = item.slot == TreeItemSlot.companion;
          widget.onOrnamentPlaced?.call(
            PlacedTreeOrnament(
              instanceId: 'orn_${DateTime.now().millisecondsSinceEpoch}',
              itemId: item.id,
              meshIndex: widget.placedOrnaments.length % 8,
              x: isTop ? 0.0 : (isGround ? 1.1 : 0.45),
              y: isTop ? 3.05 : (isGround ? 0.0 : 1.65),
              z: isTop ? 0.0 : 0.55,
            ),
          );
        }
      },
      builder: (context, candidateData, rejectedData) {
        return Container(
          key: const ValueKey('couple_tree_stage'),
          height: 305,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: candidateData.isNotEmpty
                  ? AppColors.accentBlueOf(context)
                  : AppColors.borderOf(context),
              width: candidateData.isNotEmpty ? 2.0 : 1.0,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            key: _stageKey,
            fit: StackFit.expand,
            children: [
              if (_androidController != null)
                WebViewWidget(
                  controller: _androidController!,
                  gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
                    Factory<OneSequenceGestureRecognizer>(
                      () => EagerGestureRecognizer(),
                    ),
                  },
                )
              else if (_linuxAvailable)
                Container(
                  color: const Color(0xFF0C1733),
                  alignment: Alignment.center,
                  child: const SizedBox.shrink(),
                )
              else
                CoupleTreeCanvas(
                  level: widget.level,
                  equippedItemIds: widget.equippedItemIds,
                  coupleInitials: widget.coupleInitials,
                  includeStageKey: false,
                ),

              // Botão discreto para Resetar Câmera
              Positioned(
                top: 10,
                right: 10,
                child: Material(
                  color: Colors.black.withValues(alpha: 0.48),
                  borderRadius: BorderRadius.circular(999),
                  child: InkWell(
                    key: const ValueKey('reset_tree_camera_button'),
                    borderRadius: BorderRadius.circular(999),
                    onTap: _resetCamera,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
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

              if (widget.activePlacingItem != null)
                Positioned(
                  top: 10,
                  left: 10,
                  child: Material(
                    color: AppColors.accentBlueOf(context)
                        .withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(999),
                    child: InkWell(
                      onTap: widget.onCancelPlacing,
                      borderRadius: BorderRadius.circular(999),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.touch_app_outlined,
                              size: 14,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'Toque na árvore: ${widget.activePlacingItem!.name} (Cancelar)',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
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
                        color: Colors.black.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        hasWebView
                            ? 'Arraste para girar 360° • Arraste enfeites para os galhos'
                            : 'Árvore 3D Blender • 6 camadas & 54 itens',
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
      },
    );
  }
}

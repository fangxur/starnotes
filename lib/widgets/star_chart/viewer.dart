// StarChart Viewer - 支持手势缩放/平移的星图容器（含闪烁动画 + 新星诞生动效驱动）
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:aurora_notes/providers/star_chart_provider.dart';
import 'painter.dart';

class StarChartViewer extends ConsumerStatefulWidget {
  const StarChartViewer({super.key});

  @override
  ConsumerState<StarChartViewer> createState() => _StarChartViewerState();
}

class _StarChartViewerState extends ConsumerState<StarChartViewer>
    with TickerProviderStateMixin {
  Offset _offset = Offset.zero;
  double _scale = 0.35;
  bool _centered = false;

  // 手势开始时的快照，用于焦点不动的缩放计算
  Offset _gestureStartOffset = Offset.zero;
  double _gestureStartScale = 0.35;
  Offset _gestureStartFocal = Offset.zero;

  // 双击缩放
  Offset _doubleTapPosition = Offset.zero;
  late final AnimationController _zoomController;
  Animation<double>? _scaleAnim;
  Animation<Offset>? _offsetAnim;

  static const _minScale = 0.1;
  static const _maxScale = 3.0;
  static const _initialScale = 0.35;
  static const _zoomedInScale = 1.2;

  late final AnimationController _twinkleController;
  late final AnimationController _birthController;

  // 累积相位：解决 repeat() 重置导致的突变问题
  double _twinklePhase = 0.0;
  double _twinklePrevValue = 0.0;

  int? _birthId;

  @override
  void initState() {
    super.initState();
    _twinkleController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    )..repeat()
     ..addListener(() {
        final curr = _twinkleController.value;
        // 处理 wrap-around：curr 突然小于 prev 说明重置了
        final delta = curr >= _twinklePrevValue
            ? curr - _twinklePrevValue
            : (1.0 - _twinklePrevValue) + curr;
        _twinklePhase += delta * 2 * 3.14159265 * 3;
        _twinklePrevValue = curr;
      });

    _birthController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    _zoomController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    )..addListener(() {
        if (_scaleAnim != null && _offsetAnim != null) {
          setState(() {
            _scale = _scaleAnim!.value;
            _offset = _offsetAnim!.value;
          });
        }
      });
  }

  @override
  void dispose() {
    _twinkleController.dispose();
    _birthController.dispose();
    _zoomController.dispose();
    super.dispose();
  }

  void _handleTapUp(
      TapUpDetails details, List<StarNode> nodes, StarChartNotifier notifier) {
    final canvasPoint = (details.localPosition - _offset) / _scale;
    const tapRadius = 18.0;

    for (final node in nodes) {
      if ((node.position - canvasPoint).distance < tapRadius) {
        notifier.selectNode(
            node.id == ref.read(starChartProvider).selectedId ? null : node.id);
        return;
      }
    }
    notifier.selectNode(null);
  }

  void _handleDoubleTap(BoxConstraints constraints) {
    final focal = _doubleTapPosition;
    final double targetScale;
    final Offset targetOffset;

    if (_scale < (_zoomedInScale + _initialScale) / 2) {
      // 当前处于缩小状态 → 以点击点为中心放大
      targetScale = _zoomedInScale;
      final ratio = targetScale / _scale;
      targetOffset = focal * (1 - ratio) + _offset * ratio;
    } else {
      // 当前处于放大状态 → 缩回初始，重新居中
      targetScale = _initialScale;
      const canvasCenter = 1500.0;
      targetOffset = Offset(
        constraints.maxWidth / 2 - canvasCenter * targetScale,
        constraints.maxHeight / 2 - canvasCenter * targetScale,
      );
    }

    _scaleAnim = Tween<double>(begin: _scale, end: targetScale)
        .animate(CurvedAnimation(parent: _zoomController, curve: Curves.easeInOut));
    _offsetAnim = Tween<Offset>(begin: _offset, end: targetOffset)
        .animate(CurvedAnimation(parent: _zoomController, curve: Curves.easeInOut));
    _zoomController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final chartState = ref.watch(starChartProvider);
    final notifier = ref.read(starChartProvider.notifier);

    ref.listen<StarChartState>(starChartProvider, (prev, next) {
      if (next.newlyAddedId != null &&
          next.newlyAddedId != prev?.newlyAddedId) {
        setState(() => _birthId = next.newlyAddedId);
        _birthController.forward(from: 0);
      }
    });

    return LayoutBuilder(
      builder: (context, constraints) {
        if (!_centered &&
            constraints.maxWidth > 0 &&
            constraints.maxHeight > 0) {
          const canvasCenter = 1500.0;
          _offset = Offset(
            constraints.maxWidth / 2 - canvasCenter * _scale,
            constraints.maxHeight / 2 - canvasCenter * _scale,
          );
          _centered = true;
        }

        return GestureDetector(
          onTapUp: (d) => _handleTapUp(d, chartState.nodes, notifier),
          onDoubleTapDown: (d) => _doubleTapPosition = d.localPosition,
          onDoubleTap: () => _handleDoubleTap(constraints),
          onScaleStart: (d) {
            _gestureStartOffset = _offset;
            _gestureStartScale = _scale;
            _gestureStartFocal = d.localFocalPoint;
          },
          onScaleUpdate: (d) {
            setState(() {
              final newScale =
                  (_gestureStartScale * d.scale).clamp(_minScale, _maxScale);
              // 手势起始焦点对应的 canvas 坐标
              final canvasAnchor =
                  (_gestureStartFocal - _gestureStartOffset) / _gestureStartScale;
              // 让该 canvas 坐标始终位于当前焦点下方
              _offset = d.localFocalPoint - canvasAnchor * newScale;
              _scale = newScale;
            });
          },
          child: AnimatedBuilder(
            animation: Listenable.merge([_twinkleController, _birthController]),
            builder: (context, _) {
              final phase = _twinklePhase;
              return CustomPaint(
                painter: StarChartPainter(
                  nodes: chartState.nodes,
                  connections: chartState.connections,
                  searchConnections: chartState.searchConnections,
                  selectedId: chartState.selectedId,
                  highlightedIds: chartState.highlightedIds,
                  canvasOffset: _offset,
                  scale: _scale,
                  twinklePhase: phase,
                  birthId: _birthId,
                  birthPhase: _birthController.value,
                ),
                child: const SizedBox.expand(),
              );
            },
          ),
        );
      },
    );
  }
}

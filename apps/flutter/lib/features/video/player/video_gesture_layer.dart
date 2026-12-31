import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../session/video_feed_session.dart';
import '../session/video_models.dart';
import '../session/video_prefs_controller.dart';
import 'video_player_widgets.dart';

/// 推荐流与整剧共用的播放器手势层：
///
/// - 保留全屏横向拖动进度、双指缩放（缩放层内部处理）与现有双击 / 长按语义；
/// - 双击左 / 中 / 右按手势设置执行动作与秒数；
/// - 长按进入倍速，按住左右拖动在设置范围内无级调速，松手恢复；
/// - 竖滑翻页交给内部的 `PageView`，不做亮度 / 音量手势。
class VideoGestureLayer extends StatefulWidget {
  const VideoGestureLayer({
    super.key,
    required this.session,
    required this.prefs,
    required this.zoom,
    required this.child,
    this.enabled = true,
    this.locked = false,
    this.onTap,
    this.onInteractionChanged,
    this.onHud,
  });

  final VideoFeedSession session;
  final VideoPrefsController prefs;
  final VideoZoomController zoom;
  final Widget child;
  final bool enabled;
  final bool locked;
  final VoidCallback? onTap;
  final ValueChanged<bool>? onInteractionChanged;
  final ValueChanged<String>? onHud;

  @override
  State<VideoGestureLayer> createState() => _VideoGestureLayerState();
}

class _VideoGestureLayerState extends State<VideoGestureLayer> {
  bool _dragging = false;
  Duration _dragBase = Duration.zero;
  double _dragDx = 0;
  double _dragWidth = 1;
  double? _boostRestore;
  double? _boostSpeed;
  double _boostAnchorX = 0;
  double _boostWidth = 1;
  int _doubleTapZone = 1;
  int _activePointers = 0;
  bool _multiTouch = false;

  bool get _blocked => !widget.enabled || widget.locked;

  void _hud(String text) => widget.onHud?.call(text);

  void _setInteraction(bool active) =>
      widget.onInteractionChanged?.call(active);

  void _handleTap() {
    if (_blocked) return;
    widget.onTap?.call();
  }

  void _handleDoubleTapDown(TapDownDetails details) {
    if (_blocked) return;
    final width = math.max(1.0, context.size?.width ?? 1.0);
    final ratio = (details.localPosition.dx / width).clamp(0.0, 1.0);
    _doubleTapZone = ratio < 1 / 3 ? 0 : (ratio > 2 / 3 ? 2 : 1);
  }

  Future<void> _handleDoubleTap() async {
    if (_blocked) return;
    if (widget.zoom.isZoomed) {
      widget.zoom.reset();
      _hud('缩放已复位');
      return;
    }
    final gesture = widget.prefs.gesture;
    final action = switch (_doubleTapZone) {
      0 => gesture.leftAction,
      2 => gesture.rightAction,
      _ => gesture.centerAction,
    };
    switch (action) {
      case VideoDoubleTapAction.none:
        return;
      case VideoDoubleTapAction.togglePlay:
        await widget.session.togglePlay();
      case VideoDoubleTapAction.seekBackward:
        final seconds = gesture.seekSeconds;
        if (widget.session.position <= Duration.zero) return;
        await widget.session.seek(
          widget.session.position - Duration(seconds: seconds),
        );
        _hud('-$seconds 秒');
      case VideoDoubleTapAction.seekForward:
        final seconds = gesture.seekSeconds;
        await widget.session.seek(
          widget.session.position + Duration(seconds: seconds),
        );
        _hud('+$seconds 秒');
    }
  }

  void _dragStart(DragStartDetails details) {
    if (_blocked || _multiTouch || widget.zoom.isZoomed) return;
    _dragging = true;
    _dragBase = widget.session.position;
    _dragDx = 0;
    _dragWidth = math.max(1.0, context.size?.width ?? 1.0);
    _setInteraction(true);
  }

  void _dragUpdate(DragUpdateDetails details) {
    if (!_dragging || _blocked || _multiTouch || widget.zoom.isZoomed) return;
    _dragDx += details.delta.dx;
    final total = widget.session.duration;
    final span = total > Duration.zero ? total : const Duration(minutes: 2);
    final delta = Duration(
      milliseconds: (span.inMilliseconds * _dragDx / _dragWidth).round(),
    );
    final target = _dragBase + delta;
    _hud(
      '${formatVideoClock(target < Duration.zero ? Duration.zero : target)} / '
      '${formatVideoClock(total)}',
    );
  }

  Future<void> _dragEnd(DragEndDetails details) async {
    if (!_dragging) return;
    _dragging = false;
    if (_blocked || _multiTouch || widget.zoom.isZoomed) {
      _setInteraction(false);
      return;
    }
    final total = widget.session.duration;
    final span = total > Duration.zero ? total : const Duration(minutes: 2);
    final delta = Duration(
      milliseconds: (span.inMilliseconds * _dragDx / _dragWidth).round(),
    );
    await widget.session.seek(_dragBase + delta);
    _setInteraction(false);
  }

  void _dragCancel() {
    if (!_dragging) return;
    _dragging = false;
    _setInteraction(false);
  }

  String _speedLabel(double speed) {
    final text = speed.toStringAsFixed(2);
    final trimmed = text
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
    return '${trimmed}x';
  }

  void _applyBoostSpeed(double speed) {
    _boostSpeed = speed;
    widget.session.setTemporarySpeed(speed);
    _hud('${_speedLabel(speed)} 倍速');
  }

  void _boostStart(LongPressStartDetails details) {
    if (_blocked || _multiTouch || widget.zoom.isZoomed) return;
    if (_boostRestore != null) return;
    final gesture = widget.prefs.gesture;
    _boostRestore = widget.prefs.speed;
    _boostAnchorX = details.localPosition.dx;
    _boostWidth = math.max(1.0, context.size?.width ?? 1.0);
    final initial = 2.0
        .clamp(gesture.longPressMinSpeed, gesture.longPressMaxSpeed)
        .toDouble();
    _boostSpeed = initial;
    widget.session.setTemporarySpeed(initial);
    _hud(
      gesture.longPressVariableSpeed
          ? '${_speedLabel(initial)} 倍速 · 左右拖动调速'
          : '${_speedLabel(initial)} 倍速中',
    );
    _setInteraction(true);
  }

  void _boostMove(LongPressMoveUpdateDetails details) {
    final restore = _boostRestore;
    final gesture = widget.prefs.gesture;
    if (restore == null || !gesture.longPressVariableSpeed) return;
    final minSpeed = gesture.longPressMinSpeed;
    final maxSpeed = gesture.longPressMaxSpeed;
    final dx = details.localPosition.dx - _boostAnchorX;
    final range = maxSpeed - minSpeed;
    final speed = (2.0 + dx / _boostWidth * range * 2.0)
        .clamp(minSpeed, maxSpeed)
        .toDouble();
    if (_boostSpeed != null && (_boostSpeed! - speed).abs() < 0.01) return;
    _applyBoostSpeed(speed);
  }

  void _boostEnd(LongPressEndDetails details) {
    final restore = _boostRestore;
    _boostRestore = null;
    _boostSpeed = null;
    if (restore == null) return;
    widget.session.setTemporarySpeed(restore);
    _hud('${_speedLabel(restore)} 倍速');
    _setInteraction(false);
  }

  void _pointerDown(PointerDownEvent event) {
    _activePointers += 1;
    if (_activePointers > 1 && !_multiTouch) {
      _multiTouch = true;
      _cancelBoost();
    }
  }

  void _pointerUp(PointerEvent event) {
    _activePointers = math.max(0, _activePointers - 1);
    if (_activePointers == 0) _multiTouch = false;
  }

  void _cancelBoost() {
    final restore = _boostRestore;
    if (restore == null) return;
    _boostRestore = null;
    _boostSpeed = null;
    widget.session.setTemporarySpeed(restore);
    _setInteraction(false);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _pointerDown,
      onPointerUp: _pointerUp,
      onPointerCancel: _pointerUp,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _handleTap,
        onDoubleTapDown: _handleDoubleTapDown,
        onDoubleTap: () => unawaited(_handleDoubleTap()),
        onLongPressStart: _boostStart,
        onLongPressMoveUpdate: _boostMove,
        onLongPressEnd: _boostEnd,
        onLongPressCancel: _cancelBoost,
        onHorizontalDragStart: _dragStart,
        onHorizontalDragUpdate: _dragUpdate,
        onHorizontalDragEnd: (details) => unawaited(_dragEnd(details)),
        onHorizontalDragCancel: _dragCancel,
        child: widget.child,
      ),
    );
  }
}

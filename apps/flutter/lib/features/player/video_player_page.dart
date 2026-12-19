import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../capabilities/playback/playback.dart';
import '../../capabilities/player_system/player_system.dart';
import '../../ui/ui.dart';
import 'video_player_models.dart';
import 'video_progress_store.dart';

const _speeds = <double>[0.5, 0.75, 1.0, 1.25, 1.5, 2.0];
const _autoHideDelay = Duration(seconds: 3);
const _hudDelay = Duration(milliseconds: 900);
const _resumeDelay = Duration(milliseconds: 2500);
const _progressTick = Duration(seconds: 5);
const _nextDelay = Duration(milliseconds: 400);
const _resumeThreshold = Duration(seconds: 5);

enum _PlayerPanel { speed, aspect, more }

/// 公共沉浸式视频播放器：下载历史与本地视频库共用。
///
/// 播放器只接收通用 [VideoPlayerItem] 列表和播放 / 系统能力，不依赖下载历史、
/// 任务或视频库页面。
class VideoPlayerPage extends StatefulWidget {
  const VideoPlayerPage({
    super.key,
    required this.items,
    this.initialIndex = 0,
    this.engine,
    this.system,
    this.progressStore,
    this.autoPlayNext = true,
    this.onPlaybackStarted,
  });

  final List<VideoPlayerItem> items;
  final int initialIndex;
  final PlaybackEngine? engine;
  final PlayerSystem? system;
  final VideoProgressStore? progressStore;
  final bool autoPlayNext;

  /// 视频开始播放时通知外部（例如暂停全局音乐会话）；不耦合具体播放器。
  final VoidCallback? onPlaybackStarted;

  @override
  State<VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<VideoPlayerPage>
    with WidgetsBindingObserver {
  late final PlaybackEngine _engine;
  late final PlayerSystem _system;
  late final VideoProgressStore _progress;

  MediaPlaybackController? _controller;
  int _index = 0;
  int _loadToken = 0;
  bool _loading = true;
  String? _error;

  bool _controlsVisible = true;
  bool _locked = false;
  bool _showUnlock = false;
  bool _completedHandled = false;
  bool _longPressActive = false;

  double _speed = 1.0;
  double _speedBeforeLongPress = 1.0;
  VideoFitMode _fitMode = VideoFitMode.contain;
  VideoOrientationMode _orientationMode = VideoOrientationMode.auto;

  Timer? _hideTimer;
  Timer? _hudTimer;
  Timer? _resumeTimer;
  Timer? _progressTimer;
  Timer? _nextTimer;
  String? _hudText;
  ThemeIcon? _hudIcon;
  String? _resumeHint;
  _PlayerPanel? _panel;

  double? _dragFraction;
  double? _doubleTapDx;

  bool _hDragging = false;
  double _hStartMs = 0;
  double _hStartDx = 0;
  double _hWidth = 1;
  double _hTargetMs = 0;

  bool _vDragging = false;
  bool _vVolume = false;
  double _vStartValue = 0.5;
  double _vValue = 0.5;
  double _vStartDy = 0;
  double _vHeight = 1;
  bool _brightnessChanged = false;

  @override
  void initState() {
    super.initState();
    _engine = widget.engine ?? createPlaybackEngine();
    _system = widget.system ?? createPlayerSystem();
    _progress = widget.progressStore ?? JsonVideoProgressStore();
    WidgetsBinding.instance.addObserver(this);
    if (widget.items.isNotEmpty) {
      _index = widget.initialIndex.clamp(0, widget.items.length - 1);
      unawaited(_enterImmersive());
      unawaited(_activate(_index, initial: true));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelTimers();
    _persistController(_controller, _index);
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      controller.removeListener(_onControllerChanged);
      unawaited(controller.close());
    }
    if (_brightnessChanged) unawaited(_system.resetBrightness());
    unawaited(_restoreSystem());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.inactive &&
        state != AppLifecycleState.paused &&
        state != AppLifecycleState.hidden) {
      return;
    }
    final controller = _controller;
    if (controller != null) {
      if (controller.playing) unawaited(controller.pause());
      _persistController(controller, _index);
    }
    if (mounted) {
      _cancelHideTimer();
      setState(() => _controlsVisible = true);
    }
  }

  Future<void> _enterImmersive() async {
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } catch (_) {
      // 平台不支持沉浸式时保持当前系统栏
    }
  }

  Future<void> _restoreSystem() async {
    try {
      await SystemChrome.setPreferredOrientations(const <DeviceOrientation>[]);
    } catch (_) {
      // 忽略测试或桌面平台的缺失能力
    }
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } catch (_) {
      // 忽略
    }
  }

  void _cancelTimers() {
    _hideTimer?.cancel();
    _hudTimer?.cancel();
    _resumeTimer?.cancel();
    _progressTimer?.cancel();
    _nextTimer?.cancel();
    _hideTimer = null;
    _hudTimer = null;
    _resumeTimer = null;
    _progressTimer = null;
    _nextTimer = null;
  }

  void _cancelHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = null;
  }

  void _scheduleHide() {
    _cancelHideTimer();
    final controller = _controller;
    if (controller == null ||
        !controller.playing ||
        !_controlsVisible ||
        _locked ||
        _panel != null ||
        _hDragging ||
        _vDragging ||
        _longPressActive) {
      return;
    }
    _hideTimer = Timer(_autoHideDelay, () {
      if (!mounted) return;
      final current = _controller;
      if (current == null || !current.playing) return;
      if (_locked || _panel != null || _hDragging || _vDragging) return;
      setState(() => _controlsVisible = false);
    });
  }

  Future<void> _releaseController() async {
    final controller = _controller;
    _controller = null;
    if (controller == null) return;
    controller.removeListener(_onControllerChanged);
    try {
      await controller.close();
    } catch (_) {
      // 释放失败不影响切换到下一项
    }
  }

  void _persistController(MediaPlaybackController? controller, int index) {
    if (controller == null || index < 0 || index >= widget.items.length) {
      return;
    }
    final duration = controller.duration;
    if (duration <= Duration.zero) return;
    final key = widget.items[index].progressKey;
    final position = controller.position;
    if (controller.completed ||
        position >= duration - _resumeThreshold && position > Duration.zero) {
      unawaited(_progress.clear(key));
      return;
    }
    if (position > Duration.zero) {
      unawaited(_progress.save(key, position, duration));
    }
  }

  Future<void> _activate(int index, {bool initial = false}) async {
    if (index < 0 || index >= widget.items.length) return;
    final token = ++_loadToken;
    _nextTimer?.cancel();
    _nextTimer = null;
    final previous = _controller;
    _persistController(previous, _index);
    await _releaseController();
    if (!mounted || token != _loadToken) return;

    final item = widget.items[index];
    void apply(VoidCallback update) {
      if (initial) {
        update();
      } else if (mounted) {
        setState(update);
      }
    }

    apply(() {
      _index = index;
      _loading = true;
      _error = null;
      _completedHandled = false;
      _dragFraction = null;
      _panel = null;
      _resumeHint = null;
      _controlsVisible = true;
      _locked = false;
      _showUnlock = false;
      _hudText = null;
      _hudIcon = null;
    });

    try {
      final controller = await _engine.openVideo(item.location);
      if (!mounted || token != _loadToken) {
        unawaited(controller.close());
        return;
      }
      controller.addListener(_onControllerChanged);
      final aspect = controller.aspectRatio ?? item.info?.aspectRatio;
      setState(() {
        _controller = controller;
        _loading = false;
      });
      unawaited(_applyOrientation(aspect));
      if (_speed != 1.0) {
        try {
          await controller.setSpeed(_speed);
        } catch (_) {
          // 个别平台不支持倍速时保持 1x
        }
      }
      if (!mounted || token != _loadToken) return;
      final saved = await _progress.load(item.progressKey);
      final duration = controller.duration;
      if (saved != null &&
          saved > Duration.zero &&
          duration > Duration.zero &&
          saved < duration - _resumeThreshold) {
        try {
          await controller.seek(saved);
          if (mounted && token == _loadToken) {
            setState(() => _resumeHint = '已从 ${_formatClock(saved)} 继续');
            _resumeTimer?.cancel();
            _resumeTimer = Timer(_resumeDelay, () {
              if (mounted) setState(() => _resumeHint = null);
            });
          }
        } catch (_) {
          // 续播失败时从头播放
        }
      }
      if (!mounted || token != _loadToken) return;
      await controller.play();
      widget.onPlaybackStarted?.call();
      if (!mounted || token != _loadToken) return;
      setState(() {});
      _scheduleHide();
      _progressTimer?.cancel();
      _progressTimer = Timer.periodic(_progressTick, (_) {
        final current = _controller;
        if (current != null && current.playing) {
          _persistController(current, _index);
        }
      });
    } catch (_) {
      if (!mounted || token != _loadToken) return;
      setState(() {
        _loading = false;
        _error = '文件已不存在或无法打开';
        _controlsVisible = true;
      });
      _cancelHideTimer();
    }
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final controller = _controller;
    if (controller != null && controller.completed && !_completedHandled) {
      _completedHandled = true;
      _persistController(controller, _index);
      if (widget.autoPlayNext && _index < widget.items.length - 1) {
        _nextTimer?.cancel();
        _nextTimer = Timer(_nextDelay, () {
          if (mounted) unawaited(_activate(_index + 1));
        });
      } else {
        _cancelHideTimer();
        setState(() => _controlsVisible = true);
        return;
      }
    }
    setState(() {});
  }

  Future<void> _applyOrientation(double? aspect) async {
    final landscape = switch (_orientationMode) {
      VideoOrientationMode.auto => (aspect ?? 1) > 1.01,
      VideoOrientationMode.portrait => false,
      VideoOrientationMode.landscape => true,
    };
    try {
      await SystemChrome.setPreferredOrientations(
        landscape
            ? const [
                DeviceOrientation.landscapeLeft,
                DeviceOrientation.landscapeRight,
              ]
            : const [DeviceOrientation.portraitUp],
      );
    } catch (_) {
      // 桌面 / 测试环境不支持方向切换
    }
  }

  double? _videoAspect() {
    return _controller?.aspectRatio ??
        (widget.items.isEmpty ? null : widget.items[_index].info?.aspectRatio);
  }

  Future<void> _togglePlay() async {
    final controller = _controller;
    if (controller == null) return;
    try {
      if (controller.playing) {
        await controller.pause();
        _persistController(controller, _index);
        if (mounted) {
          _cancelHideTimer();
          setState(() => _controlsVisible = true);
        }
      } else {
        if (controller.completed) _completedHandled = false;
        await controller.play();
        widget.onPlaybackStarted?.call();
        if (!mounted) return;
        setState(() => _controlsVisible = true);
        _scheduleHide();
      }
    } catch (_) {
      await _failPlayback();
    }
  }

  Future<void> _failPlayback() async {
    await _releaseController();
    if (!mounted) return;
    _cancelHideTimer();
    setState(() {
      _error = '文件已不存在或无法打开';
      _controlsVisible = true;
    });
  }

  Future<void> _seekTo(Duration target) async {
    final controller = _controller;
    if (controller == null) return;
    final duration = controller.duration;
    var ms = target.inMilliseconds;
    if (duration > Duration.zero) {
      ms = ms.clamp(0, duration.inMilliseconds);
    }
    try {
      await controller.seek(Duration(milliseconds: ms));
      _completedHandled = false;
    } catch (_) {
      // seek 失败时保持原位置
    }
    if (!mounted) return;
    setState(() {
      _dragFraction = null;
    });
    if (controller.playing) _scheduleHide();
  }

  void _seekBy(Duration delta, {required bool backward}) {
    final controller = _controller;
    if (controller == null) return;
    final duration = controller.duration;
    if (duration <= Duration.zero) return;
    var target = controller.position + delta;
    if (target < Duration.zero) target = Duration.zero;
    if (target > duration) target = duration;
    _completedHandled = false;
    unawaited(controller.seek(target));
    final t = context.tokens;
    _flashHud(
      backward ? '快退 10 秒' : '快进 10 秒',
      backward ? t.icons.replay10 : t.icons.forward10,
    );
    if (mounted) setState(() => _controlsVisible = true);
    _scheduleHide();
  }

  void _setHud(String? text, ThemeIcon? icon) {
    if (!mounted) return;
    setState(() {
      _hudText = text;
      _hudIcon = icon;
    });
  }

  void _flashHud(String text, ThemeIcon icon) {
    _hudTimer?.cancel();
    _setHud(text, icon);
    _hudTimer = Timer(_hudDelay, () {
      if (mounted) _setHud(null, null);
    });
  }

  void _hideHudSoon() {
    _hudTimer?.cancel();
    _hudTimer = Timer(const Duration(milliseconds: 600), () {
      if (mounted) _setHud(null, null);
    });
  }

  void _toggleControls() {
    if (_locked) {
      setState(() => _showUnlock = true);
      return;
    }
    if (_panel != null) {
      setState(() => _panel = null);
      return;
    }
    final controller = _controller;
    if (_controlsVisible && controller != null && controller.playing) {
      _cancelHideTimer();
      setState(() => _controlsVisible = false);
      return;
    }
    setState(() => _controlsVisible = true);
    _scheduleHide();
  }

  void _lockControls() {
    _cancelHideTimer();
    _hudTimer?.cancel();
    setState(() {
      _locked = true;
      _showUnlock = false;
      _controlsVisible = false;
      _panel = null;
      _hudText = null;
      _hudIcon = null;
    });
  }

  void _unlockControls() {
    setState(() {
      _locked = false;
      _showUnlock = false;
      _controlsVisible = true;
    });
    _scheduleHide();
  }

  void _openPanel(_PlayerPanel panel) {
    _cancelHideTimer();
    setState(() {
      _panel = panel;
      _controlsVisible = true;
    });
  }

  void _closePanel() {
    setState(() => _panel = null);
    _scheduleHide();
  }

  void _selectSpeed(double speed) {
    setState(() {
      _speed = speed;
      _panel = null;
    });
    final controller = _controller;
    if (controller != null) unawaited(controller.setSpeed(speed));
    _scheduleHide();
  }

  void _selectOrientation(VideoOrientationMode mode) {
    setState(() {
      _orientationMode = mode;
      _panel = null;
    });
    unawaited(_applyOrientation(_videoAspect()));
    _scheduleHide();
  }

  void _activateFromPanel(int index) {
    setState(() => _panel = null);
    unawaited(_activate(index));
  }

  void _onSliderChanged(double value) {
    _cancelHideTimer();
    setState(() {
      _dragFraction = value.clamp(0.0, 1.0);
      _controlsVisible = true;
    });
  }

  void _onSliderEnd() {
    final fraction = _dragFraction;
    final controller = _controller;
    if (fraction == null || controller == null) return;
    final duration = controller.duration;
    if (duration <= Duration.zero) {
      setState(() => _dragFraction = null);
      return;
    }
    unawaited(
      _seekTo(
        Duration(milliseconds: (duration.inMilliseconds * fraction).round()),
      ),
    );
    _scheduleHide();
  }

  void _handleDoubleTap(double width) {
    if (_locked || _panel != null) return;
    final dx = _doubleTapDx;
    if (dx == null) return;
    final backward = dx < width / 2;
    _seekBy(Duration(seconds: backward ? -10 : 10), backward: backward);
  }

  void _startHorizontalDrag(DragStartDetails details, Size size) {
    if (_locked || _panel != null) return;
    final controller = _controller;
    if (controller == null) return;
    _hideHudSoonCancel();
    _cancelHideTimer();
    _hDragging = true;
    _hStartMs = controller.position.inMilliseconds.toDouble();
    _hTargetMs = _hStartMs;
    _hStartDx = details.localPosition.dx;
    _hWidth = math.max(1, size.width);
    setState(() => _controlsVisible = true);
  }

  void _hideHudSoonCancel() {
    _hudTimer?.cancel();
  }

  void _updateHorizontalDrag(DragUpdateDetails details) {
    if (!_hDragging) return;
    final controller = _controller;
    if (controller == null) return;
    final durationMs = controller.duration.inMilliseconds;
    if (durationMs <= 0) return;
    final span = math.min(durationMs.toDouble(), 120000.0);
    final delta = (details.localPosition.dx - _hStartDx) / _hWidth * span;
    final target = (_hStartMs + delta).clamp(0.0, durationMs.toDouble());
    _hTargetMs = target;
    setState(() {
      _dragFraction = target / durationMs;
    });
    _setHud(
      '${_formatClock(Duration(milliseconds: target.round()))} / ${_formatClock(controller.duration)}',
      context.tokens.icons.schedule,
    );
  }

  void _endHorizontalDrag(DragEndDetails details) {
    if (!_hDragging) return;
    _hDragging = false;
    _setHud(null, null);
    final target = _hTargetMs;
    unawaited(_seekTo(Duration(milliseconds: target.round())));
  }

  void _startVerticalDrag(DragStartDetails details, Size size) {
    if (_locked || _panel != null) return;
    if (_controller == null) return;
    _hudTimer?.cancel();
    _cancelHideTimer();
    _vDragging = true;
    _vVolume = details.localPosition.dx > size.width / 2;
    _vStartDy = details.localPosition.dy;
    _vHeight = math.max(1, size.height);
    _vStartValue = 0.5;
    _vValue = 0.5;
    setState(() => _controlsVisible = true);
    unawaited(_loadVerticalStart());
  }

  Future<void> _loadVerticalStart() async {
    final volume = _vVolume;
    final value = volume
        ? await _system.getVolume()
        : await _system.getBrightness();
    if (!mounted || !_vDragging || volume != _vVolume) return;
    _vStartValue = value;
    _vValue = value;
    _setHud(
      _verticalHudLabel(),
      volume
          ? (value <= 0.001
                ? context.tokens.icons.volumeOff
                : context.tokens.icons.volumeUp)
          : context.tokens.icons.brightness,
    );
  }

  String _verticalHudLabel() =>
      '${_vVolume ? '音量' : '亮度'} ${(_vValue * 100).round()}%';

  void _updateVerticalDrag(DragUpdateDetails details) {
    if (!_vDragging) return;
    final delta = (_vStartDy - details.localPosition.dy) / _vHeight * 1.2;
    final next = (_vStartValue + delta).clamp(0.0, 1.0).toDouble();
    _vValue = next;
    if (_vVolume) {
      unawaited(_system.setVolume(next));
    } else {
      _brightnessChanged = true;
      unawaited(_system.setBrightness(next));
    }
    final t = context.tokens;
    _setHud(
      _verticalHudLabel(),
      _vVolume
          ? (next <= 0.001 ? t.icons.volumeOff : t.icons.volumeUp)
          : t.icons.brightness,
    );
  }

  void _endVerticalDrag(DragEndDetails details) {
    if (!_vDragging) return;
    _vDragging = false;
    _hideHudSoon();
    _scheduleHide();
  }

  void _startLongPress() {
    if (_locked || _panel != null) return;
    final controller = _controller;
    if (controller == null) return;
    _speedBeforeLongPress = _speed;
    _longPressActive = true;
    unawaited(controller.setSpeed(2.0));
    _cancelHideTimer();
    _hudTimer?.cancel();
    _setHud('2.0x 倍速播放中', context.tokens.icons.speed);
    setState(() => _controlsVisible = true);
  }

  void _endLongPress() {
    if (!_longPressActive) return;
    _longPressActive = false;
    final controller = _controller;
    if (controller != null) {
      unawaited(controller.setSpeed(_speedBeforeLongPress));
    }
    _hideHudSoon();
    _scheduleHide();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.items.isEmpty ? null : widget.items[_index];
    final ready = _controller != null && !_loading && _error == null;
    final gesturesEnabled = ready && !_locked && _panel == null;
    return PopScope<Object?>(
      canPop: _panel == null && !_locked,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_panel != null) {
          _closePanel();
        } else if (_locked) {
          _unlockControls();
        }
      },
      child: PixelMediaStage(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            return Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _toggleControls,
                  onDoubleTapDown: gesturesEnabled
                      ? (details) => _doubleTapDx = details.localPosition.dx
                      : null,
                  onDoubleTap: gesturesEnabled
                      ? () => _handleDoubleTap(size.width)
                      : null,
                  onHorizontalDragStart: gesturesEnabled
                      ? (details) => _startHorizontalDrag(details, size)
                      : null,
                  onHorizontalDragUpdate: gesturesEnabled
                      ? _updateHorizontalDrag
                      : null,
                  onHorizontalDragEnd: gesturesEnabled
                      ? _endHorizontalDrag
                      : null,
                  onVerticalDragStart: gesturesEnabled
                      ? (details) => _startVerticalDrag(details, size)
                      : null,
                  onVerticalDragUpdate: gesturesEnabled
                      ? _updateVerticalDrag
                      : null,
                  onVerticalDragEnd: gesturesEnabled ? _endVerticalDrag : null,
                  onLongPressStart: gesturesEnabled
                      ? (_) => _startLongPress()
                      : null,
                  onLongPressEnd: gesturesEnabled
                      ? (_) => _endLongPress()
                      : null,
                  child: _buildStage(context, item),
                ),
                if (!_locked && _controlsVisible && _panel == null) ...[
                  _buildScrims(context),
                  _buildTopBar(context, item),
                  _buildCenterControls(context),
                  _buildBottomControls(context),
                ],
                if (_panel != null) _buildPanelOverlay(context),
                if (_locked) _buildLockedLayer(context),
                if (_hudText != null) _buildHud(context),
                if (_resumeHint != null) _buildResumeHint(context),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildStage(BuildContext context, VideoPlayerItem? item) {
    final t = context.tokens;
    if (item == null) {
      return Center(
        child: Text(
          '没有可播放的文件。',
          style: t.type.body.copyWith(color: t.player.foreground),
        ),
      );
    }
    if (_loading) {
      return Center(child: CircularProgressIndicator(color: t.player.played));
    }
    final controller = _controller;
    if (_error != null || controller == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PixelIcon(
              t.icons.error,
              size: t.metrics.icon,
              color: t.player.error,
            ),
            SizedBox(height: t.metrics.sm),
            Text(
              _error ?? '文件已不存在或无法打开',
              style: t.type.body.copyWith(color: t.player.foreground),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: t.metrics.md),
            _PlayerPillButton(
              key: const ValueKey('player-retry'),
              label: '重试',
              onTap: () => unawaited(_activate(_index)),
            ),
          ],
        ),
      );
    }
    final view = controller.buildVideoView(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        _buildFittedVideo(
          context,
          view,
          controller.aspectRatio ?? item.info?.aspectRatio,
        ),
        if (controller.buffering && !_loading)
          IgnorePointer(
            child: Center(
              child: CircularProgressIndicator(color: t.player.played),
            ),
          ),
      ],
    );
  }

  Widget _buildFittedVideo(BuildContext context, Widget view, double? aspect) {
    final ratio = (aspect != null && aspect > 0) ? aspect : 16 / 9;
    switch (_fitMode) {
      case VideoFitMode.contain:
      case VideoFitMode.original:
        return Center(
          child: AspectRatio(aspectRatio: ratio, child: view),
        );
      case VideoFitMode.ratio16x9:
        return Center(
          child: AspectRatio(aspectRatio: 16 / 9, child: view),
        );
      case VideoFitMode.ratio4x3:
        return Center(
          child: AspectRatio(aspectRatio: 4 / 3, child: view),
        );
      case VideoFitMode.cover:
        return ClipRect(
          child: SizedBox.expand(
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(width: ratio, height: 1, child: view),
            ),
          ),
        );
    }
  }

  Widget _buildScrims(BuildContext context) {
    final t = context.tokens;
    final transparentTop = t.player.topScrim.withValues(alpha: 0);
    final transparentBottom = t.player.bottomScrim.withValues(alpha: 0);
    return IgnorePointer(
      child: Column(
        children: [
          Container(
            height: t.metrics.actionButtonHeight * 2,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [t.player.topScrim, transparentTop],
              ),
            ),
          ),
          const Spacer(),
          Container(
            height: t.metrics.actionButtonHeight * 3,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [t.player.bottomScrim, transparentBottom],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar(BuildContext context, VideoPlayerItem? item) {
    final t = context.tokens;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: t.metrics.sm,
            vertical: t.metrics.xs,
          ),
          child: Row(
            children: [
              _PlayerIconButton(
                key: const ValueKey('player-back'),
                icon: t.icons.arrowBack,
                label: '返回',
                onTap: () => Navigator.of(context).maybePop(),
              ),
              SizedBox(width: t.metrics.sm),
              Expanded(
                child: Text(
                  item?.title ?? '',
                  style: t.type.label.copyWith(color: t.player.foreground),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              SizedBox(width: t.metrics.sm),
              _PlayerIconButton(
                key: const ValueKey('player-more'),
                icon: t.icons.more,
                label: '更多',
                onTap: () => _openPanel(_PlayerPanel.more),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCenterControls(BuildContext context) {
    final t = context.tokens;
    final controller = _controller;
    if (controller == null || _loading || _error != null) {
      return const SizedBox.shrink();
    }
    final hasQueue = widget.items.length > 1;
    return Positioned.fill(
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasQueue) ...[
              _PlayerIconButton(
                key: const ValueKey('player-prev'),
                icon: t.icons.chevronLeft,
                label: '上一项',
                large: true,
                onTap: _index > 0
                    ? () => unawaited(_activate(_index - 1))
                    : null,
              ),
              SizedBox(width: t.metrics.lg),
            ],
            _PlayerIconButton(
              key: const ValueKey('player-center-play'),
              icon: controller.playing ? t.icons.pause : t.icons.play,
              label: controller.playing ? '暂停' : '播放',
              large: true,
              emphasized: true,
              onTap: () => unawaited(_togglePlay()),
            ),
            if (hasQueue) ...[
              SizedBox(width: t.metrics.lg),
              _PlayerIconButton(
                key: const ValueKey('player-next'),
                icon: t.icons.chevronRight,
                label: '下一项',
                large: true,
                onTap: _index < widget.items.length - 1
                    ? () => unawaited(_activate(_index + 1))
                    : null,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBottomControls(BuildContext context) {
    final t = context.tokens;
    final controller = _controller;
    if (controller == null) return const SizedBox.shrink();
    final duration = controller.duration;
    final totalMs = duration.inMilliseconds;
    final drag = _dragFraction;
    final fraction =
        drag ??
        (totalMs > 0
            ? (controller.position.inMilliseconds / totalMs).clamp(0.0, 1.0)
            : 0.0);
    final shown = drag != null && totalMs > 0
        ? Duration(milliseconds: (totalMs * drag).round())
        : controller.position;
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            t.metrics.lg,
            t.metrics.sm,
            t.metrics.lg,
            t.metrics.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: t.metrics.icon + t.metrics.sm,
                child: drag != null
                    ? Center(
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: t.metrics.sm,
                            vertical: t.metrics.xs,
                          ),
                          decoration: BoxDecoration(
                            color: t.player.hudBackground,
                            borderRadius: t.metrics.badgeRadius,
                          ),
                          child: Text(
                            '${_formatClock(shown)} / ${_formatClock(duration)}',
                            style: t.type.caption.copyWith(
                              color: t.player.hudForeground,
                            ),
                          ),
                        ),
                      )
                    : null,
              ),
              SizedBox(height: t.metrics.xs),
              _PlayerProgressBar(
                value: fraction.toDouble(),
                onChanged: _onSliderChanged,
                onChangeEnd: _onSliderEnd,
              ),
              SizedBox(height: t.metrics.sm),
              Row(
                children: [
                  _PlayerIconButton(
                    key: const ValueKey('player-play'),
                    icon: controller.playing ? t.icons.pause : t.icons.play,
                    label: controller.playing ? '暂停' : '播放',
                    onTap: () => unawaited(_togglePlay()),
                  ),
                  SizedBox(width: t.metrics.sm),
                  Expanded(
                    child: Text(
                      '${_formatClock(shown)} / ${_formatClock(duration)}',
                      style: t.type.caption.copyWith(
                        color: t.player.foreground,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  _PlayerTextButton(
                    key: const ValueKey('player-speed'),
                    label: _formatSpeed(_speed),
                    semanticLabel: '播放速度',
                    onTap: () => _openPanel(_PlayerPanel.speed),
                  ),
                  SizedBox(width: t.metrics.xs),
                  _PlayerIconButton(
                    key: const ValueKey('player-aspect'),
                    icon: t.icons.aspectRatio,
                    label: '画面比例',
                    onTap: () => _openPanel(_PlayerPanel.aspect),
                  ),
                  SizedBox(width: t.metrics.xs),
                  _PlayerIconButton(
                    key: const ValueKey('player-lock'),
                    icon: t.icons.lock,
                    label: '锁定',
                    onTap: _lockControls,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPanelOverlay(BuildContext context) {
    final t = context.tokens;
    final panel = _panel!;
    final title = switch (panel) {
      _PlayerPanel.speed => '播放速度',
      _PlayerPanel.aspect => '画面比例',
      _PlayerPanel.more => '更多',
    };
    return Positioned.fill(
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _closePanel,
              child: ColoredBox(color: t.colors.overlay),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Container(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.62,
                ),
                decoration: BoxDecoration(
                  color: t.player.sheet,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(t.metrics.radiusPanel),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        t.metrics.lg,
                        t.metrics.md,
                        t.metrics.sm,
                        t.metrics.xs,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: t.type.label.copyWith(
                                color: t.player.foreground,
                              ),
                            ),
                          ),
                          _PlayerIconButton(
                            key: const ValueKey('player-panel-close'),
                            icon: t.icons.close,
                            label: '关闭面板',
                            onTap: _closePanel,
                          ),
                        ],
                      ),
                    ),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.fromLTRB(
                          t.metrics.lg,
                          0,
                          t.metrics.lg,
                          t.metrics.lg,
                        ),
                        child: _buildPanelBody(context, panel),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPanelBody(BuildContext context, _PlayerPanel panel) {
    final t = context.tokens;
    switch (panel) {
      case _PlayerPanel.speed:
        return Column(
          children: [
            for (final speed in _speeds)
              _PlayerOptionRow(
                label: _formatSpeed(speed),
                selected: (_speed - speed).abs() < 0.001,
                onTap: () => _selectSpeed(speed),
              ),
          ],
        );
      case _PlayerPanel.aspect:
        return Column(
          children: [
            for (final mode in VideoFitMode.values)
              _PlayerOptionRow(
                label: mode.label,
                selected: _fitMode == mode,
                onTap: () {
                  setState(() {
                    _fitMode = mode;
                    _panel = null;
                  });
                  _scheduleHide();
                },
              ),
          ],
        );
      case _PlayerPanel.more:
        final item = widget.items[_index];
        final duration = _controller?.duration ?? item.info?.duration;
        final info = item.info;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('文件信息', style: t.type.caption.copyWith(color: t.player.muted)),
            SizedBox(height: t.metrics.sm),
            _PlayerInfoRow(label: '标题', value: item.title),
            if (duration != null && duration > Duration.zero)
              _PlayerInfoRow(label: '时长', value: _formatClock(duration)),
            if ((info?.width ?? 0) > 0 && (info?.height ?? 0) > 0)
              _PlayerInfoRow(
                label: '分辨率',
                value: '${info!.width}×${info.height}',
              ),
            if ((info?.sizeBytes ?? 0) > 0)
              _PlayerInfoRow(
                label: '大小',
                value: _formatBytes(info!.sizeBytes!),
              ),
            if (info?.modifiedAt != null)
              _PlayerInfoRow(
                label: '修改时间',
                value: _formatDate(info!.modifiedAt!),
              ),
            if (info?.folder != null && info!.folder!.trim().isNotEmpty)
              _PlayerInfoRow(label: '位置', value: info.folder!.trim()),
            SizedBox(height: t.metrics.lg),
            Text('屏幕方向', style: t.type.caption.copyWith(color: t.player.muted)),
            SizedBox(height: t.metrics.sm),
            Wrap(
              spacing: t.metrics.sm,
              runSpacing: t.metrics.sm,
              children: [
                for (final mode in VideoOrientationMode.values)
                  _PlayerChoiceChip(
                    label: mode.label,
                    selected: _orientationMode == mode,
                    onTap: () => _selectOrientation(mode),
                  ),
              ],
            ),
            SizedBox(height: t.metrics.lg),
            Row(
              children: [
                PixelIcon(
                  t.icons.playlist,
                  size: t.metrics.iconSmall,
                  color: t.player.muted,
                ),
                SizedBox(width: t.metrics.xs),
                Text(
                  '播放队列',
                  style: t.type.caption.copyWith(color: t.player.muted),
                ),
              ],
            ),
            SizedBox(height: t.metrics.sm),
            if (widget.items.length <= 1)
              Text(
                '只有当前视频',
                style: t.type.caption.copyWith(color: t.player.muted),
              )
            else
              for (var index = 0; index < widget.items.length; index += 1)
                _PlayerQueueRow(
                  index: index + 1,
                  title: widget.items[index].title,
                  selected: index == _index,
                  onTap: () => _activateFromPanel(index),
                ),
          ],
        );
    }
  }

  Widget _buildLockedLayer(BuildContext context) {
    final t = context.tokens;
    return Positioned(
      left: t.metrics.lg,
      top: 0,
      bottom: 0,
      child: Center(
        widthFactor: 1,
        child: _showUnlock
            ? _PlayerPillButton(
                key: const ValueKey('player-unlock'),
                label: '解锁',
                icon: t.icons.lockOpen,
                onTap: _unlockControls,
              )
            : _PlayerIconButton(
                key: const ValueKey('player-locked'),
                icon: t.icons.lock,
                label: '已锁定，点击显示解锁按钮',
                onTap: () => setState(() => _showUnlock = true),
              ),
      ),
    );
  }

  Widget _buildHud(BuildContext context) {
    final t = context.tokens;
    return IgnorePointer(
      child: Align(
        alignment: const Alignment(0, -0.28),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: t.metrics.lg,
            vertical: t.metrics.sm,
          ),
          decoration: BoxDecoration(
            color: t.player.hudBackground,
            borderRadius: t.metrics.badgeRadius,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_hudIcon != null) ...[
                PixelIcon(
                  _hudIcon!,
                  size: t.metrics.icon,
                  color: t.player.hudForeground,
                ),
                SizedBox(width: t.metrics.sm),
              ],
              Text(
                _hudText ?? '',
                style: t.type.body.copyWith(color: t.player.hudForeground),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildResumeHint(BuildContext context) {
    final t = context.tokens;
    return IgnorePointer(
      child: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: EdgeInsets.only(
              top: t.metrics.buttonHeight + t.metrics.md,
            ),
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: t.metrics.md,
                vertical: t.metrics.xs,
              ),
              decoration: BoxDecoration(
                color: t.player.hudBackground,
                borderRadius: t.metrics.badgeRadius,
              ),
              child: Text(
                _resumeHint ?? '',
                style: t.type.caption.copyWith(color: t.player.hudForeground),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayerProgressBar extends StatelessWidget {
  const _PlayerProgressBar({
    required this.value,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final double value;
  final ValueChanged<double> onChanged;
  final VoidCallback onChangeEnd;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final clamped = value.clamp(0.0, 1.0).toDouble();
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        double fraction(double dx) =>
            width <= 0 ? 0 : (dx / width).clamp(0.0, 1.0).toDouble();
        return GestureDetector(
          key: const ValueKey('player-progress'),
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) {
            onChanged(fraction(details.localPosition.dx));
            onChangeEnd();
          },
          onHorizontalDragStart: (details) =>
              onChanged(fraction(details.localPosition.dx)),
          onHorizontalDragUpdate: (details) =>
              onChanged(fraction(details.localPosition.dx)),
          onHorizontalDragEnd: (_) => onChangeEnd(),
          child: SizedBox(
            height: t.metrics.buttonHeight,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  height: t.metrics.xs,
                  decoration: BoxDecoration(
                    color: t.player.track,
                    borderRadius: t.metrics.borderRadiusScaled(0.35),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: clamped,
                    child: Container(
                      height: t.metrics.xs,
                      decoration: BoxDecoration(
                        color: t.player.played,
                        borderRadius: t.metrics.borderRadiusScaled(0.35),
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment(clamped * 2 - 1, 0),
                  child: Container(
                    width: t.metrics.iconSmall,
                    height: t.metrics.iconSmall,
                    decoration: BoxDecoration(
                      color: t.player.thumb,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PlayerIconButton extends StatelessWidget {
  const _PlayerIconButton({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
    this.large = false,
    this.emphasized = false,
  });

  final ThemeIcon icon;
  final String label;
  final VoidCallback? onTap;
  final bool large;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final size = large ? t.metrics.actionButtonHeight : t.metrics.buttonHeight;
    final iconSize = large ? t.metrics.icon + 6 : t.metrics.icon;
    final button = Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: emphasized ? t.player.surfaceAlt : t.player.surface,
            shape: BoxShape.circle,
            border: Border.all(
              color: emphasized ? t.player.played : t.player.track,
              width: t.metrics.border / 2,
            ),
          ),
          child: PixelIcon(icon, size: iconSize, color: t.player.foreground),
        ),
      ),
    );
    return onTap == null
        ? Opacity(opacity: t.metrics.disabledOpacity, child: button)
        : button;
  }
}

class _PlayerTextButton extends StatelessWidget {
  const _PlayerTextButton({
    super.key,
    required this.label,
    required this.semanticLabel,
    required this.onTap,
  });

  final String label;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: t.metrics.buttonHeight,
          padding: EdgeInsets.symmetric(horizontal: t.metrics.sm),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: t.player.surface,
            borderRadius: t.metrics.buttonRadius,
          ),
          child: Text(
            label,
            style: t.type.label.copyWith(color: t.player.foreground),
          ),
        ),
      ),
    );
  }
}

class _PlayerPillButton extends StatelessWidget {
  const _PlayerPillButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
  });

  final String label;
  final VoidCallback onTap;
  final ThemeIcon? icon;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: t.metrics.buttonHeight,
        padding: EdgeInsets.symmetric(horizontal: t.metrics.md),
        decoration: BoxDecoration(
          color: t.player.surfaceAlt,
          borderRadius: t.metrics.buttonRadius,
          border: Border.all(
            color: t.player.track,
            width: t.metrics.border / 2,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              PixelIcon(
                icon!,
                size: t.metrics.icon,
                color: t.player.foreground,
              ),
              SizedBox(width: t.metrics.xs),
            ],
            Text(
              label,
              style: t.type.button.copyWith(color: t.player.foreground),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlayerOptionRow extends StatelessWidget {
  const _PlayerOptionRow({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: t.metrics.md),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: t.player.track,
              width: t.metrics.border / 2,
            ),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: t.type.body.copyWith(
                  color: selected ? t.player.played : t.player.foreground,
                ),
              ),
            ),
            if (selected)
              PixelIcon(
                t.icons.check,
                size: t.metrics.icon,
                color: t.player.played,
              ),
          ],
        ),
      ),
    );
  }
}

class _PlayerChoiceChip extends StatelessWidget {
  const _PlayerChoiceChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: t.metrics.md,
          vertical: t.metrics.xs,
        ),
        decoration: BoxDecoration(
          color: t.player.surfaceAlt,
          borderRadius: t.metrics.chipRadius,
          border: Border.all(
            color: selected ? t.player.played : t.player.track,
            width: t.metrics.border,
          ),
        ),
        child: Text(
          label,
          style: t.type.body.copyWith(
            color: selected ? t.player.played : t.player.foreground,
          ),
        ),
      ),
    );
  }
}

class _PlayerQueueRow extends StatelessWidget {
  const _PlayerQueueRow({
    required this.index,
    required this.title,
    required this.selected,
    required this.onTap,
  });

  final int index;
  final String title;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.sm),
        child: Row(
          children: [
            SizedBox(
              width: t.metrics.lg,
              child: Text(
                '$index',
                style: t.type.caption.copyWith(color: t.player.muted),
              ),
            ),
            Expanded(
              child: Text(
                title,
                style: t.type.body.copyWith(
                  color: selected ? t.player.played : t.player.foreground,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (selected)
              PixelIcon(
                t.icons.check,
                size: t.metrics.iconSmall,
                color: t.player.played,
              ),
          ],
        ),
      ),
    );
  }
}

class _PlayerInfoRow extends StatelessWidget {
  const _PlayerInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: t.metrics.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: t.metrics.colorLabelWidth,
            child: Text(
              label,
              style: t.type.caption.copyWith(color: t.player.muted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: t.type.body.copyWith(color: t.player.foreground),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

String _formatClock(Duration duration) {
  final total = duration.isNegative ? 0 : duration.inSeconds;
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = total % 60;
  String pad(int value) => value.toString().padLeft(2, '0');
  return hours > 0
      ? '$hours:${pad(minutes)}:${pad(seconds)}'
      : '${pad(minutes)}:${pad(seconds)}';
}

String _formatSpeed(double speed) {
  final text = speed == speed.roundToDouble()
      ? speed.toStringAsFixed(1)
      : '$speed';
  return '${text}x';
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit += 1;
  }
  final text = value >= 100
      ? value.toStringAsFixed(0)
      : value >= 10
      ? value.toStringAsFixed(1)
      : value.toStringAsFixed(1);
  return '$text ${units[unit]}';
}

String _formatDate(DateTime date) {
  String pad(int value) => value.toString().padLeft(2, '0');
  return '${date.year}-${pad(date.month)}-${pad(date.day)} '
      '${pad(date.hour)}:${pad(date.minute)}';
}

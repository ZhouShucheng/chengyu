import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 播放器需要的系统能力：窗口亮度、系统媒体音量、朝向 / 系统栏与画中画。
///
/// 朝向与沉浸式只在这里调用 `SystemChrome`，页面不直接碰平台服务。
abstract interface class PlayerSystem {
  Future<double> getBrightness();

  Future<void> setBrightness(double value);

  Future<void> resetBrightness();

  Future<double> getVolume();

  Future<void> setVolume(double value);

  /// 锁竖屏（只允许正竖屏，不跟随传感器旋转）。
  Future<void> lockPortrait();

  /// 锁横屏（只允许左右横屏，不跟随传感器旋转）。
  Future<void> lockLandscape();

  /// 恢复应用默认朝向（离开播放器时使用）。
  Future<void> restoreOrientation();

  /// true 隐藏系统状态栏 / 导航栏图标（沉浸式），false 恢复 edge-to-edge。
  Future<void> setImmersive(bool immersive);

  /// 当前设备 / 系统是否支持画中画小窗。
  Future<bool> supportsPictureInPicture();

  /// 进入画中画；[aspectRatio] 为画面宽 / 高。返回是否成功进入。
  Future<bool> enterPictureInPicture({required double aspectRatio});

  /// 画中画进入 / 退出事件（Android 系统回调）。
  Stream<bool> get pictureInPictureChanges;
}

/// 原生通道实现（Android 为 `chengyu/player_system`）；缺失能力时静默降级。
class MethodChannelPlayerSystem implements PlayerSystem {
  const MethodChannelPlayerSystem();

  static const MethodChannel _channel = MethodChannel('chengyu/player_system');
  static final StreamController<bool> _pipController =
      StreamController<bool>.broadcast();
  static bool _pipHandlerInstalled = false;

  /// 设备画中画能力缓存（`null` 表示尚未成功探测）。
  static bool? _pipSupportCache;

  static void _ensurePipHandler() {
    if (_pipHandlerInstalled) return;
    _pipHandlerInstalled = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'pipChanged') {
        final args = call.arguments;
        final active = args is Map ? args['active'] == true : args == true;
        if (!_pipController.isClosed) _pipController.add(active);
      }
      return null;
    });
  }

  Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } catch (_) {
      return null;
    }
  }

  Future<void> _system(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      // 桌面 / 测试环境没有系统栏能力时静默降级。
    }
  }

  @override
  Future<double> getBrightness() async {
    final value = await _invoke<num>('getBrightness');
    return (value?.toDouble() ?? 0.5).clamp(0.05, 1.0).toDouble();
  }

  @override
  Future<void> setBrightness(double value) async {
    await _invoke<void>('setBrightness', {
      'value': value.clamp(0.05, 1.0).toDouble(),
    });
  }

  @override
  Future<void> resetBrightness() async {
    await _invoke<void>('resetBrightness');
  }

  @override
  Future<double> getVolume() async {
    final value = await _invoke<num>('getVolume');
    return (value?.toDouble() ?? 0.5).clamp(0.0, 1.0).toDouble();
  }

  @override
  Future<void> setVolume(double value) async {
    await _invoke<void>('setVolume', {
      'value': value.clamp(0.0, 1.0).toDouble(),
    });
  }

  @override
  Future<void> lockPortrait() => _system(
    () => SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
    ]),
  );

  @override
  Future<void> lockLandscape() => _system(
    () => SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]),
  );

  @override
  Future<void> restoreOrientation() => _system(
    () => SystemChrome.setPreferredOrientations(const <DeviceOrientation>[]),
  );

  @override
  Future<void> setImmersive(bool immersive) => _system(
    () => SystemChrome.setEnabledSystemUIMode(
      immersive ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    ),
  );

  @override
  Future<bool> supportsPictureInPicture() async {
    // 设备能力在一次运行内不变：缓存后「更多」面板首帧就能决定是否显示入口，
    // 不再等异步通道回来后再补一张卡片（否则项数会先少一项再跳回来）。
    final cached = _pipSupportCache;
    if (cached != null) return cached;
    final value = await _invoke<bool>('isPictureInPictureSupported');
    if (value == null) return false;
    _pipSupportCache = value;
    return value;
  }

  /// 清空画中画能力缓存（仅测试使用，避免跨用例互相影响）。
  @visibleForTesting
  static void resetPictureInPictureSupportCache() => _pipSupportCache = null;

  @override
  Future<bool> enterPictureInPicture({required double aspectRatio}) async {
    final ratio = aspectRatio.isFinite && aspectRatio > 0
        ? aspectRatio.clamp(0.43, 2.38).toDouble()
        : 16 / 9;
    return await _invoke<bool>('enterPictureInPicture', {
          'aspectRatio': ratio,
        }) ??
        false;
  }

  @override
  Stream<bool> get pictureInPictureChanges {
    _ensurePipHandler();
    return _pipController.stream;
  }
}

PlayerSystem createPlayerSystem() => const MethodChannelPlayerSystem();

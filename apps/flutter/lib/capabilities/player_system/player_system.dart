import 'package:flutter/services.dart';

/// 播放器需要的系统能力：窗口亮度、系统媒体音量与朝向 / 系统栏。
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
}

/// 原生通道实现（Android 为 `chengyu/player_system`）；缺失能力时静默降级。
class MethodChannelPlayerSystem implements PlayerSystem {
  const MethodChannelPlayerSystem();

  static const MethodChannel _channel = MethodChannel('chengyu/player_system');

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
}

PlayerSystem createPlayerSystem() => const MethodChannelPlayerSystem();

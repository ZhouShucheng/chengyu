import 'package:flutter/services.dart';

/// 播放器手势需要的系统能力：窗口亮度与系统媒体音量，取值均为 0–1。
abstract interface class PlayerSystem {
  Future<double> getBrightness();

  Future<void> setBrightness(double value);

  Future<void> resetBrightness();

  Future<double> getVolume();

  Future<void> setVolume(double value);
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
}

PlayerSystem createPlayerSystem() => const MethodChannelPlayerSystem();

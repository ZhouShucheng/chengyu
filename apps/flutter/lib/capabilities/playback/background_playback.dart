import 'dart:async';

import 'package:flutter/services.dart';

/// 通知栏 / 前台服务传来的播放控制动作。
enum BackgroundPlaybackAction { play, pause, stop }

/// Android 后台播放前台服务：常驻通知展示标题 / 集数并提供播放 / 暂停 / 停止。
///
/// 不支持或宿主测试环境缺少原生实现时所有调用静默降级。
abstract interface class BackgroundPlaybackService {
  Stream<BackgroundPlaybackAction> get actions;

  Future<void> start({
    required String title,
    required String text,
    required bool playing,
  });

  Future<void> update({
    required String title,
    required String text,
    required bool playing,
  });

  Future<void> stop();
}

/// 原生通道 `chengyu/background_playback`（Android `MediaPlaybackService`）。
class MethodChannelBackgroundPlaybackService
    implements BackgroundPlaybackService {
  MethodChannelBackgroundPlaybackService() {
    try {
      _channel.setMethodCallHandler(_handleCall);
    } catch (_) {
      // 纯 Dart 单测尚未初始化 binding 时跳过通道注册。
    }
  }

  static const MethodChannel _channel = MethodChannel(
    'chengyu/background_playback',
  );
  final StreamController<BackgroundPlaybackAction> _actions =
      StreamController<BackgroundPlaybackAction>.broadcast();

  Future<Object?> _handleCall(MethodCall call) async {
    if (call.method != 'action') return null;
    final raw = '${call.arguments ?? ''}';
    final action = switch (raw) {
      'play' => BackgroundPlaybackAction.play,
      'pause' => BackgroundPlaybackAction.pause,
      'stop' => BackgroundPlaybackAction.stop,
      _ => null,
    };
    if (action != null && !_actions.isClosed) _actions.add(action);
    return null;
  }

  Future<void> _invoke(String method, [Map<String, Object?>? args]) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } catch (_) {
      // 平台不支持或无通知权限时保持静默，不影响播放。
    }
  }

  @override
  Stream<BackgroundPlaybackAction> get actions => _actions.stream;

  @override
  Future<void> start({
    required String title,
    required String text,
    required bool playing,
  }) => _invoke('start', {'title': title, 'text': text, 'playing': playing});

  @override
  Future<void> update({
    required String title,
    required String text,
    required bool playing,
  }) => _invoke('update', {'title': title, 'text': text, 'playing': playing});

  @override
  Future<void> stop() => _invoke('stop');
}

BackgroundPlaybackService createBackgroundPlaybackService() =>
    MethodChannelBackgroundPlaybackService();

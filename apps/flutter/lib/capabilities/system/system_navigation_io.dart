import 'dart:io';

import 'package:flutter/services.dart';

import 'system_navigation_types.dart';

/// Android 原生通道：`chengyu/app` 把任务切到后台回到桌面。
class IoSystemNavigation implements SystemNavigation {
  const IoSystemNavigation();

  static const _channel = MethodChannel('chengyu/app');

  @override
  bool get supportsDoubleBackToHome => Platform.isAndroid;

  @override
  Future<void> moveToBackground() async {
    try {
      await _channel.invokeMethod<void>('moveToBackground');
    } catch (_) {
      // 原生不支持时忽略，不影响当前页面
    }
  }

  @override
  Future<bool> openExternalUrl(String url) async {
    final target = url.trim();
    if (!target.startsWith('http://') && !target.startsWith('https://')) {
      return false;
    }
    try {
      final opened = await _channel.invokeMethod<bool>('openUrl', {
        'url': target,
      });
      return opened ?? false;
    } catch (_) {
      return false;
    }
  }
}

SystemNavigation createSystemNavigation() => const IoSystemNavigation();

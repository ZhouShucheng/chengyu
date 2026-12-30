import 'dart:io';

/// 红果在线源第一版只在 Android 打通了解密播放链路。
bool get hongguoPlaybackSupported => Platform.isAndroid;

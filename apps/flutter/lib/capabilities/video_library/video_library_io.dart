import 'dart:io';

import 'package:flutter/services.dart';

import 'video_library_stub.dart';
import 'video_library_types.dart';

/// Android 系统媒体库：通过 `chengyu/video_library` 通道读取 MediaStore。
class ChannelVideoLibrary implements VideoLibrary {
  const ChannelVideoLibrary({this.supportedOverride});

  final bool? supportedOverride;

  static const MethodChannel _channel = MethodChannel('chengyu/video_library');

  @override
  bool get supported => supportedOverride ?? Platform.isAndroid;

  VideoLibraryPermission _permission(Object? raw) => switch ('$raw') {
    'granted' => VideoLibraryPermission.granted,
    'limited' => VideoLibraryPermission.limited,
    _ => VideoLibraryPermission.denied,
  };

  @override
  Future<VideoLibraryPermission> permissionStatus() async {
    if (!supported) return VideoLibraryPermission.denied;
    try {
      return _permission(await _channel.invokeMethod<Object?>('status'));
    } catch (_) {
      return VideoLibraryPermission.denied;
    }
  }

  @override
  Future<VideoLibraryPermission> requestPermission() async {
    if (!supported) return VideoLibraryPermission.denied;
    try {
      return _permission(
        await _channel.invokeMethod<Object?>('requestPermission'),
      );
    } catch (_) {
      return VideoLibraryPermission.denied;
    }
  }

  @override
  Future<void> openSettings() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('openSettings');
    } catch (_) {
      // 设置页打不开时保持当前页面
    }
  }

  @override
  Future<List<LocalVideoItem>> listVideos() async {
    if (!supported) return const [];
    try {
      final raw = await _channel.invokeMethod<List<Object?>>('listVideos');
      if (raw == null) return const [];
      final items = <LocalVideoItem>[];
      for (final entry in raw) {
        if (entry is! Map) continue;
        try {
          items.add(LocalVideoItem.fromMap(entry.cast<Object?, Object?>()));
        } catch (_) {
          // 忽略字段损坏的单条视频
        }
      }
      return items;
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<Uint8List?> loadThumbnail(
    String uri, {
    int width = 320,
    int height = 320,
  }) async {
    if (!supported) return null;
    try {
      return await _channel.invokeMethod<Uint8List>('loadThumbnail', {
        'uri': uri,
        'width': width,
        'height': height,
      });
    } catch (_) {
      return null;
    }
  }
}

VideoLibrary createVideoLibrary() => Platform.isAndroid
    ? const ChannelVideoLibrary()
    : const UnsupportedVideoLibrary();
